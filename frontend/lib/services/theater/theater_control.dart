/// The "press Play and the theater assembles itself" orchestrator.
///
/// On play (Windows renderer only): switch the Denon to this PC's input
/// (powering it on first), run the C2 PC-label guard (and optionally switch
/// the TV's input), and — once the container fps is known — match the
/// display refresh rate. On stop: restore the display mode.
///
/// Everything is config (multi-user, topology-agnostic): every hook is OFF
/// until enabled in Settings, hosts/inputs/labels are prefs, and every step
/// is best-effort — a dark AVR or unpaired TV logs a line, never blocks
/// playback.
library;

import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'denon_control.dart';
import 'hdr_mode.dart';
import 'refresh_rate.dart';
import 'theater_prefs.dart';
import 'webos_control.dart';

export 'theater_prefs.dart';

class TheaterControl {
  TheaterControl._();
  static final instance = TheaterControl._();

  DisplayMode? _restoreMode;
  bool _refreshWanted = false;
  bool _hdrMatchWanted = true;
  // Displays whose HDR we switched off for an SDR film — switched back on
  // when the player stops (or the next film is HDR). Also noted on disk, so
  // an app closed or crashed mid-film puts HDR back when it next starts.
  final _hdrRestore = <HdrTarget>[];
  // Displays we switched HDR ON for (an HDR film with Windows HDR off).
  final _hdrOffAgain = <HdrTarget>[];
  static const _hdrOffByUsKey = 'hdr_off_by_us';

  static Future<void> _noteHdrOff(bool off) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (off) {
        await p.setBool(_hdrOffByUsKey, true);
      } else if (p.containsKey(_hdrOffByUsKey)) {
        await p.remove(_hdrOffByUsKey);
      }
    } catch (_) {}
  }

  /// At app start: if the last run ended mid-film with HDR switched off by
  /// us, switch it back on.
  static Future<void> restoreHdrFromLastRun() async {
    if (!Platform.isWindows) return;
    final p = await SharedPreferences.getInstance();
    if (!(p.getBool(_hdrOffByUsKey) ?? false)) return;
    for (final d in HdrMode.displays()) {
      if (!d.on) HdrMode.set(d.target, true);
    }
    await _noteHdrOff(false);
  }

  /// Fire the AVR/TV hooks. Called as mpv launches; runs in the background.
  Future<void> onPlayStarted({void Function(String line)? diag}) async {
    if (!Platform.isWindows) return;
    final p = await SharedPreferences.getInstance();
    _refreshWanted = p.getBool(kRefreshMatchPref) ?? false;
    _hdrMatchWanted = p.getBool(kHdrMatchPref) ?? true;

    if (p.getBool(kDenonEnabledPref) ?? false) {
      final host = p.getString(kDenonHostPref) ?? '';
      final input = p.getString(kDenonInputPref) ?? '';
      if (host.isEmpty || input.isEmpty) {
        diag?.call('theater: denon enabled but host/input unset');
      } else {
        unawaited(DenonControl(host).powerAndSelect(input,
            power: p.getBool(kDenonPowerPref) ?? true, onDiag: diag));
      }
    }

    if (p.getBool(kTvEnabledPref) ?? false) {
      unawaited(_tvHooks(p, diag));
    }
  }

  Future<void> _tvHooks(
      SharedPreferences p, void Function(String line)? diag) async {
    final host = p.getString(kTvHostPref) ?? '';
    final key = p.getString(kTvKeyPref);
    if (host.isEmpty || key == null || key.isEmpty) {
      diag?.call('theater: TV enabled but not paired (Settings → Pair)');
      return;
    }
    final tv = await WebOsControl.connect(host, clientKey: key, onDiag: diag);
    if (tv == null) return;
    try {
      final inputId = p.getString(kTvInputPref) ?? kDefaultTvInput;
      final label = p.getString(kTvLabelPref) ?? kDefaultTvLabel;
      diag?.call('theater: PC-label guard → '
          '${await tv.ensureInputLabel(inputId, label)}');
      if (p.getBool(kTvSwitchInputPref) ?? false) {
        await tv.switchInput(inputId);
        diag?.call('theater: TV switched to $inputId');
      }
    } finally {
      tv.close();
    }
  }

  /// Match the display to the film's cadence. Call once mpv reports
  /// container-fps. Returns true if the mode actually changed (the caller
  /// should verify the exclusive audio device survived the HDMI renegotiate).
  bool onFpsKnown(double fps, {void Function(String line)? diag}) {
    if (!Platform.isWindows || !_refreshWanted) return false;
    // Only capture the FIRST pre-play mode: a second launch before a stop
    // (next movie) must not "restore" to the previous film's rate.
    final restore = RefreshRate.matchFps(fps, onDiag: diag);
    if (restore != null) _restoreMode ??= restore;
    return restore != null;
  }

  /// Match the signal to the film's dynamic range. Call once mpv reports
  /// the source's transfer curve. SDR film → Windows HDR off on every display
  /// that has it on; HDR film → on wherever it's off. Returns true if
  /// a display changed (HDMI renegotiates — the caller re-checks audio).
  bool onDynamicRangeKnown(bool sourceHdr, {void Function(String line)? diag}) {
    if (!Platform.isWindows || !_hdrMatchWanted) return false;
    if (sourceHdr) {
      var on = _restoreHdr(diag);
      for (final d in HdrMode.displays(onDiag: diag)) {
        if (!d.on && HdrMode.set(d.target, true, onDiag: diag)) {
          _hdrOffAgain.add(d.target);
          on = true;
        }
      }
      return on;
    }
    var changed = false;
    for (final d in HdrMode.displays(onDiag: diag)) {
      if (d.on && HdrMode.set(d.target, false, onDiag: diag)) {
        // HDR we had switched on ourselves just goes back to off.
        if (!_hdrOffAgain.remove(d.target)) _hdrRestore.add(d.target);
        changed = true;
      }
    }
    if (_hdrRestore.isNotEmpty) unawaited(_noteHdrOff(true));
    return changed;
  }

  bool _restoreHdr(void Function(String line)? diag) {
    var changed = false;
    for (final t in _hdrRestore) {
      changed = HdrMode.set(t, true, onDiag: diag) || changed;
    }
    if (_hdrRestore.isNotEmpty) unawaited(_noteHdrOff(false));
    _hdrRestore.clear();
    return changed;
  }

  /// Put the desktop back. Called from player teardown.
  void onPlayStopped({void Function(String line)? diag}) {
    if (!Platform.isWindows) return;
    final mode = _restoreMode;
    _restoreMode = null;
    if (mode != null) RefreshRate.restore(mode, onDiag: diag);
    _restoreHdr(diag);
    for (final t in _hdrOffAgain) {
      HdrMode.set(t, false, onDiag: diag);
    }
    _hdrOffAgain.clear();
  }
}
