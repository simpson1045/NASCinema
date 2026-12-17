/// The on-screen audio badge: what the file carries → what goes to the
/// receiver. A receiver can only say "Multi Ch In" for decoded audio —
/// AAC/FLAC/etc. arrive as PCM with the format name gone — so the player
/// says it instead (2026-12-16).
///
/// Pure function of mpv's `current-tracks/audio` and `audio-out-params`,
/// shown through mpv's own OSD (no Flutter repaint — those cost frames).
library;

String? audioBadge(Map? track, Map? out) {
  if (track == null) return null;
  final codec = (track['codec'] ?? '').toString().toLowerCase();
  if (codec.isEmpty) return null;
  final profile = (track['codec-profile'] ?? '').toString();
  final title = (track['title'] ?? '').toString();
  final hint = '$profile $title'.toLowerCase();

  var name = _codecName(codec, profile);
  if (hint.contains('atmos') && !name.contains('Atmos')) name += ' Atmos';
  if (codec == 'dts' && hint.contains('dts:x') && !name.contains('DTS:X')) {
    name += ' + DTS:X';
  }
  final src = '$name ${_layout(track['demux-channel-count'])}'.trim();

  final fmt = (out?['format'] ?? '').toString();
  if (fmt.isEmpty) return 'Audio: $src';
  if (fmt.startsWith('spdif')) return 'Audio: $src → bitstream';
  final outCh = _layout(out?['channel-count']);
  return 'Audio: $src → PCM ${outCh.isEmpty ? '' : outCh}'.trimRight();
}

String _codecName(String codec, String profile) {
  switch (codec) {
    case 'aac':
      return 'AAC';
    case 'ac3':
      return 'Dolby Digital';
    case 'eac3':
      return 'Dolby Digital Plus';
    case 'truehd':
      return 'Dolby TrueHD';
    case 'mlp':
      return 'MLP';
    case 'dts':
      // ffmpeg profiles: "DTS", "DTS-ES", "DTS 96/24", "DTS-HD HRA",
      // "DTS-HD MA", "DTS Express", "DTS-HD MA + DTS:X" …
      final p = profile.trim();
      if (p.isEmpty) return 'DTS';
      return p.replaceAll('HRA', 'HR');
    case 'flac':
      return 'FLAC';
    case 'alac':
      return 'ALAC';
    case 'opus':
      return 'Opus';
    case 'vorbis':
      return 'Vorbis';
    case 'mp3':
      return 'MP3';
    case 'mp2':
      return 'MP2';
  }
  if (codec.startsWith('pcm')) return 'PCM';
  return codec.toUpperCase();
}

/// Channel count → the usual layout name ("5.1"); '' when unknown.
String _layout(Object? channels) {
  final n = channels is num ? channels.toInt() : int.tryParse('$channels');
  switch (n) {
    case null:
    case 0:
      return '';
    case 1:
      return 'mono';
    case 2:
      return '2.0';
    case 3:
      return '2.1';
    case 6:
      return '5.1';
    case 7:
      return '6.1';
    case 8:
      return '7.1';
  }
  return '$n ch';
}
