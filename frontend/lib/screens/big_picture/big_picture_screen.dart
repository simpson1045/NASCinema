import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/franchise.dart';
import '../../models/show.dart';
import '../../models/home.dart';
import '../../models/movie.dart';
import '../../services/api_service.dart';
import '../../services/flag_service.dart';
import '../../services/fullscreen.dart';
import '../../services/gamepad/pad_dispatch.dart';
import '../../services/remote/remote_control.dart';
import '../../services/update_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pad_hints.dart';
import '../../widgets/snowfall.dart';
import '../library_screen.dart';
import '../player/player_view.dart' show playerDuration, playerReady;
import '../settings_screen.dart';
import 'bp_collection_screen.dart';
import 'bp_franchise_tile.dart';
import 'bp_hero.dart';
import 'bp_movie_screen.dart';
import 'bp_search_screen.dart';
import 'bp_show_screen.dart';
import 'bp_track_manager.dart';

/// Big picture mode: the 10-foot, fullscreen home for the couch PC, built to
/// match the Roku channel (the design source of truth). Everything is laid out
/// on a fixed 1920x1080 canvas and scaled to the screen, so positions and
/// sizes are the Roku's exactly.
///
/// One navigation model for keyboard and Xbox controller: arrows / D-pad /
/// left stick move, Enter / A selects, Esc / B goes back, Start opens the
/// menu. Up from the first rail focuses the hero (fullscreen, sound on); Back
/// on home opens the menu.
class BigPictureScreen extends StatefulWidget {
  const BigPictureScreen({super.key, required this.baseUrl, this.initialData});

  final String baseUrl;

  /// Tests only: start from this home instead of fetching it from the server.
  @visibleForTesting
  final HomeData? initialData;

  @override
  State<BigPictureScreen> createState() => _BigPictureScreenState();
}

enum _Zone { hero, rails }

// Rail geometry on the 1920x1080 canvas (Roku parity).
const double _railsTop = 540;
const double _railGap = 30;
const double _left = 90;
const double _titleH = 50;
const double _posterW = 200, _posterH = 300, _posterRow = 410;
const double _wideW = 480, _wideH = 270, _wideRow = 370;
const double _franchiseRow = 430; // tile + name + "N movies · years"
const double _tileGap = 26;

class _BigPictureScreenState extends State<BigPictureScreen> {
  late final ApiService _api = ApiService(widget.baseUrl);
  final _focus = FocusNode(debugLabel: 'big-picture');
  final _heroKey = GlobalKey<BpHeroState>();

  HomeData? _data;
  Object? _error; // why the last load failed (null = fine so far)
  bool _loading = false;
  Timer? _retry; // runs only while the home couldn't be loaded
  List<HomeRail> _rails = const [];
  _Zone _zone = _Zone.rails;
  int _rail = 0;
  final Map<int, int> _item = {}; // rail index -> focused item index

  @override
  void initState() {
    super.initState();
    setFullscreen(true);
    PadDispatch.add(_onPad);
    FlagService.register(this, 'bp-home', widget.baseUrl, _flagInfo);
    RemoteControl.opener = _remoteOpen;
    unawaited(RemoteControl.start(widget.baseUrl));
    _load();
    if (widget.initialData == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
    }
  }

  @override
  void dispose() {
    PadDispatch.remove(_onPad);
    FlagService.unregister(this);
    if (RemoteControl.opener == _remoteOpen) RemoteControl.opener = null;
    _retry?.cancel();
    _focus.dispose();
    super.dispose();
  }

  /// For a flag: the highlighted tile, plus the hero (movie, trailer, time).
  Map<String, Object?> _flagInfo() {
    final rail = _rails.isEmpty ? null : _rails[_rail];
    final m = rail == null || rail.isFranchises || rail.movies.isEmpty
        ? null
        : rail.movies[_itemOf(_rail)];
    return {
      'movie_id': m?.id,
      'movie_title': m?.title,
      'rail': rail?.title,
      ...?_heroKey.currentState?.flagInfo(),
    };
  }

