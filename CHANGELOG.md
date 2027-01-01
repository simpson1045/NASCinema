# NASCinema — Changelog

The in-app updater shows the newest `## ` section below. Newest on top.

## 0.5.0 - 2026-12-26
- **Fall asleep to a show without losing your place:** episodes keep playing, but after three in a row without a single button press, NASCinema stops marking them as watched. It never interrupts to ask. When you're back, the first button you press brings up **Still watching?** and you choose: keep going, go back to where it stopped counting, or go back to the last moment you pressed something. Just waking up to turn it off? Press **B**, then **X**: it remembers where you dozed off and quits NASCinema (**A** does the same but takes you to the menu). The background shows the episode you're about to pick.
- **The end of a show isn't the end of the night:** after the last episode, a similar show from your library comes on by itself, right where you left off in it. Its Up Next screen tells you what's coming, and **B** cancels it.
- **Your library has a lock on it now:** NASCinema asks you to sign in, once per device, and you stay signed in as long as you use it at least once a month. On the TV you can do the whole thing with the controller. Click the **left stick** for a capital, or hold it for Caps Lock; **Y** brings up symbols. **Settings** has your account: change your password (that signs out every other device), sign out, and, if you run the server, **invite someone** with a code that works once. They pick their own username and password.
- **"Who is that guy?"** Press up or down, pause, or skip while watching and the movie's own screen comes up: its logo, the time and when it ends, the timeline, and **who's in it, with their faces**, guest stars first. Press **up** again for a panel on the right with the whole cast (and what else you know them from), a few facts, and what it's about, while the movie keeps playing. The timeline is split up by chapter, and **LB** / **RB** skip between them. It fades by itself, stays while you're paused, and subtitles step out of its way. Need a break between episodes? On the Up Next screen, press **A** to start the next one and **A** again to pause it, even before it has loaded. For movies and episodes that have been scanned, it even puts **whoever is on screen right now** first.
- **Find subtitles without leaving the movie:** press **Y** while watching and choose **Search online**. The movie pauses and steps aside for a full-screen list you can read from the couch, then carries on with the new subtitles. It works for movies and TV episodes. You can also do it from a show's page: highlight an episode and press **X**. What you download stays with that episode, including when it starts by itself after the one before. Searching from an episode used to find nothing. The list now puts Blu-ray and streaming versions ahead of TV recordings, and SDH first when two fit equally well.
- **No more getting stuck when the server is slow:** if your library takes too long to load at startup, the home screen now keeps trying and fills in by itself. Before, it sat on an error until you closed and reopened the app. Press **A** to try right away, or open the menu, which didn't work on that screen before.
- **Fix subtitles that are early or late, from the couch:** press **Y** and choose **Adjust timing**. The movie keeps playing while you nudge the words left or right until they match, then **A** keeps it. Each subtitle remembers its own timing while you watch, and a change no longer carries over into the next episode.
- **Stuttering fixes itself:** once in a while, usually after a long pause, the player could get stuck skipping about one frame every second until you left and came back. NASCinema now notices within about 15 seconds and corrects the timing while the movie keeps playing. If that isn't enough, it restarts the player by itself: a few seconds of black, then you're at the same spot with the same sound and subtitles.
- **Smoother movies from the Franchises row:** the tile you opened a movie from kept changing its picture behind the movie, which could make the film skip a frame every 20 seconds or so. The home screen now holds completely still while something is playing.
- **HDR takes care of itself:** an HDR movie now turns Windows HDR on if it's off, and if NASCinema is closed in the middle of a non-HDR movie, it puts HDR back the next time it opens.
- **Quitting closes cleanly:** NASCinema could crash on its way out because the home screen's trailer player was still running. Closing the app now ends everything at once.
- **An honest version number:** NASCinema is now 0.5.0 instead of 0.9.0. Nothing was removed: the old number climbed too fast in September, and this one fits where the app really is.
- **Updates go by build number:** the app now looks only at the build number, which goes up with every build, to decide if there's something newer.

> Versions below use the old numbering, so 0.5.0 to 0.9.0 from September 2026 are older than this one. The build number (88 and up) always tells you which is newer.

