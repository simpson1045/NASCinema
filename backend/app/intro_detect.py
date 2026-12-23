"""Skip Intro detection: find the stretch of audio every episode of a season
shares (the theme) and write <data_dir>/intros/<file_id>.json {"start", "end", ...}
— read at play time by api/stream.intro_for.

Moved into the backend 2026-12-22 (from tools/intro/find_intros.py, which is
now a thin command-line wrapper) so it deploys with the app, and so a show scan
can queue detection for the seasons it just added or replaced episodes in —
Matt hit B99 season 3 with no Skip Intro because detection only ever ran when
someone remembered to start it.

How: fingerprint the first LENGTH seconds of each episode (fpcalc -raw), find
the longest near-identical run against neighbouring episodes (an inverted index
on exact values for candidate shifts, then a bit-error-tolerant scan — same idea
as Jellyfin's Intro Skipper).

Per-show settings live in <data_dir>/intros/options.json (not in git — they're
about Matt's library):
  {"3":  {"common": true},   # Animaniacs: keep the per-episode gag line OUT of the skip
   "21": {"after": 15,       # MythBusters: ignore the FilmRise logo at 0:00 ...
          "logo": true,      # ... and save where it ends (<file_id>.start.json):
                             #     the player starts there instead of 0:00
          "wide": true},     # compare with EVERY episode of the season, not
                             #     just neighbours (intro drifts; segment seasons)
   "50": {"skip": true}}     # Whose Line: nothing worth skipping

Detection never touches the database (it runs on a worker thread; the app's
async DB connections belong to the main event loop) — callers look the season's
files up first and hand over a plain list.
"""
from __future__ import annotations

import json
import queue
import shutil
import subprocess
import threading
import time
from collections import Counter
from pathlib import Path
from typing import Callable

from sqlalchemy import select

from .config import get_settings
from .db import SessionLocal
from .models import Episode, MediaFile

ITEM = 0.1238       # seconds per raw chromaprint item
MAX_BITS = 6        # differing bits (of 32) that still count as a match
GAP = 5             # unmatched items tolerated inside a run (~0.6 s)
MIN_LEN = 8.0       # seconds — shorter isn't an intro
MAX_LEN = 120.0
LENGTH = 420        # seconds of audio fingerprinted from the start

# (episode_number, file_id, path) — what a season hands the detector
SeasonFiles = list[tuple[int | None, int, str]]


def intros_dir() -> Path:
    p = Path(get_settings().data_dir) / "intros"
    p.mkdir(parents=True, exist_ok=True)
    return p


def show_options(show_id: int) -> dict:
    """This show's detection settings from intros/options.json ({} = defaults)."""
    try:
        d = json.loads((intros_dir() / "options.json").read_text("utf-8"))
    except (OSError, ValueError):
        return {}
    opts = d.get(str(show_id)) if isinstance(d, dict) else None
    return opts if isinstance(opts, dict) else {}


def fingerprint(path: str) -> list[int]:
    cmd = ["fpcalc", "-raw", "-json", "-length", str(LENGTH), path]
    if shutil.which("ionice"):
        cmd = ["ionice", "-c3"] + cmd
    cmd = ["nice", "-n", "15"] + cmd
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
    return json.loads(out.stdout)["fingerprint"]


def best_run(a: list[int], b: list[int]):
    """Longest near-identical run between a and b -> (items, a_start, a_end, shift)."""
    index: dict[int, list[int]] = {}
    for j, v in enumerate(b):
        index.setdefault(v, []).append(j)
    shifts: Counter = Counter()
    for i, v in enumerate(a):
        hits = index.get(v, ())
        if len(hits) > 10:  # silence/hum repeats one value thousands of times
            continue
        for j in hits:
            shifts[j - i] += 1
    best = None
    for shift, _ in shifts.most_common(12):
        i0, i1 = max(0, -shift), min(len(a), len(b) - shift)
        start = last = None
        for i in range(i0, i1):
            if (a[i] ^ b[i + shift]).bit_count() <= MAX_BITS:
                if start is None:
                    start = i
                last = i
            elif start is not None and i - last > GAP:
                cand = (last - start + 1, start, last, shift)
                best = cand if best is None or cand[0] > best[0] else best
                start = None
        if start is not None:
            cand = (last - start + 1, start, last, shift)
            best = cand if best is None or cand[0] > best[0] else best
    return best


