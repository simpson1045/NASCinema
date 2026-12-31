import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Where the app stands with the server it's connected to.
enum AuthState {
  /// Signed in, or the server is too old to have accounts.
  ready,

  /// The server has no accounts yet: make the first one.
  setup,
  signIn,
}

/// Who is signed in, and the two tokens that prove it (same scheme as
/// NASRadio): a session token for the app's own requests, traded for a fresh
/// 30 days while the app is used, and a media token for the addresses handed
/// to players and TVs, which can't send a header.
///
/// Both only ever go to the server they came from.
class Auth extends ChangeNotifier {
  Auth._();
  static final Auth instance = Auth._();

  // macOS: the default keychain needs a paid developer signature (NASRadio).
  static const _storage = FlutterSecureStorage(
      mOptions: MacOsOptions(useDataProtectionKeyChain: false));

  static const _refreshEvery = Duration(hours: 20);
  static const _wait = Duration(seconds: 12);

  String _base = '';
  String? _token;
  String? _mediaToken;
  Map<String, dynamic>? _user;
  AuthState _state = AuthState.ready;
  bool _expired = false;
  DateTime? _refreshedAt;
  DateTime? _mediaAt;
  Timer? _timer;

  AuthState get state => _state;
  bool get signedIn => _token != null;
  /// The server this is about, as it was typed in.
  String get baseUrl => _base;

  String get username => (_user?['username'] ?? '').toString();
  int? get userId => _user?['id'] as int?;
  bool get isAdmin => _user?['role'] == 'admin';

  /// The server ended this session (new password, signed out everywhere).
  bool get expired => _expired;

  /// Session token for the live connection (Socket.IO).
  String? get sessionToken => _token;

  static String _clean(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

  Uri _u(String path) => Uri.parse('$_base$path');

  bool _ours(Uri u) {
    if (_base.isEmpty) return false;
    final b = Uri.parse(_base);
    return u.scheme == b.scheme && u.host == b.host && u.port == b.port;
  }

  String get _key => 'nascinema_session@$_base';

  /// Connect to [baseUrl]: pick up its stored session and see if it still works.
  Future<AuthState> open(String baseUrl) async {
    _forget();
    _expired = false;
    _base = _clean(baseUrl);
    try {
      _token = await _storage.read(key: _key);
    } catch (_) {} // no secure storage here: signed in until the app closes
    if (_token != null && _token!.isEmpty) _token = null;

    if (_token != null) {
      try {
        final r = await http.get(_u('/api/auth/me'), headers: headersFor(_u('/'))).timeout(_wait);
        if (r.statusCode == 200) {
          _user = Map<String, dynamic>.from((jsonDecode(r.body) as Map)['user'] as Map);
          await refresh(force: true);
          return _set(_token == null ? AuthState.signIn : AuthState.ready);
        }
        if (r.statusCode == 401) {
          await _drop();
          _expired = true;
        }
      } catch (_) {
        // Didn't answer: keep the session and let the app try.
        _startTimer();
        return _set(AuthState.ready);
      }
      if (_token != null) {
        _startTimer();
        return _set(AuthState.ready);
      }
    }
    final r = await http.get(_u('/api/setup/status')).timeout(_wait);
    if (r.statusCode == 404) return _set(AuthState.ready); // from before accounts
    if (r.statusCode != 200) throw Exception('Backend returned HTTP ${r.statusCode}');
    final empty = (jsonDecode(r.body) as Map)['needs_setup'] == true;
    return _set(empty ? AuthState.setup : AuthState.signIn);
  }

  AuthState _set(AuthState s) {
    _state = s;
    notifyListeners();
    return s;
  }

  // --- signing in ------------------------------------------------------------
  // Each returns null when it worked, or what to tell the person.

  Future<String?> signIn(String username, String password) =>
      _enter('/api/auth/login', {'username': username.trim(), 'password': password});

  Future<String?> setUp(String username, String password) =>
      _enter('/api/setup/admin', {'username': username.trim(), 'password': password});

  Future<String?> redeem(String code, String username, String password) =>
      _enter('/api/auth/redeem-invite',
          {'code': code, 'username': username.trim(), 'password': password});

  Future<String?> changePassword(String current, String next) =>
      _enter('/api/auth/change-password', {'current_password': current, 'new_password': next});

  Future<String?> _enter(String path, Map<String, String> body) async {
    try {
      final u = _u(path);
      final r = await http
          .post(u,
              headers: {...headersFor(u), 'Content-Type': 'application/json'},
              body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return errorIn(r);
      await _take(jsonDecode(r.body) as Map);
      await _fetchMediaToken();
      _expired = false;
      _startTimer();
      _set(AuthState.ready);
      return null;
    } catch (_) {
      return "Couldn't reach the server. Check your connection.";
    }
  }

  /// The server's own words for why it said no.
  static String errorIn(http.Response r) {
    try {
      final d = (jsonDecode(r.body) as Map)['detail'];
      if (d is String && d.isNotEmpty) return d;
    } catch (_) {}
    return 'The server said no (${r.statusCode})';
  }

  Future<void> signOut() async {
    await _drop();
    _expired = false;
    _set(AuthState.signIn);
  }

  Future<void> _take(Map answer) async {
    _token = answer['token'] as String;
    _user = Map<String, dynamic>.from(answer['user'] as Map);
    _refreshedAt = DateTime.now();
    try {
      await _storage.write(key: _key, value: _token);
    } catch (_) {}
  }

  void _forget() {
    _timer?.cancel();
    _timer = null;
    _token = _mediaToken = _user = null;
    _refreshedAt = _mediaAt = null;
  }

  Future<void> _drop() async {
    _forget();
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }

  // --- staying signed in -------------------------------------------------------

  /// Hourly check, about one refresh a day (one long timer would miss its
  /// moment when the device sleeps).
  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(hours: 1), (_) => refresh());
  }

