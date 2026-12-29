from pathlib import Path
U = Path("C:/Temp/nascinema-uitest")
R = Path("D:/Programming/NASCinema/frontend/lib/services/mpv/player_ui.dart")
def sub(s, *pairs):
    for a, b in pairs:
        assert s.count(a) == 1, (s.count(a), a)
        s = s.replace(a, b)
    return s
t = R.read_text("utf-8").replace("\r\n", "\n")
t = sub(t,
  ("enum PlayerUiMode { off, main, panel }", "void Function(String)? uiTrace; // test copy\nbool uiSamePeople = false;\nenum PlayerUiMode { off, main, panel }"),
  ("    final now = state.info.onScreenAt(state.position);\n", "    if (uiSamePeople) return false;\n    final now = state.info.onScreenAt(state.position);\n"),
  ("    final b = await (debugPaint ?? _raster)(piece, state, _scale, _stepsOf(name));\n",
   "    uiTrace?.call('paint $name');\n    final b = await (debugPaint ?? _raster)(piece, state, _scale, _stepsOf(name));\n    uiTrace?.call('store $name ${b.bgra.length}');\n"),
  ("    if (path == null || _disposed || version != _version[name]) return;\n", "    uiTrace?.call('stored $name');\n    if (path == null || _disposed || version != _version[name]) return;\n"),
  ("    if (_stepsOf(name) == 1) step = 0;\n", "    if (_stepsOf(name) == 1) step = 0;\n    uiTrace?.call('place $name $step');\n"),
  ("      command(['overlay-remove', uiPieces[n]!.id]);\n", "      uiTrace?.call('remove $n');\n      command(['overlay-remove', uiPieces[n]!.id]);\n"),
  ("    _mode = to;\n", "    uiTrace?.call('GO ${to.name}');\n    _mode = to;\n"),
)
(U / "app/lib/services/mpv/player_ui.dart").write_text(t, "utf-8")
s = (U / "main_uitest.dart").read_text("utf-8")
i = s.index("  if (what != 'drops') return;")
s = s[:i] + r"""  if (what != 'drops') return;
  final clock = Stopwatch()..start();
  final lines = <String>[];
  void add(String l) => lines.add('${clock.elapsedMicroseconds ~/ 1000} $l');
  uiTrace = add;
  var polling = true;
  num last = await prop('frame-drop-count');
  unawaited(() async {
    while (polling) {
      final t = clock.elapsedMilliseconds;
      final n = await prop('frame-drop-count');
      final took = clock.elapsedMilliseconds - t;
      if (n != last) add('DROP ${n - last}');
      if (took > 60) add('SLOW answer $took ms');
      last = n;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }());
  final trace = File('$dir/trace.txt')..writeAsStringSync('');
  final rounds = int.parse(Platform.environment['NC_ROUNDS'] ?? '8');
  for (var round = 1; round <= rounds; round++) {
    for (final same in round.isOdd ? [false, true] : [true, false]) {
      at('round $round same $same');
      uiSamePeople = same;
      add('SEEK');
      playerSeek(20);
      await wait(4);
      add('ROUND $round ${same ? 'same' : 'other'}');
      final a = await prop('frame-drop-count');
      for (var i = 0; i < 3; i++) {
        press(PadButton.up);
        await wait(7);
      }
      out.writeln('$round ${same ? 'same' : 'other'}: dropped ${await prop('frame-drop-count') - a}');
      await out.flush();
      trace.writeAsStringSync('${lines.join('\n')}\n', mode: FileMode.append);
      lines.clear();
    }
  }
  polling = false;
}
"""
s = s.replace("import 'services/gamepad/pad_dispatch.dart';\n", "import 'services/gamepad/pad_dispatch.dart';\nimport 'services/mpv/player_ui.dart';\n", 1)
(U / "app/lib/main_uitest.dart").write_text(s, "utf-8")
(U / "main_trace.dart").write_text(s, "utf-8")
