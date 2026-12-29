"""Name a film's saved faces from the cast photos: one photo each, then all of them. Usage: match.py NAME"""
import json
import sys
import urllib.request
from collections import Counter, defaultdict

import cv2
import numpy as np

from movie import W, det, embed

O = W / sys.argv[1]
CUT = 0.35
cast = [p for p in json.loads((O / "cast.json").read_text("utf-8")) if "(voice)" not in (p["character"] or "")]
(O / "photos").mkdir(exist_ok=True)
people, one, many = [], [], []  # many: (person index, vector)
for p in cast:
    urls = list(dict.fromkeys([u for u in [p["photo"], *p["more"]] if u]))
    got = []
    for u in urls:
        f = O / "photos" / u.strip("/")
        if not f.exists():
            r = urllib.request.Request(f"https://image.tmdb.org/t/p/h632{u}", headers={"User-Agent": "Mozilla/5.0"})
            f.write_bytes(urllib.request.urlopen(r, timeout=20).read())
        img = cv2.imread(str(f))
        det.setInputSize((img.shape[1], img.shape[0]))
        _, fs = det.detect(img)
        if fs is not None:
            got.append(embed(img, max(fs, key=lambda q: q[2] * q[3])))
    if not got:
        print("no usable photo:", p["character"])
        continue
    k = len(people)
    people.append(p["character"])
    one.append((k, got[0]))
    many += [(k, v) for v in got]
    if len(got) > 1:
        print(f"{p['character']}: {len(got)} photos, likeness to the main one {[round(float(v @ got[0]), 2) for v in got[1:]]}")
z = np.load(O / "faces.npz")
when, boxes, vecs = z["when"], z["boxes"], z["vecs"]
print(int(z["frames"]), "frames,", len(vecs), "faces,", int((boxes[:, 3] >= 200).sum()), "of them big (200 px+)")


def score(photos):
    s = np.full((len(vecs), len(people)), -1.0)
    for k, v in photos:
        s[:, k] = np.maximum(s[:, k], vecs @ v)
    return s


c = lambda t: f"{t // 3600}:{t % 3600 // 60:02d}:{t % 60:02d}"
res = {}
for tag, photos in (("one photo each", one), ("all photos", many)):
    s = score(photos)
    best, top = s.argmax(1), s.max(1)
    yes, big = top >= CUT, boxes[:, 3] >= 200
    res[tag] = (best, top, np.sort(s, 1)[:, -2])
    print(f"\n== {tag}: {yes.sum()} named; big faces {100 * (yes & big).sum() / big.sum():.0f}% named; in between .20-.35: {((top >= .2) & ~yes).sum()}")
    dup = sum(n > 1 for n in Counter((int(w), int(b)) for w, b, y in zip(when, best, yes) if y).values())
    print("same person twice in one frame:", dup)
    per = Counter(people[b] for b, y in zip(best, yes) if y)
    print({k: v for k, v in per.most_common()})
b1, t1, _ = res["one photo each"]
b2, t2, s2 = res["all photos"]
both = (t1 >= CUT) & (t2 >= CUT)
print("\nnamed both ways but differently:", [(c(int(when[i])), people[b1[i]], people[b2[i]]) for i in np.where(both & (b1 != b2))[0]][:10])
times = defaultdict(list)
for w, b, t in zip(when, b2, t2):
    if t >= CUT:
        times[people[b]].append(int(w))
print()
for w, ts in sorted(times.items(), key=lambda kv: -len(kv[1])):
    runs, a = [], ts[0]
    for i, t in enumerate(ts):
        if i + 1 == len(ts) or ts[i + 1] - t > 90:
            runs.append(c(a) if a == t else f"{c(a)}-{c(t)}")
            a = ts[i + 1] if i + 1 < len(ts) else 0
    print(f"{w}: {', '.join(runs)}")


def sheet(frames, name):
    tiles = []
    for t, mark in frames:
        img = cv2.imread(str(O / f"stills/{t:05d}.jpg"))
        for i in np.where(when == t)[0]:
            x, y, w, h = boxes[i].astype(int)
            ok = t2[i] >= CUT
            if not ok and h < 90:
                continue
            col = (80, 220, 80) if ok else (60, 170, 255)
            cv2.rectangle(img, (x, y), (x + w, y + h), col, 5)
            text = f"{people[b2[i]]} {t2[i]:.2f}" if ok else "no name"
            if i in mark:
                text = "> " + text
            at = (max(5, min(x, 1450)), max(50, y - 14))
            cv2.putText(img, text, at, cv2.FONT_HERSHEY_SIMPLEX, 1.6, (0, 0, 0), 11)
            cv2.putText(img, text, at, cv2.FONT_HERSHEY_SIMPLEX, 1.6, col, 4)
        cv2.putText(img, c(t), (30, 1050), cv2.FONT_HERSHEY_SIMPLEX, 1.8, (0, 0, 0), 12)
        cv2.putText(img, c(t), (30, 1050), cv2.FONT_HERSHEY_SIMPLEX, 1.8, (255, 255, 255), 4)
        tiles.append(cv2.resize(img, (800, 450), interpolation=cv2.INTER_AREA))
    cv2.imwrite(str(O / name), np.vstack([np.hstack(tiles[i:i + 2]) for i in range(0, len(tiles) - 1, 2)]))


weak, per, used = [], Counter(), set()
for i in np.argsort(t2):  # the lowest that got a name: 2 of anyone at most
    if t2[i] >= CUT and per[b2[i]] < 2 and int(when[i]) not in used:
        per[b2[i]] += 1
        used.add(int(when[i]))
        weak.append((int(when[i]), {i}))
print("\nweakest:", [(c(t), people[b2[i]], round(float(t2[i]), 2)) for t, (i,) in ((t, tuple(m)) for t, m in weak[:12])])
sheet(weak[:12], "weakest.png")
bigno = [i for i in np.argsort(-boxes[:, 3]) if t2[i] < CUT]
pick, last = [], []
for i in bigno:
    if all(abs(int(when[i]) - q) > 60 for q in last):
        last.append(int(when[i]))
        pick.append((int(when[i]), {i}))
    if len(pick) == 10:
        break
sheet(sorted(pick, key=lambda p: p[0]), "missed.png")
