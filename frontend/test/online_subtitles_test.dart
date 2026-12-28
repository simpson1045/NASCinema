import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/screens/big_picture/bp_subtitle_search.dart';
import 'package:nascinema/screens/player/player_view_native.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/gamepad/pad_dispatch.dart';
import 'package:nascinema/services/mpv/mpv_controller.dart';
import 'package:nascinema/services/mpv/subtitle_timing_box.dart';
import 'package:nascinema/services/release_name.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Y in the player: the subtitle list with "Search online" (Matt, 2026-12-28:
/// you notice bad subtitles while WATCHING, not on the show's page). The search
/// is the same full screen the show page opens; the movie waits, hidden.
///
/// The screens are real; mpv is a stand-in that records what it's told.
class FakeMpv implements MpvController {
  final log = <String>[]; // what mpv was told, in order
  Map<String, dynamic>? menu; // the menu over the video
  List<Map<String, dynamic>> tracks = [];

  @override
  bool paused = false;
  @override
  bool menuOpen = false;
  @override
  bool get running => true;
  @override
  double get position => 100;
  @override
  double get duration => 1300;

  @override
  Future<dynamic> getProperty(String name) async =>
      name == 'track-list' ? jsonDecode(jsonEncode(tracks)) : null;
  @override
  void setProperty(String name, Object? value) {
    if (name == 'pause') paused = value == true;
  }

  @override
  void command(List<Object?> args) {
    log.add(args.join(' '));
    if (args[0] == 'osd-overlay' && args[1] == subtitleTimingOverlayId) {
      strip = args[2] == 'none' ? null : '${args[3]}';
    }
    if (args[0] == 'set' && args[1] == 'sid') {
      for (final t in tracks.where((t) => t['type'] == 'sub')) {
        t['selected'] = '${t['id']}' == args[2];
      }
    }
  }

  String? strip; // the timing strip, while it's up
  @override
  void addSubtitle(String url, String title, {String lang = 'und', bool select = false}) =>
      log.add('sub-add $url select=$select');
  double delay = 0;
  @override
  void setSubDelay(double seconds) => delay = seconds;
  @override
  void showText(String text, {int ms = 2000}) => log.add('text: $text');
  @override
  void openMenu(Map<String, Object?> m) {
    menu = jsonDecode(jsonEncode(m)) as Map<String, dynamic>;
    menuOpen = true;
  }

  List<String> get titles => [
        for (final i in (menu?['items'] as List? ?? const []))
          '${(i as Map)['title'] ?? ''}'
      ];

  /// A on the item with this title: uosc runs its command and closes.
  void choose(String title) {
    playerPad(PadButton.a); // the real press, so the pad lets go of the menu
    final item = (menu!['items'] as List).firstWhere((i) => i['title'] == title) as Map;
    menu = null;
    menuOpen = false;
    debugPlayerMessage([...item['value'] as List].skip(1).map((e) => '$e').toList());
  }

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  const bluray = '1080p BluRay-BTN'; // as the row shows it
  late FakeMpv mpv;
  late List<String> asked;
  late List<(int, String)> remembered;
  late Future<http.Response> Function() onSearch;
  late Future<http.Response> Function() onDownload;

