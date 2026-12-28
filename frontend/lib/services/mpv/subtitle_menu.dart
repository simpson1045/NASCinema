/// Y's subtitle list, drawn over the video (uosc's open-menu JSON): the tracks
/// and "Search online". Flutter can't draw above the native video, so this is
/// plain data the player hands to mpv; what gets chosen comes back as a
/// script-message (player_screen.dart).
library;

import '../release_name.dart';
import 'subtitle_timing_box.dart' show subtitleDelayLabel;

const subtitleMenuType = 'nascinema_subs';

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

/// The track showing now (not a secondary one).
bool subtitleIsOn(Map<dynamic, dynamic> t) =>
    t['selected'] == true && (t['main-selection'] ?? 0) == 0;

/// [delay]: the timing set for the track that's on, in seconds.
Map<String, Object?> subtitleMenu(List<Map<dynamic, dynamic>> tracks,
    {double delay = 0}) {
  const on = subtitleIsOn;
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
          'title': serverSubtitleId(t) == null
              ? '${t['title'] ?? 'Track ${t['id']}'}'
              : releaseName('${t['title'] ?? ''}'.replaceFirst('Downloaded: ', '')),
          'hint': hint(t),
          'active': on(t),
          if (i == tracks.length - 1) 'separator': true,
          'value': ['script-message', 'nascinema-subtrack', '${t['id']}'],
        },
      if (tracks.any(on))
        {
          'title': 'Adjust timing...',
          'icon': 'schedule',
          'hint': delay.abs() < 0.05 ? '' : subtitleDelayLabel(delay),
          'value': ['script-message', 'nascinema-subtiming'],
        },
      {
        'title': 'Search online...',
        'icon': 'search',
        'value': ['script-message', 'nascinema-subsearch'],
      },
    ],
  };
}