  /// Loads the home, and keeps trying until it works: a server that was slow
  /// or restarting at startup left the app on an error screen until it was
  /// closed and reopened (2026-12-27).
  Future<void> _load() async {
    if (_loading) return; // one request at a time - don't pile onto a slow server
    _loading = true;
    _retry?.cancel();
    if (_error != null) setState(() {}); // show that it's trying
    try {
      final data = widget.initialData ?? await _api.getHome();
      final tv = await _tv();
      if (!mounted) return;
      setState(() {
        _error = null;
        _data = data;
        _rails = _railsOf(data, tv);
        _zone = _rails.isEmpty ? _Zone.hero : _Zone.rails;
      });
      _replayScriptedKeys();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
      // Not while something is open over home: a movie started by remote
      // control must not have the home (and its trailers) load underneath it.
      _retry = Timer.periodic(const Duration(seconds: 5), (_) {
        if (ModalRoute.of(context)?.isCurrent ?? true) _load();
      });
    } finally {
      _loading = false;
    }
  }

  /// The TV rows' data, fetched beside the home (best-effort: an older server
  /// or a failed call just means no TV rows).
  Future<(List<Show>, List<UpNext>)> _tv() async {
    final r = await Future.wait([_api.getShows(), _api.getShowsUpNext()]);
    return (r[0] as List<Show>, r[1] as List<UpNext>);
  }

  List<HomeRail> _railsOf(HomeData data, (List<Show>, List<UpNext>) tv) {
    final rails = data.rails.where((r) => r.movies.isNotEmpty).toList();
    // Up Next (TV) right after Continue Watching (or first).
    if (tv.$2.isNotEmpty) {
      final at = rails.indexWhere((r) => r.key == 'continue') + 1;
      rails.insert(at, HomeRail(key: 'upnext', title: 'Up Next', movies: const [], upNext: tv.$2));
    }
    // Disney+-style Franchises row: right after Continue Watching (or
    // first when there's nothing to continue).
    if (data.collections.isNotEmpty) {
      final at = rails.indexWhere((r) => r.key == 'continue') + 1;
      rails.insert(
          at,
          HomeRail(
              key: 'franchises',
              title: 'Franchises',
              movies: const [],
              franchises: data.collections));
    }
    // TV Shows right after Franchises (or after Up Next / Continue Watching).
    if (tv.$1.isNotEmpty) {
      var at = rails.indexWhere((r) => r.key == 'franchises') + 1;
      if (at == 0) {
        at = [rails.indexWhere((r) => r.key == 'upnext'),
              rails.indexWhere((r) => r.key == 'continue')]
            .reduce((a, b) => a > b ? a : b) + 1;
      }
      rails.insert(at, HomeRail(key: 'shows', title: 'TV Shows', movies: const [], shows: tv.$1));
    }
    return rails;
  }

  /// Quietly re-read the rows after a page closes — the home loaded once at
  /// start, so Continue Watching, new movies and re-matches never showed
  /// until a restart. The hero keeps its own list (no trailer interruption);
  /// focus stays on the same row and movie even if rows appear or shift.
  Future<void> _refreshRails() async {
    try {
      final fresh = await _api.getHome();
      final tv = await _tv();
      if (!mounted || _rails.isEmpty) return;
      final rail = _rails[_rail.clamp(0, _rails.length - 1)];
      final key = rail.key;
      final movieId = rail.movies.isEmpty
          ? (rail.isShows
              ? rail.shows[_itemOf(_rail)].id
              : rail.isUpNext ? rail.upNext[_itemOf(_rail)].show.id : null)
          : rail.movies[_itemOf(_rail)].id;
      final item = _itemOf(_rail);
      setState(() {
        _rails = _railsOf(fresh, tv);
        if (_rails.isEmpty) return;
        final r = _rails.indexWhere((x) => x.key == key);
        _item.clear();
        _rail = r < 0 ? _rail.clamp(0, _rails.length - 1) : r;
        final rr = _rails[_rail];
        final ids = rr.isShows
            ? rr.shows.map((x) => x.id).toList()
            : rr.isUpNext
                ? rr.upNext.map((x) => x.show.id).toList()
                : rr.movies.map((x) => x.id).toList();
        if (ids.isNotEmpty) {
          final i = ids.indexOf(movieId ?? -1);
          _item[_rail] = i >= 0 ? i : item.clamp(0, ids.length - 1);
        }
      });
    } catch (_) {
      // best effort — the old rows stay
    }
  }

