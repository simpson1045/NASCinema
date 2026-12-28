/// Native mpv renderer controller (Windows): launches `mpv.exe` with the
/// ELKO-proven flag set, drives it over JSON IPC, and mirrors playback state
/// locally so the player seam's synchronous accessors can poll it.
///
/// Why a separate process and not libmpv-in-texture: media_kit's ANGLE
/// texture path cannot render 4K HDR Dolby Vision on the renderer PC. Native
/// mpv with its own d3d11/gpu-next pipeline can — proven flawless on the
/// C2 + Denon (see memories `elko-renderer-is-native-mpv`,
/// `mpv-exclusive-buffer-fixes-passthrough-crackle`,
/// `mpv-wid-embed-ipc-architecture`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../theater/theater_prefs.dart'
    show kMpvPathPref, kMpvDefaultPath;
import 'job_leash.dart';
import 'mpv_ipc.dart';

// kMpvPathPref/kMpvDefaultPath live in theater_prefs.dart (a pure-Dart file
// the web-safe settings UI can import without dragging in dart:ffi).
export '../theater/theater_prefs.dart' show kMpvPathPref, kMpvDefaultPath;

class MpvController {
  MpvController._();

  static MpvController? _live;

  /// Emergency synchronous teardown for app shutdown: the mpv process is an
  /// independent child and happily keeps playing to the TV after the app
  /// window closes (happened live — phantom audio with no UI to stop it).
  static void killSync() {
    final c = _live;
    _live = null;
    if (c == null) return;
    c._disposed = true;
    try {
      c._proc?.kill(ProcessSignal.sigkill);
    } catch (_) {}
  }

  Process? _proc;
  MpvIpc? _ipc;
  bool _disposed = false;

  // --- mirrored playback state (updated by observe events) ------------------
  double position = 0;
  double duration = 0;
  bool paused = false;
  double volume = 100; // mpv scale 0..100
  bool muted = false;
  double cacheTime = 0; // demuxer-cache-time: absolute buffered-until position
  bool eofReached = false;
  int? videoW;
  int? videoH;
  String audioFormat = '';
  int audioRate = 0;
  int audioChannels = 0;
  double audioBitrate = 0;
  String hwdec = '';

  bool get running => _ipc != null && !_disposed;

  /// The subtitle track mpv last reported (int sid, or false = off), kept
  /// after the player closes so the movie page can remember a choice made
  /// in the player's own menu. Null = nothing reported since the last reset.
  static Object? lastSid;

  /// The external file behind the subtitle mpv last showed (a server
  /// subtitle URL), or null for an embedded track / none.
  static String? lastSubFile;

  /// Fired when uosc's fullscreen button is clicked: embedded mpv can't
  /// fullscreen itself meaningfully, so the app window takes the toggle.
  void Function()? onFullscreenRequest;

  /// Raw mpv events (client-message etc.) for UI hooks like the back button.
  Stream<Map<String, dynamic>>? get events => _ipc?.events;

  /// Launch mpv playing [media] (UNC path or URL). If [hwnd] is given the
  /// video embeds into that native child window (`--wid`); otherwise mpv
  /// opens its own fullscreen window (the M1 stepping stone).
  ///
  /// [passthrough] wires the verified lossless chain: WASAPI exclusive +
  /// spdif bitstream + the 100 ms exclusive buffer that killed the
  /// loud-peak crackle. Off = mpv's normal shared-mode PCM output.
  // Launches are SERIALIZED: widget-tree churn once triggered overlapping
  // launches whose dispose/spawn steps interleaved — several mpvs at once
  // (the multi-instance incident). Each launch fully finishes (including
  // killing its predecessor) before the next may start.
  static Future<MpvController?>? _launchChain;

  static Future<MpvController?> launch({
    required String media,
    int? hwnd,
    double startSeconds = 0,
    bool passthrough = false,
    int? audioId,
    int? subId,
    List<String> extraArgs = const [],
    void Function(String line)? diag,
  }) {
    final next = (_launchChain ?? Future<MpvController?>.value(null))
        .catchError((_) => null)
        .then((_) => _doLaunch(
              media: media,
              hwnd: hwnd,
              startSeconds: startSeconds,
              passthrough: passthrough,
              audioId: audioId,
              subId: subId,
              extraArgs: extraArgs,
              diag: diag,
            ));
    _launchChain = next;
    return next;
  }

