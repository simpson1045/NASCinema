#!/usr/bin/env python3
"""Find TV intros by audio fingerprint — the stretch every episode shares.

Runs INSIDE the nascinema container (uses the app's DB/config and the
container's fpcalc/chromaprint). For each episode of a season: fingerprint the
first LENGTH seconds of audio (fpcalc -raw), compare with a neighbouring
episode, keep the longest common run between MIN_LEN and MAX_LEN seconds =
the theme. Writes <data_dir>/intros/<file_id>.json:
  {"start": s, "end": s, "method": "chromaprint", "pair": other_file_id, ...}

Same idea as Jellyfin's Intro Skipper (inverted index on exact fingerprint
values to find candidate shifts, then a bit-error-tolerant run scan).

  python find_intros.py <show_id> <season> [<season> ...] [--only E1,E2] [--force]
"""
from __future__ import annotations

import asyncio
import json
import shutil
import subprocess
import sys
import time
from collections import Counter
from pathlib import Path

ITEM = 0.1238       # seconds per raw chromaprint item
MAX_BITS = 6        # differing bits (of 32) that still count as a match
GAP = 5             # unmatched items tolerated inside a run (~0.6 s)
MIN_LEN = 8.0       # seconds — shorter isn't an intro
MAX_LEN = 120.0
LENGTH = 420        # seconds of audio fingerprinted from the start


def fingerprint(path: str) -> list[int]:
    cmd = ["fpcalc", "-raw", "-json", "-length", str(LENGTH), path]
    if shutil.which("ionice"):
        cmd = ["ionice", "-c3"] + cmd
    cmd = ["nice", "-n", "15"] + cmd
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=900)
    return json.loads(out.stdout)["fingerprint"]


def best_run(a: list[int], b: list[int]):
    """Longest near-identical run between a and b → (items, a_start, a_end, shift)."""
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
    if not run:
        return None
    n, s, e, shift = run
    if other:
        s, e = s + shift, e + shift
    start, end = s * ITEM, (e + 1) * ITEM
    length = end - start
    if not (MIN_LEN <= length <= MAX_LEN):
        return None
    return round(start, 2), round(end, 2)


async def main(argv: list[str]) -> None:
    import httpx
    from app.config import get_settings
    from app.db import SessionLocal
    from app.models import MediaFile

    force = "--force" in argv
    # --common: keep only what an episode shares with EVERY partner that matched
    # (the overlap), so a part that changes per episode — Animaniacs' gag line, a
    # Simpsons couch gag — never ends up inside the skip, even when one neighbour
    # happens to share it. Default (no flag): the longest single match (The Office).
    common = "--common" in argv
    # --after N: ignore the first N seconds of every episode — a distributor logo
    # that's identical on every file (MythBusters' FilmRise bumper) otherwise
    # "wins" and the Skip button would skip the logo instead of the theme.
    after = float(argv[argv.index("--after") + 1]) if "--after" in argv else 0.0
    off = int(after / ITEM)
    only = None
    if "--only" in argv:
        only = {int(x.strip().lstrip("Ee")) for x in argv[argv.index("--only") + 1].split(",")}
    # option values aren't seasons (--after 15, --only 3)
    taken = {argv.index(f) + 1 for f in ("--after", "--only") if f in argv}
    nums = [a for i, a in enumerate(argv) if a.isdigit() and i not in taken]
    show_id, seasons = int(nums[0]), [int(x) for x in nums[1:]]
    out_dir = Path(get_settings().data_dir) / "intros"
    out_dir.mkdir(parents=True, exist_ok=True)

    async with httpx.AsyncClient(timeout=30) as c:
        show = (await c.get(f"http://localhost:8400/api/shows/{show_id}")).json()
    for season in seasons:
        eps = sorted((e["episode_number"], e["files"][0]["id"]) for e in show["episodes"]
                     if e["season_number"] == season and e.get("files"))
        async with SessionLocal() as s:
            paths = {fid: (await s.get(MediaFile, fid)).path for _, fid in eps}
        print(f"== {show['title']} season {season}: {len(eps)} episodes", flush=True)
        fps: dict[int, list[int]] = {}

        def fp(fid: int) -> list[int]:
            if fid not in fps:
                t = time.time()
                fps[fid] = fingerprint(paths[fid])
                print(f"   fingerprinted {fid} ({len(fps[fid])} items, {time.time() - t:.0f} s)", flush=True)
            return fps[fid]

        for k, (en, fid) in enumerate(eps):
            if only and en not in only:
                continue
            dest = out_dir / f"{fid}.json"
            if dest.exists() and not force:
                print(f"E{en} ({fid}): already done", flush=True)
                continue
            # neighbours to compare with: next, previous, then two away
            partners = [eps[j][1] for j in (k + 1, k - 1, k + 2, k - 2) if 0 <= j < len(eps)]
            # Try every partner and keep the LONGEST match. Stopping at the first
            # valid one gave partial intros when the next episode only lined up
            # for part of the theme (The Office S3E11-18: 11-16 s of ~32 s).
            found = None
            hits = []
            for other in partners:
                intro = as_intro(best_run(fp(fid)[off:], fp(other)[off:]))
                if intro and off:
                    intro = (round(intro[0] + off * ITEM, 2), round(intro[1] + off * ITEM, 2))
                if intro:
                    hits.append((intro, other))
                if intro and (found is None or
                              intro[1] - intro[0] > found[0][1] - found[0][0]):
                    found = (intro, other)
            if common and len(hits) >= 2:
                # Overlap of the matches that agree on roughly WHERE the intro is
                # (within 20 s of the longest one) — a stray match elsewhere
                # doesn't get to shrink it to nothing.
                (ls, le), _ = found
                near = [h for h in hits if abs(h[0][0] - ls) < 20]
                s, e = max(h[0][0] for h in near), min(h[0][1] for h in near)
                if e - s >= MIN_LEN:
                    found = ((round(s, 2), round(e, 2)), "+".join(str(h[1]) for h in near))
            if not found:
                print(f"E{en} ({fid}): NO INTRO FOUND", flush=True)
                continue
            (start, end), other = found
            dest.write_text(json.dumps({
                "start": start, "end": end, "method": "chromaprint", "pair": other,
                "season": season, "episode": en, "made": time.strftime("%Y-%m-%dT%H:%M:%S"),
            }), "utf-8")
            print(f"E{en} ({fid}): intro {start // 60:.0f}:{start % 60:05.2f} → "
                  f"{end // 60:.0f}:{end % 60:05.2f} ({end - start:.1f} s, vs {other})", flush=True)


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1:]))