def as_intro(run, other: bool = False):
    """A run -> (start, end) seconds, or None when it's too short/long for an intro."""
    if not run:
        return None
    n, s, e, shift = run
    if other:
        s, e = s + shift, e + shift
    start, end = s * ITEM, (e + 1) * ITEM
    if not (MIN_LEN <= end - start <= MAX_LEN):
        return None
    return round(start, 2), round(end, 2)


def pick_intro(hits: list[tuple[tuple[float, float], object]], common: bool):
    """Choose from the partners' matches. Default: the LONGEST one (stopping at the
    first valid match gave partial intros — The Office S3E11-18). common: only the
    overlap of the matches that agree on where it is (within 20 s of the longest),
    so a part that changes per episode — Animaniacs' gag line, a Simpsons couch
    gag — stays OUT of the skip even when one neighbour happens to share it."""
    if not hits:
        return None
    found = max(hits, key=lambda h: h[0][1] - h[0][0])
    if common and len(hits) >= 2:
        ls = found[0][0]
        near = [h for h in hits if abs(h[0][0] - ls) < 20]
        s, e = max(h[0][0] for h in near), min(h[0][1] for h in near)
        if e - s >= MIN_LEN:
            return (round(s, 2), round(e, 2)), "+".join(str(h[1]) for h in near)
    return found


LOGO_WIN = 40.0     # seconds at the very start searched for a distributor logo
LOGO_MIN, LOGO_MAX = 3.0, 30.0


def logo_end(a: list[int], b: list[int]) -> float | None:
    """The end (seconds) of a clip both files OPEN with at 0:00 — a distributor
    logo like MythBusters' FilmRise bumper — or None. It must start within
    1.5 s of the top in both files and run 3-30 s."""
    n = int(LOGO_WIN / ITEM)
    run = best_run(a[:n], b[:n])
    if not run:
        return None
    items, s, e, shift = run
    if s * ITEM > 1.5 or abs(shift) * ITEM > 1.5:
        return None
    end = (e + 1) * ITEM
    return round(end, 2) if LOGO_MIN <= end - s * ITEM <= LOGO_MAX else None


def detect_season(files: SeasonFiles, *, force: bool = False, common: bool = False,
                  after: float = 0.0, only: set[int] | None = None, wide: bool = False,
                  logo: bool = False, log: Callable[[str], None] = print) -> dict:
    """Write intros/<file_id>.json for every episode file of one season that
    doesn't have one yet (all of them with force). Partners = the first file of
    the episodes 1 and 2 either side. after: ignore that many seconds at the
    start (a distributor logo identical on every file)."""
    out = intros_dir()
    stats = {"found": 0, "none": 0, "skipped": 0, "failed": 0}
    eps: list[tuple[int | None, list[int]]] = []
    for en, fid, _ in files:
        if eps and en is not None and eps[-1][0] == en:
            eps[-1][1].append(fid)
        else:
            eps.append((en, [fid]))
    paths = {fid: path for _, fid, path in files}
    fps: dict[int, list[int]] = {}
    off = int(after / ITEM)

    def fp(fid: int) -> list[int]:
        if fid not in fps:
            t = time.time()
            fps[fid] = fingerprint(paths[fid])
            log(f"   fingerprinted {fid} ({len(fps[fid])} items, {time.time() - t:.0f} s)")
        return fps[fid]

    for k, (en, fids) in enumerate(eps):
        if only and en not in only:
            continue
        if wide:  # every other episode: segment-split seasons, shows whose intro drifts
            partners = [eps[j][1][0] for j in range(len(eps)) if j != k]
        else:
            partners = [eps[j][1][0] for j in (k + 1, k - 1, k + 2, k - 2) if 0 <= j < len(eps)]
        for fid in fids:
            dest = out / f"{fid}.json"
            logo_dest = out / f"{fid}.start.json"
            need_logo = logo and (force or not logo_dest.exists())
            if need_logo:
                ends = []
                for other in partners[:4]:
                    try:
                        e = logo_end(fp(fid), fp(other))
                    except Exception:
                        continue
                    if e:
                        ends.append((e, other))
                if ends:
                    e, other = max(ends)
                    logo_dest.write_text(json.dumps({
                        "start": e, "method": "logo", "pair": other, "episode": en,
                        "made": time.strftime("%Y-%m-%dT%H:%M:%S")}), "utf-8")
                    stats["logo"] = stats.get("logo", 0) + 1
                    log(f"E{en} ({fid}): logo 0:00 -> {e:.2f} s, playback will start there")
            if dest.exists() and not force:
                stats["skipped"] += 1
                continue
            hits = []
            for other in partners:
                try:
                    intro = as_intro(best_run(fp(fid)[off:], fp(other)[off:]))
                except Exception as e:  # unreadable/odd file: skip this pairing
                    log(f"E{en} ({fid}): fingerprint failed vs {other}: {e!r}")
                    continue
                if intro and off:
                    intro = (round(intro[0] + off * ITEM, 2), round(intro[1] + off * ITEM, 2))
                if intro:
                    hits.append((intro, other))
            found = pick_intro(hits, common)
            if not found:
                stats["none"] += 1
                log(f"E{en} ({fid}): NO INTRO FOUND")
                continue
            (start, end), other = found
            dest.write_text(json.dumps({
                "start": start, "end": end, "method": "chromaprint", "pair": other,
                "episode": en, "made": time.strftime("%Y-%m-%dT%H:%M:%S"),
                **({"common": True} if common else {}), **({"after": after} if after else {}),
            }), "utf-8")
            stats["found"] += 1
            log(f"E{en} ({fid}): intro {start // 60:.0f}:{start % 60:05.2f} -> "
                f"{end // 60:.0f}:{end % 60:05.2f} ({end - start:.1f} s, vs {other})")
    return stats


