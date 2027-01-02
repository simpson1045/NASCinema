# NASCinema — Handoff (honest current state)

*Last updated: 2026-12-30, 5 PM. The vision and full plan live in [README.md](README.md) and
[ROADMAP.md](ROADMAP.md) — **read those first**; this file is just "where we actually are and what's next."
Current version: **0.5.0+97 (b97)** on ELKO and on the NAS updater; server at 9f44d52. (The version was reset from
0.9.0 on 2026-12-26; older entries below use the old numbers.)*

## RESUME HERE (2026-12-30, 5 PM) - read this whole section first

**RIGHT NOW: both drives in the two-slot USB dock PASSED (1/1/2027). Still: don't unplug the dock, press its Clone button or restart the NAS before the pools are exported.**
(Full story and every command: memory `ssd-pool-replacement-checklist`.)
- **Barracuda 8 TB** (pool `ssdrescue`): **PASSED 12/31, 11:44 AM**: scrub done, 0 errors, the list is empty (4K repaired). It's the best copy of the 312 movies
  from the dying SSDs (301 perfect, 11 with 0.7-3.5 MB gaps, list on the NAS in documents). Wiping or shipping the SSDs: only on Matt's word.
- **New 14 TB** (replaces the slow 6 TB `sdd` in the main pool): **PASSED 1/1/2027, 2:43 AM**: every sector read, 0 bad, 0 retries, SMART clean. Keep it. The 24 slow
  reads were the dock dropping out for a minute every 90 min (USB resets in the kernel log). Next: the swap over USB, on Matt's go (memory has the plan).
- CHECK PROGRESS, not just "is it connected" (Claude got that wrong 12/30). A background watcher is running; if it's gone, look at both by hand.
- 12/31, 12:10 PM, Matt: no room inside for both, KEEP THE SCAN GOING. After it passes: the 14 TB takes over from the 6 TB over USB (old one stays in), then moves
  inside. Details: the memory above. The 6 TB never comes out before that's finished (the pool survives losing one drive only).
- After both pass, in this order: export `scratch` + `ssdrescue` BEFORE any power-off, take the /mnt/scratch mounts out of nascinema,
  nascinema-strip, jellyfin, transmission, then the swap, with Matt. Offered: NASCinema plays the rescued movies straight off the Barracuda.
- ADMS down? `adms-spare` on PCREPS works (memory adms-spare-on-pcreps). One command through it: python C:\Temp\adms-spare\s.py NASHOST 60 < script.

**WINDOWS NOTIFICATIONS OVER NASCINEMA: WINDOWS HOLDS THEM BACK BY ITSELF (measured on ELKO 12/30, evening, b97).** Nothing in our app does it, but
  with NASCinema open full screen in movie mode, sitting in the MENU, Windows reports "full-screen app" (state 2, focus assist 2; with the app closed it was 5). A
  real test notification did not show in two screenshots of the TV and went to the notification center instead. With B99 PLAYING: the
  same state (2 / 2, three readings; no second test notification sent). NOT measured: programs that draw their own popups
  (Steam, GeForce etc.), which don't go through Windows. No fix needed unless one of those shows up.

**SIGN-IN, THE SAME WAY AS NASRADIO: LIVE AND ON (12/30, 7:46 PM, Matt: "Yes to both"; story: memory nascinema-public-no-login).** Proven from the shop's
  network: 14 addresses answer 401 without a sign-in, the live connection too; ELKO stayed signed in and reconnected by itself.
- SERVER PART WRITTEN, 100 tests pass (b45f4de), NOT DEPLOYED: app/auth.py (accounts, tokens, invites), app/guard.py (one gate in front of every endpoint:
  open / media token / admins only), app/api/auth.py, migration 0019 (invites), tests/test_login.py (walks EVERY endpoint as a stranger; a new
  endpoint that changes something must be put on the admin or the user side there). Needs aiosqlite in the test venv.
- Switch: NASCINEMA_REQUIRE_LOGIN, on by default.
- APP PART WRITTEN, 79 tests pass (ada18b5), NOT BUILT FOR WINDOWS: services/auth_service.dart (Auth + serverHttp: every request to our server goes
  through it; Auth.media() for addresses handed to players/TV), screens/sign_in_screen.dart (couch keyboard + ordinary form),
  screens/account_section.dart (Settings: change password, sign out, people, invites). New package: flutter_secure_storage (as NASRadio).
  Without accounts on the server (404) it asks nothing, so it also works with today's server.
- SEEN WORKING in a real browser against a local server with login ON (C:/Temp/nascinema-login: serve.py + drive*.py): first account, sign in,
  still in after a reload, wrong password, converted clip playing with the token on every piece, invite made, and a password changed elsewhere
  sends the playing one back to "Sign in". Scripts in tools/ take NASCINEMA_TOKEN (`manage_users.py token NAME`), not run yet.
