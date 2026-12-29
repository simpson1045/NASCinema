"""Use faces already named in the film as extra photos of that person. Usage: learn.py jp"""
import contextlib
import io
from collections import Counter

import cv2
import numpy as np

with contextlib.redirect_stdout(io.StringIO()):
    import match as m
when, boxes, vecs, people, c, O = m.when, m.boxes, m.vecs, m.people, m.c, m.O
best, top, second = m.b2, m.t2, m.s2
big = boxes[:, 3] >= 200
base = top >= m.CUT
S = vecs @ vecs.T
near = np.abs(when[:, None] - when[None, :]) <= 0  # never compare a face with its own frame
S[near] = -1

# How alike are two faces in THIS film? Only the ones the photos were very sure of (0.5+).
sure = np.where((top >= .5) & (top - second >= .2))[0]
A = S[np.ix_(sure, sure)]
same = best[sure][:, None] == best[sure][None, :]
far = np.abs(when[sure][:, None] - when[sure][None, :]) > 60  # another scene, not the next frame
print(len(sure), "very sure faces. Different people, likeness:",
      {q: round(float(np.quantile(A[~same & (A > -1)], q)), 2) for q in (.5, .99, .999, 1)},
      "| same person, another scene:", {q: round(float(np.quantile(A[same & far & (A > -1)], q)), 2) for q in (.05, .5)})


def learn(seeds, who, cut, rounds):
    """seeds: face numbers to learn from; who: name per face (-1 = none)."""
    who = who.copy()
    src = list(seeds)
    for r in range(rounds):
        P = np.full((len(vecs), len(people)), -1.0)
        for k in range(len(people)):
            mine = [i for i in src if who[i] == k]
            if mine:
                P[:, k] = S[:, mine].max(1)
        b, t = P.argmax(1), P.max(1)
        s2 = np.sort(P, 1)[:, -2]
        new = (who < 0) & (t >= cut) & (t - s2 >= .1)
        who[new] = b[new]
        src += list(np.where(new & (boxes[:, 3] >= 80))[0])
        yield who.copy(), new, t


# The check: hide the names of every very sure face in half the film, learn from the other half, compare.
half = (when // 600) % 2 == 0
for cut in (.4, .45, .5, .55):
    who = np.where(base & half & (top - second >= .1) & (boxes[:, 3] >= 80), best, -1)
    got = list(learn(np.where(who >= 0)[0], who, cut, 2))[-1][0]
    t = [i for i in sure if not half[i]]
    named = [i for i in t if got[i] >= 0]
    wrong = [i for i in named if got[i] != best[i]]
    print(f"cutoff {cut}: of {len(t)} hidden names it found {len(named)} and got {len(wrong)} wrong",
          Counter(f"{people[best[i]]} called {people[got[i]]}" for i in wrong).most_common(3))

CUT = .5
who0 = np.where(base, best, -1)
seeds = np.where(base & (top - second >= .1) & (boxes[:, 3] >= 80))[0]
print("\nbefore:", int(base.sum()), "named,", f"{100 * (base & big).sum() / big.sum():.0f}% of big")
added = np.zeros(len(vecs))
for r, (who, new, t) in enumerate(learn(seeds, who0, CUT, 3), 1):
    added[new] = t[new]
    twice = sum(n > 1 for n in Counter((int(w), int(b)) for w, b in zip(when, who) if b >= 0).values())
    print(f"round {r}: +{new.sum()} -> {(who >= 0).sum()} named, {100 * ((who >= 0) & big).sum() / big.sum():.0f}% of big; same person twice in a frame: {twice}")
a, b = Counter(people[k] for k in who0 if k >= 0), Counter(people[k] for k in who if k >= 0)
print({k: f"{a.get(k, 0)} -> {v}" for k, v in b.most_common()})
np.save(O / "learned.npy", who)


def runs(k):
    ts = sorted(set(int(w) for w, x in zip(when, who) if x == k))
    out, s = [], ts[0]
    for i, t in enumerate(ts):
        if i + 1 == len(ts) or ts[i + 1] - t > 90:
            out.append(c(s) if s == t else f"{c(s)}-{c(t)}")
            s = ts[i + 1] if i + 1 < len(ts) else 0
    return ", ".join(out)


print("Tim:", runs(people.index("Tim")))


def sheet(idx, name):
    tiles = []
    for n, i in enumerate(idx, 1):
        img = cv2.imread(str(O / f"stills/{int(when[i]):05d}.jpg"))
        x, y, w, h = boxes[i].astype(int)
        size = int(np.clip(h * 4, 420, 1080))
        wid = min(int(size * 1.2), 1300)
        x0 = int(np.clip(x + w / 2 - wid / 2, 285, 1585 - wid))
        y0 = int(np.clip(y + h / 2 - size * .45, 0, 1080 - size))
        cut = img[y0:y0 + size, x0:x0 + wid].copy()
        if cut.mean() < 60:
            cut = (255 * (cut / 255.0) ** 0.55).astype(np.uint8)
        kx, ky = 540 / wid, 450 / size
        cut = cv2.resize(cut, (540, 450), interpolation=cv2.INTER_AREA if kx < 1 else cv2.INTER_CUBIC)
        cv2.rectangle(cut, (int((x - x0) * kx), int((y - y0) * ky)), (int((x - x0 + w) * kx), int((y - y0 + h) * ky)), (80, 220, 80), 3)
        bar = np.full((60, 540, 3), (39, 14, 10), np.uint8)
        cv2.putText(bar, f"{n}. {people[who[i]]}?", (12, 42), cv2.FONT_HERSHEY_SIMPLEX, 1.2, (255, 255, 255), 3)
        cv2.putText(bar, c(int(when[i])), (400, 40), cv2.FONT_HERSHEY_SIMPLEX, .8, (60, 200, 255), 2)
        tiles.append(cv2.copyMakeBorder(np.vstack([cut, bar]), 5, 5, 5, 5, cv2.BORDER_CONSTANT, value=(0, 0, 0)))
    while len(tiles) % 4:
        tiles.append(np.zeros_like(tiles[0]))
    cv2.imwrite(str(O / name), np.vstack([np.hstack(tiles[r:r + 4]) for r in range(0, len(tiles), 4)]))


new = np.where((who >= 0) & (who0 < 0))[0]


def shaky(pool, n, per):
    out, seen, cnt = [], [], Counter()
    for i in sorted(pool, key=lambda i: added[i]):
        if cnt[who[i]] < per and all(abs(int(when[i]) - q) > 20 for q in seen):
            cnt[who[i]] += 1
            seen.append(int(when[i]))
            out.append(i)
        if len(out) == n:
            break
    return out


tim = people.index("Tim")
sheet(shaky([i for i in new if who[i] == tim], 8, 8) or [new[0]], "check_tim.png")
sheet(shaky([i for i in new if who[i] != tim], 12, 2), "check_others.png")