async def season_files(show_id: int, season: int) -> SeasonFiles:
    """Every episode file of a season, in episode order (main event loop only)."""
    async with SessionLocal() as s:
        rows = (await s.execute(
            select(Episode.episode_number, MediaFile.id, MediaFile.path)
            .join(MediaFile, MediaFile.episode_id == Episode.id)
            .where(Episode.show_id == show_id, Episode.season_number == season,
                   MediaFile.kind == "episode")
            .order_by(Episode.episode_number, MediaFile.id))).all()
    return [(r[0], r[1], r[2]) for r in rows]


# --- Background queue: one worker thread, one season at a time ----------------

_queue: "queue.Queue[tuple[int, int, SeasonFiles, bool]]" = queue.Queue()
_queued: set[tuple[int, int]] = set()
_lock = threading.Lock()
_worker: threading.Thread | None = None
state: dict = {"running": None, "done": []}


def _log_line(msg: str) -> None:
    try:
        with open(intros_dir() / "auto.log", "a", encoding="utf-8") as f:
            f.write(time.strftime("%Y-%m-%d %H:%M:%S ") + msg + "\n")
    except OSError:
        pass


def enqueue(show_id: int, season: int, files: SeasonFiles, force: bool = False) -> str:
    """Queue one season for detection. Returns "queued", or why it wasn't."""
    global _worker
    if show_options(show_id).get("skip"):
        return "skipped (options.json says this show has no intro)"
    if season <= 0:
        return "skipped (specials)"
    if len(files) < 2:
        return "skipped (needs 2+ episodes to compare)"
    with _lock:
        if (show_id, season) in _queued:
            return "already queued"
        _queued.add((show_id, season))
        _queue.put((show_id, season, files, force))
        if _worker is None or not _worker.is_alive():
            _worker = threading.Thread(target=_run, name="intro-detect", daemon=True)
            _worker.start()
    return "queued"


def _run() -> None:
    while True:
        try:
            show_id, season, files, force = _queue.get(timeout=5)
        except queue.Empty:
            return
        opts = show_options(show_id)
        state["running"] = f"show {show_id} season {season}"
        _log_line(f"== show {show_id} season {season}: {len(files)} files {opts or ''}")
        try:
            st = detect_season(files, force=force, common=bool(opts.get("common")),
                               after=float(opts.get("after") or 0),
                               wide=bool(opts.get("wide")), logo=bool(opts.get("logo")),
                               log=_log_line)
            _log_line(f"   done: {st}")
            state["done"] = (state["done"] + [{"show": show_id, "season": season, **st}])[-20:]
        except Exception as e:  # never kill the worker over one season
            _log_line(f"   FAILED: {e!r}")
        finally:
            with _lock:
                _queued.discard((show_id, season))
            state["running"] = None


def queue_status() -> dict:
    with _lock:
        waiting = sorted(_queued)
    return {"running": state["running"], "queued": [f"{s}/{n}" for s, n in waiting],
            "recent": state["done"]}