## 0.9.0 - 2026-09-26
- **A friendlier update box:** it lists just what's new since your last update, with a headline and one line each. It also tells you what will happen (NASCinema closes, updates and reopens by itself in about a minute) and has two clear buttons: **Update now** (press **A**) or **Not now**.
- **Sturdier on Windows:** built with the newest Flutter fix release (3.47.9), which fixes Windows apps that could hang and a crash while drawing video on Windows.
- **No more FilmRise logo:** MythBusters (and any show that opens every episode with the same distributor logo) now starts right after it — when you press Play, choose Start Over, or the next episode rolls on by itself. Resuming partway through works exactly as before.
- **Skip Intro:** when a show's theme song starts, a little **Skip Intro** box with the green **A** button pops up in the lower right. Press **A** to jump right past it, or just keep watching and it goes away by itself. Intros are found by listening for the part every episode shares, so it works for shows as their seasons are analyzed (Brooklyn Nine-Nine first).
- **Finished episodes start from the top:** picking an episode that already played to the end now starts it from the beginning instead of opening on the end credits and jumping to Up Next.
- **Subtitles stay on when the next episode starts by itself:** the player used to ask for the next episode's subtitles a split second too early, while it was still switching files, and they got lost (Brooklyn Nine-Nine had none from the second episode on). It now waits until the new episode is really open, then turns them on.
- **It's snowing on the home screen:** from December 1 to January 6 the big-picture home lets gentle snow fall over the featured movie (behind the rows, so posters stay clear) and the highlights turn Christmas red. There's a new **Christmas Movies** row and a **Christmas** tile in Franchises — Die Hard included. It all switches itself off after Twelfth Night.
- **Movies stop dying after a pause:** pausing for more than a minute could quietly cut the connection to the server, and after a few of those the movie ended early with a fake “end of file”. The player now reconnects up to 100 times instead of 5, and if the stream does drop it reopens it at the same spot right away — then keeps trying for up to 10 minutes (showing “Reconnecting…”) before it asks you to press A.
- **Subtitles for shows that never had any:** episodes with a subtitle matched to your copy (made for re-edited versions like FilmRise's MythBusters) now turn it on by themselves — including when the next episode starts on its own. A subtitle you picked yourself still wins.
- **Smoother fast-forward and rewind:** holding left or right on the controller now counts up where you'll land (“⏩ 39:16”) and jumps there once when you let go, instead of making the player jump thirty times — it settles right away, and it keeps playing afterwards instead of sitting paused.
- **Read the whole episode description:** on a show's page, highlight an episode and press **Y** (Details) to see its full description, with its number, air date and length.
- **Cleaner episode cards:** the episode's name comes first, then its number, air date and length (“S2009 · E1 · Apr 8, 2009 · 44 min”), then the picture/sound quality on its own small line — nothing wraps onto a second line anymore, and the focused episode's description no longer runs over the titles.
- **More episode details for year-numbered seasons:** every MythBusters episode now has its description and air date, and nearly all have their picture.
- **No more false endings:** if the connection to the server drops in the middle of a movie, the player reconnects and carries on from the same spot — it no longer jumps to the end, marks the movie watched and starts the next one. If it really can't get the stream back, it tells you (“Lost the stream at 0:55:12 — press A to try again”) and keeps your place.
- **Up Next asks before the next movie:** when a movie ends, the Up Next screen waits for **A** instead of counting down (episodes still roll on after their countdown). Nothing ever starts unless the Up Next screen was showing first.
- **Search finds TV shows:** type a show's name (“myth”) and it comes up, marked TV SHOW; **A** opens its page.
- **Pictures for year-numbered seasons:** shows whose seasons are named by year (MythBusters' “Season 2003”) now get their episode pictures, synopses and air dates.
- **Remote control:** the Windows player now shows up as a named player your server can drive — play a movie or a show's next episode, pause, seek, switch audio/subtitles or a movie's version, set a sleep timer or "stop after this one" — all with the same picks and resume points as pressing Play yourself. Off unless the server has a remote token set.
- **Nicer Up Next:** everything lines up on one center line under the logo; the next episode's title on its own line with its runtime, air date and a short synopsis; easier-to-read text over the picture; a bar that drains as the countdown runs; a bigger logo; and the shrunken video now fits its own shape (no black bars on older 4:3 shows) with a soft shadow.
- **Updates per device:** each app now checks for its own platform's updates, so a Windows-only test build never offers your phone an update it doesn't have.
- **Fixed:** right after the next episode started on its own, the picture could shrink back into the corner with "Starts in 999" (the old episode's last second was still being read). Rewinding during the Up Next countdown now also goes back to fullscreen.
- **Up Next — the screen never goes dead:** about 20 seconds before a movie or episode ends, the picture shrinks into the corner and the Up Next screen shows what's coming: the next episode, the next film in the franchise, or something like what you just watched. **A** plays it now, **Y** goes back to fullscreen (it still plays next at the end — post-credits scenes are safe), **B** cancels. Fall asleep in your chair and you'll wake up to something playing.
- **TV shows are here:** a **TV Shows** row on the home screen and an **Up Next** row with the next episode of every show you're watching. A show's page has its seasons (LB/RB to switch), every episode with its picture, title and progress, and Play/Resume for the next one. When an episode ends, the next starts by itself. Same player as movies — untouched Atmos/DTS, subtitles and resume points.
- **Smoother TV + no white flash:** the next episode now loads right in the player (with an "Up next" notice) instead of closing and reopening it; nothing flashes white when it starts playing anymore; and pausing or rewinding no longer makes your receiver crackle or pop — the player keeps a silent stream flowing so the receiver never loses lock. Long-running shows' season tabs now scroll to follow your selection.
- **Track Manager:** press **Back** on the Big Picture home and choose **Track Manager** to clean foreign dubs and subtitles out of your movies — biggest space savings first, with a warning on movies that start in the wrong language. Open a movie to see every track marked Keep or Drop (and why); **X** strips it, **Y** protects it so it's never touched. On the list, **Y** strips all the worthwhile ones. The **Jobs** tab shows progress; every original is kept until you choose **Confirm & free space** (Y), and **X** undoes a strip until then.
- **Downloaded subtitles just work:** every subtitle you've downloaded for a movie shows up in the player's subtitle menu, labeled with the release it was made for, and the one you used last turns on by itself. Subtitle search now ranks results by how well they fit your copy (Blu-ray vs DVD, trusted uploaders) and marks the best match.
- **Quiet home screen:** the muted background trailers no longer open any audio — no more faint static or your receiver flipping into Atmos and back as you browse.
- **Real Atmos:** TrueHD soundtracks now go to your receiver untouched (Dolby Atmos - TrueHD), instead of being decoded. Rewinding or skipping in a TrueHD movie no longer leaves you with up to a minute of silence — the player restarts the audio stream cleanly right after the jump. Anything that does get decoded now plays in full 7.1, never squashed to stereo.
- **Right version first:** movies with several cuts play the **Theatrical** cut by default (Lord of the Rings, The Good the Bad and the Ugly, The Patriot…), and HDR copies come before SDR ones. Releases that mark every audio track "default" now start in English instead of whatever language was listed first.
- **No dead Trailer button:** movies with no trailer anywhere (some concerts and older releases) no longer show a Trailer button that does nothing.
- **Start Over everywhere:** a movie you've started now shows **Resume** and a **Start Over** button no matter how you got to it (search, a franchise, the library — not just Continue Watching), and it updates as soon as you back out of the player.
- **SDR movies in real SDR:** on the Windows player, an SDR movie now switches Windows HDR off while it plays (a 1–2 second blink at the start) and back on when you stop, so your TV shows it in its proper SDR picture mode instead of tone-mapping it as HDR. HDR movies are untouched. Settings → **Match dynamic range to the movie**.
- **Home screen stays current:** coming back to the home screen quietly refreshes its rows (Continue Watching, new movies, fixed titles and artwork) without a restart, keeping your place; a movie page always shows the latest title, artwork and description.
- **Bitstream stays bitstream:** if your receiver's connection hiccups (e.g. during a pause) and the player falls back to decoding Atmos/DTS into plain PCM, it now switches back to the untouched bitstream by itself within seconds.
- **Controller fix:** the controller no longer stops responding after an overlay (like NVIDIA's Alt+Z) pops up.
- **Subtitles remember:** turning subtitles on from the player's own menu sticks for that movie, and new movies follow what you usually do. The useless "Load" entry is gone from the subtitle/audio menus.
- **Smooth trailer reel:** the fullscreen trailers on the home screen now play in the movie player too — no more stutter. Going fullscreen slides the logo and ratings down into place with no cut, each movie's backdrop shows for a couple of seconds before its trailer fades in, and the logo and ratings stay on top.
- **Smoother movies:** fixed the stutter at 24 fps — the app was quietly redrawing itself behind the movie several times a second, which made Windows drop frames. Movie-page trailers now play in the movie player too, so they're smooth as well.
- **Fixed:** watching a trailer on a movie page could crash the app when the trailer ended (or when you backed out of it). Trailers now step aside before they close.
- **Fixed:** opening a franchise page crashed the app on Windows (the home trailer's video was being torn down while the page opened). Pages now open only after the trailer has stepped aside.
- **Tidier pages:** on a movie page the audio/subtitle line no longer runs into the "More in…" row; franchise pages have bigger posters for small franchises and titles clear the button hints.
- **Start over:** on a movie you've started, a round **⟲** button next to **Resume** plays it from the beginning. Resume shows how far in you are right on the button.
- **Read more:** on a movie or franchise page, press **▲** from the buttons (or posters) to highlight the description, then **A** to read all of it.
- **Cleaner movie screen:** the button legend is a tidy line of Xbox buttons just above the timeline that fades out with it after 3 seconds, **▲/▼** shows only the timeline and legend, the volume slider is gone (your receiver has volume), and there's no progress line hanging around during the movie.
- **Fixed:** if the player can't start, **B** now gets you out (it used to leave you stuck on a black screen).
- **Fixed:** movies wouldn't play on the PC renderer since the server moved to the NAS — they stream again.
- **Fixed:** updating could fail with the old app stuck open (and a movie still playing in the background). The updater now closes the old app and its player before installing.
- **Franchise logos:** the Franchises row now shows each franchise's real logo (borrowed from its movies — TMDB doesn't publish franchise logos).

## 0.8.0 - 2026-09-26
- **Search:** press **Y** on the Big Picture home — type with the on-screen keyboard (or a real one) and results appear as you type. Works for titles and whole series ("potter", "jur park").
- **Franchises:** a new row on the home screen, Disney+ style — highlight a franchise and its tile comes alive with a slow slideshow of its movies. Open one for a franchise page with every movie in release order.
- **More in this series, More like this, and Cast** on every movie page (▼ steps through them).
- **My List:** press the **+** on a movie page to save it for later; your list shows up on the home screen.
- **Online subtitles:** in the Versions & Audio picker, choose **Search online…** to find and download subtitles for the exact version you're playing.
- The home screen shows **Y Search · Menu** hints so the shortcuts are easy to find.

## 0.7.3 - 2026-09-26
- **Logos line up on the home screen too:** the movie logo at the top of the home screen (and the mouse layout's home) now sits centered over the year · rating · IMDb · RT · quality row.

## 0.7.2 - 2026-09-26
- **Content ratings** (G, PG, PG-13, R …) now show next to the year — on the trailer wheel, full screen, the movie page and the picker.
- **Logos line up:** on the movie page and in the picker, the logo sits centered over the line beneath it, just like full screen.

## 0.7.1 - 2026-09-26
- **Real Xbox buttons** in the on-screen hints — the green A, red B, blue X and yellow Y, bumpers and D-pad — in the picker, the trailer controls and the in-movie button legend.
- **The picker shows the movie's logo** at the top.
- **Cleaner track names** (e.g. "Original · English DTS-HD MA 5.1", "SDH (full)").
- **Subtitles make sense:** "Automatic" only appears when a movie has a forced track (and says which); otherwise subtitles start Off.

## 0.7.0 - 2026-09-25
- **Pick your version, audio and subtitles.** A new **Versions & Audio** button on the movie page opens a full-screen picker: choose the version (e.g. *4K77*, *Harmy Despecialized*, the 4K remux), then the audio track by its real name (lossless tracks marked, commentaries tagged), then subtitles. The line under the buttons shows what Play will use, and your choice is remembered for next time.
- **Switch versions mid-movie:** press **▼** (or the new Versions button on the control bar) and pick another version — it picks up at the same moment in the same language.
- **The player tells you the buttons:** a short legend appears when a movie starts and whenever you press ▲/▼ — A pause · ◀▶ skip · LB/RB chapters · X audio · Y subtitles · ▼ versions · Start menu · B back.

## 0.6.4 - 2026-09-25
- **Trailer controls:** full-screen trailers now show a title, a gold progress bar with the time, and a pause indicator. **A** pause · **←/→** skip 10 seconds · **B** back. Other buttons no longer close the trailer.

## 0.6.3 - 2026-09-25
- **Fullscreen logos line up:** the movie logo now sits centered over the year · IMDb · Rotten Tomatoes · quality row, whatever their widths.

## 0.6.2 - 2026-09-25
- **Trailer button fixed:** only true HDR trailers switch to the HDR player now — no more screen glitch on regular trailers. In HDR trailers the controller works (A pause, ←/→ skip, B back) and the controls show up.
- **Sequel logos:** movies whose only logo is the series logo (like *The Land Before Time VIII*) now show their subtitle in gold underneath — and most sequels get their own proper logo instead of the series one.
- **Better trailer picks:** when Apple only has a low-res trailer, the studio's HD YouTube trailer is used instead.
- The HDR trailers setting is gold like the other settings.

## 0.6.1 - 2026-09-25
- **The movie player got a glow-up.** New on-screen controls in NASCinema's navy and gold: a title bar, a slim gold timeline with preview thumbnails when you scrub, chapter marks, and time remaining — all fading away while you watch.
- **Full controller control while watching:** **A** play/pause · **←/→** skip 10 seconds · **LB/RB** previous/next chapter · **X** audio track · **Y** subtitles · **Start** menu · **↑/↓** show the controls · **B** back out (or close a menu) · **View** flag a problem.

## 0.6.0 - 2026-09-25
- **Trailers now come from Apple TV** — the studio's own trailers instead of YouTube uploads: the real theatrical trailer (no "now in 4K" re-release promos), 2–3× the picture quality, 5.1 surround, and 4K HDR when Apple has it. The whole library is being switched over in the background; movies Apple doesn't cover keep their YouTube trailer.
- **HDR trailers** — Settings → Display → *HDR trailers*: **Auto** (default — uses HDR when it's switched on for your display), Always, or Never. In Big Picture, HDR trailers play full screen through the same player as your 4K HDR movies.

## 0.5.9 - 2026-09-25
- **New: the flag button.** Something look or sound wrong? Press **View** (the two-squares button) on the controller — or **F8** on the keyboard — right when it happens. NASCinema saves a screenshot plus which movie or trailer was playing and exactly where, shows "Flagged ✓", and gets out of your way. No need to stop and describe it; Claude reads the flags and fixes them.
- View no longer works as Back — use **B** (it always did the same thing).

## 0.5.8 - 2026-09-25
- **The mouse cursor hides while you use the controller or keyboard** — it disappears the moment you press a button and comes back as soon as you move the mouse.
- **Trailers play in English.** YouTube now auto-dubs many trailers into other languages, and the downloader sometimes grabbed a dub (German, Portuguese…). It now always takes the original audio, and the affected trailers were re-downloaded — keeping their 4K picture.

## 0.5.7 - 2026-09-25
- **Correct quality labels.** Widescreen movies stored without their black bars (1920x800) showed "720p" and 4K ones (3840x1600) showed "1080p" — about half the library. Labels now go by the real picture size.

## 0.5.6 - 2026-09-25
- **Trailers decode in software** to get rid of the dotted patch that flickered in the middle of every trailer (the graphics card's video decoder is the suspect). Movies are unaffected.
- Trailers across the library were checked: wrong ones (other movies, TV teasers, fan edits, foreign dubs) were replaced with official English trailers. Terminator 2 now has its original 1991 trailer.

## 0.5.5 - 2026-09-25
- **Fixed the crash when flipping through trailers** — the featured area now keeps one video player instead of creating and destroying one per trailer.
- **The top of the screen follows what you highlight** — as you move through the rows, the backdrop, title and (after a moment) the trailer switch to the highlighted movie. Press Up to get back to the featured rotation.
- Trailers now come only from each movie's official trailer list; Sorcerer's Stone has its real trailer and the US poster.

## 0.5.4 - 2026-09-25
- **Updates install for real now** — NASCinema uses NASRadio's proven updater. When you update, a small "NASCinema Update" window shows progress, closes itself, and the new version opens.
- Includes 0.5.3: the new Big Picture movie page with in-app trailers and playable extras, and right-stick scrolling.

## 0.5.3 - 2026-09-25
- **New Big Picture movie page** — full backdrop, logo, ratings and description, big **Play / Resume** and **Trailer** buttons (the trailer plays right here, fullscreen), and the movie's **extras** as a row you can play. Left/Right move, Up/Down switch between the buttons and the extras, A plays, B goes back.
- **Extras play** — they used to say "coming soon".
- **Right stick scrolls** any page.

## 0.5.2 - 2026-09-25
- **Updates actually install now.** Since 0.4.2 the app closed to update and then nothing happened — the background installer never started (Windows gave it no console, so it quit instantly). It now runs hidden and reliably: the app closes, updates, and reopens by itself.
- Includes everything from 0.5.0 and 0.5.1: Big Picture mode, Xbox controller support, the fixed library, and sharper trailers.

## 0.5.1 - 2026-09-25
- **Xbox controller support** in Big Picture: D-pad or left stick to move (hold to keep moving), **A** to open, **B** to go back, **Start** for the menu. Up from the first row makes the featured trailer fullscreen with sound; Left/Right there changes the movie.
- The controller also works in menus, the update prompt and the movie page: D-pad moves between buttons, A presses, B goes back.
- **Your library is fixed:** Jurassic World, Fallen Kingdom and Dominion are back as their own movies (they were filed under Rebirth), Deathly Hallows Part 2 is no longer filed under Part 1, and ~118 blank "Bonus Features" tiles are gone — those files are now extras on their real movies.
- **Sharper trailers** across the library, and trailers are being fetched for every movie.

## 0.5.0 - 2026-09-24
- **Big Picture mode** — a fullscreen TV layout built to match the Roku channel. NASCinema now opens straight into it on this PC (turn that off in Settings → Display → "Start in Big Picture").
  - The featured movie fills the whole screen with its trailer; logo, ratings and description sit on the left. Letterboxed trailers are never zoomed or cropped.
  - Two rails visible at once; the rail you're on stays in place and the rest scroll under it. Continue Watching shows wide cards with a progress bar.
  - **Keyboard:** arrows move, Enter opens, Esc goes back. Up from the first rail makes the featured trailer fullscreen with sound; Left/Right changes the featured movie. Esc on the home screen opens a menu: Exit Big Picture / Settings / Quit.
  - Xbox controller support is next.
- **Big Picture button** (TV icon) in the regular app bar to switch back in.
- **Featured info no longer floats mid-screen** in the regular layout — it's on the left, like the Roku.

## 0.4.2 - 2026-09-24
- **Updates install silently on Windows** — no more black command window that hangs until you press Ctrl+C. The app closes, updates in the background, reopens itself, and cleans up the downloaded files.
- **Heads-up for THIS update only:** it's still installed by the old updater, so the black window may appear one last time — press Ctrl+C in it and the update finishes. Every update after this one is silent.

## 0.4.1 - 2026-09-24
- **Netflix-style home hero** — the featured movie at the top now works like the Roku: shuffled picks, the backdrop first, then the movie's trailer fades in over it (only once it's actually playing, so a missing trailer just leaves the backdrop). Hover the hero for a moment and it expands to fill the screen with sound on. Every change fades through black instead of snapping.
- **TrueHD plays reliably** — TrueHD tracks now decode to lossless multichannel PCM by default instead of bitstreaming, which dropped out at seamless-branch splices (e.g. ROTS at 2:20). Same lossless audio, the Denon shows "Multi Ch In". DTS-HD, Dolby Digital Plus and Dolby Digital still bitstream. Toggle in Settings → Renderer once the upstream mpv fix lands.
- **New Settings screen** (gear icon on the library bar) with optional theater hooks, all OFF until you turn them on:
  - **Denon** — power on the AVR and switch to the ELKO input when you press Play.
  - **LG TV** — pair once (accept the prompt on the TV), then optionally switch the TV input on Play. The "keep the input from being relabeled PC" option is experimental — the TV may refuse it; a fix is coming.
  - **Refresh-rate match** — switch the display to the movie's frame rate (23.976 etc.) on Play and back on stop.
- **Server moved to the NAS** — the backend now runs on NorthsideNAS; the app's server address is unchanged.

## 0.4.0 - 2026-07-01
- **The player is now built into the app.** On Windows, Play launches a native mpv renderer embedded in the app window — full-quality 4K HDR / Dolby Vision picture and lossless TrueHD/Atmos/DTS-HD bitstream to the AVR, reading straight off the NAS. No separate player window, no transcode.
- **On-video controls, NASCinema-styled** — amber-themed controls appear on mouse move and hide when idle; back and fullscreen buttons, subtitle/audio pickers, and a stats page are all wired in. Hotkeys: Esc/Backspace exit, C subtitles, P audio, I stats, F fullscreen.
- **True HDR output** — the app passes HDR through to the display instead of tone-mapping it down to SDR ("vibrant now").
- **Crisp on 4K displays** — fixed a DPI bug that rendered the app at 2560-wide on a 4K screen.
- **No orphaned players** — mpv is chained to the app's lifetime at the kernel level, so closing (or crashing) the app can never leave audio playing in the background.
- **Search** — a search icon in the library bar with type-ahead results.
- **Auto-connect** — a saved server goes straight to the library; the connect form only appears on first run or failure.
- **The window remembers itself** — size, position, maximized, and fullscreen state persist across launches.

## 0.3.12 - 2026-06-28
- **Casting to the TV now actually plays.** The branded NASCinema now-playing screen was coming up but the movie never started — the receiver was crashing on startup (it referenced a Cast SDK event that no longer exists). Fixed: video **and** audio now play on the branded screen.
- **Phone playback shows the honest badge** — no more false "DIRECT" on the phone; it correctly transcodes.
- **Cast button on the home screen** — connect to the TV first, then pick a movie.
- **Play sends it to the TV when connected** — once you're connected to a TV, a movie's amber Play button casts straight to the TV and turns your phone into the remote (no need to open the local player and tap cast).
- **Remote reconnects when you come back** — locking the phone or switching apps no longer leaves the remote dead. The movie keeps playing on the TV, and when you return to NASCinema it silently rejoins the TV so the remote works again.
- **The remote isn't blank after reconnecting** — when it rejoins the TV it now re-reads what's playing (title, progress, subtitle list), instead of showing an empty remote.
- **Resume where you left off** — movies remember your position and which subtitle was on, locally and when casting. Re-open or re-cast a movie and it picks up where you stopped with your subtitle re-enabled — no more seeking from the start.
- **Accurate resume point when casting** — pressing Stop now pulls the live position from the TV before saving (and the position is saved when you background the app), so it no longer resumes a few minutes behind where you actually were.
- **Branded TV screen is fully custom** — the default Chromecast overlay (title/scrubber/seek/CC) no longer covers our now-playing screen on pause; on pause you see the actual movie frame with a clean bottom gradient. (Receiver-side; applies to any app version.)
- **Reliable cast connect** — if the branded receiver ever can't launch, casting automatically falls back to the default Chromecast receiver, so it always connects.
- **Refresh actually re-scans the library** — the Refresh button now re-scans the disk: it adds new files **and removes ones you deleted** (clearing their cached transcode), instead of only re-reading the database. No more playing a copy you already deleted.

## 0.3.11 - 2026-06-27
- **Custom NASCinema TV receiver is live** — casting now shows the branded now-playing screen on the TV (blurred backdrop, title, progress + "ends at" ETA, stats overlay, Art-Mode idle) instead of the generic Chromecast screen. Media is routed over HTTPS so it loads cleanly.
- Update notice is now a banner on the library, not a SnackBar that could appear under the player.

## 0.3.10 - 2026-06-27
- **Subtitle track picker** on the cast remote — pick any track, not just on/off.
- **Stats for nerds on the remote** — an info button shows what's casting (stream, source codec/res/HDR, container); mirrors onto the TV with the custom receiver.
- **Custom NASCinema TV receiver** (groundwork) — a branded now-playing screen: blurred backdrop, title/clearlogo, progress with an "ends at" ETA, paused-logo in the corner, stats overlay, Art-Mode idle. Activates once it's HTTPS-hosted + registered.

## 0.3.9 - 2026-06-25
- **Roku-style cast remote**: a D-pad ring (play/pause, seek ±10, volume) over buttons for subtitles, library, and stop. Subtitles and volume are now controllable from the phone (volume hides when the AV chain owns it).
- **Force audio passthrough** (native renderer): an opt-in toggle to bitstream TrueHD/Atmos/DTS-HD straight to your AVR — no PC decode.

## 0.3.8 - 2026-06-25
- **Native ELKO renderer** (media_kit/libmpv): direct-plays HEVC/HDR/TrueHD off disk — no server transcode.
- **Capability-aware playback**: the native client direct-plays; the browser still gets the honest transcode + "why" badge.
- **Chromecast from the phone**: pure-Dart CASTV2 sender (works over plain HTTP, no HTTPS), with a device picker.
- **Phone-as-remote**: casting hands off to a remote screen; the session survives navigation so you can browse and cast another movie.
- **Stats for nerds**: an in-player overlay of the probed source + live playback facts.
- **In-app updates**: check / download / install from the server, built by `backend/release.bat`.
