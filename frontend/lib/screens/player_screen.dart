import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/movie_file.dart';
import '../models/player_info.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/awake.dart';
import '../services/cast/cast_device.dart';
import '../services/cast_actions.dart';
import '../services/cast_controller.dart';
import '../services/flag_service.dart';
import '../services/fullscreen.dart' show quitApp;
import '../services/mpv/player_ui.dart';
import '../services/mpv/stuck_drops.dart';
import '../services/mpv/subtitle_menu.dart';
import '../services/mpv/subtitle_timing_box.dart';
import '../services/gamepad/pad_dispatch.dart';
import '../services/mpv/skip_intro_box.dart';
import '../services/remote/remote_control.dart';
import '../theme/app_theme.dart';
import '../widgets/pad_hints.dart';
import 'big_picture/bp_hero.dart' show bpLogoOver;
import 'big_picture/bp_still_watching.dart';
import 'big_picture/bp_subtitle_search.dart';
import 'cast_picker.dart';
import 'player/player_view.dart';
import 'player/scrubber.dart';

/// What a show page hands the player for the next episode.
/// What plays after this title — a show page hands over the next episode, a
/// movie page the next film (franchise, else something like it). Drives the
/// Up Next screen and the in-place handoff.
class UpNextInfo {
  const UpNextInfo({
    required this.fileId,
    required this.title,
    required this.heading,
    this.subtitle = '',
    this.reason = '',
    this.backdropUrl,
    this.logoUrl,
    this.versions = const [],
    this.onStart,
    this.name,
    this.meta = '',
    this.overview,
    this.autoPlay = true,
    this.subtitleTrack,
    this.externalSubtitle,
  });

