"""Fill a gap only when someone was seen before AND after it. How long a gap is safe?"""
import json
import subprocess
from collections import defaultdict
from pathlib import Path

import cv2
import numpy as np

W = Path(r"C:\Temp\nascinema-xray")
rows = json.loads((W / "timeline_0_1293.json").read_text("utf-8"))
CUT, STEP = 0.35, 2
c = lambda t: f"{t // 60}:{t % 60:02d}"
faces = {r["t"]: r["faces"] for r in rows}
seen = defaultdict(list)
for r in rows:
    for f in r["faces"]:
        if f["score"] >= CUT:
            seen[f["who"]].append(r["t"])
named = {t: {f["who"] for f in fs if f["score"] >= CUT} for t, fs in faces.items()}
hint = {t: {f["who"] for f in fs if .2 <= f["score"] < CUT} for t, fs in faces.items()}  # unsure, leaning
bigs = [t for t, fs in faces.items() if any(f["h"] >= 200 for f in fs)]
print("frames with a big face:", len(bigs), "of", len(rows))
print("no name at all on them before:", sum(not named[t] for t in bigs))
total_hints = sum(len(h - named[t]) for t, h in hint.items())
for gap in (4, 6, 8, 10, 16, 24):
    fill = [(t, w, b - a) for w, ts in seen.items() for a, b in zip(ts, ts[1:]) if STEP < b - a <= gap for t in range(a + STEP, b, STEP)]
    byt = defaultdict(set)
    for t, w, _ in fill:
        byt[t].add(w)
    helped = sum(len((h - named[t]) & byt[t]) for t, h in hint.items())
    print(f"gap up to {gap:2d} s: {len(fill):3d} filled in; leaning guesses confirmed {helped} of {total_hints}; "
          f"big-face frames still without a name {sum(not (named[t] | byt[t]) for t in bigs)}")


def frame(t):
    raw = subprocess.run([r"C:\ytdl\ffmpeg.exe", "-v", "error", "-ss", str(t), "-i", str(W / "episode.mkv"), "-frames:v", "1",
                          "-f", "image2pipe", "-c:v", "png", "-"], capture_output=True).stdout
    return cv2.resize(cv2.imdecode(np.frombuffer(raw, np.uint8), 1), (640, 360), interpolation=cv2.INTER_AREA)


# The riskiest fills: the longest gaps, and the middle of each, where nothing leaned their way.
risky = []
for w, ts in seen.items():
    for a, b in zip(ts, ts[1:]):
        if STEP < b - a <= 10:
            blank = [t for t in range(a + STEP, b, STEP) if w not in hint[t]]
            if blank:
                risky.append((len(blank), b - a, w, a, blank[len(blank) // 2], b))
risky.sort(key=lambda r: (-r[0], r[3]))
print("fills up to 10 s with no sign of them in the gap:", len(risky))
out = []
for k, (_, g, w, a, m, b) in enumerate(risky[:12]):
    tiles = []
    for t, tag in ((a, "seen"), (m, "FILLED IN"), (b, "seen")):
        im = frame(t)
        cv2.rectangle(im, (0, 326), (640, 360), (39, 14, 10), -1)
        cv2.putText(im, f"{c(t)}  {w}  {tag}", (10, 350), cv2.FONT_HERSHEY_SIMPLEX, .7, (60, 200, 255) if t == m else (255, 255, 255), 2)
        tiles.append(im)
    out.append(np.hstack(tiles))
    print(f"  {w}: {c(a)} -> {c(m)} -> {c(b)} ({g} s)")
for i in range(0, len(out), 6):
    cv2.imwrite(str(W / f"memory{i // 6 + 1}.png"), np.vstack(out[i:i + 6]))
