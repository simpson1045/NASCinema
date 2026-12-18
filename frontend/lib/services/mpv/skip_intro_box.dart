/// The "Skip Intro" box, drawn by mpv (osd-overlay, ASS events) so the app
/// never repaints over the video — Flutter repaints cost frames at 23.976.
/// Lower right: dark see-through rounded box, amber edge, a green A button
/// and "Skip Intro". Coordinates are in a 1920×1080 space (mpv scales it).
library;

/// osd-overlay id reserved for the box.
const skipIntroOverlayId = 63;

String skipIntroAss() {
  const w = 300, h = 84, r = 16;
  const x = 1920 - 72 - w, y = 1080 - 120 - h;
  const cx = x + 44, cy = y + h ~/ 2;
  const box = 'm $r 0 l ${w - r} 0 b $w 0 $w 0 $w $r l $w ${h - r} '
      'b $w $h $w $h ${w - r} $h l $r $h b 0 $h 0 $h 0 ${h - r} '
      'l 0 $r b 0 0 0 0 $r 0';
  const circle = 'm 0 -20 b 11 -20 20 -11 20 0 b 20 11 11 20 0 20 '
      'b -11 20 -20 11 -20 0 b -20 -11 -11 -20 0 -20';
  return [
    '{\\an7\\pos($x,$y)\\bord2\\shad0\\1c&H141414&\\1a&H33&\\3c&H00B4FF&\\3a&H00&\\p1}$box{\\p0}',
    '{\\an7\\pos($cx,$cy)\\bord0\\shad0\\1c&H4AC26C&\\p1}$circle{\\p0}',
    '{\\an5\\pos($cx,$cy)\\bord0\\shad0\\b1\\fs30\\1c&HFFFFFF&}A',
    '{\\an4\\pos(${cx + 36},$cy)\\bord0\\shad0\\b1\\fs40\\1c&HFFFFFF&}Skip Intro',
  ].join('\n');
}
