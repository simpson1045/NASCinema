/// The look of the player's own screen (mockups/player-ui), painted straight
/// onto a canvas in 1920x1080 space. No widgets: this ends up as small bitmaps
/// mpv shows over the film (player_ui.dart), and a Flutter frame under a
/// playing film can drop one of the film's.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../models/player_info.dart';
import '../../widgets/pad_hints.dart' show PadGlyph;

const _ink = Color(0xFF0A0E27);
const _light = Color(0xFFEEF1FF);
const _soft = Color(0xFFC3C9E6);
const _muted = Color(0xFFA9B1D6);
const _amber = Color(0xFFFFB020);

/// Everything the painters read. The controller owns and changes it.
class PlayerUiState {
  PlayerInfo info = const PlayerInfo(title: '');
  PlayerPeople? people;
  double position = 0;
  double duration = 0;
  bool paused = false;
  bool skipIntro = false; // A skips the intro right now
  bool versions = false; // Down has something to open
  List<double> chapters = const []; // where each one starts; empty = none to skip between
  DateTime now = DateTime.now();
  int tab = 0;
  final focus = [0, 0, 0]; // per tab

  ui.Image? logo;
  final photos = <String, ui.Image>{};
  final glyphs = <PadGlyph, ui.Image>{};

  List<PlayerFact> get facts => [...info.facts, ...?people?.facts];

  /// Who's in the picture, as of when the screen came up: it holds still while
  /// you read it. They lead the row and the panel's list.
  List<int> onScreen = const [];
  List<PlayerPerson> get cast => onScreen.isEmpty
      ? info.cast
      : [
          for (final id in onScreen) ...info.cast.where((p) => p.id == id),
          ...info.cast.where((p) => !onScreen.contains(p.id)),
        ];
  static const tabs = ['Cast', 'Did you know', 'About'];
}

/// One part of the screen, repainted on its own.
class UiPiece {
  const UiPiece(this.id, this.rect, this.paint, {this.stretch});

  final int id; // mpv's overlay id; higher draws on top
  final Rect rect;
  final void Function(Canvas c, PlayerUiState s) paint; // from the rect's corner
  /// A gradient: painted one pixel thin along this axis, stretched by mpv.
  final Axis? stretch;
}

/// By name. Lowest ids at the back.
final uiPieces = <String, UiPiece>{
  'top': UiPiece(20, const Rect.fromLTWH(0, 0, 1920, 367), _topShade, stretch: Axis.horizontal),
  'bottom': UiPiece(21, const Rect.fromLTWH(0, 518, 1920, 562), _bottomShade, stretch: Axis.horizontal),
  'foot': UiPiece(22, const Rect.fromLTWH(0, 820, 1920, 260), _footShade, stretch: Axis.horizontal),
  'side': UiPiece(23, const Rect.fromLTWH(730, 0, 1190, 1080), _sideShade, stretch: Axis.vertical),
  'clock': UiPiece(24, const Rect.fromLTWH(1500, 52, 340, 110), _clock),
  'logo': UiPiece(25, const Rect.fromLTWH(80, 52, 620, 170), _logo),
  'title': UiPiece(26, const Rect.fromLTWH(80, 868, 1760, 56), _title),
  'hints': UiPiece(27, const Rect.fromLTWH(80, 998, 1760, 44), _hints),
  'panelHints': UiPiece(28, const Rect.fromLTWH(80, 998, 1040, 44), _panelHints),
  'bar': UiPiece(29, const Rect.fromLTWH(80, 930, 1760, 44), _bar),
  'cast': UiPiece(30, const Rect.fromLTWH(80, 694, 1760, 146), _castRow),
  'panel': UiPiece(31, const Rect.fromLTWH(1160, 60, 700, 960), _panel),
};

// ── words ──────────────────────────────────────────────────────────────────

TextPainter _words(String s, double size,
        {Color color = _light, FontWeight weight = FontWeight.w400, double max = double.infinity,
        int? lines = 1, double spacing = 0, double height = 1.25, TextAlign align = TextAlign.left}) =>
    TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(
              fontFamily: 'Segoe UI', fontSize: size, color: color, fontWeight: weight,
              letterSpacing: spacing, height: height)),
      textDirection: TextDirection.ltr,
      maxLines: lines,
      ellipsis: lines == null ? null : '…',
      textAlign: align,
    )..layout(maxWidth: max);