  Future<void> _checkUpdate() async {
    final info = await UpdateService.checkForUpdate(widget.baseUrl);
    if (!mounted || info == null) return;
    // The fullscreen reel's native video sits above every Flutter widget —
    // step it aside or the dialog opens behind it.
    final hero = _heroKey.currentState;
    await hero?.pauseForPage();
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (_) => UpdateDialog(baseUrl: widget.baseUrl, info: info),
    );
    hero?.resumeAfterPage();
    _focus.requestFocus();
  }

  /// Web preview only: `?bp=1&keys=down,down,right,up,back` replays those
  /// presses after load (one every 1.2 s), so layout and navigation can be
  /// checked from screenshots without typing into the browser.
  Future<void> _replayScriptedKeys() async {
    if (!kIsWeb) return;
    final keys = Uri.base.queryParameters['keys'];
    if (keys == null || keys.isEmpty) return;
    final actions = <String, VoidCallback>{
      'up': _up,
      'down': _down,
      'left': () => _sideways(-1),
      'right': () => _sideways(1),
      'enter': _select,
      'back': _back,
    };
    await Future<void>.delayed(const Duration(seconds: 3));
    for (final k in keys.split(',')) {
      if (!mounted) return;
      actions[k.trim().toLowerCase()]?.call();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
  }

  bool _isWide(HomeRail r) =>
      r.isFranchises ||
      r.isUpNext ||
      (r.movies.isNotEmpty && r.movies.first.resumePosition != null);

  double _rowHeight(HomeRail r) => r.isFranchises
      ? _franchiseRow
      : (_isWide(r) ? _wideRow : _posterRow);

  int _itemOf(int rail) => _item[rail] ?? 0;

  /// Once the user starts moving through the rails, the hero follows the
  /// highlighted movie; going up to the hero hands it back to the rotation.
  void _syncHero() {
    final hero = _heroKey.currentState;
    if (hero == null) return;
    if (_zone == _Zone.hero || _rails.isEmpty) {
      hero.follow(null);
    } else if (_rails[_rail].isFranchises || _rails[_rail].isTv) {
      // Franchise tiles leave the hero as it is: no trailer swap right as a
      // franchise page opens (see BpHero.pauseForPage).
    } else {
      hero.follow(_rails[_rail].movies[_itemOf(_rail)]);
    }
  }

  // ── Navigation ─────────────────────────────────────────────────────────────

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowUp) {
      _up();
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _down();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _sideways(-1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _sideways(1);
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.select) {
      if (e is KeyDownEvent) _select();
    } else if (k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.backspace ||
        k == LogicalKeyboardKey.goBack) {
      if (e is KeyDownEvent) _back();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// The controller, while big picture itself has focus (a menu, dialog or
  /// pushed page above it gets ordinary focus navigation from PadDispatch).
  /// D-pad/stick move, A selects, B/View back, Start opens the menu.
  bool _onPad(PadButton b) {
    // "Am I the screen on top", NOT "do I hold keyboard focus": an overlay
    // (NVIDIA Alt+Z) takes the view's keyboard focus and Windows hands the
    // window back without it — the pad went dead until an alt-tab
    // (2026-10-01, foreground logged on ELKO). Take focus back as we go.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    if (_data == null) {
      // Couldn't load (yet): A tries again now, B / Start open the menu.
      if (_error == null) return false;
      if (b == PadButton.a) {
        _load();
      } else if (b == PadButton.b || b == PadButton.start) {
        _openMenu();
      }
      return true;
    }
    if (!_focus.hasPrimaryFocus) _focus.requestFocus();
    switch (b) {
      case PadButton.up:
        _up();
      case PadButton.down:
        _down();
      case PadButton.left:
        _sideways(-1);
      case PadButton.right:
        _sideways(1);
      case PadButton.a:
        _select();
      case PadButton.b:
        _back();
      case PadButton.start:
        _openMenu();
      case PadButton.y:
        _openSearch();
      default:
        return false;
    }
    return true;
  }

  void _up() {
    if (_zone == _Zone.hero) return;
    if (_rail == 0) {
      if (_data?.featured.isNotEmpty ?? false) setState(() => _zone = _Zone.hero);
    } else {
      setState(() => _rail--);
    }
    _syncHero();
  }

  void _down() {
    if (_zone == _Zone.hero) {
      if (_rails.isNotEmpty) setState(() => _zone = _Zone.rails);
    } else if (_rail < _rails.length - 1) {
      setState(() => _rail++);
    }
    _syncHero();
  }

  void _sideways(int dir) {
    if (_zone == _Zone.hero) {
      _heroKey.currentState?.advance(dir);
      return;
    }
    if (_rails.isEmpty) return; // home hasn't loaded
    final n = _rails[_rail].length;
    final next = (_itemOf(_rail) + dir).clamp(0, n - 1);
    if (next != _itemOf(_rail)) setState(() => _item[_rail] = next);
    _syncHero();
  }

  void _select() {
    if (_data == null) {
      if (_error != null) _load(); // try again now
      return;
    }
    if (_zone == _Zone.hero) {
      final m = _heroKey.currentState?.current;
      if (m != null) _openMovie(m);
    } else if (_rails.isNotEmpty) {
      final rail = _rails[_rail];
      if (rail.isFranchises) {
        _openFranchise(rail.franchises[_itemOf(_rail)]);
      } else if (rail.isShows) {
        _openShow(rail.shows[_itemOf(_rail)]);
      } else if (rail.isUpNext) {
        final u = rail.upNext[_itemOf(_rail)];
        _openShow(u.show, playEpisodeId: u.episode.id);
      } else {
        _openMovie(rail.movies[_itemOf(_rail)]);
      }
    }
  }

  void _back() {
    if (_zone == _Zone.hero) {
      if (_rails.isNotEmpty) setState(() => _zone = _Zone.rails);
      _syncHero();
    } else if (_rail > 0) {
      setState(() => _rail = 0); // Back jumps to the top rail first
      _syncHero();
    } else {
      _openMenu();
    }
  }

  // Pushed pages aren't big picture screens yet: Esc/Backspace pops them so the
  // keyboard (and soon the controller) can always get back.
  /// Every page opened from home goes through here: the hero's trailer video
  /// leaves the screen and stops BEFORE the page transition starts, and comes
  /// back when the page closes.
  Future<void> _pushPage(Route<void> route) async {
    final hero = _heroKey.currentState;
    await hero?.pauseForPage();
    if (!mounted) return;
    await Navigator.of(context).push(route);
    if (!mounted) return;
    hero?.resumeAfterPage();
    _focus.requestFocus();
    unawaited(_data == null ? _load() : _refreshRails());
  }

  Future<void> _push(Widget page) async {
    await _pushPage(MaterialPageRoute(
      builder: (ctx) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(ctx).maybePop(),
          const SingleActivator(LogicalKeyboardKey.goBack): () =>
              Navigator.of(ctx).maybePop(),
        },
        child: Focus(autofocus: true, child: page),
      ),
    ));
  }

  /// Remote control: close whatever's open back to home, then open the movie
  /// / show page in auto-play mode (so saved picks, resume and Up Next all
  /// apply), and answer once the player is actually running.
  Future<RemoteReply> _remoteOpen(String action, Map<String, dynamic> a) async {
    final home = ModalRoute.of(context);
    if (home != null && !home.isCurrent) {
      Navigator.of(context).popUntil((r) => r == home);
      // Let the old player close (its mpv quits) before the next one starts.
      await Future<void>.delayed(const Duration(milliseconds: 800));
    }
    if (!mounted) return {'ok': false, 'error': 'NOT STARTED: home screen closed'};
    final fromStart = a['from_start'] == true;
    if (action == 'play_movie') {
      final d = await _api.getMovieDetail((a['movie_id'] as num).toInt());
      if (!mounted) return {'ok': false, 'error': 'NOT STARTED: home screen closed'};
      unawaited(_pushPage(MaterialPageRoute(
        builder: (_) => BpMovieScreen(
          movie: d.movie,
          baseUrl: widget.baseUrl,
          autoPlay: true,
          autoFileId: (a['file_id'] as num?)?.toInt(),
          autoFromStart: fromStart,
        ),
      )));
    } else {
      final d = await _api.getShow((a['show_id'] as num).toInt());
      if (!mounted) return {'ok': false, 'error': 'NOT STARTED: home screen closed'};
      unawaited(_pushPage(MaterialPageRoute(
        builder: (_) => BpShowScreen(
          baseUrl: widget.baseUrl,
          show: d.show,
          playEpisodeId: (a['episode_id'] as num).toInt(),
          playFromStart: fromStart,
        ),
      )));
    }
    final ok = await RemoteControl.waitForPlayback(
        () => playerReady() && playerDuration() > 0);
    if (!ok) {
      return {'ok': false, 'error': 'NOT STARTED: the player did not start within 30 s'};
    }
    return {'ok': true, ...RemoteControl.currentStatus()};
  }

  // The big picture movie page handles its own keys/controller and focus.
  Future<void> _openMovie(Movie m) async {
    await _pushPage(MaterialPageRoute(
      builder: (_) => BpMovieScreen(movie: m, baseUrl: widget.baseUrl),
    ));
  }

  Future<void> _openShow(Show s, {int? playEpisodeId}) async {
    await _pushPage(MaterialPageRoute(
      builder: (_) =>
          BpShowScreen(baseUrl: widget.baseUrl, show: s, playEpisodeId: playEpisodeId),
    ));
  }

  Future<void> _openFranchise(Franchise f) async {
    await _pushPage(MaterialPageRoute(
      builder: (_) => BpCollectionScreen(baseUrl: widget.baseUrl, franchise: f),
    ));
  }

  Future<void> _openSearch() async {
    await _pushPage(MaterialPageRoute(
      builder: (_) => BpSearchScreen(baseUrl: widget.baseUrl),
    ));
  }

  Future<void> _openMenu() async {
    // Native reel video would cover the menu — step it aside first.
    final hero = _heroKey.currentState;
    await hero?.pauseForPage();
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => const _BpMenu(),
    );
    if (!mounted) return;
    // Pages the menu opens pause/resume the hero themselves ('exit' leaves
    // for good); nothing chosen → bring the hero back (default below).
    switch (choice) {
      case 'exit':
        await _heroKey.currentState?.pauseForPage();
        await setFullscreen(false);
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => LibraryScreen(baseUrl: widget.baseUrl),
          settings: const RouteSettings(name: 'library'),
        ));
      case 'settings':
        await _push(const SettingsScreen());
      case 'tracks':
        await _push(BpTrackManager(baseUrl: widget.baseUrl));
      case 'quit':
        await quitApp();
      default:
        hero?.resumeAfterPage();
        _focus.requestFocus();
    }
  }

  // ── Layout ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: 1920,
              height: 1080,
              child: ClipRect(child: _canvas()),
            ),
          ),
        ),
      ),
    );
  }

  Widget _canvas() {
    if (_error != null) return _loadFailed();
    final data = _data;
    if (data == null) {
      return const ColoredBox(
        color: NasColors.bg,
        child: Center(child: CircularProgressIndicator(color: NasColors.amber)),
      );
    }
    if (data.featured.isEmpty && _rails.isEmpty) {
      return _message('No movies yet — run a library scan on the server.');
    }
    final heroFocused = _zone == _Zone.hero;
    NasColors.festive = data.isChristmas; // red accent + snow in season
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: NasColors.bg),
        if (data.featured.isNotEmpty)
          BpHero(
            key: _heroKey,
            featured: data.featured,
            baseUrl: widget.baseUrl,
            fullscreen: heroFocused,
          ),
        // Christmas season: snow over the hero backdrop, under the rows.
        if (data.isChristmas) const Snowfall(),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: heroFocused ? 0 : 1,
          child: IgnorePointer(ignoring: heroFocused, child: _railsLayer()),
        ),
        // Discoverable shortcuts, top-right (hidden in the fullscreen hero).
        Positioned(
          top: 44,
          right: 90,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: heroFocused ? 0 : 1,
            child: const PadHints([
              (PadGlyph.y, 'Search'),
              (PadGlyph.menu, 'Menu'),
            ], size: 30, fontSize: 20),
          ),
        ),
      ],
    );
  }

  /// Rails from y=540. The focused rail always sits in that top slot and the
  /// rest scroll up under it (Roku fixedFocus); rails above it fade away so
  /// the hero info stays clean. Only a window of rails is built.
  Widget _railsLayer() {
    var offset = 0.0;
    for (int r = 0; r < _rail; r++) {
      offset += _rowHeight(_rails[r]) + _railGap;
    }
    final children = <Widget>[];
    var top = _railsTop - offset;
    for (int r = 0; r < _rails.length; r++) {
      final h = _rowHeight(_rails[r]);
      if (r >= _rail - 1 && r <= _rail + 2) {
        children.add(AnimatedPositioned(
          key: ValueKey('rail$r'),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          left: 0,
          width: 1920,
          top: top,
          height: h,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: r < _rail ? 0 : 1,
            child: _railRow(r),
          ),
        ));
      }
      top += h + _railGap;
    }
    return Stack(clipBehavior: Clip.none, children: children);
  }

  Widget _railRow(int r) {
    final rail = _rails[r];
    final wide = _isWide(rail);
    final tileW = wide ? _wideW : _posterW;
    final focusedItem = _itemOf(r);
    final railFocused = _zone == _Zone.rails && r == _rail;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: _left,
          top: 0,
          child: Text(
            rail.title,
            style: const TextStyle(
              color: NasColors.text,
              fontSize: 32,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        // The focused tile stays in the left slot; the row slides under it.
        AnimatedPositioned(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          left: _left - focusedItem * (tileW + _tileGap),
          top: _titleH,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < rail.franchises.length; i++) ...[
                if (i > 0) const SizedBox(width: _tileGap),
                BpFranchiseTile(
                  franchise: rail.franchises[i],
                  focused: railFocused && i == focusedItem,
                  onTap: () {
                    setState(() {
                      _zone = _Zone.rails;
                      _rail = r;
                      _item[r] = i;
                    });
                    _openFranchise(rail.franchises[i]);
                  },
                ),
              ],
              for (int i = 0; i < rail.shows.length; i++) ...[
                if (i > 0) const SizedBox(width: _tileGap),
                _BpTile(
                  url: rail.shows[i].posterUrl(size: 'w500'),
                  title: rail.shows[i].title,
                  wide: false,
                  focused: railFocused && i == focusedItem,
                  onTap: () {
                    setState(() {
                      _zone = _Zone.rails;
                      _rail = r;
                      _item[r] = i;
                    });
                    _openShow(rail.shows[i]);
                  },
                ),
              ],
              for (int i = 0; i < rail.upNext.length; i++) ...[
                if (i > 0) const SizedBox(width: _tileGap),
                _BpTile(
                  url: rail.upNext[i].episode.stillUrl(size: 'w780') ??
                      rail.upNext[i].show.backdropUrl(size: 'w780'),
                  title: '${rail.upNext[i].show.title} · ${rail.upNext[i].episode.code}',
                  progress: rail.upNext[i].episode.progress,
                  wide: true,
                  focused: railFocused && i == focusedItem,
                  onTap: () {
                    setState(() {
                      _zone = _Zone.rails;
                      _rail = r;
                      _item[r] = i;
                    });
                    final u = rail.upNext[i];
                    _openShow(u.show, playEpisodeId: u.episode.id);
                  },
                ),
              ],
              for (int i = 0; i < rail.movies.length; i++) ...[
                if (i > 0) const SizedBox(width: _tileGap),
                _BpTile(
                  url: wide
                      ? rail.movies[i].backdropUrl(size: 'w780')
                      : rail.movies[i].posterUrl(size: 'w500'),
                  title: rail.movies[i].title,
                  progress: rail.movies[i].progress,
                  wide: wide,
                  focused: railFocused && i == focusedItem,
                  onTap: () {
                    setState(() {
                      _zone = _Zone.rails;
                      _rail = r;
                      _item[r] = i;
                    });
                    _openMovie(rail.movies[i]);
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// The home couldn't be loaded; [_load] keeps trying behind this.
  Widget _loadFailed() => ColoredBox(
        color: NasColors.bg,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: _loading
                    ? const CircularProgressIndicator(color: NasColors.amber)
                    : null,
              ),
              const SizedBox(height: 36),
              Text(
                _error is TimeoutException
                    ? 'The server is slow to answer right now.'
                    : 'Could not load the library:\n$_error',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 36),
              ),
              const SizedBox(height: 14),
              const Text(
                'Still trying. Your movies will show up here by themselves.',
                textAlign: TextAlign.center,
                style: TextStyle(color: NasColors.muted, fontSize: 28),
              ),
              const SizedBox(height: 44),
              const PadHints([
                (PadGlyph.a, 'Try now'),
                (PadGlyph.menu, 'Menu'),
              ], size: 34, fontSize: 24),
            ],
          ),
        ),
      );

  Widget _message(String text) => ColoredBox(
        color: NasColors.bg,
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: NasColors.muted, fontSize: 32),
          ),
        ),
      );
}

