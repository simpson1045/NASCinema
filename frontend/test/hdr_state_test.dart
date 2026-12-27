import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/services/theater/hdr_mode.dart';

void main() {
  // Real values read on the renderer PC, 2026-12-26.
  test('wide color is not HDR', () {
    expect(HdrMode.decodeInfo2(0xd7, 1), (supported: true, on: false));
    expect(HdrMode.decodeInfo2(0xf3, 2), (supported: true, on: true));
    expect(HdrMode.decodeInfo2(0x00, 0), (supported: false, on: false));
  });

  test('older Windows falls back to the plain on/off flag', () {
    expect(HdrMode.decodeInfo(0x3), (supported: true, on: true));
    expect(HdrMode.decodeInfo(0x1), (supported: true, on: false));
    expect(HdrMode.decodeInfo(0x0), (supported: false, on: false));
  });
}
