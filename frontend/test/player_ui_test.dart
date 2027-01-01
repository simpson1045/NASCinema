import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/models/player_info.dart';
import 'package:nascinema/screens/player/player_view_native.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/gamepad/pad_dispatch.dart';
import 'package:nascinema/services/mpv/mpv_controller.dart';
import 'package:nascinema/services/mpv/player_ui.dart';
import 'package:nascinema/services/mpv/player_ui_art.dart';
import 'package:nascinema/services/mpv/skip_intro_box.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The player's own screen (Matt, 2026-12-28: logo, clock, "Who is that guy?",
/// facts). The real PlayerScreen; mpv is a stand-in that keeps track of what's
/// drawn over the film.
class FakeMpv implements MpvController {
  final up = <int>{}; // overlays on screen
  final log = <String>[];
  String? menu;
  double at = 100;
  double length = 1300;
  List<Map<String, Object>> chapters = const [];
  String subPos = '100';
  int width = 3840;

  @override
  bool paused = false;
  @override
  bool menuOpen = false;
  @override
  bool get running => true;
  @override
  double get position => at;
  @override
  double get duration => length;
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
  Future<dynamic> getProperty(String name) async => switch (name) {
        'osd-width' => width,
        'osd-height' => width * 9 ~/ 16,
        'track-list' => <dynamic>[],
        'chapter-list' => chapters,
        _ => null,
      };

  @override
  void command(List<Object?> args) {
    log.add(args.join(' '));
    switch (args[0]) {
      case 'overlay-add':
        up.add(args[1]! as int);
      case 'overlay-remove':
        up.remove(args[1]);
      case 'osd-overlay':
        args[2] == 'none' ? up.remove(args[1]) : up.add(args[1]! as int);
      case 'set' when args[1] == 'sub-pos':
        subPos = '${args[2]}';
    }
  }

  @override
  void togglePlay() => paused = !paused;
  @override
  void setPaused(bool p) => paused = p;
  @override
  void seekBy(double seconds) => log.add('seekBy $seconds');
  @override
  void seek(double seconds) => log.add('seek $seconds');
  @override
  void uosc(String binding) {
    log.add('uosc $binding');
    if (binding == 'audio') menuOpen = true;
  }

  @override
  void openMenu(Map<String, Object?> m) {
    menu = '${m['type']}';
    menuOpen = true;
  }

  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Map<String, dynamic> _person(int id, String name, String role) =>
    {'id': id, 'name': name, 'character': role, 'guest': false, 'photo': 'http://x/$id.jpg'};

final _info = {
  'kind': 'episode',
  'title': 'The Big House (1)',
  'line': 'Season 5 · Episode 1',
  'show': 'Brooklyn Nine-Nine',
  'overview': 'Stuck behind bars, Jake lands in trouble over some delicious contraband.',
  'details': ['TV-14', '22 min', 'Comedy, Crime'],
  'cast': [
    _person(1, 'Lou Diamond Phillips', 'Jeff Romero'),
    _person(2, 'Toby Huss', 'Warden Granville'),
    _person(3, 'Tim Meadows', 'Caleb John Gosche'),
    _person(4, 'Andy Samberg', 'Jake Peralta'),
    _person(5, 'Terry Crews', 'Terry Jeffords'),
    _person(6, 'Stephanie Beatriz', 'Rosa Diaz'),
    _person(7, 'Andre Braugher', 'Raymond Holt'),
    _person(8, 'Joe Lo Truglio', 'Charles Boyle'),
  ],
  'facts': [
    {'label': 'THIS EPISODE', 'text': 'It opened Season 5 on September 26, 2017.'},
    {'label': 'BEHIND THE CAMERA', 'text': 'Directed by Tristram Shapeero, written by Luke Del Tredici.'},
  ],
};
final _people = {
  'people': {
    '1': {'also_in': ['La Bamba', 'Stargate Universe', 'Courage Under Fire'], 'library': <String>[]},
  },
  'facts': [
    {'label': 'TOBY HUSS', 'text': 'You also have Vegas Vacation on the shelf.'},
  ],
};

int _id(String piece) => uiPieces[piece]!.id;
final _main = {for (final n in ['top', 'bottom', 'clock', 'logo', 'title', 'hints', 'bar', 'cast']) _id(n)};
final _panel = {for (final n in ['top', 'foot', 'side', 'logo', 'panelHints', 'panel']) _id(n)};

void main() {
  late FakeMpv mpv;
  late List<String> asked;
  // What each piece showed when it was last painted.
  final scales = <String, double>{};
  late Map<String, ({double position, int tab, int focus, bool paused, bool skip, int cast, List<int> now, String first, List<double> chapters})> painted;

  Future<void> settle(WidgetTester t, [int ms = 1000]) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> press(WidgetTester t, PadButton b) async {
    PadDispatch.dispatch(b);
    await settle(t);
  }

  Future<void> withPlayer(WidgetTester t, Future<void> Function() body,
      {Map<String, dynamic>? play, bool oldServer = false, Map<String, dynamic> scan = const {}}) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.windows; // tests are Android otherwise
    mpv = FakeMpv();
    asked = [];
    painted = {};
    PlayerUi.debugImage = (_) async => null;
    PlayerUi.debugPaint = (piece, s, scale, steps) async {
      final name = uiPieces.entries.firstWhere((e) => e.value == piece).key;
      scales[name] = scale;
      painted[name] = (
        position: s.position, tab: s.tab, focus: s.focus[s.tab],
        paused: s.paused, skip: s.skipIntro, cast: s.info.cast.length,
        now: s.onScreen, first: s.cast.isEmpty ? '' : s.cast.first.name, chapters: s.chapters,
      );
      return (bgra: Uint8List(0), width: 1, height: 1);
    };
    http.Response json(Object o) =>
        http.Response.bytes(utf8.encode(jsonEncode(o)), 200);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
        create: (_) => CastController(),
        child: const MaterialApp(
            home: PlayerScreen(fileId: 9, baseUrl: 'http://test', title: 'Show · S5 · E1')),
      ));
      await settle(t);
      debugSetPlayer(mpv);
      debugStoreBitmap = (name, _) async => 'C:/x/$name.bgra';
      await settle(t);
      await body();
      debugSetPlayer(null);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 5));
    }, () => MockClient((r) async {
          asked.add(r.url.path);
          if (!oldServer && r.url.path == '/api/player-info/9') return json({..._info, 'on_screen': scan});
          if (!oldServer && r.url.path == '/api/player-info/9/people') return json(_people);
          if (r.url.path == '/api/play/9' && play != null) return json(play);
          return http.Response('{}', 404);
        }));
    PlayerUi.debugImage = null;
    PlayerUi.debugPaint = null;
    debugStoreBitmap = null;
    debugDefaultTargetPlatformOverride = null;
  }

  const play = {
    'mode': 'direct', 'url': '/api/stream/9', 'reason': '', 'source': <String, dynamic>{},
    'intro': {'start': 90.0, 'end': 130.0},
  };

  void player(String what, Future<void> Function(WidgetTester t) body,
          {Map<String, dynamic> play = play, bool oldServer = false, Map<String, dynamic> scan = const {}}) =>
      testWidgets(what, (t) => withPlayer(t, () => body(t), play: play, oldServer: oldServer, scan: scan),
          skip: !Platform.isWindows);
  final noIntro = {...play}..remove('intro');

  player('nothing on screen while just watching; up brings it all up; then it goes away', (t) async {
    await settle(t, 3000);
    expect(mpv.up, isEmpty);
    await press(t, PadButton.up);
    expect(mpv.up, _main);
    expect(painted['cast']!.cast, 8);
    expect(mpv.subPos, '62', reason: 'subtitles step above the cast row');
    await settle(t, 7000);
    expect(mpv.up, isEmpty);
    expect(mpv.subPos, '100');
  }, play: noIntro);

  player('pausing keeps it up; playing on lets it go', (t) async {
    await press(t, PadButton.a);
    expect(mpv.paused, isTrue);
    await settle(t, 20000);
    expect(mpv.up, _main);
    expect(painted['hints']!.paused, isTrue);
    await press(t, PadButton.a);
    await settle(t, 7000);
    expect(mpv.up, isEmpty);
  }, play: noIntro);

  player('the window grew while it was up: all of it is drawn again', (t) async {
    mpv.width = 1440;
    await press(t, PadButton.up);
    expect(scales['cast'], 0.75);
    mpv
      ..width = 3840
      ..at = 101;
    await settle(t);
    expect({for (final n in ['logo', 'title', 'bar', 'cast', 'hints', 'clock']) scales[n]}, {2.0});
    final last = mpv.log.lastWhere((l) => l.startsWith('overlay-add ${_id('cast')} ')).split(' ');
    expect(int.parse(last[2]), (uiPieces['cast']!.rect.left * 2).round(), reason: 'and put in the right place');
  }, play: noIntro);

  // B99 S7E5, 2027-01-01: the length came from the server before mpv had the
  // file open, so "no chapters" was the answer, and it never asked again.
  player('chapters that come late still get their marks, also while paused', (t) async {
    await press(t, PadButton.a);
    expect(painted['bar']!.chapters, isEmpty);
    mpv.chapters = [for (final s in [0.0, 348.2, 669.6]) {'title': 'Chapter', 'time': s}];
    await settle(t, 1500);
    expect(painted['bar']!.chapters, [0, 348.2, 669.6]);
    expect(painted['hints']!.chapters, hasLength(3));
  }, play: noIntro);

  player('paused from somewhere else (the remote): it comes up too', (t) async {
    mpv.paused = true;
    await settle(t);
    expect(mpv.up, _main);
  }, play: noIntro);

  player('the timeline follows the film, and a skip shows where it lands', (t) async {
    await press(t, PadButton.up);
    mpv.at = 103;
    await settle(t);
    expect(painted['bar']!.position, 103);
    PadDispatch.dispatch(PadButton.right);
    PadDispatch.dispatch(PadButton.right);
    PadDispatch.dispatch(PadButton.right);
    await settle(t, 200);
    expect(painted['bar']!.position, 133);
    expect(mpv.log.where((l) => l.contains('flash-timeline')), isEmpty, reason: 'one timeline is enough');
  }, play: noIntro);

  player('chapters: marks on the timeline and LB RB in the buttons, also for the next one', (t) async {
    await press(t, PadButton.up);
    expect(painted['bar']!.chapters, isEmpty);
    mpv
      ..chapters = [for (final (i, s) in [0.0, 310.35, 733.69].indexed) {'title': 'Chapter ${i + 1}', 'time': s}]
      ..length = 1302; // the next episode opened
    await settle(t);
    expect(painted['bar']!.chapters, [0, 310.35, 733.69]);
    expect(painted['hints']!.chapters, hasLength(3));
    mpv
      ..chapters = const []
      ..length = 1100;
    await settle(t);
    expect(painted['hints']!.chapters, isEmpty, reason: 'nothing to skip between: no button for it');
  }, play: noIntro);

  test('marks: not at 0:00, not crammed together, not off the end', () {
    final s = PlayerUiState()
      ..duration = 1000
      ..chapters = const [0, 100, 101, 500, 999, 1200];
    expect(uiChapterMarks(s, 1000), [100, 500]);
    s.duration = 0;
    expect(uiChapterMarks(s, 1000), isEmpty);
  });

  player('up again: the panel, and the film plays on', (t) async {
    await press(t, PadButton.up);
    expect(asked, isNot(contains('/api/player-info/9/people')));
    await press(t, PadButton.up);
    expect(mpv.up, _panel);
    expect(mpv.paused, isFalse);
    expect(asked, contains('/api/player-info/9/people'));
    await press(t, PadButton.down);
    expect((painted['panel']!.tab, painted['panel']!.focus), (0, 1));
    await press(t, PadButton.rb);
    expect((painted['panel']!.tab, painted['panel']!.focus), (1, 0));
    // 2 facts of the title + 1 about the cast; the end is the end
    for (var i = 0; i < 5; i++) {
      await press(t, PadButton.down);
    }
    expect(painted['panel']!.focus, 2);
    await press(t, PadButton.lb);
    expect((painted['panel']!.tab, painted['panel']!.focus), (0, 1), reason: 'keeps your place');
    await settle(t, 30000);
    expect(mpv.up, _panel, reason: "it's being read");
    await press(t, PadButton.b);
    expect(mpv.up, isEmpty);
    expect(find.byType(PlayerScreen), findsOneWidget, reason: "B didn't leave the film");
  }, play: noIntro);

  player('A in the panel pauses; closing it then leaves the main screen', (t) async {
    await press(t, PadButton.up);
    await press(t, PadButton.up);
    await press(t, PadButton.a);
    expect(mpv.paused, isTrue);
    expect(mpv.up, _panel);
    await press(t, PadButton.b);
    expect(mpv.up, _main);
  }, play: noIntro);

  player('a menu takes its place; paused, it returns after', (t) async {
    await press(t, PadButton.a);
    expect(mpv.up, _main);
    await press(t, PadButton.x);
    expect(mpv.up, isEmpty);
    expect(mpv.log, contains('uosc audio'));
    mpv.menuOpen = false;
    await press(t, PadButton.b);
    expect(mpv.up, _main);
  }, play: noIntro);

  player('Skip Intro: the box by itself, the A button when the screen is up', (t) async {
    expect(mpv.up, {skipIntroOverlayId});
    await press(t, PadButton.up);
    expect(mpv.up, _main);
    expect(painted['hints']!.skip, isTrue);
    await press(t, PadButton.a);
    expect(mpv.log, contains('seek 130.0'));
    expect(mpv.paused, isFalse);
    mpv.at = 131;
    await settle(t, 7000);
    expect(mpv.up, isEmpty);
  });

  player('an older server: the title and the timeline, without the cast', (t) async {
    await press(t, PadButton.up);
    expect(mpv.up, _main);
    expect(painted['cast']!.cast, 0);
  }, play: noIntro, oldServer: true);

  player('pressing through quickly ends where the last press said', (t) async {
    for (final b in [PadButton.up, PadButton.up, PadButton.b, PadButton.up, PadButton.up]) {
      PadDispatch.dispatch(b);
      await t.pump(const Duration(milliseconds: 20));
    }
    await settle(t);
    expect(mpv.up, _panel);
    PadDispatch.dispatch(PadButton.b);
    await settle(t);
    expect(mpv.up, isEmpty);
  }, play: noIntro);

  // Meadows + Samberg talk at 100 s (Samberg is off camera at 104); Crews at 500.
  const scan = {
    '3': {'seen': [[90, 110]], 'near': <List<int>>[]},
    '4': {'seen': [[90, 103], [107, 110]], 'near': [[103, 107]]},
    '5': {'seen': [[495, 505]], 'near': <List<int>>[]},
  };

  player('whoever is on screen leads the row; others after', (t) async {
    await press(t, PadButton.up);
    expect(painted['cast']!.now, [3, 4]);
    expect(painted['cast']!.first, 'Tim Meadows');
    // the film plays on into another shot: the row holds still while it's up
    mpv.at = 101;
    await settle(t);
    expect(painted['cast']!.now, [3, 4]);
  }, play: noIntro, scan: scan);

  player('nobody known on screen: the usual row', (t) async {
    mpv.at = 300;
    await settle(t);
    await press(t, PadButton.up);
    expect(painted['cast']!.now, isEmpty);
    expect(painted['cast']!.first, 'Lou Diamond Phillips');
  }, play: noIntro, scan: scan);

  player('a jump looks again; so does the next time it comes up', (t) async {
    await press(t, PadButton.up);
    mpv.at = 500;
    await settle(t);
    expect(painted['cast']!.now, [5]);
    await settle(t, 7000);
    expect(mpv.up, isEmpty);
    mpv.at = 100;
    await settle(t);
    await press(t, PadButton.a);
    expect(painted['cast']!.now, [3, 4]);
  }, play: noIntro, scan: scan);

  player('the panel starts with them, and keeps its order while open', (t) async {
    await press(t, PadButton.up);
    await press(t, PadButton.up);
    expect(painted['panel']!.first, 'Tim Meadows');
    await press(t, PadButton.down);
    mpv.at = 500;
    await settle(t);
    await press(t, PadButton.down);
    expect((painted['panel']!.first, painted['panel']!.focus), ('Tim Meadows', 2));
  }, play: noIntro, scan: scan);

  test('seen before nearly seen', () {
    final i = PlayerInfo.fromJson({..._info, 'on_screen': {
      '1': {'seen': [[0, 5]], 'near': [[5, 9]]},
      '2': {'seen': [[5, 9]]},
    }});
    expect(i.onScreenAt(6), [2, 1]);
    expect(i.onScreenAt(9), isEmpty);
    expect(PlayerInfo.fromJson(_info).onScreenAt(6), isEmpty);
  });

  test('times', () {
    expect(uiTime(288), '4:48');
    expect(uiTime(4023.9), '1:07:03');
    expect(uiTime(double.nan), '0:00');
    expect(uiClock(DateTime(2026, 1, 1, 0, 5)), '12:05 AM');
    expect(uiClock(DateTime(2026, 1, 1, 13, 20)), '1:20 PM');
  });

  // Not a check: paints the real thing with Windows' own font, for looking at
  // and for playing over a film in the real mpv.
  testWidgets('writes the screens out', (t) async {
    final dir = Platform.environment['NC_UI_DUMP'];
    if (dir == null) return;
    await t.runAsync(() async {
      final font = FontLoader('Segoe UI');
      for (final f in ['segoeui', 'seguisb', 'segoeuib']) {
        font.addFont(File('C:/Windows/Fonts/$f.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
      }
      await font.load();
      final j = jsonDecode(File('$dir/info.json').readAsStringSync()) as Map<String, dynamic>;
      final people = PlayerPeople.fromJson(
          jsonDecode(File('$dir/people.json').readAsStringSync()) as Map<String, dynamic>);
      PlayerUi.debugImage = (p) async {
        final bytes = p is AssetImage
            ? File(p.assetName).readAsBytesSync()
            : p is NetworkImage && File('$dir/img/${p.url.split('/').last}').existsSync()
                ? File('$dir/img/${p.url.split('/').last}').readAsBytesSync()
                : null;
        if (bytes == null) return null;
        final codec = await ui.instantiateImageCodec(bytes);
        return (await codec.getNextFrame()).image;
      };
      final log = <List<Object?>>[];
      final p = PlayerUi(
        command: log.add,
        getProp: (n) async => n == 'chapter-list'
            ? [for (final s in [0, 310.35, 733.69, 1059.14, 1261.6]) {'time': s}]
            : n == 'osd-width' ? 3840 : 2160,
        store: (n, b) async {
          final path = '$dir/out/${log.length}_$n.bgra';
          await File(path).writeAsBytes(b);
          return path;
        },
        loadPeople: () async => people,
      );
      Future<void> shot(String name) async {
        await Future<void>.delayed(const Duration(milliseconds: 2500));
        File('$dir/out/$name.json').writeAsStringSync(jsonEncode(log));
      }

      void tick() => p.tick(position: 288, duration: 1293, paused: false);
      p.setInfo(PlayerInfo.fromJson(j));
      tick();
      await Future<void>.delayed(const Duration(seconds: 2));
      p.show();
      tick();
      await shot('main');
      p.openPanel();
      await shot('panel');
      for (var i = 0; i < 6; i++) {
        p.panelPad(PadButton.down);
      }
      await shot('panel-down');
      p.panelPad(PadButton.rb);
      await shot('facts');
      p.panelPad(PadButton.rb);
      await shot('about');
      p.dispose();
      PlayerUi.debugImage = null;
    });
  });
}
