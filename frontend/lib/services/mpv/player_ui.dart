/// The player's own screen over the film: logo, clock, who's in it, timeline
/// and buttons - and, one press further, the panel with the cast and facts.
///
/// mpv draws it, from small bitmaps painted off screen (player_ui_art.dart).
/// Measured on 2026-12-28 with a 4K HDR film: one full-screen picture holds
/// mpv up for 25-65 ms (a film frame lasts 42), these pieces for about 11, and
/// they dropped no frames going up, down, fading, or redrawing 5x a second.
/// Painting alone drops none either, but painting and showing at the same
/// moment did (about one frame every other time it came up). So: only pieces
/// that hold something, gradients one pixel thin and stretched by mpv, painted
/// ahead while nothing is up, and never a Flutter frame.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:flutter/painting.dart';

import '../../models/player_info.dart';
import '../../widgets/pad_hints.dart' show PadGlyph;
import '../gamepad/pad_button.dart';
import 'player_ui_art.dart';

enum PlayerUiMode { off, main, panel }

typedef UiBitmap = ({Uint8List bgra, int width, int height});

class PlayerUi {
  PlayerUi({
    required this.command,
    required this.getProp,
    required this.store,
    required this.loadPeople,
    this.onChanged,
    this.log,
  });

  final void Function(List<Object?> args) command; // to mpv
  final Future<dynamic> Function(String name) getProp;

  /// Puts bytes where mpv can read them; the path, or null if it can't.
  final Future<String?> Function(String name, Uint8List bytes) store;
  final Future<PlayerPeople?> Function() loadPeople;

  /// It went up or came down.
  final void Function()? onChanged;
  final void Function(String line)? log;

  /// Tests stand in for the two engine calls that need a real screen.
  @visibleForTesting
  static Future<UiBitmap> Function(UiPiece piece, PlayerUiState state, double scale, int steps)? debugPaint;
  @visibleForTesting
  static Future<ui.Image?> Function(ImageProvider p)? debugImage;

  /// Up this long after the last press, while playing.
  static const linger = Duration(seconds: 5);
  static const _panelLinger = Duration(minutes: 3); // asleep with it open

  final state = PlayerUiState();
  PlayerUiMode _mode = PlayerUiMode.off;
  PlayerUiMode get mode => _mode;
  bool get up => _mode != PlayerUiMode.off;

  static const _steps = 4; // of the fade
  // Repainted while they're up, so painted once, not per step: they just appear.
  static int _stepsOf(String name) => name == 'panel' || name == 'bar' ? 1 : _steps;
  // Between painting something and handing it to mpv (a film frame and a half).
  static const _breath = Duration(milliseconds: 60);
  static const _stepTime = Duration(milliseconds: 40);
  // Small ones first: each one added makes mpv copy all that's up already.
  static const _parts = {
    PlayerUiMode.off: <String>[],
    PlayerUiMode.main: ['top', 'bottom', 'clock', 'logo', 'title', 'hints', 'bar', 'cast'],
    PlayerUiMode.panel: ['top', 'foot', 'side', 'logo', 'panelHints', 'panel'],
  };

  int _w = 0, _h = 0; // the video window, in pixels
  final _ready = <String, ({String path, int width, int height})>{};
  final _shown = <String>{};
  final _dirty = <String>{};
  final _version = <String, int>{}; // what's painted may be old by the time it's done
  Timer? _ahead;
  final _slot = <String, int>{};
  Future<void> _queue = Future.value();
  bool _updating = false;
  int _gen = 0; // the newest change of screen; an older one stops where it is
  bool _disposed = false;

  Timer? _idle;
  bool _idleDone = false;
  int _second = -1;
  String _minute = '';
  bool _peopleAsked = false;
  double _chaptersOf = -1; // the length of the film they were last asked for
  int _ticks = 0;
  int _title = 0; // bumps with each title, so late answers don't land on the next

  // ── what's playing ───────────────────────────────────────────────────────

  /// A new title (its details may follow in a second call).
  void setInfo(PlayerInfo info) {
    final title = ++_title;
    _peopleAsked = false;
    _chaptersOf = -1;
    state
      ..info = info
      ..people = null
      ..logo = null
      ..onScreen = info.onScreenAt(state.position)
      ..tab = 0
      ..focus.fillRange(0, 3, 0);
    state.photos.clear();
    _refresh(const ['logo', 'title', 'cast', 'panel']);
    unawaited(_loadGlyphs());
    if (info.logo != null) {
      unawaited(_image(NetworkImage(info.logo!)).then((img) {
        if (img == null || title != _title || _disposed) return;
        state.logo = img;
        _refresh(const ['logo']);
      }));
    }
    // The row first; the rest of the faces when the panel opens.
    // (Anyone can be on screen when it comes up: with a scan, that's everyone.)
    unawaited(_loadFaces(info.onScreen.isEmpty ? info.cast.take(8) : info.cast, title));
    if (_mode == PlayerUiMode.panel) _loadPanel();
  }

