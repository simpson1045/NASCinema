"""Read a film once, straight off the server: keep a still and every face's numbers, one frame every 2 s.
Usage: movie.py FILE_ID NAME   (throttled to 4x playing speed, about 14 MB/s here)"""
import json
import subprocess
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import onnxruntime as ort

W = Path(r"C:\Temp\nascinema-xray")
FILE, NAME, STEP = sys.argv[1], sys.argv[-1], 2
OUT = W / NAME
(OUT / "stills").mkdir(parents=True, exist_ok=True)
TEMPLATE = np.array([[38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366],
                     [41.5493, 92.3655], [70.7299, 92.2041]], np.float32)
det = cv2.FaceDetectorYN.create(str(W / "models/yunet.onnx"), "", (1920, 1080), 0.7, 0.3, 50)
rec = ort.InferenceSession(str(W / "models/w600k_r50.onnx"), providers=["CPUExecutionProvider"])
name_in = rec.get_inputs()[0].name


def embed(img, f):
    m, _ = cv2.estimateAffinePartial2D(f[4:14].reshape(5, 2).astype(np.float32), TEMPLATE, method=cv2.LMEDS)
    a = cv2.warpAffine(img, m, (112, 112))
    x = ((cv2.cvtColor(a, cv2.COLOR_BGR2RGB).astype(np.float32) - 127.5) / 127.5).transpose(2, 0, 1)[None]
    v = rec.run(None, {name_in: x})[0][0]
    return v / np.linalg.norm(v)


if __name__ == "__main__":
    cmd = [r"C:\ytdl\ffmpeg.exe", "-v", "error", "-readrate", "4", "-i", f"http://SERVER:8400/api/stream/{FILE}/direct",
           "-map", "0:v:0", "-vf", f"fps=1/{STEP}:round=up:start_time=0,scale=1920:1080", "-pix_fmt", "bgr24", "-f", "rawvideo", "-"]
    size, n, t0 = 1920 * 1080 * 3, 0, time.time()
    when, boxes, vecs = [], [], []
    with subprocess.Popen(cmd, stdout=subprocess.PIPE, bufsize=size) as p:
        while len(raw := p.stdout.read(size)) == size:
            img = np.frombuffer(raw, np.uint8).reshape(1080, 1920, 3).copy()
            _, fs = det.detect(img)
            for f in ([] if fs is None else fs):
                when.append(n * STEP)
                boxes.append(f[:4])
                vecs.append(embed(img, f))
            cv2.imwrite(str(OUT / f"stills/{n * STEP:05d}.jpg"), img, [cv2.IMWRITE_JPEG_QUALITY, 88])
            n += 1
            if n % 30 == 0:
                (OUT / "progress.txt").write_text(f"{n} frames, film at {n * STEP / 60:.0f} min, {len(vecs)} faces, {(time.time() - t0) / 60:.1f} min so far")
    np.savez(OUT / "faces.npz", when=np.array(when), boxes=np.array(boxes), vecs=np.array(vecs), frames=n)
    (OUT / "progress.txt").write_text(f"DONE {n} frames, {len(vecs)} faces, {(time.time() - t0) / 60:.1f} min")
    print((OUT / "progress.txt").read_text())
