"""Who's on screen when: scan one movie or episode for the player's "On screen now".

    python scan.py FILE_ID --server http://SERVER:8400

Runs on a PC, not on the server. Reads the file once (gently: 4x playing speed), looks at one frame every 2 seconds,
and compares the faces with the TMDB photos of that title's own cast, never anyone else. Then it learns from the film:
faces it's sure of become extra photos of that person (a child actor whose photos are all grown up: 10 -> 151 frames).
Only names and times go to the server. Unsure = no name.

Needs numpy, opencv-python, onnxruntime, ffmpeg, and two models in --models:
  yunet.onnx       github.com/opencv/opencv_zoo  face_detection_yunet_2023mar.onnx
  w600k_r50.onnx   github.com/deepinsight/insightface  releases v0.7, buffalo_l.zip  (NON-COMMERCIAL use only)
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import time
import urllib.request
from collections import defaultdict
from pathlib import Path

STEP = 2        # seconds between frames
CUT = 0.35      # a face against a photo: at least this alike
CUT_FILM = 0.5  # against a face from the same film (more alike to begin with)
AHEAD = 0.1     # and this far ahead of the next person
FILL = 10       # seen again this soon (frame to frame) = there all along (turned away, a cut to the other one).
                # Was 6: it dropped Kyle Gass from his own scene, B99 S5E22, 2026-12-30


def ranges(times: list[int], step: int = STEP, fill: int = FILL) -> dict:
    """Sightings to stretches: `seen`, and `near` for the short gaps between them."""
    seen, near = [], []
    for t in sorted(set(times)):
        if seen and t - seen[-1][2] <= step:
            seen[-1][2] = t
            continue
        if seen and t - seen[-1][2] <= fill:
            near.append([seen[-1][2] + step / 2, t - step / 2])
        seen.append([t, t, t])
    return {"seen": [[max(0, a - step / 2), b + step / 2] for a, _, b in seen], "near": near}


def _load(models: Path, ffmpeg: str):
    import cv2
    import numpy as np
    import onnxruntime as ort

    spots = np.array([[38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366],
                      [41.5493, 92.3655], [70.7299, 92.2041]], np.float32)
    det = cv2.FaceDetectorYN.create(str(models / "yunet.onnx"), "", (320, 320), 0.7, 0.3, 50)
    rec = ort.InferenceSession(str(models / "w600k_r50.onnx"), providers=["CPUExecutionProvider"])
    name = rec.get_inputs()[0].name

    def faces(img):
        """[(height, 512 numbers)] for each face."""
        det.setInputSize((img.shape[1], img.shape[0]))
        _, found = det.detect(img)
        out = []
        for f in [] if found is None else found:
            m, _ = cv2.estimateAffinePartial2D(f[4:14].reshape(5, 2).astype(np.float32), spots, method=cv2.LMEDS)
            if m is None:
                continue
            a = cv2.cvtColor(cv2.warpAffine(img, m, (112, 112)), cv2.COLOR_BGR2RGB).astype(np.float32)
            v = rec.run(None, {name: ((a - 127.5) / 127.5).transpose(2, 0, 1)[None]})[0][0]
            out.append((float(f[3]), v / np.linalg.norm(v)))
        return out

    def film(source: str, rate: float):
        """(seconds, picture) every STEP seconds."""
        w, h = 1920, 1080
        cmd = [ffmpeg, "-v", "error", "-readrate", str(rate), "-i", source, "-map", "0:v:0", "-vf",
               f"fps=1/{STEP}:round=up:start_time=0,scale={w}:{h}:force_original_aspect_ratio=decrease,"
               f"pad={w}:{h}:(ow-iw)/2:(oh-ih)/2", "-pix_fmt", "bgr24", "-f", "rawvideo", "-"]
        size, n = w * h * 3, 0
        with subprocess.Popen(cmd, stdout=subprocess.PIPE, bufsize=size) as p:
            while len(raw := p.stdout.read(size)) == size:
                yield n * STEP, np.frombuffer(raw, np.uint8).reshape(h, w, 3).copy()
                n += 1
        if p.returncode:
            raise SystemExit(f"ffmpeg stopped with {p.returncode}: nothing was saved")

    return cv2, np, faces, film


def name_faces(np, when, height, vecs, photos):
    """The person's id for each face, or 0. [photos] = {id: [vectors]}."""
    ids = list(photos)
    s = np.stack([(vecs @ np.stack(photos[i]).T).max(1) for i in ids], 1)
    best, top = s.argmax(1), s.max(1)
    lead = top - (np.sort(s, 1)[:, -2] if len(ids) > 1 else 0)
    who = np.where(top >= CUT, best, -1)
    how = top.copy()
    src = np.where((who >= 0) & (lead >= AHEAD) & (height >= 80))[0]
    for _ in range(3):  # what it learns can teach it a little more
        p = np.full((len(vecs), len(ids)), -1.0)
        for k in range(len(ids)):
            mine = src[who[src] == k]
            for i in range(0, len(mine), 256):
                like = vecs @ vecs[mine[i:i + 256]].T
                like[when[:, None] == when[mine[i:i + 256]][None, :]] = -1  # not itself, nor its own frame
                p[:, k] = np.maximum(p[:, k], like.max(1))
        b, t = p.argmax(1), p.max(1)
        ahead = t - (np.sort(p, 1)[:, -2] if len(ids) > 1 else 0)
        new = (who < 0) & (t >= CUT_FILM) & (ahead >= AHEAD)
        who[new], how[new] = b[new], t[new]
        src = np.concatenate([src, np.where(new & (height >= 80))[0]])
    # Nobody is in a frame twice: the likelier one is them.
    top_of = {}
    for i in np.where(who >= 0)[0]:
        key = (int(when[i]), int(who[i]))
        if key in top_of and how[top_of[key]] >= how[i]:
            who[i] = -1
            continue
        if key in top_of:
            who[top_of[key]] = -1
        top_of[key] = i
    return [ids[k] if k >= 0 else 0 for k in who]


