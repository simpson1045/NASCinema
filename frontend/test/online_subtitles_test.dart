import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/screens/player/player_view_native.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/gamepad/pad_button.dart';
import 'package:nascinema/services/mpv/mpv_controller.dart';
import 'package:nascinema/services/mpv/subtitle_menu.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Y in the player: the subtitle list with "Search online" (Matt, 2026-12-28:
/// you notice bad subtitles while WATCHING, not on the show's page).
///
/// The player screen is real; mpv is a stand-in that records what it's told.
class FakeMpv implements MpvController {
  final log = <String>[]; // what mpv was told, in order
  Map<String, dynamic>? menu; // the menu on screen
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
      name == 'track-list' ? tracks : null;
  @override
  void setProperty(String name, Object? value) {
    if (name == 'pause') paused = value == true;
    log.add('$name=$value');
  }

  @override
  void command(List<Object?> args) => log.add(args.join(' '));
  @override
  void addSubtitle(String url, String title, {String lang = 'und', bool select = false}) =>
      log.add('sub-add $url select=$select');
  @override
  void showText(String text, {int ms = 2000}) => log.add('text: $text');
  @override
  void openMenu(Map<String, Object?> m) {
    menu = jsonDecode(jsonEncode(m)) as Map<String, dynamic>;
    menuOpen = true;
  }

  @override
  void updateMenu(Map<String, Object?> m) {
    if (menu?['type'] == m['type']) openMenu(m); // uosc ignores it otherwise
  }

  List<String> get titles => [
        for (final i in (menu?['items'] as List? ?? const []))
          '${(i as Map)['title'] ?? ''}'
      ];

  /// A on the item with this title: uosc runs its command, then closes the
  /// menu (telling us, when the menu asked for that) unless it's keep_open.
  void choose(String title) {
    final was = menu!;
    playerPad(PadButton.a); // the real press, so the pad lets go of the menu
    final item = (was['items'] as List).firstWhere((i) => i['title'] == title) as Map;
    debugPlayerMessage([...item['value'] as List].skip(1).map((e) => '$e').toList());
    if (item['keep_open'] != true) _closed(was);
  }

  /// B.
  void back() {
    playerPad(PadButton.b);
    _closed(menu!);
  }

  void _closed(Map<String, dynamic> closed) {
    menu = null;
    menuOpen = false;
    final on = closed['on_close'] as List?;
    if (on != null) debugPlayerMessage(on.skip(1).map((e) => '$e').toList());
  }

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  const release = 'Show.S01E01.1080p.BluRay-BTN';
  const short = '1080p.BluRay-BTN';
  late FakeMpv mpv;
  late List<String> asked;
  late List<(int, String)> remembered;
  late Future<http.Response> Function() onSearch;
  late Future<http.Response> Function() onDownload;