  Future<void> _loadFaces(Iterable<PlayerPerson> people, int title) async {
    final urls = {for (final p in people) ?p.photo}..removeAll(state.photos.keys);
    if (urls.isEmpty) return;
    await Future.wait([
      for (final url in urls)
        _image(NetworkImage(url)).then((img) {
          if (img != null && title == _title && !_disposed) state.photos[url] = img;
        })
    ]);
    if (title == _title) _refresh(const ['cast', 'panel']);
  }

  void _loadPanel() {
    unawaited(_loadFaces(state.info.cast, _title));
    if (_peopleAsked) return;
    _peopleAsked = true;
    final title = _title;
    unawaited(loadPeople().then((p) {
      if (title != _title || _disposed) return;
      if (p == null) {
        _peopleAsked = false; // ask again next time it opens
        return;
      }
      state.people = p;
      _refresh(const ['panel']);
    }));
  }

  /// The film's own chapters. Asked again every second: the length can come
  /// from the server before mpv has the file open (no chapters then, or the
  /// last episode's), and nothing says when that's over.
  Future<void> _loadChapters() async {
    final of = _chaptersOf = state.duration, title = _title;
    final list = of > 0 ? await getProp('chapter-list') : null;
    if (_disposed || title != _title || of != _chaptersOf) return;
    final now = [
      if (list is List)
        for (final c in list)
          if (c is Map && c['time'] is num) (c['time'] as num).toDouble()
    ]..sort();
    if (listEquals(now, state.chapters)) return;
    state.chapters = now;
    _refresh(const ['bar', 'hints']);
  }

  Future<void> _loadGlyphs() async {
    if (state.glyphs.isNotEmpty) return;
    for (final g in PadGlyph.values) {
      final img = await _image(AssetImage(g.asset));
      if (img != null) state.glyphs[g] = img;
    }
    _refresh(const ['hints', 'panelHints']);
  }

  static Future<ui.Image?> _image(ImageProvider p) {
    final test = debugImage;
    if (test != null) return test(p);
    final done = Completer<ui.Image?>();
    final stream = p.resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener((i, _) {
      if (!done.isCompleted) done.complete(i.image.clone());
      i.dispose();
      stream.removeListener(l);
    }, onError: (_, _) {
      if (!done.isCompleted) done.complete(null);
      stream.removeListener(l);
    });
    stream.addListener(l);
    return done.future;
  }

  // ── up and down ──────────────────────────────────────────────────────────

  /// A press: the main screen comes up (or stays up longer). [at] = where a
  /// held skip will land, shown before mpv gets there.
  void show({double? at}) {
    _touch(linger);
    if (at != null) state.position = at;
    if (_mode == PlayerUiMode.off) {
      _go(PlayerUiMode.main);
    } else if (at != null) {
      _refresh(const ['bar']);
      _lookAgain();
    }
  }

  /// Who's in the picture now? True if that changed.
  bool _look() {
    final now = state.info.onScreenAt(state.position);
    if (listEquals(now, state.onScreen)) return false;
    state.onScreen = now;
    state.focus[0] = 0;
    return true;
  }

  /// The film jumped, or stopped: another picture under the same screen.
  /// (Not at every cut: names that keep moving can't be read.)
  void _lookAgain() {
    if (_mode == PlayerUiMode.main && _look()) _refresh(const ['cast', 'panel']);
  }

  void openPanel() {
    _touch(_panelLinger);
    _loadPanel();
    _go(PlayerUiMode.panel);
  }

  void hide() {
    _idle?.cancel();
    if (up) _go(PlayerUiMode.off);
  }

  void _touch(Duration d) {
    _idleDone = false;
    _idle?.cancel();
    _idle = Timer(d, () => _idleDone = true); // tick() acts on it
  }

  /// The panel's buttons. False = not one of its own.
  bool panelPad(PadButton b) {
    if (_mode != PlayerUiMode.panel) return false;
    _touch(_panelLinger);
    final count = [state.cast.length, state.facts.length, 0][state.tab];
    switch (b) {
      case PadButton.up || PadButton.down:
        final to = state.focus[state.tab] + (b == PadButton.down ? 1 : -1);
        if (to < 0 || to >= count) return true;
        state.focus[state.tab] = to;
        _refresh(const ['panel']);
      case PadButton.lb || PadButton.rb:
        final to = state.tab + (b == PadButton.rb ? 1 : -1);
        if (to < 0 || to >= PlayerUiState.tabs.length) return true;
        state.tab = to;
        _refresh(const ['panel', 'panelHints']);
      case PadButton.b:
        hide(); // paused: the main screen takes its place (tick)
      case PadButton.left || PadButton.right:
        break;
      default:
        return false;
    }
    return true;
  }