/// "4:48", "1:07:03".
String uiTime(double seconds) {
  final t = seconds.isFinite ? seconds.floor().clamp(0, 359999) : 0;
  final m = (t ~/ 60) % 60, s = (t % 60).toString().padLeft(2, '0');
  return t >= 3600 ? '${t ~/ 3600}:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
}

/// "1:20 PM".
String uiClock(DateTime t) =>
    '${(t.hour + 11) % 12 + 1}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';

/// When it ends if it plays on from here.
String? uiEndsAt(PlayerUiState s) => s.duration <= 0
    ? null
    : uiClock(s.now.add(Duration(seconds: math.max(0, s.duration - s.position).round())));

// ── shades ─────────────────────────────────────────────────────────────────

void _shade(Canvas c, Rect r, Alignment from, Alignment to, List<double> alphas, List<double> stops) =>
    c.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: from, end: to, stops: stops,
            colors: [for (final a in alphas) _ink.withValues(alpha: a)],
          ).createShader(r));

void _topShade(Canvas c, PlayerUiState s) => _shade(c, const Rect.fromLTWH(0, 0, 1920, 367),
    Alignment.topCenter, Alignment.bottomCenter, const [.88, 0], const [0, 1]);
void _bottomShade(Canvas c, PlayerUiState s) => _shade(c, const Rect.fromLTWH(0, 0, 1920, 562),
    Alignment.bottomCenter, Alignment.topCenter, const [.96, .72, 0], const [0, .46, 1]);
void _footShade(Canvas c, PlayerUiState s) => _shade(c, const Rect.fromLTWH(0, 0, 1920, 260),
    Alignment.bottomCenter, Alignment.topCenter, const [.9, 0], const [0, 1]);
void _sideShade(Canvas c, PlayerUiState s) => _shade(c, const Rect.fromLTWH(0, 0, 1190, 1080),
    Alignment.centerRight, Alignment.centerLeft, const [.9, .55, 0], const [0, .68, 1]);

// ── the main screen ────────────────────────────────────────────────────────

void _clock(Canvas c, PlayerUiState s) {
  final t = _words(uiClock(s.now), 46, weight: FontWeight.w600, height: 1);
  t.paint(c, Offset(340 - t.width, 6));
  final ends = uiEndsAt(s);
  if (ends == null) return;
  final e = _words('Ends at $ends', 25, color: _soft);
  e.paint(c, Offset(340 - e.width, 62));
}

/// The logo; under a franchise-wide one, the part that names this film,
/// centered (house rule: a logo centers over its line).
void _logo(Canvas c, PlayerUiState s) {
  final img = s.logo;
  if (img == null) {
    _words(s.info.show ?? s.info.title, 42, weight: FontWeight.w700, max: 620).paint(c, const Offset(0, 6));
    return;
  }
  final k = math.min(250 / img.width, 118 / img.height);
  final w = img.width * k, h = img.height * k;
  final sub = (s.info.logoSubtitle ?? '').isEmpty
      ? null
      : _words(s.info.logoSubtitle!, 25, color: _soft, max: 620);
  final span = math.max(w, sub?.width ?? 0);
  _picture(c, img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH((span - w) / 2, 0, w, h));
  sub?.paint(c, Offset((span - sub.width) / 2, h + 8));
}

void _picture(Canvas c, ui.Image img, Rect from, Rect to) =>
    c.drawImageRect(img, from, to, Paint()..filterQuality = FilterQuality.medium);

/// Fill [to] with the picture, keeping its shape; [down] = how far down a tall
/// one is cropped (faces sit near the top).
void _cover(Canvas c, ui.Image img, Rect to, double down) {
  final k = math.max(to.width / img.width, to.height / img.height);
  final w = to.width / k, h = to.height / k;
  _picture(c, img, Rect.fromLTWH((img.width - w) / 2, (img.height - h) * down, w, h), to);
}

