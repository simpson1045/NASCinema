// Test build only (never in the repo): the real PlayerScreen + the real mpv,
// off the desktop, driven by a script; counts the film's dropped frames.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/player/player_view.dart';
import 'screens/player_screen.dart';
import 'services/cast_controller.dart';
import 'services/gamepad/pad_dispatch.dart';

const dir = r'C:\Temp\nascinema-uitest';
final out = File('$dir\\result8.csv').openWrite();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'mpv_path': '$dir\\mpv.exe',
    'theater_hdr_match': false,
    'theater_refresh_match': false,
  });
  final info = File('$dir\\dump9167\\info.json').readAsStringSync();
  final people = File('$dir\\dump9167\\people.json').readAsStringSync();
  final server = await HttpServer.bind('127.0.0.1', 8499);
  server.listen((r) {
    final body = switch (r.uri.path) {
      '/api/play/9' => jsonEncode({
          'mode': 'direct', 'url': '/x', 'path': '$dir\\silent.mkv', 'reason': '',
          'source': <String, dynamic>{}, 'resume_position': 0,
        }),
      '/api/player-info/9' => info,
      '/api/player-info/9/people' => people,
      _ => null,
    };
    r.response.statusCode = body == null ? 404 : 200;
    r.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    r.response.write(body ?? '{}');
    r.response.close();
  });
  runApp(ChangeNotifierProvider(
    create: (_) => CastController(),
    child: const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PlayerScreen(fileId: 9, baseUrl: 'http://127.0.0.1:8499', title: 'Test'),
    ),
  ));
  unawaited(drive().catchError((Object e) async {
    out.writeln('ERROR $e');
  }).whenComplete(() async {
    await out.flush();
    await out.close();
    removePlayerKeys(); // takes mpv down
    await Future<void>.delayed(const Duration(seconds: 2));
    Process.killPid(pid);
  }));
}

Future<void> wait(num seconds) => Future<void>.delayed(Duration(milliseconds: (seconds * 1000).round()));
void press(PadButton b) => PadDispatch.dispatch(b);
Future<num> prop(String n) async => (await playerGetProp(n)) as num? ?? -1;

Future<void> drive() async {
  for (var i = 0; i < 40 && playerCurrentTime() < 1; i++) {
    await wait(.5);
  }
  await wait(12); // the screen shown at the start comes and goes
  out.writeln('# window ${await prop('osd-width')}x${await prop('osd-height')} vo ${await playerGetProp('current-vo')} '
      'hwdec ${await playerGetProp('hwdec-current')}');
  Future<void> measure(int round, String what, Future<void> Function() body) async {
    playerSeek(20);
    await wait(4);
    final a = await prop('frame-drop-count'), t = await prop('time-pos');
    final w = Stopwatch()..start();
    await body();
    final left = 24 - w.elapsedMilliseconds / 1000;
    if (left > 0) await wait(left);
    out.writeln('$round | $what | dropped ${(await prop('frame-drop-count')) - a} | film moved '
        '${((await prop('time-pos')) - t).toStringAsFixed(1)} s in ${(w.elapsedMilliseconds / 1000).toStringAsFixed(1)}');
    await out.flush();
  }

  for (var round = 1; round <= 10; round++) {
    await measure(round, 'film alone', () async {});
    await measure(round, 'main screen up and gone again, 3 times', () async {
      for (var i = 0; i < 3; i++) {
        press(PadButton.up);
        await wait(3);
        if (round == 9) playerCommand(['screenshot-to-file', '$dir\\live-main.png', 'window']);
        await wait(4.5);
      }
    });
    await measure(round, 'panel open, holding down then up on the list', () async {
      press(PadButton.up);
      await wait(1);
      press(PadButton.up);
      await wait(1);
      for (var i = 0; i < 180; i++) {
        press((i ~/ 20).isEven ? PadButton.down : PadButton.up);
        await wait(.11);
      }
      if (round == 9) playerCommand(['screenshot-to-file', '$dir\\live-panel.png', 'window']);
      await wait(1);
      press(PadButton.b);
      await wait(1);
    });
  }
  playerSetProp('pause', true);
  await wait(2);
  playerCommand(['screenshot-to-file', '$dir\\live-paused.png', 'window']);
  await wait(2);
  out.writeln('done');
}
