import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/screens/big_picture/bp_still_watching.dart';
import 'package:nascinema/screens/player/player_view_native.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/awake.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/fullscreen_io.dart' show debugQuitApp;
import 'package:nascinema/services/gamepad/pad_dispatch.dart';
import 'package:nascinema/services/mpv/mpv_controller.dart';
import 'package:nascinema/services/mpv/player_ui.dart';
import 'package:nascinema/services/mpv/player_ui_art.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Falling asleep to a show. The player and the page are real; mpv is a
/// stand-in whose clock the test turns, and the server remembers what's saved.
class ClockMpv implements MpvController {
  final loaded = <(String, double)>[];
  @override
  bool paused = false;
  @override
  bool menuOpen = false;
  @override
  bool get running => true;
  @override
  double position = 100;
  @override
  double get duration => 1300;
  @override
  bool eofReached = false;
  @override
  double cacheTime = 0, volume = 100, audioBitrate = 0;
  @override
  bool muted = false;
  @override
  int audioRate = 0, audioChannels = 0;
  @override
  String audioFormat = '', hwdec = '';

  @override
  Map<String, String> stats() => const {};
  @override
  Future<dynamic> getProperty(String name) async => switch (name) {
        'osd-width' when width > 0 => width,
        'osd-height' when width > 0 => width * 9 ~/ 16,
        _ => null,
      };
  int width = 0; // of the video window; 0 = no answer, so nothing is drawn
  @override
  void setProperty(String name, Object? value) {
    if (name == 'pause') paused = value == true;
  }

  @override
  void setPaused(bool v) => paused = v;
  @override
  void togglePlay() => paused = !paused;
  @override
  void loadFile(String url, {double start = 0, String? alang}) {
    loaded.add((url.split('/')[5], start)); // the file's number
    position = start;
    eofReached = false;
  }

  @override
  Future<String?> currentAudioLang() async => null;
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  test('three episodes count without a press, then none do', () {
    final a = AwakeTracker<void>();
    RunEpisode<void> e(int n) => RunEpisode(fileId: n, title: 'E$n');
    a.touched(e(1), 60);
    final dozing = [for (var n = 2; n <= 6; n++) (() { a.rolled(e(n)); return a.dozing; })()];
    expect(dozing, [false, false, true, true, true]);
    expect((a.lastTouched.fileId, a.firstUncounted.fileId, a.current.fileId), (1, 4, 6));
    expect(a.countedAfterTouch.map((e) => e.fileId), [2, 3]);
    expect(a.skipped.map((e) => e.fileId), [4, 5]);
    a.touched(e(6), 5);
    expect(a.dozing, isFalse);
  });

  late ClockMpv mpv;
  late Map<int, double> saved; // file -> position, as the server has it
  late List<int> order;
  late List<int> wentBack;
  Object? closed;
  Map<int, double>? atQuit; // what was saved by the time the app quit
  var slow = Duration.zero; // how long the server takes to answer Play

  UpNextInfo ep(int n) => UpNextInfo(fileId: n, title: 'Show · S1E$n · Name $n', heading: 'Show', backdropUrl: 'http://pic/$n.jpg');