  static Future<MpvController?> _doLaunch({
    required String media,
    int? hwnd,
    double startSeconds = 0,
    bool passthrough = false,
    int? audioId,
    int? subId,
    List<String> extraArgs = const [],
    void Function(String line)? diag,
  }) async {
    // One renderer at a time — tear down the previous instance (and its
    // exclusive audio device) before opening the next.
    await _live?.dispose();

    final prefs = await SharedPreferences.getInstance();
    final mpvPath = prefs.getString(kMpvPathPref) ?? kMpvDefaultPath;
    if (!File(mpvPath).existsSync()) {
      diag?.call('mpv not found at $mpvPath (set $kMpvPathPref)');
      return null;
    }

    final pipeName = 'nascinema-mpv-${DateTime.now().millisecondsSinceEpoch}';
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    // Keep the last three launches' logs (mpv.1.log is the one before this):
    // each launch truncates mpv.log, and the Oct 21 stall's log was gone by
    // the time anyone looked.
    final sep = Platform.pathSeparator;
    for (var i = 2; i >= 0; i--) {
      try {
        final f = File('$exeDir${sep}mpv${i == 0 ? '' : '.$i'}.log');
        if (f.existsSync()) f.renameSync('$exeDir${sep}mpv.${i + 1}.log');
      } catch (_) {}
    }
    final args = <String>[
      '--input-ipc-server=\\\\.\\pipe\\$pipeName',
      ...extraArgs,
      // No console output: Process.start pipes stdout/stderr, and an undrained
      // pipe BLOCKS mpv's core mid-startup (black frozen window — happened
      // live). Diagnostics go to a log file next to the exe instead.
      '--terminal=no',
      '--log-file=$exeDir${Platform.pathSeparator}mpv.log',
      if (hwnd != null) '--wid=$hwnd' else '--fullscreen',
      if (startSeconds > 1) '--start=$startSeconds',
      // Tracks picked before Play (mpv ids are 1-based per type; sub 0 = off).
      if (audioId != null) '--aid=$audioId',
      if (subId != null) subId == 0 ? '--sid=no' : '--sid=$subId',
      '--hwdec=auto',
      '--keep-open=yes', // reaching EOF must not kill the process under us
      '--force-window=yes',
      if (hwnd != null) ...[
        // Embedded: the app owns input and forwards over IPC — don't let
        // mpv's child window grab keys and double-handle them. On-video
        // controls come from uosc (shipped in <exe>\mpv-config, themed
        // NASCinema amber): the only overlay that can live above the native
        // airspace. It shows on the forwarded mouse activity and autohides
        // with the cursor (--cursor-autohide drives it).
        '--input-default-bindings=no',
        '--input-vo-keyboard=no',
        '--osc=no',
        '--osd-bar=no',
        '--cursor-autohide=2500',
        // HDR passthrough: ask Windows to engage HDR and send the real PQ
        // signal instead of tone-mapping to a 203-nit SDR desktop image
        // (embedded mpv defaults to polite SDR compositing; the standalone
        // fullscreen tests looked right because they mode-switched the TV).
        '--target-colorspace-hint=yes',
        if (Directory('$exeDir${Platform.pathSeparator}mpv-config')
            .existsSync()) ...[
          '--config-dir=$exeDir${Platform.pathSeparator}mpv-config',
          // thumbfast decodes seek thumbnails in a second mpv — the same one.
          '--script-opts=thumbfast-mpv_path=$mpvPath',
        ],
      ] else ...[
        // Own-window (M1 stepping stone): mpv keeps its native keys + OSC so
        // the fullscreen window is controllable directly.
        '--osc=yes',
      ],
      '--osd-level=1',
      if (passthrough) ...[
        // Every lossless/Dolby format goes to the AVR untouched — Atmos
        // included. (TrueHD was decoded to PCM Aug 23 – Oct 1 over a
        // "MAT-packer bug" that turned out to be one bad Rogue One rip.)
        '--audio-spdif=truehd,dts-hd,eac3,ac3',
        // Anything that still decodes (FLAC/PCM/AAC/Opus tracks) goes out as
        // real multichannel: mpv's default auto-safe picked STEREO from the
        // Denon's 8-ch endpoint and downmixed every decoded TrueHD movie to
        // 2.0 for weeks (Denon read "Stereo", 2026-10-01).
        '--audio-channels=7.1,5.1,stereo',
        '--audio-exclusive=yes',
        // Keep a silent stream flowing while paused / seeking / buffering, so
        // the receiver never loses lock on the bitstream: pausing or
        // rewinding a Dolby Digital/DD+ show made the Denon crackle and pop
        // on re-sync (Mega-Brands, Whose Line — 2026-10-12/14). Turned on live
        // and confirmed; replaces the re-open-after-seek band-aid.
        '--audio-stream-silence=yes',
        '--wasapi-exclusive-buffer=100000',
        '--audio-buffer=1.0',
      ],
      // Big demuxer cache: smooth network direct-play, instant sub switches.
      '--cache=yes',
      '--demuxer-max-bytes=1GiB',
      '--demuxer-max-back-bytes=512MiB',
      '--demuxer-readahead-secs=60',
      // A dropped HTTP connection reconnects instead of reading as the end
      // of the file (Scooby-Doo stopped at ~0:55 and "ended", 2026-10-21).
      // The player screen also refuses an end-of-file that isn't near the end.
      '--stream-lavf-o=reconnect=1,reconnect_on_network_error=1,reconnect_delay_max=10',
      media,
    ];

    diag?.call('mpv launch: $mpvPath ${args.join(' ')}');
    final c = MpvController._();
    try {
      c._proc = await Process.start(mpvPath, args);
      // Drain stdout/stderr even with --terminal=no — an undrained child pipe
      // filling up blocks the child process. Never rely on "it won't write".
      c._proc!.stdout.listen((_) {});
      c._proc!.stderr.listen((_) {});
      // Kernel leash: if this app dies for ANY reason, Windows kills the mpv.
      leashProcess(c._proc!.pid, onDiag: diag);
    } catch (e) {
      diag?.call('mpv spawn failed: $e');
      return null;
    }

    c._ipc = await MpvIpc.connect(pipeName, onDiag: diag);
    if (c._ipc == null) {
      diag?.call('mpv IPC connect timed out (pipe $pipeName)');
      c._proc?.kill();
      return null;
    }
    diag?.call('mpv IPC connected (pipe $pipeName)');
    // Prove the channel end-to-end at launch: if the pipe is healthy this
    // round-trips; if it dies, the pipe-err diagnostics name the stage.
    unawaited(c._ipc!
        .get('mpv-version')
        .then((v) => diag?.call('mpv IPC round-trip: ${v ?? "NO REPLY"}')));

    c._wireObservers();
    // Exclusive-mode bitstream is endpoint-lottery (NVIDIA HDMI rejects the
    // 100ms buffer for DTS-HD that it happily takes for TrueHD, and a dead
    // audio device holds ALL playback hostage). Negotiate instead of freeze.
    if (passthrough) unawaited(c._audioFallbackLadder(diag));
    // If mpv exits on its own (crash, user Alt+F4 on the window), reflect it.
    c._ipc!.done.then((_) => c._disposed = true);
    unawaited(c._proc!.exitCode.then((code) {
      diag?.call('mpv exited ($code)');
      c._disposed = true;
    }));

    _live = c;
    return c;
  }