void _face(Canvas c, PlayerUiState s, PlayerPerson p, RRect shape, double down) {
  c.save();
  c.clipRRect(shape);
  final img = s.photos[p.photo];
  if (img != null) {
    _cover(c, img, shape.outerRect, down);
  } else {
    c.drawRRect(shape, Paint()..color = const Color(0xFF2A3363));
    final initials = p.name.split(' ').where((w) => w.isNotEmpty).map((w) => w[0]).toList();
    final t = _words(initials.isEmpty ? '?' : [initials.first, if (initials.length > 1) initials.last].join(),
        shape.width * .36, weight: FontWeight.w700, color: _soft);
    t.paint(c, shape.center - Offset(t.width / 2, t.height / 2));
  }
  c.restore();
}

/// As many people as fit, each as wide as their name.
void _castRow(Canvas c, PlayerUiState s) {
  void heading(String text, double x) =>
      _words(text, 22, color: _amber, weight: FontWeight.w800, spacing: 2.5).paint(c, Offset(x, 0));
  final what = s.info.isMovie ? 'MOVIE' : 'EPISODE';
  var x = 0.0;
  for (final (i, p) in s.cast.indexed) {
    final name = _words(p.name, 26, weight: FontWeight.w700, max: 330);
    final role = _words(p.character ?? '', 22, color: _soft, max: 330);
    final w = 110 + math.max(name.width, role.width);
    if (x + w > 1760) break;
    if (i == 0) heading(s.onScreen.isEmpty ? 'IN THIS $what' : 'ON SCREEN NOW', x);
    if (i > 0 && i == s.onScreen.length) heading('ALSO IN THIS $what', x);
    final circle = Rect.fromLTWH(x, 50, 92, 92);
    _face(c, s, p, RRect.fromRectAndRadius(circle, const Radius.circular(46)), .18);
    c.drawCircle(
        circle.center,
        44.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = _light.withValues(alpha: .35));
    final hasRole = (p.character ?? '').isNotEmpty;
    name.paint(c, Offset(x + 110, hasRole ? 65 : 80));
    if (hasRole) role.paint(c, Offset(x + 110, 99));
    x += w + 44;
  }
}

void _title(Canvas c, PlayerUiState s) {
  final line = _words(s.info.line, 25, color: _soft);
  final t = _words(s.info.title, 34, weight: FontWeight.w700, max: 1740 - line.width);
  t.paint(c, const Offset(0, 4));
  final base = 4 + t.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  line.paint(c, Offset(t.width + 20,
      base - line.computeDistanceToActualBaseline(TextBaseline.alphabetic)));
}

void _bar(Canvas c, PlayerUiState s) {
  TextPainter time(double v) => _words(uiTime(v), 26, weight: FontWeight.w600);
  final total = time(s.duration);
  // Both ends as wide as the longer one could get, so the bar holds still.
  final side = math.max(_words(uiTime(s.duration).replaceAll(RegExp(r'\d'), '0'), 26,
          weight: FontWeight.w600).width, total.width);
  final now = time(s.position);
  now.paint(c, Offset(0, 21 - now.height / 2));
  total.paint(c, Offset(1760 - total.width, 21 - total.height / 2));
  final bar = Rect.fromLTRB(side + 26, 16, 1760 - side - 26, 26);
  const round = Radius.circular(5);
  final part = s.duration > 0 ? (s.position / s.duration).clamp(0.0, 1.0) : 0.0;
  final end = part > 0 ? bar.left + math.max(10, bar.width * part) : bar.left;
  // One stretch per chapter, with a gap where LB/RB lands.
  final cuts = [for (final x in uiChapterMarks(s, bar.width)) bar.left + x, bar.right];
  var left = bar.left;
  for (final cut in cuts) {
    final stretch = RRect.fromRectAndRadius(
        Rect.fromLTRB(left, bar.top, cut == bar.right ? cut : cut - 3, bar.bottom), round);
    c.drawRRect(stretch, Paint()..color = _light.withValues(alpha: .25));
    if (end > left) {
      c.save();
      c.clipRect(Rect.fromLTRB(left, bar.top, end, bar.bottom));
      c.drawRRect(stretch, Paint()..color = _amber);
      c.restore();
    }
    left = cut + 3;
  }
}

/// Where the chapters begin along a bar [width] wide. Not the first one, and
/// none so close to an end or the one before that the piece couldn't be seen.
List<double> uiChapterMarks(PlayerUiState s, double width) {
  final out = <double>[];
  if (s.duration <= 0) return out;
  for (final at in s.chapters) {
    final x = at / s.duration * width;
    if (x - (out.isEmpty ? 0 : out.last) >= 16 && x <= width - 16) out.add(x);
  }
  return out;
}

