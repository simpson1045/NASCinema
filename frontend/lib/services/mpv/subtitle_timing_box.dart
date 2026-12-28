/// The subtitle timing strip, drawn by mpv along the top (osd-overlay, ASS
/// events; same reason as skip_intro_box.dart). The movie plays on underneath,
/// so the words can be matched to the voices. Coordinates are 1920x1080.
library;

/// osd-overlay id reserved for the strip.
const subtitleTimingOverlayId = 64;

/// "0.5 s later" / "1.2 s sooner" / "as made" for a delay in seconds
/// (positive = shown later).
String subtitleDelayLabel(double seconds) => seconds.abs() < 0.05
    ? 'as made'
    : '${seconds.abs().toStringAsFixed(1)} s ${seconds > 0 ? 'later' : 'sooner'}';

String subtitleTimingAss(double seconds) {
  const w = 1180, h = 176, r = 18;
  const x = (1920 - w) ~/ 2, y = 48;
  const box = 'm $r 0 l ${w - r} 0 b $w 0 $w 0 $w $r l $w ${h - r} '
      'b $w $h $w $h ${w - r} $h l $r $h b 0 $h 0 $h 0 ${h - r} '
      'l 0 $r b 0 0 0 0 $r 0';
  // Kenney's Xbox glyphs; colours are &HBBGGRR&.
  String button(int glyph, String colour) =>
      '{\\fnKenney Input Xbox Series\\b0\\fs44\\1c&H$colour&}${String.fromCharCode(glyph)}'
      '{\\fnSegoe UI Semibold\\fs30\\1c&HFFF1EE&}\\h';
  const light = 'FFF1EE';
  final keys = [
    '${button(0xE026, light)}0.1 s',
    '${button(0xE043, light)}${button(0xE049, light)}0.5 s',
    '${button(0xE00C, '4AB43C')}Done',
    '${button(0xE00E, '3A41E0')}Undo',
  ].join(r'\h\h\h\h\h\h');
  return [
    '{\\an7\\pos($x,$y)\\bord2\\shad0\\1c&H270E0A&\\1a&H1A&\\3c&H20B0FF&\\3a&H00&\\p1}$box{\\p0}',
    '{\\an5\\pos(960,${y + 38})\\bord0\\shad0\\fnSegoe UI Semibold\\fs42\\1c&HFFFFFF&}'
        'Subtitles: {\\1c&H20B0FF&}${subtitleDelayLabel(seconds)}',
    '{\\an5\\pos(960,${y + 84})\\bord0\\shad0\\fnSegoe UI\\fs28\\1c&HD8C8C0&}'
        'Words come too early? Press right.  Too late? Press left.',
    '{\\an5\\pos(960,${y + 136})\\bord0\\shad0}$keys',
  ].join('\n');
}
