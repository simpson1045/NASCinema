# Live player test

How the player's own screen was checked on 2026-12-28 without the TV: the real PlayerScreen and the real mpv, in a
window off the desktop, driven by a script that counts the film's dropped frames. Saved as used, not polished: paths
point at `C:\Temp\nascinema-uitest`.

1. Copy `frontend` to `C:\Temp\nascinema-uitest\app` (never build in the repo: Flutter rewrites pubspec.lock and
   analysis_options.yaml), `flutter pub get` there.
2. Next to it: `mpv.exe` (the renderer's own build), `silent.mkv` (a few minutes of a 4K HDR film WITHOUT sound, or it
   plays through the PC's speakers), `dump9167\info.json` and `people.json` (from `/api/player-info/<file>`).
3. `prep_live.py` (window off the desktop, 4K, never focused), `live_build.ps1`, run the exe, read `result*.csv`.
   Close other Flutter apps first: the video goes into the first Flutter window it finds. Kill the test exe afterwards.

`NC_UI_DUMP=<folder>` + `flutter test test/player_ui_test.dart` paints every screen to files; `host.ps1 -Lua replay.lua`
shows them in mpv and takes screenshots. A still picture instead of a film shows the video zoomed in: ignore that.