- WINDOWS TESTED on ALPINE (hidden test build, Matt's yes): still signed in after closing the app; the remote control's live connection is let in
  with a sign-in and not without one.
- SERVER DEPLOYED 12/30 6:36 PM (fa47858, migration 0019), LOGIN STILL OFF. Checked: ELKO's b97 reconnected, B99 still paused at its spot. Database
  backup: apps/nascinema/backups/before-login-20261230.sql.gz. deploy.sh now ships manage_users.py. night_intros.py (NAS only) signs in by itself.
- **b100 (0.5.0+100, d37761c) was live on ELKO from 12/30, ~7:44 PM (now b102, above)**, 98/98 hashes, still signed in after the swap. NOT on the updater. Roll back with
  C:/NASCinema/renderer-b99-backup or -b98-backup (b97 and older can't sign in: they need the switch off). In it: Shift and Caps Lock light up.
- To switch sign-in off in an emergency: NASCINEMA_REQUIRE_LOGIN=false in apps/nascinema/.env + `docker compose up -d` there (~40 s; a plain restart
  does NOT reread .env).
- His password is still the temporary one from chat (token version 2 at 7:47 PM): remind him, Settings > Change password.
- In b99 (49779c8): his three asks on the couch keyboard: left/right wrap around, left
  stick click = Shift for one letter (long press = Caps Lock), special characters easy to find (Y = symbols; Shift turns the number row into !@#).
  81 tests; the long press itself is read from the real controller (gamepad_windows.dart) and only he can try that.
- house_cinema launch says "didn't connect" and doesn't bring the app to the front while it waits at the sign-in screen: run
  C:/Users/matth/.adms-desktop/front_app.ps1 on ELKO (run_desktop) by hand.
- LEFT: Android (updater has build 71 from October, can't sign in) needs a real release or a Gradle build. At Dad's and the shop he uses JELLYFIN.
- SHOP IDEA (his): NASCinema on the Windows PC on the LG (B4, he thinks) there = same app as ELKO; or the TV's own browser with the new web app (not tried).
- NOT TESTED: casting to a real TV, Android, a real controller on the sign-in screen.
- Claude's Bash refuses commands with `rm -rf` in them, even with Matt's OK: leave deletes out.

**HOLIDAY TRAILERS: LIVE (12/30, 10:3x PM, server ecd7114, Matt: "Love it all! Especially the Groundhog Day and JP ideas!").** backend/app/holidays.py, by TMDB id: Christmas (half
  of the 8), New Year's, Groundhog Day (all 8 the same one, his favorite), Valentine's, April Fools' (spoofs), May the 4th, June 11 (only Jurassic), July 1-4,
  July 20 (Apollo 11), Oct 21, Halloween (Oct 15-31), Thanksgiving week. Skipped: St. Patrick's (nothing fits), Easter (only The Passion of the Christ).
  Tried on the real library for every date. Rogue One + Solo are listed for when they're back. NASCINEMA_TIMEZONE sets where "today" is.
- "spdif" IS OUT OF THE LIBRARY (12/30, 10:26 PM, Matt: "Yes"): OUR 40 s TrueHD test clip (Revenge of the Sith sound) moved, same hash, to
  apps/nascinema/test-files/spdif_truehd_sample.mkv on the NAS (KEEP it); movie 362 + file 926 deleted from the database, no scan run. 567 movies now.
- B99 SEASON 6 "ON SCREEN NOW": LIVE, all 18 episodes (12/30 10:32 PM to 12/31 ~12:25 AM, none failed; names not checked by Matt). The shows are on the main
  pool, not on the dock. Next season: `python tools/onscreen/season.py 7 http://SERVER:8400 go` with NASCINEMA_TOKEN (skips finished episodes).
- B99 SEASON 6 TRIVIA: LIVE (12/30, Matt: "Yeah"): tools/trivia/data/b99-season-6.json, 39 facts, all 18 episodes, checked over the API. wiki_fetch.py and
  relations.py take the season / files and the server as arguments now.
- AUTOMATIC TRIVIA FOR EVERYTHING (his question 12/30, NOT DECIDED, he isn't sure he wants it; 567 movies, 5766 episodes): NO API (that's for the shop), and
  the app must not need Claude: it's public, for people replacing Plex. Proposed instead: (1) built into the server, no AI: marriages, family and awards from
  Wikidata by TMDB id (never by name: that gave the wrong Michael Mosley and Reggie Lee tonight), works for anyone's library; (2) maybe later, trivia packs
  we make on our side (by hand or the Agent SDK on his plan), downloaded by TMDB id.

**CHAPTER MARKS MISSING (Matt, 1/1 ~1:20 PM, B99 S7E5): OUR BUG, FIXED, b107 (8ce0086) LIVE ON ELKO since 1/1 ~1:30 PM, 113 tests pass.
  Roll back: C:/NASCinema/renderer-b106-backup.** All 153 B99 files have 5 chapters. The app asked mpv
  once per film length; the length can come from the server (/cached) before mpv has the file open, and when both are equal to the millisecond (1293.695) it never
  asked again. Now it asks every second. LB/RB worked all along (that's mpv's own).
- B99 SEASON 7 (his "yes please"): TRIVIA LIVE, 29 facts, all 13 episodes (tools/trivia/data/b99-season-7.json). "ON SCREEN NOW" LIVE for all 13 (1/1, none failed; names not checked by Matt).

**THE "1 DROPPED FRAME A SECOND" STATE: CAUGHT FOR THE FIRST TIME (1/1/2027, 12:47 PM, b105, B99 S7E4, 1080p SDR, AC3 bitstream; Matt: "weird stuttering").** Measured over mpv's
  pipe: 14 drops in 15 s, decoder drops 0, A/V sync perfect, the whole episode already in the cache (so NOT the NAS or the network). 217 drops at 12:51:26 = all of them
  since he resumed at ~12:47 from an 86-MINUTE PAUSE (then two 10 s rewinds); a later 14 s pause didn't cure it. CURE: closing and reopening the player at the same spot
  (house_cinema stop, wait for "nothing playing", resume_show): 0 drops in the next 35 s. Cause NOT proven (one case; suspects: the long pause itself, or the
  display/Denon link changing meanwhile). Logs kept: ELKO C:/NASCinema/diag/mpv-1drop-20270101.log + player-1drop-20270101.log.
- IT FIXES ITSELF NOW: b106 (a84245f), 112 tests pass, LIVE ON ELKO since 1/1 ~1:20 PM (his "NOW!!! Lol"), 98/98 hashes. Roll back:
  C:/NASCinema/renderer-b105-backup. Not on the updater (b100 there). services/mpv/stuck_drops.dart: 9 of the last 12 seconds with a
  drop, counted only while the film just plays (not paused, nothing drawn over it, not in the last minute) -> playerReopen(): a fresh mpv in the same window, same
  spot, audio, subtitle, volume. At most once per 10 min and 3 times per player. Log line "drops: stuck at about one a second" in nascinema_player.log. Proven with
  the real mpv on ALPINE (tools/live-player-test/main_reopen.dart: forced ~1 drop/s, noticed, 0 drops after, ~4 s of black). The real stuck state on ELKO can't be
  made on purpose: look for that log line, and whether drops stayed away after it.
- **IT WORKED FOR REAL: 1/1/2027, 1:54:10 PM, S7E5 at 16:51** (Matt noticed: "I think the auto fix it just worked"). Fresh mpv within 1-2 s, same spot, audio, bitstream, subtitle; 0 drops in the
  next 75 s. CLUE: he'd been back from a ~13-minute pause for ~4.5 minutes by then, so it did NOT start at the resume this time: a long pause alone isn't the
  explanation. ELKO's event logs around it: nothing that explains it (only an app cleanup after, a Google updater check 2 min before). The fix had overwritten the
  old mpv.log: from b108 on it's kept as mpv-stuck.log next to the exe and the diag line has the time. Committed, NOT BUILT (goes with the next build).
- THIRD TIME: 1/1, ~3:02:25 PM, S7E8 at 20:12 (mpv had run 68 min); auto fix again, 0 drops after. Log copy: ELKO C:/NASCinema/diag/mpv-now-20270101b.log (the new mpv's).
- THEORY, NOT PROVEN: 12:47, 1:54, 3:02 = ~67 min apart. mpv runs with video-sync=audio, and the screen (23.976) and the film (23.976025) are almost the same speed: the moment a frame is
  due slides slowly along the screen's own refresh, and while it sits right on the edge, frames miss it over and over (~1/s) until something moves it (a fresh mpv).
  A difference of ~10 parts per million = once per ~69 min. Against it: pauses and restarts should shuffle the timing too. Windows' logs: nothing at all three.
- FIFTH TIME: 1/2, 12:26:25 AM, S7E10 at 13:50, b108. FOLLOWING THE SCREEN DID NOT HELP: still 9+ bad seconds out of the next 12 with display-sync on ("Video sync mode enabled"), then the
  fresh player fixed it (0 drops). SO THE SCREEN-CLOCK THEORY IS DEAD, and that step only adds ~13 s of stutter: TAKE _followScreen OUT in the next build. (Its "15 s later" line reads the NEW
  mpv, ignore it.) The NAS theory is dead too (its big read ended at 8:07 PM).
  PROVEN from the log (ELKO C:/NASCinema/diag/mpv-stuck-20270102.log): 13 drops in that mpv's whole hour, all in the 17 s after he RESUMED FROM A 28-MINUTE PAUSE (3739.9; our screen faded out
  at 3745.2). The first one also followed a long pause (86 min). But the fourth came after 14+ min of uninterrupted playing, so a pause isn't the only way in.
  RULED OUT: graphics card speed (P8 / 210 MHz both stuck and smooth; rendering takes 8 of 42 ms), decoder, sound sync, network, screen clock.
  NEXT SUSPECT, NOT PROVEN: how Windows puts the picture on screen. mpv's frames normally go straight to the display; once something makes DWM compose them instead (a long still, something
  drawn over it) it may stay that way, and at 24 Hz that slips (measured in September: Flutter frames over mpv cost ~20 drops in 30 s). A fresh mpv = a fresh window surface. Test with
  PresentMon (shows which of the two it is) on ELKO: pause 30 min, resume, measure, then try small cures (hide/show or resize the video window by a pixel). NEEDS his OK + ELKO free ~1 h.
- FOURTH TIME: 1/1, 3:24:27 PM, S7E9 at 17:59 (b107, fresh player). Only 22 min after the third, so the "every ~67 min" pattern is BROKEN. Then none until he stopped at 4:18 PM.
  Another thing all four share: they happened while the NAS was reading all its drives for the failed swap (3:48 AM to 8:07 PM, finished, 0 errors). The film was fully in ELKO's cache at the
  first one, so it shouldn't matter, but the night of 1/1-1/2 is the first without it: compare.
- THE THEORY IS WEAKER THAN IT LOOKED: on ALPINE (real mpv, 99.982 Hz screen, film at 99.982 fps) 90 s and then 25 random timings gave 0 drops in audio mode, so sitting on the edge alone
  didn't do it there (tools/live-player-test/phase.py). Another PC, rate and sound path, so not ruled out for ELKO.
- b108 (his "Do it"), 114 tests pass: when stuck, the RUNNING mpv is first switched to video-sync=display-vdrop (sound untouched), no black; still dropping ~12 s later = the fresh player as
  before. It logs "drops: <time>, stuck ... following the screen" and 15 s later the counters before and after. READ THAT LINE next time: 0 more drops right after the switch = the
  screen's clock is the cure, then consider it as the normal mode; drops go on = theory dead, look elsewhere (WmiPrvSE and AacKingstonDramHal eat CPU on ELKO all day, an unexplored lead).
  The stuck mpv's log is kept as mpv-stuck.log when it comes to a restart. LIVE ON ELKO since 1/1, 11:22 PM (the app was closed), 98/98 hashes. Roll back:
  C:/NASCinema/renderer-b107-backup.
- house_cinema stop answers before the player has really closed: check status before resume_show.

**"STILL WATCHING?" ROUND 2 (1/1/2027, 4 AM, after his first real night with it): b104 (a214d90), 102 tests pass, ON ELKO since 1/1 ~4 AM (his yes; the app was closed and wasn't opened, so not seen on the TV yet). Roll back:
  C:/NASCinema/renderer-b103-backup. Not on the updater (b100 there).** It WORKED that night: S7E2 back at
  1:38 (his last press), E3 + E4 unwatched again, nothing from E5 on counted. What he missed: a way to close the APP (leaving with B showed no X, and "close" only
  meant the episode). Now X = save and quit NASCinema on both versions of the screen, A (when leaving) = save and go to the menu; and his ask: the background
  is the picture of the episode he's on.
- AFTER THE LAST EPISODE A SIMILAR SHOW COMES ON (1/1/2027, his ask: "autoplay a new related or similar show"): LIVE since 1/1 ~4:10 AM (server 24e407d + b105 on ELKO, his yes), 140 + 106
  tests pass; the live server gives the same picks; not seen on the TV yet. Roll back the app: C:/NASCinema/renderer-b104-backup. backend/app/similar.py + GET /api/shows/ID/up-next?skip=: shared genres + TMDB's own list, no cartoon after a
  live show, only shows with something left, at their next episode; skips what was on already in the sitting; nothing alike = nothing. Shows without a TMDB id
  (Looney Tunes set, The Censored Eleven) never start by themselves. "Still watching?" goes on across shows, so the last press is never lost. Dry run on the real
  library: B99 -> Police Squad! -> The Office -> Home Improvement -> Blue Mountain State. Also fixed: an episode set back to 0:00 was skipped as "next up".
- **14 TB SWAP OVER USB FAILED 1/1, 4:08 AM; MAIN POOL HEALTHY** (all 4 old drives ONLINE, 0 errors). The dock dropped the 14 TB during the NAS's 90-minute disk
  check; ZFS shows sdj1 FAULTED. Don't retry over USB, don't detach it. Next: the 14 TB on a real SATA cable (one dying SSD's), case open, old 6 TB stays in. Waits
  for Matt. Everything: memory ssd-pool-replacement-checklist. No NAS restart before `scratch` is exported.

**TINY PLAYER SCREEN AFTER UP NEXT (12/31, 10:48 AM, b102, his TV): FIXED, b103 (f4ee3cc) LIVE ON ELKO since 12/31 ~11:10 AM (his "NOW!!! Lol"), 98/98 hashes, S6E6 back at 11:15.** Roll back with
  C:/NASCinema/renderer-b102-backup. NOT on the updater (that has b100). Not seen on the TV after an Up Next yet. Credits window (1440x810), A = next
  episode, A again = pause: the screen came up while the window was still growing back and stayed in the corner. Now it waits for the slide, and redraws
  everything if the window's size changed. Also: a second A before the next episode had loaded was lost (loaded twice); now it starts paused. HIS HABIT, KEEP IT:
  A for the next one, A again to pause for a pee break. Never ignore presses there. Way out on b102: A unpauses, the next time it comes up it's right.

**"STILL WATCHING?" (12/30, Matt: "Yes - go"): LIVE ON ELKO since b102 (c5f3926, 12/30 ~9:55 PM; now b103), 98/98 hashes, S6E1 back at 11:15.** Roll back with
  C:/NASCinema/renderer-b100-backup. NOT on the updater yet (that has b100): publish once he's tried it. Episodes keep rolling; after 3 without a press (the one he
  pressed in + 2) nothing is saved anymore (services/awake.dart). It never asks a sleeping person: the FIRST press after that pauses and opens
  screens/big_picture/bp_still_watching.dart: keep going (the skipped ones become watched) / where it stopped counting / the last press (the ones
  after it become unwatched). X = keep that spot and close, B = just close. LEAVING (B) after
  an episode or more without a press asks "Where should it pick up next time?", last press first (his case: wakes up, B, A, off to bed); a press up to 3
  minutes before leaving doesn't hide it, Skip Intro does (he's awake then) and counts as the END of the intro. Commands from Claude count as a press unless it's already asleep. 96 app tests; the
  overnight run is played through with a stand-in mpv (test/still_watching_test.dart), the questions themselves not seen on ELKO yet: ask him in the morning, and read C:/NASCinema/renderer/nascinema_player.log ("awake:" lines). Known: after a crash overnight the watchdog's
  resume_last still saves the episode it reopens.
- Also done 12/30: the NEW WEB APP is live (b100; old one in repo/frontend/build/web.bak-20261017), sign-in seen through the public address with a
  throwaway account (removed); b100 is on the updater.

**"ON SCREEN NOW" KEEPS PEOPLE THROUGH 8-SECOND GAPS NOW (12/30, 8:35 PM, Matt: "Why the FUCK is KYLE FUCKING GASS not listed?!?!", then "Yes - go").** He was recognized, but
  lost for 8 s between two sightings (limit was 4). FILL in tools/onscreen/scan.py is 10 (frame to frame); all 23 scanned titles recalculated from
  their own sightings and sent, no rescan. Old ones: data/onscreen-backup-20261230-gap6 on the NAS. S5E22 also got two Kyle Gass cards and has him first.
  Checked over the API at his pause (10:51): Samberg, Lo Truglio, Gass, Fumero. An episode that's already open keeps its old list until it's reopened.

**HIS WISH LIST (12/30, "at some point, not necessarily now"):** apps for Roku, Fire TV, Android (Mac, iOS), casting (built and working in June, not
  tried lately); holiday trailers are DONE. All in ROADMAP.md.

**OFFERED, no answer yet:** "On screen now" + trivia for B99 Season 6 (he's at S5E20 on 12/30, 5:10 PM; S5E21-S6E3 played by themselves overnight, set back to unwatched 5:12 PM at his ask; tools/onscreen/season.py is set to season 5, change
  the number), the two 2009 MythBusters specials, the frame-drop logger on ELKO, frames dropped with a 4K HDR movie.

**Where things are**
- **b96 IS LIVE ON ELKO (12/28 10:27 PM, Matt: "Swap it now!")**: player screen + "On screen now" + subtitle timing. 96/96 hashes,
  episode back at its spot, picture seen. Roll back with C:/NASCinema/renderer-b94-backup. Also on the NAS updater.
- SERVER DEPLOYED (1cc7764), scans loaded for 1074 (Jurassic Park 35mm Open Matte) and 9167 (B99 S5E1).
- MATT ON THE PLAYER SCREEN: "That looks AMAZING!!!!" First count on ELKO: 0 dropped frames in ~30 s of 1080p SDR with the screen used.
  Still to count: a 4K HDR movie. Cameo facts ("he's in Neighbors", Toga #1) stay as they are, his call.
- SCANS: ALL 22 EPISODES OF B99 SEASON 5 ARE DONE and on the server (12/29 12:31 AM; the last 20 in 1 h 54 min, none failed). Only S5E1's
  names were checked by Matt. C:/Temp/nascinema-xray/season.py does a season one episode at a time. Next titles: his pick.
- **MYTHBUSTERS SKIP INTRO 2010-2014: LIVE (12/29, Matt: "Sure").** All 91 episodes, specials included, /api/play gives the right times for
  91 of 91; not tried on the TV yet. Theme = brown Adam + Jamie title shot to the MYTHBUSTERS card's last picture (~38 s). Plan +
  scripts: tools/intro/mythbusters-2010/. The 17 old files are in data/intros/backup-20261229-mb2010. S2012E13 isn't in the library.
- **MYTHBUSTERS 2003-2008 SKIP INTRO: LIVE (12/29, 8:52 PM, Matt: "Yes - go").** 123 of 123 right in /api/play; the 77 old files are in
  data/intros/backup-20261229-mb2003. Old theme (2003-06) ~30-39 s, 2007-08 40-45 s; plan + scripts in tools/intro/mythbusters-2003.
  The whole show 2003-2014 has it now except the two 2009 specials S2009E01 + E02 (files 5264, 5265). Not tried on the TV yet.
- **REAL TRIVIA + CONNECTIONS: LIVE (12/30, just after midnight, server 9f44d52, Matt: "Restart it").** 40 facts sent and checked over the API (Fumero
  name right, the couple 1st and 2nd in S5E15). Not seen on the TV yet by Claude. He didn't know any of the 5 Jurassic Park ones. More titles:
  write a batch in tools/trivia/data, then send.py (no restart needed). How it works + rules: tools/trivia/README.md. First batch: 26
  facts for 16 of B99 season 5's 22 episodes (no good ones for E2-E4, E8, E12, E18), 14 for Jurassic Park (every version). 78 tests pass.
  The navy shading STAYS. Next titles: his pick.
- 12/29 Claude's `git add backend` put 11 old leftover files on public GitHub for ~2 min (LAN addresses, no secrets); removed, now in
  .git/info/exclude. Always add files BY NAME.
- **b97 IS LIVE ON ELKO (12/30, ~12:45 AM, Matt: "Now"):** chapters on the new timeline (one stretch per chapter, gap where LB/RB lands) and "LB RB
  Chapters" in the button row when a title has 2+. 96/96 hashes; seen in the real app with a real mpv on ALPINE first. Roll back with
  C:/NASCinema/renderer-b96-backup. Also on the NAS updater. Test clips for chapters: -map_chapters 1, or ffmpeg keeps the source's own.
- **PICTURE + SOUND LOST mid-episode (12/30, ~11:11 AM), CAUSE NOT KNOWN.** Matt: audio stuttered, then both gone. Measured: the Denon was on TV Audio
  instead of 8K and saw no video from ELKO; mpv kept playing, no Windows errors, no driver reset. SI8K alone didn't bring the picture back;
  house_cinema launch force=True did (driver restart). The Denon also saw no video at the start on 12/29 8:50 PM and 12/30 11:09 AM. After the
  restart it held for 2.5 hours (logged). If he says "it did it again": start /jobs/denon_watch.py in the adms container again (3 h, log beside
  it, UTC) and see which goes first, the signal or the input. On a normal switch to game mode the signal goes first, the input 5 s later.
- WAITING FOR HIS PICKS: one cartoon and one black-and-white movie to try "On screen now" on.
- **After every feature or break: commit, push, update this section, tell him it's ready to compact.** He types /compact.
- This session is NASCinema only. PC Reps, NASRadio etc. have their own sessions.

**"ON SCREEN NOW" (12/28, installed with b96).**
- tools/onscreen/scan.py FILE_ID --server http://SERVER:8400 (on ALPINE; models in C:\Temp\nascinema-xray\models, ffmpeg
  C:\ytdl\ffmpeg.exe): asks the server whose photos to use, reads the file once at 4x speed (Jurassic Park ~32 min, a B99
  episode ~5), sends back only names and times.
- Server: GET /api/player-info/FILE/photos, PUT .../on-screen, kept in data/onscreen/FILE.json (JP = 18 KB); player-info answers
  with on_screen. `seen` = really recognized, `near` = a gap up to 6 s between two sightings (listed after the seen ones).
- App: PlayerInfo.onScreenAt, PlayerUiState.cast (they lead the row and the panel). Looked up when the screen comes up, on a jump
  and on pause; it holds still at cuts so it can be read. No scan = the usual row.
- Seen working in the real app on ALPINE (paused shots of JP and B99). Dropped frames, 4K HDR film, 3 appearances a round with
  other people every time: [0, 8, 0, 0, 0, 14] (film alone [2, 0, 0, 0, 0, 0]). ELKO not measured.
- THE DROPS (8 and 14 in 2 of 6 rounds, 5:08-5:13 PM) DID NOT COME BACK (12/28, 10 PM): 22 rounds of 3 appearances, half with other
  people each time (cast row repainted as it comes up), half with the same people: 0 drops in all 22. So repainting the row is NOT
  the cause, and nothing was changed. 6 of those rounds had 13 busy processes on ALPINE: also 0.
  What was different at 5 PM: other Claude sessions were working ALPINE hard. Bad round 1 began (computed) at ~5:09:24, when one
  started 13 jobs at once; bad round 2 at ~5:13:08, when Windows logged a game starting. The times fit, but NOT PROVEN: processor
  load alone didn't reproduce it, a game (graphics card) load wasn't tried. ELKO runs nothing else. Count there after the install.
  Tools: tools/live-player-test/trace.py (tracer in the test copy), drops.ps1 -Rounds N, ana.py (what each drop lines up with).
- The "freeze" was NOT REAL (closed 12/28, 5:35 PM): the app started 5:07:09 and Claude killed it around 5:07:39. Its first line comes
  after ~40 s. The two "4 minute" waits had ended at once with an error (file not there yet). 10 more runs with a heartbeat
  (tools/live-player-test/repeat.ps1): 10 of 10 clean, 31-36 s each. LESSON: check the clock before calling something stuck.
- Results for the first two titles are ready: C:\Temp\nascinema-xray\onscreen1074.json and onscreen9167.json (that exact body).
**Rules he agreed to:** only titles he picks, one at a time; nothing library-wide until the 14 TB drive is in (UPS got it 12/28
  in La Mirada), then overnight with his OK. Try one cartoon and one black-and-white film before promising anything there.

**X-RAY TRIAL RESULTS (12/28, ALPINE, tools/xray-trial, data in C:\Temp\nascinema-xray)**
- YuNet finds faces, ArcFace w600k_r50 (insightface buffalo_l) compares them with the episode's TMDB photos. CPU only.
- Whole S5E1, a frame every 2 s: 647 frames in 152 s. 1155 faces, 715 named, 440 not (most small or blurry). Cutoff 0.35.
  Of 693 big faces (200 px+) 97 stayed unnamed, the closest ones mostly side views. 23 of the 24 listed people named at least once.
- S5E1: Matt checked the first 12 frames and the 12 lowest scores that got a name: all right.
- Filling gaps (seen before AND after): 10 s is too long (Terry during the title card, Holt during a cutaway). Plan: 6 s, and
  the people really seen go first. The 6 s fills haven't been looked at yet.
- JURASSIC PARK (file 1074, 35mm Open Matte; read once off the server at 4x speed, 32 min, no copy; stills + face numbers kept in
  C:\Temp\nascinema-xray\jp, so re-scoring takes seconds): 3800 frames, 3638 faces. One photo a person: 1231 named, 57% of
  the big faces. ALL of TMDB's photos of each person: 1700 named, 71%, and never a different name than with one photo.
  So use every photo. Leave "(voice)" roles out.
- Tim got 10 frames from photos alone: TMDB's three photos of him are all of a grown man. FIXED by learning from the film
  (learn.py): faces named by the photos (0.35+, 0.1 ahead of the next person, 80 px+) become extra photos of that person, a new
  match needs 0.5 against them and 0.1 ahead of the next person, 3 rounds. 1700 -> 2241 named, 71% -> 83% of the big faces, Tim 151.
- Hidden-name check: 458 sure names hidden, all found again from other parts of the film, none wrong (the easy faces, though).
- MATT CHECKED the 12 shakiest from the photos and the 20 shakiest learned ones on Jurassic Park: all right.
- Times belong to ONE version of a film (the cuts differ). Not tried: animation, black and white, heavy makeup.
- The buffalo_l model is for non-commercial use: fine at home, check before it ships in a public release.

**THE PLAYER UI, as built (12/28)**
- Buttons: any press (up/down, A, skip, chapter) = main screen; it goes 5 s after the last press, stays while paused. Up again =
  panel (up/down move, LB/RB tab, A pause, B close). Down again = Versions when a film has several. X/Y/Menu take it down.
- services/mpv/player_ui.dart (when, fades, handing bitmaps to mpv), player_ui_art.dart (the look, plain canvas, 1920x1080
  units), models/player_info.dart; hooks in player_screen.dart (_startUi, _uiPad, _uiTick) and setPlayerPressHook in
  player_view_native.dart. Overlay ids 20-31. Trailers have no hook: they keep uosc's timeline + the old legend.
- Subtitles step aside: sub-pos 62 (main), 88 + left + 0.85 size (panel). Skip Intro's box hides while the screen is up; its A
  button says Skip Intro instead.
- Server: app/player_info.py + api/player_info.py. Known guest stars (TMDB popularity >= 1.5) before the regulars, small parts
  last. Facts are only dates, credits and "you also have ... on the shelf" (movies, or shows with 10+ episodes: one Family Guy
  episode doesn't prove he has THAT one). Movie openings say month + year only: TMDB's days are off by one or so.
- DROPPED FRAMES, measured on ALPINE with a 4K HDR film: film alone 0, today's uosc timeline + legend 0 in 5 rounds. A full-screen
  bitmap holds mpv up 25-65 ms, so it's small pieces with 1-px gradients that mpv stretches. Painting alone 0, showing alone 0,
  both at the same moment ~1 drop per round: so everything is painted ahead while nothing is up, with a 60 ms gap. After that:
  main screen 5 drops in 10 rounds of 3 (8 rounds clean), panel 1 in 10 rounds of 20 s nonstop scrolling (was 17 in 8).
  NOT MEASURED ON ELKO: do that first after the install (frame-drop-count over the pipe while he presses up a few times).
- Tests: backend 72 (15 new), app 63 (12 new). Not tested: a real controller, ELKO, PGS (picture) subtitles moving.
- Next ideas, not promised: trivia source (Wikipedia), songs (no source).

**How to test the player without touching his TV**
- `test/online_subtitles_test.dart` has FakeMpv + debugSetPlayer / debugPlayerMessage: the real PlayerScreen, a stand-in mpv.
- The real mpv: copy C:\NASCinema\mpv-20261003\mpv.exe from ELKO to a C:\Temp folder on ALPINE (ADMS transfer_file), start it
  with run_desktop, `--config-dir=<repo>/frontend/windows/mpv-config --vo=gpu --focus-on=never --show-in-taskbar=no --border=no
  --geometry=1920x1080+12000+12000 --ao=null` (off his screen, silent) and a small Lua script; `screenshot-to-file x window`
  includes the overlays. Over plain SSH there is no picture (--vo=null still runs the menus). Delete the folder after.
- The whole app + real mpv, off-screen, with dropped frames counted: tools/live-player-test/README.md.
- NEVER run flutter inside the repo folder: it rewrites pubspec.lock and analysis_options.yaml. Use a copy.
- After any launch on ELKO, LOOK at a screenshot: house_cinema said "in front" on 12/28 while the window drew nothing.
- ALPINE builds with tools/beta.ps1: five so far, 2 to 3 minutes each, no freeze (Matt wanted to know).

**Open, waiting on Matt**
- GitHub still shows v0.9.0 as "Latest" though we're at 0.5.0: remove v0.8.0 / v0.9.0 too? (asked 12/28, no answer; nothing
  depends on it)
- Subtitle timing (b95) and a downloaded subtitle following an episode that starts by itself: not seen on ELKO yet.
- His list after this: MythBusters Skip Intro 2010-2014 (the logo scan is DONE, 91 episodes, data/intros/logo-scan/; next is the
  theme length per era, dry run, show him), the frame-drop logger (NOT running on ELKO, its last CSV is only a header: find out
  why), the blank window after a driver restart (needs an ADMS rebuild: ask), "still watching?" (parked).

---

## Builds b91 to b95 (12/27 and 12/28), newest first

**b95 (0.5.0+95): SUBTITLE TIMING WITH THE CONTROLLER (Y, Adjust timing). PUBLISHED to the NAS updater, NOT installed: Matt wants new features to pile up first (12/28). Build and test, but leave new builds off the updater until he says "install it".**
- A strip along the top drawn by mpv (services/mpv/subtitle_timing_box.dart, overlay id 64); the movie plays on. D-pad
  0.1 s, LB/RB 0.5 s, A done, B undo, gone by itself after 25 s. Handled first in player_screen._onPad (_timingPad).
- The delay is kept per subtitle while the player is open (_delays), but the server stores ONE per file (the last one used).
- BUG FIXED: mpv kept the delay when the next episode loaded in place, while the app showed 0. Also: a menu left open
  when the player closed swallowed the first Y of the next movie.
- Tests: app 51 (6 new); the strip was rendered with ELKO's mpv on ALPINE. NOT tested on ELKO yet.
- **NEXT: PLAYER UI PASS. MOCKUP APPROVED (Matt, 12/28: "That looks awesome!!!").** mockups/player-ui/ on ALPINE (html + css + png).
  NEVER commit that folder: the repo is public and it holds a frame of the show and actor photos.
  Decided: logo upper left, clock + "Ends at" upper right, cast row, title, timeline and buttons at the bottom. The cast row
  shows EVERY time the UI comes up, playing or paused ("Who is that guy?"), not only on pause. D-pad up = panel on the right
  with tabs Cast / Did you know / About. Nothing on screen while just watching. Claude's addition: guest stars first.
  Data: TMDB episode credits (cast + guest_stars), person combined_credits for "Also in". No trivia, song or who's-on-screen
  source yet. It has to be drawn by mpv (overlay bitmap, like the home reel's ReelOverlay): prove it drops no frames first.

**b94 (0.5.0+94): THE PLAYER'S ONLINE SEARCH USES THE FULL SCREEN (Matt: the uosc list "doesn't look as nice as the other menu"). LIVE ON ELKO 12/28 1:00 PM (96/96 hashes; backup renderer-b93-backup).**
- Y stays a small uosc list; Search online pauses, hides the native video (playerSetOverlayOpen) and pushes the same
  BpSubtitleSearch the show page uses; then the video comes back at the same frame. This REPLACES b93's uosc results menu
  (-subpick / -subclosed are gone; only nascinema-subtrack and nascinema-subsearch remain).
- Release names are cleaned everywhere (services/release_name.dart), tested on the ten real S4E22 results.
- TESTED ON ELKO by Matt 12/28 1:03 PM ("all working great"): S5E1 paused, real download, sub on, played on, then back to
  the embedded English from Y (seen in mpv.log). Still unseen live: a downloaded sub following an episode that starts by itself.

**b93 (0.5.0+93): SEARCH ONLINE IN THE PLAYER'S Y MENU (movies + episodes; Matt's X press during playback showed the gap). LIVE ON ELKO 12/28 12:51 PM (96/96 hashes).**
- Y now opens OUR uosc menu (services/mpv/subtitle_menu.dart): Off, the tracks, Search online. The search pauses, the
  pick downloads + sub-adds + resumes; B at any point resumes. Messages: nascinema-subtrack / -subsearch / -subpick /
  -subclosed, handled in player_screen._onPlayerMessage. Episodes remember it (onSubtitleDownloaded -> bp_pick_e<id>).
- Tests: test/online_subtitles_test.dart (real PlayerScreen + a fake mpv, Windows only). Also run against the REAL mpv
  (ELKO's build) + uosc on ALPINE with key presses (temp folder removed after).
- NOT tested: on ELKO with a real download. "Adjust timing" still isn't reachable with the controller during playback
  (the Flutter sync bar can't draw over mpv): offer it as the next step if a download is off.

**b92 (0.5.0+92): ONLINE SUBTITLES FOR EPISODES (backlog #7). SERVER LIVE 12/28 12:07 PM (5fd7aca); APP LIVE ON ELKO 12/28 12:24 PM (96/96 hashes, home screen seen).**
- Server: /api/subtitles/{id}/search sent OpenSubtitles nothing for an episode (0 results). Now show TMDB id + season +
  number; shows_scanner.tmdb_episode_numbers maps year seasons (MythBusters, by title + air date) and merged shows
  (Whose Line). Ranking: Blu-ray/WEB over HDTV (reversed when the file itself is HDTV), SDH = +5 tiebreak (was -10).
- App: X on an episode = BpTrackPicker. Picks saved per episode (bp_pick_e<id>); UpNextInfo carries externalSubtitle +
  subtitleTrack so an in-place next episode gets its own. externalSubtitle '' = picked none, don't restore the old one.
- Tests: backend 57 (11 new), app 38 (7 new). Dry run on the real library: MythBusters 237/237 mapped, but 4 pairs of
  episodes land on the same number (4x16, 6x5, 7x18, 7x2), so one of each pair may get the other's subtitles. The 824
  with no number are extras and loose cartoons: searched by name.
- NOT tested: a real download playing in mpv on ELKO, and the in-place switch with a downloaded subtitle.
- **BETAS NO LONGER USE GITHUB RELEASES (12/28, Matt's go; see CLAUDE.md Releases).** b92 is the first one built on
  ALPINE with tools/beta.ps1 (Flutter 3.47.9 in C:\src, everything on the SSD) and published with deploy.sh --beta.
  Matt wants to know whether ALPINE still freezes. The 54 old -bN releases were DELETED 12/28 (Matt); v0.8.0 and v0.9.0 stay, the git tags too.
- ALPINE build: 2 min 54 s, no freeze, 26 GB RAM free throughout. Copy out\ with ADMS transfer_file (scp from ALPINE failed).
- (A real download was tested on ELKO with b94, see above.)
- SEEN 12/28 12:10 PM: house_cinema launch restarted the GPU driver, then opened the app: window 'in front' and full size but
  drew NOTHING (desktop showed). Close + launch fixed it. house_cinema's front check can't see that; a screenshot can.
- MythBusters FilmRise cuts will still be out of sync with any download (speech matching is the fix).

**b91 (0.5.0+91) LIVE ON ELKO 12/27 11:04 PM, and on GitHub + the NAS updater.** 96/96 file hashes match, home screen loaded, episode resumed at its spot. (b90-b92 backups removed 12/28; renderer-b93-backup is the one to roll back to.)
- Seen 12/27 5:50 PM on ELKO: /api/home took over 25 s at startup, so big picture sat on "Could not load the library:
  TimeoutException" for good (one try only) and the controller was dead there. A minute later the same call took 0.7-2 s.
  Likely the SMR drive (sdd ~94% busy, ~365 ms a write, the other three under 2 ms), not caught in the act.
- Fix (big_picture_screen.dart): _load retries every 5 s, one request at a time, never while a page or menu is open over
  home; plain message; A = try now, Start/B = menu. test/home_retry_test.dart: 4 tests, all failed on b90. Suite 31/31.
- Not proven yet: the retry itself on ELKO (needs a really slow start; the NAS answered fast this time).
- Not changed: the TV rows are best-effort, so a slow server can still load home without them until a page is closed.

**Just finished (details in the 12-26 / 12-27 entries below):**
- b88: version reset to 0.5.0, updater compares build numbers only. b89: crash on quit fixed (proven from a minidump).
- b90: home screen holds still under a film (franchise tile's 4 s slideshow = the 1-skip-per-20 s), HDR turns itself on
  for HDR films and comes back after a mid-film close.
- ADMS rebuilt 9:22 PM (movie mode tries the gentle re-handshake before a driver restart). ELKO: Xbox Game Bar
  uninstalled, Logitech Options+ restarted, Tailscale accept-routes off.

**In progress:**
- MythBusters 2010-2014 logo scan: FINISHED 2:55 AM 12/27 -> data/intros/logo-scan/.
  Then: measure each era's theme length from frames, dry run, show Matt, write only on his go. He hasn't tried
  Skip Intro on 2009 yet.
- Frame-drop logger on ELKO: NOT RUNNING as of 12/27 11 PM (restarted 2 AM 12/27, logged nothing; it stops itself after 90+ min of playback + 10 min idle, so
  RESTART it after each film: C:\NASCinema\diag\framedrop_watch.ps1).

**Not proven yet / still broken:**
- Both skip fixes need one more 4K HDR film on b90, opened FROM a franchise tile: expect no 1-per-20 s beat and no
  one-per-second stretch. About one stray skip per 5 min is still unexplained.
- ADMS's "HDR on" line counts wide color as HDR (use mpv.log). Fix = type 15 activeColorMode; needs a rebuild (ask Matt).
- Every Track Manager strip fails while the SSD pool is dead (strip worker stages there). Die Hard waits on it.
- The GPU driver restart still freezes the app; the watchdog reopens it.

**Next / waiting on Matt:** "still watching?" (parked, he's thinking), Skip Intro check on MythBusters 2009, new 14 TB drive.

---

## 2026-12-16 — "picture skips every few seconds": MEASURED, it's mpv dropping frames

- Matt: clockwork skips every few seconds, frame rate matched. Read mpv's own counters over
  the app's IPC pipe (`nascinema-mpv-<ms>`; connect by NAME from ADMS run_command — pipe
  enumeration fails over SSH) during Home Alone 2 (4K HDR DTS-HD, file 1626, ~1:52):
  **frame-drop-count +29 in 30 s (~1/s)**; decoder drops 0, vo-delayed 0; display-fps
  23.976, container 23.976; video-sync=audio, display-sync off, d3d11va, interpolation off.
  Whole-movie average 1955 drops / 6775 s ≈ 0.29/s (so the rate varies).
- So it's NOT TruMotion (the TV can't move mpv's counter) and not the 23.952 clock (that's
  1 frame / 40 s). Matches the Sept 29 embedded-player result (~20 drops/30 s in the app vs
  **0** for mpv standalone or --wid into a non-repainting window → Flutter repaints make DWM
  re-compose). b46's setState fix was never measured — this says it didn't cure it.
- NASRadio's background mpv on ELKO (pipe nasradio-desktop-tv-mpv) is idle, no VO — cleared.
- **A/B RUN (Matt: "do it now", same night), same stretch 1:50:00 (6600 s), 60 s each:**
  plain mpv fullscreen, same args minus --wid → **0 drops** (spdif-dtshd, HDR);
  NASCinema freshly re-played (same app process, NEW mpv + PlayerScreen) → **0 drops**;
  same + video-sync=display-resample → **0 drops** (stayed spdif-dtshd), reverted to audio.
  ⇒ Not "the app always drops": the OLD player (mpv started 22:21, ~2 h in, 1955 drops,
  ~1/s by the end vs 0.29/s average) DEGRADED over time. Next = a watcher logging
  frame-drop-count every 10 s for a whole movie to see WHEN it starts (pause? seek? TV
  input flip / HDR toggle? Up Next? a Flutter animation left running?).
  Gotcha: `house_cinema stop` reset saved progress to 0:00 ("stopped … at 0:00:00").
- **WATCHER RUNNING on ELKO (Matt OK'd, started 2026-12-16 01:40 local):**
  `C:\NASCinema\diag\framedrop_watch.ps1` (hidden powershell, launched via run_desktop) →
  `C:\NASCinema\diag\framedrops-<ts>.csv`, a row every ~10 s while a NASCinema movie mpv
  exists: drop counters, pause/seeking/cache, display-fps, HDR gamma, audio format, focused
  window, CPU deltas + GPU-3D % for app/mpv/dwm (dwm CPU blank = no access). Stops itself
  after 90 min of logged playback + 10 min idle, or 72 h; writes `watcher-exit.txt`. Dies on
  reboot/logoff — restart it the same way. Matt plans the Grinch next (26 min, may be too
  short to degrade). Read the CSV, find where frame-drop-count starts climbing, line it up
  with nascinema_player.log + mpv.log. Delete `C:\NASCinema\diag\` when done (Claude's).
  Correction: Matt means the **Jim Carrey Grinch** (movie 109, file 1186 4K HDR on /movies,
  1:44:56, English SDH embedded, AAC 5.1) — long enough to show the degradation.
- **First watcher data (Home Alone 2 end + credits, fresh player):** 0 drops before Matt's
  pause; every resume = exactly 1 drop, then a trickle ~1 per 25 s (12 drops / ~6 min).
  Matt saw credits "dropping pretty hard" and felt a pause/resume "helped" — mpv's rate was
  the same low trickle before and after, so the visible jumpiness was NOT mpv drops
  (24p scrolling text on OLED, maybe TruMotion state). The ~1/s state hasn't come back yet.
- **Episode subs by hand (B99 S1E1, file 3238, Bluray-1080p, no sub streams):** search in
  the container: `o._query(c, {'languages':'en','parent_tmdb_id':48891,'season_number':1,
  'episode_number':1,'order_by':'download_count'})` → picked BluRay NHI os 7252714 →
  `POST /api/subtitles/3238/download` → mpv IPC `sub-add <url> select` (live, no re-play).
  This is exactly backlog #7 (episode search + picker) — Matt keeps hitting it.
  **Then all of B99 Season 1 (Matt asked):** E2–E22 (files 3239–3259) got BTN BluRay NHI
  subs, saved as `data/subs/<fid>/en-matched.vtt` + `.json {release}`; E1's renamed
  en-7252714 → en-matched. WHY that name: the app only auto-selects a server sub if it was
  picked before on that file or its id is `en-matched` (`player_screen.dart` _wantedSub) —
  a plain `en-<os>` download sits unselected. Proper fix for #7: when a file has no
  English sub stream and the subs habit is on, auto-pick the best English server sub.
  Script pattern (in-container python, stops on first failed download = OS quota) is in
  this session's transcript; re-use for other seasons/shows.
- **Check later:** Grinch 2000 `[SDR Streaming]` copy (file 1185, Dad's Jellyfin copy) is
  1:26:13 vs 1:44:56 and has no subs — possibly truncated. ffprobe/compare before trusting it.
- (original plan) **Next (not while Matt watches, one announced batch):** same file 60 s each: app as-is vs
  mpv standalone fullscreen (same mpv.conf) vs app + video-sync=display-resample (check it
  stays bitstream). If standalone = 0 → find what Flutter paints during playback (suspects:
  b81 snowfall if the home route stays onstage under the player route, poll timers, Up Next
  PIP machinery) — count Flutter frames in a debug build.

## Latest (2026-12-13 evening) — session wrap-up: ELKO black screens, NPM, SDR copies, backlog

**Facts to carry forward (Matt corrected Claude on these — don't get them wrong again):**
- **Matt watches NASCinema ONLY on ELKO.** He can't install the app on the Roku, so the Roku
  channel isn't in use → no Roku work (the "Roku holiday look" item is dropped). At Dad's
  house he uses **Jellyfin** (Dad: Roku soundbar that does HDR10, but the **TV does not**).
  Shop TV = a PC with an RX 580 (could run NASCinema later; RX 580 does 4K HEVC 10-bit HDR).
- **The NAS has a GTX 1050** (Jellyfin transcodes/tone-maps on it). The Oct 26 note above
  saying "The NAS has no GPU" is WRONG.
- **SDR copies stay:** 16 `[SDR Streaming]` files (~162 GB, every one has an HDR/4K twin)
  are what Dad's non-HDR TV plays via Jellyfin. Matt considered deleting; decided to keep
  after the correction. Biggest: Coming to America, Groundhog Day, Ghostbusters I/II, Die Hard 2.
- **Home Alone 2:** the Disney+ copy (cut start + D+ overlay) is being replaced by the media
  Claude; it's registered in `data/upgrade_map.json`, so place_finished.py swaps only that
  copy. Run a scan (`POST /api/scan?wait=false`) after it lands.

**ELKO black screen / no sound (happened twice today) — what's known:**
- Trigger chain: the Denon or TV switches inputs under a playing/paused movie (overnight
  the TV went to live TV; later the Denon was on another input) → no sound. `house_cinema
  reload_audio` (ao-reload) restores sound but the **picture goes black**. During black, the
  Denon reported `SSINFSIGRES I4K24` in **and** `O4K24` out → video reaches the Denon and
  leaves it; the TV blanks it (HDCP-style failure on the Denon→C2 leg, suspected, unproven).
  ELKO's own screenshot showed the movie fine. Input flips, C2 input cycle, Denon
  standby/wake, game→movie re-handshake did NOT fix it.
- **Fix that worked (fast, no reboot):** close NASCinema (progress is saved) → `house_elko
  recover` (NVIDIA driver restart → safe mirror) → `house_cinema launch` (movie mode, then
  opens the app). Full ELKO reboot also works.
- **Rules from Matt:** never switch to game mode unless he says so (no HDR/Atmos/DTS:X/
  TruMotion — a downgrade); don't run reload_audio while he's watching in movie mode
  without warning him it can black out the picture.
- **Real fix (open):** (1) HDMI-CEC is the likely cause of the input flips (also the Oct 17
  flips) — investigate, but turning it off may affect game-mode eARC → Matt's call;
  (2) a gentler no-sound fix that doesn't reopen the WASAPI device (aid off/on + small
  seek) to replace ao-reload; (3) next black screen: read Denon `SSINFSIGRES ?` first.
- After reload_audio, DTS-HD MA dropped to decoded 6ch PCM (lossless for 5.1, but the
  bitstream path should be restored — fresh launch did bitstream fine).
- Rolling end credits looked "jumpy/glitchy" on Home Alone; TruMotion was ON. Likely
  TruMotion artifacts on scrolling text; otherwise the old 24p issue. mpv measured the
  display at 23.952 vs 23.976 (≈1 repeated frame / 40 s). Test on a non-movie night.

**Also done this evening:** NPM host 12 `send_timeout 3600` + Force SSL + Block Common
Exploits (verified). The 12-hour pause test passed (stream resumed, zero curl reconnects).
place_finished.py (TrueNAS cron 4) is HDD-only via `SSD_ENABLED = False`; when the SSD
pool is replaced, flip it back AND remove `NASCINEMA_OFFLINE_DIRS` (see below).
Not yet in the shared memory file (Claude's token expired): the auto-mover + the SSD
replacement checklist — the next session should add them (they're in local Claude Code memory).

**Backlog (Matt-approved order: quick ones first):**
1. ~~Christmas veto list~~ DONE 2026-12-14: Matt keeps all four (Die Hard 2, Lethal
   Weapon, The Night Before, Eight Crazy Nights) — no `_NOT_CHRISTMAS` change, no deploy.
2. Which 7 media files Dec 12's scan removed (unchecked).
3. *Blue Collar Comedy Tour Rides Again* — ffprobe found no tracks (bad file?).
4. Two dead Grinch torrent entries in Transmission (log noise in place_cron.log).
5. ELKO black-screen root cause (above). 6. Credits glitch test. 7. ~~Episode subtitle search +~~ (DONE b92-b94)
   picker for shows. 8. MythBusters `conform_audio.py` (committed as WIP, unfinished).
9. The 312 lost SSD movies (drives/space decision first; pool 90%, 1.22 TB free).
10. **DONE + DEPLOYED 2026-12-14 (789dc47, Matt's go mid-movie; playback never dropped,
    59:03 → 1:00:08; movie 470 now lists only 9101; 1416 → 410, 9101 → 206).** Deploy via
    `sudo systemd-run --unit nascinema-deploy-<ts> bash .../deploy.sh` (nohup fails on the
    NAS: "Function not implemented"); log = `journalctl -u <unit>`. db.py now also
    hides offline MediaFile rows in get_session (tests/test_offline_files.py, proven to fail
    on the old code). /play and master.m3u8 for an offline id now 404 (was 410; both
    instant); /direct keeps 410 (own SessionLocal). Original report:
    movies with a copy on BOTH the dead SSD and the HDD
    still list the SSD file as a version → app picked it → 410. The Night Before (movie
    470): file 1416 `/movies-ssd` (410) vs 9101 `/movies` (206); same label for both.
    Fix: drop offline-root files from the versions/files the API returns (and remote
    `_versions`/`_pick_version`). Workaround used: `POST /api/remote/players/ELKO/play
    {movie_id, file_id, replace}` with the token from the NAS .env (needs sudo to read);
    the ADMS `house_cinema` tool can't pass file_id — worth adding.
**FIXED 2026-12-17 (backend, Matt: "fix it please"): Play on a finished episode opened on
the end credits → Up Next.** Matt fell asleep ~S1E7; B99 auto-played through S1E22 (saved
pos == duration, watched) and into S2E1 (15:08). Clicking S1E7–E22 → Windows app opens mpv
with `--start=<resume_position>` (player_screen.dart:1008, no end guard) → instant EOF →
Up Next. Fix: `stream.effective_resume()` — /api/stream/play returns resume_position 0
when the saved spot is in the last 120 s or ≥95% (same rule as Continue Watching).
tests/test_resume.py. Watched marks from the overnight run left as they are (Matt's call).
App-side end guard on the Windows --start path would be belt-and-braces (next app build).

**b82 (2026-12-17, Matt's go): #12 fix + #11 badge — PUBLISHED (windows 82, android stays
71) and INSTALLED on ELKO (Matt: "install it now"): pause → note pos → zip from the GitHub
release into `C:\NASCinema\update-b82` → backup `C:\NASCinema\renderer.bak-b81` (Claude's;
remove once b82 is accepted) → kill app + its mpv → robocopy /E → `house_cinema
resume_show` (came back PAUSED at the spot → `resume`). Remote reports 0.9.0+82; B99 E7 subs
auto-on after the fresh open. Still to see: an episode rolling in by itself (the #12 path)
+ the badge.** `_loadSubsAfterSwitch` (waits for
mpv `path` = new URL + duration > 0, ≤15 s, logs `subs: loading for file N…` to
nascinema_player.log) and `_showAudioBadge`/`_audioBadgeTick` via mpv OSD (no Flutter
repaint), formatter `lib/services/mpv/audio_badge.dart` + 8 tests. Analyzer clean. **Two
tests were ALREADY failing on main** (big_picture_back_test "Back on home opens the menu…",
hdr_prefs_test "HDR trailers default to Auto…") — proven by stashing the change; not b82's.
UNTESTED on ELKO: verify next-episode subs (B99) + badge at start/pause/not at end.
Gotcha: a tag push starts TWO runs ("Roku lint" + "Release"); poll the **Release** run by
id (`/actions/runs?per_page=10`, name == Release), not "whatever mentions b82" — the
first `deploy.sh --release` 404'd because lint finished first (nothing changed).
**2026-12-18 evening — B99 + 3 movies RELINKED after the media Claude's upgrades (Matt's go).**
Playback error cause: media Claude replaced all B99 `.mp4` with `.mkv` (152/153 eps, S1–S8)
+ It's a Wonderful Life ×2 + A Charlie Brown Christmas; NASCinema still pointed at the old
paths (last scan had been a ONE-movie-folder scan). Full `POST /api/scan?wait=false`
(finished 2026-12-19 05:44 UTC) → episodes added 152 / removed 152,
movies carried 3. Carry-over worked for episodes too: progress + watched + data/subs moved
(next_up S2E4 @ 7:22). New B99 mkvs have embedded English subs. Intros re-detected on the
new S1+S2 files (44/45, pilot none; same times — same cut). Old intro json for the dead
.mp4 ids (3238–3282) are leftovers in /data/intros (Claude's; remove anytime).
**OPEN:** upgrades of SHOW files don't trigger a show scan → links break every time. Fix:
have place_finished.py (or the media Claude) call `POST /api/scan?wait=false` after shows
too, and run find_intros for the affected seasons after a scan replaces episode files.
**DONE 2026-12-22: Skip Intro detection runs BY ITSELF after scans (66a7e33, deployed).**
Detector moved into `backend/app/intro_detect.py`; `scan_shows` queues every (show, season)
that got new/replaced episode files; one daemon worker does one season at a time
(nice/ionice), never redoing a file with intro times; worker never touches the DB (callers
pass the season's files). Every file of an episode gets times now (was first version only).
Per-show settings: `<data_dir>/intros/options.json` = {"3": common (Animaniacs gag),
"21": after 15 (MythBusters FilmRise logo), "23": common (Police Squad gags), "50": skip
(Whose Line)}. Manual: `POST /api/shows/<id>/intros[?season=&force=]`, status
`GET /api/intros/status`, log `data/intros/auto.log`. `tools/intro/find_intros.py` is now a
thin CLI wrapper (copy in /data/tools updated). Verified: B99 S3 queued → skipped 23 in <1 s;
Whose Line refused; Police Squad! 6/6 found automatically (10–30 s windows — gag-heavy
opening, frame-check before trusting). Tests: backend/tests/test_intro_detect.py.
**2026-12-27: XBOX GAME BAR UNINSTALLED on ELKO (Matt's order).** All users, no provisioned copy; background recording off;
ms-gamebar/ms-gamingoverlay links go nowhere (no "get an app" popup, tested). Undo: Microsoft Store. NEXT: confirm on the next 4K
film with the logger (no one-per-second stretch), ideally opened from a franchise tile. Controller pairing: Matt said DROP IT.

**2026-12-27 2 AM CORRECTION: the trigger was XBOX GAME BAR, not Edge.** ELKO's event logs: Game Bar
(Microsoft.XboxGamingOverlay) started 1:05:28.5 AM and loaded its widgets (Armoury Crate, Xbox, Spotify, Edge Game Assist);
Game Assist's Edge came up at 1:05:29; drops began by 1:05:33. Game Bar logged again at 1:10:29 and the drops stopped at
1:10:30. Most likely opened by the controller's Xbox button (asked Matt). NOTE: "open Game
Bar with the controller's Xbox button" is ALREADY off on ELKO (UseNexusForGameBarEnabled=0), yet Game Bar still started, probably
as the controller was switched on. So the real fix is keeping Game Bar from running at all (ask Matt; not done). Controller:
Xbox pad 686CE641E82B over Bluetooth LE via the ASUS USB-BT500 (Intel's own Bluetooth shows Error); it flashes forever at power-on until
pairing mode is entered and left. Theory: it's looking for his Xbox Series X first; double-tap Pair should switch it. TEST: open Game Bar during a film with the logger on, count skips.

**2026-12-27 1:50 AM: second skip source, FIRST GUESS (superseded by the correction above): Microsoft Edge.**
- Rest of Die Hard on b90 (59 min): the tile's 1-per-20 s beat is gone, BUT 1:05:33-1:10:30 AM dropped ~1 frame/SECOND
  for 5 min (about 290), matching the unexplained ~1/s from 12/16. Outside that: about one single per 5 min (9 total).
- Edge relaunched itself hidden at 1:05:29 AM (`msedge --no-startup-window /prefetch:5`, no window). Browsers let hidden
  pages tick once a second and throttle to ~once a minute after 5 minutes hidden, which fits exactly.
- PROPOSED (asked Matt): turn off Edge's Startup boost + "keep running background extensions and apps" on ELKO, then
  watch another 4K film with the logger. The singles every ~5 min are unexplained (asus_framework runs a PowerShell
  every 5 min; the phase doesn't clearly match).
- Die Hard strip (job 8) FAILED at staging, file untouched (28,524,376,890 B): the strip worker's /scratch is
  /mnt/scratch/nascinema-strip = the SUSPENDED SSD pool, so EVERY Track Manager strip fails until that mount moves
  (docker-compose.yml nascinema-strip volumes). Staging on the main pool = heavy writes on the SMR drive, so wait for the new
  drive unless Matt says otherwise. Matt OK'd dropping the 74 non-English subs; keep all 9 English + 4 audio.
- Logitech Options+ agent on ELKO restarted (had used a full core since 12/13).

**2026-12-27 12:51 AM: b90 LIVE ON ELKO mid-film; skips went to ZERO (so far).** Die Hard resumed at 1:10:23 on b90,
real HDR (G2084/P2020): 2 drops in the first 20 s of startup, then 0 in 5 min 19 s (b89, same film, tonight: ~1 per 16-24 s =
~15 expected). CAVEAT: it was started by remote on a freshly opened app, so the Christmas tile was NOT highlighted under it.
Final proof = open a 4K HDR film FROM a franchise tile on b90 and count again. Logger still running. Backup
renderer-b89-backup.

**2026-12-27 ~12:30 AM: SKIPPING - strongest suspect found, b90 building (Matt still watching Die Hard on b89).**
- Die Hard (file 1197, 4K HDR) lost 1 frame every 16-24 s, nearly all at the same phase of a 4.0 s WALL-CLOCK beat (the
  phase stayed put across a pause that moved the film's own phase). Display mode is right: 296.7 MHz, 23.97576 Hz, so
  it is NOT a clock mismatch.
- Paused one at a time, no change (4-5 skips/100 s each): my watchdog + logger, Logitech Options+, 23 ASUS processes,
  DPS, then 77 other user apps at once. Tools: ELKO C:\NASCinema\diag\skipwho.ps1 / skiptest.ps1 / skiprun*.ps1.
- Cause (likely): BpFranchiseTile's 4 s slideshow kept running under the player (Matt opened it from the Christmas
  tile). covered_home_still_test: old code redraws 8x in 20 s while covered, new code 0. NOT yet confirmed on ELKO: the app's
  CPU didn't stand out at the skips. CONFIRM on b90: open Die Hard from the Christmas tile, count skips for 5 min.
- b90 also has both HDR fixes below (app side). ADMS's own HDR status line is still wrong (needs a rebuild).
- After the film: strip Die Hard's 74 non-English sub tracks (Matt OK'd; keep all 9 English incl. SDH, all 4 audio).
- Separate: logioptionsplus_agent on ELKO has burned a full CPU core since 12/13 (320 CPU-hours): restart it.

**2026-12-26 11:20 PM: TWO HDR BUGS FOUND (not fixed yet - Matt is watching Die Hard, 4K HDR, logger running).**
1. Closing NASCinema mid-way through an SDR film leaves Windows HDR OFF: the app turns HDR off for SDR
   (theater_control.dart) and only turns it back on when the player stops normally. The next HDR film then plays
   tone-mapped to SDR. Fix: restore HDR in quitApp / on window close, AND when an HDR film starts with HDR off
   turn it on (today only displays WE switched off are restored, and that memory dies with the app). b89's instant exit
   doesn't run Dart cleanup; not checked whether older builds restored it.
2. The HDR status lies: DisplayConfigGetDeviceInfo type 9 "advanced color enabled" is also true for WCG
   (wide color, not HDR). ADMS house_elko/house_cinema said "HDR on" while the real mode was WCG. The truth =
   type 15 (GET_ADVANCED_COLOR_INFO_2) activeColorMode at byte 32: 0 SDR, 1 WCG, 2 HDR; set HDR = type 16. Check
   hdr_mode.dart (also types 9/10) and ADMS's display script. mpv.log "Queried output ... colorspace" is a good
   independent check (G2084_NONE_P2020 = HDR, G22_NONE_P709 = SDR).

**2026-12-26 11:15 PM: b89 (0.5.0+89) LIVE ON ELKO - quitting ends the process at once.**
- windows/runner/flutter_window.cpp OnDestroy -> TerminateProcess (no engine teardown for the trailers' libmpv to
  race). quitApp also writes %TEMP%\nascinema-quitting; the watchdog leaves the app closed if a crash event is
  within 60 s of it (live on ELKO; that path itself is NOT exercised, there was no crash to trigger it).
- Tested on ELKO: 8 window closes + the Quit menu + a close mid-movie: all gone in ~0.2 s, exit 0, no crash
  events, no leftover mpv. ("HDR still on" was WRONG, see the entry above.) Backup renderer-b88-backup.
- Could NOT reproduce the crash on b88 (7 closes, then ~4 min of rapid ones, 0 crashes): it's a rare race. The
  proof is the minidump + the teardown no longer running, not a before/after.
- Test gotcha: short-lived 0-thread "nascinema.exe" children with no command line appear on a new build (likely the
  antivirus cloning it to scan). Pick the process with a MainWindowHandle.
- Frame-drop logger RUNNING on ELKO since 10:51 PM (C:\NASCinema\diag\framedrops-20261226-225145.csv; stops after 72 h,
  or 10 min after playback ends once 90+ min is logged). Waiting for a full 4K HDR movie.

**2026-12-26 ~11 PM: CRASH ON QUIT, root cause PROVEN from a minidump. FIXED in b89 (see above).**
- Dump: ELKO C:\NASCinema\crashdumps\nascinema.exe.38668.dmp (12/26 4:19:32 AM, b86). Faulting thread = the
  in-process libmpv core thread (media_kit = the TRAILER player, hero_trailer_native.dart), calling its Dart
  wakeup callback -> Dart VM FATAL "GetFfiCallbackMetadata called after shutdown" (runtime_entry.cc; return
  address flutter_windows.dll+0x88979b, matched to the string in the DLL) -> abort (0xc0000409, param 7).
  So the VM was already shut down: the app was QUITTING. Not the GPU, not HDR.
- Why: Quit -> windowManager.close() -> onWindowClose only does MpvController.killSync() (the movie mpv). The
  trailer Player is never stopped, so its thread races the engine teardown. (The updater is fine: it already ends the process hard.)
- Side effect since 12/23: the ELKO watchdog sees Event 1000 and REOPENS the app Matt just quit (4:19:46 AM;
  it then sat open until the afternoon).
- Earlier flutter_windows.dll 0xc0000409 crashes (11/21, 12/14, 12/17, 12/18: all +fb44e9) have no dump. Same
  abort spot, so LIKELY the same bug, not proven (12/17's came 21 s after the frame logger's last playback row).
  12/23 1:47 PM (ucrtbase) was the GPU driver restart: a different bug.
- PROPOSED FIX: on quit (and before the updater's exit) stop the trailer players, then end the process directly
  instead of the normal teardown. Plus the watchdog must not reopen the app when it crashes while quitting.

**2026-12-26 ~11 PM: frame-drop log from 12/16-17 analyzed (8.3 h played, 76 drops).**
- B99 (1080p SDR, 8.2 h, 25 episodes): ZERO drops during normal playback. Every drop was at a resume from pause or
  in the last seconds (Up Next shrinking the picture; the app's GPU use jumps to 10-26%).
- Home Alone 2 (4K HDR, DTS-HD bitstream): only 6 min logged, ~1 drop per 25-40 s the whole time.
- So the player aging over hours is NOT it (3.7 h and 6 h runs stayed clean). Suspect = 4K HDR and/or bitstream audio
  after a pause. The bad state (~1/s) was never captured. NEXT: run the logger through one full 4K HDR movie.

**2026-12-26 9:22 PM: ADMS REBUILT (Matt OK'd) - nothing pending any more.** Live code = file on disk. Now live:
picswap (house_elko movie/music tries game -> 15 s -> mode before a driver restart) + backwait (waits up to
4 min for "NASCinema back up"). Entries below that say "READY, NOT LIVE" for these two are done. Not exercised
for real yet: both only run when the Denon sees no video after a movie/music switch. Ditto the watchdog's
safe-mirror rule (8bcb335), which only runs after a driver restart.

**2026-12-26 7:30 PM: VERSION RESET 0.9.0+87 -> 0.5.0+88 (Matt: "0.5.0 is fine with me"). DONE, on ELKO.**
- Next beta = 0.5.0+89, tag v0.5.0-b89, notes in the TOP `## 0.5.0 - 2026-12-26` CHANGELOG section (an older
  `## 0.5.0 - 2026-09-24` exists further down). The build number never goes down. Old v0.9.0-* releases kept.
- The updater compared the VERSION first despite README/CLAUDE.md/release.yml saying build only: fixed
  (UpdateService.isNewer + update_service_test). deploy.sh's "lowest platform" pick had the same flaw: fixed in
  the repo and on the NAS (backup deploy.sh.bak-20261226-buildonly).
- Published to the NAS (windows 0.5.0 b88, android still 0.9.0 b71). ELKO installed by hand, 96/96 file hashes
  match, NASCinema left closed (not yet opened on b88). Backup C:\NASCinema\renderer-b87-backup.
- An Android app still on b71-b87 would never see 0.5.0 (old compare); Matt says ELKO is the only install.

**2026-12-26 late (light work while the NAS is busy):**
- **ADMS (READY, rides the pending rebuild):** _elko_picture_check now waits up to 4 min (was 80 s) for
  "NASCinema back up", since the watchdog can wait up to 3 min. Backup adms_mcp.py.bak-20261226-backwait.
  PENDING REBUILD now carries: picswap (house_elko re-handshake before driver restart) + backwait.
- **October subtitle TODOs checked:** (1) timing adjuster EXISTS: subtitle menu -> "Adjust timing" opens the
  sync bar (-0.5/-0.1/+0.1/+0.5, Reset, Done), saved per file; NOT verified with the controller in Big
  Picture (test next time Matt watches with subs). (2) remember a downloaded sub as default: DONE (22f99fe).
  (3) Track Manager "check subtitle timing"/drift map: NOT built (only a PAL-drift penalty in subtitle search).
- **ROADMAP refreshed** against CHANGELOG: 33 -> 51 ticked, "where we are" line added (Phases 1-4 largely
  done; current = Phase 9 + polish). Partials annotated, not ticked.
- Releases: last GitHub release = v0.9.0-b87 (12/26 2:17 PM PST); last non-beta version tag = v0.9.0 (9/26).

**2026-12-26 night (Matt: "Go on all"):**
- **ELKO Tailscale accept-routes OFF** (`tailscale set --accept-routes=false`): before, 192.168.0.0/24 (advertised
  by truenas-scale) won on metric 5 vs 281, so every NAS stream went through the tunnel. Now the NAS route is
  Ethernet 3; backend HTTP 200 from ELKO; tailscale still up. ELKO loses the shop subnet (pc-reps-firewall
  192.168.1.0/24) - not needed there. Undo: --accept-routes=true.
- **b87 confirmed on ELKO**, NASCinema left closed. Matt had already pressed Download & Install on the old box at
  2:46 PM (exe stamped then); my quiet re-install was the same build. b86 backup: C:\NASCinema\renderer-b86-backup.
- **MythBusters 2010-2014 logo scan STOPPED (since rescheduled)** (by me): NAS IO pressure 53-62% from something else (main pool
  nearly idle, other services restarting); my one-frame grab waited 16 s+. Rerun when quiet:
  `docker exec -d nascinema sh -c 'for s in 2010 2011 2012 2013 2014; do nice -n 19 ionice -c3 python /tmp/logo_season.py $s; done'`
  (/tmp/logo_season.py is also tools/intro/mythbusters_logo_scan.py). Nothing written for 2010+.
  -> SCHEDULED one-shot: systemd timer mb-logo-scan-20261227b on NASHOST, Sun 12/27 2:30 AM (after the 1:15 night
  shift; ~6 other Claudes use the NAS by day). Results copied to data/intros/logo-scan/logo_<season>.out + ALLDONE
  (Watchtower recreates containers Sunday 4 AM, wiping /tmp). Read-only; then measure theme lengths + dry run.

**2026-12-26 evening:**
- **ADMS rebuilt 2:41 PM** with the _cinema_ready full-swap fix (#4) - live.
- **Watchdog: never relaunch during the safe mirror** (both LG TV + DENON-AVR audio endpoints) - live
  3:44 PM, commit 8bcb335. Real run 2:43 PM had relaunched after 27 s mid-mirror.
- **READY, NOT LIVE (needs another ADMS rebuild, Matt's OK):** _elko_picture_check (house_elko movie/music)
  tries game -> 15 s -> mode re-handshake before the driver restart, skipped if a game switch happened
  < 90 s ago (_ELKO_LAST_GAME). Backup adms_mcp.py.bak-20261226-picswap.
- Matt: "I thought I said DON'T start NASCinema?" - house_elko movie restarted the driver, the watchdog
  relaunched the already-open app onto the TV. Memory dont-start-nascinema-means-off-screen.
- **MythBusters Skip Intro by LOGO CARD - Season 2009 WRITTEN (Matt OK'd):** tools/intro/mythbusters_logo_scan.py.
  Logo found 20/20 regular eps (0.94-1.0), specials E01/E02 none (0.66). Theme starts 40-42 s before the logo
  (frames checked E08/E12/E21). Wrote 21 intros [logo-40, logo+1.5], method "logo_card"; old 8 files backed
  up in data/intros/backup-20261226-mb2009. /api/play/5275 (E12) -> intro 47.5-89.0 OK. Auto-detection
  never overwrites existing files (no force). NEXT: Matt tries a few 2009 eps; then 2010-2014 the same way
  (scan, measure each era's theme length from frames, dry run, ask). 2011-12 logo card has a different
  background (score ~0.87, verified real); 2013's theme is short (logo ~3 s after the teaser).

**2026-12-26 afternoon (Matt on the Roku, NASCinema idle):**
- **#2 DONE in code, b87 building:** friendlier update box (library_screen.dart UpdateDialog rewrite +
  services/update_notes.dart): headline, build + size, only unseen What's-new lines (headline + first
  sentence; newest 3 + "N more" when nothing stored), "closes, updates, reopens ~1 min", Update now (A,
  focus ring) / Not now. Seen keys in shared prefs `update_seen_notes` (marked on install + whenever up to
  date). 22/22 frontend tests; test_preview/ renders build/preview/*.png with real fonts (run with
  --dart-define=FONT_DIR=<flutter>/bin/cache/artifacts/material_fonts). NOTE: b86 shows the OLD box for b87;
  the new box first appears for b88.
- **#4 READY, NOT LIVE (Matt: "don't restart ADMS yet"):** ADMS _cinema_ready: "movie mode already set" +
  Denon no video -> full game->15 s->movie re-handshake instead of re-running "movie" (a no-op that always
  fell through to the driver restart). Driver restart stays as the fallback inside house_elko's picture
  check. Backup adms_mcp.py.bak-20261226-fullswap. Needs the ADMS rebuild WITH Matt's OK.
- **#3 Skip Intro night shift (12/25 01:15-01:37):** queue emptied; MythBusters 2006-2014 = 24 new
  chromaprint intros + ~109 logo starts. Frame check of 3: 1 right (theme ending on the logo), 1 partial
  (logo + chalkboard title only), 1 WRONG (skips the "coming up" teaser). Matt: MythBusters episodes all
  differ - he wasn't sure how to handle it. Nothing changed yet; options to propose: hold the 24 (move, not
  delete) and/or a MythBusters rule "segment must end on the MYTHBUSTERS logo card". Night 12/24 did
  nothing (ended in 5 s with 15 left - unexplained).
- **#1 "still watching?" PARKED** - Matt is thinking it over. My proposal: keep playing (no creepy
  silence) but don't mark auto-played episodes watched after 3 with no input; offer "you dozed off - pick
  up at SxEy?". (Christmas night B99 auto-played S4E3..E13 until 3:48 AM.)

**BUG FOUND 2026-12-24 ~11:35 PM: NO AUDIO after the 11:27 watchdog relaunch.** The watchdog reopened
NASCinema (23:27:05) WHILE _elko_picture_check was still redoing movie mode, so mpv opened its exclusive
WASAPI/spdif output on the half-rebuilt HDMI audio endpoint: app said spdif-ac3, Denon said STEREO/silence.
Fixed live (Matt OK'd): pause (1:14) -> Stop-Process -> house_cinema resume_show S4E2 -> Denon DD+ (SSINFAISSIG 03),
picture 4K24 held. Did NOT use reload_audio (blacked out the picture twice 12/13).
FIXED 11:33 PM same night (Matt: "Fix it now?"): watchdog WaitSettled - after a GPU restart it relaunches only
once the GPU restart is >=30 s old AND the signature (audio endpoints + NVIDIA res@Hz + GPU start) has been
unchanged 20 s (max 3 min); if ADMS already reopened the app it skips the launch but still fronts + resumes.
Deployed to ELKO (backup nascinema-watchdog.ps1.bak-20261224), parse 0 errors, pure ASCII, Signature tested
live (586 ms). NOT yet exercised by a real driver restart (that interrupts playback) - test with the room ON
and Matt's OK. Possible side effect: ADMS picture check's 80 s "NASCinema back up" wait may now say "not back
yet" if the settle takes longer - check the message on the first real run.
(Original TODO: watchdog must wait for the display/audio to settle before relaunching (e.g. a NO-RELAUNCH flag
file ADMS writes during _elko_picture_check / house_elko and clears after, or wait for the Denon HDMI audio
endpoint to be stable) - then re-test with the room ON.

**WORKED FOR REAL 2026-12-24 11:27 PM: movie-mode no-picture fix + watchdog, end to end.** Room was off,
house_cinema launch -> Denon saw no video -> driver restart WITHOUT closing NASCinema -> app froze (b86 too,
as expected: no Flutter fix for GPU loss) -> watchdog relaunched + front in 15 s ("NASCinema back up") ->
Denon 4K24. 0 crash events, 0 dumps. Also happened 5:40 PM (app wasn't open then). PATTERN: twice today the
Denon saw NO video on the first movie-mode check after the room had been off - worth a look later (maybe
wait longer for the HDMI handshake before calling it "no video").

**b86 INSTALLED ON ELKO 2026-12-24 7:54 PM (Matt asked; he skipped the update box by accident).**
Manual install like the app's updater: /api/update/download/windows (37,302,306 B) -> robocopy over
C:\NASCinema\renderer; backup of b85 = C:\NASCinema\renderer-b85-backup (107 files). flutter_windows.dll
21,273,088 B (Aug 19) -> 21,289,472 B (Oct 29). Relaunched, in front, responding, no crash event.
WER LocalDumps ON for nascinema.exe: minidumps (DumpType 1), max 10, C:\NASCinema\crashdumps.
FOLLOW-UP: the update box shows the WHOLE 0.9.0 changelog (a wall of text Matt skipped past) - show only
what's new since the installed build.
(History: b86 = Flutter 3.47.1 -> 3.47.9, Matt OK'd.) release.yml pin only
(+ pubspec 0.9.0+86, CHANGELOG line). Why: 3.47.6 "Windows production apps hang" fix (flutter#192513),
3.47.2 external-texture paint crash on Windows (#190774). 3.47.8/.9 not in the Flutter changelog yet;
3.50.4 is current stable but we stayed on the 3.47 patch line. ALPINE's local Flutter is still 3.44.1
(builds are GitHub-only). Tag v0.9.0-b86 pushed, Actions run 51503675991. Next: deploy.sh --release
v0.9.0-b86 on NASHOST, install on ELKO ONLY after Matt finishes watching (he's on B99), then WER
LocalDumps for nascinema.exe on ELKO (also after he's done).

**DONE 2026-12-23 evening: display-switch test with the room ON (Matt home, OK'd) - ALL PASSED.**
NASCinema pid 32260 (up since 14:28) survived every switch, no Event 1000, watchdog never fired:
idle game->movie->game (screenshots animating, Denon 4K24 in movie), then Wild Hogs PAUSED game->movie
(paused frame shown, not grey; unpaused muted -> frames moving). So a plain mode switch does NOT kill or
freeze the app; only a GPU driver restart does (watchdog covers that). Wild Hogs stopped + marked
unwatched, Denon unmuted afterwards.

**DONE 2026-12-23 15:20: movie-mode picture fix no longer closes NASCinema (ADMS, Matt OK'd + rebuild OK'd).**
`_elko_picture_check` in ADMS adms_mcp.py (backup `.bak-20261223-watchdog`): when the Denon sees no video
it now restarts ELKO's NVIDIA driver WITHOUT closing NASCinema first, and playing/paused no longer blocks
the fix; the ELKO watchdog relaunches + resume_last puts the spot back (paused stays paused). Afterwards it
waits up to ~80 s and reports "NASCinema back up" or "not back yet, check watchdog.log". Rebuilt 15:20,
container healthy, new code confirmed inside. Not yet exercised for real (needs a no-picture event).

**DONE 2026-12-23: crash/freeze-proofing NASCinema on ELKO (Matt: "NASCinema should not be
causing ANY crashes whatsoever").** Measured first:
- GPU driver restart with the app idle on HOME → **crash**: ucrtbase.dll 0xc0000409 (Flutter's
  fatal-log abort() → fail-fast). With a movie PLAYING → the app survives but its window
  **freezes grey** (audio/mpv keep going). Plain display switch: inconclusive (TV/Denon off =
  no screens to switch to) — re-test with the room on.
- Research (background agent, sourced): NO Flutter release recovers from GPU device loss on
  Windows (flutter#124194 open since 2023, #198615 Dec 2026 white window, #198127 dup);
  Impeller (default since 3.47) still runs on ANGLE/D3D11, same behaviour; Skia too. The
  community `windows_gpu_recovery` plugin (v0.1.0, unmaintained) only catches ACCESS
  VIOLATIONS — a fail-fast 0xc0000409 can't be caught by any handler. Realistic fix =
  relaunch + resume. Worth doing later: Flutter 3.47.1 → latest 3.47.x (3.47.2 fixed "external
  textures on Windows can crash", maybe media_kit-related) and WER LocalDumps for
  nascinema.exe to see what calls abort().
- **Backend 9ea1e1a:** `_last` remembers each player's last PLAYING/PAUSED status across
  disconnects (idle from the same socket session clears it; a relaunched app's first idle
  doesn't); `POST /api/remote/players/{p}/resume_last` waits for the app to reconnect, writes
  the last position −3 s as the resume point, replays that movie/episode file, re-pauses.
- **ELKO watchdog** (repo copy `tools/elko/nascinema-watchdog.ps1`, bec131a): installed at
  `C:\NASCinema\watchdog\`, scheduled task "NASCinema Watchdog" (at logon, matth, conhost
  --headless), log `watchdog.log`, remote token `remote_token.txt` (ACL matth:R).
  (1) app gone + Application Error 1000 for nascinema.exe → relaunch → front → resume_last;
  (2) GPU `DEVPKEY_Device_LastArrivalDate` changed while the (older) app is still alive 8 s
  later = frozen window → restart → resume. Normal quit / Stop-Process = no 1000 event = left
  closed. Max 3 relaunches / 10 min. Gotchas: a `Global\` mutex needs elevation (use
  `Local\`); PS 5.1 reads BOM-less UTF-8 as ANSI → em dashes broke parsing (keep it ASCII).
  LIVE-TESTED: Wild Hogs at 6:07 → driver restart → restarted + resumed at 6:07 in ~14 s,
  picture confirmed by screenshot; intentional close → stayed closed. Wild Hogs progress reset
  to 0 afterwards.
- Next (needs Matt): with the watchdog in place, ADMS's picture-check no longer needs to close
  NASCinema before a driver restart (and could fix the paused case too) — ADMS change +
  rebuild = ask first.
**2026-12-23 afternoon (Matt at work, "go" on the quick batch):**
- **Frontend tests 14/14 pass** (d949fc7) — both failures were TEST problems, measured:
  big_picture_back_test never mocked SharedPreferences, only advanced fake time while the
  menu path does real I/O (settle() = frames + runAsync in turn), and left the app-lifetime
  RemoteControl heartbeat running (RemoteControl.stop() at teardown); hdr_prefs_test assumed
  a non-Windows/SDR host (now compares with displayHdrActive()). App code untouched.
- **"7 removed" (Dec 12 scan): names NOT recoverable** (scan logs only a count; logs gone
  with redeploys). Orphan trailer caches (7 movie ids with no movie row) built up over
  months: Braveheart, Jurassic World: Rebirth, The Mask (re-added Oct 13 as id 1439), Star
  Wars: The Mandalorian and Grogu, Spider-Man: Brand New Day, ids 125/126 (Jun, unnamed).
  Braveheart + Jurassic World: Rebirth: NOT lost — Matt moved them to ALPINE
  `D:\Movies Archive\` to make room on the pool (not a NASCinema library folder). Orphan subs folder 9054 (Avengers: Infinity War, empty). Suggest:
  make the scanner log removed paths.
- **"game→movie closed NASCinema" = Flutter ENGINE crash on GPU device loss**: ELKO's
  Application log has APPCRASH/BEX64 in `flutter_windows.dll` at the same offset (fb44e9)
  for NASCinema 0.9.0.81/.82/.84, and NASRadio (also Flutter) crashed in flutter_windows.dll
  (c0000005/c000041d) at the same moments (Dec 21 04:27, 08:24). Known Flutter limitation:
  a DXGI device-removed / display change can't be recovered (flutter/flutter#124194) →
  white window or crash — same root cause as the old "white window after a swap". Options
  (Matt to pick): close the app (when idle) before every mode swap and reopen after (ADMS
  change + rebuild — ASK first), or evaluate the community `windows_gpu_recovery` plugin.
- **ELKO streams via TAILSCALE, not the LAN**: Tailscale `RouteAll: true` (accept-routes)
  → route to 192.168.0.248 = Tailscale (metric 5) over Ethernet (25); every movie goes
  through WireGuard via the NAS subnet router. Fix = `tailscale set --accept-routes=false`
  on ELKO (same lesson as FRAMEWORK-MINT, Nov 23) — asked Matt (ELKO would lose Tailscale
  routes to other subnets, e.g. the shop's).
- **Night shift for Skip Intro**: `apps/nascinema/night_intros.py` + TrueNAS cron job **10**
  (01:15 PST, flock). Works through `data/intros/night_queue.txt` (MythBusters 2003–2014,
  then Animaniacs 6–8) one season at a time; stops when any pool disk's write wait > 1 s
  (sampled 5 s via `zpool iostat -vl`), after 05:30, or on errors; log `data/intros/night.log`.
  Disk check tested live: sdd was at 4000 ms that afternoon → it would have stood down.
**KILLED 2026-12-23 ~19:50 UTC (Matt: "kill the MythBusters thing right now. It's bogging
down the entire NAS"):** the queued detection run (Animaniacs S1–8 + MythBusters 2003–2014,
`wide`) was stopped — pkill fpcalc + `docker restart nascinema` (queue/worker are in-memory,
so the restart wiped them). sdd went from 1–10 s waits back to ms. How far it got: see
data/intros/auto.log. `wide` fingerprints EVERY file of a season even to fill one gap, which
on this pool (90% full, SMR sdd) is too much I/O. Do NOT re-queue whole shows; if resumed:
Matt's OK first, one season at a time, when nobody is using the NAS.
**DONE 2026-12-23 (Matt: "Go ahead", while at work): FilmRise logo auto-skip + whole-season
detection.** Backend f112438 (deployed): intro_detect `logo` option → `logo_end()` finds a
clip every file OPENS with (starts ≤1.5 s, 3–30 s) → `<file_id>.start.json`; `/api/play`
returns `start_at` (0 = none). `wide` option compares each episode with EVERY episode of the
season (segment-split Animaniacs reboot; MythBusters' drifting intro). options.json now
{"3": common+wide, "21": after 15 + logo + wide, "23": common, "50": skip}. App **b85
(74482a6) INSTALLED on ELKO** (backup C:\NASCinema\renderer.bak-b84): `_pastLogo()` — a start
inside [0, start_at) begins at start_at for fresh play, "start over", the non-Windows resume
seek and the Up Next in-place handoff (was hard-coded 0); later resume points and version
switches untouched. Relaunched with NASCinemaLaunch only (not movie mode — TV/Denon stayed
off), server shows "App: connected". Queued (POST /api/shows/3/intros and /21/intros) at
~19:20 UTC: Animaniacs S1–S8 then MythBusters 2003–2014 — check `GET /api/intros/status` /
data/intros/auto.log, then FRAME-CHECK MythBusters samples (and a few start_at values).
Notes: (1) the deploy stalled ~150 s: the old uvicorn waited on ELKO's home-screen trailer
connections, and the new one sat in `D` state (ZFS wait) while sdd had 10 s write waits —
not a code fault. (2) ELKO's requests reach the NAS from its TAILSCALE IP (100.86.35.59)
even though server_url is the LAN IP → ELKO probably routes 192.168.0.0/24 via the NAS
subnet router (accept-routes) — untested; check if streaming ever acts up. (3) Two Flutter
tests already FAIL on main without b85's changes (verified by stash): big_picture_back_test
("Back on home opens the menu…") and hdr_prefs_test ("HDR trailers default to Auto…").
**IN PROGRESS 2026-12-22: Skip Intro for MythBusters (show 21) — NOT done.** First plain run
matched the **FilmRise logo at 0:00** (~12 s, identical on every file) instead of the theme
→ run stopped; its 34 bad intro jsons (ids 5141–5174) deleted (the id range 5140–5199 also
holds one Daredevil file, which never had an intro json — nothing else touched). New
`--after N` (3e0b355; also fixes option values being parsed as seasons) skips the first N s.
With `--after 15`: **season 2003 = 0/11** — early openings have the narrator previewing that
episode's myths over the theme, so no shared audio ≥8 s (frame at 0:40 = the Jamie/Adam
arms-crossed opening). Testing 2009 (`--after 15 --only 2,3,4`, log run-mb-2009-test.log)
was crawling at ~150 s per fingerprint (SMR drive sdd) — check the log; if 2009 matches,
run the later seasons with --after 15 when the pool is calm and frame-check a few.
**DONE 2026-12-22: Skip Intro for classic Animaniacs (show 3) S1–S5 — 97/99, gag line
KEPT.** New `--common` flag (ca4075b): keep only the overlap an episode shares with every
neighbour that matched (within 20 s of the longest), so per-episode variations (Animaniacs'
gag couplet; a Simpsons couch gag) stay OUT of the skip — Matt: skipping them would be
"like skipping the Simpsons intros and missing the couch gag". Without it, the
longest-match rule took ~67 s (gag included when a neighbour shared it); with it ~60 s.
Run: `find_intros.py 3 1 … 8 --force --common` (log run-animaniacs-common.log). The 2
misses are real: S1E65 = "The Warners' 65th Anniversary Special" (TMDB title "I Got Yer
Can"; frame: "An Animaniacs Special Presentation"), S4E1 One Flew Over the Cuckoo Clock
starts with a cartoon, no theme in 7 min (probe: data/intros/check/probe.py SHOW S:E…).
**Seasons 6–8 = the 2020 Hulu reboot, split into SEGMENTS** (each TMDB "episode" is one
segment) → S6 0/42, S7 2/21 before the run was STOPPED (the SMR drive crawled again,
~1 file / 2.5 min). TODO: a "compare against the whole season" mode for segment seasons,
run when the pool is calm. Specials folder not run. Whose Line: Matt says it has no intro
worth skipping — don't run it.
**DONE 2026-12-22: Skip Intro for The Office (show 46) S1–S9 — 190/194.** Detector fix
6f64a7b: try every neighbour and keep the LONGEST match (it used to stop at the first ≥8 s
one → partial intros, S3E11–18 got 11–16 s). Run: `find_intros.py 46 1 … 9 --force`
(log /data/intros/run-office-v2.log; container copy backed up as find_intros.py.bak-20261221).
Full theme ≈32 s; S3E12/14/16/17 ≈21 s on every partner (genuinely shortened opening).
S1E1/S2E2 etc. start AT the theme (no cold open) — verified by frame grab (Rainn Wilson
credit at 0:15). The 4 "NO INTRO FOUND" (S7E10 China, S8E14 Special Project, S8E19 Get the
Girl, S9E13 Junior Salesman) are SHORT openings: 6.2–13.4 s shared audio, under the 8 s
minimum or only matching 3 episodes away; frames confirmed theme montage (Penn Paper tower,
"Scranton Welcomes You", Dunder Mifflin dock). Written by hand (`method: chromaprint-manual`,
probe: data/intros/check/probe_misses.py) → **194/194**. Possible detector tweak: partners
±3. Season 00 (specials) not run. The run crawled for a while
because the pool's SMR drive (sdd) sat at 100% util with 0.7–12 s write waits at ~90% full.
**DONE 2026-12-21: Skip Intro for B99 S3–S8** (Matt hit S3E1 with no button; detection had
only ever been run for S1+S2). `find_intros.py 7 3` then `7 4 5 6 7 8` (nice 19, in the
container; logs /data/intros/run-b99-s3.log, run-b99-s4to8.log): S3 23/23, S4 22, S5 22,
S6 18, S7 13, S8 10 = 108/108 with an intro (18.9–19.8 s), no misses. The whole show now has
it. (Auto-detection after scans: DONE 2026-12-22, see top.)
**DONE 2026-12-21 (Matt: "when are you gonna fix this… every single time?", said go):**
the FOCUS fix and BAKED-IN TruMotion are live in ADMS (adms_mcp.py backup
`.bak-20261221-moviemode`, rebuilt detached ×2) + ELKO `front_app.ps1` (backup
`.bak-20261221`). front_app.ps1 now: Esc only if SearchHost/StartMenuExperienceHost/
ShellExperienceHost is foreground → Alt tap → SetForegroundWindow → verify → up to 3×, and
prints `app in front: True/False (tries N, esc N)` (tested: Start menu open → esc 1 → True).
`_cinema_ready` (launch/play/resume_show) now ALWAYS runs it (also when the app was already
open — it used to skip) and reports `App: in front ✅` or a ⚠️ line; then `_cinema_trumotion`:
after a real game→movie swap the popup is ALWAYS sent, last; with no swap it reads HDMI_2's
label (`tv/getExternalInputList`) and only pops it if the label isn't "Denon AVR".
**DONE 2026-12-23 (Matt: "Yes please", + "Music and Game modes should get the same
treatment, minus the TruMotion"): PICTURE CHECK + AUTO-FIX in every mode switch** (ADMS
backup `adms_mcp.py.bak-20261223-picture`, rebuilt detached). `_room_picture()` polls Denon
`SSINFSIGRES ?` for the input format (≤25 s; '' = '---' no video; None = Denon didn't answer
→ never act on a guess). `house_elko` movie/music/game end with `_elko_picture_check`: no
picture → if NASCinema is playing/paused: "NOT FIXED", asks Matt (never closes it); else
close NASCinema → `_elko_recover()` (NVIDIA driver restart) → redo the mode → check again →
"STILL no video" points at the Denon power-cord pull (Oct 3) / ELKO reboot. Game mode
bypasses the Denon, so its only witness is ELKO's own "LG TV lit" report (weaker; the C2
refused webOS queries that night, so no TV-side signal check yet). `_cinema_ready`: when
movie mode is "already set" it now checks the picture too (8 s) and redoes movie mode if
none; the automatic reload_audio after a swap is REMOVED (Dec 13 black-screen trigger) —
it just says "if there's no sound, say so". Tested in-process with fakes (5 scenarios) and
LIVE 2026-12-23 08:45: Denon+TV were off → woke → "already set" → no video → driver
restart → redo → ✅ 4K24 → app in front → TruMotion popup. (Claude's check woke the room
unasked — expected it on.) Still open: the "game→movie killed the app" bug.
**DECIDED 2026-12-20 (Matt):** movie mode = option 1 — switch → verify SSINFSIGRES → only if
no picture: close app (spot saved) → recover → movie → verify → reopen + FOCUS; the
sledgehammer stays available on demand. **Bake the TruMotion popup into every movie-mode
swap** (Matt: "should just be baked in") — it's a webOS alert Matt still has to OK (the
setDeviceInfo relabel only runs from the alert button); send it LAST, after the picture is
verified. **Focus bug must be FIXED** (Alt tap + SetForegroundWindow + verify foreground
after every remote open). Pending Matt's OK: test on the TV while he's at his dad's +
the detached ADMS rebuild.
**TOP PRIORITY (Matt, 2026-12-19): the movie-mode switch is "a fucking mess"** — he
usually waits 15–20 min of "No Signal" for it to work (has a Claude switch it while he
eats). Plan pitched: (1) make `house_elko movie` VERIFY the picture (Denon SSINFSIGRES
I/O = 4K24) and escalate on its own — re-handshake → driver recover → retry — within a
time budget, reporting exactly what it saw; (2) log every attempt (timestamps, Denon
signal, ELKO display state, NVIDIA/HDR events) to find the real cause (HDMI handshake /
EDID / HDCP on the ELKO→Denon 8K leg?). Remember the Oct 3 fix: Denon power-cord pull.
**TODO (Matt, 2026-12-19): app opened remotely doesn't get focus.** After `house_cinema
resume_show`/launch the app played but the TASKBAR stayed up; Matt's A press opened the
Start menu (SearchHost had focus) and he was stuck with no keyboard. Fixed live with
run_desktop: Esc (only while StartMenu/SearchHost is foreground) → Alt tap →
SetForegroundWindow(nascinema MainWindowHandle) → foreground = nascinema. Make that the
last step of every remote open (house_cinema launch/play/resume_show) and verify the
foreground afterwards; front_app.ps1 still lacks the Alt tap (noted Oct 26). Also seen
Dec 17 (Bitwarden in front after a relaunch). Dec 20 (×2): after a `recover` +
`house_cinema launch`, foreground = explorer / **SearchHost**; with SearchHost up, Alt tap +
SetForegroundWindow returns FALSE — Esc first (only when StartMenu/SearchHost/Shell host is
foreground), then Alt + SetForeground → True; loop up to 3× and verify. Seems the driver
restart leaves Windows' search/Start focused.
**No-picture-in-movie-mode keeps recurring (Dec 18 ×2, Dec 19):** settings all correct but
Denon `SSINFSIGRES I --- / O ---` (no video from ELKO; audio OK). Dec 18: game→movie
re-handshake fixed it both times. Dec 19: re-handshake did NOT; `house_elko recover` (NVIDIA
driver restart, Matt OK'd — flashes the screen) + `house_elko movie` → I4K24/O4K24. Order to
try: read SSINFSIGRES → re-handshake (close/check NASCinema first) → recover (ask first).
Dec 19 #2 — clean TRIGGER data point: Matt paused S2E2 (7:09), switched inputs, left for
hours, came back to ELKO → Denon I ---/O --- while ELKO still claimed DENON-AVR 4K24 HDR.
Close app → recover → movie → I4K24/O4K24 → resume_show (first try timed out, app never
started; second worked). Suspect: ELKO/NVIDIA never re-trains the HDMI link (or HDCP)
after the Denon switches away and back; a driver restart forces a fresh link. Unproven.
New B99 mkvs = Dolby Digital audio → spdif-ac3 bitstream (not AAC any more).
**Dec 20 CONTROLLED TEST (Matt's idea): input swap alone does NOT bring video back.** State:
ELKO left in movie mode overnight (paused, everything off), Roku used in the morning (Denon
SIBD, I4K60). Sent only `SI8K` → SSINFSIGRES I ---/O --- at +5/+15/+30 s (audio fine).
Then close app → `recover` → `movie` → I4K24/O4K24. So: after the Denon leaves ELKO's input,
ELKO's link never comes back on its own; driver reset is the only proven fix (Matt: "the
sledgehammer method is literally the only thing that works"). Design agreed-ish: movie mode
= switch → check SSINFSIGRES → if ---, close app (spot saved) → recover → movie → check →
reopen app + focus. (Matt floated "refresh in all modes"; Claude suggested refresh only
when the check fails — Matt hasn't picked yet.) Also: `house_cinema launch` said "brought to
the front" but the foreground was explorer → the focus TODO is real even on launch.
Also: `house_elko game→movie` (display swap) killed the app twice today (log: `hdr: target
… on` → `pipe read failed` → `mpv exited (0)` → app gone) — bug, not investigated yet.

13. **SKIP INTRO SHIPPED 2026-12-18 (Matt: "Do it nooow"): b83 (375e617) published +
    INSTALLED on ELKO (backup C:\NASCinema\renderer.bak-b82, Claude's), backend deployed.**
    B99 S1+S2 detected: 44/45 (pilot none), all 18.7–20.4 s, 0:42–2:12 in. /api/play →
    `"intro": {start,end}`; app: mpv OSD "Skip Intro — press A" inside [start-0.5, end-1.5),
    A → seek to end (logs `intro: skipped to …`), no re-prompt after a skip, hidden while
    paused; audio badge yields to it. Matt: "That worked perfectly!" (b83, S1E12).
    **b84 (fed1bce) PUBLISHED + INSTALLED (Matt: "Instaaaaall it"; backup renderer.bak-b83).**
    First launch after the copy hung: process alive/responding, NO main window, never
    connected (house_cinema "didn't connect within 60 s") → Stop-Process + relaunch fixed it.
    Watch for it on the next install (cause unknown; maybe window_manager start-hidden).
    b84 details: box via
    mpv `osd-overlay` id 63, ASS drawing (lib/services/mpv/skip_intro_box.dart; previewed
    live on ELKO, screenshot C:\NASCinema\diag\skipintro-preview*.{png,jpg}, Claude's);
    the AAC/PCM audio badge REMOVED at Matt's request (audio_badge.dart + test deleted).
    Next: run detection automatically after scans add/replace episode files; Skip Credits.
    Detection notes (were "IN PROGRESS 2026-12-18 — running on B99 S1+S2"): `tools/intro/find_intros.py` (repo) copied to the container as
    `/data/tools/find_intros.py`; run: `docker exec -d nascinema sh -c 'cd /srv/nascinema/backend
    && PYTHONPATH=$PWD python -u /data/tools/find_intros.py 7 1 2 > /data/intros/run-b99-s1s2.log 2>&1'`
    → `/data/intros/<file_id>.json {start,end,pair,...}`. Test: S1E2 = 1:28.15→1:48.08 (19.9 s);
    S1E1 (pilot) = no intro found (check by eye). Gotchas: values repeated >10× (silence) are
    skipped in the shift index (was O(n²), 3 min/2 eps); container has no ps/kill binary — use
    /proc + `sh -c kill`; `docker exec` needs -i for heredocs. App button not built yet.
    **Original plan (Matt: "Fantastic idea!", 2026-12-17): Skip Intro (+ later Skip Credits).**
    Server: per season, audio-fingerprint every episode (chromaprint/fpcalc via ffmpeg on the
    NAS) and find the segment common to all = the theme; store intro start/end per media
    file (new table or episode columns); re-run when a scan adds/replaces episode files.
    App (one build): mpv OSD "Skip Intro — press A" during the window (mpv-drawn, no Flutter
    repaint), A = seek to intro end; later an auto-skip setting; credits = same idea at the
    end → jump to the next episode. **Start with B99 AFTER the media Claude's better copies
    land** (being downloaded now) — times are per file. Also then: check the new B99 files
    for embedded English subs; the en-matched subs (data/subs/<old file id>) may not carry
    over to new episode files, and WEB vs BluRay timing can differ → re-fetch if needed.
12. **BUG (proven 2026-12-17, B99 E5): next episode in place loses its server sub.**
    `_startNext` (player_screen.dart ~667–691) sends `loadfile` then `_loadSubs()` at once;
    `playerReady()` is already true (same mpv), so `sub-add` goes out ~20 ms after loadfile.
    mpv.log: E5 (3242) loadfile 9502.923 → sub-add 9502.944 → the .vtt was NEVER fetched
    (only the stream opened) = lost. E4 (3241) happened to fetch it (same ms as the stream).
    (mpv logs sub-add flags as "" even with select — not evidence of anything.)
    Fix: after playerLoadMedia, wait until mpv's `path` = the new URL and the file is loaded
    (duration > 0 / playback-restart), THEN _loadSubs. Or loadfile option `sub-files=…`.
    Workaround meanwhile: back out + reopen the episode (fresh screen loads subs fine), or
    Claude sub-adds over IPC (`sub-add <url> select`).
11. **NEW 2026-12-16 (Matt said "sure"): on-screen audio badge.** With decoded audio (AAC,
    FLAC…) the Denon (AVR-X3700H) only shows "Multi Ch In" — the source format is gone
    before it arrives. The manual's HDMI table has no AAC at all (bitstream list = Dolby
    Digital/DD+/TrueHD/Atmos, DTS/DTS-HD MA/HR/DTS:X/Express; PCM up to 7.1). Show a small
    badge at play start + on pause/info: source codec + layout → what goes out, e.g.
    "AAC 5.1 → PCM 5.1" / "Dolby TrueHD Atmos 7.1 → bitstream" (mpv current-tracks/audio +
    audio-out-params). App build; not while Matt's watching.
    Same night: file 9101 has NO subtitle streams and none were saved → downloaded os
    4092526 (EVO WEB-DL, en-4092526.vtt) via `/api/subtitles/9101/download`, re-played via
    remote (resumed at 0:38), `set_track sub 1`. Matt: subs ~1 s early → `sub_delay +1.0`
    (saved per file) = "MUCH better". Remote has no sub-add: a new server sub needs a re-play.

**Untracked files NOT committed (left from older sessions; repo is public — check first):**
`.claude/`, `backend/{cleanup_stale.py, fix_trailer_audio.ps1, repair_log.txt,
repair_manifest.json, repair_run.py, restart_*.log, scan_once.py, scan_result.json}`,
`frontend/build_web.pid`, `frontend/web/{favicon.png, icons/, manifest.json}`, `mockups/`,
`release_out.log`. Screenshot scratch: `D:\Programming\_scratch\nascinema-xmas\` (Claude's;
safe to remove once Matt is happy with the holiday look).

## 2026-12-13 — Christmas row + tile LIVE; dead SSD movies hidden (backend ea725f6)

- **b81 (holiday look) PUBLISHED, then INSTALLED** (Matt took the in-app update) — Christmas Vacation was paused on ELKO at
  1:31:37 with ~5 min left (TV switched to live TV), so Claude didn't close it. Snow
  (`lib/widgets/snowfall.dart`, behind the rails) + `NasColors.accent` red (hero subtitle,
  hero dots, progress bars, menu) in season; season = server `season` key if present, else
  the device date (backend doesn't send the key yet). Previewed with the built-in web preview
  (`flutter run -d web-server` + `?bp=1`, localStorage `flutter.server_url`) + Playwright;
  shots in `D:\Programming\_scratch\nascinema-xmas\`. Roku has the Christmas row/tile (server)
  but no snow/red yet. Christmas tile: 37 movies after the media Claude's additions.

- **Christmas (Matt's go + "fuck it, add Die Hard"):** curated tile -4 "Christmas" (no
  logo) = TMDB keywords christmas 207317 / santa claus 1991 / christmas eve 260365, plus
  `_CHRISTMAS_EXTRA` {562 Die Hard}; vetoes go in `_NOT_CHRISTMAS` (metadata.py). Home rail
  "Christmas Movies" under Continue Watching + the tile leading Franchises, **Dec 1 – Jan 6
  Pacific only** (`christmas_season()`, fixed −8 h since the container is UTC). Re-tag:
  `POST /api/backfill-universes?recheck=true` → 559 checked, 119 tagged, 1 failed. **29
  Christmas movies live.** Got in on TMDB's keywords alone (Matt may veto): Die Hard 2,
  Lethal Weapon, The Night Before, Eight Crazy Nights (Hanukkah).
- **Scratch SSD pool SUSPENDED** (I/O failures, 2.2M data errors, scrub paused Dec 6).
  Loss list from another Claude: `documents/SSD movies lost - 2026-12-06.csv` (312 titles:
  266 not saved/no room, 45 damaged, 1 partly) + `documents/SSD-scratch-inventory-2026-12-06.md`.
  Christmas titles unaffected.
- **`NASCINEMA_OFFLINE_DIRS=/movies-ssd`** (NAS .env, backup `.env.bak-20261213-offline`):
  offline roots are never scanned or pruned (rows/progress/subs kept); `/api/stream/*` for
  those files → 410 instantly (was a hang); `get_session` queries hide movies whose files
  are ALL offline (db.py `do_orm_execute` + `with_loader_criteria`); scanner sessions still
  see them, so a re-downloaded copy re-attaches. Library 561 → **251** movies (310 hidden).
  MCU tile dropped to 2 movies, Disney Animation 10 — most of those were on the SSD.
  Remove the env line when a disk is back.
- Deploy note: Claude accidentally launched deploy.sh twice; the second died on a
  container-name conflict, the first finished clean (all 3 containers up, pg healthy,
  no stray container). DEPLOYED_COMMIT came out blank — code verified in the container.
  Christmas Vacation kept playing on ELKO straight through the backend restart (b80/LAN).
- Tests: `backend/tests/test_christmas.py`, `test_offline_dirs.py` (pytest now in the
  backend .venv on ALPINE). Holiday *look* (snow + red accent, app builds) = Part 2, not
  started.

## 2026-12-12 — fake end-of-file after pauses: ROOT CAUSE + b80; ELKO on LAN

- **Bug (The Santa Clause, file 1999, ~9:30 PM):** `stall: end-of-file at 1:07:19 of
  1:37:08`, two retries, then it played on. **Proven cause** (NPM access log bytes match
  mpv's curl retry offsets exactly, one request per drop): mpv stops reading once its
  1 GiB cache is full; when Matt pauses, NPM closes the client connection **exactly 60 s
  later** (nginx `send_timeout`, default 60 — proxy host 12 already had
  proxy_read/send_timeout 3600 + proxy_buffering off; `send_timeout` is the missing one).
  mpv's **curl** stream (not lavf; the `--stream-lavf-o=reconnect…` flags are inert)
  reconnects on resume, but only **5 times per file** (`--curl-max-retries`, default 5,
  max 100). Drops #1–#5 recovered; #6 at 05:24 UTC was fatal → mpv played out ~9 min of
  cache → fake EOF. The old stall handler's retry 1 was a seek into a cache already
  flagged eof (instant EOF again); only the reload (retry 2, ~20 s later) worked.
- **Fixed tonight (Matt said go):**
  1. **ELKO streams over the LAN:** its `flutter.server_url` in
     `%APPDATA%\com.nascinema\nascinema\shared_preferences.json` = `http://192.168.0.248:8400`
     (was the public hostname → router hairpin → NPM). Backup `.bak-20261212-lan`. Verified:
     app's sockets go straight to 192.168.0.248:8400; a range read ran ~42 MB/s.
  2. **mpv.conf `curl-max-retries=100`** — on ELKO now (backup `.bak-20261212-lan`) and in
     `frontend/windows/mpv-config/mpv.conf` so builds keep it.
  3. **Stall handler (e17e587, b80):** always reopen the file (fresh connection), at once,
     then 5/10/20/30 s apart (30 s after) for up to 10 min, "Reconnecting…" from try 2;
     then the old "press A" (A = a fresh 10 minutes). Log lines say `reopen #N`.
- **b80 INSTALLED on ELKO (Dec 12 ~22:45, 0.9.0+80)** and published (`deploy.sh --release
  v0.9.0-b80`). (b79 already existed, Oct 27 = en-matched subs auto-on.) The first b80 run
  failed in CI: the windows-2022 image lost `unzip`, which subosito/flutter-action needs →
  release.yml now `choco install unzip` before it (1e6c930 "ci(release): install
  unzip"); re-ran via workflow_dispatch tag=v0.9.0-b80 (no re-tag). Installed by hand like
  the updater (curl zip → robocopy /E → relaunch via run_desktop). Note: an mpv with no
  `/api/stream/` in its command line is just the home screen's muted trailer, not playback.
- **Open:** (a) DONE 2026-12-13: Matt added `send_timeout 3600;` to NPM proxy host 12 and
  turned on Force SSL + Block Common Exploits (HTTP/2, HSTS, Cache Assets stay off). Verified:
  http→301 https, /api/home 200, stream 206 (libmpv + Roku UAs), websocket 101. (b) Repro test not run yet:
  pause 5+ min mid-movie and resume; a long play past the cache fill; phone off-WiFi via
  the public URL — one announced batch, never while Matt is watching. (c) Roku's own
  handling of the 60 s drop is unknown.
- **Still pending from Dec 5:** Christmas row/tile (server only) + holiday snow/red look
  (app builds) — plan was given, Matt said "sure" but never gave the final go or the Die
  Hard ruling. `tools/subsync/conform_audio.py` (MythBusters S2009 E12/14/15 audio from
  the broadcast cut, Nov 1) is still **uncommitted** work in progress.

## Latest (2026-10-26) — b75: fake end-of-file, Up Next asks for movies, TV search, year seasons

- **Bug (Oct 21, Scooby-Doo on ELKO):** jumped from ~0:55 to "the end", saved progress =
  duration (5194.8 → watched) and auto-started The Suicide Squad with NO Up Next screen.
  Evidence: backend log — mpv's last range request for file 9044 at 22:55 PT, then
  `GET /api/movies/1445/up-next` at 23:16:57 and the next file's progress 8 s later (a
  natural end asks 45 s early). So: the HTTP stream died, mpv played out its 1 GiB cache,
  reported eof-reached mid-movie, and the poll trusted it (`saveProgress(_duration)` +
  `_onEnded` → the "short title" path that starts the next one immediately). mpv.log for
  that night was already overwritten. Unproven theory for WHY the stream died: ELKO
  streams via the public hostname → NPM; when mpv's cache is full it stops reading and
  nginx can drop the idle connection.
- **Fix (app):** an EOF more than 15 s before the duration = stall, never the end:
  save the real position, `playerRecover` (seek → then reload, 3 tries 10 s apart), then
  "Lost the stream at H:MM:SS — press A to try again". mpv gets
  `--stream-lavf-o=reconnect=1,reconnect_on_network_error=1,reconnect_delay_max=10`.
  mpv.log now rotates (mpv.1/2/3.log). Every end/stall decision logs to
  nascinema_player.log (`end:` / `stall:` lines).
- **Up Next:** `UpNextInfo.autoPlay` — movies false (screen says "Press A to play", no
  countdown), episodes true. Nothing starts unless the Up Next screen was shown; an end
  that skipped the countdown holds on the screen for A (B closes).
- **Search:** Big Picture search loads `getShows()` too (rankTitles shared with movies;
  shows win ties); results tagged TV SHOW open BpShowScreen. Test added.
- **Year seasons (backend):** `Season 2003` asked TMDB for season 2003 → 404 → no stills.
  Now year folders match episodes BY TITLE across all TMDB seasons (`_year_season_meta`,
  `_episode_meta`; exact after stripping punctuation, else difflib ≥ 0.85; no match keeps
  the filename title). Dry run on real data: MythBusters 216/237 with stills; the 21 left
  are multi-segment titles TMDB names differently + stillless specials. Tom and Jerry
  (show 48, Golden Era Anthology) isn't year-seasoned here — unaffected.
- **SHIPPED Oct 26 (~21:10 PT):** backend 3c24f0b deployed (deploy.sh also recreated
  nascinema-postgres — data is on the nascinema_pgdata volume, API fine after). MythBusters
  (show 21) rematched → 216/237 stills, 221 synopses. b75 built (GitHub), published
  (`deploy.sh --release v0.9.0-b75`, windows 75 / android stays 71), installed on ELKO by
  hand (update-b75 → robocopy → relaunch via run_desktop + front_app.ps1); remote control
  reports DESKTOP-ELKO 0.9.0+75 idle. Scooby-Doo progress needed no reset (1:04:19).
- **Untested on the TV:** stall recovery (only a real drop exercises it — watch
  nascinema_player.log for `stall:` lines), movie Up Next "Press A to play", TV search.
- **Open:** why the stream dies (NPM idle drop vs NAS disk wait) — if `stall:` lines show
  up, compare their times with NPM logs; streaming ELKO from the LAN IP instead of the
  public hostname would take NPM out of the path.
- **Follow-up (same night):** the 21 misses were Sonarr multi-story titles ("Stinky Car,
  Raccoon Rocket" = TMDB "Stinky Car", "James Bond Special Part 1" = "James Bond (1)").
  `_episode_meta` rules 2–3 (TMDB words ⊆ file words within the year, ties skipped; same
  number in that year's season + a real shared word). Dry run 237/237, all 16 new matches
  checked by eye. Applied by running rematch from a scratch copy inside the container (no
  restart): 237 synopses, 232 stills (5 stillless 2005 specials on TMDB). Scanner commit
  deployed with b76 (backend 1f7d60f).
- **b76 (1f7d60f) installed on ELKO:** episode cards = title / "S2009 · E1 · Apr 8, 2009 ·
  44 min" (amber when focused) / quality (small), one line each, ellipsis not wrap; the
  focused episode's description sits under them (`_railTop` 650 + card + `_cardTextH`),
  width 1250 to clear the pad hints. Before: three-space separators wrapped "Stereo" on
  every card and pushed titles into the description pinned at y 975 (Matt's photo, Oct 26).
- **b77 (0ada6a5) PUBLISHED, NOT INSTALLED** (Matt started watching): Y on a focused
  episode = Details (showBpReadMore: title, S·E · aired · runtime, full description); hint
  bar shows "Y Details". Install when ELKO is idle, or let the in-app updater offer it.
- **Episode subtitles — gap found (Oct 26):** MythBusters files have NO subtitle streams;
  `/api/subtitles/{id}/search` only searches movies (episode = hash-only → nothing) and
  shows have no picker. OpenSubtitles DOES have them by `parent_tmdb_id` + TMDB
  season/episode (MythBusters S2009E1 = TMDB 7x1 → 5 English results). Live workaround
  done: downloaded os_file_id 11498566 into file 5264's subs (en-11498566.vtt) and
  `sub-add`ed it over mpv's JSON IPC (pipe name from nascinema_player.log, via
  run_desktop). **TODO (Matt asked):** episode search by parent_tmdb_id + TMDB S/E
  (year seasons need the matched TMDB numbers — store them on Episode or re-derive via
  _year_season_meta), a subtitle picker for shows, and maybe auto-pick for subless episodes.
- **Episode subtitle timing — SOLVED by speech matching (Oct 26, Matt: "perfect"):**
  MythBusters files are **FilmRise re-edits** (FilmRise logo at 0:00; 94.7 min vs the
  87.5-min Discovery cut every OpenSubtitles sub is timed to). Fixed delays, a second
  release's sub and **alass all failed** (alass v2.0.0 found 2 splits, +47 s / +93 s —
  wrong; MythBusters' music and explosions fool VAD). What worked: Whisper
  (openai-whisper `turbo`, word timestamps) on ALPINE's 3080 → 14,518 words; then one
  difflib sequence alignment of subtitle words vs transcript words, per-cue median
  shift, running median (9), gaps filled from neighbours → 94% of 1,931 cues matched
  directly; the shift runs −2.7 s at the start → +7 min at the end (continuous, not a
  few ad breaks). Spot checks 7/8 word-for-word. Saved as data/subs/5264/en-matched.vtt.
  Scripts: `tools/subsync/transcribe.py` + `align.py`. Whisper venv on ALPINE:
  `C:\Users\matth\.venvs\whisper` (system-site-packages → torch 2.11 cu128; model
  ~/.cache/whisper/large-v3-turbo.pt). Audio via jellyfin ffmpeg (16 kHz mono wav,
  182 MB; 3.5 min to extract on the busy pool); ~5 min to transcribe. The NAS has no
  GPU — CPU Whisper (small/int8) there is the option for doing this automatically.
- **Full recipe (Oct 26, after Matt's bleed-through reports):** `align.py` keeps each
  cue's own measured shift (smoothing across cut points made lines show early and stack),
  `fill_gaps.py` drops lines whose words aren't heard within 4 s (the broadcast's ad-break
  bumpers/recaps — "AFTER THE BREAK…", "FOR THOSE OF YOU JUST TUNING IN"), then fills
  uncovered speech from the transcript in the real subtitle's case style, cast names fixed.
  E1 (file 5264): 1854 kept / 77 dropped / 213 added. E2 (file 5265, base os 2579141):
  96% matched, 949 kept / 17 dropped / 159 added; both 0 unspoken, 0 out of order.
  Per episode ≈ 3.5 min audio extract + 2.5 min Whisper + seconds to align.
- **b78 INSTALLED on ELKO (Oct 26 ~23:40).** Up Next check: watched naturally from 50 s
  out, E1 fetched up-next at 45 s, showed the countdown at 20 s, rolled into E2. A test
  that started paused + jumped to 30 s left never got the countdown → the end held on
  "Press A to play" (the new nothing-starts-unseen rule doing its job). Screenshots of
  ELKO need SetProcessDPIAware first (4K at 200%; otherwise you get the top-left quarter).
- **b78 (375ad70) tagged:** held ←/→ adds up and seeks once (30 seeks in 3.5 s were 30
  HTTP reconnects; mpv settled in 5.5 s and came out paused — no pause command was
  sent, the stall code never fired). Not installed yet (Matt watching).
- mpv 0.41 on ELKO streams HTTP through its **curl** stream, not lavf → b75's
  `--stream-lavf-o=reconnect…` flags are probably inert; the app-side stall guard is the
  real protection. Scrubber: uosc already tracks every cached range but marks UNcached
  ones with a faint hatch on a 3 px line — nearly invisible; check on screen first.
- ELKO focus: front_app.ps1's SetForegroundWindow is refused from a background task (the
  taskbar stayed up after the b75 relaunch). A synthetic Alt tap (keybd_event 0x12) before
  SetForegroundWindow on the process's MainWindowHandle worked — front_app.ps1 not changed yet.

## 2026-10-18 — remote control LIVE end to end (b71)

- Backend 6eef46e deployed (NASCINEMA_REMOTE_TOKEN in the NAS .env; backup
  .env.bak-20261018-053847-preremote). ADMS rebuilt with house_cinema (Matt asked me to;
  launched detached on NASHOST). b70 = Up Next fix (stale end-of-file time after an in-place
  handoff re-shrank into PIP, "Starts in 999"; un-PIP on rewind). b70's remote never
  connected: dart:io socket_io_client must use setTransports(['websocket']) → b71 (7e96445).
- VERIFIED Oct 18: `house_cinema resume_show "Whose Line"` → movie mode already set
  (skipped), app started + connected + fronted, S1E17 resumed at 17:02.
- b69 built but never published/installed (superseded by b70).
- **Windows-only betas LIVE (0dbd978, b72):** release.yml skips Android/web for -bN tags
  (platforms=all via Run workflow loops them in); deploy.sh --release keeps the server's
  APK/web when a release lacks them and merges version.json per platform; backend
  /api/update/check?platform= answers per platform (no param = lowest). Verified: b72 →
  windows 72, android 71. b71 on ELKO doesn't send ?platform → install b72 by hand once.
  Live deploy.sh backup: deploy.sh.bak-20261018-0706-prewinbeta.

## 2026-10-17 — Claude remote control (house_cinema), built

- **Branch `remote-control`** (facd326, be92ca5, c9d1c41 + this): NOT merged, NOT deployed,
  NOT released. Backend `backend/app/api/remote.py`: renderer joins Socket.IO with
  `player_hello {name}` (default = PC hostname; "ELKO" matches "DESKTOP-ELKO"), sends
  `player_status` every 5 s; REST under `/api/remote` (token `NASCINEMA_REMOTE_TOKEN`,
  Bearer/X-Remote-Token; blank = off/503): players, play (fuzzy title, version, from_start,
  replace), show (resume via _next_up or exact SxEy), command (pause/resume/toggle/stop/seek/
  tracks/set_track/version/sleep/sub_delay/reload_audio), search, versions, continue, recent,
  watched. Commands go over `sio.call` and return the app's own reply — no queue.
  Verified read-only in a scratch copy inside the container (search/versions/continue/recent).
- **App:** `lib/services/remote/remote_control.dart`; Big Picture home = opener (pops to
  home, opens BpMovieScreen(autoPlay, autoFileId, autoFromStart) / BpShowScreen
  (playEpisodeId, playFromStart)); PlayerScreen registers status/handle hooks; mpv raw
  get/set/command passthroughs. analyze clean. Web build not yet run.
- **ADMS:** `house_cinema` patched into SOURCE (patch_house_cinema.py; backup
  app/adms_mcp.py.bak-20261018-053426-precinema). Preflight: wake ELKO/TV/Denon (ZMON,
  never PWON), movie-mode check → game, 15 s, movie only if needed (force=True redoes),
  app check (connected / Get-Process) → NASCinemaLaunch + front_app.ps1, never a 2nd copy.
  Reads the token from /mnt/NAS Storage/apps/nascinema/.env. Needs Matt's ADMS rebuild.
- **To ship (each needs Matt's OK, not while he's watching):** add NASCINEMA_REMOTE_TOKEN
  to the NAS .env → merge to main + push → deploy.sh (restart) → bump pubspec/CHANGELOG,
  web build, tag b69 → install on ELKO → Matt rebuilds ADMS → end-to-end test.

## Latest (2026-10-14) — b66 live: audio-stream-silence fixes pause/rewind crackle

- **b66 installed (5344ffc):** `--audio-stream-silence=yes` by default — pausing or
  rewinding DD/DD+ made the Denon lose lock and crackle/pop; a silent stream keeps it
  locked. Enabled live first, Matt confirmed ("remarkably better"). The re-open-after-seek
  band-aid (b62/b65) removed; TrueHD warning reset + PCM bitstream guard kept.
- Also live since b64: next episode loads in place AND plays (mpv's EOF pause carried
  over); b63 season tabs scroll; b62 no white flash (window hidden until first frame).
- **Backend 5344ffc:** probes with no tracks → error_files + retried every scan
  (_trackless_ids); _refresh never overwrites rows with an empty probe. Whose Line S01E06
  re-probed (had 0 streams → subtitles started off). 7 unreadable files (5 HP Open Matte,
  2 Blue Collar YTS) — Matt passing to the NAS Claude to re-grab.
- ELKO installs end with C:\Users\matth\.adms-desktop\front_app.ps1 via run_desktop
  (hide ffplay console, foreground the app). keep_audio_alive.vbs now in Startup (hidden);
  old .bat at C:\Users\matth\keep_audio_alive.bat.bak; current ffplay is the old one.
- **Full Up Next LIVE (b67 8e4d6b8 + backend aced83a/8e4d6b8):** 45 s before the end the
  player asks upNext (episodes: show page; movies: GET /api/movies/{id}/up-next — franchise
  next, else random of top-5 unwatched genre matches, else unwatched, else any; chains).
  At 20 s left the video slides into a 720x405 corner (AnimatedPositioned + per-frame
  playerSyncBounds) over the Up Next screen; A now / Y fullscreen (still auto-plays) /
  B cancel (pop 'cancelled'). Native only. UNTESTED on ELKO — verify PIP alignment.
- Open: Monsters University test reminder.

## Earlier (2026-10-11) — TV shows Step 1 LIVE (backend); b60 installed

- **TV backend deployed (bbed513):** migration 0017 (shows / seasons / episodes,
  media_files.episode_id; episode files are kind='episode'). `app/shows_scanner.py` runs
  after the movie scan over NASCINEMA_SHOW_DIRS (/shows = /mnt/NAS Storage/shows, ro —
  live compose edited, backup docker-compose.yml.bak-20261011-preshows). Parses SxxEyy,
  "S01 E04", double eps, V01E23, year seasons (MythBusters 2003+, Tom and Jerry 1940+),
  unnumbered files; Specials/featurettes/extras folders → season 0 (numbers ignored there
  — Batman Beyond's Specials hold other shows' episodes). TMDB TV match: " - "→":"
  variants, (US) country hint, year hint from year-numbered seasons. Tested all 51
  folders: correct except Looney Tunes Platinum Collection + The Censored Eleven (no TMDB
  entry → folder names/filename titles). **Whose Line: Matt said hold — the NAS Claude is
  fixing those files; it currently matches TMDB 2013. Needs a re-match endpoint after.**
  An "earliest same-named show" tiebreak was tried and REVERTED (it picked a 1995 "The Office").
- API: GET /api/shows, /api/shows/{id} (logo, seasons, episodes w/ files+tracks+
  progress+watched, next_up), /api/shows/continue. First full scan started 03:54 UTC
  Oct 12 (~5,400 files, ~1 h).
- **680c38b NOT deployed (wait for the scan):** _stream_rows trims text to column
  lengths — The Mask, The Incredibles, Monty Python & the Holy Grail, First Blood never
  saved (commentary titles >256, Atmos channel_layout >32). Deploy, then rescan.
- b60 installed on ELKO + published (home refresh, fresh movie pages, bitstream guard).
- spdif_truehd_sample.mkv = KEEP (memory file) — I wrongly suggested deleting it. (Since 12/30 in apps/nascinema/test-files.)
- **Step 2 = app, b61 (979dcd2):** home "Up Next" (after Continue Watching; opens the
  show and plays that episode) + "TV Shows" (after Franchises); BpShowScreen (header,
  Play/Resume S·E + Start Over, season tabs, LB/RB, episode cards w/ progress + watched);
  PlayerScreen.popOnEnd (episodes: save watched at EOF, pop 'ended' → next episode,
  never rolls into Specials). playerEnded() on native/web/stub. _BpTile generalized.
- **Deployed 7fc917f (Oct 12):** migration 0018 shows.season_map + POST
  /api/shows/{id}/rematch {tmdb_id, season_map}. Whose Line (show 50) re-matched to
  1998 #61018 with season_map [[1,61018,0],[9,64978,-8]] (folder 9–21 = revival S1–13):
  394 eps / 394 files, S1–8 now the SD originals (NAS Claude swapped them Oct 12), titles
  intact. Revival gaps (S9, 11, 13–17, 20) fill by normal scans — no re-match needed.
- 680c38b deployed too: The Mask, The Incredibles, Monty Python & the Holy Grail, First
  Blood now in the library (scan: 4 added, 0 errors).
- **b62 (3bcf836) tagged, NOT installed (Matt watching):** white flash fixed (embed
  window created hidden, shown when mpv reports video-params, 8 s fallback); next episode
  loads in place (PlayerScreen.nextEpisode → playerLoadMedia + "Up next" OSD; web keeps
  close/reopen); DD+/AC3 bitstream re-opens the track after seeks (popping after rewind,
  confirmed fixed live by an aid toggle). Untested on ELKO — verify all three.
- Next: full Up Next (PIP shrink, countdown screen, movie auto-play) when Matt wants it.
- (old) Next: Step 2 = app (TV Shows row, Continue Watching with episodes, show page with
  season picker + episode list, play in the same player, auto-next-episode).

## Earlier (2026-10-10) — bitstream guard committed (untagged); b59 tagged, not installed

- **Bitstream guard (committed, NO tag — Matt: "don't update the app yet"):** during a
  pause the HDMI endpoint briefly reported no spdif formats (mpv log: spdif-truehd /
  spdif-ac3 "unsupported"), mpv fell back to decoding TrueHD → s32 7.1 and stayed after the
  device recovered (Denon: PCM / Multi Ch In). Fixed live by aid no→1. MpvController now
  watches current-tracks/audio/codec + audio-out-params: bitstreamable codec but non-spdif
  output → re-open the track (no seek) after 4/10/30/60/60/60 s; stands down when the
  startup fallback ladder chose PCM on purpose (_pcmByChoice).
- **b59 (13c76ac) tagged, not installed:** home rows refresh after a page closes; movie page
  uses fresh detail data. Next build (b60) = b59 + guard.
- **Backend 9743879 live:** TMDB retries shorter titles; /api/rematch-unmatched fixed John
  Williams: The Berlin Concert + Wonder Woman 1984. Left: "PAR OWN 1080 (2014)" (unknown),
  `spdif_truehd_sample.mkv` (40 s test clip, since 12/30 in apps/nascinema/test-files — delete only on Matt's word).
- LWAN 5.1: the downloaded DVD has NO audio in VOBs 1–2 (first 42.5 min) — not encrypted
  (0 scrambled packets). Needs a complete DVD source.

## Earlier (2026-10-09) — LWAN fixes; b57 tagged; server deploy PENDING

- **Live (backend f543061):** More like this ranks by genre closeness (>=0.4), untagged
  tracks drop "Unknown language", TMDB titles whitespace-collapsed (Van Halen fixed in DB).
- **Committed, NOT deployed (Matt stopped the deploy mid-movie):** e180df0 server
  `has_trailer` (cached or not ruled out by `<id>.none.json`). Deploy with plain deploy.sh.
- **b58 tagged (0344894), NOT installed — supersedes b56/b57:** match dynamic range
  (SDR film → pause, Windows HDR off via DisplayConfigSetDeviceInfo in
  services/theater/hdr_mode.dart, mpv target-colorspace-hint cycled, audio re-checked,
  resume; HDR back on at stop; pref `theater_hdr_match`, default on). UNTESTED on ELKO —
  verify an SDR title (LWAN) isn't washed out after the switch, and an HDR title is untouched.
- **b57 (d9a8a10), included in b58:** includes b56 (Trailer button hidden when
  has_trailer=false) + movie page looks up /api/progress on open and after playback
  so Resume + labelled "Start Over" show from anywhere (was Continue Watching only).
  Install + deploy only when Matt says (not while watching).
- Game mode strips DTS on the C2 too (LWAN glitched as PCM) → movie mode fixed it.
  house_elko movie can time out on the Denon's HTTP API — a retry worked.
- **Reminder owed to Matt:** test Monsters University on mpv 20261003 (memory file).

## Earlier (2026-10-03 ~19:00 UTC) — TrueHD dropouts SOLVED: new FFmpeg; b55 live

- **Root cause found upstream:** FFmpeg fixed the TrueHD MAT packer on 2026-06-16
  (2db563fac2, "preserve TrueHD MAT padding across branches" — seamless-branching
  discs, i.e. most Disney/Pixar). ELKO's mpv (Program Files, 2026-03-02) predated it.
  Library check (old FFmpeg 7.1.5): 40/111 TrueHD movies trip; FFmpeg master: 0 on the
  worst (Monsters University 99→0, Incredibles 2 74→0, Cars 68→0). Replacing files
  doesn't help (Monsters FraMeSToR remux tripped too) — told the NAS Claude to stop.
- **ELKO now uses mpv 20261003 (shinchiro, FFmpeg N-127117)** at
  `C:\NASCinema\mpv-20261003\mpv.exe` via app pref `flutter.mpv_path`
  (rollback: `shared_preferences.json.bak-20261003`). Needs a Monsters University
  play-through + rewinds on ELKO to confirm.
- **TODO:** bundle a current mpv in the release zip (CI) and default to it.
- **b55 live** (app + backend f5e1eb8): scan errors named in /api/scan/status;
  Theatrical-first versions (unprobed last, HDR before SDR); all-"default" tracks ignored.
- Next after the mpv bundling: Up Next (plan below), music Blu-rays.

## Earlier (2026-10-03 ~08:00 UTC) — TrueHD silences solved; b54 built; "Up Next" planned

- **TrueHD silence, root cause:** ffmpeg's spdif MAT packer (mpv 0.41 / FFmpeg
  N-123099 on ELKO — already current) logs `spdif: Unusual frame timing … 40
  samples/frame` on any jump in frame timing and then sends misaligned frames the
  Denon mutes (~50 s). Triggers: seeks, and some encodes on their own — the old
  Monsters, Inc. (2020 mkvmerge encode) tripped every ~50 s (offline check on the NAS:
  8 trips in 10 min vs 0 for B&B; its other audio track was flawless). A FRESH packer
  plays the same spots fine → re-opening the audio track with NO seek restores sound.
  The b51 resync (aid toggle + exact seek) re-tripped it — removed in b53 (installed).
- **b54 (ffb3b28, tagged, not installed yet):** watches mpv log messages; within 3 s
  of a seek the audio track is re-opened. Mid-play trips are left alone (would blip
  every minute on bad encodes). Other Claude is replacing Monsters with a DV remux.
- **Offline TrueHD check:** `/tmp/thd_scan.sh` in the `nascinema` container runs every
  TrueHD feature (111) through `ffmpeg -c copy -f spdif` and logs `trips|id|title` to
  `/tmp/thd_scan.log` (~1.5 min/file; DONE line at the end).
- **Scanner (5e7205a, committed, NOT deployed — restarts the backend):** known paths
  are re-probed into the same row when size/mtime changed. One-time `reprobe(all)` ran:
  779/786 refreshed, 7 failed (look at them); New Groove now English-only.
- **Next feature — "Up Next" (Matt approved the plan):** always auto-play so the
  screen is never dead (he falls asleep in his chair). ~20 s before the end the mpv
  child window shrinks to a PIP corner (EmbedWindow resize, keeps playing + audio);
  fullscreen Flutter "Up Next" screen behind it: backdrop, logo centered over the info
  line, reason ("Next in The Lion King" / "Because you watched X"), 15 s countdown.
  A = play now, B = cancel → movie page, Y = movie back to fullscreen + cancel.
  Pick: next in franchise (release order) → unwatched sharing genres/universe → any
  unwatched → anything. Chains forever. Drops during the PIP are accepted (credits).

## Earlier (2026-10-03 ~05:00 UTC) — b52 live; Denon HDMI fault fixed by a full unplug

- **Shipped:** app b52 (0.9.0+52, 3e60409) installed on ELKO; backend 3e60409 deployed
  (subtitle release names, ranked search, every downloaded sub in mpv's menu,
  silent background trailers).
- **Denon 8K path fault (not the app):** in movie mode the audio lock kept dropping
  (DD+ ↔ Unknown, crackly), then no picture — survived standby on/off cycles and
  re-handshakes; new cable. **Fix: pull the Denon's power cord ~60 s (+ C2 power
  cycle)**, then `house_denon on` + `house_elko movie`. Afterwards B&B locked TrueHD
  Atmos instantly, LK 1½ played DD+, TruMotion worked with no popup.
- **Game mode is a poor detour for movies:** 120 Hz greys TruMotion out entirely; at
  23.976 the NVIDIA "PC" tag still locks TruMotion to Off/User Selection on HDMI_4 and
  the setDeviceInfo popup didn't lift it (label saved, lock stayed); the C2 won't pass
  lossless TrueHD from HDMI inputs. Added ELKO display mode `tv24` (TV only, 23.976 HDR)
  to `C:\Users\matth\ClaudeDisplay\elko-display.ps1` (backup `.bak-20261002`). HDMI_4 is
  now labelled "Blu-ray Player".
- **Still open:** ALPINE beta channel; part-2 player items (bitstream ~2 drops/min,
  1/s stuck state after audio reinit, startup buffering glitch, one-time startup flash,
  pad A in the uosc menu); Matt decisions on A Goofy Movie / Recess in Disney Animation
  and a Charlie Brown Christmas trailer pin.

## Earlier (2026-10-02 ~09:00 UTC) — subtitles: ranking live, menu fix committed

- **Backend live (f946028):** OpenSubtitles fallback results ranked by fit to the file
  (opensubtitles.rank: Blu-ray/WEB vs DVD/VHS by file height, 25 fps, trusted, SDH,
  machine-translated, release must name the movie, downloads only as a tiebreak;
  `tags` + `best`). srt_to_vtt strips `{...}` MicroDVD/ASS tags ({Y:i}). Lion King II:
  perfect Blu-ray sub (164365) now #1; the old VHS-era pick was #1, now #36.
- **Committed, NOT deployed/built (22f99fe):** backend stores each download's release
  name (<id>.json) and returns `release`; app adds EVERY server subtitle to mpv's own
  menu ("Downloaded: <release>"), waits for mpv first (the old one-sub path fired
  before mpv listened → dropped), remembers the downloaded sub the movie ended on
  (MpvController.lastSubFile), search list shows BEST MATCH + tags.
- The center-channel offset measurement (suboff.py, pure Python) is unreliable on
  music-heavy films (LK2 gave contradictory results) — don't trust it there.
- Unreleased app changes since b51: muted home trailers no audio (83ae185) + the
  subtitle menu fix above. Backend needs a deploy for the release-name part.

## Earlier (2026-10-01 ~09:30 UTC) — curated franchise tiles live (fb3be7b, deployed)

- MCU / Disney Animation / Pixar tiles (negative ids -1/-2/-3) lead the Franchises row;
  pages in true release order (movies.release_date, migration 0016). Membership in
  movies.universes from TMDB (metadata.universes): MCU keyword 180547; Pixar company 3;
  Disney Animation = Animation genre + company 6125/2/3166, minus DisneyToon (5391) and
  _NOT_DISNEY_ANIMATION ids (Lion King 2019, Mufasa). Backfilled: 344 checked, 49 tagged.
  Live: MCU 23 (2008–2021), Disney Animation 19, Pixar 7. Disney Animation also caught
  A Goofy Movie + Recess: School's Out (Disney TV Animation features) — Matt to decide.
- Also since b51: muted home trailers open no audio track (83ae185, in the next build).

## Earlier (2026-10-01 ~08:00 UTC) — next app build, part 1 written (NOT built/released)

Committed on main, no tag. Goes into ONE public release together with part 2,
then betas move to ALPINE (see "Release plan" below).
- **TrueHD always bitstreamed** (`--audio-spdif=truehd,dts-hd,eac3,ac3`); the Settings
  toggle + kTruehdBitstreamPref removed. The Aug 23 "MAT packer bug" (mpv#13943) was a
  bad Rogue One rip (maintainer confirmed; re-rip works) — TrueHD had been decoded to
  PCM, losing Atmos height, since f57e852.
- **Controller dropping after NVIDIA Alt+Z:** proven with a foreground logger on ELKO —
  Windows DID return the foreground to nascinema; the view just lost Flutter keyboard
  focus and big_picture's `_onPad` required `_focus.hasPrimaryFocus`. Now: route-on-top
  check + requestFocus; PadDispatch restores the last focused node on any press.
- **uosc "Load" removed** from subtitle/audio/video menus (vendored uosc main.lua).
  Note: with subs OFF, uosc parks the menu CURSOR on the first track — looks selected.
- **Subtitles starting off:** (a) new-movie default was Off whenever no track was
  flagged forced/default; (b) choices made in the player's own menu were never saved.
  Now MpvController mirrors `sid` (static lastSid); the movie page resets it before the
  player and saves what the movie ended on into the movie's TrackPick + a global habit
  flag; a never-set-up movie follows the habit (on → plain English text track, non-SDH
  before SDH, text before PGS). Existing movies whose saved pick is "off" stay off
  until subs are turned on in the player once.
- **TrueHD verified live on ELKO 10-01 ~01:00:** Denon "Dolby Atmos - TrueHD" from a clean
  start/seek. Live `audio-spdif` switches are an invalid test (muxer starts without a major
  sync → "Stream parameters not seen"). mpv's auto-safe downmixed DECODED audio to 2.0 →
  now `--audio-channels=7.1,5.1,stereo` (56d1a5d).
- **TrueHD + seeking:** rapid seeks break ffmpeg's spdif MAT packer ("Unusual frame timing …
  not implemented") → Denon shows DTHD but silence. Live recovery that worked: aid no →
  aid 1 → one exact seek. Now automatic: MpvController watches `seeking` and, when the AO is
  spdif-truehd, re-opens the track + exact-seeks 700 ms after seeking settles. If it ever
  isn't enough: a newer mpv/ffmpeg build (warning literally says update FFmpeg).
- Analyzer clean, web build OK. **Untested on ELKO** (except the live IPC proofs above).

**Part 2 (needs ELKO with nobody watching):** bitstream ~2 drops/min (PCM = 0, so it's
the spdif/WASAPI timing — bitstream is non-negotiable); 1-drop/s stuck state after an
audio reinit mid-movie; startup buffering glitch (cache empty at start); one screen
flash at player start (likely target-colorspace-hint); confirm pad A in the uosc
subtitle menu actually switches tracks.

**Release plan (Matt, 2026-10-01):** after part 1+2 → one public GitHub release. Then
betas like NASRadio: built on ALPINE from a clean `git archive` export in a temp folder
(NOT the repo, one build at a time, no stacked/retried SSH — see Claude memory
alpine-ssh-connection-limit), published to the NAS updates folder with
`channel: beta`; GitHub only gets releases Matt calls. NASRadio reference:
scripts/beta.ps1 + scheduled task NASRadioBeta, update_service `_isNewer`.

## Earlier (2026-10-01 ~05:15 UTC) — scanner: background mode, renames keep resume/subs, [Label] versions (c9aa354, deployed)

- Context: another Claude's `/root/place_finished.py` (TrueNAS cron, 30 min) places
  movies into /mnt/scratch/movies (→ /movies-ssd) or /mnt/NAS Storage/movies (→ /movies)
  and renamed the library to "Title (Year) - [Label]". NASCinema had not scanned since
  the 09-28 restart (there is NO scheduled scan — only POST /api/scan).
- **API:** `POST /api/scan` (waits, returns counts — the app's Library button) or
  `POST /api/scan?wait=false` (background; returns at once) + `GET /api/scan/status`
  (running, current file, live counts incl. `carried`, error). One scan at a time.
  NOTE the route is /api/scan, NOT /api/movies/scan.
- **Renames:** a renamed/moved file is re-added under a new MediaFile id; before the
  old row is pruned, the successor (same movie, duration within 5 s) inherits
  watch_progress (resume + subtitle choice — it would otherwise CASCADE away),
  strip-job history and data/subs/<id> (server subs + offset). Unmatched titles now
  reuse the existing unmatched movie with the same title+year (no duplicates).
- **Versions:** `- [Label]` suffix → edition name (plus the old keyword list).
- Tested in the live container against /tmp/t + /tmp/td (fake title, rows cleaned up): 12/12.
- First big scan started 05:14 UTC (background). Next: give the placement Claude the
  call (`curl -s -X POST 'http://localhost:8400/api/scan?wait=false'` once at the end
  of each placement run). Still-open player items are in the 09-29 entry below.

## Earlier (2026-09-29 ~04:30 UTC) — 24p stutter ROOT CAUSE found; b46 installed, b47 building

- **Measured on ELKO (movie mode, 23.976 Hz via Denon), dropped frames / 30 s:**
  app's embedded player ~20 · mpv fullscreen alone 0 · mpv fullscreen +
  display-resample 0 · **mpv --wid'ed into a blank window that never repaints 0**.
  So embedding is fine; Flutter frames are the problem — every Flutter frame
  makes DWM re-compose our window with mpv's child, and at 24p it slips.
- **b46 (installed on ELKO):** player_screen's 250 ms poll + 2 s cache refresh
  no longer setState on the native leg (nothing they drive is visible; stats
  panel excepted). Movie-page trailers on Windows go to native mpv (SDR too).
  **Not yet measured in the real app** — next: read frame-drop-count over the
  app's IPC pipe during a movie; expect ~0.
- **b47 (building):** fullscreen hero reel → `HeroReel` (hero_reel_native.dart):
  embedded full-window mpv reused via loadfile, hidden until frames flow;
  scrim + logo + ratings rendered from a RepaintBoundary once per trailer →
  premultiplied BGRA file → mpv `overlay-add` (id 3, alternating 2 files since
  mpv maps them). Home hero (rails over it) keeps the texture player. Verify:
  logo overlay lines up, advance/Left/Right, B out of fullscreen, open a movie
  from the reel, and drops ≈0.
- **Latent PWON trap:** TheaterControl.onPlayStarted → DenonControl.powerAndSelect
  with `power: prefs[kDenonPowerPref] ?? true` — if the Denon option is ever
  enabled in Settings it defaults to powering the Denon ON (Matt: never PWON).
  Currently disabled on ELKO (no denon/tv prefs set). Default should be false.
- `house_elko` (ADMS) = movie/game switch; call in-process on NAS if the tool
  isn't in the session. After movie mode, the TruMotion popup is needed
  (one-liner in Claude memory c2-trumotion-popup-fix). A first movie-mode
  switch gave no picture; game → movie re-handshake fixed it.

## Earlier (2026-09-28 ~09:45 UTC) — trailer-end crash fixed (b45), TruMotion, 24p stutter

- **Crash after the movie (fixed in code, b45 = e219aef):** Matt played Land Before
  Time's trailer on its movie page; the app died the moment it ended. Same fault as
  the franchise crash (flutter_windows +0x2c4527, Skia GrDirectContext::flush): the
  trailer page made a TrailerPlayer per trailer and disposed it while the pop
  animation still drew its texture. Now: one static shared TrailerPlayer for all
  movie-page trailers (never disposed; callbacks rebindable), every exit through
  `_close` (texture out → endOfFrame → stop → Navigator.pop), PopScope(canPop:false)
  funnels other backs into it. media_kit already runs keep-open=yes, so EOF itself
  doesn't free the texture. **Verify on ELKO:** play a trailer to its end ×3 and B
  out mid-trailer ×3 before calling it fixed.
  - Side effect: Mac `dart format` reformatted all of bp_movie_screen.dart (~890
    lines, style only) in that commit.
- **C2 TruMotion greyed out on the movie path:** the fix is the webOS popup on
  HDMI_2 ("Denon AVR", bluray.png, Matt presses OK) — documented in the expanded
  memory file since 09-23; re-run whenever TruMotion greys out.
- **24p stutter still open:** ~1 dropped frame / 1.5 s in the embedded (--wid) mpv.
  `d3d11-flip=no` made the player flash on resume → reverted (mpv.conf back to
  mpv.conf.bak-20260928-0138). Next, when Matt isn't watching: mpv own fullscreen
  window, video-sync=display-resample, vo/gpu-api variants.

## Earlier (2026-09-28 ~07:00 UTC) — National Treasure night 2: subtitle drift, stream pool bug

- **Stream DB-pool bug (fixed, deployed 63cb60c):** /api/stream/{id}/direct held its
  Depends() session for the whole StreamingResponse; each seek added a long-lived
  stream → QueuePool (5+10) exhausted → 500s → mpv "Seek failed / Corrupt file" →
  frozen after a rewind. Now a short-lived SessionLocal lookup. Tested with 25
  concurrent streams: DB requests + a seek still instant.
- **Subtitle drift was the FILE, not the player.** The remux's SRT tracks ("full",
  "SDH (full)") drift in sections vs the dialogue (center-channel cross-correlation,
  /tmp/driftmap.py + fine.py in the nascinema container): ok 0-25 min, +2.0-2.5 s
  late 26-41, ok 41-74, ~0.6 early 75-97, +3.5-4.3 late 1:41-1:42, ~0.6 early after.
  mpv verified: sub-delay 0, shows each cue within 0.05 s of the file, A/V in sync.
- **Fix used tonight:** re-timed Matt's own track section by section →
  data/subs/1075/en-fixed.vtt (1457 cues), loaded live via mpv IPC (sub-add /
  sub-reload on the app's pipe — IPC accepts extra clients). Matt: "close enough".
- **TODO next (Matt: "sooner rather than later"):**
  1. Subtitle timing adjuster in the Windows player's Y menu (Earlier/Later 0.1 s,
     Reset), saved per file (PUT /api/subtitles/{id}/offset exists), applied at mpv
     launch (--sub-delay; _loadSubs applies it before mpv exists today).
  2. App must remember an external/server subtitle as the default for a movie
     (resume currently falls back to the embedded track; the app saves subtitle
     null on exit).
  3. Track Manager "Check subtitle timing": run the drift map per movie, flag
     drifting tracks, offer the automatic re-time (keep noisy action/music windows
     at original timing; fine 10 s-step pass at jumps).
  4. Other Claude's place_ssd.py saturates the HDD pool while streaming — pause it
     during playback (or throttle).

## Earlier (2026-09-27 ~06:30 UTC) — movie night fixes (b40 published)

- **Movies wouldn't play on ELKO** since the backend moved to the NAS: the play
  decision handed native clients the container path (/movies/...), mpv
  "Errors when loading file", dead error screen. f75e4c4 (deployed): only
  Windows-openable paths are sent; otherwise ELKO streams /api/stream/{id}/direct.
- **b40** (published): button legend via osd-overlay (mpv 0.41 stopped
  expanding ${osd-ass-cc/0} for IPC array show-text → raw ASS wall); failed
  player start: B always backs out + plain message; Read more (▲ to the
  description, A opens bp_read_more panel) on movie + franchise pages; app
  uses a direct NAS path only if File.exists, else streams.
- **Pushed, NOT deployed** (Matt was streaming through the backend): 11cd779
  backend settings.native_path_map (blank = stream). To restore direct SMB
  reads: Matt saves NAS creds on ELKO for \\192.168.0.248\Totally Legal Movies
  (his password), then set NASCINEMA_NATIVE_PATH_MAP=/movies=\\192.168.0.248\Totally Legal Movies
  in .env and deploy.
- **b41** (published): uosc progress=never (was an always-on line — embedded
  mpv is never "fullscreen"), volume=none, ▲/▼ = flash-timeline + a compact
  legend pinned above the timeline (previewed with ffmpeg's libass). The uosc
  change was also hand-applied to ELKO's mpv-config (backup
  uosc.conf.bak-20260926-2252) before b41.
- **b42** (published): Start over (round replay button after Resume when
  there's a resume point; startAt 0), Resume shows progress as a strip on the
  button, replay/My List hints replace the audio line (fixed height); legend
  fades with uosc's timeline (flash_duration 3000, also hand-set on ELKO).
- **Updater fixed in b44** (installed on ELKO by hand, verified 0.9.0+44):
  the app self-terminates (Process.killPid) after launching the script; mpv
  dies with it (kill-on-close leash); the script force-closes the app after
  15 s and stops any mpv whose command line has nascinema-mpv. b43 failed
  (web build: update_service imported mpv_controller, i.e. dart:ffi); no release.
- Backend 5b3a6fb deployed (native_path_map, blank = stream).
- Still open: ~39 GB test copies in /mnt/scratch/nascinema-strip-test (delete on
  Matt's word).

## Earlier (2026-09-27 ~05:00 UTC) — franchise-page crash on ELKO: diagnosed, fix in b38

- Every Big Picture franchise page crashed the Windows app (freeze, then close).
  ELKO event log: nascinema.exe 0.9.0.37, flutter_windows.dll, c0000005 at
  +0x2c4527 — same offset twice (Land Before Time, National Treasure).
- Symbolized with the engine's own PDB (Flutter 3.47.1, engine 5d531788, GCS
  windows-x64-release/windows-x64-flutter.zip; DLL timestamp matched): Skia
  **GrDirectContext::flush**. Ruled out: data, images (all decode), Dart layout
  (real page renders in a test), GPU resets (none).
- Cause (best fit): home pushed pages while the hero trailer's media_kit video
  texture was live and stopped it up to 1 s later (route poll); a focused
  franchise tile also made the hero swap trailers at that moment.
- Fix a3f4499 → **v0.9.0-b38**: _pushPage + BpHero.pauseForPage (video out of
  the tree → frame → stop player → hold poll) / resumeAfterPage; franchise
  tiles don't swap the hero. **Confirmed by Matt on ELKO — no crash.**
- **v0.9.0-b39** (published): movie-page overview 3 lines (audio line no longer
  hits the More-in band); franchise page overview 3 lines, rail at 500, small
  franchises (<=5) 250x375 posters, titles clear the hints.
- Tool for next time: scratchpad pdbsym.py (MSF/DBI reader) maps an RVA to a
  function without LLVM.

## Earlier (2026-09-27 ~00:10 UTC) — Track Manager Phase B LIVE

**Done:**
- Reprobed the other Claude's 97 stripped files (29 are NASCinema movies; the
  rest are Animaniacs): library plan went 70.1 GB → **5.0 GB** (57 files;
  Lost World 3.0 GB, Braveheart 1.8 GB, the rest subtitle crumbs).
- Fixed a latent reprobe bug (scanner.apply_probe clears+flushes old track
  rows first — (file, index) unique constraint).
- Phase B: app/strip.py + strip_cmd.py + strip_worker.py, strip_jobs
  (migration 0015), API (/strip, /jobs, cancel/undo, /confirm). Worker =
  its own container `nascinema-strip` (only rw mount of the movies), stages on
  /mnt/scratch/nascinema-strip, waits while load > 8, heartbeat
  data/strip_worker.json, deletions logged to data/strip_deletions.log.
- Tests: 18 unit (backend/tests), 20/20 end-to-end (tests/integration_strip.py
  in a throwaway container), real Kill Bill 19.4 GB copy: 3.6 min, 31 → 2 subs
  (English PGS kept), audio + 19 chapters kept, original byte-identical.
- NAS: compose + deploy.sh installed from the repo (backups *.bak-20260926-1704-
  pre-strip); SSD movies folder /mnt/scratch/movies mounted as /movies-ssd
  (ro backend, rw worker; MEDIA_DIRS=/movies:/movies-ssd).
- App: Big Picture Jobs tab etc.; release **v0.9.0-b37** (first build-only
  release) — built green on Actions (tag check passed) and PUBLISHED; the
  server advertises 0.9.0 build 37.

**Left for Matt:** /mnt/scratch/nascinema-strip-test holds ~39 GB of my test
copies (Kill Bill ×2 + synthetic) — delete on his word. Nothing has been
stripped in the library; he starts strips from the app.
**Lesson:** ADMS run_command caps at 300 s — run anything longer detached.

## Earlier (2026-09-26, ~23:00 UTC) — Batch 3: Track Manager Phase A (LIVE, app 0.9.0)

**Deployed:** backend 782bcc0 (22:11 UTC; migration 0014 ran; live plan =
79 / 70.1 GB / 15 protected), app **0.9.0** released via Actions (first run on
the Node 24 action versions — green) and published with deploy.sh --release.
**Releases are now build-only by default** (907045f): ship fixes as tag
`vX.Y.Z-bN` with pubspec X.Y.Z+N; bump the version only for a finished
feature set (README rule 2; Matt, after 0.5 → 0.9 in two days). Next ship of
fixes = v0.9.0-b37. **0.9 = Track Manager: Phase B ships as 0.9.0 builds,
not 0.10** (Matt).
**Pushed, not deployed:** 042f52f spelled-out language names count as dubs
(Matt said yes) — deploy together with the stripped-files reprobe.
**Done:** 63bda4d backend (app/track_rules.py = spec §3
verbatim; /api/track-manager/plan, /file/{id}, PUT /protect/{movie}; migration
0014 movies.track_protect; backend/tests/test_track_rules.py — 9 pass, run
`python3 -m unittest discover tests` in backend/), 8c613aa Big Picture screens
(menu → Track Manager; list + per-movie detail; Y = protect).
**Dry run on the live DB (read-only, in-container):** 79 files to strip,
70.1 GB, 2 foreign-default, 15 protected (all genuine), 0 no-English, 164 clean.

**Waiting on:** the other Claude (manual strip run in progress) to confirm
nothing of theirs runs in the `nascinema` container → then plain deploy.sh
(runs migration 0014) → release 0.9.0 (app) → reprobe the files they
stripped so the preview isn't stale.
**Phase B (writes files) needs Matt's separate go:** separate strip-worker
container (rw mount; main backend stays ro), stage on /mnt/scratch SSD,
verify, originals renamed `.pre-strip` until Matt presses "Confirm & free
space" (no automatic deletes). Must also carry attachments (`-map 0:t?`,
ASS fonts) — the DB doesn't store attachment streams.
**Open rule question:** untagged "Russian"-titled tracks survive the regex.

## Earlier (2026-09-26 late night) — Batch 2: Roku 0.2.1 (complete)

**Done**
- Roku had **no movie page** (every poster played instantly; git shows it never
  had one — Matt remembered one, likely the fullscreen hero). Built:
  MovieScreen (logo + sequel line, rating row, overview, Play/Resume/Play from
  start, Audio & Subtitles, My List), OptionsPanel on the **\* key** everywhere
  (version/audio/subtitles, Roku-unplayable TrueHD/DTS-HD/PGS greyed, Flag a
  problem), progress saving (10s + on exit; keeps the subtitle other apps
  remembered), downloaded subs side-loaded as WebVTT, hero sequel line.
  Mid-movie: subtitles switch live; audio/version restart at the same spot
  (mid-stream audio switch breaks Roku's MKV demuxer).
- CI: .github/workflows/roku-lint.yml (brighterscript) — caught `pos`/`box`
  reserved words on its first run.
- GitHub Actions bumped to Node 24 majors; Linux jobs pinned to ubuntu-24.04
  (ubuntu-latest → 26 on 2026-10-19). First real test = next release tag.
- NAS hard crash ~21:15 UTC: Nvidia (GPU) memory error per the other Claude —
  not NASCinema. Backend came back healthy on 5db3902.
- Zip: ~/Downloads/NASCinema-roku.zip (0.2.0). Checklist: Batch 2 section.

**Unknowns for Matt's test:** whether Roku's own * menu intercepts the key during
playback; embedded-subtitle mapping (by order of text tracks) — /cast/log
lines "subs: want …" and "audio: viewer picked …" show what happened.

- 0.2.1: Franchises row (after Continue Watching, like ELKO) + FranchiseScreen
  (logo over 'N movies · years', posters in release order; Back from a movie
  returns to it).

**Next:** Batch 3 — Track Manager (read docs/SPEC-track-manager.md first), TV
shows plan (needs a session with Matt), Prowlarr/Transmission from NASRadio.

## Earlier (2026-09-26 night) — franchise logos, Mac clone, repo scrub

**Done**
- Franchise logos (5db3902, deployed 21:11 UTC): TMDB collections have no logos,
  so `get_franchise_logo` borrows one from the franchise's movies (a logo shared
  by 2+ parts, else the part titled like the franchise, else the earliest part
  whose title starts with it). 35/39 franchises have one; Batman (DC Animated),
  Almighty, Jump Street, Peanuts fall back to text (no usable TMDB logo).
- Working copy moved: **~/Programming/NASCinema on the Mac**, cloned from GitHub
  (the source of truth). CLAUDE.local.md copied in (git-ignored); Claude memory
  copied to the new project path. The ALPINE checkout is no longer the working
  copy — nothing in it was deleted.
- Public-repo scrub (f3e7dfc): internal network details moved to CLAUDE.local.md.
- deploy.sh pulls backend code from GitHub (push first, then deploy).

**ALPINE checkout — untracked leftovers (not in git, kept; Matt decides):**
backend/cleanup_stale.py, fix_trailer_audio.ps1, repair_run.py, repair_log.txt,
repair_manifest.json, scan_once.py, scan_result.json, restart_*.log,
release_out.log, frontend/build_web.pid, frontend/web/{favicon.png,icons/,manifest.json}.

**Next:** bump GitHub Actions (Node 20 warnings); Batch 2 (Roku catch-up);
Batch 3 (Track Manager, TV shows plan, Prowlarr/Transmission); library rescan
(waiting on the other Claude); git-history scrub is Matt's call.

## Earlier (2026-09-26 afternoon) — Batch 1 built; releases moved to GitHub Actions

- **Batch 1 (0.8.0):** Big Picture search (Y), Franchises row (animated
  BpFranchiseTile) + franchise pages + "More in <series>", Cast + "More like
  this" (/api/movies/{id}/related), My List (watchlist, migration 0013),
  online subtitles in the picker (BpSubtitleSearch). Checklist for Matt's
  batched test session: docs/TEST-CHECKLIST.md.
- **ALPINE post-mortem (measured):** repo + build output on D: = 10 TB
  5400-rpm HDD; Gradle's 16 workers saturated it → AAPT2 daemon timeouts,
  and (with my heavy SMB traffic) whole-machine freezes. My first "memory"
  theory was wrong (48 GB RAM, 42 free). Fixes: gradle.properties (2 workers,
  no resident daemons, 3g heap), release.bat guard/priority/error handlers
  (08cdf92, 47e3074) — and **builds moved off ALPINE entirely**.
- **Releases = GitHub Actions** (.github/workflows/release.yml, a554aef):
  tag vX.Y.Z → Windows/Android/web built on GitHub → GitHub Release; NAS
  `deploy.sh --release vX.Y.Z` (installed 13:14; old one backed up
  deploy.sh.bak-20260926-1314-pre-ghrelease). Plain deploys = backend code
  only now. Repo is PUBLIC (github.com/simpson1045/NASCinema); pushed.
- Open: Android signing — CI uses its own debug key unless an
  ANDROID_DEBUG_KEYSTORE secret is added (phones need a one-time reinstall
  otherwise). CLAUDE.md/HANDOFF contain internal network detail and are public
  — scrub before any real public launch.

## Earlier (2026-09-26 evening) — 0.7.3; ALPINE crash post-mortem

- 0.7.3: logo centred over the rating row on Big Picture's home hero + the
  mouse-UI home hero (every logo-over-a-line uses bpLogoOver now); Roku 0.1.11
  centres in home mode too (centerInfo).
- ALPINE froze (no SSH/RDP/keyboard) ~08:15 UTC after stacked SSH sessions +
  a release build; Matt hard-reset it. The first rebuild failed on AAPT2
  "Daemon startup failed" (post-crash hiccup, 29-min Android step); a retry
  hours later built clean in ~6 min. Rules now in memory
  (alpine-ssh-connection-limit): short ALPINE commands only, no retry-stacking,
  watch builds via job_status on the NAS (a file-only watcher waited all night
  on a build that had already failed).

## Earlier (2026-09-26 ~08:00 UTC) — 0.7.2 content ratings, logo rule

- movies.certification (migration 0012) from TMDB release_dates in
  settings.rating_region; backfill done (212 rated, 7 none). Badge after the
  year in bpMetaRow (hero, fullscreen, movie page, picker) + Roku 0.1.10.
- UI rule (memory logo-centered-over-line): logos centre over the line
  beneath via bpLogoOver() — hero fullscreen, picker header, movie page.
- Deploy note: after starting deploy detached, confirm the container
  StartedAt changed — health 200 can be the OLD process before the restart.

## Earlier (2026-09-26 ~07:30 UTC) — 0.7.1 Xbox glyphs, picker polish

- Kenney Input Prompts 1.5 (CC0) — full pack in frontend/third_party/
  kenney-input-prompts (4,667 files; copy big trees on ALPINE, not over SMB).
  App ships 14 Xbox PNGs (assets/prompts/xbox, `widgets/pad_hints.dart`:
  PadIcon/PadHints). mpv legend uses the Kenney Xbox font
  (mpv-config/fonts/kenney_input_xbox_series.ttf, family "Kenney Input Xbox
  Series"; codepoints in the pack's *_map.txt, e.g. color A U+E00C).
- tracks.py clean_title + generic-name rule ("Original · English DTS-HD MA
  5.1", "SDH (full)"). Picker: "Automatic" subs only when a forced/default
  track exists (says which); else default Off. Picker header = clearlogo.
- Deploy tip: run deploy.sh detached (`setsid … > /tmp/nascinema_deploy.log`)
  and poll — deploy + slow startup exceeds the 300 s run_command cap.

## Earlier (2026-09-26 ~07:00 UTC) — 0.7.0 versions/audio/subtitles picker

- Backend `app/tracks.py`: version_label (edition → filename [tag] not an
  encode tag → quality summary), quality_label, track_rows (audio/subtitle
  with mpv 1-based ids, embedded title, "English · DTS-HD MA · Mono" desc,
  lossless/commentary/default/forced). Movie detail files now carry label,
  quality, audio_tracks, subtitle_tracks; versions sorted best-first.
- Big Picture movie page: 3rd button "Versions & Audio" → BpTrackPicker
  (bp_track_picker.dart, Version|Audio|Subtitles columns; test
  track_picker_test.dart). Picks remembered per movie in SharedPreferences
  `bp_pick_<movieId>`; Play → PlayerScreen(fileId, audioTrack, subtitleTrack,
  versions) → mpv --aid/--sid.
- Player: ▼ or uosc "Versions" button (script-message nascinema-versions) →
  uosc open-menu; choosing sends nascinema-version <id> → loadfile replace -1
  start=..,alang=.. in place (mpv 0.41 on ELKO). Button legend via
  show-text (ASS) 2.5 s after start + on ▲/▼.
- ANH (movie 184) versions: 1007 UHD remux, 1008 4K77 (aid 3 = 1977 mono),
  1009 Harmy, 1010 Respecialized — all label correctly.
- Still TODO: Roku picker; online subtitle search in Big Picture; audience
  RT score source; Roku logo_subtitle.

## Earlier (2026-09-26 ~05:55 UTC) — 0.6.2, trailer rules, sequel logos

- **Trailer order now:** pin → Apple 720p+ → YouTube official (1080p bar) →
  Apple 480p last resort → backdrop (`_APPLE_WEAK_LINES=700`). Matt picked
  this after Apple's 480p/32 kbps National Treasure trailers "looked like
  shit". Apple HDR = HDR10/HDR10+ only; Dolby Vision-only (Apple originals,
  dvh1 P5) → SDR master; HDR mux failure → SDR fallback.
- Rebalance job re-running (POST apple-upgrade?replace_pins=true, started
  05:52 UTC): results apple / already / youtube / apple-sd / kept / none.
- **Sequel logos:** `metadata.get_movie_logo_info` prefers a logo no
  collection sibling shares; if only the shared franchise wordmark exists →
  `logo_subtitle` ("VIII · The Big Freeze") drawn gold under it (`bpLogo`
  in bp_hero.dart). Roku doesn't render logo_subtitle yet.
- **Trailer screen (0.6.2):** mpv only if `/trailer/source` says hdr; mpv
  mode gets playerPad + flash-top-bar; B closes.
- Deploy gotcha: a full deploy while release.bat is building on ALPINE failed
  with "tar: Unexpected EOF" (build writing files) — it aborted before the
  restart (set -e). Re-run after the build. A full deploy ALSO publishes
  backend/updates, so write the CHANGELOG notes before it.
- Movie player UI (uosc) confirmed loading on ELKO via mpv.log; Matt hasn't
  reported on the in-movie controls yet.

## Earlier (2026-09-26 ~05:20 UTC) — player glow-up (0.6.1), Apple upgrade done

- **Apple trailer upgrade finished:** 219 checked → 195 now Apple, 22 kept
  their YouTube/none (Apple has nothing), 2 already Apple.
- **Movie player UI (0.6.1):** uosc 5.13.0 + thumbfast bundled in
  `frontend/windows/mpv-config/` (CMake installs it next to the exe; mpv gets
  `--config-dir`). Before this, ELKO's mpv-config held only an empty mpv.conf
  → no on-video UI at all. Theme: `script-opts/uosc.conf` (navy + amber,
  scale 1.4). thumbfast gets `--script-opts=thumbfast-mpv_path=<mpv>`.
  Controller in the player: `playerPad()` in player_view_native.dart (A pause,
  ←/→ ±10 s, LB/RB chapter, X audio, Y subs, Start menu, ↑/↓ flash UI; menu
  open → keypress UP/DOWN/ENTER/ESC; menu state from
  `user-data/uosc/menu/type` + a local hint). **Untested on the TV** — Matt
  is updating mid-movie (National Treasure); watch for flags.

## Earlier (2026-09-25, late night) — Apple TV trailers + HDR (0.6.0, Roku 0.1.8)

- **Apple TV is the first trailer source** (`backend/app/apple_trailers.py`):
  TMDB → Wikidata P9586 → tv.apple.com uts catalog → HLS master → ffmpeg copy.
  Main `<id>.mkv` = HDR10/HDR10+ when offered (else best SDR), `<id>.sdr.mkv`
  = SDR copy for HDR titles. `GET /api/movies/{id}/trailer` serves SDR by
  default, `?variant=hdr` the master. Settings: `trailer_region`,
  `trailer_locale`, `apple_trailers`. Order in ensure_trailer: pin → Apple →
  YouTube → backdrop. Source JSON: `GET /api/movies/{id}/trailer/source`.
- **Library upgrade job** `POST /api/trailers/apple-upgrade?replace_pins=true`
  started ~04:15 UTC Sept 26 (poll GET). Downloads beside current trailer,
  swaps only on success; clears a pin only when Apple replaced it (list in
  the GET response `unpinned`). Runs inside the backend process — a restart
  kills it; re-POST resumes (skips "already").
- **Pins before the upgrade** (restore by PATCH trailer_youtube if wanted):
  56 BHC3 BhfZMtv9XuE · 97 Grown Ups 1m-NrYetgOU · 100 Chamber oQtgBqXMgv0 ·
  106 Sorcerer's q4ist4jH6uU · 108 Home Alone 2 k0kJieJ1k6k · 148 European
  Vacation A3OzNWTU2h4 · 155 Pulp Fiction s7kH1WYp_j8 · 184 Star Wars
  vZ734NWnAHA · 186 AotC gYbW1F_c9eM · 187 RotS 5UnjrG_N8hU · 185 TPM
  J3kyYFHdRsM · 191 T2 CRRlbK5w8AE · 1 Empire e0QkbuRaEDc · 206 Land Before
  Time 4BInhb4GkG8 · 221 Patriot OpKR4qTOVgI · 223 El Dorado JcOfJwN0bdY (no
  Apple — stays) · 224 Running Man b6rbNlkWscI · 228 School of Rock
  KdzWQT0wLCY · 229 Terminator nGrW-OR2uDk.
- **HDR trailers (clients):** Settings → Display → "HDR trailers" Auto/Always/
  Never (default Auto, per device; `hdr_prefs.dart`). Windows Auto = registry
  `MonitorDataStore\*\HDREnabled` (ELKO: 1 on DON + GSM entries). HDR →
  Big Picture fullscreen trailer plays via native mpv (`buildPlayerView`);
  hero stays SDR. Roku 0.1.8 auto-detects via GetDisplayProperties and adds
  `&variant=hdr` (hero too). Roku zip in ~/Downloads/NASCinema-roku.zip.
- **NAS was memory-starved** (30/32 GB, no swap; Sonarr 90% CPU, remuxworker)
  → a backend restart took ~3 min (import of FastAPI crawled). Not a code bug.
- **docs/SPEC-track-manager.md** (from the chat Claude) now in the repo —
  queued after Apple trailers + Big Picture.
- Next: Big Picture search (Y → on-screen keyboard), then Track Manager.

## Earlier (2026-09-25, night) — flag button (0.5.9+25), library rescan on hold

- **Flag button:** View (controller) / F8 anywhere → `POST /api/flags` with
  top screen, movie, trailer/movie + position, app version, context,
  screenshot (`<data_dir>/flags/<id>.png`). **Read open flags at the start of
  every session:** `curl -s http://127.0.0.1:8400/api/flags` on NASHOST;
  resolve with `PATCH /api/flags/<id> {"resolved":true,"resolution_note":…}`.
  Screens register via `FlagService.register(owner, screen, baseUrl, info)`
  (bp-home, bp-movie, bp-trailer, player, library, movie-detail). View is
  no longer Back (B is). Mid-movie screenshots lack the mpv picture.
  Flag #1 = smoke test (resolved).
- **Library rescan ON HOLD:** another Claude is replacing movies and stripping
  foreign audio/subs right now. 38 movies currently have no playable file
  (mid-replacement), 142 stale media_files rows (42 features, 100 extras).
  When Matt says it's done: `POST /api/scan` (long — run detached),
  `POST /api/reprobe`, show Matt the stale-row list before pruning, then
  retry the 40 movies without trailers (their `.none.json` markers are stale).
- 6 files have zeroed headers (unfinished torrents, Jun 29): HP 3/6/7/8 Open
  Matte x265 copies + Blue Collar One for the Road / Rides Again — told Matt.
- `POST /api/reprobe` ran once: first-ever media_streams for 261 files.
- **Trailer quality:** 1080p YouTube ≈ 3 Mbps median (86 trailers), 4K ≈ 10
  Mbps (65). Ideas: allow the m3u8 H.264 1080p (~4.3 vs 2.6 Mbps; needs the
  MKV-merge fix), Apple TV trailers (4K DV, not tried), previews cut from
  Matt's own files (best). Asked Matt whether 4K trailers also look soft (if
  so, suspect the player path).

## Session (2026-09-25, late) — trailer decode, quality labels, trailer identity

**Shipped:**
- **0.5.6+22 — trailers decode in software** (`hero_trailer_native.dart`,
  `hwdec: 'no'`). Matt saw a dotted "golf ball" patch mid-frame every few
  frames on ELKO (RTX 3070); the cached files decode clean on the NAS, so
  hardware VP9 decode is the suspect. **Awaiting Matt's check** — if it
  persists, look at the texture handoff next.
- **0.5.7+23 + Roku 0.1.7 — quality labels judged by 16:9-equivalent lines**
  (`max(h, w*9/16)`), not raw height. Cropped scope files (1920x816) showed
  "720p"; 102/210 files were mislabeled. Same `_lines()` fix in the trailer
  quality bar (it was rejecting cropped widescreen trailers). Test:
  `frontend/test/quality_badge_test.dart`.
- **Manual trailer pick always wins** (`1d03173`) — T2's 4K re-release
  trailer was beating the pinned original.
- **Library quality/YIFY report** for the other Claude:
  `D:\Temp\library_quality.json` on ALPINE (near-full rebuild territory).

**Trailer hunt (manual pins, frames checked by eye + audio language checked):**
- The Running Man (id 224) → `b6rbNlkWscI` (4K Cinema Trailer, English). The
  old one was German audio — frame checks can't catch audio; always check
  the audio language on search finds.
- European Vacation (id 148) → `A3OzNWTU2h4` (Trailer World, clean digital).
  The old one was a dusty 35mm print scan with rounded corners.
- `_fetch` now records `"pinned": true` / `"official": false` in
  `<id>.source.json` for manual picks (it wrote `official: true` for
  everything). **Code change needs a backend restart to take effect** — not
  done; rides along with the next deploy. The two files above were corrected
  by hand.

**Apple TV trailers — researched Sept 25 (not built yet):**
- Pipeline that works: TMDB id → Wikidata SPARQL (P4947 → P9586 "Apple TV
  movie ID", batch all ids in ONE query; WDQS was rate-limiting 1 req/min) →
  `https://tv.apple.com/api/uts/v3/movies/<umc>?caller=web&sf=143441&v=90&pfm=web&locale=en-US&utscf=…&utsk=…`
  (utsk/utscf scraped from any tv.apple.com page) → `playables.*.itunesMediaApiData.movieClips[].hlsUrl`
  → yt-dlp on the m3u8 directly (yt-dlp refuses tv.apple.com URLs as "DRM";
  trailer HLS has NO keys). Pick audio by `ba[format_id*=ac3]` (acodec shows
  "unknown"). Use `aec=UHD`. Prefer the SDR variant for the hero (HDR PQ
  variants exist; the texture path is SDR).
- Apple web search / iTunes Search API do NOT work for store movies (web search
  = Apple TV+ only; iTunes search returns 0 movies). iTunes lookup-by-id works.
- Survey of 219 library titles (script was /tmp/apple_survey.py on NASHOST):
  203 have an Apple trailer. vs current YouTube: 64 same-tier 1080p where Apple
  is ~2.5–3x bitrate (7–11 Mbps vs 2–4) usually with 5.1 AC-3; 15 Apple 4K
  (many HDR, 12–25 Mbps); 35 toss-ups (Apple 1080p vs YouTube 4K); 41 Apple
  worse (SD 480p ~2 Mbps — keep YouTube); 28 movies with no trailer today get
  an HD/4K Apple one. Waiting on Matt re: whether YouTube 4K looks soft.

**Later, Sept 25 — dubbed trailer audio (0.5.8+24):**
- **Root cause of German trailers:** YouTube auto-dubs trailers (8+ audio
  tracks); `-S res,br` outranked yt-dlp's default `lang` sort, so the audio
  track was picked by bitrate and dubs edge out the original by ~0.004 kbps
  (Empire picked pt-BR). Now `-S lang,res,br`. Deployed (full deploy).
- The 16 trailers with dub tracks were re-downloaded (same video key). Empire,
  Inglourious Basterds and Star Wars came back 1080p (YouTube stopped
  offering 4K), so their old 4K video was remuxed with the new original
  audio. Backups (`.mkv.bak`, `.mkv.1080`) deleted on Matt's say-so.
- **Whisper audit of all 166 cached trailers** (faster-whisper small, CPU,
  venv `D:\Temp\whisper-venv` on ALPINE; `D:\Temp\langcheck.py`,
  results `D:\Temp\langcheck.tsv`): everything English except
  **Beverly Hills Cop III** (German — the cached file was `hakuZ8xvJ4Q`
  "Kino Trailer Deutsch" though source.json said `XH3VbQMv-Nk`). Pinned
  `BhfZMtv9XuE` (1080p, English by Whisper, frames clean). Low-confidence =
  no dialogue (Freddie Mercury concert, JW Rebirth teaser, Die Hard 5 promo).
- **Recipe for future hand-picks:** frames AND Whisper on the audio
  (`D:\Temp\langcheck_dir.py <folder>`).
- **0.5.8:** `CursorAutoHide` (frontend/lib/widgets) — any pad press, right
  stick or key hides the cursor app-wide via a translucent top MouseRegion
  (beats buttons' own click cursor); mouse movement shows it. Test:
  `cursor_auto_hide_test.dart`.
- NAS scratch + stale `*.part` downloads deleted (1.9 GB). Still on ALPINE:
  `D:\Temp\langclips*`, `D:\Temp\whisper-venv` (reusable for audits).

**Still open:** 13 movies on search-picked trailers (all passed the Whisper English check) (Land Before Time, Big
Daddy, Big Fat Liar, Coming to America, Home Alone 2, Lethal Weapon 2 & 3,
Miracle on 34th St, Christmas Vacation, Osmosis Jones, Space Jam, Santa
Clause 2, Waterboy) — worth an audio-language re-check; Bruce Almighty +
Django are backdrop-only; 20 stale `.none.json` markers; 6 unprobed files
(DH1, DH2, HBP, PoA, two Blue Collar specials). Nothing pushed to GitHub.

## Session (2026-09-24) — NAS backend committed, public domain restored, release pipeline fixed

**Direction (Matt, Sept 24 — supersedes the Sept 13 "Roku primary, lossy OK"):**
Matt is switching back from Jellyfin to NASCinema for real (JF desktop has HDR
fullscreen issues + no controller support; Sonarr dropped). He loves the Roku
client but NOT its lossy audio. **ELKO is a main client again.** Complaint: the
ELKO app feels like the YTS website while the Roku feels like Netflix. Decision:
keep the mouse UI AND add a **"big picture mode"** (fullscreen, controller +
keyboard focus nav, Roku as the design source of truth, Netflix-style detail
page with a "Versions & audio" picker tucked behind a button). **No Shield — never
ordered.** TV shows (Jellyfin parity) will be needed eventually; not started.

**Done this session:**
- **Committed the Sept 13–14 work** (`e60ee2c`), byte-identical to what's
  running on the NAS: backend Dockerfile/entrypoint, `deploy/nas/` (compose,
  deploy.sh, .env.example), migration 0010 `media_streams` + `media_files.edition`,
  `POST /api/reprobe`.
- **NAS backend state** (`/mnt/NAS Storage/apps/nascinema/`): containers
  `nascinema` (:8400, host net) + `nascinema-postgres` (:5435) healthy; DB at
  migration 0010, 409 media_files, **0 media_streams rows — reprobe never run.**
  Health still reports version "0.3.7" (backend version string never bumped).
- **`nascinema.simpson1045.com` was DEAD since the TrueNAS move (~July):** no NPM
  proxy host existed for it (NPM #7 was an old mcp.* host, not NASCinema). The
  Roku (`MainScene.brs` m.base), ELKO's saved server, and the cast HTTPS base
  all use that hostname. **Matt added NPM proxy host Sept 24** → the NAS (:8400),
  LE cert (to Dec 23), websockets on, block-exploits off, advanced:
  read/send timeout 3600, proxy_buffering off, client_max_body_size 0.
  Verified: public health 200, update/check 200 from ELKO, Range → 206.
- **Release pipeline to the NAS:** `deploy.sh --updates` (installed on the NAS,
  backup `deploy.sh.bak-20260924-preupdates`) pulls `backend/updates` +
  `CHANGELOG.md` from ALPINE, `version.json` LAST, no restart. Full deploy uses
  the same ordering. `CHANGELOG.md` was never deployed before → the updater
  showed empty release notes; fixed. **Release = `backend\release.bat X.Y.Z N` on
  ALPINE (run as an ADMS start_job on NAS that SSHes to ALPINE — Gradle outlives
  the 300 s run_command cap), replace the CHANGELOG TODO stub, then
  `sudo bash "/mnt/NAS Storage/apps/nascinema/deploy.sh" --updates` on NASHOST.**
- ELKO was running **0.4.0+13 (Jul 1)** = the newest release on the server, so
  the Aug 23 work (hero trailers, theater hooks, TrueHD→LPCM) never reached it.
  **0.4.1+14 built + published Sept 24** (zip md5 abf6c6ab… verified on the NAS,
  served at the public URL with release notes). ELKO updates when Matt opens the
  app and accepts the prompt — first real test of the Windows self-update path.

- **ELKO updated 0.4.0 → 0.4.1 in-app (Sept 24) ✅** but the old .bat helper
  hung: a detached cmd has no console, so `tasklist|find` each got their own
  console window and `find` blocked on that window's keyboard until Matt hit
  Ctrl+C. **0.4.2 replaces it with a hidden PowerShell helper** (Wait-Process on
  the app PID → hidden robocopy → relaunch → deletes extract dir, zip, itself);
  dry-run tested on ELKO. 0.4.2 itself still installs via 0.4.1's old helper
  (one last Ctrl+C); silent from then on.
- ELKO had **no shortcut** to NASCinema (only `C:\NASCinema\renderer\nascinema.exe`);
  added Desktop (OneDrive) + Start Menu shortcuts Sept 24.
- Roku channel repackaged (`roku/roku-channel.zip`, no Thumbs.db) and copied to
  ELKO `Downloads\NASCinema-roku.zip`; Matt sideloads via the Roku's dev page
  (rokudev — password is Matt's, Claude doesn't enter it). Roku has developer
  mode on.

- **Roku home redesign (channel build 0.1.2) — Matt: "MUCH better" ✅.** Hero is
  full-bleed 1920x1080 behind everything (`home_scrim1.png` fades it into the
  rails + darkens the left); logo/meta/overview/dots upper-left on home, lower-left
  when the hero is focused (fullscreen). Trailer scaled 1.15x (2208x1242 @
  [-144,-159]) so 2.39:1 baked-in letterbox bars fall off-screen. RowList shows 2
  rows from y=540 so the next rail peeks; Continue Watching (any rail whose items
  carry `resume_position`) renders 480x270 backdrop cards + amber progress bar
  (resume_position s / runtime min), other rails 200x300 posters. **This is the
  design source of truth for big picture mode** — and the ELKO hero's
  centered info column is wrong: info goes left, like here.
  Roku dev password was reset Sept 24. **Roku zips go to the Mac's
  `~/Downloads/NASCinema-roku.zip`** (not ELKO — input switching).
- **Trailer letterbox handling (Roku 0.1.6, Matt: fullscreen "looks right") ✅.**
  Zooming trailers was REJECTED (chops titles/text) — never zoom or crop. Server
  measures each trailer's bars once (ffmpeg cropdetect → `<id>.bars.json`,
  `trailer_bars {top,bottom}` as fractions of a 16:9 screen, in `/api/home`
  featured items; short clips sampled from 15%, implausible readings = 0). Home:
  trailer slides up by its top bar, bottom lands under the rails. Fullscreen:
  centered, bars top and bottom. Black rect behind every playing trailer;
  backdrop hidden while it plays. Rails use RowList `fixedFocus` (focused rail
  stays in the top slot; floatingFocus left it half off-screen). Overview 760px
  wide over a darker left gradient (`home_scrim2.png`). Unexplained once: a
  Goblet of Fire trailer shown shrunk with side bars during the 0.1.4 slide — not
  seen since the fullscreen slide was removed.

- **Big picture mode step 1 — 0.5.0+16 published Sept 24 (NOT yet seen on ELKO).**
  `lib/screens/big_picture/` (`big_picture_screen.dart` + `bp_hero.dart`): fixed
  1920x1080 canvas in a FittedBox, Roku-parity layout (hero full-bleed, info
  upper-left, rails from y=540 with fixed-focus scrolling, wide Continue
  Watching cards, trailer slide/center via `Movie.trailerBars`, trailer view
  `BoxFit.contain` — never crops). One nav model in `_onKey` (arrows / Enter /
  Esc) that the controller will feed next. Boot: `ConnectScreen` → BigPicture
  when `startInBigPicture()` (pref `big_picture_start`, default ON, desktop
  only; Settings → Display toggle). Back on home → menu (Exit / Settings /
  Quit). Pushed pages (detail/settings) get Esc→pop via CallbackShortcuts.
  Mouse layout fix: hero info was centered by AnimatedSwitcher's default
  layout → now bottomLeft. `flutter analyze` runs clean from a local rsync copy
  on the Mac (`~/development/flutter`). NEXT: step 2 XInput controller, step 3
  big-picture movie page, step 4 Versions & audio (+ reprobe), step 5 player.

- **Trailer quality overhaul (Sept 24) ✅ (backend only, verified by numbers).**
  Picker now probes every candidate (manual + TMDB Trailer/Teaser + YouTube
  search "<title> <year> official trailer 4K") with `yt-dlp -J` and downloads
  the sharpest (res, then bitrate; no AV1, no HLS/m3u8 — TS won't merge to
  MKV). Bar: >=1080p, 2.8 kbps/line H.264 (0.7x VP9); nothing good -> backdrop,
  `<id>.none.json` for 7 days. Search guard is word-based (sequel numbers,
  other years, reactions/clips/AI upscales rejected). Re-pull: 12 trailers
  1-2.7 Mbps -> 4K 6-15 Mbps; Terminator 1.1 -> 2.8 H.264 (manual pick);
  Crystal Skull 3.9. **Chamber of Secrets (#100) still 1.3 Mbps** — its manual
  YouTube pick is gone and nothing on YouTube clears the bar. #125 is an orphan
  trailer (no movie row). Leftovers in data/trailers NOT deleted (need Matt's
  yes): `*.prequality.mkv` / `*.prequality2.mkv` backups, and unmerged
  `100.f270.mp4`, `100.f140-drc.m4a`, `112.f270.mp4`, `112.f140.m4a`,
  `112.temp.mkv`.

- **Library repair (Sept 25) ✅.** Scanner: extras folders matched by pattern at
  any depth (`_is_extras_dir`: "bonus", "special feature", "production photo"…),
  movie = folder above the OUTERMOST one; a top-level "… Bonus Disc" belongs to
  the film it names. No-year folders keep their full name (guessit had cut
  "Jurassic World - Dominion" to "Jurassic World"). TMDB `_pick`: exact title,
  then year, then TMDB order (was results[0] -> JW/FK/Dominion all filed under
  Rebirth, DH Part 2 under Part 1, Lost World -> a 1960 film). Repaired IN
  PLACE (files re-pointed, no file rows deleted, watch progress kept): 126
  files moved, 118 fake movies removed; library = 206 movies, 0 extras-only.
  Backup: `/mnt/NAS Storage/apps/nascinema/nascinema-20260925-prerepair.dump`.
- **Big picture web preview ✅:** `http://the NAS (:8400)/?bp=1` (auto-
  connects; no trailers on web). `&keys=down,down,right,up,back,enter` replays
  presses after load, so Claude checks layout from screenshots — the browser
  pane PROMPTS on every click/typed key (no always-allow), so never type into
  it. Web builds on the Mac (`flutter build web --pwa-strategy=none` in a local
  rsync copy) -> copy to ALPINE `frontend/build/web` -> `deploy.sh --web` (no
  restart). Verified: home layout, rail scrolling, hero fullscreen. **OPEN: Back
  on home closes big picture in the browser instead of opening the menu** —
  suspected web-only (dialog vs browser history), unproven.

- **PAUSED Sept 25 ~12:08 — NAS shut down so Matt can install an SSD.** On resume:
  (1) restart the trailer backfill: `/tmp/alltrailers.py` lived in the container
  and is GONE after reboot — rewrite it (loop all movies by popularity; skip
  `is_cached` / `_recently_found_nothing`; `ensure_trailer(id, tmdb, override,
  title, year)`), run via ADMS start_job -> ssh to the NAS `sudo docker
  exec ... nice -n 15 python -u`. ~175 movies needed one; any `.part` leftovers
  are harmless. Then make the home hero pick featured movies from ALL movies
  with a cached trailer (currently random 8 of the top-30 popular).
  (2) Back-menu bug: temporary `[bp-debug]` debugPrints are in
  `big_picture_screen.dart` (uncommitted) and in the published web build; the
  console showed NO bp-debug lines on `?bp=1&keys=back` — next step: confirm the
  replay even runs on that URL (maybe the page reloads/loses BP before the key).
  Remove the debug prints before committing.
  (3) then step 2: Xbox controller. Later: series/franchise pages (TMDB
  collection_id is stored; Marvel/DC/Star Wars need companies/keywords + manual).

- **UPDATER (final, 0.5.4): NASRadio's updater lifted verbatim** — `cmd /c start
  "NASCinema Update" cmd /c <bat>` (start gives the bat a REAL console; robocopy
  /R:30 /W:1; log %TEMP%\nascinema-update.log). 0.5.2's conhost --headless ALSO
  failed from the GUI app (it only worked from a console parent in my test), and
  an in-process rename-swap was built then dropped for the proven code. ELKO
  hand-installed to 0.5.4 (backups renderer.bak-0.4.2 / .bak-0.5.2). The NEXT
  release is the first real in-app update test. LESSON: check NASRadio/KYLIE
  before writing app infrastructure.
- (history) **UPDATER WAS BROKEN 0.4.2 -> 0.5.1; 0.5.2's fix didn't hold.** Dart's
  detached Process.start gives the child NO console and powershell.exe exits
  instantly — the helper never ran, the app just closed ("crashed") on every
  update, so ELKO sat on 0.4.2 and never got big picture. Verified on ELKO via
  CreateProcessW with Dart's flags (didn't run) vs `conhost.exe --headless
  powershell ...` (ran). update_service now launches through conhost
  --headless. ELKO bootstrapped to 0.5.2 by hand over ADMS (backup
  `C:\NASCinema\renderer.bak-0.4.2`); future updates should self-install —
  first real proof will be the next release. The WER "crash" at 13:51 Sept 25
  was the queued 0.4.1 report from Sept 24, not a new one.
- Controller (0.5.1): `lib/services/gamepad/` XInput FFI + PadDispatch; Back
  menu verified by widget test (web-preview Back quirk is browser-only).
- Trailer backfill for all movies running (`/tmp/alltrailers.py` in the
  container); after it finishes: home hero picks featured from ALL movies with
  a cached trailer (needs a backend deploy = restart, so wait).

- **Trailer identity audit (Sept 25) ✅.** YouTube-search picks put WRONG
  content in the hero (Sorcerer's Stone = the HBO Max series teaser; Jurassic
  World = Dominion; Ride Along = a lowrider car show; fan frames, burned-in
  subs, SBS 3D, someone filming their TV). Auto picks are now OFFICIAL ONLY
  (manual + TMDB list; best that clears the bar, else best official 1080p+,
  else backdrop); `search_offers()` is for a human-verified hunt — pull frames
  and LOOK before pinning. Every trailer has `<id>.source.json`. Audit: 67
  matched an official trailer by length, 85 suspects frame-reviewed by Claude
  (68 fine, 17 bad -> replaced with official; Bruce Almighty + Django have no
  watchable official = backdrop). Sorcerer's Stone: title renamed to US, US
  poster (/lz1qjw1wDbE2Kj76iTXpGKQSPKD.jpg), genuine trailer q4ist4jH6uU;
  Chamber pinned to oQtgBqXMgv0 (both are SD originals upscaled — no real HD
  exists; idea: build previews from the movie's own 4K file). Frame-check
  recipe: yt-dlp -g + ffmpeg -ss 30/60/90 -> hstack strips -> transfer to
  ALPINE D:\Temp -> Read the jpgs. 20 movies carry old .none.json markers
  (expire in 7 days). 0.5.5 published (one persistent hero trailer player =
  crash fix; hero follows highlighted movie); not yet installed on ELKO —
  it's the first real test of the NASRadio updater.

**Known broken / not verified:**
- **C2 PC-label guard in `webos_control.dart` will likely fail:** direct
  `ssap com.webos.service.eim/setDeviceInfo` returns **401** with our pairing key
  (memory, Sept 23). What works: `system.notifications/createAlert` with a button
  whose onClick = `luna://com.webos.service.eim/setDeviceInfo` — Matt presses OK
  on the TV. Rework the guard to that.
- Refresh-rate switching can turn Windows HDR off (Win+Alt+B) — the open
  question from the Aug 23 notes is answered: yes, it can. Needs a re-assert.
- Theater hooks (Denon/TV/refresh) still untested on hardware; all default OFF.
- Denon 8K input is now labeled "ELKO" (SI8K). C2: HDMI_2 = Denon, HDMI_4 = ELKO.

**Next (agreed order):** finish 0.4.1+14 → ELKO updates in-app → **big picture
mode**: write a short plan first (entry/exit, focus/controller nav, Roku look,
detail page), Matt approves, then build screen by screen starting with home.
Parked: reprobe, C2 guard fix, hook hardware tests, backend version string.

---

## Session (2026-08-23) — un-abandoned; ELKO-only theater; theater hooks built

**Context (full saga in the ADMS memory CLAUDE.md, every "2026-08-23" section):**
the project was abandoned on a false premise (that Jellyfin could do lossless via
Cast/Roku — nothing can; TrueHD/DTS-HD bitstream is licensing/silicon-gated to
HDMI-input boxes). Last night proved the whole chain live: **ELKO → Denon 8K input,
DTS:X MSTR and TrueHD both locked**, HDR + 23.976 + C2 film mode. Product
definition now: **ELKO (this Windows app) = the theater; Cast/Roku = lossy
convenience; phone = remote. No Shield, no Android TV client** (decision made then
reversed same night — "I'm greedy": ELKO does 4K120 5:5 cadence + SVP option).

**Done this session (committed on main, pushed — origin is current):**
- Reconciled the long-uncommitted tree: mpv async-SetWindowPos deadlock fix +
  leash diagnostics + Roku HttpTask POST + filled the 0.4.0 CHANGELOG stub.
  Pushed the whole 60-commit backlog to GitHub.
- **Theater hooks** (`frontend/lib/services/theater/`, all config-driven via
  Settings, all off by default, all best-effort):
  - `denon_control.dart` — telnet ZMON + SI\<input\> on Play (X3700H = .67, input 8K).
  - `webos_control.dart` — LG SSAP client (wss:3001, pairing key persisted).
    **C2 PC-label guard**: if the configured input's label flipped to "PC" (SPD
    auto-relabel → kills TruMotion/Real Cinema, the "no butter" bug), rewrite it
    via `com.webos.service.eim/setDeviceInfo`. Optional TV input switch.
  - `refresh_rate.dart` — ChangeDisplaySettingsEx match to mpv's container-fps on
    play, restore on stop; leaves integer multiples (4K120) alone; after a switch
    the exclusive audio endpoint is re-checked (`ensureAudioAlive`).
  - `settings_screen.dart` — new gear icon on the library bar; Denon/TV/display/
    renderer sections + TV pairing flow (TV shows an accept prompt once).
- **TrueHD bitstream now OFF by default** (decodes to lossless multichannel LPCM):
  ffmpeg's spdif MAT packer dies at seamless-branch splices (ROTS @2:20) and the
  upstream fix is regressed on real AVRs — our report: mpv-player/mpv#13943.
  Settings → Renderer toggle re-enables when a fixed build lands. DTS-HD/EAC3/AC3
  still bitstream.
- **Backend WOL**: `POST /api/renderer/wake` sends a magic packet to
  `NASCINEMA_RENDERER_MAC` (get ELKO's via `getmac`; not yet in .env). The
  phone-side "wake ELKO then play on it" flow needs the Phase-3 remote channel.
- **FeaturedHero ported from Roku to the Flutter home** (`home_widgets.dart` +
  `hero_trailer*.dart`): shuffled order, backdrop beat → cached-trailer autoplay
  (media_kit texture, dissolves in only after the first real frame renders),
  25s idle cap, hover(1.2s)-to-fullscreen with unmute, fade-through-black on every
  advance/mode change, suspend while a route covers home. Web home stays
  backdrop-only (conditional import keeps media_kit out of the web bundle).

**NOT yet verified on hardware (needs an ELKO deploy — ask Matt first):**
everything above. Specifically test: Denon telnet fires on Play; C2 guard
(unplug/replug or reboot ELKO to trigger the PC relabel); refresh match at 60 Hz
desktop (**and whether Windows HDR survives the mode change** — open question from
the RefreshSync notes; if it drops, re-assert via DisplayConfigSetDeviceInfo);
TrueHD-decode default plays ROTS past 2:20 with the Denon showing multichannel PCM;
hero trailers actually render on ELKO's ANGLE (first-frame gate means failure =
backdrop-only, not black).

**Deliberately NOT done (needs Matt's nod / hardware):** mpv conf parity items from
the shim testing (`video-sync=display-resample`, `gpu-api=d3d11`, explicit
`hwdec=d3d11va`, `audio-delay=0.100`) — the app's current flag set is the verified
M2/M3 state and display-resample against an un-stretchable bitstream clock caused
the pause/speed-up artifact when rates mismatched. Revisit deliberately, one flag
at a time, on hardware. Also future: ELKO sleep + phone "Play on ELKO" (Phase-3
remote channel), XInput controller, "Who is that?" X-Ray overlay (memory
2026-08-23 18:10), Motion toggle (SVP/RIFE — memory 18:21).

---

## Latest session (2026-07-01) — TrueHD passthrough "blip on loud peaks" SOLVED ✅

- **THE FIX: `--wasapi-exclusive-buffer=100000`.** mpv's WASAPI **exclusive** buffer
  defaults to the device's tiny **10 ms** period; a loud transient blows that deadline →
  an audible blip. Setting it to **100 ms** gives mpv the slack VLC already uses →
  **zero blips** confirmed by ear through the loud 13:00–17:00 ROTS stretch on ELKO.
- **Sub-track switch re-buffer (old item 2) also GONE** — reading direct off the NAS
  with the 1 GiB demuxer cache, toggling subs no longer pauses playback. Both HANDOFF
  tuning items are now closed.
- **Ruled out first (don't re-chase):** backend HTTP (mpv reading the NAS file DIRECT
  still blipped), network cache (blip mid-playback, buffer full), WASAPI buffer
  *starvation* (padding never dropped — the `ao` trace only shows the topped-up state),
  seeks (blip after a full steady minute), and the codec (EAC3 JOC Atmos blipped too →
  NOT TrueHD-specific). **Two dead ends:** the mitzsch TrueHD-patched build (2026-06-27)
  made it WORSE (abandoned); and my early "backend is exonerated" claim was wrong — it
  rested on a VLC-through-backend bat Matt never ran (his flawless VLC test was
  **direct off the NAS**).
- **Direct-NAS is the renderer's byte path.** ELKO plays from
  `\\NAS\Totally Legal Movies_2\...` directly (VLC's flawless path). Note the
  **`_2`** share, and that **only Matt's interactive login has NAS creds** — the MCP
  connector's service session can't see the share (its `Test-Path` fails; a bat Matt
  double-clicks works). The native renderer should **direct-play off the NAS**, not via
  backend HTTP (the backend stream is the phone/remote fallback path).
- **Reference invocation (test bat: `Desktop\Play ROTS (mpv BUF).bat` on ELKO):**
  `--fullscreen --hwdec=auto --aid=1 --audio-spdif=truehd,dts-hd,eac3,ac3
   --audio-exclusive=yes --wasapi-exclusive-buffer=100000 --audio-buffer=1.0
   --cache=yes --demuxer-max-bytes=1GiB --demuxer-max-back-bytes=512MiB
   --demuxer-readahead-secs=60`
- **SINGLE-WINDOW EMBED + IPC CONTROL PROVEN ✅ (same session).** Matt wants the player
  contained in the app window (no separate mpv window) — proven possible with full
  quality via a **`--wid` native child-window embed** (mpv keeps its own d3d11/gpu-next
  pipeline → 4K HDR DV + lossless Atmos intact; this is NOT the broken ANGLE-texture
  path that killed media_kit). Harness: `Desktop\embed_test.ps1` + `Play ROTS (mpv
  EMBED test).bat` on ELKO (WinForms host, panel handle → `--wid`). All verified live:
  embedded DV render, correct fill, IPC pause/seek/sub-toggle, **amber `#FFB020` OSD
  theming**, hover-summoned auto-hiding controls w/ cursor hide, clickable/draggable OSC.
- **Embed gotchas (each cost a debug round — bake into the Flutter integration):**
  (1) host must be **DPI-aware** (`SetProcessDpiAwarenessContext(-4)`, per-monitor v2)
  or the video renders zoomed/cutoff on the 4K C2; (2) in `--wid` mode the **host owns
  all input** — forward mouse/keys to mpv over IPC (`mouse x y`, `keydown MBTN_LEFT`,
  `keypress`); (3) the IPC pipe MUST be opened **async/overlapped**
  (`PipeOptions.Asynchronous`) — a sync handle serializes reads+writes and the bridge
  goes mute after one command; (4) **drain mpv's replies** on a reader thread and queue
  writes off the UI thread or the pipe deadlocks (froze the UI once); (5) throttle
  mouse-move forwarding (~30/s); (6) drive OSC visibility from the host
  (`script-message osc-visibility always/never no-osd`) — deterministic show-on-move /
  hide-on-idle instead of trusting synthetic-event hover detection.
- **M1 SHIPPED & VERIFIED ON ELKO ✅ — Play → native mpv works from the app.**
  New `frontend/lib/services/mpv/`: `named_pipe.dart` (hand-rolled kernel32 FFI,
  overlapped handle, reader/writer isolates — the six gotchas encoded),
  `mpv_ipc.dart` (JSON IPC, request_id correlation, observe_property),
  `mpv_controller.dart` (process launch + mirrored state + control API; mpv path
  configurable via `mpv_path` pref). `player_view_native.dart` seam now branches:
  **Windows → mpv, Android keeps media_kit** (phone unregressed). Backend
  `/api/play` returns `path` (UNC) for `client=native` + direct mode → the app
  plays straight off the NAS. Resume via `--start`. M1 = mpv's own fullscreen
  window (native keys + stock OSC); M2 = the `--wid` embed.
  **Verified live by Matt: movie + lossless audio play from the app's Play button.**
  (App control bar over IPC while mpv runs: wired, not yet explicitly verified.)
- **Gotcha #7 (cost a frozen-black-window round): a child process's PIPED
  stdout/stderr MUST be drained** — mpv wrote its terminal status into
  Process.start's pipes, filled them, and its core blocked mid-load. Fix:
  `--terminal=no` (+ mpv's own `--log-file` next to the exe) and drain both
  streams anyway. Confirmed by mpv's IPC accepting connects but never answering.
- **QoL batch shipped same day (all verified):** 🔍 **Search** (`search_screen.dart`,
  icon in the library bar — type-ahead over `/api/movies`, prefix-ranked);
  🚪 **auto-connect** (saved server → splash → library; form only on first run /
  failure / back-out); 🪟 **window size/position/maximized persistence**
  (`fullscreen_io.dart`). Deployed to ELKO via robocopy (NOT a versioned release
  yet — still 0.3.13+12 internally; next release should bump, it's earned).
- **ELKO SMB note:** deploys can hit "no more connections" (client-SKU ~20-session
  cap) — fix is `Get-SmbSession | Close-SmbSession -Force` **on ELKO**, then retry.
- **M2 + M3 SHIPPED THE SAME DAY (marathon session, all verified on ELKO):**
  single-window embed works; movie full-bleed; **uosc** (amber-themed, in
  `<exe>\mpv-config`, staged into the Release dir on ALPINE — `flutter clean`
  wipes it, restage from this session's recipe or commit it) is the on-video
  control surface with back/fullscreen buttons wired to the app via
  `client-message`/property intercepts; pointer events fall through the native
  windows into Flutter and are forwarded to mpv over IPC (throttled); hotkeys
  Esc/Backspace=exit C=subs I=stats P=audio F=fullscreen; modal sheets hide the
  video while open; stats button = mpv's own stats page; **HDR passthrough**
  (`--target-colorspace-hint=yes` + Windows "Use HDR" ON — was tone-mapping to
  203-nit SDR before, "vibrant now"); **DPI fix** = `SetProcessDpiAwarenessContext`
  forced in `runner/main.cpp` (manifest present but ignored → app ran
  DPI-virtualized, 4K rendered at 2560-wide); window state persists incl.
  fullscreen (restore must run in `waitUntilReadyToShow`, and fullscreen saves
  immediately — debounced saves lost F11-then-quit).
- **Hard-won pipe/process gotchas (in code comments + memory too):**
  GetLastError is CLOBBERED by the Dart runtime between FFI calls — never branch
  on it; pre-set OVERLAPPED.Internal=STATUS_PENDING and let
  GetOverlappedResult(bWait) decide. `Uint8List` IS a `List` — type-check data
  FIRST when multiplexing isolate messages (replies were routed into the error
  path and discarded: live scrubber died). Widget-identity: hiding chrome by
  removing children rebuilt the video subtree → **respawned mpv per toggle**
  (multi-instance incident; audio kept playing after app close). Fixes: stable
  children shape + GlobalKey (Matt's), serialized launches, and a **Windows Job
  Object (kill-on-close) leash** (`job_leash.dart`) so mpv can never outlive the
  app. Child stdout/stderr must be drained (`--terminal=no` + listeners).
  Audio-alive check = `current-ao` (NOT `audio-params` — decoder-side, false
  positive). **Audio fallback ladder**: exclusive 100ms → 50ms → default → PCM;
  JP's DTS-HD hits AUDCLNT_E_ENDPOINT_CREATE_FAILED at every exclusive buffer on
  the NVIDIA endpoint (TrueHD is fine) → lands on lossless PCM decode (Windows
  spatial wraps it as Atmos on the Denon). DTS-HD bitstream = open quest
  (check "allow exclusive control" on the endpoint).
- **Library repair COMPLETE:** 48/48 zero-filled corpses restored from D: (297GB,
  filename+size-fingerprint matching; JP renamed clean, plays, probed). Probe bug
  fixed: `subprocess.run(text=True)` decoded ffprobe output as cp1252 → died on
  UTF-8 tags; now `encoding="utf-8", errors="replace"` ([probe.py]). **6 true
  orphans need re-acquisition:** Blue Collar Comedy ×2, HP KONTRAST ×4.
- **OPEN:** uosc styling iteration (Matt: "meh" — conf-file tweaks, no rebuild);
  embedded subtitle tracks (JP's PGS) in the subs menu; grain = film grain +
  C2 HDR preset sharpness (TV-side); TruMotion needs input icon ≠ "PC";
  **0.4.0+13 release**: pubspec already bumped (killed release.bat run mid-way —
  CHANGELOG has an unfilled stub), re-run `release.bat 0.4.0 13` when stable,
  Android build UNTESTED with all this (media_kit leg preserved by design).

---

## Latest session (2026-06-30)

- **Roku playback "never worked" — root-caused & fixed.** The library was never
  rescanned after the NAS consolidation, so every `media_files.path` was stale
  (`\\NorthsideNAS\...\Totally Legal Movies\Totally Legal Movies\...` doubled
  hostname path) → `/api/stream/{id}/direct` 404'd → Roku bailed at pos=0s.
  Reran the scan (287 files re-added at `\\NAS\...`), then deleted 439
  stale `NorthsideNAS` media_files the prune guard skipped. Stream now serves
  HTTP 206 w/ range, direct + via NPM.
- **Side effect:** Continue Watching emptied (its progress was pinned to the
  deleted dead files). Will refill as movies are watched.
- **Roku audio:** ROTS direct-play then surfaced `audio=mat` (TrueHD) → silence +
  freeze ~6s. Roku can't bitstream TrueHD/DTS-HD. Shipped on-device audio-track
  selection (`scoreAudio`/`onAudioTracks` in MainScene.brs): switches to the best
  passthrough track (EAC3/Atmos → AC-3), skips TrueHD/DTS-HD/commentary. **Needs
  a sideload + replay of ROTS to verify** (read `/cast/log`). If audio is fixed
  but it still stutters, next suspect is throughput (~90 Mbps 4K REMUX; check the
  Roku is wired, not Wi‑Fi).
- **RT logos:** rotten/certified re-encoded to transparent RGBA + versioned
  filenames (`rt_rotten1`/`rt_certified1`) to bust Roku's image cache.
- **Direction set:** after the Roku audio verify, dev shifts to **phone + ELKO**
  native renderer as a couch appliance (auto-launch TV mode + phone-as-remote for
  lossless from the couch), plus **XInput/Xbox controller** support as a remote.
- **Roku transcode path rejected:** transcoding video to fit the slow link =
  "Plex 2.0"; killed the idea (see memory `never-transcode-no-plex-2.0`). The
  Roku stays a **direct-play-only** fallback (its link is the real bottleneck:
  ~90 Mbps via a Wi-Fi-backhauled repeater vs a ~128 Mbps REMUX peak).
- **Desktop carousel home built:** rebuilt `library_screen` off `/api/home` —
  featured hero (clearlogo + IMDb/RT/Metacritic chips + Play, auto-advancing
  with arrows/dots) over horizontal rails. New `screens/home_widgets.dart`,
  `getHome()`, `HomeData`/`HomeRail` models, `Movie` extended with ratings +
  logo/trailer. Web build deployed (served at `/`). Hero trailer autoplay = Phase 2.
- **Borderless fullscreen** on desktop: F11 + titlebar button via
  `window_manager` (conditional import — web gets a no-op stub).
- **Roku closed out:** verified every client-side path fails on the 4K DV TrueHD
  REMUX (TrueHD silent+freeze; EAC3 switch mid-stream = "malformed data",
  during-buffering = wedge; still underran post-mesh). Roku = fallback for
  lighter files only; logged to memory. Done chasing it.
- **v0.3.13+12 Windows build deployed to ELKO** (`C:\NASCinema\renderer` via C$,
  robocopy clean, app wasn't running). ELKO now has the carousel home +
  fullscreen. **Next: launch it on ELKO, test ROTS via the native renderer**
  (client=native → direct-play, TrueHD/Atmos to the Denon, DV to the C2 — the
  lossless payoff), then build phone-remote → ELKO + XInput.
- **BREAKTHROUGH — media_kit is out, native mpv is in.** media_kit's embedded
  Flutter player cannot render 4K HDR Dolby Vision on ELKO (Windows/ANGLE) — GPU
  mode fails the EGL surface, software mode never calls the render (black screen,
  both). Ruled out everything else (file/backend/decode/layout/logging). Native
  **mpv** (shinchiro build via winget, `C:\Program Files\MPV Player\mpv.exe`)
  plays the 52 GB 4K HDR DV TrueHD Atmos ROTS REMUX **flawlessly** — picture +
  **lossless Atmos to the Denon** (C2 Atmos popup too), no buffering. Flags:
  `--fullscreen --hwdec=auto --audio-spdif=truehd,dts-hd,eac3,ac3 --audio-exclusive=yes`.
  See memory `elko-renderer-is-native-mpv`. **Next: wire Play → launch mpv (URL +
  HDR + passthrough + `--input-ipc-server`) instead of the media_kit Video
  widget; app becomes browse-UI + remote; IPC drives pause/seek/stop.** Pin
  `--aid=1` for the lossless TrueHD track (not the lossy DD+ Atmos track).
- **Backend streaming was the real culprit behind the stalls/glitches** (user
  nailed it: VLC reading the NAS file *directly* = flawless; through the backend =
  stalls). Cause: Starlette `FileResponse` reads **64 KiB** chunks → ~850k tiny
  SMB round-trips on a 52 GB REMUX → stalls under load. Replaced
  `/api/stream/{id}/direct` with a custom Range-aware `StreamingResponse` reading
  **4 MiB blocks** off the loop via `to_thread`. Measured **0 B/25s → 72–78 MB/s
  stable**. Committed. (Also: if the backend ever wedges on stale NAS reads after
  a NAS reboot, restart it — fresh SMB session fixes it.)
- **mpv playback state (ELKO, via desktop `Play ROTS (mpv test).bat`):** 4K HDR DV
  picture (gpu-next, looks great) + lossless TrueHD Atmos, smooth stream. **Two
  refinements left, both tuning not walls:** (1) **audio crackle on loud peaks** —
  WASAPI *exclusive* passthrough thread keeps resetting (device buffer only 1920
  samples); `--hwdec=d3d11va` made it worse, reverted to `--hwdec=auto`. Needs an
  `ao=v` log captured during a steady loud scene (no seeking). (2) **switching sub
  tracks re-buffers** the network stream (mpv re-reads for the new track).
- **Next session:** nail those two, then the real integration (Play → launch mpv
  with `--input-ipc-server` + control it for on-screen controls + phone remote).

---

## The one thing that must not be lost again

NASCinema's flagship is the **native `media_kit`/libmpv player on the
TV-wired PC (ELKO)** — direct-play the REMUX (no transcode), **bitstream
TrueHD/Atmos to the Denon**, pass **HDR** to the LG C2, render **PGS/ASS/SRT
subs natively (no burn-in)**, driven by the **phone as a remote**
("Play on \<renderer\>").

**The browser/web app is the FALLBACK** (phones, remote, "when the PC is off").
A browser physically cannot bitstream TrueHD/Atmos or render PGS. Everything
built so far is mostly the *fallback path*; the flagship native renderer is the
still-unbuilt keystone (Phase 1, unchecked).

> We drifted into browser-first because it was the quick debug harness, then
> kept polishing it. Don't keep shining the fallback — build the keystone.

---

## What's actually built and working

**Backend** (FastAPI + Socket.IO + async SQLAlchemy 2.0 + psycopg3 + PostgreSQL 17,
Python 3.14, runs on **ALPINE**; `/api/health` → `db:true`):
- Scanner (guessit + **ffprobe at scan**: container/codecs/resolution/bit-depth/HDR), TMDB metadata, browse API.
- **Playback decision engine** (Direct Play → Remux → Transcode) + live **"why am I transcoding?" badge** — a genuine differentiator, and on-vision.
- HLS transcode: **GPU NVENC + libplacebo HDR→SDR tonemap**, CPU x264 fallback; config-driven (`NASCINEMA_TRANSCODE_HWACCEL`).
- **Persistent transcode cache** on the NAS (LRU eviction at a GiB cap, smart-seek restart, orphan-PID reaping, scandir + `to_thread` for SMB).
- **OpenSubtitles → WebVTT** (search by hash then title/year, download, convert, cached) + **per-file sync offset**.

**Frontend** (Flutter; web is the only fully-wired client so far, windows/android scaffolded):
- Theme, models, library poster grid, movie detail page, server-config screen, API client — **all client-agnostic, reused by the native player**.
- Web player: hls.js glue + custom scrubber + controls + subtitle menu + sync bar.
- **Important seam:** [player_view.dart](frontend/lib/screens/player/player_view.dart) conditionally exports `native` (default) vs `web` (`dart.library.js_interop`). [player_view_native.dart](frontend/lib/screens/player/player_view_native.dart) now **fills the seam with media_kit/libmpv** (was the empty stub); the browser player stays as the fallback leg.

### New this session (2026-06-25) — code-complete + compiles, NOT yet hardware-verified
- **Native ELKO renderer** ([player_view_native.dart](frontend/lib/screens/player/player_view_native.dart)) — all ~16 seam accessors on a libmpv `Player`: direct-play `/api/stream/{id}/direct`, native subtitle tracks, sub-offset via mpv `sub-delay`, keyboard parity, proper teardown. **Audio passthrough wired** (`audio-exclusive=yes` + `audio-spdif=ac3,dts,eac3,truehd,dts-hd,dts-hd-ma`). `flutter build windows` is **green on ALPINE** (libmpv + media_kit DLLs link); app launches without crashing. **Unproven on real hardware:** TrueHD/Atmos bitstream to the Denon, and **HDR to the C2** — media_kit renders into a Flutter texture (not direct-to-display), so HDR passthrough may need `vo=gpu-next`/a separate libmpv window. Validate on ELKO.
- **Chromecast** — web sender, default media receiver. CAF SDK + glue in [web/index.html](frontend/web/index.html), [cast.dart](frontend/lib/services/cast.dart) (web/stub conditional export), cast button in [player_screen.dart](frontend/lib/screens/player_screen.dart). Rides the existing HLS+VTT fallback pipeline (Chromecast is fallback-class — no bitstream/PGS). **Untested functionally** — needs a real Chromecast + Chrome on the LAN (no APK; it's a *web* sender).

### New this session (2026-06-28) — branded Cast receiver WORKING on hardware ✅
- **Casting to the branded NASCinema receiver now plays video+audio on the LG C2.** Confirmed live by Matt. Phone (pure-Dart CASTV2 sender) → custom CAF receiver (App ID **4D655A07**, hosted at `https://nascinema.simpson1045.com/cast/receiver.html`).
- **Root cause of the long "audio but no video / stuck on Ready-to-cast" hunt:** the receiver JS was **throwing during init** — `pm.addEventListener(cast.framework.events.EventType.PLAYER_STATE_CHANGED, …)` where **`PLAYER_STATE_CHANGED` is `undefined` in this CAF v3 SDK**. The throw aborted init *before* `context.start()`, so the receiver never registered its LOAD handler. Diagnosed via an on-screen + backend-POSTed debug log (see below).
- **Fixes (all in [backend/cast/receiver.js](backend/cast/receiver.js), served live — NO app build needed):**
  - Init wrapped in try/catch with step markers; global `window.onerror`/`unhandledrejection` → log.
  - Defensive `on(type,label,fn)` listener registration — skips an undefined EventType instead of crashing.
  - Replaced the nonexistent `PLAYER_STATE_CHANGED` with the real media events: **`MEDIA_STATUS` / `PLAYING` / `PAUSE` / `ENDED`** (all confirmed present), plus `setState(PLAYING)` in the LOAD interceptor so the opaque idle screen drops immediately and stops covering the video.
  - `setState` logging de-duped; on-screen `#debug` box hidden by default (`body.debug` to re-enable). Receiver cache-bust now at **`?v=9`**.
- **Debug pipe (kept, useful):** `POST/GET/DELETE /cast/log` in [backend/app/main.py](backend/app/main.py) (in-memory deque, registered before the `/cast` static mount). The receiver POSTs every debug line; pull with `GET https://nascinema.simpson1045.com/cast/log`. On-screen box hidden by default (`body.debug` to re-enable).

#### Everything that then shipped (all confirmed on hardware), current = **0.3.12+8**, receiver **?v=15**
- **App changes (built, in 0.3.12):** prefer the custom receiver with Default-Media-Receiver fallback + a LOAD retry; phone sends `client='web'` (honest transcode badge); home-screen cast button; the movie-detail **Play banner casts straight to the TV when already connected** (shared [cast_actions.dart](frontend/lib/services/cast_actions.dart)); **rejoin-on-resume** ([cast_controller_native.dart](frontend/lib/services/cast_controller_native.dart) is now a `WidgetsBindingObserver` — remembers the last device, reconnects to the running receiver on app resume; LAUNCH for an already-running app rejoins without restarting playback).
- **Fully custom receiver (no default Cast chrome):** swapped `<cast-media-player>` for a plain `<video>` (CAF binds to it) and `display:none` the SDK-injected `<touch-controls>`. On pause: real paused frame + bottom gradient (no blurred wallpaper). Clock only on the idle screen. Subtitle style matches the web player (transparent box, white text, black outline) via `req.media.textTrackStyle`.
- **Clearlogo:** [metadata.py](backend/app/metadata.py) `get_movie_logo()` pulls the TMDB clearlogo (cached per process); [stream.py](backend/app/api/stream.py) play decision returns it; receiver shows it upper-left on pause (JF-style), text-title fallback. Backend+receiver only — no app build.
- **Backend hang under cast-transcode load = FIXED:** `_use_nvenc()` shelled out an ffmpeg probe (up to 25s) on every transcode start/seek-restart *under the global `_lock`*; now cached (`_nvenc_probe()` with `@_lru_cache`).
- **Versioning gotcha (now in memory):** `+BUILD` = Android `versionCode`; it must only ever go UP. Cutting 0.3.12 as `+1` (< shipped `+5`) caused "App not installed"; fixed by going to `+6`, then `+7`, `+8`. Next build is `+9`.
- **Open follow-ups:** transcode-path casting works but isn't heavily tested; subtitle track list isn't re-fetched after a rejoin (transport controls do work).
- **Backend restart recipe (ALPINE, run_command):** processes are `nascinema_run.py` under `D:\Programming\NASCinema` on port **8400** (two PIDs: launcher + uvicorn worker). `Stop-Process` both, then `Start-Process … python.exe nascinema_run.py -WorkingDirectory D:\Programming\NASCinema\backend -WindowStyle Hidden` (detached; NASCinema is **not** auto-supervised). Receiver/backend edits are server-side & live; **app** changes need `backend\release.bat <ver> <build>` (build must exceed the last shipped).

### New this session (2026-06-29) — native Roku channel browsing on hardware ✅ + NAS recovery
- **VISION REFRAME (now in memory [[vision-native-renderer-is-flagship]]):** the flagship is the **native Roku channel** on the **Roku Ultra 4802X** — Roku passes **Dolby Vision + TrueHD/Atmos** through to the Denon/C2 natively, which is the whole "install an app on the TV, direct-play the file, let the home theater do the work" dream. The ELKO native PC renderer **and** the browser/cast paths are now both *fallbacks*. (Fire TV/Android TV/webOS/tvOS all rejected — see memory.)
- **Roku channel scaffolded + running** (BrightScript/SceneGraph) under [roku/](roku/): `manifest`, `source/main.brs`, `components/{MainScene,MoviePoster,HttpTask}.{xml,brs}`. Talks to the backend at `m.base = http://<server>:8400`. Sideload via `the Roku's dev page` (rokudev; IP reserved in router). Debug = POST to `/cast/log` (`logmsg`), no telnet needed.
- **Home is now a server-driven carousel ✅** — `/api/home` composes ranked rails (Continue Watching, Popular, Recently Added, Top Rated, 8 genre rails) and the Roku renders them in a `RowList` of `MoviePoster` tiles. **Two brutal SceneGraph gotchas, both now fixed + commented in code:** (1) array-typed fields (`rowItemSize` etc.) parse to garbage as XML attribute strings — set them in BrightScript; (2) **`RowList` needs `itemSize` set** (the list's overall width × row height) or it collapses to ~44px wide and silently renders **zero** tiles while still drawing a focus box. Diagnosed by reading the device console over **telnet 8085** (`scripts`-style capture from FRAMEWORK via `python` socket + ECP `launch/dev`) — not by guessing. The old single `MarkupGrid` (also needed `itemSize`+`itemComponentName`) is retired; that tile component is reused in the rails.
- **Ratings/popularity backend ✅** — `Movie` gained `popularity`, `vote_count`, `imdb_id`, `imdb_rating`, `rt_score`, `metacritic`, `collection_id/name` (migration **0007**). TMDB capture grabs popularity/votes/imdb_id/collection free from the details call; **OMDb** (`omdbapi.com`, key in `.env`, verified live) adds IMDB/RT/Metacritic. `/api/backfill-ratings` populated 206 movies. Google ratings dropped (no clean API).
- **NEXT: featured hero block** — a full-bleed auto-advancing top hero (backdrop + clearlogo + badges) above the rails, NASRadio-style. Decision: play **real trailers** via **yt-dlp** (reuse the NASRadio wiring) — backend downloads/caches the TMDB trailer (YouTube) as MP4 and serves it, since Roku can't stream YouTube directly. Backend (trailer cache + featured endpoint) first, then the `FeaturedHero` SceneGraph component + hero↔rails focus management.
- **Direct-play wired but NOT yet working at 4K** — `Video` node + `/api/stream/{id}/direct`, `streamFormat` from container (`mkv` for matroska). **Open bug (deferred):** 4K TrueHD title plays ~10s then **freezes with no audio** (state flapping playing↔paused). Suspect throughput vs. TrueHD-over-channel; instrumentation (pos/bitrate/underrun) added in `onVideoState`. Diagnose AFTER the NAS library copy finishes (a 4K direct-stream now would fight the copy for NAS read bandwidth and pollute the result).
- **NAS hardware scare → recovered.** A volume2 NVMe (Samsung 990) died, then its mirror thermal-dropped; a cool-down reboot brought both back. Docker stack (Vaultwarden/NPM/etc.) was safe on volume1 the whole time. The movie library was **consolidated to a single clean `/volume1/Totally Legal Movies` (deduped)**; the "Totally Legal Movies" SMB share was re-registered onto volume1. `NASCINEMA_MEDIA_DIRS` repointed to the **LAN IP** `\\NAS\Totally Legal Movies` (the `NorthsideNAS` hostname → Tailscale, slow). **PENDING:** a D:→NAS copy is bringing the NAS to ~208 movies; **one** clean rescan (add+prune) is on hold until that copy lands, then the backend restarts to pick up the new path. Decision: NAS = the single complete library; D: is NOT a second `MEDIA_DIRS` root (it gets mirrored as backup instead).

### On-vision vs fallback-only (so nothing gets re-polished by mistake)
- **Spine, reused everywhere:** scanner, probe data, TMDB, schema, browse API, decision engine + "why" badge, OpenSubtitles download, the Flutter shell.
- **Fallback-only (valid, but for phones/TV-browser/remote — not ELKO):** HLS transcode, GPU NVENC, HDR tonemap, NAS cache, smart seek, the WebVTT pipeline, and the browser-specific player glue ([player_view_web.dart](frontend/lib/screens/player/player_view_web.dart), hls.js / `::cue` / cue-shift / unmute hacks in [web/index.html](frontend/web/index.html), service-worker handling).

---

## Next work: get the native renderer ONTO ELKO and prove it (Phase 1 keystone)

The seam is filled and compiles; the remaining work is **hardware verification on
ELKO** (the PC wired to the C2 + Denon):
- **Build host = ALPINE.** `Y:` is ALPINE's `D:`, so the live tree is on ALPINE's
  local disk (Windows 11 + Flutter + VS C++). Build via the MCP `run_command`
  connector: `cd D:\Programming\NASCinema\frontend; flutter build windows --release`.
  (`flutter build windows` **fails on the NAS share** — plugin symlinks; must be
  local disk. See [[windows-build-needs-local-disk]].)
- **Deploy to ELKO:** copy the `Release` build folder to ELKO's `C$` (reachable
  from the connector); **launch it on ELKO** — ELKO has no remote shell in the
  connector yet, only ALPINE does. Use `--release` (a Debug build needs the VS
  Debug CRT ELKO won't have).
- **Verify on the C2 + Denon:** direct-play (no transcode), TrueHD/Atmos bitstream,
  **HDR passthrough** (the open question above), native PGS/ASS/SRT subs.
- After that, the things with **no equivalent anywhere**: phone-as-remote → renderer handoff, and the **Extras DB** ([EXTRAS_DB.md](EXTRAS_DB.md)).

**Honest framing for "how is this different from Plex/JF?":** today, via the
browser, it largely isn't — we rebuilt their *web* experience. Even the native
renderer's raw capability isn't unique (JF + Kodi/mpv already direct-plays +
bitstreams + renders PGS). NASCinema's real edge is **execution/UX** (clean by
default, one Flutter codebase, phone→wired-PC renderer), **no paywall/phone-home**,
the **Extras DB**, and the **cinema-experience soul**. Almost all of it is still ahead.

---

## Environment & gotchas (verified this session)

- **Machine topology:** ALPINE = server (backend/PG17/ffmpeg); FRAMEWORK = dev box; **ELKO = renderer** (TV-wired PC → C2 + Denon); NAS = storage only. Run backend commands on ALPINE.
- **NAS access uses the NAS's LAN IP, NOT the `NorthsideNAS` hostname** (it resolves to a Tailscale IP → SMB tunnels → flaps between fast/direct and ~0.7 MB/s relayed; this caused inconsistent playback). `NASCINEMA_CACHE_DIR=//<nas>/movie_cache` is pinned. **Still on the hostname:** `media_dirs` + stored `mf.path` source paths — transcoding *uncached* content reads source over Tailscale; pin it (media_dirs → IP + `UPDATE media_file SET path=replace(path,'NorthsideNAS','<nas-lan-ip>')`) if that's slow.
- **Windows desktop build host is ALPINE, not the share.** `flutter build windows` can't create media_kit's plugin symlinks on the NAS share (`Y:` = `\\Desktop-alpine\d`); build from ALPINE's local `D:` via the connector (cold media_kit build > the connector's 120s cap → launch detached + poll). See [[windows-build-needs-local-disk]].
- `socketio.ASGIApp` does **not** forward ASGI lifespan to the wrapped FastAPI app → startup work (`startup_cleanup`) lives in `nascinema_run.py`, not the lifespan.
- Windows needs `SelectorEventLoopPolicy` for psycopg.
- Flutter web is built with `--pwa-strategy=none` (+ an unregister script in index.html) — the PWA service worker served stale caches on a constantly-rebuilt app.
- **Measurement traps:** PowerShell/.NET initializes its HTTP stack ~2s on the first request per process (ignore the first call); `Invoke-WebRequest` is slow on large binary bodies — use `System.Net.WebClient`/`File.ReadAllBytes`. Don't chase these as if they were server costs.

## Working rules (from memory)
- **Explain before altering code** — answer/propose in plain English, get a nod *before* editing/restarting/committing.
- **Verify, don't speculate** — measure the real cause or say "I don't know."
- **Versioning is earned** — `X.Y.Z+BUILD`: `+BUILD` = trivial; `Z` = regular fix/feature; `Y` = new feature/overhaul; `X` = remarkable v1.0. Default to the lower tier.
- **Multi-user & config-driven**, **deployment-topology-agnostic** — nothing hardcoded; all hosts/paths/keys/devices are config.
