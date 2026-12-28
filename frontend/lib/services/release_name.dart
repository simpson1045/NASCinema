/// A subtitle's release name, made readable from the couch:
/// "Brooklyn.Nine.Nine.S04E22.Crime-punishment.1080p.BluRay.DDP5.1.H.264-BTN"
/// -> "1080p BluRay DDP5.1 H.264-BTN". Every row in the list is the same show
/// and episode (or film), so only the part that tells them apart is kept.
String releaseName(String release) {
  final whole = _spaced(release);
  if (whole.isEmpty) return 'Untitled release';
  // From the first word about the copy itself, if there is one.
  final copy = _copy.firstMatch(whole);
  if (copy != null) return whole.substring(copy.start).trim();
  final m = _title.firstMatch(whole);
  final rest = m == null ? whole : whole.substring(m.end).trim();
  return rest.length >= 4 ? rest : whole;
}

final _copy = RegExp(
    r'\b((480|576|720|1080|2160)[pi]|4k|uhd|blu-?ray|bd-?rip|br-?rip|remux|'
    r'web(-?dl|-?rip)?|hdtv|pdtv|dvd(-?rip)?|vhs(-?rip)?)\b',
    caseSensitive: false);

final _title = RegExp(r'^.*?\b(S\d+E\d+(-?E\d+)?|(19|20)\d\d)\b[ )-]*',
    caseSensitive: false);

/// Dots, underscores and brackets to spaces - but "5.1" and "H.264" stay.
String _spaced(String s) => s
    .replaceFirst(RegExp(r'\.(mkv|mp4|avi|srt)$', caseSensitive: false), '')
    .replaceAllMapped(RegExp(r'(\d|\b[hx])\.(?=\d)', caseSensitive: false),
        (m) => '${m[1]}\u0000')
    .replaceAll('-[', '-')
    .replaceAll(RegExp(r'[._\[\]]+'), ' ')
    .replaceAll('\u0000', '.')
    .replaceAll(RegExp(r' +-(?=\S)'), '-')
    .replaceAll(RegExp(r' +'), ' ')
    .trim();
