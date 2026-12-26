// Renders the update box to build/preview/update_dialog*.png so it can be
// looked at without shipping a build. Not part of the normal test run:
//   flutter test test_preview --dart-define=FONT_DIR=<flutter>/bin/cache/artifacts/material_fonts
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/screens/library_screen.dart';
import 'package:nascinema/services/update_notes.dart';
import 'package:nascinema/services/update_service.dart';
import 'package:nascinema/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _fontDir = String.fromEnvironment('FONT_DIR');

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    final b = File('$_fontDir/$f').readAsBytesSync();
    l.addFont(Future.value(ByteData.view(Uint8List.fromList(b).buffer)));
  }
  await l.load();
}

String _changelog() {
  // Same as the server's _latest_changelog(): the first '## ' section.
  final text = File('../CHANGELOG.md').readAsStringSync();
  final h = RegExp(r'^## ', multiLine: true);
  final a = text.indexOf(h);
  final b = text.indexOf(h, a + 3);
  return text.substring(a, b < 0 ? text.length : b);
}

Future<void> _shot(WidgetTester t, String name, Set<String>? seen) async {
  SharedPreferences.setMockInitialValues(
      seen == null ? {} : {UpdateNotes.prefsKey: seen.toList()});
  final key = GlobalKey();
  final info = UpdateInfo(
      version: '0.9.0',
      buildNumber: 87,
      changelog: _changelog(),
      sizeBytes: 37302306,
      releasedAt: '2026-12-26');
  await t.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(fontFamily: 'Roboto', brightness: Brightness.dark),
    home: RepaintBoundary(
      key: key,
      child: Scaffold(
        backgroundColor: NasColors.bg,
        body: Builder(builder: (c) {
          return Stack(children: [
            const Center(
                child: Text('(home screen behind the box)',
                    style: TextStyle(color: NasColors.muted, fontSize: 28))),
            Container(color: Colors.black54),
            Center(child: UpdateDialog(baseUrl: 'http://x', info: info)),
          ]);
        }),
      ),
    ),
  ));
  await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  final png = await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 1);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  Directory('build/preview').createSync(recursive: true);
  File('build/preview/$name.png').writeAsBytesSync(png!);
}

void main() {
  testWidgets('update box preview', (t) async {
    t.view.physicalSize = const Size(1600, 900);
    t.view.devicePixelRatio = 1;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows; // ELKO
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await _font('Roboto',
          ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']);
      await _font('MaterialIcons', ['materialicons-regular.otf']);
    });
    final all = UpdateNotes.parse(_changelog());
    // Typical: this device has seen everything except the newest 2 lines.
    await _shot(t, 'update_dialog', {for (final n in all.skip(2)) n.key});
    // First update after this feature ships: newest 3 + "N more".
    await _shot(t, 'update_dialog_first', null);
    debugDefaultTargetPlatformOverride = null;
  });
}
