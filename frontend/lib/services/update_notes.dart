import 'package:shared_preferences/shared_preferences.dart';

/// One "What's new" line from the CHANGELOG: `- **Headline:** body text`.
class UpdateNote {
  const UpdateNote(this.title, this.body);

  /// The bold headline without its colon ('' when the line has none).
  final String title;

  /// The rest of the line, markdown stripped.
  final String body;

  /// Identity for "already seen". The headline, so a follow-up fix that
  /// rewrites a feature's text (same headline) doesn't show up as new again.
  String get key => (title.isNotEmpty ? title : body).trim().toLowerCase();

  /// The first sentence of [body]: the update box shows a short line, not the
  /// whole paragraph.
  String get summary {
    final m = RegExp(r'^(.+?[.!?])(\s|$)').firstMatch(body);
    final s = (m?.group(1) ?? body).trim();
    return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }
}

/// Picks which CHANGELOG lines the update box shows. 2026-12-24: it used to
/// dump the whole release section (40-odd paragraphs) and Matt skipped past
/// it without knowing what it was. Now it shows only what this device hasn't
/// seen yet.
class UpdateNotes {
  UpdateNotes._();

  static const prefsKey = 'update_seen_notes';

  /// The `- ` bullets of a CHANGELOG section, in order (newest first).
  /// Indented lines continue the bullet above them.
  static List<UpdateNote> parse(String changelog) {
    final lines = <String>[];
    for (final raw in changelog.split('\n')) {
      final line = raw.trimRight();
      if (line.startsWith('- ')) {
        lines.add(line.substring(2).trim());
      } else if (lines.isNotEmpty &&
          line.startsWith(RegExp(r'\s')) &&
          line.trim().isNotEmpty) {
        lines[lines.length - 1] = '${lines.last} ${line.trim()}';
      }
    }
    return [for (final l in lines) _note(l)];
  }

  static UpdateNote _note(String line) {
    var rest = line;
    var title = '';
    final m = RegExp(r'^\*\*(.+?)\*\*').firstMatch(rest);
    if (m != null) {
      title = m.group(1)!.trim();
      rest = rest.substring(m.end).trim();
      if (title.endsWith(':')) title = title.substring(0, title.length - 1).trim();
      if (rest.startsWith(':')) rest = rest.substring(1).trim();
    }
    return UpdateNote(_plain(title), _plain(rest));
  }

  static String _plain(String s) =>
      s.replaceAll('**', '').replaceAll('`', '').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// What the update box should list. [seen] == null means this device never
  /// stored anything (the first update after this feature shipped): show the
  /// newest [firstTime] and count the rest as [more].
  static ({List<UpdateNote> show, int more}) pick(
      List<UpdateNote> all, Set<String>? seen,
      {int firstTime = 3}) {
    if (seen == null) {
      final show = all.take(firstTime).toList();
      return (show: show, more: all.length - show.length);
    }
    return (show: all.where((n) => !seen.contains(n.key)).toList(), more: 0);
  }

  static Future<Set<String>?> loadSeen() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(prefsKey)?.toSet();
  }

  /// Remember these lines as seen (installed, or already on this device).
  static Future<void> markSeen(Iterable<UpdateNote> notes) async {
    final p = await SharedPreferences.getInstance();
    final cur = p.getStringList(prefsKey)?.toSet() ?? <String>{};
    final before = cur.length;
    cur.addAll(notes.map((n) => n.key));
    if (cur.length != before || !p.containsKey(prefsKey)) {
      await p.setStringList(prefsKey, cur.toList());
    }
  }
}