  void _wireObservers() {
    final ipc = _ipc!;
    ipc.observe('time-pos', (v) => position = (v as num?)?.toDouble() ?? position);
    ipc.observe('duration', (v) => duration = (v as num?)?.toDouble() ?? 0);
    ipc.observe('pause', (v) => paused = v == true);
    ipc.observe('sid', (v) => lastSid = v);
    ipc.observe('current-tracks/sub/external-filename',
        (v) => lastSubFile = v is String && v.isNotEmpty ? v : null);
    ipc.observe('volume', (v) => volume = (v as num?)?.toDouble() ?? volume);
    ipc.observe('mute', (v) => muted = v == true);
    ipc.observe('demuxer-cache-time',
        (v) => cacheTime = (v as num?)?.toDouble() ?? 0);
    ipc.observe('eof-reached', (v) => eofReached = v == true);
    // TrueHD bitstream: ffmpeg's spdif MAT packer trips on a jump in the
    // stream's frame timing — after a seek it logs "Unusual frame timing"
    // and keeps sending misaligned frames the Denon mutes (~50 s of silence).
    // Re-opening the audio track with NO seek gives it a fresh packer and the
    // sound returns (a seek re-trips it — the b51 resync's mistake). Proven
    // live on ELKO 2026-10-03. Only right after a seek: a seek already
    // interrupts playback, while files that trip mid-play on their own (that
    // Monsters, Inc. encode, ~every 50 s) would get a blip a minute.
    // Debounced so a burst of rewinds resets once.
    ipc.observe('seeking', (v) => _lastSeek = DateTime.now());
    ipc.command(['request_log_messages', 'warn']);
    _logSub = ipc.events.listen((e) {
      if (e['event'] == 'log-message' &&
          e['prefix'] == 'ffmpeg' &&
          '${e['text']}'.contains('Unusual frame timing') &&
          DateTime.now().difference(_lastSeek) < const Duration(seconds: 3)) {
        _audioResetTimer?.cancel();
        _audioResetTimer =
            Timer(const Duration(milliseconds: 400), _resetAudioTrack);
      }
    });
    ipc.observe('video-params', (v) {
      if (v is Map) {
        videoW = (v['w'] as num?)?.toInt();
        videoH = (v['h'] as num?)?.toInt();
      }
    });
    ipc.observe('audio-params', (v) {
      if (v is Map) {
        audioFormat = v['format']?.toString() ?? '';
        audioRate = (v['samplerate'] as num?)?.toInt() ?? 0;
        audioChannels = (v['channel-count'] as num?)?.toInt() ?? 0;
      }
    });
    // Bitstream guard: the movie's audio can go out untouched, but the
    // device is taking PCM — mpv fell back to DECODING (ELKO 2026-10-10: the
    // HDMI endpoint briefly reported no bitstream formats during a pause, and
    // mpv stayed on decoded 7.1 after it recovered). Retry bitstream by
    // re-opening the track (no seek), backing off, until it takes.
    ipc.observe('current-tracks/audio/codec',
        (v) => _audioCodec = v?.toString() ?? '');
    ipc.observe('audio-out-params', (v) {
      _outFormat = v is Map ? (v['format']?.toString() ?? '') : '';
      _checkBitstream();
    });
    ipc.observe('audio-bitrate',
        (v) => audioBitrate = (v as num?)?.toDouble() ?? 0);
    ipc.observe('hwdec-current', (v) => hwdec = v?.toString() ?? '');
    // uosc publishes the open menu's type here (null/absent when closed), so
    // the controller can drive the menu instead of the movie.
    ipc.observe('user-data/uosc/menu/type',
        (v) => menuOpen = v != null && v.toString().isNotEmpty);
    // uosc's fullscreen button flips mpv's own property — undo it and hand
    // the intent to the app window instead.
    ipc.observe('fullscreen', (v) {
      if (v == true) {
        ipc.set('fullscreen', false);
        onFullscreenRequest?.call();
      }
    });
  }

