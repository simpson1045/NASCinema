import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/screens/big_picture/big_picture_screen.dart';
import 'package:nascinema/services/gamepad/pad_dispatch.dart';
import 'package:nascinema/services/remote/remote_control.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The server took longer than the app's 25 s to answer at startup and big
/// picture sat on "Could not load the library: TimeoutException" until the app
/// was closed and reopened (ELKO, 2026-12-27). It has to recover by itself.
void main() {
  final home = jsonEncode({
    'featured': [],
    'rails': [
      {
        'key': 'popular',
        'title': 'Popular',
        'movies': [
          {'id': 1, 'title': 'Movie 1', 'year': 2001},
          {'id': 2, 'title': 'Movie 2', 'year': 2002},
        ],
      },
    ],
  });

  /// Runs [body] against a fake server; [onHome] answers /api/home, given how
  /// many times it has been asked (1 = the first time).
  Future<void> withServer(
    WidgetTester tester,
    Future<http.Response> Function(int call) onHome,
    Future<void> Function(int Function() calls) body,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(
        home: BigPictureScreen(baseUrl: 'http://test'),
      ));
      await body(() => calls);
      RemoteControl.stop();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 60));
    }, () => MockClient((req) async {
          if (req.url.path == '/api/home') return onHome(++calls);
          return http.Response('{}', 404);
        }));
  }

  Future<http.Response> never() => Completer<http.Response>().future;
  Future<http.Response> ok() async => http.Response(home, 200);

  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('a slow server at startup: home loads by itself later',
      (tester) async {
    await withServer(tester, (n) => n <= 2 ? never() : ok(), (calls) async {
      await wait(tester, 26);
      expect(find.textContaining('slow to answer'), findsOneWidget);
      expect(find.textContaining('TimeoutException'), findsNothing);
      await wait(tester, 40);
      expect(find.text('Popular'), findsOneWidget);
      expect(find.textContaining('slow to answer'), findsNothing);
      // Loaded: it stops asking.
      final n = calls();
      await wait(tester, 60);
      expect(calls(), n);
    });
  });

  testWidgets('a server error retries too, and says what it was',
      (tester) async {
    await withServer(
        tester, (n) => n == 1 ? Future.value(http.Response('', 502)) : ok(),
        (calls) async {
      await wait(tester, 1);
      expect(find.textContaining('HTTP 502'), findsOneWidget);
      await wait(tester, 7);
      expect(find.text('Popular'), findsOneWidget);
    });
  });

  testWidgets('A tries again right away, without stacking up requests',
      (tester) async {
    await withServer(
        tester, (n) => n == 1 ? Future.value(http.Response('', 502)) : never(),
        (calls) async {
      await wait(tester, 1);
      expect(calls(), 1);
      PadDispatch.dispatch(PadButton.a);
      await tester.pump();
      expect(calls(), 2);
      PadDispatch.dispatch(PadButton.a);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await wait(tester, 10);
      expect(calls(), 2, reason: 'one request at a time');
    });
  });

  testWidgets('the menu opens and the arrows are harmless on the error screen',
      (tester) async {
    await withServer(
        tester, (n) => Future.value(http.Response('', 502)), (calls) async {
      await wait(tester, 1);
      for (final k in [
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
      ]) {
        await tester.sendKeyEvent(k);
      }
      expect(tester.takeException(), isNull);
      PadDispatch.dispatch(PadButton.start);
      await wait(tester, 1);
      expect(find.text('Exit Big Picture'), findsOneWidget);
      // Something is open over home (a menu here, a movie started by remote
      // control the same way): home must not reload underneath it.
      final n = calls();
      await wait(tester, 30);
      expect(calls(), n);
    });
  });
}
