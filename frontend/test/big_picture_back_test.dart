import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nascinema/models/home.dart';
import 'package:nascinema/models/movie.dart';
import 'package:nascinema/screens/big_picture/big_picture_screen.dart';
import 'package:nascinema/services/remote/remote_control.dart';

Movie _movie(int id, {double? resume}) => Movie(
      id: id,
      title: 'Movie $id',
      year: 2000 + id,
      runtime: 120,
      resumePosition: resume,
    );

HomeData _home() => HomeData(
      featured: [_movie(1), _movie(2)],
      rails: [
        HomeRail(key: 'cw', title: 'Continue Watching', movies: [_movie(3, resume: 600)]),
        HomeRail(key: 'pop', title: 'Popular', movies: [_movie(4), _movie(5), _movie(6)]),
      ],
    );

// Opening/closing the menu first stops the hero's trailer player: frames
// (fake time) and real platform I/O, in turn — fake time alone never gets
// there (2026-12-23).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 2; i++) {
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('Back on home opens the menu and keeps big picture open',
      (tester) async {
    // The home screen reads saved settings; without this the read waits on a
    // platform plugin that doesn't exist in tests (the real failure, 2026-12-23).
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                BigPictureScreen(baseUrl: 'http://test', initialData: _home()),
          )),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(BigPictureScreen), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    expect(find.text('Exit Big Picture'), findsOneWidget);
    expect(find.byType(BigPictureScreen), findsOneWidget);

    // Esc again dismisses the menu and stays in big picture.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Exit Big Picture'), findsNothing);
    expect(find.byType(BigPictureScreen), findsOneWidget);

    // Tear down so the hero's timers don't outlive the test — and stop the
    // remote-control link Big Picture starts (it lives for the app's lifetime
    // by design; its 5 s heartbeat would otherwise still be pending).
    RemoteControl.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