void _buttons(Canvas c, PlayerUiState s, List<(List<PadGlyph>, String)> items) {
  var x = 0.0;
  for (final (glyphs, label) in items) {
    for (final g in glyphs) {
      final img = s.glyphs[g];
      if (img != null) _cover(c, img, Rect.fromLTWH(x, 4, 36, 36), .5);
      x += 40;
    }
    final t = _words(label, 24, color: _soft, weight: FontWeight.w600);
    t.paint(c, Offset(x + 8, 22 - t.height / 2));
    x += 8 + t.width + 40;
  }
}

void _hints(Canvas c, PlayerUiState s) => _buttons(c, s, [
      ([PadGlyph.a], s.skipIntro ? 'Skip Intro' : (s.paused ? 'Play' : 'Pause')),
      ([PadGlyph.dpadUp], "Who's in this + facts"),
      if (s.versions) ([PadGlyph.dpadDown], 'Versions'),
      if (s.chapters.length > 1) ([PadGlyph.lb, PadGlyph.rb], 'Chapters'),
      ([PadGlyph.x], 'Audio'),
      ([PadGlyph.y], 'Subtitles'),
      ([PadGlyph.b], 'Back'),
    ]);

void _panelHints(Canvas c, PlayerUiState s) => _buttons(c, s, [
      if (s.tab != 2) ([PadGlyph.dpadVertical], 'Move'),
      ([PadGlyph.lb, PadGlyph.rb], 'Tab'),
      ([PadGlyph.a], s.paused ? 'Play' : 'Pause'),
      ([PadGlyph.b], 'Close'),
    ]);

// ── the panel ──────────────────────────────────────────────────────────────

const _left = 34.0, _width = 632.0, _listTop = 118.0, _listBottom = 936.0;

void _panel(Canvas c, PlayerUiState s) {
  final box = RRect.fromRectAndRadius(const Rect.fromLTWH(1, 1, 698, 958), const Radius.circular(26));
  c.drawRRect(box, Paint()..color = const Color(0xF0141A35));
  c.drawRRect(
      box,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _light.withValues(alpha: .12));
  var x = _left;
  for (final (i, name) in PlayerUiState.tabs.indexed) {
    final on = i == s.tab;
    final t = _words(name, 25, weight: FontWeight.w600, color: on ? _ink : _soft);
    final pill = RRect.fromRectAndRadius(Rect.fromLTWH(x, _left, t.width + 52, 52), const Radius.circular(26));
    c.drawRRect(pill, on
        ? (Paint()..color = _light)
        : (Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _light.withValues(alpha: .2)));
    t.paint(c, Offset(x + 26, _left + 26 - t.height / 2));
    x += t.width + 66;
  }
  switch (s.tab) {
    case 0:
      final cast = s.cast;
      _list(c, cast.length, s.focus[0], 'No cast list for this one.', (i, sel) => _person(s, cast[i], sel));
    case 1:
      final facts = s.facts;
      _list(c, facts.length, s.focus[1], 'Nothing on this one yet.', (i, sel) => _fact(facts[i], sel));
    default:
      _about(c, s);
  }
}

typedef _Row = ({double height, void Function(Canvas c, double y) paint});

/// Rows of their own heights, scrolled just enough to keep the focused one
/// (and the one after it) in view.
void _list(Canvas c, int count, int focus, String empty, _Row Function(int i, bool selected) row) {
  if (count == 0) {
    _words(empty, 26, color: _muted).paint(c, const Offset(_left, _listTop + 10));
    return;
  }
  final rows = [for (var i = 0; i < count; i++) row(i, i == focus)];
  const more = 48.0; // room for "9 more"
  double span(int a, int b) => [for (var i = a; i <= b; i++) rows[i].height].fold(0, (x, y) => x + y);
  final show = math.min(focus + 1, count - 1);
  var first = 0;
  while (first < focus &&
      span(first, show) > _listBottom - _listTop - (show < count - 1 ? more : 0)) {
    first++;
  }
  var y = _listTop;
  var i = first;
  for (; i < count; i++) {
    final room = _listBottom - y - (i < count - 1 ? more : 0);
    if (rows[i].height > room && i > first) break;
    rows[i].paint(c, y);
    y += rows[i].height;
  }
  if (i < count) {
    _words('${count - i} more', 24, color: _muted, weight: FontWeight.w600).paint(c, Offset(_left + 18, y + 10));
  }
}

