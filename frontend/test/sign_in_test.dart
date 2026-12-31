import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/screens/sign_in_screen.dart';
import 'package:nascinema/services/api_service.dart';
import 'package:nascinema/services/auth_service.dart';
import 'package:nascinema/services/gamepad/pad_dispatch.dart';

const nas = 'http://nas:8400';

http.Response j(Object o, [int s = 200]) => http.Response(jsonEncode(o), s);

/// A server with one account (matt / "Secret 1"), like the real one.
class FakeServer {
  bool legacy = false, empty = false, down = false;
  String good = 'tok1';
  final asked = <String>[];
  final tokens = <String?>[];

  Future<http.Response> call(http.Request r) async {
    if (down) throw http.ClientException('no route');
    asked.add('${r.method} ${r.url.path}');
    final t = r.headers['Authorization'];
    tokens.add(t);
    Map user() => {'id': 1, 'username': 'matt', 'role': 'admin'};
    if (legacy) return r.url.path == '/api/movies' ? j({'movies': []}) : j({'detail': 'Not Found'}, 404);
    switch (r.url.path) {
      case '/api/setup/status':
        return j({'needs_setup': empty});
      case '/api/auth/login':
        final b = jsonDecode(r.body) as Map;
        return b['username'] == 'matt' && b['password'] == 'Secret 1'
            ? j({'token': good, 'user': user()})
            : j({'detail': 'Invalid username or password'}, 401);
      case '/api/auth/redeem-invite':
        final b = jsonDecode(r.body) as Map;
        return b['code'] == 'abcd'
            ? j({'token': good, 'user': {...user(), 'username': b['username'], 'role': 'user'}})
            : j({'detail': "That invite code isn't valid"}, 400);
    }
    if (t != 'Bearer $good') return j({'detail': 'Sign in first'}, 401);
    return switch (r.url.path) {
      '/api/auth/me' => j({'user': user()}),
      '/api/auth/refresh' => j({'token': good = '$good+', 'user': user()}),
      '/api/auth/media-token' => j({'media_token': 'media/1'}),
      '/api/movies' => j({'movies': []}),
      _ => j({}, 404),
    };
  }
}

Future<T> on<T>(FakeServer s, Future<T> Function() body) =>
    http.runWithClient(body, () => MockClient(s.call));