  Future<void> refresh({bool force = false}) async {
    if (_token == null) return;
    final last = _refreshedAt;
    if (!force && last != null && DateTime.now().difference(last) < _refreshEvery) return;
    final sent = _token;
    try {
      final u = _u('/api/auth/refresh');
      final r = await http.post(u, headers: headersFor(u)).timeout(_wait);
      if (sent != _token) return; // signed out, or in again, meanwhile
      if (r.statusCode == 200) {
        await _take(jsonDecode(r.body) as Map);
        await _fetchMediaToken();
      } else {
        answered(u, r.statusCode, sent);
      }
    } catch (_) {} // offline: the next tick tries again
    if (_timer == null && _token != null) _startTimer();
  }

  Future<void> _fetchMediaToken() async {
    final sent = _token;
    if (sent == null) return;
    try {
      final u = _u('/api/auth/media-token');
      final r = await http.get(u, headers: headersFor(u)).timeout(_wait);
      if (r.statusCode == 200 && sent == _token) {
        _mediaToken = (jsonDecode(r.body) as Map)['media_token'] as String?;
        _mediaAt = DateTime.now();
      }
    } catch (_) {}
  }

  /// Before handing an address to a player: make sure there's a media token,
  /// and not one about to run out (they last 7 days).
  Future<void> readyForMedia() async {
    if (_token == null) return;
    final at = _mediaAt;
    if (_mediaToken == null || at == null || DateTime.now().difference(at) > const Duration(days: 3)) {
      await _fetchMediaToken();
    }
  }

  // --- using it --------------------------------------------------------------------

  /// The header for a request to [u]; nothing for anyone else's server.
  Map<String, String> headersFor(Uri u) =>
      _token != null && _ours(u) ? {'Authorization': 'Bearer $_token'} : const {};

  /// Told about every answer: a 401 to the token we sent means it's over.
  void answered(Uri u, int status, String? sentToken) {
    if (status != 401 || sentToken == null || sentToken != _token || !_ours(u)) return;
    unawaited(_drop());
    _expired = true;
    _set(AuthState.signIn);
  }

  /// [url] on our server with the media token on it, for whatever loads it by
  /// itself: mpv, a trailer, a subtitle, the TV. [castBase] is the same server
  /// under the address the TV uses.
  String media(String url, {String? castBase}) {
    final t = _mediaToken;
    if (t == null) return url;
    final u = Uri.tryParse(url);
    if (u == null || u.queryParameters.containsKey('token')) return url;
    final known = _ours(u) ||
        (castBase != null && castBase.isNotEmpty && url.startsWith('${_clean(castBase)}/'));
    if (!known) return url;
    return '$url${u.hasQuery ? '&' : '?'}token=${Uri.encodeQueryComponent(t)}';
  }

  @visibleForTesting
  void debugSet({String base = '', String? token, String? mediaToken, Map<String, dynamic>? user}) {
    _forget();
    _base = _clean(base);
    _token = token;
    _mediaToken = mediaToken;
    _mediaAt = mediaToken == null ? null : DateTime.now();
    _user = user;
    _expired = false;
    _state = AuthState.ready;
  }
}

/// Every request to our server goes through here, so the session goes along
/// and an ended one is noticed, in one place. Same calls as package:http.
class ServerHttp {
  const ServerHttp();

  Future<http.Response> _do(
      Uri u, Map<String, String>? headers, Future<http.Response> Function(Map<String, String>) go) async {
    final sent = Auth.instance.sessionToken;
    final r = await go({...?headers, ...Auth.instance.headersFor(u)});
    Auth.instance.answered(u, r.statusCode, sent);
    return r;
  }

  Future<http.Response> get(Uri u, {Map<String, String>? headers}) =>
      _do(u, headers, (h) => http.get(u, headers: h));
  Future<http.Response> post(Uri u, {Map<String, String>? headers, Object? body}) =>
      _do(u, headers, (h) => http.post(u, headers: h, body: body));
  Future<http.Response> put(Uri u, {Map<String, String>? headers, Object? body}) =>
      _do(u, headers, (h) => http.put(u, headers: h, body: body));
  Future<http.Response> patch(Uri u, {Map<String, String>? headers, Object? body}) =>
      _do(u, headers, (h) => http.patch(u, headers: h, body: body));
  Future<http.Response> delete(Uri u, {Map<String, String>? headers, Object? body}) =>
      _do(u, headers, (h) => http.delete(u, headers: h, body: body));
}

const serverHttp = ServerHttp();