void _card(Canvas c, double y, double height, Color color) => c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(_left, y, _width, height), const Radius.circular(16)),
    Paint()..color = color);

_Row _person(PlayerUiState s, PlayerPerson p, bool sel) {
  final size = sel ? const Size(116, 146) : const Size(84, 104);
  final textX = _left + 18 + size.width + 24;
  final max = _left + _width - 18 - textX;
  final name = _words(p.name, 29, weight: FontWeight.w700, color: sel ? _ink : _light, max: max);
  final role = _words(p.character ?? '', 24, color: sel ? const Color(0xFF3B4371) : _muted, max: max);
  final also = !sel ? const <String>[] : s.people?.alsoIn[p.id] ?? const <String>[];
  final more = also.isEmpty
      ? null
      : (TextPainter(
          text: TextSpan(
            style: const TextStyle(fontFamily: 'Segoe UI', fontSize: 22, height: 1.3, color: Color(0xFF3B4371)),
            children: [
              const TextSpan(text: 'Also in '),
              for (final (i, t) in also.indexed) ...[
                TextSpan(text: t, style: const TextStyle(fontWeight: FontWeight.w700, color: _ink)),
                if (i < also.length - 1) const TextSpan(text: ', '),
              ],
            ],
          ),
          textDirection: TextDirection.ltr,
          maxLines: 3,
          ellipsis: '…',
        )..layout(maxWidth: max));
  final hasRole = (p.character ?? '').isNotEmpty;
  final text = name.height + (hasRole ? role.height : 0) + (more == null ? 0 : more.height + 8);
  final inner = math.max(size.height, text);
  final pad = sel ? 20.0 : 14.0;
  final gap = sel ? 8.0 : 0.0;
  return (
    height: inner + pad * 2 + gap,
    paint: (c, y) {
      if (sel) _card(c, y, inner + pad * 2, const Color(0xFFFFFFFF));
      _face(c, s, p,
          RRect.fromRectAndRadius(
              Rect.fromLTWH(_left + 18, y + pad + (inner - size.height) / 2, size.width, size.height),
              const Radius.circular(12)),
          .15);
      var ty = y + pad + (inner - text) / 2;
      name.paint(c, Offset(textX, ty));
      ty += name.height;
      if (hasRole) {
        role.paint(c, Offset(textX, ty));
        ty += role.height;
      }
      more?.paint(c, Offset(textX, ty + 8));
    },
  );
}

_Row _fact(PlayerFact f, bool sel) {
  final label = _words(f.label, 20,
      weight: FontWeight.w800, spacing: 2, color: sel ? const Color(0xFFA86A00) : _amber, max: _width - 52);
  final text = _words(f.text, 27, color: sel ? _ink : _light, max: _width - 52, lines: 6, height: 1.38);
  final h = 24 + label.height + 8 + text.height + 24;
  return (
    height: h + 18,
    paint: (c, y) {
      _card(c, y, h, sel ? const Color(0xFFFFFFFF) : const Color(0xFF1D2547));
      label.paint(c, Offset(_left + 26, y + 24));
      text.paint(c, Offset(_left + 26, y + 32 + label.height));
    },
  );
}

void _about(Canvas c, PlayerUiState s) {
  var y = _listTop + 6;
  void put(TextPainter t, double gap) {
    t.paint(c, Offset(_left, y));
    y += t.height + gap;
  }

  if (s.info.show != null) {
    put(_words(s.info.show!, 25, color: _amber, weight: FontWeight.w700, max: _width), 4);
  }
  put(_words(s.info.title, 36, weight: FontWeight.w700, max: _width, lines: 2), 8);
  final line = [if (s.info.show != null) s.info.line, ...s.info.details].join('  ·  ');
  if (line.isNotEmpty) put(_words(line, 24, color: _soft, max: _width, lines: 2), 24);
  final about = s.info.overview ?? '';
  if (about.isNotEmpty) {
    put(_words(about, 27, max: _width, height: 1.42, lines: ((_listBottom - y) / (27 * 1.42)).floor()), 0);
  }
}