void main() {
  final auth = Auth.instance;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    auth.debugSet();
  });

  test('sign in, come back later, and every request carries the session', () async {
    final s = FakeServer();
    await on(s, () async {
      expect(await auth.open('$nas/'), AuthState.signIn);
      expect(await auth.signIn('matt', 'nope'), 'Invalid username or password');
      expect(auth.expired, isFalse, reason: 'a wrong password is not an ended session');
      expect(await auth.signIn(' matt ', 'Secret 1'), isNull);
      expect(auth.state, AuthState.ready);

      auth.debugSet(); // the app closes
      expect(await auth.open(nas), AuthState.ready);
      expect(auth.username, 'matt');
      await ApiService(nas).listMovies();
      expect(s.tokens.last, 'Bearer tok1+', reason: 'traded for a fresh one at the start');
    });
  });

  test('an ended session goes back to signing in, once, and is forgotten', () async {
    final s = FakeServer();
    await on(s, () async {
      await auth.open(nas);
      await auth.signIn('matt', 'Secret 1');
      s.good = 'other';
      var told = 0;
      void count() => told++;
      auth.addListener(count);
      await Future.wait([
        for (var i = 0; i < 3; i++)
          ApiService(nas).listMovies().then((_) {}, onError: (_) {})
      ]);
      auth.removeListener(count);
      expect((auth.state, auth.expired, told), (AuthState.signIn, true, 1));
      auth.debugSet();
      expect(await auth.open(nas), AuthState.signIn);
    });
  });

  test('a server that is down does not sign anyone out', () async {
    final s = FakeServer();
    await on(s, () async {
      await auth.open(nas);
      await auth.signIn('matt', 'Secret 1');
      auth.debugSet();
      s.down = true;
      expect(await auth.open(nas), AuthState.ready);
      expect(auth.signedIn, isTrue);
    });
  });

  test('a server from before accounts needs no sign-in; an empty one needs its first', () async {
    final s = FakeServer()..legacy = true;
    await on(s, () async {
      expect(await auth.open(nas), AuthState.ready);
      expect(auth.media('$nas/api/stream/1/direct'), '$nas/api/stream/1/direct');
      await ApiService(nas).listMovies();
      expect(s.tokens.last, isNull);
      s
        ..legacy = false
        ..empty = true;
      expect(await auth.open(nas), AuthState.setup);
    });
  });

  test('the tokens only go to the server they came from', () async {
    auth.debugSet(base: nas, token: 't', mediaToken: 'm/+');
    for (final other in ['http://nas:8401/x', 'https://nas:8400/x', 'http://nas.evil:8400/x', 'http://evil/?u=$nas']) {
      expect(auth.headersFor(Uri.parse(other)), isEmpty, reason: other);
      expect(auth.media(other), other);
    }
    expect(auth.headersFor(Uri.parse('$nas/api/movies')), {'Authorization': 'Bearer t'});
    // Another server's own sign-in is kept apart.
    final s = FakeServer();
    await on(s, () async {
      await auth.open(nas);
      await auth.signIn('matt', 'Secret 1');
      expect(await auth.open('http://elsewhere:8400'), AuthState.signIn);
      expect(s.tokens.last, isNull);
      expect(await auth.open(nas), AuthState.ready);
    });
  });

  test('addresses for players carry the media token, never the session', () {
    auth.debugSet(base: nas, token: 'session', mediaToken: 'm/+');
    expect(auth.media('$nas/api/stream/7/direct'), '$nas/api/stream/7/direct?token=m%2F%2B');
    expect(auth.media('$nas/api/movies/7/trailer?variant=hdr'),
        '$nas/api/movies/7/trailer?variant=hdr&token=m%2F%2B');
    final once = auth.media('$nas/api/stream/7/direct');
    expect(auth.media(once), once);
    expect(auth.media('https://tv/api/stream/7/direct', castBase: 'https://tv'),
        'https://tv/api/stream/7/direct?token=m%2F%2B');
    expect(auth.media(r'\\nas\movies\a.mkv'), r'\\nas\movies\a.mkv');
    // What finds a downloaded subtitle in mpv's list still does.
    expect(RegExp(r'/api/subtitles/\d+/file/([^/?#]+)\.vtt').firstMatch(auth.media('$nas/api/subtitles/7/file/en.123.vtt'))![1],
        'en.123');
  });

  Future<int Function()> show(WidgetTester t, {required bool couch}) async {
    var done = 0;
    if (couch) {
      t.view.physicalSize = const Size(1920, 1080);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }
    await t.pumpWidget(MaterialApp(
        home: SignInScreen(couch: couch, onDone: () => done++, onBack: () {})));
    await t.pump();
    return () => done;
  }

  testWidgets('couch: a whole sign-in with only the controller', (t) async {
    final s = FakeServer();
    await on(s, () async {
      await auth.open(nas);
      final done = await show(t, couch: true);
      // Where each key is, the way a thumb gets there.
      const rows = ['1234567890', 'qwertyuiop', 'asdfghjkl-', 'zxcvbnm._@'];
      var r = 1, c = 0;
      Future<void> go(int row, int col) async {
        while (r != row) {
          PadDispatch.dispatch(row > r ? PadButton.down : PadButton.up);
          r += row > r ? 1 : -1;
        }
        while (c != col) {
          PadDispatch.dispatch(col > c ? PadButton.right : PadButton.left);
          c += col > c ? 1 : -1;
        }
        await t.pump();
      }

      Future<void> type(String text) async {
        for (final ch in text.split('')) {
          final row = rows.indexWhere((x) => x.contains(ch.toLowerCase()));
          final up = ch != ch.toLowerCase();
          if (up) PadDispatch.clickLeft(); // Shift, for this one letter
          await go(row, rows[row].indexOf(ch.toLowerCase()));
          PadDispatch.dispatch(PadButton.a);
          await t.pump();
        }
      }

      await type('mattt');
      PadDispatch.dispatch(PadButton.x); // one too many
      await t.pump();
      expect(find.text('matt▏'), findsOneWidget);
      PadDispatch.dispatch(PadButton.start); // next field
      await type('Secret');
      expect(find.text('••••••▏'), findsOneWidget);
      // The action row has five keys: down from the '-' end and back to Space.
      await go(3, 5);
      PadDispatch.dispatch(PadButton.down);
      PadDispatch.dispatch(PadButton.a); // Space
      PadDispatch.dispatch(PadButton.up);
      r = 3;
      c = 5;
      await type('1');
      PadDispatch.dispatch(PadButton.start);
      await t.pumpAndSettle();
      expect(done(), 1);
      expect(auth.username, 'matt');
      auth.debugSet(); // stops its hourly timer
    });
  });

  testWidgets('couch: around the edges, Shift, Caps Lock and symbols', (t) async {
    await on(FakeServer(), () async {
      await auth.open(nas);
      await show(t, couch: true);
      void press(List<PadButton> b) => b.forEach(PadDispatch.dispatch);
      Future<void> says(String s) async {
        await t.pump();
        expect(find.text('$s▏'), findsOneWidget);
      }

      const a = PadButton.a, left = PadButton.left, right = PadButton.right;
      press([left, a]); // q, around to p
      await says('p');
      press([right, a]); // and back
      await says('pq');

      PadDispatch.clickLeft();
      press([a, a]); // one capital, then small again
      await says('pqQq');
      PadDispatch.clickLeft(long: true);
      press([a, a]);
      await says('pqQqQQ');
      PadDispatch.clickLeft(); // a click ends Caps Lock
      press([a]);
      await says('pqQqQQq');

      press([PadButton.up]);
      PadDispatch.clickLeft();
      press([a, a]); // Shift+1, then 1
      await says('pqQqQQq!1');

      press([PadButton.y, PadButton.down, a, PadButton.y, a]); // ! then q again
      await says('pqQqQQq!1!q');
    });
  });

  testWidgets('couch: every character a password can have is on the keyboard', (t) async {
    await on(FakeServer(), () async {
      await auth.open(nas);
      await show(t, couch: true);
      final seen = <String>{' '}; // Space has a key of its own
      void look() => seen.addAll([
            for (final w in t.widgetList<Text>(find.byType(Text)))
              if ((w.data ?? '').length == 1) w.data!
          ]);
      await t.pump();
      look();
      PadDispatch.clickLeft(long: true);
      await t.pump();
      look();
      PadDispatch.dispatch(PadButton.y);
      await t.pump();
      look();
      final missing = [
        for (var c = 32; c < 127; c++)
          if (!seen.contains(String.fromCharCode(c))) String.fromCharCode(c)
      ];
      expect(missing, isEmpty);
    });
  });

  testWidgets('couch: a real keyboard works too, and a mistake is explained', (t) async {
    final s = FakeServer();
    await on(s, () async {
      await auth.open(nas);
      final done = await show(t, couch: true);
      for (final k in [LogicalKeyboardKey.keyM, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyT, LogicalKeyboardKey.keyT]) {
        await t.sendKeyEvent(k);
      }
      await t.pump();
      expect(find.text('matt▏'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.sendKeyEvent(LogicalKeyboardKey.keyX);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('Invalid username or password'), findsOneWidget);
      expect(done(), 0);
    });
  });

  testWidgets('phone and PC: an invite code makes an account', (t) async {
    final s = FakeServer();
    await on(s, () async {
      await auth.open(nas);
      final done = await show(t, couch: false);
      await t.tap(find.text('I have an invite code'));
      await t.pump();
      final boxes = find.byType(TextField);
      expect(boxes, findsNWidgets(3));
      await t.enterText(boxes.at(0), 'abcd');
      await t.enterText(boxes.at(1), 'dad');
      await t.enterText(boxes.at(2), 'long enough');
      await t.tap(find.text('Create account'));
      await t.pumpAndSettle();
      expect(done(), 1);
      expect((auth.username, auth.isAdmin), ('dad', false));
      auth.debugSet();
    });
  });
}