  final int fileId;
  final String title; // the player's title line once it plays
  final String heading; // big name on the Up Next screen (the logo's fallback)
  final String subtitle; // small line under the logo: "SEASON 1 · EPISODE 5" / "1994 · Comedy, Family"
  final String? name; // the episode's title, on its own line (null for movies)
  final String meta; // "22 min · Aired Aug 5, 1998" / "2h 7m · PG-13"
  final String? overview; // the synopsis (3 lines max)
  final String reason; // "Next in Jurassic Park" / "Because you watched …"
  final String? backdropUrl;
  final String? logoUrl;
  final List<MovieFile> versions;
  // Called when it actually starts (not when it's merely offered).
  final void Function()? onStart;
  // Episodes roll on after the countdown; a movie waits on the Up Next
  // screen for A (Matt, 2026-10-26: movie → movie should ask first).
  final bool autoPlay;
  // Its own subtitle choice, as on [PlayerScreen]. A null track leaves the
  // player on what was showing (an embedded pick carries over by itself).
  final int? subtitleTrack;
  final String? externalSubtitle;
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.fileId,
    required this.baseUrl,
    required this.title,
    this.audioTrack,
    this.subtitleTrack,
    this.startAt,
    this.versions = const [],
    this.externalSubtitle,
    this.popOnEnd = false,
    this.backdropUrl,
    this.upNext,
    this.onSubtitleDownloaded,
    this.onBackTo,
  });

  final int fileId;
  final String baseUrl;
  final String title;
  // Picked before Play (mpv ids; subtitle 0 = off; null = file default).
  final int? audioTrack;
  final int? subtitleTrack;
  // Overrides the saved resume point when set.
  final double? startAt;
  // The movie's versions — enables ▼ / the Versions button to switch files
  // mid-movie at the same timestamp.
  final List<MovieFile> versions;
  // A downloaded subtitle (sidecar id) picked before Play — loaded at start.
  // '' = picked "no downloaded one": don't bring back the last one used.
  final String? externalSubtitle;

  /// TV episodes: at the end of the file, save it as watched and close with
  /// the result 'ended' so the show page can start the next episode. Movies
  /// leave this off (the player holds the last frame).
  final bool popOnEnd;

  /// Its picture, behind "Still watching?". The ones after it bring their own.
  final String? backdropUrl;

  /// What plays next (null = nothing). On the native player: ~20 s before the
  /// end the video shrinks to a corner over a fullscreen Up Next screen (A play
  /// now · B cancel · Y back to fullscreen), and at the end the next title
  /// loads in place — no close, no bounce back to the page.
  final Future<UpNextInfo?> Function()? upNext;

  /// A subtitle was found online while watching: the file playing and the
  /// subtitle's id, for the page to remember with that title.
  final void Function(int fileId, String subtitle)? onSubtitleDownloaded;

  /// "Still watching?" went back to an earlier episode of this run: the page
  /// has to count on from that one.
  final void Function(int fileId)? onBackTo;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  // Which screen owns the player seam's hooks (a replaced screen's dispose
  // must not clear its successor's).
  static Object? _hooksOwner;
  late int _fileId = widget.fileId; // changes when you switch versions
  late String _title = widget.title; // and with the next episode
  late List<MovieFile> _versions = widget.versions;
  String? _mode;
  String? _reason;
  String? _error;
  Widget? _player;
  bool _bannerVisible = true;

  String _playUrl = '';
  bool _isHls = false;
  // Anchors the player subtree's identity across layout changes — its state
  // (and the native mpv process behind it) must never be recreated by a
  // sibling appearing/disappearing.
  final _playerHost = GlobalKey();
  // App-level Chromecast controller (survives navigation). Web → no-op stub.
  late final CastController _cast;

  // Stats for nerds: probed source facts (from the backend) + live client-side
  // playback facts (from the player engine), toggled by the info button.
  Map<String, dynamic> _source = const {};
  Map<String, String> _clientStats = const {};
  bool _statsVisible = false;

  // Native renderer: force lossless audio passthrough (bitstream to the AVR).
  static const _passthroughPrefKey = 'force_passthrough';
  bool _forcePassthrough = false;

  // The wired desktop renderer (ELKO) — the only libmpv direct-play client.
  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux);

  // Native mpv leg: video is full-bleed and mpv's on-video OSC is the control
  // surface; the Flutter chrome (bars/scrubber) stays out of the way. The
  // Flutter-only features live on hotkeys: Esc back · C subs · I stats ·
  // P audio settings · F fullscreen.
  bool get _nativeVideo =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  double _position = 0;
  double _duration = 0;
  bool _paused = true;
  double _volume = 1;
  bool _muted = false;
  List<double> _buffered = const [];
  List<List<double>> _cached = const [];
  List<Map<String, dynamic>> _subs = [];
  String? _activeSub;
  double _subOffset = 0;
  bool _syncMode = false;
  Timer? _offsetSave;
  Timer? _poll;
  Timer? _cachePoll;
  Timer? _bannerTimer;

  // Resume: where to seek to + which subtitle to re-enable (from the backend),
  // applied once the player reports a duration. _saveTimer persists progress.
  double _resumePosition = 0;
  String? _resumeSubtitle;
  bool _resumeApplied = false;
  bool _endHandled = false; // popOnEnd fired once
  Timer? _saveTimer;

  // Desktop: player chrome hides after a few idle seconds (real-player feel),
  // reappears on mouse movement, and stays put while paused. The video area
  // Expands into the freed space — the native embed tracks the layout.
  bool _controlsVisible = true;
  Timer? _hideControls;

  // Remote control (Claude via ADMS house_cinema): this screen's hooks, a
  // sleep timer, and "stop when this one ends" (rides the Up Next cancel).
  RemotePlayerHooks? _remote;
  Timer? _sleepTimer;
  DateTime? _sleepAt;
  bool _stopAfterCurrent = false;

  void _pokeControls([_]) {
    if (!_isDesktop) return;
    // Native leg: mpv's OSC handles its own show/hide; the Flutter chrome is
    // gone entirely during playback — nothing to poke.
    if (_nativeVideo && _player != null) return;
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _hideControls?.cancel();
    _hideControls = Timer(const Duration(seconds: 3), () {
      if (mounted && !_paused && !_syncMode) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    PadDispatch.add(_onPad);
    _hooksOwner = this;
    setPlayerMessageHandler(_onPlayerMessage);
    setSubtitlesHandler(_openSubtitles);
    if (_nativeVideo) {
      _startUi();
      setPlayerPressHook(_uiPress);
    }
    setVersionsHandler(_versions.length > 1 ? _openVersions : null);
    FlagService.register(this, 'player', widget.baseUrl, () => {
          'kind': 'movie',
          'media_file_id': _fileId,
          'movie_title': _title,
          'position_seconds': _position,
          'mode': _mode,
          'source': _source,
          'reason': _reason,
          'paused': _paused,
          'client_stats': _clientStats,
        });
    _awake.touched(_thisEpisode(), widget.startAt ?? 0);
    _cast = context.read<CastController>();
    if (_nativeVideo) HardwareKeyboard.instance.addHandler(_screenKeys);
    _remote = RemotePlayerHooks(status: _remoteStatus, handle: _remoteHandle);
    RemoteControl.player = _remote;
    _load();
  }

  /// Hotkeys for the full-bleed native player (chrome is hidden; mpv's OSC
  /// covers transport, these cover the Flutter-side features).
  bool _screenKeys(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey;
    final leave = k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.backspace;
    if (_pressed(leave: leave)) return true;
    if (leave) {
      if (_asksOnClose()) return true;
      Navigator.of(context).pop();
      return true;
    }
    if (_player == null) return false;
    if (k == LogicalKeyboardKey.keyC) {
      _openSubsMenu();
      return true;
    }
    if (k == LogicalKeyboardKey.keyI) {
      if (!playerToggleNativeStats()) {
        setState(() => _statsVisible = !_statsVisible);
      }
      return true;
    }
    if (k == LogicalKeyboardKey.keyP) {
      _openAudioSettings();
      return true;
    }
    if (k == LogicalKeyboardKey.keyF) {
      playerToggleFullscreen();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    PadDispatch.remove(_onPad);
    if (_hooksOwner == this) {
      setPlayerMessageHandler(null);
      setSubtitlesHandler(null);
      setVersionsHandler(null);
      setPlayerPressHook(null);
      _hooksOwner = null;
    }
    FlagService.unregister(this);
    if (RemoteControl.player == _remote) RemoteControl.player = null;
    _sleepTimer?.cancel();
    _awakeAgain?.cancel();
    _saveProgress(); // capture the resume point on the way out
    _poll?.cancel();
    _cachePoll?.cancel();
    _timingIdle?.cancel();
    _ui?.dispose();
    if (_offsetSave?.isActive ?? false) {
      _offsetSave!.cancel(); // leaving right after a nudge: still save it
      ApiService(widget.baseUrl)
          .setSubtitleOffset(_fileId, _subOffset)
          .catchError((_) {});
    }
    _bannerTimer?.cancel();
    _saveTimer?.cancel();
    _hideControls?.cancel();
    if (_nativeVideo) HardwareKeyboard.instance.removeHandler(_screenKeys);
    removePlayerKeys();
    super.dispose();
  }

  /// The Versions menu (uosc), current one marked.
  void _openVersions() {
    playerOpenMenu({
      'type': 'nascinema_versions',
      'title': 'Versions',
      'items': [
        for (final v in _versions)
          {
            'title': v.label ?? v.filename,
            'hint': v.quality ?? '',
            'active': v.id == _fileId,
            'value': ['script-message', 'nascinema-version', '${v.id}'],
          },
      ],
    });
  }

  void _onPlayerMessage(List<String> args) {
    if (args.contains('nascinema-versions')) {
      _openVersions();
      return;
    }
    if (args.contains('nascinema-subsearch')) {
      unawaited(_searchSubtitles());
      return;
    }
    if (args.contains('nascinema-subtiming')) {
      _startTiming();
      return;
    }
    final track = args.indexOf('nascinema-subtrack');
    if (track >= 0 && track + 1 < args.length) {
      _chooseSubtitleTrack(args[track + 1]);
      return;
    }
    final i = args.indexOf('nascinema-version');
    if (i >= 0 && i + 1 < args.length) {
      final id = int.tryParse(args[i + 1]);
      if (id != null) _switchVersion(id);
    }
  }

  // The player's own screen (player_ui.dart): any press brings it up, up again
  // opens the panel with the cast and facts. mpv draws it: no setState here.
  PlayerUi? _ui;

  void _startUi() {
    final ui = _ui = PlayerUi(
      command: playerCommand,
      getProp: playerGetProp,
      store: playerStoreBitmap,
      loadPeople: () => ApiService(widget.baseUrl).getPlayerPeople(_fileId),
      onChanged: _introTick, // the Skip Intro box and the screen share a corner
      log: playerDiag,
    );
    ui.setInfo(PlayerInfo(title: _title));
    unawaited(_loadInfo());
  }

  Future<void> _loadInfo() async {
    final file = _fileId;
    final info = await ApiService(widget.baseUrl).getPlayerInfo(file);
    if (mounted && file == _fileId && info != null && info.title.isNotEmpty) _ui?.setInfo(info);
  }

  /// Something else has the picture, or the controller.
  bool get _uiBlocked =>
      _asking || _reopening || _pip || (_pipSync?.isActive ?? false) || // still sliding: it would be drawn for a small window
      _timing || _subSearching || _holdAtEnd || playerMenuOpen();

  void _uiPress() {
    if (_ui?.mode != PlayerUiMode.panel && !_uiBlocked) _ui?.show(at: playerSeekTarget());
  }

  void _uiTick() => _ui?.tick(
        position: playerSeekTarget() ?? _position,
        duration: _duration,
        paused: _paused,
        blocked: _uiBlocked || !playerReady() || _duration <= 0,
        skipIntro: _introPrompt,
        versions: _versions.length > 1,
      );

  /// The buttons that mean something else while it's up. False = the player's.
  bool _uiPad(PadButton b) {
    final ui = _ui;
    if (ui == null || !playerReady() || _uiBlocked) return false;
    if (ui.panelPad(b)) return true;
    switch (b) {
      case PadButton.up:
        ui.up ? ui.openPanel() : ui.show();
        return true;
      case PadButton.down when !ui.up:
        ui.show();
        return true;
      case PadButton.x || PadButton.y || PadButton.start:
        ui.hide(); // their menus come up in its place
        return false;
      default:
        return false;
    }
  }

  // Subtitles while watching (Y): a small list over the video (mpv draws it,
  // subtitle_menu.dart) and, from there, the full-screen online search.
  List<Map<dynamic, dynamic>> _subTracks = const [];
  bool _subSearching = false;

  Future<void> _openSubtitles() async {
    final list = await playerGetProp('track-list');
    if (!mounted) return;
    _subTracks = subtitleTracks(list);
    playerOpenMenu(subtitleMenu(_subTracks, delay: _subOffset));
  }

  void _chooseSubtitleTrack(String id) {
    final t = _subTracks.where((t) => '${t['id']}' == id).firstOrNull;
    if (t != null) _carryDelay(_subTracks, _delayKey(t));
    playerCommand(['set', 'sid', id]);
    _activeSub = t == null ? null : serverSubtitleId(t);
    _saveProgress();
  }

  /// The same search screen the show and movie pages use. It can't draw over
  /// the native video, so the movie pauses and steps aside while it's open,
  /// and comes back at the same frame - whether something was picked or not.
  Future<void> _searchSubtitles() async {
    if (_subSearching) return;
    _subSearching = true;
    final file = _fileId;
    final wasPlaying = !playerPaused();
    if (wasPlaying) playerSetProp('pause', true);
    playerSetOverlayOpen(true);
    try {
      final sub = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => BpSubtitleSearch(
            baseUrl: widget.baseUrl,
            fileId: file,
            title: _title,
            downloaded: _subs,
          ),
        ),
      );
      if (mounted && sub != null && file == _fileId) await _useSubtitle(file, sub);
    } finally {
      _subSearching = false;
      if (mounted) {
        playerSetOverlayOpen(false);
        if (wasPlaying) playerSetProp('pause', false);
      }
    }
  }

  // Timing (Y, Adjust timing): a strip along the top while the movie plays on.
  // A delay belongs to one subtitle: a download that needed 1.2 s must not
  // push the file's own track off when switching back to it.
  final _delays = <String, double>{}; // this file's, by _delayKey
  bool _timing = false;
  double _timingFrom = 0;
  Timer? _timingIdle;

  static String _delayKey(Map<dynamic, dynamic> t) =>
      serverSubtitleId(t) ?? '${t['id']}';

  void _carryDelay(List<Map<dynamic, dynamic>> tracks, String to) {
    final was = tracks.where(subtitleIsOn).firstOrNull;
    if (was == null) return; // they were off: the delay is still theirs
    final from = _delayKey(was);
    if (from == to) return;
    _delays[from] = _subOffset;
    _setDelay(_delays[to] ?? 0);
  }

  /// No setState: a Flutter frame under the video can drop one of its.
  void _setDelay(double seconds) {
    final v = double.parse(seconds.clamp(-60, 60).toStringAsFixed(1));
    if (v == _subOffset) return;
    _subOffset = v;
    playerSetSubtitleOffset(v);
    final file = _fileId;
    _offsetSave?.cancel();
    _offsetSave = Timer(const Duration(milliseconds: 600), () {
      ApiService(widget.baseUrl).setSubtitleOffset(file, v).catchError((_) {});
    });
  }

  void _startTiming() {
    _timing = true;
    _ui?.hide();
    _timingFrom = _subOffset;
    _drawTiming();
  }

  void _drawTiming() {
    playerCommand(['osd-overlay', subtitleTimingOverlayId, 'ass-events',
        subtitleTimingAss(_subOffset), 1920, 1080, 0, false]);
    _timingIdle?.cancel(); // left alone, it keeps the change and goes away
    _timingIdle = Timer(const Duration(seconds: 25), _endTiming);
  }

  void _endTiming() {
    if (!_timing) return;
    _timing = false;
    _timingIdle?.cancel();
    playerCommand(['osd-overlay', subtitleTimingOverlayId, 'none', '']);
  }

  void _timingPad(PadButton b) {
    switch (b) {
      case PadButton.left:
        _setDelay(_subOffset - 0.1);
      case PadButton.right:
        _setDelay(_subOffset + 0.1);
      case PadButton.lb:
        _setDelay(_subOffset - 0.5);
      case PadButton.rb:
        _setDelay(_subOffset + 0.5);
      case PadButton.a:
        return _endTiming();
      case PadButton.b:
        _setDelay(_timingFrom);
        return _endTiming();
      default:
        break;
    }
    _drawTiming();
  }

  Future<void> _useSubtitle(int file, Map<String, dynamic> sub) async {
    final id = '${sub['id']}';
    final tracks = subtitleTracks(await playerGetProp('track-list'));
    if (!mounted) return;
    final track = tracks.where((t) => serverSubtitleId(t) == id).firstOrNull;
    _carryDelay(tracks, id);
    if (track != null) {
      playerCommand(['set', 'sid', '${track['id']}']); // it's already loaded
    } else {
      playerAddSubtitle(Auth.instance.media('${widget.baseUrl}${sub['url']}'),
          'Downloaded: ${sub['release'] ?? sub['label'] ?? ''}',
          lang: '${sub['lang'] ?? 'und'}', select: true);
    }
    // No setState: a Flutter frame under the video can drop one of its.
    _subs = [..._subs.where((s) => s['id'] != id), sub];
    _activeSub = id;
    _saveProgress();
    widget.onSubtitleDownloaded?.call(file, id);
    playerShowText('Subtitles on');
  }

  /// An episode ended: load the next one into this same player (with an
  /// "Up next" notice), or close with 'ended' when there isn't one.
  // ── Up Next ─────────────────────────────────────────────────────────────
  UpNextInfo? _next; // fetched ~45 s before the end
  bool _nextAsked = false;
  bool _pip = false; // the video is in the corner, Up Next screen behind
  bool _keepFull = false; // Y: back to fullscreen, still auto-plays at the end
  // Set when the next title loads in place: for a moment mpv still reports
  // the OLD file's time (seconds from its end), which re-shrank the video
  // into Up Next for the new episode with "Starts in 999" (Whose Line S1E17,
  // 2026-10-17). Up Next + end checks wait until the new file reads near 0.
  DateTime? _handoffAt;
  // Skip Intro: the playing file's detected intro (server, from audio
  // fingerprints), whether the "press A" prompt is up, and the file whose
  // intro was already skipped (no re-prompt after rewinding into it).
  ({double start, double end})? _intro;
  bool _introPrompt = false;
  int? _introSkippedFor;
  double _pipAspect = 16 / 9; // the playing video's shape, for the corner box
  bool _upNextCancelled = false; // B: no auto-play; leave at the end
  bool _holdAtEnd = false; // ended on the Up Next screen, waiting for A / B
  Timer? _pipSync;

  // mpv's end-of-file only counts as "the end" this close to the duration;
  // anything earlier is the stream dying (see _onStall).
  static const _endSlack = 15.0;
  int _stallTries = 0;
  DateTime? _stallAt; // the last reconnect attempt
  DateTime? _stallSince; // the first drop of this outage (the give-up clock)
  bool _stallGaveUp = false;
  // Keep reconnecting this long before "press A" (a NAS reboot fits in it).
  static const _stallGiveUpAfter = Duration(minutes: 10);

  bool get _upNextAllowed =>
      widget.upNext != null && _nativeVideo && _duration > 120 && !_upNextCancelled;

  /// Called from the poll: fetch the next title early, shrink into the PIP
  /// for the last 20 s.
  void _upNextTick() {
    if (!_upNextAllowed || _asking) return;
    final left = _duration - _position;
    // Time jumped back out of the last 20 s (a rewind during the countdown):
    // full screen again, and ask again when we get back to the end.
    if (_pip && left > 30) {
      _next = null;
      _nextAsked = false;
      _setPip(false);
      return;
    }
    if (!_nextAsked && left <= 45) {
      _nextAsked = true;
      unawaited(_readPipAspect());
      widget.upNext!().then((n) {
        if (mounted) setState(() => _next = n);
      }).catchError((_) {});
    }
    if (_next != null && !_pip && !_keepFull && left <= 20 && left > 1) _setPip(true);
  }

  /// Animate the video into / out of the corner; the native window is
  /// re-glued every frame of the slide.
  void _setPip(bool on) {
    if (on) _ui?.hide();
    setState(() => _pip = on);
    _pipSync?.cancel();
    var n = 0;
    _pipSync = Timer.periodic(const Duration(milliseconds: 16), (t) {
      WidgetsBinding.instance.addPostFrameCallback((_) => playerSyncBounds());
      if (++n > 40) t.cancel();
    });
  }

  bool _starting = false; // the next one is on its way
  bool _startPaused = false;

  void _playNextNow() {
    final n = _next;
    if (n == null) return;
    // A again before the next one has loaded: he wants it paused.
    if (_starting) {
      _startPaused = !_startPaused;
      return;
    }
    _saveEnded();
    unawaited(_startNext(n));
  }

  /// This one played to its end: watched, if anyone is.
  void _saveEnded() {
    _awake.current
      ..duration = _duration
      ..subtitle = _activeSub;
    if (!_awake.dozing) ApiService(widget.baseUrl).saveProgress(_fileId, _duration, _activeSub);
  }

  // ── Still watching? ────────────────────────────────────────────────────
  // Episodes that roll on by themselves stop counting after a while without
  // a press (services/awake.dart). The first press after that asks where to
  // pick up; nothing was saved in between, so nothing is lost either way.
  final _awake = AwakeTracker<UpNextInfo>();
  bool _asking = false;

  late String? _backdrop = widget.backdropUrl; // of what's playing now

  RunEpisode<UpNextInfo> _thisEpisode([UpNextInfo? info]) => RunEpisode(
        fileId: _fileId,
        title: _title,
        info: info ??
            UpNextInfo(
                fileId: _fileId,
                title: _title,
                heading: _title,
                backdropUrl: _backdrop,
                versions: _versions),
      );

  bool _spotKept = false; // chosen and saved: closing must not save over it
  Timer? _awakeAgain;

  /// Every press goes through here first. True = it was the one that woke the
  /// question up, and does nothing else. [leave]: it was the one that closes.
  bool _pressed({bool leave = false}) {
    if (_asking) return true;
    if (_awake.dozing && !_holdAtEnd) {
      unawaited(_askWhere(_awake, closing: leave));
      return true;
    }
    if (!_awake.dozing) _touch(_position);
    return false;
  }

  void _touch(double at) {
    if (_awake.alone) {
      // Closing in the next few minutes still asks about the stretch before.
      _awakeAgain?.cancel();
      _awakeAgain = Timer(const Duration(minutes: 3), _awake.settled);
    }
    _awake.touched(_awake.current, at);
  }

  /// B out of the player. True = it asks first where to pick up next time,
  /// because a whole episode or more went by without a press.
  bool _asksOnClose() {
    final stretch = _awake.closing;
    if (stretch == null || _asking || _holdAtEnd) return _asking;
    unawaited(_askWhere(stretch, closing: true));
    return true;
  }

  Future<void> _askWhere(AwakeTracker<UpNextInfo> stretch, {required bool closing}) async {
    _asking = true;
    final api = ApiService(widget.baseUrl);
    final here = _awake.current, at = _position;
    playerSetProp('pause', true);
    // Space reaches the player's own keys too and would start it again.
    Timer(const Duration(milliseconds: 200), () {
      if (_asking) playerSetProp('pause', true);
    });
    playerSetOverlayOpen(true);
    var quit = false;
    try {
      final choice = await Navigator.of(context).push<StillWatchingChoice>(MaterialPageRoute(
        builder: (_) => BpStillWatching(
          closing: closing,
          now: here.title,
          nowAt: at,
          uncounted: stretch.dozing ? stretch.firstUncounted.title : null,
          touched: stretch.lastTouched.title,
          touchedAt: stretch.touchedAt,
          nowPicture: here.info?.backdropUrl,
          uncountedPicture: stretch.dozing ? stretch.firstUncounted.info?.backdropUrl : null,
          touchedPicture: stretch.lastTouched.info?.backdropUrl,
        ),
      ));
      if (!mounted) return;
      playerDiag('awake: back at ${_hms(at)} of "${here.title}": '
          '${choice == null ? 'close' : '${choice.spot.name}${choice.close ? ', close' : ''}'}');
      switch (choice?.spot) {
        case null || StillWatching.firstUncounted when choice?.close ?? true:
          break; // what's saved is already right: nothing since it stopped counting
        case StillWatching.keepGoing:
          for (final e in stretch.skipped) {
            await api.saveProgress(e.fileId, e.duration, e.subtitle);
          }
          _awake
            ..touched(here, at)
            ..settled();
          _saveProgress();
          if (!choice!.close) playerSetProp('pause', false);
        case StillWatching.firstUncounted:
          await _backTo(stretch.firstUncounted, null);
        case StillWatching.lastTouched:
          final to = stretch.lastTouched;
          _spotKept = true; // the 15 s save must not put this one back
          for (final e in stretch.countedAfterTouch) {
            await api.saveProgress(e.fileId, 0, e.subtitle);
          }
          if (choice!.close) {
            await api.saveProgress(to.fileId, stretch.touchedAt, to.subtitle);
          } else {
            await _backTo(to, stretch.touchedAt);
            _spotKept = false;
          }
        case null:
          break;
      }
      quit = choice?.quit ?? false;
      if (mounted && (choice?.close ?? true)) Navigator.of(context).pop('cancelled');
    } finally {
      _asking = false;
      if (mounted) playerSetOverlayOpen(false);
    }
    if (quit) {
      // Quitting ends the process at once: let the player close and save first.
      await Future<void>.delayed(const Duration(seconds: 1));
      await quitApp();
    }
  }

  Future<void> _backTo(RunEpisode<UpNextInfo> e, double? at) async {
    if (!mounted) return;
    await _startNext(e.info!, at: at);
    widget.onBackTo?.call(e.fileId);
  }

  void _cancelUpNext() {
    if (_holdAtEnd) {
      Navigator.of(context).pop('cancelled'); // already over: B leaves
      return;
    }
    _upNextCancelled = true;
    _setPip(false);
  }

  void _keepWatching() {
    if (_holdAtEnd) return; // nothing left to watch
    _keepFull = true;
    _setPip(false);
  }

  /// The title ended: hand over to the next one in place, or close with
  /// 'ended' (episodes / a cancelled Up Next), or hold the last frame.
  /// Nothing starts unless the Up Next screen was on screen first: an
  /// episode rolls on after its countdown; a movie (autoPlay off), or
  /// anything that ended before its countdown could show, waits there for A.
  Future<void> _onEnded() async {
    var next = _upNextCancelled ? null : _next;
    final counted = _pip || _keepFull; // the countdown was shown
    if (next == null && !_upNextCancelled && _nativeVideo && widget.upNext != null) {
      try {
        next = await widget.upNext!(); // short title — never got to the 45 s mark
      } catch (_) {}
    }
    if (!mounted) return;
    if (next != null && _nativeVideo) {
      if (next.autoPlay && counted) {
        playerDiag('end: up next "${next.title}" after the countdown');
        await _startNext(next, byItself: true);
      } else {
        playerDiag('end: holding on Up Next "${next.title}" for A');
        unawaited(_readPipAspect());
        setState(() {
          _next = next;
          _holdAtEnd = true;
        });
        if (!_pip) _setPip(true);
      }
    } else if (_upNextCancelled) {
      Navigator.of(context).pop('cancelled'); // B: no auto-play from the page either
    } else if (widget.popOnEnd) {
      Navigator.of(context).pop('ended');
    }
  }

  /// mpv reports end-of-file but we're nowhere near the end: the stream died.
  /// Scooby-Doo, 2026-10-21: the connection dropped, mpv played out its
  /// cache, hit "EOF" at ~0:55 — and the app marked the movie watched and
  /// started the next one with no Up Next screen. Never treat that as the
  /// end: save the real position and reopen the stream there.
  ///
  /// The Santa Clause, 2026-12-12: the old version seeked first — but mpv had
  /// already flagged its cache "eof", so the seek landed in the cache and hit
  /// the same fake end instantly; only the reload on try 2 worked, 20 s later.
  /// So: always reopen the file (a fresh connection), straight away, then
  /// 5 / 10 / 20 / 30 s apart (30 s from then on) for up to 10 minutes —
  /// only then stop and ask for A.
  void _onStall(double left) {
    final now = DateTime.now();
    if (_stallAt != null && now.difference(_stallAt!) < _stallWait(_stallTries)) return;
    _saveProgress(); // the real position, never the duration
    _stallSince ??= now;
    if (!_nativeVideo || now.difference(_stallSince!) > _stallGiveUpAfter) {
      if (!_stallGaveUp) {
        _stallGaveUp = true;
        playerDiag('stall: gave up at ${_hms(_position)} of ${_hms(_duration)} '
            'after $_stallTries tries');
        playerShowText('Lost the stream at ${_hms(_position)} — press A to try again', ms: 600000);
      }
      return;
    }
    _stallTries++;
    _stallAt = now;
    final at = (_position - 2).clamp(0.0, _duration);
    playerDiag('stall: end-of-file at ${_hms(_position)} of ${_hms(_duration)} '
        '(${left.toStringAsFixed(0)} s left) — reopen #$_stallTries from ${_hms(at)}');
    if (_stallTries > 1) playerShowText('Reconnecting…', ms: 8000);
    unawaited(playerRecover(at, reload: true));
  }

  // ── Stuck dropping frames ──────────────────────────────────────────────
  final _stuck = StuckDrops();
  bool _toScreen = false; // this mpv follows the screen's clock now
  bool _reopening = false; // a fresh mpv is on its way: nothing it says counts
  DateTime? _reopenedAt;
  int _reopens = 0;
  int _polls = 0;

  /// Once a second (the poll runs four times as often), and only while the
  /// film just plays: what's drawn over it can cost a frame by itself.
  void _dropsTick() {
    if (!_nativeVideo || ++_polls % 4 != 0) return;
    final calm = !_paused && playerReady() && !_uiBlocked && !(_ui?.up ?? false) && !_introPrompt &&
        playerSeekTarget() == null && _duration > 0 && _duration - _position > 60;
    if (!calm) return _stuck.reset();
    unawaited(playerGetProp('frame-drop-count').then((v) {
      if (mounted && v is num && _stuck.add(v.toInt())) unawaited(_toScreen ? _freshPlayer() : _followScreen());
    }));
  }

  /// First try, without interrupting anything: frames are shown by the
  /// screen's clock instead of the sound's. (Theory, 2027-01-01: film and
  /// screen run almost equally fast, so about once an hour the frames come due
  /// right on the edge of a refresh and keep missing it.) The sound is left
  /// alone, so a bitstream stays one.
  Future<void> _followScreen() async {
    _stuck.reset();
    _toScreen = true;
    playerDiag('drops: ${_now()}, stuck at about one a second, at ${_hms(_position)} of "$_title": '
        'following the screen');
    final before = await _syncState();
    playerSetProp('video-sync', 'display-vdrop');
    await Future<void>.delayed(const Duration(seconds: 15));
    if (mounted) playerDiag('drops: 15 s later: ${await _syncState()} (was $before)');
  }

  static String _now() => DateTime.now().toString().substring(0, 19);

  Future<String> _syncState() async => [
        for (final p in const [
          'frame-drop-count', 'mistimed-frame-count', 'vo-delayed-frame-count', 'display-sync-active',
          'estimated-display-fps', 'audio-params/format', 'avsync',
        ])
          '$p=${await playerGetProp(p)}'
      ].join(' ');

  /// It didn't help: a fresh mpv.
  Future<void> _freshPlayer() async {
    _stuck.reset();
    final now = DateTime.now(), last = _reopenedAt;
    // It didn't help, or it keeps coming back: a blip every few seconds would
    // be worse than the stutter.
    if (_reopening || _reopens >= 3 ||
        (last != null && now.difference(last) < const Duration(minutes: 10))) {
      return;
    }
    _reopening = true;
    _reopenedAt = now;
    _reopens++;
    final at = _position, offset = _subOffset;
    playerDiag('drops: ${_now()}, still stuck, at ${_hms(at)} of "$_title": a fresh player');
    _saveProgress();
    _resumeSubtitle = playerLastServerSubtitle() ?? ''; // the downloaded one that's on, if any
    try {
      if (!await playerReopen() || !mounted) return;
      _toScreen = false;
      for (var i = 0; i < 100 && playerCurrentTime() < at - 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!mounted) return;
      }
      await _loadSubs();
      if (!mounted) return;
      _subOffset = offset; // this one's own timing, which the server may not have
      playerSetSubtitleOffset(offset);
    } finally {
      _reopening = false;
    }
  }

  /// How long to wait after reconnect attempt [tries] before the next one.
  static Duration _stallWait(int tries) =>
      Duration(seconds: const [0, 5, 10, 20][tries.clamp(0, 3)] + (tries > 3 ? 10 : 0));

  /// Playing again well past a stall: forget it, so a later one gets fresh tries.
  void _clearStall() {
    if (_stallAt == null && !_stallGaveUp) return;
    if (_stallGaveUp || DateTime.now().difference(_stallAt!) > const Duration(seconds: 60)) {
      if (_stallGaveUp) playerShowText('', ms: 1);
      playerDiag('stall: playing again at ${_hms(_position)}');
      _stallTries = 0;
      _stallAt = null;
      _stallSince = null;
      _stallGaveUp = false;
    }
  }

  /// A start inside a distributor logo (MythBusters' FilmRise bumper, 0:00 to
  /// [startAt]) begins after it instead; later positions are left alone.
  static double _pastLogo(double at, double startAt) =>
      (startAt > 0 && at < startAt) ? startAt : at;

  static String _hms(double s) {
    final t = s.round();
    final m = (t ~/ 60) % 60, sec = t % 60;
    return '${t ~/ 3600}:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  /// Fullscreen behind the shrunken video: the next title's backdrop, its
  /// logo centred over its line (house rule), why it's next, the countdown.
  /// Laid out in 1920×1080 like the Big Picture pages; the video sits in
  /// the bottom-right (1110,520 – 720×405).
  Widget _upNextScreen(UpNextInfo n) {
    final secs = (_duration - _position).clamp(0.0, 999.0);
    final left = secs.ceil();
    final waits = !n.autoPlay || _holdAtEnd; // no countdown: A starts it
    final heading = Text(n.heading,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: const TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w800));
    const shadow = [Shadow(color: Color(0xCC000000), blurRadius: 12)];
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: 1920,
        height: 1080,
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: NasColors.bg),
          if (n.backdropUrl != null)
            Image.network(n.backdropUrl!,
                fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          // Solid behind the words, clearing toward the right; plus a fade
          // along the bottom so the hints and the corner video sit on dark.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xF70A0E27), Color(0xEB0A0E27), Color(0x990A0E27), Color(0x330A0E27)],
                stops: [0.0, 0.42, 0.68, 1.0],
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [Color(0xCC0A0E27), Color(0x000A0E27)],
              ),
            ),
          ),
          Positioned(
            left: 110,
            top: 110,
            width: 860,
            // One center line for the whole column — the logo's (house rule: a logo
            // centers over its line), so nothing sits on a second, left edge.
            child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
              const Text('UP NEXT',
                  style: TextStyle(
                      color: NasColors.amber, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 4)),
              const SizedBox(height: 24),
              bpLogoOver(
                logo: n.logoUrl == null
                    ? Align(alignment: Alignment.bottomCenter, child: heading)
                    : Image.network(n.logoUrl!,
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomCenter,
                        errorBuilder: (_, _, _) =>
                            Align(alignment: Alignment.bottomCenter, child: heading)),
                below: Text(n.subtitle.toUpperCase(),
                    style: const TextStyle(
                        color: Color(0xFFC9CFEA),
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3,
                        shadows: shadow)),
                logoHeight: 220,
                maxWidth: 820,
              ),
              if ((n.name ?? '').isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(n.name!,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        shadows: shadow)),
              ],
              if (n.meta.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(n.meta,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: NasColors.muted, fontSize: 26, shadows: shadow)),
              ],
              if ((n.overview ?? '').isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(n.overview!,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0xFFDDE2F5), fontSize: 27, height: 1.35, shadows: shadow)),
              ],
              if (n.reason.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(n.reason,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: NasColors.amber, fontSize: 27, fontWeight: FontWeight.w700, shadows: shadow)),
              ],
              const SizedBox(height: 36),
              if (waits)
                const Text('Press A to play',
                    style: TextStyle(
                        color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, shadows: shadow))
              else ...[
                Text('Starts in $left',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, shadows: shadow)),
                const SizedBox(height: 14),
                // Drains over the last 20 s (the poll ticks 4×/s; the animation
                // smooths the steps).
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    width: 520,
                    height: 6,
                    child: Stack(children: [
                      const ColoredBox(color: Color(0x33FFFFFF), child: SizedBox.expand()),
                      AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 260),
                        alignment: Alignment.centerLeft,
                        widthFactor: (secs / 20).clamp(0.0, 1.0),
                        child: const ColoredBox(color: NasColors.amber, child: SizedBox.expand()),
                      ),
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 36),
              PadHints([
                (PadGlyph.a, waits ? 'Play' : 'Play now'),
                if (!_holdAtEnd) (PadGlyph.y, 'Back to fullscreen'),
                (PadGlyph.b, _holdAtEnd ? 'Close' : 'Cancel'),
              ], size: 34, fontSize: 24),
            ]),
          ),
        ]),
      ),
    );
  }

  /// The corner video's box in 1920×1080 space: the picture's own shape
  /// (a 4:3 show gets a 4:3 box, not pillarbox bars) inside 720×405, pinned
  /// to the bottom-right corner.
  Rect get _pipRect {
    const maxW = 720.0, maxH = 405.0, right = 1830.0, bottom = 925.0;
    final a = _pipAspect > 0 ? _pipAspect : 16 / 9;
    final wide = a >= maxW / maxH;
    final w = wide ? maxW : maxH * a;
    final h = wide ? maxW / a : maxH;
    return Rect.fromLTWH(right - w, bottom - h, w, h);
  }

  Future<void> _readPipAspect() async {
    final a = await playerGetProp('video-params/aspect');
    if (a is num && a > 0 && mounted) setState(() => _pipAspect = a.toDouble());
  }

  /// [byItself]: nobody asked for it, the last one just ended. [at]: go back
  /// to this spot instead of the beginning.
  Future<void> _startNext(UpNextInfo next, {bool byItself = false, double? at}) async {
    _starting = true;
    _startPaused = false;
    try {
      final lang = await playerCurrentAudioLang();
      final p = await ApiService(widget.baseUrl).getPlay(next.fileId, client: 'native');
      if (!mounted) return;
      next.onStart?.call();
      _handoffAt = DateTime.now();
      final url = p.path ?? Auth.instance.media('${widget.baseUrl}${p.url}');
      playerLoadMedia(url, start: at ?? p.startAt, alang: lang, play: true); // past any logo
      if (_startPaused) playerSetProp('pause', true);
      _resumeSubtitle = next.externalSubtitle ?? p.resumeSubtitle;
      // The delay was the last episode's: mpv would keep it for this one.
      _endTiming();
      _delays.clear();
      if (_subOffset != 0) {
        _subOffset = 0;
        playerSetSubtitleOffset(0);
      }
      setState(() {
        _fileId = next.fileId;
        _title = next.title;
        _backdrop = next.backdropUrl;
        _activeSub = null; // the last episode's
        _versions = next.versions;
        _intro = p.intro;
        if (_introPrompt) _hideIntroBox(); // the box is mpv's — take it down
        _mode = p.mode;
        _reason = p.reason;
        _source = p.source;
        _position = 0;
        _duration = 0;
        _resumeApplied = true;
        _endHandled = false;
        _next = null;
        _nextAsked = false;
        _keepFull = false;
        _upNextCancelled = false;
        _holdAtEnd = false;
        _stallTries = 0;
        _stallAt = null;
        _stallSince = null;
        _stallGaveUp = false;
      });
      final ep = _thisEpisode(next);
      if (byItself) {
        _awake.rolled(ep);
      } else {
        _awake
          ..touched(ep, at ?? 0)
          ..settled();
      }
      if (_awake.dozing) playerDiag('awake: no press for ${AwakeTracker.limit} episodes, not counting "${next.title}"');
      if (_pip) _setPip(false);
      _ui?.setInfo(PlayerInfo(title: next.title));
      unawaited(_loadInfo());
      setVersionsHandler(_versions.length > 1 ? _openVersions : null);
      unawaited(_loadSubsAfterSwitch(url, next.fileId, track: next.subtitleTrack));
    } catch (_) {
      if (mounted) Navigator.of(context).pop('ended');
    } finally {
      _starting = false;
    }
  }

  /// Server subs for a title that just loaded IN PLACE. A sub-add sent right
  /// after loadfile reaches mpv while it's still on the old file and is
  /// dropped with it — Brooklyn Nine-Nine S1E5 had no subs (mpv.log: sub-add
  /// 21 ms after loadfile, the .vtt never fetched; 2026-12-17). So wait until
  /// mpv is really on the new file, then add them.
  Future<void> _loadSubsAfterSwitch(String url, int fileId, {int? track}) async {
    if (_nativeVideo) {
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!mounted || _fileId != fileId) return; // moved on again
        final path = await playerGetProp('path');
        final dur = await playerGetProp('duration');
        if (path == url && dur is num && dur > 0) break;
      }
      playerDiag('subs: loading for file $fileId after the in-place switch');
    }
    if (!mounted || _fileId != fileId) return;
    if (_nativeVideo && track != null) {
      playerCommand(['set', 'sid', track == 0 ? 'no' : '$track']);
    }
    await _loadSubs();
  }

  /// Called from the poll: the "Skip Intro" box (lower right, drawn by mpv —
  /// no Flutter repaint) while the playing file is inside its detected
  /// intro. Pausing drops it; it comes back on resume.
  void _introTick() {
    final i = _intro;
    if (!_nativeVideo || i == null || _introSkippedFor == _fileId) return;
    final inside = !_paused && _position >= i.start - 0.5 && _position < i.end - 1.5;
    if (!inside) {
      if (_introPrompt) _hideIntroBox();
      return;
    }
    _introPrompt = true;
    // While the player's own screen is up, its A button says Skip Intro.
    final box = !(_ui?.up ?? false);
    if (box == _introBox) return;
    _introBox = box;
    playerCommand(box
        ? ['osd-overlay', skipIntroOverlayId, 'ass-events', skipIntroAss(), 1920, 1080, 0, false]
        : ['osd-overlay', skipIntroOverlayId, 'none', '']);
  }

  bool _introBox = false; // drawn right now

  void _hideIntroBox() {
    _introPrompt = false;
    _introBox = false;
    playerCommand(['osd-overlay', skipIntroOverlayId, 'none', '']);
  }

  void _skipIntro() {
    final i = _intro;
    _hideIntroBox();
    _introSkippedFor = _fileId;
    if (i == null) return;
    // Wide awake, and past the intro is where to come back to.
    _awake
      ..touched(_awake.current, i.end)
      ..settled();
    playerSeek(i.end);
    playerDiag('intro: skipped to ${_hms(i.end)} (file $_fileId)');
  }

  /// Swap to another version in place, at the same moment, keeping the
  /// audio language. Cuts can differ by a few seconds (added scenes) — close
  /// enough to land in the same scene.
  Future<void> _switchVersion(int id, {double? at}) async {
    if (id == _fileId) return;
    _saveProgress();
    at ??= _position;
    final lang = await playerCurrentAudioLang();
    try {
      final p = await ApiService(widget.baseUrl).getPlay(id, client: 'native');
      if (!mounted) return;
      playerLoadMedia(p.path ?? Auth.instance.media('${widget.baseUrl}${p.url}'),
          start: at, alang: lang);
      setState(() {
        _fileId = id;
        _intro = p.intro;
        if (_introPrompt) _hideIntroBox(); // the box is mpv's — take it down
        _mode = p.mode;
        _reason = p.reason;
        _source = p.source;
      });
      _awake.touched(_thisEpisode(), at);
    } catch (_) {}
  }

  /// Controller → the native player (and its on-video menus). B the player
  /// doesn't use (no menu open, or no live player at all) backs out — handled
  /// here, not by the focus fallback: the native video window can hold focus,
  /// which left B dead on a failed start (2026-09-27).
  bool _onPad(PadButton b) {
    if (_stallGaveUp && b == PadButton.a) {
      // "Lost the stream — press A": a fresh 10 minutes of reconnects.
      playerShowText('Reconnecting…', ms: 3000);
      _stallGaveUp = false;
      _stallTries = 0;
      _stallAt = null;
      _stallSince = null;
      return true;
    }
    if (_pressed(leave: b == PadButton.b)) return true;
    if (_pip) {
      switch (b) {
        case PadButton.a:
          _playNextNow();
          return true;
        case PadButton.b:
          _cancelUpNext();
          return true;
        case PadButton.y:
          _keepWatching();
          return true;
        default:
          return true; // nothing else while Up Next is showing
      }
    }
    if (_timing) {
      _timingPad(b);
      return true;
    }
    if (_introPrompt && b == PadButton.a && _ui?.mode != PlayerUiMode.panel) {
      _skipIntro();
      return true;
    }
    if (_uiPad(b)) return true;
    if (_nativeVideo && playerPad(b)) return true;
    if (b == PadButton.b) {
      if (!_asksOnClose()) Navigator.of(context).maybePop();
      return true;
    }
    return false;
  }

  // ── Remote control ─────────────────────────────────────────────────────────

  Map<String, dynamic> _remoteStatus() {
    final v = _versions.where((v) => v.id == _fileId).firstOrNull;
    return {
      'state': _paused ? 'paused' : 'playing',
      'title': _title,
      'file_id': _fileId,
      'position': _position.round(),
      'duration': _duration.round(),
      if (v?.label != null) 'version': v!.label,
      'version_count': _versions.length,
      'audio_out': playerStats()['Audio out'],
      'sub_delay': _subOffset,
      if (_next != null) 'up_next': _next!.title,
      if (_pip) 'up_next_showing': true,
      if (_stopAfterCurrent) 'stop_after_current': true,
      if (_awake.dozing) 'not_counting_since': _awake.firstUncounted.title,
      if (_sleepAt != null) 'sleep_at': _sleepAt!.toIso8601String(),
    };
  }

  RemoteReply _remoteOk(String state, [Map<String, dynamic> extra = const {}]) =>
      {'ok': true, 'state': state, 'title': _title, 'position': _position.round(), ...extra};

  Future<RemoteReply> _remoteHandle(String action, Map<String, dynamic> a) async {
    double? num_(String k) => (a[k] as num?)?.toDouble();
    if (!_awake.dozing) _touch(_position); // somebody asked for it
    switch (action) {
      case 'pause':
        playerSetProp('pause', true);
        return _remoteOk('paused');
      case 'resume':
        playerSetProp('pause', false);
        return _remoteOk('playing');
      case 'toggle':
        playerTogglePlay();
        return _remoteOk(_paused ? 'playing' : 'paused');
      case 'stop':
        _saveProgress();
        final title = _title;
        if (mounted) Navigator.of(context).maybePop();
        return {'ok': true, 'state': 'stopped', 'title': title};
      case 'seek':
        final secs = num_('seconds');
        if (secs == null) return {'ok': false, 'error': 'seek needs seconds'};
        final end = _duration > 1 ? _duration - 1 : double.infinity;
        final to = (a['relative'] == true ? _position + secs : secs).clamp(0.0, end);
        playerSeek(to);
        setState(() => _position = to);
        return _remoteOk(_paused ? 'paused' : 'playing', {'position': to.round()});
      case 'tracks':
        return _remoteTracks();
      case 'set_track':
        return _remoteSetTrack(a);
      case 'version':
        return _remoteVersion(a);
      case 'sleep':
        return _remoteSleep(a);
      case 'sub_delay':
        final secs = num_('seconds');
        if (secs == null) return {'ok': false, 'error': 'sub_delay needs seconds'};
        setState(() => _subOffset = double.parse(secs.toStringAsFixed(1)));
        playerSetSubtitleOffset(_subOffset);
        ApiService(widget.baseUrl).setSubtitleOffset(_fileId, _subOffset).catchError((_) {});
        return _remoteOk(_paused ? 'paused' : 'playing', {'sub_delay': _subOffset});
      case 'reload_audio':
        // After a room switch mpv holds a stale WASAPI endpoint: reopen the
        // output, then a tiny exact seek so the bitstream restarts on a sync.
        playerCommand(['ao-reload']);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        playerCommand(['seek', -1, 'relative+exact']);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        return _remoteOk(_paused ? 'paused' : 'playing', {'audio_out': playerStats()['Audio out']});
    }
    return {'ok': false, 'error': 'unknown action $action'};
  }

  Future<RemoteReply> _remoteTracks() async {
    final list = (await playerGetProp('track-list') as List?) ?? const [];
    Map<String, dynamic> row(Map t) => {
          'id': t['id'],
          if (t['title'] != null) 'title': t['title'],
          if (t['lang'] != null) 'lang': t['lang'],
          'codec': t['codec'],
          'selected': t['selected'] == true,
          if (t['default'] == true) 'default': true,
          if (t['external'] == true) 'external': true,
          if (t['type'] == 'audio') 'channels': t['demux-channel-count'],
          if (t['type'] == 'video') 'size': '${t['demux-w']}x${t['demux-h']}',
        };
    final tracks = list.whereType<Map>().where((t) => t['image'] != true).toList();
    return {
      'ok': true,
      'title': _title,
      'video': [for (final t in tracks.where((t) => t['type'] == 'video')) row(t)],
      'audio': [for (final t in tracks.where((t) => t['type'] == 'audio')) row(t)],
      'subtitles': [for (final t in tracks.where((t) => t['type'] == 'sub')) row(t)],
      'versions': [
        for (final v in _versions)
          {'file_id': v.id, 'label': v.label, 'quality': v.quality, 'current': v.id == _fileId}
      ],
      'sub_delay': _subOffset,
      'audio_out': playerStats()['Audio out'],
    };
  }

  Future<RemoteReply> _remoteSetTrack(Map<String, dynamic> a) async {
    const props = {'audio': 'aid', 'sub': 'sid', 'subs': 'sid', 'subtitle': 'sid', 'video': 'vid'};
    final prop = props[(a['type'] ?? '').toString().toLowerCase()];
    if (prop == null) return {'ok': false, 'error': 'type must be audio, sub or video'};
    final raw = a['id'];
    final Object value = raw is num ? raw.toInt() : (int.tryParse('$raw') ?? '$raw');
    playerSetProp(prop, value);
    if (prop != 'sid') {
      // A live audio/video switch needs a fresh sync point — without it a
      // TrueHD bitstream starts mid-frame and the Denon never locks.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      playerCommand(['seek', -1, 'relative+exact']);
    }
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    return _remoteOk(_paused ? 'paused' : 'playing',
        {prop: await playerGetProp(prop), 'audio_out': playerStats()['Audio out']});
  }

  Future<RemoteReply> _remoteVersion(Map<String, dynamic> a) async {
    final id = (a['file_id'] as num?)?.toInt();
    final want = (a['version'] ?? '').toString().toLowerCase();
    final f = _versions.where((v) => id != null
        ? v.id == id
        : want.isNotEmpty &&
            ('${v.label ?? ''} ${v.quality ?? ''}').toLowerCase().contains(want)).firstOrNull;
    if (f == null) {
      return {
        'ok': false,
        'error': 'no such version — has: ${_versions.map((v) => v.label).join(', ')}',
      };
    }
    if (f.id == _fileId) return _remoteOk(_paused ? 'paused' : 'playing', {'version': f.label, 'note': 'already playing'});
    final same = a['same_spot'] == true;
    await _switchVersion(f.id, at: same ? null : 0);
    return _remoteOk('playing', {
      'version': f.label,
      'from': same ? 'the same timestamp (approximate — cuts differ)' : 'the beginning',
    });
  }

  RemoteReply _remoteSleep(Map<String, dynamic> a) {
    if (a['cancel'] == true) {
      _sleepTimer?.cancel();
      _sleepAt = null;
      if (_stopAfterCurrent) {
        _stopAfterCurrent = false;
        _upNextCancelled = false;
      }
      return _remoteOk(_paused ? 'paused' : 'playing', {'sleep': 'off'});
    }
    if (a['after_current'] == true) {
      _stopAfterCurrent = true;
      _upNextCancelled = true; // no Up Next; close when this one ends
      if (_pip) _setPip(false);
      return _remoteOk(_paused ? 'paused' : 'playing', {'sleep': 'stops when "$_title" ends'});
    }
    final mins = (a['minutes'] as num?)?.toDouble();
    if (mins == null || mins <= 0) return {'ok': false, 'error': 'sleep needs minutes, after_current or cancel'};
    _sleepTimer?.cancel();
    _sleepAt = DateTime.now().add(Duration(seconds: (mins * 60).round()));
    _sleepTimer = Timer(Duration(seconds: (mins * 60).round()), () {
      if (!mounted) return;
      playerSetProp('pause', true);
      _saveProgress();
      Navigator.of(context).maybePop();
    });
    return _remoteOk(_paused ? 'paused' : 'playing', {'sleep_at': _sleepAt!.toIso8601String()});
  }

  /// Persist the local playback position + active subtitle for resume. Skips
  /// the very start/end so we don't clobber a good resume point with 0.
  void _saveProgress() {
    if (_awake.dozing || _spotKept) return; // nobody's watching: keep the spot they were at
    if (_duration <= 0 || _position <= 2) return;
    if (_position >= _duration - 5) return; // basically finished
    ApiService(widget.baseUrl).saveProgress(_fileId, _position, _activeSub);
  }

  Future<void> _load() async {
    try {
      // Only the wired DESKTOP renderer (ELKO) is the libmpv direct-play client.
      // Phone/tablet (and web) are browser-class → 'web' so the decision engine
      // transcodes what they can't natively play (HEVC/HDR/TrueHD).
      final p = await ApiService(widget.baseUrl)
          .getPlay(_fileId, client: _isDesktop ? 'native' : 'web');
      _resumePosition = _pastLogo(p.resumePosition, p.startAt);
      _resumeSubtitle = widget.externalSubtitle ?? p.resumeSubtitle;
      _intro = p.intro;
      final passthrough = await _readPassthroughPref();
      if (!mounted) return;
      setForcePassthrough(passthrough); // applied when buildPlayerView opens
      // Native renderer (Windows): play the source file straight off the NAS
      // (the proven flawless byte path) and open at the resume point, instead
      // of streaming the backend URL and visibly seeking after start.
      setDirectMedia(p.path);
      setStartTracks(widget.audioTrack, widget.subtitleTrack);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        setStartPosition(widget.startAt != null
            ? _pastLogo(widget.startAt!, p.startAt) // "start over" skips the logo too
            : _resumePosition);
        _resumeApplied = true; // handled at launch; don't re-seek from _poll
      }
      // "Start over": never seek to the saved resume point.
      if ((widget.startAt ?? -1) == 0) _resumeApplied = true;
      setState(() {
        _mode = p.mode;
        _reason = p.reason;
        _playUrl = Auth.instance.media('${widget.baseUrl}${p.url}');
        _isHls = p.mode != 'direct';
        _source = p.source;
        _forcePassthrough = passthrough;
        // Built once — buildPlayerView registers a view factory per call.
        _player = buildPlayerView(_playUrl, _isHls);
      });
      // Poll the video element for position/buffer, and the server for which
      // spans are converted, to drive the scrubber.
      installPlayerKeys();
      // Auto-dismiss the "why am I transcoding" banner; it's informative, not a
      // nag — the user can still close it sooner with the x.
      _bannerTimer = Timer(const Duration(seconds: 6), () {
        if (mounted) setState(() => _bannerVisible = false);
      });
      _pokeControls(); // arm the idle auto-hide
      _poll = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted || _reopening) return;
        final d = playerDuration();
        void read() {
          _position = playerCurrentTime();
          if (d > 0) _duration = d;
          _paused = playerPaused();
          _buffered = playerBuffered();
          _volume = playerVolume();
          _muted = playerMuted();
          _clientStats = playerStats();
          // Pausing (from anywhere — keyboard, remote) resurfaces the chrome.
          if (_paused && !_controlsVisible) _controlsVisible = true;
        }

        // Native leg: mpv draws the whole screen and none of these values
        // are on it (stats panel aside), so read them WITHOUT a rebuild.
        // Every Flutter frame makes DWM re-compose our window with mpv's —
        // at 23.976 Hz that cost ~20 dropped frames per 30 s; mpv embedded
        // in a window that never repaints dropped 0 (ELKO, 2026-09-28).
        if (_nativeVideo && _player != null && !_statsVisible && !_pip) {
          read();
        } else {
          setState(read);
        }
        if (_handoffAt != null) {
          final settled = !playerEnded() && playerCurrentTime() < 30;
          if (settled ||
              DateTime.now().difference(_handoffAt!) > const Duration(seconds: 15)) {
            _handoffAt = null;
          } else {
            return; // still the old file's numbers
          }
        }
        _introTick();
        _uiTick();
        _upNextTick();
        _dropsTick();
        final ended = _duration > 0 && playerEnded();
        if (!ended) {
          _clearStall();
        } else if (!_endHandled && _duration - _position > _endSlack) {
          _onStall(_duration - _position); // not the end — the stream died
          return;
        } else if ((widget.popOnEnd || widget.upNext != null) && !_endHandled) {
          _endHandled = true;
          playerDiag('end: reached ${_hms(_position)} of ${_hms(_duration)}');
          _saveEnded();
          unawaited(_onEnded());
          return;
        }
        // Resume once the player knows its duration (so the seek lands).
        if (!_resumeApplied && _resumePosition > 2 && _duration > 0) {
          _resumeApplied = true;
          if (_resumePosition < _duration - 5) {
            playerSeek(_resumePosition);
            setState(() => _position = _resumePosition);
          }
        }
      });
      _cachePoll =
          Timer.periodic(const Duration(seconds: 2), (_) => _refreshCached());
      _refreshCached();
      // Persist the resume point periodically while watching.
      _saveTimer =
          Timer.periodic(const Duration(seconds: 15), (_) => _saveProgress());
      _loadSubs();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _loadSubs() async {
    try {
      final r = await ApiService(widget.baseUrl).getSubtitles(_fileId);
      if (!mounted) return;
      setState(() {
        _subs = r.subtitles;
        _subOffset = r.offset;
      });
      if (r.offset != 0) playerSetSubtitleOffset(r.offset);
      // Native player: its own subtitle menu (the controller's) only lists
      // tracks mpv has loaded — so hand it every downloaded subtitle, the
      // remembered one selected. (Downloads used to sit on the server,
      // invisible: Lion King II, 2026-10-02.)
      if (_nativeVideo && _subs.isNotEmpty) {
        // mpv launches a beat after this screen — anything sent before it's
        // listening is dropped (why downloads never showed). Wait for it.
        for (var i = 0; i < 50 && !playerReady(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (!mounted) return;
        }
        var n = 0;
        final want = _wantedSub();
        for (final s in _subs) {
          n++;
          final sel = s['id'] == want;
          final rel = (s['release'] ?? '').toString();
          final title = rel.isNotEmpty
              ? 'Downloaded: $rel'
              : 'Downloaded ${s['label'] ?? ''} #$n';
          if (playerAddSubtitle(Auth.instance.media('${widget.baseUrl}${s['url']}'), title,
                  lang: (s['lang'] ?? 'und').toString(), select: sel) &&
              sel) {
            setState(() => _activeSub = s['id'] as String?);
          }
        }
        return;
      }
      // Re-enable the subtitle the user had on last time, if it still exists.
      final want = _wantedSub();
      if (want != null && _activeSub == null) {
        for (final s in _subs) {
          if (s['id'] == want) {
            _selectSub(s);
            break;
          }
        }
      }
    } catch (_) {
      // best-effort
    }
  }

  /// The server subtitle to turn on: the one picked last time on this file —
  /// or, if none of the server's is that one, the speech-matched subtitle made
  /// for files with no usable subs (`en-matched`: MythBusters' FilmRise cuts).
  /// Without this an episode that started by itself sat with subs off and the
  /// matched track waiting in the Y menu (2026-10-27). [_resumeSubtitle] is
  /// also the previous episode's after an in-place handoff, hence the check.
  String? _wantedSub() {
    if (_resumeSubtitle == '') return null; // picked "no downloaded one"
    if (_subs.any((s) => s['id'] == _resumeSubtitle)) return _resumeSubtitle;
    return _subs.any((s) => s['id'] == 'en-matched') ? 'en-matched' : null;
  }

  void _nudgeSync(double delta) {
    setState(() =>
        _subOffset = double.parse((_subOffset + delta).toStringAsFixed(1)));
    playerSetSubtitleOffset(_subOffset);
    _offsetSave?.cancel();
    _offsetSave = Timer(const Duration(milliseconds: 600), () {
      ApiService(widget.baseUrl)
          .setSubtitleOffset(_fileId, _subOffset)
          .catchError((_) {});
    });
  }

  Future<void> _refreshCached() async {
    try {
      final c = await ApiService(widget.baseUrl).getCached(_fileId);
      if (!mounted) return;
      void apply() {
        _cached = c.ranges;
        if (_duration <= 0 && c.duration > 0) _duration = c.duration;
      }

      // No rebuild under native playback (see the poll timer for why).
      if (_nativeVideo && _player != null) {
        apply();
      } else {
        setState(apply);
      }
    } catch (_) {
      // best-effort; the scrubber just won't show converted spans this tick
    }
  }

  Color get _modeColor => switch (_mode) {
        'direct' => NasColors.ok,
        'remux' => NasColors.violet,
        _ => NasColors.amber,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      // Column (not a Stack overlay): on web the HTML <video> platform view
      // swallows pointer events, so Flutter controls must sit beside it, not
      // on top, or the back/close buttons never receive taps.
      body: SafeArea(
        child: MouseRegion(
          cursor: _controlsVisible ? MouseCursor.defer : SystemMouseCursors.none,
          onHover: _pokeControls,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _pokeControls,
            onPointerMove: _pokeControls,
            child: Column(
          children: [
            // Chrome slots collapse to SizedBox.shrink instead of leaving the
            // list — removing children SHIFTS the video subtree's position and
            // Flutter recreates it (which relaunched mpv on every auto-hide —
            // the multiple-players incident).
            // Native leg playing → no Flutter chrome at all: the video is
            // full-bleed and mpv's OSC is the control surface (hotkeys for
            // the rest: Esc/C/I/P/F).
            (_controlsVisible && !(_nativeVideo && _player != null))
                ? _topBar()
                : const SizedBox.shrink(),
            if (_syncMode) _syncBar(),
            Expanded(
              child: LayoutBuilder(builder: (context, box) => Stack(
                fit: StackFit.expand,
                children: [
                  // Up Next sits BEHIND the video (the native window draws on
                  // top) and is only visible around the shrunken picture.
                  _pip && _next != null ? _upNextScreen(_next!) : const SizedBox.shrink(),
                  // A soft shadow + thin frame just outside the corner video
                  // (the native window can't round or shade itself); fades in
                  // with the shrink.
                  if (_pip && _next != null && _player != null)
                    Positioned(
                      left: box.maxWidth * (_pipRect.left - 3) / 1920,
                      top: box.maxHeight * (_pipRect.top - 3) / 1080,
                      width: box.maxWidth * (_pipRect.width + 6) / 1920,
                      height: box.maxHeight * (_pipRect.height + 6) / 1080,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 450),
                        curve: Curves.easeIn,
                        builder: (_, t, child) => Opacity(opacity: t, child: child),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0x55FFFFFF), width: 1.5),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0xAA000000),
                                  blurRadius: 40,
                                  spreadRadius: 4,
                                  offset: Offset(0, 12)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  _player != null
                      ? AnimatedPositioned(
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeInOutCubic,
                          left: _pip ? box.maxWidth * _pipRect.left / 1920 : 0,
                          top: _pip ? box.maxHeight * _pipRect.top / 1080 : 0,
                          width: _pip ? box.maxWidth * _pipRect.width / 1920 : box.maxWidth,
                          height: _pip ? box.maxHeight * _pipRect.height / 1080 : box.maxHeight,
                          child: KeyedSubtree(key: _playerHost, child: _player!),
                        )
                      : _error != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text('Could not start playback:\n$_error',
                                    textAlign: TextAlign.center,
                                    style:
                                        const TextStyle(color: NasColors.bad)),
                              ),
                            )
                          : const Center(
                              child: CircularProgressIndicator(
                                  color: NasColors.amber)),
                  if (_statsVisible)
                    Positioned(
                      top: 12,
                      left: 12,
                      // Display-only; never steal pointer events (matters on web,
                      // where the <video> platform view sits underneath).
                      child: IgnorePointer(child: _statsPanel()),
                    ),
                ],
              )),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: (_mode != null &&
                      _bannerVisible &&
                      _controlsVisible &&
                      !_nativeVideo)
                  ? KeyedSubtree(
                      key: const ValueKey('why'), child: _whyBanner())
                  : const SizedBox.shrink(),
            ),
            (_player != null && _controlsVisible && !_nativeVideo)
                ? _controlBar()
                : const SizedBox.shrink(),
          ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _controlBar() {
    // Inline volume slider only where there's room; phones use hardware keys.
    final wide = MediaQuery.of(context).size.width > 520;
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Scrubber on its own row so it never fights the buttons for width —
          // the old single-row bar overflowed on narrow (phone) screens.
          Row(
            children: [
              Text(_fmt(_position),
                  style: const TextStyle(color: NasColors.muted, fontSize: 12)),
              const SizedBox(width: 10),
              Expanded(
                child: Scrubber(
                  duration: _duration,
                  position: _position,
                  buffered: _buffered,
                  cached: _cached,
                  onSeek: (s) {
                    playerSeek(s);
                    setState(() => _position = s);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Text(_fmt(_duration),
                  style: const TextStyle(color: NasColors.muted, fontSize: 12)),
            ],
          ),
          Row(
            children: [
              IconButton(
                onPressed: () {
                  playerTogglePlay();
                  setState(() => _paused = playerPaused());
                },
                icon: Icon(_paused ? Icons.play_arrow : Icons.pause,
                    color: Colors.white, size: 28),
              ),
              const Spacer(),
              IconButton(
                onPressed: _openSubsMenu,
                tooltip: 'Subtitles',
                icon: Icon(
                    _activeSub != null
                        ? Icons.closed_caption
                        : Icons.closed_caption_outlined,
                    color: _activeSub != null ? NasColors.amber : Colors.white,
                    size: 22),
              ),
              if (_cast.supported)
                AnimatedBuilder(
                  animation: _cast,
                  builder: (_, _) => IconButton(
                    onPressed: _cast.isConnected ? _doCast : _openCastSheet,
                    tooltip: 'Cast to TV',
                    icon: Icon(
                        _cast.isConnected ? Icons.cast_connected : Icons.cast,
                        color:
                            _cast.isConnected ? NasColors.amber : Colors.white,
                        size: 22),
                  ),
                ),
              IconButton(
                onPressed: () {
                  playerToggleMute();
                  setState(() => _muted = playerMuted());
                },
                icon: Icon(
                    (_muted || _volume == 0)
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    color: Colors.white,
                    size: 22),
              ),
              if (wide)
                SizedBox(
                  width: 84,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      activeTrackColor: NasColors.amber,
                      inactiveTrackColor: NasColors.surfaceRaised,
                      thumbColor: NasColors.amber,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 12),
                    ),
                    child: Slider(
                      value:
                          (_muted ? 0.0 : _volume).clamp(0.0, 1.0).toDouble(),
                      onChanged: (v) {
                        playerSetVolume(v);
                        setState(() {
                          _volume = v;
                          _muted = v == 0;
                        });
                      },
                    ),
                  ),
                ),
              if (_isDesktop)
                IconButton(
                  onPressed: _openAudioSettings,
                  tooltip: 'Audio passthrough',
                  icon: Icon(Icons.tune,
                      color:
                          _forcePassthrough ? NasColors.amber : Colors.white,
                      size: 22),
                ),
              IconButton(
                onPressed: () {
                  // Native leg: mpv renders its own stats inside the video
                  // (Flutter overlays can't sit above the native airspace).
                  if (playerToggleNativeStats()) return;
                  setState(() => _statsVisible = !_statsVisible);
                },
                tooltip: 'Stats for nerds',
                icon: Icon(Icons.info_outline,
                    color: _statsVisible ? NasColors.amber : Colors.white,
                    size: 22),
              ),
              IconButton(
                onPressed: playerToggleFullscreen,
                tooltip: 'Fullscreen (F)',
                icon: const Icon(Icons.fullscreen_rounded,
                    color: Colors.white, size: 24),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openCastSheet() {
    playerSetOverlayOpen(true);
    showModalBottomSheet(
      context: context,
      backgroundColor: NasColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => CastPicker(
        cast: _cast,
        onPick: (d) {
          Navigator.pop(context);
          _castTo(d);
        },
        onDisconnect: () {
          _cast.disconnect();
          Navigator.pop(context);
        },
      ),
    ).whenComplete(() => playerSetOverlayOpen(false));
  }

  Future<void> _castTo(CastDevice device) async {
    final ok = await _cast.connect(device);
    if (!ok || !mounted) return;
    await _doCast();
  }

  /// Cast the current movie to the TV and switch to the remote. Shared logic
  /// lives in [castFileToTv]; here we just pass the active subtitle along.
  Future<void> _doCast() async {
    await castFileToTv(
      context,
      cast: _cast,
      baseUrl: widget.baseUrl,
      fileId: _fileId,
      title: _title,
      activeSubtitleId: _activeSub,
    );
  }

  Future<bool> _readPassthroughPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_passthroughPrefKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Renderer audio settings (native only): force lossless bitstream to the AVR.
  void _openAudioSettings() {
    playerSetOverlayOpen(true);
    showModalBottomSheet(
      context: context,
      backgroundColor: NasColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                value: _forcePassthrough,
                activeThumbColor: NasColors.amber,
                title: const Text('Force audio passthrough',
                    style: TextStyle(color: NasColors.text)),
                subtitle: const Text(
                    'Bitstream TrueHD/Atmos/DTS-HD straight to your AVR — no PC '
                    'decode. The thing Plex/JF won’t let you force. Applies '
                    'on the next play.',
                    style: TextStyle(color: NasColors.muted, fontSize: 12)),
                onChanged: (v) async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool(_passthroughPrefKey, v);
                  setForcePassthrough(v);
                  if (mounted) setState(() => _forcePassthrough = v);
                  setSheet(() {});
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    ).whenComplete(() => playerSetOverlayOpen(false));
  }

  void _selectSub(Map<String, dynamic> sub) {
    playerSetSubtitle(Auth.instance.media('${widget.baseUrl}${sub['url']}'));
    setState(() => _activeSub = sub['id'] as String?);
  }

  void _subsOff() {
    playerClearSubtitle();
    setState(() => _activeSub = null);
  }

  Widget _syncBar() {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      child: Row(
        children: [
          const Text('Subtitle sync',
              style: TextStyle(color: NasColors.muted, fontSize: 12)),
          const SizedBox(width: 10),
          _syncBtn('-0.5', () => _nudgeSync(-0.5)),
          _syncBtn('-0.1', () => _nudgeSync(-0.1)),
          Container(
            constraints: const BoxConstraints(minWidth: 56),
            alignment: Alignment.center,
            child: Text(
                '${_subOffset >= 0 ? '+' : ''}${_subOffset.toStringAsFixed(1)}s',
                style: const TextStyle(
                    color: NasColors.amber,
                    fontSize: 14,
                    fontWeight: FontWeight.w700)),
          ),
          _syncBtn('+0.1', () => _nudgeSync(0.1)),
          _syncBtn('+0.5', () => _nudgeSync(0.5)),
          const Spacer(),
          if (_subOffset != 0)
            TextButton(
              onPressed: () => _nudgeSync(-_subOffset),
              child: const Text('Reset',
                  style: TextStyle(color: NasColors.muted)),
            ),
          TextButton(
            onPressed: () => setState(() => _syncMode = false),
            child:
                const Text('Done', style: TextStyle(color: NasColors.amber)),
          ),
        ],
      ),
    );
  }

  Widget _syncBtn(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          side: const BorderSide(color: NasColors.surfaceRaised),
          foregroundColor: NasColors.text,
        ),
        child: Text(label),
      ),
    );
  }

  void _openSubsMenu() {
    playerSetOverlayOpen(true);
    showModalBottomSheet(
      context: context,
      backgroundColor: NasColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (_) => _SubsSheet(
        baseUrl: widget.baseUrl,
        fileId: _fileId,
        subs: _subs,
        activeId: _activeSub,
        onOff: () {
          _subsOff();
          Navigator.pop(context);
        },
        onSelect: (s) {
          _selectSub(s);
          Navigator.pop(context);
        },
        onDownloaded: (s) {
          setState(() {
            if (!_subs.any((x) => x['id'] == s['id'])) {
              _subs = [..._subs, s];
            }
          });
          _selectSub(s);
          Navigator.pop(context);
        },
        onAdjustTiming: () {
          setState(() => _syncMode = true);
          Navigator.pop(context);
        },
      ),
    ).whenComplete(() => playerSetOverlayOpen(false));
  }

  String _fmt(double s) {
    if (s.isNaN || s.isInfinite || s < 0) s = 0;
    final t = s.round();
    final h = t ~/ 3600;
    final m = (t % 3600) ~/ 60;
    final sec = t % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  Widget _topBar() {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
          ),
          Expanded(
            child: Text(_title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  Widget _whyBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: NasColors.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _modeColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(_mode!.toUpperCase(),
                style: TextStyle(
                    color: _modeColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_reason ?? '',
                style: const TextStyle(color: NasColors.text, fontSize: 12.5)),
          ),
          IconButton(
            onPressed: () => setState(() => _bannerVisible = false),
            icon: const Icon(Icons.close, color: NasColors.muted, size: 16),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  /// "Stats for nerds": probed source facts (left of the slash, what's on disk)
  /// + live client facts (what the engine is actually outputting). The thing
  /// Plex/JF bury — surfaced in one glance.
  Widget _statsPanel() {
    String? str(String k) {
      final v = _source[k];
      return (v == null || '$v'.isEmpty) ? null : '$v';
    }

    final rows = <(String, String)>[('Playback', (_mode ?? '—').toUpperCase())];
    final w = _source['width'], h = _source['height'];
    final vbits = <String>[
      if (str('video_codec') != null) str('video_codec')!.toUpperCase(),
      if (w != null && h != null) '$w×$h',
      if (_source['hdr'] == true) 'HDR',
      if (_source['bit_depth'] != null) '${_source['bit_depth']}-bit',
    ];
    if (vbits.isNotEmpty) rows.add(('Source video', vbits.join(' · ')));
    if (str('audio_codec') != null) {
      rows.add(('Source audio', str('audio_codec')!.toUpperCase()));
    }
    if (str('container') != null) {
      rows.add(('Container', str('container')!.toUpperCase()));
    }
    _clientStats.forEach((k, v) => rows.add((k, v)));

    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: NasColors.surfaceRaised),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('STATS FOR NERDS',
                style: TextStyle(
                    color: NasColors.amber,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8)),
          ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 104,
                    child: Text(r.$1,
                        style: const TextStyle(
                            color: NasColors.muted, fontSize: 12)),
                  ),
                  Expanded(
                    child: Text(r.$2,
                        style: const TextStyle(
                            color: NasColors.text, fontSize: 12)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SubsSheet extends StatefulWidget {
  const _SubsSheet({
    required this.baseUrl,
    required this.fileId,
    required this.subs,
    required this.activeId,
    required this.onOff,
    required this.onSelect,
    required this.onDownloaded,
    required this.onAdjustTiming,
  });

  final String baseUrl;
  final int fileId;
  final List<Map<String, dynamic>> subs;
  final String? activeId;
  final VoidCallback onOff;
  final void Function(Map<String, dynamic>) onSelect;
  final void Function(Map<String, dynamic>) onDownloaded;
  final VoidCallback onAdjustTiming;

  @override
  State<_SubsSheet> createState() => _SubsSheetState();
}

class _SubsSheetState extends State<_SubsSheet> {
  bool _searchMode = false;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];
  int? _downloadingOsId;

  Future<void> _runSearch() async {
    setState(() {
      _searchMode = true;
      _busy = true;
      _error = null;
      _results = [];
    });
    try {
      final r =
          await ApiService(widget.baseUrl).searchSubtitles(widget.fileId, 'en');
      if (mounted) {
        setState(() {
          _results = r;
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Search failed — check the OpenSubtitles key';
          _busy = false;
        });
      }
    }
  }

  Future<void> _download(Map<String, dynamic> res) async {
    setState(() => _downloadingOsId = res['os_file_id'] as int?);
    try {
      final sub = await ApiService(widget.baseUrl).downloadSubtitle(
        widget.fileId,
        res['os_file_id'] as int,
        (res['language'] ?? 'und').toString(),
        release: res['release']?.toString(),
      );
      widget.onDownloaded(sub);
    } catch (_) {
      if (mounted) {
        setState(() {
          _downloadingOsId = null;
          _error = 'Download failed';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.6),
        child: _searchMode ? _buildSearch() : _buildList(),
      ),
    );
  }

  Widget _heading(String title, {Widget? leading}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 16, 4),
      child: Row(children: [
        if (leading != null) leading else const SizedBox(width: 8),
        Text(title,
            style: const TextStyle(
                color: NasColors.text,
                fontSize: 16,
                fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _buildList() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _heading('Subtitles'),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.subtitles_off_outlined,
                    color: NasColors.muted),
                title: const Text('Off', style: TextStyle(color: NasColors.text)),
                trailing: widget.activeId == null
                    ? const Icon(Icons.check, color: NasColors.amber)
                    : null,
                onTap: widget.onOff,
              ),
              for (final s in widget.subs)
                ListTile(
                  leading: const Icon(Icons.subtitles, color: NasColors.muted),
                  title: Text((s['label'] ?? 'Subtitle').toString(),
                      style: const TextStyle(color: NasColors.text)),
                  trailing: widget.activeId == s['id']
                      ? const Icon(Icons.check, color: NasColors.amber)
                      : null,
                  onTap: () => widget.onSelect(s),
                ),
              const Divider(height: 1, color: NasColors.surfaceRaised),
              ListTile(
                leading:
                    const Icon(Icons.av_timer_rounded, color: NasColors.text),
                title: const Text('Adjust timing…',
                    style: TextStyle(color: NasColors.text)),
                onTap: widget.onAdjustTiming,
              ),
              ListTile(
                leading:
                    const Icon(Icons.download_rounded, color: NasColors.amber),
                title: const Text('Download subtitles…',
                    style: TextStyle(color: NasColors.amber)),
                onTap: _runSearch,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearch() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _heading('Download · English',
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: NasColors.text),
              onPressed: () => setState(() => _searchMode = false),
            )),
        if (_busy)
          const Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: NasColors.amber)),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_error!,
                  style: const TextStyle(color: NasColors.bad))),
        if (!_busy && _error == null && _results.isEmpty)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No subtitles found',
                  style: TextStyle(color: NasColors.muted))),
        if (!_busy && _error == null && _results.isNotEmpty)
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _results.length,
              itemBuilder: (_, i) {
                final r = _results[i];
                final hi = r['hearing_impaired'] == true;
                final downloading = _downloadingOsId == r['os_file_id'];
                return ListTile(
                  title: Text((r['release'] ?? 'Subtitle').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: NasColors.text, fontSize: 13)),
                  subtitle: Text(
                      '${(r['language'] ?? '').toString().toUpperCase()} · ${r['downloads'] ?? 0} downloads${hi ? ' · HI' : ''}',
                      style: const TextStyle(
                          color: NasColors.muted, fontSize: 11)),
                  trailing: downloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: NasColors.amber))
                      : const Icon(Icons.download_rounded,
                          color: NasColors.muted, size: 20),
                  onTap: downloading ? null : () => _download(r),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Chromecast device picker. Kicks off mDNS discovery on open and lists devices
/// live via the controller's ChangeNotifier.
// (cast device picker extracted to cast_picker.dart — CastPicker)
