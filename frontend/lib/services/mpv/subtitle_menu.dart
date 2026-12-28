/// The subtitle menus drawn over the video (uosc's open-menu JSON): Y's list of
/// tracks with "Search online", and the search's results. Flutter can't draw
/// above the native video, so these are plain data the player hands to mpv;
/// what gets chosen comes back as a script-message (player_screen.dart).
library;

const subtitleMenuType = 'nascinema_subs';
const subtitleSearchMenuType = 'nascinema_subsearch';

/// The server subtitle ("en-164365") behind an mpv track, or null when the
/// track is inside the file.
String? serverSubtitleId(Map<dynamic, dynamic> track) =>
    RegExp(r'/api/subtitles/\d+/file/([^/?#]+)\.vtt')
        .firstMatch('${track['external-filename'] ?? ''}')
        ?.group(1);

/// mpv's subtitle tracks out of its `track-list` property.
List<Map<dynamic, dynamic>> subtitleTracks(Object? trackList) => [
      if (trackList is List)
        for (final t in trackList)
          if (t is Map && t['type'] == 'sub') t,
    ];

Map<String, Object?> subtitleMenu(List<Map<dynamic, dynamic>> tracks) {
  bool on(Map<dynamic, dynamic> t) =>
      t['selected'] == true && (t['main-selection'] ?? 0) == 0;
  String hint(Map<dynamic, dynamic> t) => [
        if ('${t['lang'] ?? ''}'.isNotEmpty) '${t['lang']}'.toUpperCase(),
        if (t['forced'] == true) 'Forced',
        if (serverSubtitleId(t) != null) 'Downloaded',
      ].join(' · ');
  return {
    'type': subtitleMenuType,
    'title': 'Subtitles',
    'items': [
      {
        'title': 'Off',
        'active': !tracks.any(on),
        'value': ['script-message', 'nascinema-subtrack', 'no'],
      },
      for (final (i, t) in tracks.indexed)
        {
          'title': '${t['title'] ?? 'Track ${t['id']}'}'
              .replaceFirst(RegExp(r'^Downloaded: '), ''),
          'hint': hint(t),
          'active': on(t),
          if (i == tracks.length - 1) 'separator': true,
          'value': ['script-message', 'nascinema-subtrack', '${t['id']}'],
        },
      {
        'title': 'Search online...',
        'icon': 'search',
        'keep_open': true, // the search takes its place
        'value': ['script-message', 'nascinema-subsearch'],
      },
    ],
  };
}

/// [results] null = still searching. [message] replaces the list (nothing
/// found, no connection). Leaving it, by B or by choosing, says so: the movie
/// is paused underneath.
Map<String, Object?> subtitleSearchMenu({
  List<Map<String, dynamic>>? results,
  Set<String> have = const {},
  String? message,
}) {
  Map<String, Object?> note(String text) =>
      {'title': text, 'selectable': false, 'muted': true, 'align': 'center'};
  return {
    'type': subtitleSearchMenuType,
    'title': 'Online subtitles',
    'on_close': ['script-message', 'nascinema-subclosed'],
    'items': [
      if (message != null)
        note(message)
      else if (results == null) ...[
        note('Searching OpenSubtitles...'),
        {'icon': 'spinner', 'selectable': false, 'muted': true, 'align': 'center'},
      ] else if (results.isEmpty)
        note('No subtitles found for this one.')
      else
        for (final (i, r) in results.indexed)
          {
            'title': shortRelease('${r['release'] ?? ''}'),
            'hint': [
              if (r['best'] == true) 'Best match',
              ...?(r['tags'] as List?)?.map((t) => '$t'),
            ].join(' · '),
            'active': have.contains(subtitleResultId(r)),
            'value': ['script-message', 'nascinema-subpick', '$i'],
          },
    ],
  };
}

/// A release name without the show and episode (or film and year) in front:
/// every row starts the same way, and the part that differs got cut off.
String shortRelease(String release) {
  final m = RegExp(r'^.*?\b(S\d+E\d+(-?E\d+)?|(19|20)\d\d)\b[ ._)\]-]*', caseSensitive: false)
      .firstMatch(release);
  final rest = m == null ? release : release.substring(m.end);
  if (rest.length >= 4) return rest;
  return release.isEmpty ? 'Untitled release' : release;
}

/// The id the server gives a search result once it's downloaded.
String subtitleResultId(Map<String, dynamic> r) =>
    '${r['language'] ?? 'und'}-${r['os_file_id']}';