  /// A few times a second, with what mpv says. [blocked]: a menu or another
  /// screen has the picture. [seeking]: a held skip decides the time shown.
  void tick({
    required double position,
    required double duration,
    required bool paused,
    bool blocked = false,
    bool seeking = false,
    bool skipIntro = false,
    bool versions = false,
  }) {
    if (_disposed) return;
    final moved = (position - state.position).abs() > 3 || paused != state.paused;
    final buttons = paused != state.paused || skipIntro != state.skipIntro || versions != state.versions;
    state
      ..duration = duration
      ..paused = paused
      ..skipIntro = skipIntro
      ..versions = versions
      ..now = DateTime.now();
    if (!seeking) state.position = position;
    if (duration != _chaptersOf || ++_ticks % 4 == 0) unawaited(_loadChapters());
    if (buttons) _refresh(const ['hints', 'panelHints']);
    final minute = '${uiClock(state.now)} ${uiEndsAt(state)}';
    if (minute != _minute) {
      _minute = minute;
      _refresh(const ['clock']);
    }
    if (blocked) return hide();
    if (!up) {
      if (paused) show();
      return;
    }
    if (_idleDone && !paused) return hide();
    if (moved) _lookAgain();
    final second = state.position.floor();
    if (second != _second) {
      _second = second;
      _refresh(const ['bar']);
    }
  }

  void dispose() {
    _disposed = true;
    _gen++;
    _idle?.cancel();
    _ahead?.cancel();
  }

  // ── drawing ──────────────────────────────────────────────────────────────

  void _go(PlayerUiMode to) {
    if (_mode == to || _disposed) return;
    _mode = to;
    final gen = ++_gen;
    // The one thing that's always out of date by the time it comes up.
    if (to == PlayerUiMode.main) {
      _ready.remove('bar');
      if (_look()) _outdate(const ['cast', 'panel']);
    }
    _moveSubtitles(to);
    onChanged?.call();
    _run(() => _present(to, gen));
  }

  void _run(Future<void> Function() op) =>
      _queue = _queue.then((_) => _disposed ? null : op()).catchError((Object e) => log?.call('player ui: $e'));

  /// Text subtitles step out of the way: above the cast row, or beside the panel.
  void _moveSubtitles(PlayerUiMode to) {
    command(['set', 'sub-pos', switch (to) { PlayerUiMode.main => '62', PlayerUiMode.panel => '88', _ => '100' }]);
    command(['set', 'sub-align-x', to == PlayerUiMode.panel ? 'left' : 'center']);
    // The longest lines would run under the panel at full size.
    command(['set', 'sub-scale', to == PlayerUiMode.panel ? '0.85' : '1']);
  }

  Future<bool> _measure() async {
    final w = await getProp('osd-width'), h = await getProp('osd-height');
    if (w is! num || h is! num || w < 64 || h < 64) return false;
    if (w.round() != _w || h.round() != _h) {
      _w = w.round();
      _h = h.round();
      _ready.clear();
      // What's up was drawn for the old size: all of it again, not piece by piece.
      if (_shown.isNotEmpty) {
        final gen = _gen;
        _run(() async {
          if (gen == _gen) await _present(_mode, gen);
        });
      }
    }
    return true;
  }

  /// 1920x1080 design units to window pixels, centered in a window of another shape.
  double get _scale => _w / _h > 16 / 9 ? _h / 1080 : _w / 1920;

  Future<void> _present(PlayerUiMode to, int gen) async {
    final names = _parts[to]!;
    if (names.isEmpty) {
      for (var step = _steps - 2; step >= 0; step--) {
        if (gen != _gen) return; // back up again: that one takes over from here
        for (final n in _shown.toList()) {
          _stepsOf(n) > 1 ? _place(n, step) : _clear([n]);
        }
        await Future<void>.delayed(_stepTime);
      }
      if (gen == _gen) _clear(_shown.toList());
      return;
    }
    if (!await _measure()) {
      if (gen != _gen) return;
      _mode = PlayerUiMode.off; // no window yet: the next press tries again
      _moveSubtitles(_mode);
      onChanged?.call();
      return;
    }
    var painted = false;
    for (final n in names) {
      for (var i = 0; i < 3 && !_ready.containsKey(n); i++) {
        await _paint(n);
        painted = true;
        if (gen != _gen) return;
      }
    }
    if (painted) await Future<void>.delayed(_breath);
    if (gen != _gen) return;
    _clear([for (final n in _shown) if (!names.contains(n)) n]);
    final fresh = [for (final n in names) if (!_shown.contains(n)) n];
    for (final n in names) {
      if (!fresh.contains(n)) _place(n, _steps - 1);
    }
    for (var step = 0; step < _steps; step++) {
      if (gen != _gen) return;
      for (final n in fresh) {
        if (step == 0 || _stepsOf(n) > 1) _place(n, step);
      }
      if (step < _steps - 1) await Future<void>.delayed(_stepTime);
    }
  }

