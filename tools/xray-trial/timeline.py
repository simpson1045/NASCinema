"""Who's on screen, one frame every 2 s. Usage: timeline.py START SECONDS"""
import json
import subprocess
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import onnxruntime as ort

W = Path(r"C:\Temp\nascinema-xray")
D = Path(r"C:\Temp\nascinema-uitest\dump9167")
START, SECS, STEP, CUT = int(sys.argv[1]), int(sys.argv[2]), 2, 0.35
TEMPLATE = np.array([[38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366],
                     [41.5493, 92.3655], [70.7299, 92.2041]], np.float32)
det = cv2.FaceDetectorYN.create(str(W / "models/yunet.onnx"), "", (320, 320), 0.7, 0.3, 50)
rec = ort.InferenceSession(str(W / "models/w600k_r50.onnx"), providers=["CPUExecutionProvider"])
name_in = rec.get_inputs()[0].name


def faces(img):
    det.setInputSize((img.shape[1], img.shape[0]))
    _, f = det.detect(img)
    return [] if f is None else list(f)


def embed(img, f):
    m, _ = cv2.estimateAffinePartial2D(f[4:14].reshape(5, 2).astype(np.float32), TEMPLATE, method=cv2.LMEDS)
    a = cv2.warpAffine(img, m, (112, 112))
    x = ((cv2.cvtColor(a, cv2.COLOR_BGR2RGB).astype(np.float32) - 127.5) / 127.5).transpose(2, 0, 1)[None]
    v = rec.run(None, {name_in: x})[0][0]
    return v / np.linalg.norm(v)


cast = json.loads((D / "info.json").read_text("utf-8"))["cast"]
who, vecs = [], []
for p in cast:
    img = cv2.imread(str(D / "img" / p["photo"].split("/")[-1]))
    fs = faces(img)
    if fs:
        who.append(p["character"])
        vecs.append(embed(img, max(fs, key=lambda f: f[2] * f[3])))
V = np.stack(vecs)

t0 = time.time()
cmd = [r"C:\ytdl\ffmpeg.exe", "-v", "error", "-ss", str(START), "-t", str(SECS), "-i", str(W / "episode.mkv"),
       "-vf", f"fps=1/{STEP}:round=up:start_time=0", "-pix_fmt", "bgr24", "-f", "rawvideo", "-"]
rows, n, size = [], 0, 1920 * 1080 * 3
with subprocess.Popen(cmd, stdout=subprocess.PIPE, bufsize=size) as p:
    while len(raw := p.stdout.read(size)) == size:
        img = np.frombuffer(raw, np.uint8).reshape(1080, 1920, 3).copy()
        t = START + n * STEP
        found = []
        for f in faces(img):
            s = V @ embed(img, f)
            i = int(s.argmax())
            found.append({"who": who[i], "score": round(float(s[i]), 2), "second": round(float(np.sort(s)[-2]), 2),
                          "h": int(f[3]), "x": int(f[0])})
        rows.append({"t": t, "faces": found})
        n += 1
took = time.time() - t0
(W / f"timeline_{START}_{SECS}.json").write_text(json.dumps(rows), "utf-8")
for r in rows:
    yes = [f"{f['who']} {f['score']}" for f in r["faces"] if f["score"] >= CUT]
    no = [f"{f['who']} {f['score']} ({f['h']}px)" for f in r["faces"] if f["score"] < CUT]
    print(f"{r['t'] // 60}:{r['t'] % 60:02d}  {', '.join(yes) or '-'}" + (f"    unsure: {', '.join(no)}" if no else ""))
print(f"{n} frames in {took:.1f} s = {took / max(n, 1):.2f} s a frame")
