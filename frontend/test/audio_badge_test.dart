import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/services/mpv/audio_badge.dart';

void main() {
  test('AAC 5.1 decoded (Brooklyn Nine-Nine, The Night Before)', () {
    expect(
        audioBadge({'codec': 'aac', 'demux-channel-count': 6},
            {'format': 'floatp', 'channel-count': 6}),
        'Audio: AAC 5.1 → PCM 5.1');
  });

  test('DTS-HD MA bitstreamed (Home Alone 2)', () {
    expect(
        audioBadge(
            {'codec': 'dts', 'codec-profile': 'DTS-HD MA', 'demux-channel-count': 6},
            {'format': 'spdif-dtshd', 'channel-count': 8}),
        'Audio: DTS-HD MA 5.1 → bitstream');
  });

  test('TrueHD Atmos from the profile', () {
    expect(
        audioBadge({
          'codec': 'truehd',
          'codec-profile': 'Dolby TrueHD + Dolby Atmos',
          'demux-channel-count': 8
        }, {
          'format': 'spdif-truehd'
        }),
        'Audio: Dolby TrueHD Atmos 7.1 → bitstream');
  });

  test('Atmos from the track title when there is no profile', () {
    expect(
        audioBadge({
          'codec': 'eac3',
          'title': 'English Dolby Atmos',
          'demux-channel-count': 6
        }, {
          'format': 'spdif-eac3'
        }),
        'Audio: Dolby Digital Plus Atmos 5.1 → bitstream');
  });

  test('DTS:X keeps the profile name', () {
    expect(
        audioBadge({
          'codec': 'dts',
          'codec-profile': 'DTS-HD MA + DTS:X',
          'demux-channel-count': 8
        }, {
          'format': 'spdif-dtshd'
        }),
        'Audio: DTS-HD MA + DTS:X 7.1 → bitstream');
  });

  test('DTS-HD HRA reads as HR; stereo; unknown output', () {
    expect(
        audioBadge({'codec': 'dts', 'codec-profile': 'DTS-HD HRA', 'demux-channel-count': 2},
            null),
        'Audio: DTS-HD HR 2.0');
  });

  test('downmixed PCM shows the real output channels', () {
    expect(
        audioBadge({'codec': 'flac', 'demux-channel-count': 8},
            {'format': 's32', 'channel-count': 6}),
        'Audio: FLAC 7.1 → PCM 5.1');
  });

  test('nothing to say', () {
    expect(audioBadge(null, null), isNull);
    expect(audioBadge({'codec': ''}, null), isNull);
  });
}
