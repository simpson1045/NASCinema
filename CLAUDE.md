# NASCinema — Claude Code project notes

Read automatically at session start. Keep machine/access facts here so I stop
guessing (e.g. defaulting to "Administrator").

## Machine access
Hostnames, IPs, usernames and SSH key paths are in **CLAUDE.local.md** (next to
this file, git-ignored — the repo is public). Claude Code loads it
automatically.

## Topology recap
NAS = backend (Docker `nascinema` :8400 + `nascinema-postgres`) and media;
GitHub (`simpson1045/NASCinema`, public) = source of truth + release builds;
the working copy is a local clone on the Mac; ELKO = renderer; ALPINE = not
part of the server; it builds the betas (see Releases).

## Releases: betas from ALPINE, real versions from GitHub
**Same as NASRadio since 2026-12-28** (56 GitHub releases, 54 of them test builds, was a mess).
**Versioning is earned (README rule 2): most builds are betas.** Never bump the
version just to ship a build (0.5 → 0.9 in two days, 2026-09-26; reset to 0.5.0+88 on
2026-12-26). The build number rises across betas AND versions; the updater compares
only that. The CHANGELOG has two `## 0.5.0` sections: the TOP one is current.

**Beta (fixes, polish, test builds) — NO tag, NO GitHub Release:**
1. Raise only the build number in `frontend/pubspec.yaml` (0.5.0+92 → 0.5.0+93), add the
   notes to the current CHANGELOG section, commit, push main.
2. On ALPINE start `tools/beta.ps1` DETACHED (ADMS run_desktop: `Start-Process powershell
   -WindowStyle Hidden -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File ...'`; a build
   started straight from SSH dies with the session). Low priority, all on the SSD: `C:\Temp\nascinema-beta`, Flutter in `C:\src\flutter-<version>`; the
   version comes from release.yml). Then read `beta.log` every few minutes, not constantly:
   the 2026-09-26 freeze was a build PLUS stacked SSH sessions.
3. Copy `out\` (zip, version.json, CHANGELOG.md) to `/mnt/NAS Storage/apps/nascinema/staging-beta/`
   and on NASHOST: `sudo bash "/mnt/NAS Storage/apps/nascinema/deploy.sh" --beta "<that folder>"`
   (checks the zip and that the build is newer; no restart).

**Version (Matt calls it):** bump X.Y.Z (+ build), new `## X.Y.Z — date` section, commit, push,
`git tag vX.Y.Z && git push origin vX.Y.Z` → GitHub builds Windows + Android + web and
publishes the Release; then `deploy.sh --release vX.Y.Z`. A `-bN` tag does nothing now.
When release.yml's FLUTTER_VERSION changes, put that Flutter in `C:\src` too.

Backend changes: **push to GitHub first**, then plain `deploy.sh` (pulls main
from GitHub, or `--ref <tag|sha>`, then restarts; records DEPLOYED_COMMIT).
`backend/release.bat` is the old ALPINE path — emergencies only.

> Passwords are NOT stored in this file (it's in git). The ALPINE→ELKO `net use`
> mapping is persisted, and start_mcp.bat re-establishes it.