  StreamSubscription<Map<String, dynamic>>? _logSub;
  Timer? _audioResetTimer;
  DateTime _lastSeek = DateTime.fromMillisecondsSinceEpoch(0);

  String _audioCodec = '';
  String _outFormat = '';
  Timer? _bitstreamTimer;
  int _bitstreamTries = 0;
  bool _pcmByChoice = false; // the fallback ladder chose PCM on purpose
  static const _bitstreamable = {'truehd', 'dts', 'eac3', 'ac3'};
  static const _bitstreamBackoff = [4, 10, 30, 60, 60, 60]; // seconds

  void _checkBitstream() {
    if (_outFormat.startsWith('spdif')) {
      _bitstreamTries = 0; // healthy — a later hiccup gets a fresh ladder
      _bitstreamTimer?.cancel();
      return;
    }
    if (_pcmByChoice ||
        _outFormat.isEmpty ||
        !_bitstreamable.contains(_audioCodec)) {
      return;
    }
    if (_bitstreamTimer?.isActive ?? false) return;
    if (_bitstreamTries >= _bitstreamBackoff.length) return; // device can't
    final wait = _bitstreamBackoff[_bitstreamTries++];
    _bitstreamTimer = Timer(Duration(seconds: wait), () async {
      if (_disposed || _outFormat.startsWith('spdif') || _outFormat.isEmpty) {
        return;
      }
      await _resetAudioTrack();
    });
  }

