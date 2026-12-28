"""The full run, summed up: per person, per minute, and the shakiest matches as pictures."""
import json
import subprocess
from collections import defaultdict
from pathlib import Path

import cv2
import numpy as np

W = Path(r"C:\Temp\nascinema-xray")
rows = json.loads((W / "timeline_0_1293.json").read_text("utf-8"))
CUT = 0.35
yes, no, times = [], [], defaultdict(list)
for r in rows:
    for f in r["faces"]:
        (yes if f["score"] >= CUT else no).append({**f, "t": r["t"]})
        if f["score"] >= CUT:
            times[f["who"]].append(r["t"])
c = lambda t: f"{t // 60}:{t % 60:02d}"
print(len(rows), "frames,", len(yes) + len(no), "faces,", len(yes), "named,", len(no), "not")
print("scores:", {f"{b / 100:.2f}": sum(b / 100 <= f["score"] < b / 100 + .05 for f in yes + no) for b in range(0, 90, 5)})
big = [f for f in no if f["h"] >= 200]
print("big faces (200px+) left unnamed:", len(big), "of", len(big) + sum(f["h"] >= 200 for f in yes))
print("same person twice in one frame:", [c(r["t"]) for r in rows if len({f["who"] for f in r["faces"] if f["score"] >= CUT}) < sum(f["score"] >= CUT for f in r["faces"])])
for w, ts in sorted(times.items(), key=lambda kv: -len(kv[1])):
    runs, a = [], ts[0]
    for i, t in enumerate(ts):
        if i + 1 == len(ts) or ts[i + 1] - t > 10:
            runs.append(c(a) if a == t else f"{c(a)}-{c(t)}")
            a = ts[i + 1] if i + 1 < len(ts) else 0
    lo = min(f["score"] for f in yes if f["who"] == w)
    print(f"{w}: {len(ts)} frames, lowest {lo}: {', '.join(runs)}")


def sheet(items, name):
    tiles = []
    for f in items:
        raw = subprocess.run([r"C:\ytdl\ffmpeg.exe", "-v", "error", "-ss", str(f["t"]), "-i", str(W / "episode.mkv"), "-frames:v", "1",
                              "-f", "image2pipe", "-c:v", "png", "-"], capture_output=True).stdout
        img = cv2.imdecode(np.frombuffer(raw, np.uint8), 1)
        h = max(f["h"], 60)
        s = min(1080, int(h * 2.6))
        cx = f["x"] + h * 0.38
        x0 = int(np.clip(cx - s * .6, 0, 1920 - int(s * 1.2))) if s * 1.2 < 1920 else 0
        # the row wasn't saved: find the face again by its column
        d = cv2.FaceDetectorYN.create(str(W / "models/yunet.onnx"), "", (1920, 1080), 0.6, 0.3, 50)
        _, fs = d.detect(img)
        fs = [] if fs is None else fs
        y = min(fs, key=lambda q: abs(q[0] - f["x"]) + abs(q[3] - f["h"]))[1] if len(fs) else 300
        y0 = int(np.clip(y - s * .3, 0, 1080 - s))
        t = cv2.resize(img[y0:y0 + s, x0:x0 + int(s * 1.2)], (480, 400), interpolation=cv2.INTER_AREA if s > 400 else cv2.INTER_CUBIC)
        cv2.rectangle(t, (0, 345), (480, 400), (39, 14, 10), -1)
        cv2.putText(t, f"{c(f['t'])}  {f['who']}", (10, 370), cv2.FONT_HERSHEY_SIMPLEX, .75, (255, 255, 255), 2)
        cv2.putText(t, f"{f['score']:.2f}", (10, 394), cv2.FONT_HERSHEY_SIMPLEX, .6, (60, 200, 255), 2)
        tiles.append(t)
    while len(tiles) % 4:
        tiles.append(np.zeros((400, 480, 3), np.uint8))
    cv2.imwrite(str(W / name), np.vstack([np.hstack(tiles[i:i + 4]) for i in range(0, len(tiles), 4)]))


weak, per = [], defaultdict(int)
for f in sorted(yes, key=lambda f: f["score"]):  # the lowest, at most 3 of anyone
    if per[f["who"]] < 3:
        per[f["who"]] += 1
        weak.append(f)
sheet(weak[:12], "weakest.png")
print("weakest:", [(c(f["t"]), f["who"], f["score"], f["second"]) for f in weak[:12]])
near = sorted(big, key=lambda f: -f["score"])[:12]
sheet(near, "unnamed.png")
print("closest unnamed:", [(c(f["t"]), f["who"], f["score"]) for f in near])