  http.Response json(Object o, [int code = 200]) => http.Response(jsonEncode(o), code);
  http.Response found() => json({
        'results': [
          {'os_file_id': 55, 'language': 'en', 'release': release, 'tags': ['Blu-ray/WEB', 'SDH'], 'best': true},
          {'os_file_id': 66, 'language': 'en', 'release': 'Show.S01E01.HDTV', 'tags': ['TV recording']},
        ]
      });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 50));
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
    onDownload = () async =>
        json({'id': 'en-55', 'lang': 'en', 'label': 'EN', 'release': release, 'url': '/api/subtitles/9/file/en-55.vtt'});
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
        create: (_) => CastController(),
        child: MaterialApp(
            home: PlayerScreen(
          fileId: 9,
          baseUrl: 'http://test',
          title: 'Show',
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
  }

  testWidgets('Y lists the subtitles, with the search at the end', (t) async {
    await withPlayer(t, () async {
      expect(playerPad(PadButton.y), isTrue);
      await settle(t);
      expect(mpv.titles, ['Off', 'English (SDH)', 'Search online...']);
      expect(mpv.menu!['items'][1]['active'], isTrue);
      expect(mpv.paused, isFalse, reason: 'just looking never pauses');
      mpv.choose('Off');
      expect(mpv.log, contains('set sid no'));
    });
  }, skip: !Platform.isWindows);

  testWidgets('search pauses; choosing one turns it on and plays on', (t) async {
    await withPlayer(t, () async {
      await search(t);
      expect(asked, contains('GET /api/subtitles/9/search'));
      expect(mpv.paused, isTrue);
      expect(mpv.titles, [short, 'HDTV']);
      expect(mpv.menu!['items'][0]['hint'], 'Best match · Blu-ray/WEB · SDH');
      mpv.choose(short);
      expect(mpv.paused, isTrue, reason: 'not until the subtitle is here');
      await settle(t);
      expect(asked, contains('POST /api/subtitles/9/download'));
      expect(mpv.log, contains('sub-add http://test/api/subtitles/9/file/en-55.vtt select=true'));
      expect(mpv.paused, isFalse);
      expect(remembered, [(9, 'en-55')]);
    });
  }, skip: !Platform.isWindows);

  testWidgets('choosing the same one again does not download it twice', (t) async {
    await withPlayer(t, () async {
      await search(t);
      mpv.choose(short);
      await settle(t);
      mpv.tracks.add({
        'id': 2, 'type': 'sub', 'title': 'Downloaded: $release', 'lang': 'en',
        'external-filename': 'http://test/api/subtitles/9/file/en-55.vtt',
      });
      await search(t);
      expect(mpv.menu!['items'][0]['active'], isTrue);
      mpv.choose(short);
      await settle(t);
      expect(asked.where((a) => a.contains('download')).length, 1);
      expect(mpv.log, contains('set sid 2'));
      expect(mpv.paused, isFalse);
    });
  }, skip: !Platform.isWindows);

  testWidgets('B while it is still searching: the movie goes on, no menu pops up', (t) async {
    await withPlayer(t, () async {
      final slow = Completer<http.Response>();
      onSearch = () => slow.future;
      await search(t);
      expect(mpv.titles.first, 'Searching OpenSubtitles...');
      expect(mpv.paused, isTrue);
      mpv.back();
      expect(mpv.paused, isFalse);
      slow.complete(found());
      await settle(t);
      expect(mpv.menu, isNull);
      expect(mpv.paused, isFalse);
    });
  }, skip: !Platform.isWindows);

  testWidgets('a movie that was already paused stays paused', (t) async {
    await withPlayer(t, () async {
      mpv.paused = true;
      await search(t);
      mpv.choose(short);
      await settle(t);
      expect(mpv.paused, isTrue);
    });
  }, skip: !Platform.isWindows);

  testWidgets('a failed download says so, and the movie goes on', (t) async {
    await withPlayer(t, () async {
      onDownload = () async => json({}, 502);
      await search(t);
      mpv.choose(short);
      await settle(t);
      expect(mpv.log.any((l) => l.contains("didn't download")), isTrue);
      expect(mpv.log.any((l) => l.startsWith('sub-add')), isFalse);
      expect(mpv.paused, isFalse);
      expect(remembered, isEmpty);
    });
  }, skip: !Platform.isWindows);

  testWidgets('no connection / nothing found: a message, and B plays on', (t) async {
    await withPlayer(t, () async {
      onSearch = () async => json({}, 500);
      await search(t);
      expect(mpv.titles.single, contains("Couldn't reach OpenSubtitles"));
      mpv.back();
      expect(mpv.paused, isFalse);
      onSearch = () async => json({'results': []});
      await search(t);
      expect(mpv.titles.single, contains('No subtitles found'));
      mpv.back();
      expect(mpv.paused, isFalse);
    });
  }, skip: !Platform.isWindows);

  test('release names lose the part every row shares', () {
    expect(shortRelease('Brooklyn.Nine.Nine.S04E22.Crime.1080p.BluRay-BTN'), 'Crime.1080p.BluRay-BTN');
    expect(shortRelease('MythBusters S07E01-E02 HDTV'), 'HDTV');
    expect(shortRelease('Die.Hard.1988.2160p.UHD.BluRay'), '2160p.UHD.BluRay');
    expect(shortRelease('Elf (2003) [1080p]'), '[1080p]');
    expect(shortRelease('Mythbusters S01E01'), 'Mythbusters S01E01');
    expect(shortRelease('Some Upload'), 'Some Upload');
    expect(shortRelease(''), 'Untitled release');
  });

  test('writes the menus out for the real mpv + uosc check', () {
    final dir = Platform.environment['NC_MENU_DUMP'];
    if (dir == null) return;
    File('$dir/tracks.json').writeAsStringSync(jsonEncode(subtitleMenu(const [
      {'id': 1, 'type': 'sub', 'title': 'English (SDH)', 'lang': 'eng', 'selected': true},
      {'id': 2, 'type': 'sub', 'title': 'English', 'lang': 'eng'},
    ])));
    File('$dir/loading.json').writeAsStringSync(jsonEncode(subtitleSearchMenu()));
    File('$dir/results.json').writeAsStringSync(jsonEncode(subtitleSearchMenu(results: [
      for (var i = 0; i < 13; i++)
        {'os_file_id': i, 'language': 'en', 'release': 'Brooklyn.Nine.Nine.S04E22.1080p.BluRay.DDP5.1.H.264-BTN.$i', 'tags': ['Blu-ray/WEB', 'Trusted', 'SDH'], 'best': i == 0},
    ])));
  });
}