  Future<void> _resetAudioTrack() async {
    final ipc = _ipc;
    if (ipc == null || _disposed) return;
    final aid = await ipc.get('aid');
    if (aid == null || aid == false || _disposed) return;
    ipc.set('aid', 'no');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!_disposed) ipc.set('aid', aid);
  }

  /// Container fps once demuxing starts (null until the file is open).
  Future<double?> containerFps() async {
    final v = await _ipc?.get('container-fps');
    return v is num ? v.toDouble() : null;
  }

  /// Make mpv re-read the display's colour space (after Windows HDR flips):
  /// cycling the hint re-evaluates the swapchain's target.
  Future<void> refreshTargetColorspace() async {
    _ipc?.set('target-colorspace-hint', false);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _ipc?.set('target-colorspace-hint', true);
  }

  /// The source's transfer curve once decoding starts ("pq"/"hlg" = HDR,
  /// "bt.1886"/"srgb" = SDR) — what mpv actually decodes, not the library's
  /// hdr flag (which misses some Dolby Vision files).
  Future<String?> videoGamma() async {
    final v = await _ipc?.get('video-params/gamma');
    return v is String && v.isNotEmpty ? v : null;
  }

  /// Re-check the audio chain and rebuild it if the device died — a display
  /// mode switch (refresh-rate match) renegotiates HDMI and can drop the
  /// exclusive endpoint out from under mpv.
  Future<void> ensureAudioAlive({void Function(String line)? diag}) async {
    if (_disposed) return;
    if (await _audioAlive()) return;
    diag?.call('audio: dead after display change — reinitializing');
    await _reinitAudio();
  }

  /// True once mpv's audio output actually initialized (device accepted).
  /// MUST be `current-ao` — `audio-params` reports the DECODER's format and
  /// is happily non-empty while the audio device is dead (false-positive
  /// confirmed live on JP's DTS-HD).
  Future<bool> _audioAlive() async {
    final ao = await _ipc?.get('current-ao');
    return ao is String && ao.isNotEmpty;
  }

  /// Drop + re-select the audio track so mpv rebuilds the whole audio chain
  /// with whatever options are now set (also un-freezes playback stalled on a
  /// dead audio device).
  Future<void> _reinitAudio() async {
    _ipc?.set('aid', 'no');
    await Future.delayed(const Duration(milliseconds: 500));
    _ipc?.set('aid', 'auto');
  }

  /// Bitstream-first, degrade-gracefully, always-play:
  ///   exclusive @100ms → @50ms → @device default → lossless PCM decode.
  /// Verified live: JP's DTS-HD hit AUDCLNT_E_ENDPOINT_CREATE_FAILED at
  /// 100ms on the NVIDIA HDMI endpoint that runs TrueHD at 100ms fine.
  Future<void> _audioFallbackLadder(void Function(String)? diag) async {
    await Future.delayed(const Duration(seconds: 3)); // let first init land
    if (_disposed) return;
    if (await _audioAlive()) {
      diag?.call('audio: exclusive bitstream OK (100ms buffer)');
      return;
    }
    for (final buf in ['50000', 'default']) {
      diag?.call('audio dead — retrying exclusive buffer=$buf');
      _ipc?.set('options/wasapi-exclusive-buffer', buf);
      await _reinitAudio();
      await Future.delayed(const Duration(seconds: 3));
      if (_disposed) return;
      if (await _audioAlive()) {
        diag?.call('audio recovered: exclusive bitstream (buffer=$buf)');
        return;
      }
    }
    diag?.call('audio: bitstream refused by endpoint — lossless PCM fallback');
    _pcmByChoice = true; // the bitstream guard stands down
    _ipc?.set('options/audio-spdif', '');
    _ipc?.set('options/audio-exclusive', 'no');
    await _reinitAudio();
  }

  // --- controls (the seam + the phone remote both land here) ----------------

  void seek(double seconds) =>
      _ipc?.command(['seek', seconds, 'absolute', 'exact']);

  void togglePlay() => _ipc?.command(['cycle', 'pause']);

  /// Relative seek (controller skips), keyframe-fast.
  void seekBy(double seconds) => _ipc?.command(['seek', seconds, 'relative']);

  /// Previous/next chapter.
  void chapter(int delta) => _ipc?.command(['add', 'chapter', delta]);

  /// Run a uosc binding: menu, audio, subtitles, chapters, flash-timeline,
  /// flash-ui, flash-pause-indicator, toggle-ui …
  void uosc(String binding) =>
      _ipc?.command(['script-binding', 'uosc/$binding']);

  /// Synthetic key into mpv's input (uosc's open menu binds UP/DOWN/ENTER/ESC).
  void keypress(String key) => _ipc?.command(['keypress', key]);

  /// True while a uosc menu is open (observed from uosc's user-data).
  bool menuOpen = false;

  /// A custom uosc menu (e.g. Versions): items' `value` is the command run on
  /// select. JSON per uosc's open-menu API.
  void openMenu(Map<String, Object?> menu) =>
      _ipc?.command(['script-message-to', 'uosc', 'open-menu', jsonEncode(menu)]);

  /// New contents for a custom menu that's open (ignored if it was closed).
  void updateMenu(Map<String, Object?> menu) =>
      _ipc?.command(['script-message-to', 'uosc', 'update-menu', jsonEncode(menu)]);

  /// The button legend, drawn by mpv just above the timeline — the only way
  /// to put anything over the native video. Buttons are the Kenney Xbox
  /// prompt font (bundled in mpv-config/fonts, CC0) tinted Xbox colors; a few
  /// seconds, then it's removed.
  ///
  /// Drawn with `osd-overlay` (ASS events as data), not `show-text`: that one
  /// needs `${osd-ass-cc/0}` property expansion, which this mpv (0.41) no
  /// longer does for IPC array commands — the legend came out as a wall of
  /// raw ASS code over the movie (2026-09-27).
  static const _hintsOverlayId = 7;
  Timer? _hintsTimer;

  void showHints({bool versions = false}) {
    String glyph(int codepoint, int rgb) {
      // ASS colours are &HBBGGRR&.
      final bgr = ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | ((rgb >> 16) & 0xFF);
      return '{\\fnKenney Input Xbox Series}{\\fs26}'
          '{\\1c&H${bgr.toRadixString(16).padLeft(6, '0')}&}'
          '${String.fromCharCode(codepoint)}'
          '{\\fnSegoe UI Semibold}{\\fs18}{\\1c&HFFF1EE&}\\h';
    }

    const light = 0xEEF1FF;
    final items = [
      '${glyph(0xE00C, 0x3CB44A)}Pause', // A (green)
      '${glyph(0xE026, light)}Skip 10s', // d-pad ◀▶
      '${glyph(0xE043, light)}${glyph(0xE049, light)}Chapters', // LB RB
      '${glyph(0xE010, 0x2D7EDC)}Audio', // X (blue)
      '${glyph(0xE012, 0xF2C230)}Subtitles', // Y (yellow)
      if (versions) '${glyph(0xE024, light)}Versions', // d-pad ▼
      '${glyph(0xE014, light)}Menu', // Menu (Start)
      '${glyph(0xE00E, 0xE0413A)}Back', // B (red)
    ];
    // 1280x720 canvas: one compact line pinned just above uosc's timeline
    // (not over its controls row). Previewed with libass before shipping.
    final line = '{\\an2\\pos(640,672)\\bord1.5\\3c&H270E0A&\\shad0}'
        '${items.join('\\h\\h\\h\\h\\h')}';
    void draw(int alpha) => _ipc?.command([
          'osd-overlay', _hintsOverlayId, 'ass-events',
          '{\\alpha&H${alpha.toRadixString(16).padLeft(2, '0')}&}$line',
          1280, 720,
        ]);
    draw(0);
    // Up as long as uosc's timeline flash (flash_duration=3000), then fade out
    // with it: an overlay can't animate itself, so step its transparency.
    _hintsTimer?.cancel();
    var step = 0;
    _hintsTimer = Timer(const Duration(milliseconds: 3000), () {
      _hintsTimer = Timer.periodic(const Duration(milliseconds: 60), (t) {
        if (_disposed) return t.cancel();
        step++;
        if (step >= 5) {
          t.cancel();
          _ipc?.command(['osd-overlay', _hintsOverlayId, 'none', '']);
        } else {
          draw(step * 0x33); // 20% … 80% transparent
        }
      });
    });
  }

  /// Swap to another file in the running player (another version of the
  /// movie) at [start] seconds, preferring audio in [alang]. mpv ≥ 0.38 form:
  /// `loadfile <url> replace <index> <options>`.
  void loadFile(String media, {double start = 0, String? alang}) {
    final opts = [
      'start=${start.toStringAsFixed(1)}',
      if (alang != null && alang.isNotEmpty) 'alang=$alang',
    ].join(',');
    _ipc?.command(['loadfile', media, 'replace', -1, opts]);
  }

  /// Language of the audio track playing now (to carry across versions).
  Future<String?> currentAudioLang() async {
    final v = await _ipc?.get('current-tracks/audio/lang');
    return v?.toString();
  }

  void setPaused(bool p) => _ipc?.set('pause', p);

  // Raw mpv access for the remote control (track-list, aid/sid/vid,
  // ao-reload …) — everything else goes through the named helpers above.
  Future<dynamic> getProperty(String name) async => _ipc?.get(name);
  void setProperty(String name, Object? value) => _ipc?.set(name, value);
  void command(List<Object?> args) => _ipc?.command(args);

  /// 0..1 like the web `<video>`; mpv wants 0..100.
  void setVolume(double v01) =>
      _ipc?.set('volume', (v01.clamp(0.0, 1.0) * 100).round());

  void toggleMute() => _ipc?.command(['cycle', 'mute']);

  void setMute(bool m) => _ipc?.set('mute', m);

  /// Show a raw premultiplied-BGRA bitmap file ([w]x[h], window pixels, drawn
  /// 1:1 at the top-left) above the video as overlay [id] — how the hero reel
  /// puts its logo + scrim over native video without any Flutter frames.
  void overlayImage(int id, String path, int w, int h) =>
      _ipc?.command(['overlay-add', id, 0, 0, path, 0, 'bgra', w, h, w * 4]);

  void overlayRemove(int id) => _ipc?.command(['overlay-remove', id]);

  static const _coverOverlayId = 5;

  /// Full-window black layer above everything mpv draws, [alpha] 0 = opaque
  /// … 255 = gone. Stepped by the caller to fade (overlays can't animate).
  void cover(int alpha) {
    if (alpha >= 255) {
      _ipc?.command(['osd-overlay', _coverOverlayId, 'none', '']);
      return;
    }
    final a = alpha.clamp(0, 254).toRadixString(16).padLeft(2, '0');
    _ipc?.command([
      'osd-overlay', _coverOverlayId, 'ass-events',
      '{\\an7\\pos(0,0)\\bord0\\shad0\\1c&H000000&\\alpha&H$a&\\p1}'
          'm 0 0 l 1280 0 1280 720 0 720{\\p0}',
      1280, 720, 10, // z above the reel's logo overlay
    ]);
  }

  /// Hide uosc elements (comma list) for this player — the hero reel wants
  /// no spinner/timeline/controls. uosc's own `disable-elements` message.
  void uoscDisable(String elements) => _ipc?.command(
      ['script-message-to', 'uosc', 'disable-elements', 'nascinema-reel', elements]);

  /// Load a sidecar subtitle (backend WebVTT URL) and select it.
  void setSubtitleUri(String url) =>
      _ipc?.command(['sub-add', url, 'select']);

  /// Add a server subtitle to mpv's own track menu (the one the controller
  /// uses), selected or not.
  void addSubtitle(String url, String title, {String lang = 'und', bool select = false}) =>
      _ipc?.command(['sub-add', url, select ? 'select' : 'auto', title, lang]);

  void clearSubtitle() => _ipc?.set('sid', 'no');

  /// Positive = subs shown later (matches the web player's cue-shift sign).
  void setSubDelay(double seconds) => _ipc?.set('sub-delay', seconds);

  /// One-off OSD text (amber-themed later; used for connect toasts / debug).
  void showText(String text, {int ms = 2000}) =>
      _ipc?.command(['show-text', text, ms]);

  // --- input forwarding (host owns input in --wid mode; harness-proven) -----

  /// Pointer position in PHYSICAL pixels relative to the video child window.
  void mouseMove(int x, int y) => _ipc?.command(['mouse', x, y]);

  void mouseLeftDown() => _ipc?.command(['keydown', 'MBTN_LEFT']);

  void mouseLeftUp() => _ipc?.command(['keyup', 'MBTN_LEFT']);

  /// Host-driven OSC visibility — deterministic show-on-move/hide-on-idle
  /// instead of trusting mpv's hover detection with synthetic events.
  void setOscVisible(bool visible) {
    _ipc?.command(['script-message', 'osc-visibility',
        visible ? 'always' : 'never', 'no-osd']);
    // uosc's own knob: hold every element visible, or let proximity decide.
    _ipc?.command(['script-message-to', 'uosc', 'set-min-visibility',
        visible ? '1' : '0']);
  }

  /// mpv's built-in stats page, rendered inside the video itself — the only
  /// place an overlay can live above the native airspace.
  void toggleStatsOverlay() =>
      _ipc?.command(['script-binding', 'stats/display-stats-toggle']);

  /// mpv's own view of its window vs the displayed video size (letterbox
  /// debugging: our windows all agree, so ask the renderer what IT thinks).
  Future<String> videoGeometry() async {
    final ow = await _ipc?.get('osd-width');
    final oh = await _ipc?.get('osd-height');
    final dw = await _ipc?.get('dwidth');
    final dh = await _ipc?.get('dheight');
    return 'mpv-window=${ow}x$oh video-display=${dw}x$dh';
  }

  Map<String, String> stats() {
    final out = <String, String>{'Engine': 'mpv (native, direct)'};
    if ((videoW ?? 0) > 0 && (videoH ?? 0) > 0) {
      out['Video out'] = '$videoW×$videoH';
    }
    if (hwdec.isNotEmpty && hwdec != 'no') out['Hwdec'] = hwdec;
    final aud = <String>[];
    if (audioFormat.isNotEmpty) aud.add(audioFormat);
    if (audioRate > 0) aud.add('${(audioRate / 1000).toStringAsFixed(1)} kHz');
    if (audioChannels > 0) aud.add('$audioChannels ch');
    if (aud.isNotEmpty) out['Audio out'] = aud.join(' · ');
    if (audioBitrate > 0) {
      out['Audio bitrate'] = '${(audioBitrate / 1000).round()} kbps';
    }
    return out;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _hintsTimer?.cancel();
    _audioResetTimer?.cancel();
    _bitstreamTimer?.cancel();
    await _logSub?.cancel();
    if (_live == this) _live = null;
    try {
      await _ipc?.quit();
    } catch (_) {}
    // Belt & braces: if quit didn't land, kill — we must never leak a process
    // holding the exclusive audio device.
    final p = _proc;
    if (p != null) {
      final died = await p.exitCode
          .timeout(const Duration(seconds: 3), onTimeout: () => -1);
      if (died == -1) p.kill(ProcessSignal.sigkill);
    }
  }
}
