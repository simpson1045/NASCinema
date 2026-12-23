import 'package:flutter_test/flutter_test.dart';
import 'package:nascinema/services/display_hdr.dart';
import 'package:nascinema/services/hdr_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('HDR trailers default to Auto; Always/Never override detection', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await HdrPrefs.mode(), HdrMode.auto);
    // Auto follows this machine's real display (HDR on Windows hosts with an
    // HDR screen like ALPINE; SDR elsewhere) — the test used to assume SDR.
    expect(await HdrPrefs.wantHdr(), await displayHdrActive());

    await HdrPrefs.setMode(HdrMode.always);
    expect(await HdrPrefs.mode(), HdrMode.always);
    expect(await HdrPrefs.wantHdr(), isTrue);

    await HdrPrefs.setMode(HdrMode.never);
    expect(await HdrPrefs.wantHdr(), isFalse);
  });
}
