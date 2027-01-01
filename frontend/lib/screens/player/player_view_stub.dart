import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/gamepad/pad_button.dart';

/// Native fallback. Desktop/mobile will use media_kit (libmpv) for real
/// direct-play; until then, this is a placeholder.
Widget buildPlayerView(String url, bool isHls) {
  return const Center(
    child: Text(
      'Native playback arrives with the desktop app (media_kit).',
      style: TextStyle(color: Colors.white70),
    ),
  );
}

// Accessors mirrored from the web player; no-ops until media_kit lands.
int? playerLastSubtitle() => null;
void playerResetLastSubtitle() {}
String? playerLastServerSubtitle() => null;
bool playerReady() => true;
bool playerAddSubtitle(String url, String title, {String lang = 'und', bool select = false}) =>
    false;

double playerCurrentTime() => 0;
double playerDuration() => 0;
bool playerPaused() => true;
bool playerEnded() => false;
void playerSeek(double seconds) {}
void playerTogglePlay() {}
List<double> playerBuffered() => const [];
double playerVolume() => 1;
bool playerMuted() => false;
void playerSetVolume(double v) {}
void playerToggleMute() {}
bool playerIsFullscreen() => false;
void playerToggleFullscreen() {}
void installPlayerKeys() {}
void removePlayerKeys() {}
Map<String, String> playerStats() => const {};
void setForcePassthrough(bool on) {}
void setDirectMedia(String? path) {}
void setStartPosition(double seconds) {}
void playerSetOverlayOpen(bool open) {}
bool playerToggleNativeStats() => false;
void playerSetSubtitle(String url) {}
void playerClearSubtitle() {}
void playerSetSubtitleOffset(double seconds) {}

/// No native player here — the screen handles the controller itself.
bool playerPad(PadButton b) => false;
void playerUosc(String binding) {}

void setStartTracks(int? audio, int? subtitle) {}
void setPlayerMessageHandler(void Function(List<String> args)? h) {}
void setVersionsHandler(void Function()? h) {}
void playerOpenMenu(Map<String, Object?> menu) {}
void setSubtitlesHandler(void Function()? h) {}
Future<String?> playerCurrentAudioLang() async => null;
void playerLoadMedia(String media, {double start = 0, String? alang, bool play = false}) {}
void playerDiag(String line) {}
Future<bool> playerReopen() async => false;
Future<void> playerRecover(double at, {bool reload = false}) async {}
void playerShowText(String text, {int ms = 3000}) {}
void playerSyncBounds() {}
Future<dynamic> playerGetProp(String name) async => null;
void playerSetProp(String name, Object? value) {}
void playerCommand(List<Object?> args) {}
void setPlayerPressHook(void Function()? h) {}
bool playerMenuOpen() => false;
double? playerSeekTarget() => null;
Future<String?> playerStoreBitmap(String name, Uint8List bytes) async => null;