def main() -> None:
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("file_id", type=int)
    a.add_argument("--server", default="")
    a.add_argument("--models", type=Path, default=Path("models"))
    a.add_argument("--ffmpeg", default="ffmpeg")
    a.add_argument("--rate", type=float, default=4, help="times playing speed (0 = as fast as it goes)")
    a.add_argument("--source", help="a local copy instead of the server's stream")
    a.add_argument("--cast", type=Path, help="a saved /photos answer instead of asking the server")
    a.add_argument("--faces", type=Path, help="keep the faces here, and reuse them if they're there")
    a.add_argument("--out", type=Path, help="write the result here instead of sending it")
    o = a.parse_args()

    def ask(path: str, body: dict | None = None):
        r = urllib.request.Request(f"{o.server.rstrip('/')}{path}", method="PUT" if body else "GET",
                                   data=json.dumps(body).encode() if body else None,
                                   headers={"Content-Type": "application/json",
                                            # a sign-in for scripts: manage_users.py token NAME
                                            "Authorization": "Bearer " + os.environ.get("NASCINEMA_TOKEN", "")})
        return json.loads(urllib.request.urlopen(r, timeout=120).read())

    cv2, np, faces, film = _load(o.models, o.ffmpeg)
    cast = json.loads(o.cast.read_text("utf-8")) if o.cast else ask(f"/api/player-info/{o.file_id}/photos")
    photos: dict[int, list] = {}
    for p in cast["people"]:
        for url in p["photos"]:
            raw = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"}), timeout=30).read()
            img = cv2.imdecode(np.frombuffer(raw, np.uint8), 1)
            found = faces(img) if img is not None else []
            if found:
                photos.setdefault(p["id"], []).append(max(found, key=lambda f: f[0])[1])
    names = {p["id"]: p["name"] for p in cast["people"]}
    print(f"{len(photos)} of {len(names)} people have a usable photo ({sum(map(len, photos.values()))} photos)")
    if not photos:
        raise SystemExit("nobody to look for")

    t0 = time.time()
    if o.faces and o.faces.exists():
        z = np.load(o.faces)
        when, height, vecs = z["when"], z["height"] if "height" in z else z["boxes"][:, 3], z["vecs"]
    else:
        source = o.source
        if not source:
            source = f"{o.server.rstrip('/')}/api/stream/{o.file_id}/direct"
            if os.environ.get("NASCINEMA_TOKEN"):
                source += "?token=" + ask("/api/auth/media-token")["media_token"]
        rows = []
        for t, img in film(source, o.rate):
            rows += [(t, h, v) for h, v in faces(img)]
            if t % 600 == 0:
                print(f"  {t // 60} min in, {len(rows)} faces, {(time.time() - t0) / 60:.1f} min so far", flush=True)
        if not rows:
            raise SystemExit("no faces at all")
        when, height, vecs = (np.array([r[k] for r in rows]) for k in range(3))
        if o.faces:
            np.savez(o.faces, when=when, height=height, vecs=vecs)
    who = name_faces(np, when, height, vecs, photos)
    times = defaultdict(list)
    for t, w in zip(when, who):
        if w:
            times[w].append(int(t))
    result = {"people": {str(w): ranges(ts) for w, ts in times.items()}}
    named = sum(1 for w in who if w)
    print(f"{named} of {len(who)} faces named, {len(times)} people, {(time.time() - t0) / 60:.1f} min")
    for w, ts in sorted(times.items(), key=lambda kv: -len(kv[1])):
        print(f"  {names[w]}: {len(ts)} frames")
    if o.out:
        o.out.write_text(json.dumps(result), "utf-8")
    else:
        print(ask(f"/api/player-info/{o.file_id}/on-screen", result))


if __name__ == "__main__":
    main()
