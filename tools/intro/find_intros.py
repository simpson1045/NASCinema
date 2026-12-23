#!/usr/bin/env python3
"""Find TV intros by audio fingerprint from the command line.

The detector itself lives in backend/app/intro_detect.py (since 2026-12-22 the
backend also runs it by itself after a scan adds/replaces episode files, and
POST /api/shows/<id>/intros queues a show by hand). This wrapper is for
one-off runs and options the queue doesn't take (--only).

Runs INSIDE the nascinema container:
  cd /srv/nascinema/backend && PYTHONPATH=$PWD python /data/tools/find_intros.py \
      <show_id> <season> [<season> ...] [--only E1,E2] [--force] [--common] [--after N] [--wide] [--logo]

Per-show defaults (common / after) come from <data_dir>/intros/options.json;
--common / --after override them. Writes <data_dir>/intros/<file_id>.json.
"""
from __future__ import annotations

import asyncio
import sys


async def main(argv: list[str]) -> None:
    from app import intro_detect as D

    force = "--force" in argv
    only = None
    if "--only" in argv:
        only = {int(x.strip().lstrip("Ee")) for x in argv[argv.index("--only") + 1].split(",")}
    # option values aren't seasons (--after 15, --only 3)
    taken = {argv.index(f) + 1 for f in ("--after", "--only") if f in argv}
    nums = [a for i, a in enumerate(argv) if a.isdigit() and i not in taken]
    show_id, seasons = int(nums[0]), [int(x) for x in nums[1:]]
    opts = D.show_options(show_id)
    common = "--common" in argv or bool(opts.get("common"))
    after = float(argv[argv.index("--after") + 1]) if "--after" in argv else float(opts.get("after") or 0)
    wide = "--wide" in argv or bool(opts.get("wide"))
    logo = "--logo" in argv or bool(opts.get("logo"))

    for season in seasons:
        files = await D.season_files(show_id, season)
        print(f"== show {show_id} season {season}: {len(files)} files"
              f"{' (common)' if common else ''}{f' (after {after:g} s)' if after else ''}", flush=True)
        st = D.detect_season(files, force=force, common=common, after=after, only=only,
                             wide=wide, logo=logo,
                             log=lambda m: print(m, flush=True))
        print(f"   done: {st}", flush=True)


if __name__ == "__main__":
    asyncio.run(main(sys.argv[1:]))
