// Test build only: does a stuck mpv get replaced, at the same spot, with the same tracks?
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/player/player_view.dart';
import 'screens/player_screen.dart';
import 'services/cast_controller.dart';

const dir = r'C:\Temp\nascinema-uitest\reopen';
final out = File('$dir/result.txt');
void say(String s) => out.writeAsStringSync('$s\n', mode: FileMode.append, flush: true);
Future<void> wait(num s) => Future<void>.delayed(Duration(milliseconds: (s * 1000).round()));

Future<String> mpvs() async {
  final r = await Process.run('tasklist', ['/FI', 'IMAGENAME eq mpv.exe', '/FO', 'CSV', '/NH']);
  return [for (final m in RegExp(r'"mpv\.exe","(\d+)"').allMatches('${r.stdout}')) m[1]].join('+');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'mpv_path': r'C:\Temp\nascinema-uitest\mpv.exe', 'theater_hdr_match': false, 'theater_refresh_match': false,
  });
  final server = await HttpServer.bind('127.0.0.1', 8499);
  server.listen((r) async {
    if (r.method == 'PUT') say('saved ${r.uri.path} ${await utf8.decoder.bind(r).join()}');
    final Object? body = switch (r.uri.path) {
      '/api/play/9' => {'mode': 'direct', 'url': '/x', 'path': '$dir/clip.mkv', 'reason': '', 'source': <String, dynamic>{}, 'resume_position': 0},
      '/api/progress/9' => {},
      _ => null,
    };
    r.response.statusCode = body == null ? 404 : 200;
    r.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    r.response.write(jsonEncode(body ?? {}));
    r.response.close();
  });
  runApp(ChangeNotifierProvider(
    create: (_) => CastController(),
    child: const MaterialApp(debugShowCheckedModeBanner: false, home: PlayerScreen(fileId: 9, baseUrl: 'http://127.0.0.1:8499', title: 'Test')),
  ));
  unawaited(drive().catchError((Object e) => say('ERROR $e')).whenComplete(() async {
    removePlayerKeys();
    await wait(4);
    say('after closing, mpv left: "${await mpvs()}"');
    Process.killPid(pid);
  }));
}

Future<void> line(String what, Stopwatch w) async {
  final v = [for (final p in ['time-pos', 'pause', 'frame-drop-count', 'aid', 'sid', 'volume', 'sub-text', 'display-fps', 'osd-width']) '$p=${await playerGetProp(p)}'];
  say('${(w.elapsedMilliseconds / 1000).toStringAsFixed(1).padLeft(5)} $what mpv=${await mpvs()} shown=${playerCurrentTime().toStringAsFixed(1)} ${v.join(' ')}');
}

Future<void> drive() async {
  for (var i = 0; i < 60 && playerCurrentTime() < 1; i++) {
    await wait(.5);
  }
  await wait(8);
  playerSetProp('aid', 2);
  playerSetProp('sid', 2);
  playerSetProp('volume', 63);
  playerSeek(60);
  await wait(6);
  final w = Stopwatch()..start();
  await line('normal', w);
  await wait(5);
  await line('normal', w);
  playerSetProp('hwdec', 'no');
  await wait(1);
  final hz = await playerGetProp('display-fps') as num? ?? 60;
  playerCommand(['vf', 'set', 'fps=${hz.round() + 1}']);
  say('now one frame a second more than the screen can show ($hz Hz)');
  for (var i = 0; i < 40; i++) {
    await wait(1);
    await line('', w);
  }
}
