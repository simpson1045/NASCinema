# MythBusters Skip Intro by LOGO CARD (2026-12-26). The FilmRise MythBusters
# episodes all differ, so "find the audio every episode shares" (intro_detect)
# was right in only 3 of 9 test episodes. Every regular episode does show the
# MYTHBUSTERS logo card at the end of the theme, so this finds it by matching
# 64x36 frames (2 fps, first 4 min) against 3 reference logo frames, read-only.
# Specials have no logo card (score ~0.66): skip anything under 0.85.
# Written so far: Season 2009 -> intro = [logo - 40 s, logo + 1.5 s] (theme starts
# 40-42 s before the logo, checked on frames; the chalkboard episode title after
# the logo still plays). Each era's theme length differs: measure it from frames
# before writing 2010-2014. Run inside the nascinema container, low priority:
#   docker cp this nascinema:/tmp/logo_season.py
#   docker exec -d nascinema nice -n 19 ionice -c3 python /tmp/logo_season.py 2010
# Read-only: find the MYTHBUSTERS logo card in every episode of one season.
# usage: python /tmp/logo_season.py 2009  -> /tmp/logo_<season>.out (json lines)
import asyncio, json, subprocess, sys, time
sys.path.insert(0, "/srv/nascinema/backend")
import app.db as d
from sqlalchemy import text
W, H = 64, 36
SEASON = sys.argv[1]
REFS = [(5277, 87.0), (5352, 111.45), (5336, 100.0)]  # 2009, 2013, 2011-12 logo cards
OUT = open(f"/tmp/logo_{SEASON}.out", "w", buffering=1)

async def q(sql, **kw):
    async with d.engine.connect() as c:
        return (await c.execute(text(sql), kw)).all()

def frames(path, t0=0, dur=None, fps=None):
    cmd = ["ffmpeg", "-nostdin", "-loglevel", "error", "-ss", str(t0)]
    if dur: cmd += ["-t", str(dur)]
    cmd += ["-i", path, "-vf", (f"fps={fps}," if fps else "") + f"scale={W}:{H}"]
    if not fps: cmd += ["-frames:v", "1"]
    cmd += ["-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
    raw = subprocess.run(cmd, capture_output=True).stdout
    n = W * H * 3
    return [raw[i:i + n] for i in range(0, len(raw) - n + 1, n)]

def prep(b):
    m = sum(b) / len(b); v = [x - m for x in b]
    s = sum(x * x for x in v) ** 0.5 or 1.0
    return [x / s for x in v]

refs = []
for fid, t in REFS:
    p = asyncio.run(q("select path from media_files where id=:i", i=fid))[0][0]
    refs.append(prep(frames(p, t0=t)[0]))
rows = asyncio.run(q("select id, path from media_files where path like :p order by path",
                     p=f"/shows/MythBusters/Season {SEASON}/%"))
OUT.write(json.dumps({"season": SEASON, "episodes": len(rows)}) + "\n")
for fid, path in rows:
    t1 = time.time()
    try: intro = json.load(open(f"/data/intros/{fid}.json"))
    except Exception: intro = {}
    sc = []
    for i, f in enumerate(frames(path, dur=240, fps=2)):
        p = prep(f)
        sc.append((max(sum(x * y for x, y in zip(p, r)) for r in refs), i / 2.0))
    best = max(sc) if sc else (0, None)
    OUT.write(json.dumps({"id": fid, "file": path.split("/")[-1][:70], "logo": best[1],
        "score": round(best[0], 3), "intro": [intro.get("start"), intro.get("end")],
        "start_at": intro.get("start_at"), "secs": round(time.time() - t1)}) + "\n")
OUT.write("DONE\n")
