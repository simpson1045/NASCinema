import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart';

class Person {
  Person.fromJson(Map j)
      : id = j['id'] as int,
        username = '${j['username']}',
        admin = j['role'] == 'admin';
  final int id;
  final String username;
  final bool admin;
}

class Invite {
  Invite.fromJson(Map j)
      : code = '${j['code']}',
        admin = j['role'] == 'admin',
        expires = DateTime.tryParse('${j['expires_at']}')?.toLocal();
  final String code;
  final bool admin;
  final DateTime? expires;
}

/// Accounts and invite codes: what an admin can do on the Settings page. A
/// refusal is thrown as the server's own words.
class AccountsApi {
  const AccountsApi(this.baseUrl);
  final String baseUrl;

  Uri _u(String path) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/users$path');
  static const _json = {'Content-Type': 'application/json'};

  Future<Map> _ok(Future<http.Response> request) async {
    final r = await request.timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Auth.errorIn(r);
    return jsonDecode(r.body) as Map;
  }

  Future<List<Person>> people() async =>
      [for (final u in (await _ok(serverHttp.get(_u(''))))['users'] as List) Person.fromJson(u as Map)];

  Future<List<Invite>> invites() async => [
        for (final i in (await _ok(serverHttp.get(_u('/invites'))))['invites'] as List)
          Invite.fromJson(i as Map)
      ];

  Future<Invite> invite() async =>
      Invite.fromJson(await _ok(serverHttp.post(_u('/invites'), headers: _json, body: '{}')));

  Future<void> dropInvite(String code) => _ok(serverHttp.delete(_u('/invites/$code')));

  Future<void> setAdmin(int id, bool admin) => _ok(serverHttp.post(_u('/$id/role'),
      headers: _json, body: jsonEncode({'role': admin ? 'admin' : 'user'})));

  Future<void> setPassword(int id, String password) => _ok(serverHttp.post(_u('/$id/password'),
      headers: _json, body: jsonEncode({'password': password})));

  Future<void> signOutEverywhere(int id) => _ok(serverHttp.post(_u('/$id/revoke')));

  Future<void> remove(int id) => _ok(serverHttp.delete(_u('/$id')));
}