/// A rail tile: 200x300 poster + two-line title, or (Continue Watching) a
/// 480x270 backdrop card with an amber progress bar + one-line title.
class _BpTile extends StatelessWidget {
  const _BpTile({
    required this.url,
    required this.title,
    this.progress,
    required this.wide,
    required this.focused,
    required this.onTap,
  });

  final String? url;
  final String title;
  final double? progress;
  final bool wide;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final w = wide ? _wideW : _posterW;
    final h = wide ? _wideH : _posterH;
    final url = this.url;
    final progress = this.progress;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: w,
        child: Column(
          crossAxisAlignment:
              wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            AnimatedScale(
              duration: const Duration(milliseconds: 150),
              scale: focused ? 1.06 : 1.0,
              child: Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2046),
                  border: Border.all(
                    color: focused ? Colors.white : Colors.transparent,
                    width: 4,
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (url != null)
                      Image.network(url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink()),
                    if (wide && progress != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 8,
                        child: ColoredBox(
                          color: const Color(0xB0000000),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progress,
                            child: ColoredBox(color: NasColors.accent),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: wide ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              textAlign: wide ? TextAlign.start : TextAlign.center,
              style: TextStyle(
                color: focused ? Colors.white : NasColors.text,
                fontSize: wide ? 28 : 22,
                fontWeight: focused ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Back on home: leave big picture, Track Manager, Settings, or quit.
class _BpMenu extends StatelessWidget {
  const _BpMenu();

  @override
  Widget build(BuildContext context) {
    Widget option(String value, IconData icon, String label,
            {bool autofocus = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TextButton.icon(
            autofocus: autofocus,
            onPressed: () => Navigator.pop(context, value),
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              foregroundColor: NasColors.text,
            ).copyWith(
              backgroundColor: WidgetStateProperty.resolveWith((s) =>
                  s.contains(WidgetState.focused)
                      ? NasColors.accent.withValues(alpha: 0.22)
                      : null),
            ),
            icon: Icon(icon, size: 26),
            label: Text(label, style: const TextStyle(fontSize: 20)),
          ),
        );
    return Dialog(
      backgroundColor: NasColors.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              option('exit', Icons.desktop_windows_outlined, 'Exit Big Picture',
                  autofocus: true),
              option('tracks', Icons.graphic_eq, 'Track Manager'),
              option('settings', Icons.settings_outlined, 'Settings'),
              option('quit', Icons.power_settings_new, 'Quit NASCinema'),
            ],
          ),
        ),
      ),
    );
  }
}
