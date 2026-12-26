import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/services/update_notes.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _changelog = '''## 0.9.0 - 2026-09-26
- **Friendlier update box:** it now shows only what's new. Second sentence here.
- **Sturdier on Windows:** built with Flutter 3.47.9, which fixes hangs.
- **Skip Intro:** when a show's theme starts, press **A** to skip it.
- A plain line with no headline.
- **Colon outside**: still parsed.
  and an indented continuation.

## 0.8.0 - 2026-09-26
- **Old stuff:** not part of the first section anyway.
''';

void main() {
  group('parse', () {
    final notes = UpdateNotes.parse(_changelog.split('\n## 0.8.0').first);

    test('one note per bullet, newest first', () {
      expect(notes.map((n) => n.title).toList(), [
        'Friendlier update box',
        'Sturdier on Windows',
        'Skip Intro',
        '',
        'Colon outside',
      ]);
    });

    test('markdown stripped, headline colon removed, continuation joined', () {
      expect(notes[2].body, "when a show's theme starts, press A to skip it.");
      expect(notes[4].body, 'still parsed. and an indented continuation.');
      expect(notes[3].key, 'a plain line with no headline.');
    });

    test('summary = first sentence', () {
      expect(notes[0].summary, "It now shows only what's new.");
      expect(notes[1].summary, 'Built with Flutter 3.47.9, which fixes hangs.');
    });
  });

  group('pick', () {
    final all = UpdateNotes.parse(_changelog.split('\n## 0.8.0').first);

    test('never stored anything: newest 3 + "N more"', () {
      final p = UpdateNotes.pick(all, null);
      expect(p.show.length, 3);
      expect(p.more, 2);
    });

    test('only the lines this device has not seen', () {
      final seen = {for (final n in all.skip(1)) n.key};
      final p = UpdateNotes.pick(all, seen);
      expect(p.show.map((n) => n.title), ['Friendlier update box']);
      expect(p.more, 0);
    });

    test('a rewritten body with the same headline is not new again', () {
      final seen = {for (final n in all) n.key};
      final edited = UpdateNotes.parse(
          '- **Skip Intro:** now with a totally different description.');
      expect(UpdateNotes.pick(edited, seen).show, isEmpty);
    });
  });

  test('markSeen remembers and merges', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await UpdateNotes.loadSeen(), isNull);
    await UpdateNotes.markSeen(UpdateNotes.parse('- **A:** one.'));
    await UpdateNotes.markSeen(UpdateNotes.parse('- **B:** two.'));
    expect(await UpdateNotes.loadSeen(), {'a', 'b'});
  });

  test('marking nothing still records "has stored" (so later = only new)',
      () async {
    SharedPreferences.setMockInitialValues({});
    await UpdateNotes.markSeen(const []);
    expect(await UpdateNotes.loadSeen(), <String>{});
  });
}
