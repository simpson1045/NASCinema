import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/screens/player/player_view_native.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/mpv/mpv_controller.dart';
import 'package:nascinema/services/mpv/stuck_drops.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stuck at one dropped frame a second (Matt's TV, 2027-01-01): the player
/// notices and opens a fresh mpv at the same spot.
class DropMpv implements MpvController {
  int drops = 0;
  @override
  double position = 300;
  @override
  bool paused = false;
  @override
  bool get menuOpen => false;
  @override
  bool get running => true;
  @override
  double get duration => 1300;
  @override
  bool get eofReached => false;
  @override
  double get cacheTime => 0;
  @override
  double get volume => 100;
  @override
  bool get muted => false;
  @override
  Map<String, String> stats() => const {};
  @override
  Future<dynamic> getProperty(String name) async => name == 'frame-drop-count' ? drops : null;
  @override
  void setProperty(String name, Object? value) {
    if (name == 'video-sync') sync = '$value';
  }

  String sync = 'audio';
  @override
  void setPaused(bool v) => paused = v;
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  bool stuck(List<int> perSecond) {
    final s = StuckDrops();
    var total = 40, hit = false;
    s.add(total);
    for (final d in perSecond) {
      hit = s.add(total += d) || hit;
    }
    return hit;
  }

  test('what was measured on the TV is recognized', () {
    expect(stuck([1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0]), isTrue);
  });

  test('other drops are not', () {
    expect(stuck(List.filled(60, 0)), isFalse);
    expect(stuck([0, 25, 30, 12, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), isFalse, reason: 'a busy moment');
    expect(stuck([for (var i = 0; i < 90; i++) i % 25 == 0 ? 1 : 0]), isFalse, reason: 'one every 25 s');
    expect(stuck([for (var i = 0; i < 90; i++) i % 2]), isFalse);
  });

  test('a new file starts from zero', () {
    final s = StuckDrops();
    for (var i = 0; i < 9; i++) {
      s.add(i);
    }
    expect(s.add(0), isFalse);
    s.reset();
    expect([for (var i = 0; i < 12; i++) s.add(i)], everyElement(isFalse));
  });

  late DropMpv mpv;
  late List<double> reopened;
  late List<double> saved;

  Future<void> run(WidgetTester t, int seconds, {int drop = 0}) async {
    for (var i = 0; i < seconds * 4; i++) {
      if (!mpv.paused) {
        mpv.position += .25;
        if (i % 4 == 0) mpv.drops += drop;
      }
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> withPlayer(WidgetTester t, Future<void> Function() body) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    mpv = DropMpv();
    reopened = [];
    saved = [];
    debugReopen = (at) async {
      reopened.add(at);
      debugSetPlayer(mpv = DropMpv()..position = at);
      return true;
    };
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
        create: (_) => CastController(),
        child: const MaterialApp(home: PlayerScreen(fileId: 9, baseUrl: 'http://test', title: 'Show')),
      ));
      await t.pump(const Duration(seconds: 1));
      debugSetPlayer(mpv);
      await run(t, 3);
      await body();
      debugSetPlayer(null);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 5));
    }, () => MockClient((r) async {
          if (r.url.path == '/api/play/9') {
            return http.Response(jsonEncode({'mode': 'direct', 'url': '/api/stream/9/direct'}), 200);
          }
          if (r.method == 'PUT' && r.url.path == '/api/progress/9') {
            saved.add(((jsonDecode(r.body) as Map)['position'] as num).toDouble());
            return http.Response('{}', 200);
          }
          return http.Response('{}', 404);
        }));
    debugReopen = null;
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('stuck: first it follows the screen, and that is enough if it helps', (t) async {
    await withPlayer(t, () async {
      await run(t, 30);
      expect(mpv.sync, 'audio');
      await run(t, 14, drop: 1);
      expect(mpv.sync, 'display-vdrop');
      await run(t, 120);
      expect(reopened, isEmpty);
    });
  });

  testWidgets('still stuck: a fresh player at the same spot, once', (t) async {
    await withPlayer(t, () async {
      await run(t, 30);
      expect(reopened, isEmpty);
      await run(t, 27, drop: 1);
      expect(reopened, hasLength(1));
      expect(reopened.single, inInclusiveRange(352, 361));
      expect(saved.last, inInclusiveRange(352, 361), reason: 'the spot is safe first');
      expect(mpv.sync, 'audio', reason: 'a new one starts as usual');
      await run(t, 60);
      expect(reopened, hasLength(1));
      expect(mpv.position, greaterThan(400));
    });
  });

  testWidgets('still stuck after that: left alone for ten minutes, three times at most', (t) async {
    await withPlayer(t, () async {
      await run(t, 120, drop: 1);
      expect(reopened, hasLength(1), reason: 'not a blip every few seconds');
    });
  });

  testWidgets('paused: nothing is counted', (t) async {
    await withPlayer(t, () async {
      mpv.paused = true;
      for (var i = 0; i < 30; i++) {
        mpv.drops++;
        await t.pump(const Duration(seconds: 1));
      }
      expect(reopened, isEmpty);
    });
  });
}