  /// Paint what isn't up, so that coming up is only showing it.
  void _paintAhead() {
    _ahead?.cancel();
    _ahead = Timer(const Duration(milliseconds: 400), () {
      final gen = _gen;
      _run(() async {
        if (!await _measure()) return;
        for (final n in uiPieces.keys) {
          if (gen != _gen) return _paintAhead(); // it's coming up: that goes first
          if (n != 'bar' && !_ready.containsKey(n) && !_parts[_mode]!.contains(n)) await _paint(n);
        }
      });
    });
  }

  void _outdate(List<String> names) {
    for (final n in names) {
      _version[n] = (_version[n] ?? 0) + 1;
      _ready.remove(n);
    }
  }

  /// Repaint these; the ones on screen change in place, the rest ahead of time.
  void _refresh(List<String> names) {
    if (_disposed) return;
    for (final n in names) {
      _version[n] = (_version[n] ?? 0) + 1;
      if (_parts[_mode]!.contains(n)) {
        _dirty.add(n);
      } else {
        _ready.remove(n);
        _paintAhead();
      }
    }
    if (_dirty.isEmpty || _updating) return;
    _updating = true;
    _run(() async {
      // Held buttons ask faster than this paints: one pass takes them all.
      _updating = false;
      await _measure(); // the window may have grown since
      final now = _dirty.toList();
      _dirty.clear();
      for (final n in now) {
        await _paint(n);
      }
      if (_shown.isEmpty) return;
      await Future<void>.delayed(_breath);
      for (final n in now) {
        if (_shown.contains(n) && _parts[_mode]!.contains(n)) _place(n, _steps - 1);
      }
    });
  }

  Future<void> _paint(String name) async {
    if (_w == 0) return;
    final piece = uiPieces[name]!, version = _version[name];
    final b = await (debugPaint ?? _raster)(piece, state, _scale, _stepsOf(name));
    // Two files in turn: mpv may still be reading the last one.
    final slot = _slot[name] = 1 - (_slot[name] ?? 0);
    final path = await store('${name}_$slot', b.bgra);
    if (path == null || _disposed || version != _version[name]) return;
    _ready[name] = (path: path, width: b.width, height: b.height);
  }

  void _place(String name, int step) {
    final r = _ready[name];
    if (r == null) return;
    final piece = uiPieces[name]!, k = _scale;
    // Stretch across the whole window, bars and all.
    final wide = piece.stretch == Axis.horizontal, tall = piece.stretch == Axis.vertical;
    final x = wide ? 0 : ((_w - 1920 * k) / 2 + piece.rect.left * k).round();
    final y = tall ? 0 : ((_h - 1080 * k) / 2 + piece.rect.top * k).round();
    if (_stepsOf(name) == 1) step = 0;
    command([
      'overlay-add', piece.id, x, y, r.path, step * r.width * r.height * 4, 'bgra',
      r.width, r.height, r.width * 4,
      wide ? _w : r.width, tall ? _h : r.height,
    ]);
    _shown.add(name);
  }

  void _clear(List<String> names) {
    for (final n in names) {
      command(['overlay-remove', uiPieces[n]!.id]);
      _shown.remove(n);
    }
  }

  /// The piece at each step of the fade, one under the other, as mpv wants it
  /// (premultiplied BGRA: the color filter swaps red and blue on the way).
  static Future<UiBitmap> _raster(
      UiPiece piece, PlayerUiState state, double scale, int steps) async {
    final w = piece.stretch == Axis.horizontal ? 1 : (piece.rect.width * scale).ceil();
    final h = piece.stretch == Axis.vertical ? 1 : (piece.rect.height * scale).ceil();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final one = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    for (var step = 0; step < steps; step++) {
      c.save();
      c.translate(0, (step * h).toDouble());
      c.clipRect(one);
      c.saveLayer(
          one,
          Paint()
            ..colorFilter = ColorFilter.matrix([
              0, 0, 1, 0, 0, //
              0, 1, 0, 0, 0, //
              1, 0, 0, 0, 0, //
              0, 0, 0, (step + 1) / steps, 0,
            ]));
      c.scale(scale);
      piece.paint(c, state);
      c.restore();
      c.restore();
    }
    final picture = rec.endRecording();
    final img = await picture.toImage(w, h * steps);
    final data = await img.toByteData();
    picture.dispose();
    img.dispose();
    return (bgra: data!.buffer.asUint8List(), width: w, height: h);
  }
}