  http.Response json(Object o, [int code = 200]) => http.Response(jsonEncode(o), code);
  http.Response found() => json({
        'results': [
          {'os_file_id': 55, 'language': 'en', 'release': 'Show.S01E01.1080p.BluRay-BTN', 'tags': ['Blu-ray/WEB', 'SDH'], 'best': true},
          {'os_file_id': 66, 'language': 'en', 'release': 'Show.S01E01.HDTV.x264', 'tags': ['TV recording']},
        ]
      });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> withPlayer(WidgetTester t, Future<void> Function() body) async {
    SharedPreferences.setMockInitialValues({});
    mpv = FakeMpv()
      ..tracks = [
        {'id': 1, 'type': 'video', 'selected': true},
        {'id': 1, 'type': 'sub', 'title': 'English (SDH)', 'lang': 'eng', 'selected': true},
      ];
    asked = [];
    remembered = [];
    onSearch = () async => found();
    onDownload = () async => json({'id': 'en-55', 'lang': 'en', 'label': 'EN', 'release': 'x', 'url': '/api/subtitles/9/file/en-55.vtt'});
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
        create: (_) => CastController(),
        child: MaterialApp(
            home: PlayerScreen(
          fileId: 9,
          baseUrl: 'http://test',
          title: 'Show · S1 · E1',
          onSubtitleDownloaded: (f, s) => remembered.add((f, s)),
        )),
      ));
      await settle(t);
      debugSetPlayer(mpv);
      await body();
      debugSetPlayer(null);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    }, () => MockClient((r) {
          asked.add('${r.method} ${r.url.path}');
          if (r.url.path.endsWith('/search')) return onSearch();
          if (r.url.path.endsWith('/download')) return onDownload();
          return Future.value(http.Response('{}', 404));
        }));
  }

  Future<void> search(WidgetTester t) async {
    expect(playerPad(PadButton.y), isTrue);
    await settle(t);
    mpv.choose('Search online...');
    await settle(t);
    expect(find.byType(BpSubtitleSearch), findsOneWidget);
    expect(debugVideoHidden, isTrue, reason: 'or the list is behind the movie');
    expect(mpv.paused, isTrue);
  }

  Future<void> press(WidgetTester t, PadButton b) async {
    PadDispatch.dispatch(b);
    await settle(t);
  }

  void backToTheMovie({bool playing = true}) {
    expect(find.byType(BpSubtitleSearch), findsNothing);
    expect(debugVideoHidden, isFalse);
    expect(mpv.paused, !playing);
  }

  testWidgets('Y lists the subtitles, with the search at the end', (t) async {
    await withPlayer(t, () async {
      expect(playerPad(PadButton.y), isTrue);
      await settle(t);
      expect(mpv.titles, ['Off', 'English (SDH)', 'Adjust timing...', 'Search online...']);
      expect(mpv.menu!['items'][1]['active'], isTrue);
      expect(mpv.paused, isFalse, reason: 'just looking never pauses');
      mpv.choose('Off');
      expect(mpv.log, contains('set sid no'));
    });
  }, skip: !Platform.isWindows);

  testWidgets('the full search screen; choosing one turns it on and plays on', (t) async {
    await withPlayer(t, () async {
      await search(t);
      expect(asked, contains('GET /api/subtitles/9/search'));
      expect(find.text(bluray), findsOneWidget);
      expect(find.text('HDTV x264'), findsOneWidget);
      expect(find.text('BEST MATCH'), findsOneWidget);
      await press(t, PadButton.a);
      expect(asked, contains('POST /api/subtitles/9/download'));
      expect(mpv.log, contains('sub-add http://test/api/subtitles/9/file/en-55.vtt select=true'));
      expect(remembered, [(9, 'en-55')]);
      backToTheMovie();
    });
  }, skip: !Platform.isWindows);

  testWidgets('choosing the same one again does not download it twice', (t) async {
    await withPlayer(t, () async {
      await search(t);
      await press(t, PadButton.a);
      mpv.tracks.add({
        'id': 2, 'type': 'sub', 'title': 'Downloaded: x', 'lang': 'en',
        'external-filename': 'http://test/api/subtitles/9/file/en-55.vtt',
      });
      await search(t);
      expect(find.text('DOWNLOADED'), findsOneWidget);
      await press(t, PadButton.a);
      expect(asked.where((a) => a.contains('download')).length, 1);
      expect(mpv.log, contains('set sid 2'));
      backToTheMovie();
    });
  }, skip: !Platform.isWindows);

  testWidgets('B goes back to the movie, also while still searching', (t) async {
    await withPlayer(t, () async {
      final slow = Completer<http.Response>();
      onSearch = () => slow.future;
      await search(t);
      await press(t, PadButton.b);
      backToTheMovie();
      slow.complete(found());
      await settle(t);
      backToTheMovie();
      expect(mpv.log.where((l) => l.startsWith('sub-add')), isEmpty);
      expect(remembered, isEmpty);
    });
  }, skip: !Platform.isWindows);

  testWidgets('a movie that was already paused stays paused', (t) async {
    await withPlayer(t, () async {
      mpv.paused = true;
      await search(t);
      await press(t, PadButton.a);
      backToTheMovie(playing: false);
    });
  }, skip: !Platform.isWindows);

  testWidgets('a failed download stays on the list to try another', (t) async {
    await withPlayer(t, () async {
      onDownload = () async => json({}, 502);
      await search(t);
      await press(t, PadButton.a);
      expect(find.byType(BpSubtitleSearch), findsOneWidget);
      await press(t, PadButton.b);
      expect(mpv.log.where((l) => l.startsWith('sub-add')), isEmpty);
      backToTheMovie();
    });
  }, skip: !Platform.isWindows);

  Future<void> timing(WidgetTester t) async {
    expect(playerPad(PadButton.y), isTrue);
    await settle(t);
    mpv.choose('Adjust timing...');
    await settle(t);
    expect(mpv.strip, isNotNull);
  }

  testWidgets('timing: nudge while it plays, A keeps it and saves it', (t) async {
    await withPlayer(t, () async {
      await timing(t);
      expect(mpv.strip, contains('as made'));
      expect(mpv.paused, isFalse, reason: 'the voices are what you match to');
      await press(t, PadButton.rb);
      await press(t, PadButton.right);
      expect(mpv.delay, 0.6);
      expect(mpv.strip, contains('0.6 s later'));
      await press(t, PadButton.a);
      expect(mpv.strip, isNull);
      expect(mpv.delay, 0.6);
      expect(asked, contains('PUT /api/subtitles/9/offset'));
      // and the menu says so
      expect(playerPad(PadButton.y), isTrue);
      await settle(t);
      expect(mpv.menu!['items'][2]['hint'], '0.6 s later');
    });
  }, skip: !Platform.isWindows);

  testWidgets('timing: B puts it back the way it was', (t) async {
    await withPlayer(t, () async {
      await timing(t);
      await press(t, PadButton.left);
      await press(t, PadButton.a);
      await timing(t);
      await press(t, PadButton.lb);
      expect(mpv.delay, -0.6);
      expect(mpv.strip, contains('0.6 s sooner'));
      await press(t, PadButton.b);
      expect(mpv.delay, -0.1);
      expect(mpv.strip, isNull);
      expect(find.byType(PlayerScreen), findsOneWidget, reason: "B didn't leave the movie");
    });
  }, skip: !Platform.isWindows);

  testWidgets('timing: left alone, the strip goes away and keeps the change', (t) async {
    await withPlayer(t, () async {
      await timing(t);
      await press(t, PadButton.right);
      await t.pump(const Duration(seconds: 26));
      expect(mpv.strip, isNull);
      expect(mpv.delay, 0.1);
    });
  }, skip: !Platform.isWindows);

  testWidgets('timing belongs to one subtitle, not to the movie', (t) async {
    await withPlayer(t, () async {
      mpv.tracks.add({
        'id': 2, 'type': 'sub', 'title': 'Downloaded: x', 'lang': 'en', 'selected': false,
        'external-filename': 'http://test/api/subtitles/9/file/en-55.vtt',
      });
      await timing(t);
      await press(t, PadButton.rb); // the file's own track: 0.5 later
      await press(t, PadButton.a);
      Future<void> pick(String title) async {
        expect(playerPad(PadButton.y), isTrue);
        await settle(t);
        mpv.choose(title);
        await settle(t);
      }

      await pick('x');
      expect(mpv.delay, 0, reason: 'the download has its own timing');
      await pick('English (SDH)');
      expect(mpv.delay, 0.5);
      await pick('Off');
      expect(playerPad(PadButton.y), isTrue);
      await settle(t);
      expect(mpv.titles, isNot(contains('Adjust timing...')));
      mpv.choose('English (SDH)');
      expect(mpv.delay, 0.5);
    });
  }, skip: !Platform.isWindows);

  test('delay labels', () {
    expect(subtitleDelayLabel(0), 'as made');
    expect(subtitleDelayLabel(-0.04), 'as made');
    expect(subtitleDelayLabel(0.1), '0.1 s later');
    expect(subtitleDelayLabel(-1.2), '1.2 s sooner');
  });

  test('writes the strip out for the real mpv check', () {
    final dir = Platform.environment['NC_MENU_DUMP'];
    if (dir != null) File('$dir/strip.ass').writeAsStringSync(subtitleTimingAss(0.6));
  });

  test('release names: only the part that tells them apart', () {
    // The ten real results for Brooklyn Nine-Nine S4E22 (2026-12-28).
    const real = {
      'Brooklyn.Nine.Nine.S04E22.Crime-punishment.1080p.BluRay.DDP5.1.H.264-BTN': '1080p BluRay DDP5.1 H.264-BTN',
      'Brooklyn.Nine-Nine.S04E22.Crime.and.Punishment.720p.WEB.x264-[MULVAcoded]': '720p WEB x264-MULVAcoded',
      'Brooklyn Nine-Nine - S04E22 - Crime and Punishment [WEBDL-720p][AC3 5.1][h264]-Scrambled-GoApe.mkv': 'WEBDL-720p AC3 5.1 h264-Scrambled-GoApe',
      'Brooklyn.Nine-Nine.S04E22.HDTV.x264-KILLERS': 'HDTV x264-KILLERS',
      'brooklyn.nine.nine.s04e22.720p.web.dl.hevc.x265.rmteam': '720p web dl hevc x265 rmteam',
      'Brooklyn Nine-Nine S04E22 Crime Punishment': 'Crime Punishment',
      'Brooklyn.Nine-Nine.S04E22.Crime.Punishment.DVD.HI.en.UNVSL': 'DVD HI en UNVSL',
      // and films / odd ones
      'Die.Hard.1988.2160p.UHD.BluRay.x265-GRP': '2160p UHD BluRay x265-GRP',
      'Elf (2003)': 'Elf (2003)',
      'Mythbusters S01E01': 'Mythbusters S01E01',
      'Some Upload': 'Some Upload',
      '': 'Untitled release',
    };
    real.forEach((from, to) => expect(releaseName(from), to));
  });
}
