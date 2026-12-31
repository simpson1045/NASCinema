import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/models/show.dart';
import 'package:nascinema/screens/big_picture/bp_show_screen.dart';
import 'package:nascinema/screens/big_picture/bp_track_picker.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/gamepad/pad_dispatch.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Online subtitles for TV episodes: X on an episode opens the same picker
/// movies have, and what's downloaded there belongs to that episode.
void main() {
  Map<String, dynamic> ep(int n, {List<Map<String, dynamic>> subs = const []}) => {
        'id': n,
        'season_number': 1,
        'episode_number': n,
        'title': 'Episode $n',
        'files': [
          {
            'id': 100 + n,
            'filename': 'e$n.mkv',
            'audio_tracks': [
              {'id': 1, 'title': 'DTS 5.1', 'language': 'eng', 'default': true}
            ],
            'subtitle_tracks': subs,
          }
        ],
      };
  const english = {'id': 2, 'title': 'English', 'language': 'eng'};

  late List<String> asked;
  late Map<int, List<Map<String, dynamic>>> onServer; // file id -> subtitles

  Future<http.Response> server(http.Request r) async {
    final path = r.url.path;
    asked.add('${r.method} $path');
    http.Response json(Object o) => http.Response(jsonEncode(o), 200,
        headers: {'content-type': 'application/json; charset=utf-8'});
    final sub = RegExp(r'^/api/subtitles/(\d+)(/\w+)?$').firstMatch(path);
    if (path == '/api/shows/7') {
      return json({
        'id': 7,
        'title': 'Test Show',
        'seasons': [
          {'season_number': 1, 'name': 'Season 1', 'episode_count': 3}
        ],
        'episodes': [ep(1), ep(2), ep(3, subs: [english])],
      });
    }
    if (sub != null) {
      final id = int.parse(sub.group(1)!);
      switch (sub.group(2)) {
        case '/search':
          return json({
            'results': [
              {'os_file_id': 55, 'language': 'en', 'release': 'Show.S01E01.BluRay', 'downloads': 9, 'tags': ['Blu-ray/WEB', 'SDH'], 'best': true},
            ],
          });
        case '/download':
          final e = {'id': 'en-55', 'lang': 'en', 'label': 'EN', 'release': 'Show.S01E01.BluRay', 'url': '/api/subtitles/$id/file/en-55.vtt'};
          onServer.putIfAbsent(id, () => []).add(e);
          return json(e);
        default:
          return json({'file_id': id, 'subtitles': onServer[id] ?? [], 'offset': 0});
      }
    }
    return http.Response('{}', 404);
  }

  Future<void> withShow(WidgetTester t, Future<void> Function() body,
      {Map<String, Object> prefs = const {}}) async {
    asked = [];
    onServer = {};
    SharedPreferences.setMockInitialValues(prefs);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
          create: (_) => CastController(),
          child: MaterialApp(
              home: BpShowScreen(baseUrl: 'http://test', show: Show(id: 7, title: 'Test Show')))));
      await t.pumpAndSettle();
      await body();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 60));
    }, () => MockClient(server));
  }

  Future<void> press(WidgetTester t, PadButton b) async {
    PadDispatch.dispatch(b);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> downloadForEpisode1(WidgetTester t) async {
    await press(t, PadButton.down); // the episodes
    await press(t, PadButton.x);
    expect(find.byType(BpTrackPicker), findsOneWidget);
    await press(t, PadButton.right); // audio -> subtitles
    await press(t, PadButton.down); // Off -> Search online
    await press(t, PadButton.a);
    expect(find.text('BluRay'), findsOneWidget);
    await press(t, PadButton.a); // download: closes back to the show page
    expect(find.byType(BpTrackPicker), findsNothing);
  }

  PlayerScreen player(WidgetTester t) => t.widget(find.byType(PlayerScreen));

  testWidgets('X, search online, download: it plays with that episode',
      (t) async {
    await withShow(t, () async {
      await downloadForEpisode1(t);
      expect(asked, contains('GET /api/subtitles/101/search'));
      expect(asked, contains('POST /api/subtitles/101/download'));
      await press(t, PadButton.a);
      expect(player(t).externalSubtitle, 'en-55');
      expect(player(t).subtitleTrack, 0);
    });
  });

  testWidgets('it belongs to that episode only', (t) async {
    await withShow(t, () async {
      await downloadForEpisode1(t);
      await press(t, PadButton.right);
      await press(t, PadButton.a);
      expect(player(t).fileId, 102);
      expect(player(t).externalSubtitle, isNull);
    });
  });

  testWidgets('an episode that starts by itself brings its own download',
      (t) async {
    await withShow(t, () async {
      await press(t, PadButton.down);
      await press(t, PadButton.a); // episode 1, nothing picked
      final next = await player(t).upNext!();
      expect(next!.fileId, 102);
      expect(next.externalSubtitle, 'en-77');
      expect(next.subtitleTrack, 0);
    }, prefs: {
      'flutter.bp_pick_e2':
          jsonEncode({'file': 102, 'audio': 1, 'subtitle': 0, 'external': 'en-77'}),
    });
  });

  testWidgets('embedded subtitles still carry over untouched', (t) async {
    await withShow(t, () async {
      await press(t, PadButton.down);
      await press(t, PadButton.right);
      await press(t, PadButton.a); // episode 2 -> 3, no picks anywhere
      final next = await player(t).upNext!();
      expect(next!.fileId, 103);
      expect(next.subtitleTrack, isNull);
      expect(next.externalSubtitle, isNull);
    }, prefs: {'flutter.bp_subs_habit_on': true});
  });

  testWidgets('after a downloaded one, the next episode gets its embedded one',
      (t) async {
    await withShow(t, () async {
      await press(t, PadButton.down);
      await press(t, PadButton.right);
      await press(t, PadButton.a);
      final next = await player(t).upNext!();
      expect(next!.fileId, 103);
      expect(next.subtitleTrack, 2);
    }, prefs: {
      'flutter.bp_subs_habit_on': true,
      'flutter.bp_pick_e2':
          jsonEncode({'file': 102, 'audio': 1, 'subtitle': 0, 'external': 'en-77'}),
    });
  });

  testWidgets('"Still watching?" going back: the show counts on from there', (t) async {
    await withShow(t, () async {
      await press(t, PadButton.down);
      await press(t, PadButton.a); // episode 1
      final p = player(t);
      final second = await p.upNext!();
      second!.onStart!();
      expect((await p.upNext!())!.fileId, 103);
      p.onBackTo!(101);
      expect((await p.upNext!())!.fileId, 102);
    });
  });

  testWidgets('turning it off sticks', (t) async {
    await withShow(t, () async {
      await downloadForEpisode1(t);
      await press(t, PadButton.x);
      await press(t, PadButton.right);
      expect(find.text('BluRay'), findsOneWidget); // named in the menu
      await press(t, PadButton.up); // the download -> Off
      await press(t, PadButton.a);
      await press(t, PadButton.a);
      expect(player(t).externalSubtitle, '', reason: "'' = don't bring it back");
      expect(player(t).subtitleTrack, 0);
    });
  });

  testWidgets('just looking changes nothing', (t) async {
    await withShow(t, () async {
      onServer[101] = [
        {'id': 'en-matched', 'lang': 'en', 'label': 'EN', 'url': '/x.vtt'}
      ];
      await press(t, PadButton.down);
      await press(t, PadButton.x);
      expect(find.textContaining('Subtitles: downloaded'), findsOneWidget);
      await press(t, PadButton.b);
      await press(t, PadButton.a);
      expect(player(t).externalSubtitle, isNull); // the player still picks it
    });
  });
}
