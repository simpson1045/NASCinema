// Test build only. Case from NC_CASE: 1074, 9167 (shots) or drops.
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

const dir = r'C:\Temp\nascinema-xray\live';
final what = Platform.environment['NC_CASE']!;
final out = File('$dir\\$what.txt').openWrite();

final beat = File('$dir/heartbeat.txt');
var step = 'start';
void at(String s) {
  step = s;
  File('$dir/steps.txt').writeAsStringSync('${DateTime.now()} $s\n', mode: FileMode.append, flush: true);
}

Future<void> main() async {
  at('main $what');
  Timer.periodic(const Duration(seconds: 1), (_) => beat.writeAsStringSync('${DateTime.now()} $step pos ${playerCurrentTime()}'));
  WidgetsFlutterBinding.ensureInitialized();
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({
    'mpv_path': r'C:\Temp\nascinema-uitest\mpv.exe', 'theater_hdr_match': false, 'theater_refresh_match': false,
  });
  final data = jsonDecode(File('$dir\\$what.json').readAsStringSync()) as Map<String, dynamic>;
  final video = what == 'drops' ? r'C:\Temp\nascinema-uitest\silent.mkv' : '$dir\\$what.mkv';
  final server = await HttpServer.bind('127.0.0.1', 8499);
  server.listen((r) {
    final Object? body = switch (r.uri.path) {
      '/api/play/9' => {'mode': 'direct', 'url': '/x', 'path': video, 'reason': '', 'source': <String, dynamic>{}, 'resume_position': 0},
      '/api/player-info/9' => data['info'],
      '/api/player-info/9/people' => data['people'],
      _ => null,
    };
    r.response.statusCode = body == null ? 404 : 200;
    r.response.headers.contentType = ContentType('application', 'json', charset: 'utf-8');
    r.response.write(jsonEncode(body ?? {}));
    r.response.close();
  });
  runApp(ChangeNotifierProvider(
    create: (_) => CastController(),
    child: const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: PlayerScreen(fileId: 9, baseUrl: 'http://127.0.0.1:8499', title: 'Test'),
    ),
  ));
  unawaited(drive(data['shots'] as List).catchError((Object e) async {
    out.writeln('ERROR $e');
  }).whenComplete(() async {
    at('closing');
    out.writeln('done');
    await out.flush();
    await out.close();
    at('flushed');
    removePlayerKeys();
    at('keys removed');
    await Future<void>.delayed(const Duration(seconds: 2));
    Process.killPid(pid);
  }));
}

Future<void> wait(num s) => Future<void>.delayed(Duration(milliseconds: (s * 1000).round()));
void press(PadButton b) => PadDispatch.dispatch(b);
Future<num> prop(String n) async => (await playerGetProp(n)) as num? ?? -1;

Future<void> drive(List shots) async {
  for (var i = 0; i < 40 && playerCurrentTime() < 1; i++) {
    await wait(.5);
  }
  at('playing');
  await wait(10);
  for (final s in shots) {
    at('seek $s');
    playerSetProp('pause', true);
    playerSeek(((s as List)[0] as num).toDouble());
    await wait(3);
    playerCommand(['screenshot-to-file', '$dir\\$what-${(s[1] as num).round()}.png', 'window']);
    at('screenshot sent');
    await wait(2);
    at('ask time-pos');
    out.writeln('shot ${s[1]} at ${await prop('time-pos')}');
  }
  at('shots done');
  if (what != 'drops') return;
  for (var round = 1; round <= 6; round++) {
    for (final up in [false, true]) {
      playerSeek(20);
      await wait(4);
      final a = await prop('frame-drop-count');
      for (var i = 0; i < 3; i++) {
        if (up) press(PadButton.up);
        await wait(8);
      }
      out.writeln('$round ${up ? 'up 3 times, other people each time' : 'film alone'}: dropped ${await prop('frame-drop-count') - a}');
      await out.flush();
    }
  }
}