  Future<void> settle(WidgetTester t, [int ms = 1200]) async {
    for (var i = 0; i < ms ~/ 100; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> press(WidgetTester t, PadButton b) async {
    PadDispatch.dispatch(b);
    await settle(t);
  }

  /// Play the current episode out; the next one starts by itself.
  Future<void> playOut(WidgetTester t) async {
    mpv.position = 1262;
    await settle(t); // finds out what's next
    mpv.position = 1290;
    await settle(t); // the countdown
    mpv
      ..position = 1300
      ..eofReached = true;
    await settle(t, 2000);
    mpv.position = 200;
    await settle(t, 16000); // long enough for the 15 s save
  }

  Future<void> withPlayer(WidgetTester t, Future<void> Function() body) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows; // tests are Android otherwise
    mpv = ClockMpv();
    saved = {};
    order = [];
    wentBack = [];
    closed = null;
    atQuit = null;
    debugQuitApp = () async => atQuit = {...saved};
    addTearDown(() => debugQuitApp = null);
    slow = Duration.zero;
    var current = 1;
    final nav = GlobalKey<NavigatorState>();
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
        create: (_) => CastController(),
        child: MaterialApp(navigatorKey: nav, home: const SizedBox()),
      ));
      nav.currentState!
          .push<Object?>(MaterialPageRoute(
              builder: (_) => PlayerScreen(
                    fileId: 1,
                    baseUrl: 'http://test',
                    title: ep(1).title,
                    popOnEnd: true,
                    backdropUrl: ep(1).backdropUrl,
                    onBackTo: (id) {
                      current = id;
                      wentBack.add(id);
                    },
                    upNext: () async {
                      final n = ++current;
                      return ep(n);
                    },
                  )))
          .then((r) => closed = r);
      await settle(t);
      debugSetPlayer(mpv);
      await settle(t);
      await body();
      debugSetPlayer(null);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 60));
      debugDefaultTargetPlatformOverride = null;
    }, () => MockClient((r) async {
          final path = r.url.path, id = int.tryParse(path.split('/').last);
          if (r.method == 'PUT' && path.startsWith('/api/progress/')) {
            saved[id!] = ((jsonDecode(r.body) as Map)['position'] as num).toDouble();
            order.add(id);
            return http.Response('{}', 200);
          }
          if (path.startsWith('/api/play/')) {
            await Future<void>.delayed(slow);
            return http.Response(jsonEncode({
                  'mode': 'direct',
                  'url': '/api/stream/$id/direct',
                  'intro': {'start': 40, 'end': 75},
                }), 200);
          }
          return http.Response('{}', 404);
        }));
  }

  /// Pressed at 5:00 of episode 1, then nothing until the middle of episode 5.
  Future<void> asleep(WidgetTester t) async {
    mpv.position = 300;
    await settle(t);
    await press(t, PadButton.up);
    for (var i = 0; i < 4; i++) {
      await playOut(t);
    }
    mpv.position = 640;
    await settle(t);
  }

  testWidgets('it keeps playing, but stops counting after three', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      expect(mpv.loaded.map((l) => l.$1), ['2', '3', '4', '5']);
      expect(saved, {1: 1300, 2: 1300, 3: 1300}, reason: 'nothing about 4 and 5');
      expect(find.byType(BpStillWatching), findsNothing, reason: 'it never asks a sleeping person');
    });
  });

  testWidgets('keep going: everything counts after all', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.a);
      expect(find.byType(BpStillWatching), findsOneWidget);
      expect((mpv.paused, debugVideoHidden), (true, true));
      expect(find.text('S1E5 · Name 5, at 10:40'), findsOneWidget);
      expect(find.text('S1E4 · Name 4, from the start'), findsOneWidget);
      expect(find.text('S1E1 · Name 1, at 5:00'), findsOneWidget);
      await press(t, PadButton.a);
      expect(find.byType(BpStillWatching), findsNothing);
      expect((mpv.paused, debugVideoHidden), (false, false));
      expect(saved, {1: 1300, 2: 1300, 3: 1300, 4: 1300, 5: 640});
      expect(order.last, 5, reason: 'the newest one is where Continue Watching goes');
      await playOut(t);
      expect(saved[5], 1300);
      expect(saved[6], 200);
    });
  });

  testWidgets('back to where it stopped counting', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.x);
      await press(t, PadButton.down);
      await press(t, PadButton.a);
      expect(mpv.loaded.last, ('4', 0.0));
      expect((mpv.paused, debugVideoHidden), (false, false));
      expect(wentBack, [4]);
      mpv.position = 200;
      await settle(t, 32000);
      expect(saved, {1: 1300, 2: 1300, 3: 1300, 4: 200});
      await playOut(t);
      expect(mpv.loaded.last.$1, '5', reason: 'the show goes on from there');
    });
  });

  testWidgets('back to the last press: the ones after it are unwatched again', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.right);
      await press(t, PadButton.up); // round to the last one
      await press(t, PadButton.a);
      expect(mpv.loaded.last, ('1', 300.0));
      await settle(t, 32000);
      expect(saved, {1: 300, 2: 0, 3: 0});
      expect(order.last, 1);
    });
  });

  testWidgets('B stops, and nothing is saved', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.a);
      await press(t, PadButton.b);
      expect(closed, 'cancelled');
      await settle(t, 16000);
      expect(saved, {1: 1300, 2: 1300, 3: 1300});
    });
  });

  testWidgets('X: the spot of the last press is kept, and NASCinema quits', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.a);
      await press(t, PadButton.up); // round to the last one
      await press(t, PadButton.x);
      expect(closed, 'cancelled');
      expect(mpv.loaded.last.$1, '5', reason: 'it did not start playing again');
      await settle(t, 2000);
      expect(atQuit, {1: 300, 2: 0, 3: 0});
      await settle(t, 32000);
      expect(saved, {1: 300, 2: 0, 3: 0});
      expect(order.last, 1);
    });
  });

  testWidgets('B to leave asks first; A keeps where they dozed off', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.b);
      expect(find.text('Where should it pick up next time?'), findsOneWidget);
      expect(find.text('Save and quit NASCinema'), findsOneWidget);
      await press(t, PadButton.a); // the last press is the first one here
      expect(closed, 'cancelled');
      expect(saved, {1: 300, 2: 0, 3: 0});
      await settle(t, 3000);
      expect(atQuit, isNull, reason: 'A goes to the menu');
    });
  });

  // 2027-01-01: woke up, pressed B, and there was no way to close it all.
  testWidgets('B to leave, then X: keeps where they dozed off and quits NASCinema', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.b);
      await press(t, PadButton.x);
      expect(closed, 'cancelled');
      await settle(t, 2000);
      expect(atQuit, {1: 300, 2: 0, 3: 0}, reason: 'saved before it quit');
    });
  });

  testWidgets('the background is the picture of the episode they are on', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.b);
      List<String> shown() => [
            for (final i in t.widgetList<Image>(find.byType(Image)))
              if (i.image case NetworkImage(:final url) when url.startsWith('http://pic/')) url
          ];
      expect(shown(), ['http://pic/1.jpg'], reason: 'the last press');
      await press(t, PadButton.down);
      expect(shown(), ['http://pic/5.jpg'], reason: 'right here');
      await press(t, PadButton.down);
      expect(shown(), ['http://pic/4.jpg'], reason: 'where it stopped counting');
      await press(t, PadButton.down);
      expect(shown(), ['http://pic/1.jpg']);
    });
  });

  testWidgets('B to leave, "Right here", X: this spot is saved before it quits', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await press(t, PadButton.b);
      await press(t, PadButton.down);
      await press(t, PadButton.x);
      await settle(t, 2000);
      expect(atQuit, {1: 1300, 2: 1300, 3: 1300, 4: 1300, 5: 640});
    });
  });

  testWidgets('waking up after one episode: B asks, twice B just closes', (t) async {
    await withPlayer(t, () async {
      mpv.position = 300;
      await settle(t);
      await press(t, PadButton.up);
      await playOut(t);
      await press(t, PadButton.b);
      expect(find.text('Where should it pick up next time?'), findsOneWidget);
      expect(find.textContaining('stopped counting'), findsNothing, reason: 'it still counts');
      mpv.position = 200;
      await press(t, PadButton.b);
      expect(closed, 'cancelled');
      expect(saved, {1: 1300, 2: 200});
    });
  });

  testWidgets('pausing first does not forget it', (t) async {
    await withPlayer(t, () async {
      mpv.position = 300;
      await settle(t);
      await press(t, PadButton.up);
      await playOut(t);
      await press(t, PadButton.a);
      expect(mpv.paused, isTrue);
      expect(find.byType(BpStillWatching), findsNothing);
      await press(t, PadButton.b);
      expect(find.text('S1E1 · Name 1, at 5:00'), findsOneWidget);
      await press(t, PadButton.a);
      expect(saved, {1: 300, 2: 0});
      expect(closed, 'cancelled');
    });
  });

  testWidgets('Skip Intro, then asleep: it comes back right after the intro', (t) async {
    await withPlayer(t, () async {
      mpv.position = 45;
      await settle(t);
      await press(t, PadButton.a); // Skip Intro
      expect(mpv.paused, isFalse);
      for (var i = 0; i < 5; i++) {
        await playOut(t);
      }
      await press(t, PadButton.b);
      expect(find.text('S1E1 · Name 1, at 1:15'), findsOneWidget);
      await press(t, PadButton.a);
      expect(saved, {1: 75, 2: 0, 3: 0});
    });
  });

  testWidgets('awake and watching: B just closes', (t) async {
    await withPlayer(t, () async {
      await press(t, PadButton.up);
      await playOut(t);
      await press(t, PadButton.up); // back in episode 2
      await settle(t, 185000); // three minutes on
      await press(t, PadButton.b);
      expect(find.byType(BpStillWatching), findsNothing);
      expect(closed, isNull);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(saved, {1: 1300, 2: 200});
    });
  });

  testWidgets('a press now and then: it never comes up', (t) async {
    await withPlayer(t, () async {
      for (var i = 0; i < 5; i++) {
        await press(t, PadButton.up);
        await playOut(t);
      }
      await press(t, PadButton.up);
      expect(find.byType(BpStillWatching), findsNothing);
      expect(saved.keys, [1, 2, 3, 4, 5, 6]);
    });
  });

  /// The credits of episode 1, with the Up Next screen on.
  Future<void> credits(WidgetTester t) async {
    mpv.position = 1262;
    await settle(t);
    mpv.position = 1287;
    await settle(t);
  }

  testWidgets('Up Next: A starts it, A again pauses it, also before it has loaded', (t) async {
    await withPlayer(t, () async {
      await credits(t);
      slow = const Duration(milliseconds: 600);
      PadDispatch.dispatch(PadButton.a);
      await settle(t, 200);
      expect(mpv.loaded, isEmpty);
      await press(t, PadButton.a);
      expect(mpv.loaded.map((l) => l.$1), ['2'], reason: 'loaded once');
      expect(mpv.paused, isTrue);
      await press(t, PadButton.a);
      expect(mpv.paused, isFalse);
      await credits(t);
      await press(t, PadButton.a);
      expect((mpv.loaded.last.$1, mpv.paused), ('3', false), reason: 'one press just plays it');
      await press(t, PadButton.a);
      expect((mpv.loaded.last.$1, mpv.paused), ('3', true));
    });
  });

  // B99 S6E6, 2026-12-31: paused while the picture was still growing back from
  // the credits, and the whole screen stayed tiny in the corner.
  testWidgets('Up Next: A, then A right away: the screen is drawn for the full window', (t) async {
    final scales = <String, double>{};
    PlayerUi.debugImage = (_) async => null;
    PlayerUi.debugPaint = (piece, s, scale, steps) async {
      scales[uiPieces.entries.firstWhere((e) => e.value == piece).key] = scale;
      return (bgra: Uint8List(0), width: 1, height: 1);
    };
    debugStoreBitmap = (name, _) async => 'C:/x/$name.bgra';
    await withPlayer(t, () async {
      await credits(t);
      mpv.width = 1440;
      PadDispatch.dispatch(PadButton.a);
      await t.pump(const Duration(milliseconds: 50));
      PadDispatch.dispatch(PadButton.a);
      for (final w in [1474, 1706, 2447, 3305, 3741, 3839, 3840]) {
        await t.pump(const Duration(milliseconds: 60));
        mpv.width = w;
      }
      await settle(t, 3000);
      expect(mpv.paused, isTrue);
      expect(scales.keys, containsAll(['logo', 'title', 'bar', 'cast', 'hints', 'clock']));
      expect(scales.values.toSet(), {2.0});
    });
    PlayerUi.debugImage = null;
    PlayerUi.debugPaint = null;
    debugStoreBitmap = null;
  });

  testWidgets('Space on a real keyboard asks too, and leaves it paused', (t) async {
    await withPlayer(t, () async {
      await asleep(t);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await settle(t);
      expect(find.byType(BpStillWatching), findsOneWidget);
      expect(mpv.paused, isTrue);
    });
  });
}
