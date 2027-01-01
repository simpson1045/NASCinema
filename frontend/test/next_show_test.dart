import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nascinema/models/show.dart';
import 'package:nascinema/screens/big_picture/bp_show_screen.dart';
import 'package:nascinema/screens/big_picture/bp_still_watching.dart';
import 'package:nascinema/screens/player_screen.dart';
import 'package:nascinema/services/cast_controller.dart';
import 'package:nascinema/services/gamepad/pad_dispatch.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// After the last episode of a show, one like it comes on (Matt, 2027-01-01).
void main() {
  Map<String, dynamic> ep(int show, int n) => {
        'id': show * 10 + n,
        'season_number': 1,
        'episode_number': n,
        'title': 'Name $n',
        'files': [
          {'id': show * 100 + n, 'filename': 'e$n.mkv', 'audio_tracks': <Object>[], 'subtitle_tracks': <Object>[]}
        ],
      };
  Map<String, dynamic> show(int id, String title, int next) => {
        'id': id,
        'title': title,
        'logo': 'http://logo/$id.png',
        'seasons': [
          {'season_number': 1, 'name': 'Season 1', 'episode_count': 3}
        ],
        'episodes': [for (var n = 1; n <= 3; n++) ep(id, n)],
        'next_up': ep(id, next),
      };

  late List<String> asked;

  Future<void> withShow(WidgetTester t, Future<void> Function(PlayerScreen p) body) async {
    asked = [];
    SharedPreferences.setMockInitialValues({});
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<CastController>(
          create: (_) => CastController(),
          child: MaterialApp(home: BpShowScreen(baseUrl: 'http://test', show: Show(id: 7, title: 'Seven')))));
      await t.pumpAndSettle();
      PadDispatch.dispatch(PadButton.a); // plays the last one
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      await body(t.widget(find.byType(PlayerScreen)));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 60));
    }, () => MockClient((r) async {
          final path = r.url.path;
          asked.add('$path${r.url.query.isEmpty ? '' : '?${Uri.decodeComponent(r.url.query)}'}');
          http.Response json(Object o) => http.Response(jsonEncode(o), 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
          return switch (path) {
            '/api/shows/7' => json(show(7, 'Seven', 3)),
            '/api/shows/8' => json(show(8, 'Eight', 2)),
            '/api/shows/7/up-next' => json({
                'show': {'id': 8, 'title': 'Eight'},
                'reason': 'Because you watched Seven',
              }),
            '/api/shows/8/up-next' => json({'show': null, 'reason': null}),
            _ => http.Response('{}', 404),
          };
        }));
  }

  testWidgets('the last episode: a similar show comes on, where it was left', (t) async {
    await withShow(t, (p) async {
      expect(p.fileId, 703);
      final a = (await p.upNext!())!;
      expect((a.fileId, a.title, a.heading), (802, 'Eight · S1 · E2 · Name 2', 'Eight'));
      expect((a.reason, a.logoUrl, a.autoPlay), ('Because you watched Seven', 'http://logo/8.png', true));
      expect((await p.upNext!())!.fileId, 802, reason: 'only offered so far, not started');
      a.onStart!();
      final b = (await p.upNext!())!;
      expect((b.fileId, b.reason), (803, ''));
      b.onStart!();
      expect(await p.upNext!(), isNull, reason: 'nothing like it left');
      expect(asked.last, '/api/shows/8/up-next?skip=7,8');
    });
  });

  testWidgets('back to an episode of the first show: it goes on from there', (t) async {
    await withShow(t, (p) async {
      (await p.upNext!())!.onStart!();
      p.onBackTo!(702);
      expect((await p.upNext!())!.title, 'Seven · S1 · E3 · Name 3');
    });
  });

  testWidgets('it all ended in the other show: back on the first page, nothing starts over', (t) async {
    await withShow(t, (p) async {
      (await p.upNext!())!.onStart!();
      Navigator.of(t.element(find.byType(PlayerScreen))).pop('ended');
      await t.pumpAndSettle();
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.byType(BpShowScreen), findsOneWidget);
    });
  });

  testWidgets('Still watching? names the shows when there were two', (t) async {
    Future<void> ask(String now) => t.pumpWidget(MaterialApp(
        home: BpStillWatching(
            key: ValueKey(now), now: now, nowAt: 60, touched: 'Seven · S1 · E3 · Name 3', touchedAt: 90)));
    await ask('Eight · S1 · E2 · Name 2');
    expect(find.text('Eight · S1 · E2 · Name 2, at 1:00'), findsOneWidget);
    expect(find.text('Seven · S1 · E3 · Name 3, at 1:30'), findsOneWidget);
    await ask('Seven · S1 · E4 · Name 4');
    expect(find.text('S1 · E4 · Name 4, at 1:00'), findsOneWidget);
  });
}
