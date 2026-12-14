"""Rebuild an episode's audio from another cut of the same show.

MythBusters S2009E12/E14/E15 (FilmRise / Amazon) have a muffled near-mono mix;
the 2009 Discovery broadcast has the real one, but it's a different edit
(FilmRise's runs ~7 min longer, with extra footage and moved act breaks). This
places the broadcast audio wherever the two cuts share material, at
sample-accurate positions on the FilmRise timeline, and keeps the FilmRise
audio for anything only FilmRise has.

  1. both audios -> 8 kHz mono; a 50 Hz band-energy fingerprint of each;
  2. every 5 s window of the target (FilmRise) is located in the source
     (broadcast) by FFT cross-correlation of the fingerprints;
  3. each hit is refined on the 8 kHz waveform (+-60 ms), confident hits with
     the same offset are merged into pieces;
  4. the 48 kHz stereo output = source audio shifted per piece, target audio
     in the gaps, 40 ms crossfades at every seam, source level matched to the
     target's overall loudness.

Usage: conform_audio.py <target media> <source media> <out.wav> [report.json]
(ffmpeg on PATH; media can be files or URLs.)
"""
import json
import subprocess
import sys

import numpy as np
from scipy.signal import butter, sosfiltfilt, fftconvolve

args = [a for a in sys.argv[1:] if not a.startswith("--")]
target, source, out_wav = args[:3]
report_path = args[3] if len(args) > 3 else None
# --source-delay=S: play the source pieces S seconds later. E12's broadcast
# voices landed ~0.15 s early against the picture although the whole mix lined
# up with FilmRise's to <14 ms (FilmRise re-laid its dialogue later vs the
# music); Matt judged +0.15 s right on the TV. The FilmRise filler keeps its own sync.
SOURCE_DELAY = next((float(a.split("=", 1)[1]) for a in sys.argv if a.startswith("--source-delay=")), 0.0)
SR_LO, SR_HI, FPS = 8000, 48000, 50
WIN, HOP = 5.0, 2.5          # seconds: fingerprint windows on the target
MIN_SCORE = 0.55             # fingerprint correlation needed to trust a window
FADE = 0.040                 # seam crossfade, seconds


def decode(media, sr, ch):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", media, "-map", "0:a:0", "-vn",
                          "-ac", str(ch), "-ar", str(sr), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, dtype=np.float32)
    return x.reshape(-1, ch) if ch > 1 else x


def fingerprint(x):
    """Log band energies at 50 Hz in 4 bands, each band z-scored -> (frames, 4)."""
    bands = [(100, 300), (300, 800), (800, 2000), (2000, 3800)]
    hop = SR_LO // FPS
    n = len(x) // hop
    feats = []
    for lo, hi in bands:
        y = sosfiltfilt(butter(4, [lo, hi], btype="band", fs=SR_LO, output="sos"), x)
        e = np.log1p(1e4 * (y[: n * hop].reshape(n, hop) ** 2).mean(axis=1))
        d = np.diff(e, prepend=e[0])          # onsets: robust to the two mixes' EQ differences
        feats.append((d - d.mean()) / (d.std() + 1e-9))
    return np.stack(feats, axis=1)


def locate(fp_t, fp_s):
    """For each target window: (target_start_frame, best source_start_frame, score)."""
    w, h = int(WIN * FPS), int(HOP * FPS)
    # sliding energy of every source window (same for every target window)
    energy = np.convolve((fp_s ** 2).sum(axis=1), np.ones(w), mode="valid")
    hits = []
    for t0 in range(0, len(fp_t) - w, h):
        seg = fp_t[t0:t0 + w]
        if np.abs(seg).sum() < 1e-6:
            continue
        corr = np.zeros(len(fp_s) - w + 1)
        for b in range(seg.shape[1]):
            corr += fftconvolve(fp_s[:, b], seg[::-1, b], mode="valid")
        score = corr / (np.sqrt(energy * (seg ** 2).sum()) + 1e-9)
        k = int(np.argmax(score))
        hits.append((t0, k, float(score[k])))
    return hits


def refine(xt, xs, t_samp, s_samp, span=int(0.06 * SR_LO)):
    """Sample-level offset (source - target, in 8 kHz samples) around a coarse hit."""
    n = int(WIN * SR_LO)
    a = xt[t_samp:t_samp + n]
    lo = max(0, s_samp - span)
    b = xs[lo:s_samp + n + span]
    if len(a) < n or len(b) < n:
        return s_samp - t_samp, 0.0
    c = fftconvolve(b, a[::-1], mode="valid")
    k = int(np.argmax(c))
    norm = np.sqrt((a ** 2).sum() * (b[k:k + n] ** 2).sum()) + 1e-9
    return lo + k - t_samp, float(c[k] / norm)


print("decoding...", flush=True)
cache = out_wav + ".lo.npz"  # the 8 kHz decodes take minutes off the busy pool; reuse them
try:
    z = np.load(cache)
    xt, xs = z["xt"], z["xs"]
except (OSError, KeyError):
    xt, xs = decode(target, SR_LO, 1), decode(source, SR_LO, 1)
    np.savez(cache, xt=xt, xs=xs)
print(f"target {len(xt) / SR_LO / 60:.1f} min, source {len(xs) / SR_LO / 60:.1f} min", flush=True)
fp_t, fp_s = fingerprint(xt), fingerprint(xs)
hits = locate(fp_t, fp_s)

# refine confident hits; keep (target_start_s, offset_s, wave_score)
win = []
for t0, s0, score in hits:
    if score < MIN_SCORE:
        continue
    off, wscore = refine(xt, xs, t0 * SR_LO // FPS, s0 * SR_LO // FPS)
    if wscore >= 0.35:
        win.append((t0 / FPS, off / SR_LO, wscore))

# Runs of confident windows that agree on the offset (+-10 ms). E12's first try
# kept only windows that passed both tests on their own: 16% coverage in 46
# choppy pieces, though the offsets plainly came in long runs (+4.75 s for the
# first 7 min, -58.0 s around 13-17 min...) — the two mixes are just different
# enough that many true windows score low.
runs = []  # [t_first, t_end, offset, n_windows]
for t, off, _ in win:
    if runs and abs(runs[-1][2] - off) < 0.010:
        runs[-1][1] = t + WIN
        runs[-1][3] += 1
    else:
        runs.append([t, t + WIN, off, 1])


def shared(i):
    return any(abs(runs[j][2] - runs[i][2]) < 0.010 for j in (i - 1, i + 1) if 0 <= j < len(runs))


# a lone window no neighbour agrees with is a false match (E12 had one at -2130 s)
runs = [r for i, r in enumerate(runs) if r[3] >= 2 or shared(i)]
regions = []  # [t_start, t_end, offset]: neighbours sharing an offset = the same footage
for r in runs:
    if regions and abs(regions[-1][2] - r[2]) < 0.010:
        regions[-1][1] = r[1]
    else:
        regions.append(list(r[:3]))

# Second search inside every gap of 8 s+ between regions, at a lower bar but
# only against the stretch of the source that lies between the neighbours'
# source positions (the order of the shared material doesn't change), so it
# can't land in another scene.
dur_t = len(xt) / SR_LO
w5 = int(WIN * FPS)
extra = []
bounds = [[0.0, 0.0, regions[0][2] if regions else 0.0]] + regions + \
         [[dur_t, dur_t, regions[-1][2] if regions else 0.0]]
for a, b in zip(bounds, bounds[1:]):
    g0, g1 = a[1], b[0]
    if g1 - g0 < 8:
        continue
    s_lo, s_hi = max(0.0, g0 + a[2] - 2), min(len(xs) / SR_LO, g1 + b[2] + 2)
    if s_hi - s_lo < WIN:
        continue
    seg_s = fp_s[int(s_lo * FPS):int(s_hi * FPS)]
    found = []
    for t in np.arange(g0, g1 - WIN, HOP):
        k0 = int(t * FPS)
        seg = fp_t[k0:k0 + w5]
        if len(seg) < w5 or len(seg_s) < w5:
            continue
        corr = sum(fftconvolve(seg_s[:, c], seg[::-1, c], mode="valid") for c in range(seg.shape[1]))
        energy = np.convolve((seg_s ** 2).sum(axis=1), np.ones(w5), mode="valid")
        score = corr / (np.sqrt(energy * (seg ** 2).sum()) + 1e-9)
        k = int(np.argmax(score))
        if score[k] >= 0.42:
            found.append((t, s_lo + k / FPS - t))
    # keep offsets that at least two windows agree on
    for t, off in found:
        if sum(abs(off - o) < 0.03 for _, o in found) >= 2:
            extra.append([t, t + WIN, off])
for e in extra:  # refine each to the sample like the first pass
    off, _ = refine(xt, xs, int(e[0] * SR_LO), int((e[0] + e[2]) * SR_LO))
    e[2] = off / SR_LO
merged = []
for r in sorted(regions + extra):
    if merged and abs(merged[-1][2] - r[2]) < 0.010 and r[0] <= merged[-1][1] + 8:
        merged[-1][1] = max(merged[-1][1], r[1])
    else:
        merged.append(list(r))
print(f"gap search: {len(extra)} more windows; {len(regions)} -> {len(merged)} regions", flush=True)
regions = merged

# Grow every region outward in 0.5 s steps while the two audios still match at
# its offset (3 s fingerprint windows; one weak step is ridden through, quiet
# patches dip), up to where its neighbours started.
G, STEP, GROW = int(3 * FPS), 0.5, 0.30


def fmatch(t, off):
    a0, b0 = int(t * FPS), int((t + off) * FPS)
    if a0 < 0 or b0 < 0 or a0 + G > len(fp_t) or b0 + G > len(fp_s):
        return -1.0
    a, b = fp_t[a0:a0 + G].ravel(), fp_s[b0:b0 + G].ravel()
    return float(a @ b / (np.linalg.norm(a) * np.linalg.norm(b) + 1e-9))


def ok(t, off):  # this step matches, or it's one weak step before a good one
    return fmatch(t, off) >= GROW or fmatch(t + (STEP if t > 0 else -STEP), off) >= GROW + 0.05


grown = []
for i, (t0, t1, off) in enumerate(regions):
    lo = regions[i - 1][1] if i else 0.0
    hi = regions[i + 1][0] if i + 1 < len(regions) else dur_t
    while t0 - STEP >= lo and (fmatch(t0 - STEP, off) >= GROW or
                               (t0 - 2 * STEP >= lo and fmatch(t0 - 2 * STEP, off) >= GROW + 0.05)):
        t0 -= STEP
    while t1 + STEP <= hi and (fmatch(t1 + STEP - G / FPS, off) >= GROW or
                               (t1 + 2 * STEP <= hi and fmatch(t1 + 2 * STEP - G / FPS, off) >= GROW + 0.05)):
        t1 += STEP
    grown.append([t0, t1, off])
pieces = grown
# where two grown regions meet or overlap, cut at the middle of the overlap
for a, b in zip(pieces, pieces[1:]):
    if b[0] < a[1]:
        mid = (b[0] + a[1]) / 2
        a[1], b[0] = mid, mid

covered = sum(p[1] - p[0] for p in pieces)
print(f"{len(pieces)} pieces cover {covered / 60:.1f} of {dur_t / 60:.1f} min "
      f"({100 * covered / dur_t:.0f}%) with the source audio", flush=True)
# Safety check: walk every piece in 3 s steps; a stretch where the audios stop
# agreeing would be the source playing over the wrong picture.
weak, wrong = [], []
for t0, t1, off in pieces:
    for t in np.arange(t0, t1 - 3, 3.0):
        if fmatch(t, off) < 0.15 and fmatch(t + 1.5, off) < 0.15:
            weak.append(round(float(t), 1))
            # second opinion from the waveform: does it agree on this offset?
            woff, wscore = refine(xt, xs, int(t * SR_LO), int((t + off) * SR_LO))
            if wscore >= 0.3 and abs(woff / SR_LO - off) > 0.005:
                wrong.append((round(float(t), 1), round(woff / SR_LO - off, 3), round(wscore, 2)))
print(f"safety check: {len(weak)} weak 3 s stretches (quiet or music-only), "
      f"{len(wrong)} where the waveform disagrees" + (f": {wrong[:10]}" if wrong else ""), flush=True)
if "--plan-only" in sys.argv:
    sys.exit(0)

# assemble at 48 kHz stereo
print("building 48 kHz track...", flush=True)
yt, ys = decode(target, SR_HI, 2), decode(source, SR_HI, 2)
# match the source's loudness to the target's over the shared pieces
rt, rs = [], []
for t0, t1, off in pieces:
    a = yt[int(t0 * SR_HI):int(t1 * SR_HI)]
    b = ys[max(0, int((t0 + off) * SR_HI)):max(0, int((t1 + off) * SR_HI))]
    if len(a) and len(b):
        rt.append((a ** 2).mean()); rs.append((b ** 2).mean())
gain = float(np.sqrt(np.mean(rt) / max(np.mean(rs), 1e-12))) if rs else 1.0
out = yt.copy()
f = int(FADE * SR_HI)
for t0, t1, off in pieces:
    i0, i1 = int(t0 * SR_HI), min(int(t1 * SR_HI), len(out))
    j0 = int((t0 + off - SOURCE_DELAY) * SR_HI)
    if j0 < 0:
        i0, j0 = i0 - j0, 0
    i1 = min(i1, i0 + len(ys) - j0)
    if i1 - i0 <= 2 * f:
        continue
    src = ys[j0:j0 + (i1 - i0)] * gain
    w = np.ones(i1 - i0, dtype=np.float32)          # 1 = source, 0 = target
    w[:f] = np.linspace(0, 1, f)                     # fade in at the seam
    w[-f:] = np.linspace(1, 0, f)                    # fade out at the seam
    out[i0:i1] = w[:, None] * src + (1 - w[:, None]) * yt[i0:i1]
out = np.clip(out, -1, 1)

subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR_HI), "-ac", "2",
                "-i", "-", "-c:a", "pcm_s16le", out_wav], input=out.astype(np.float32).tobytes(), check=True)
report = {"target_min": dur_t / 60, "covered_min": covered / 60, "gain_db": 20 * np.log10(gain),
          "pieces": [{"from": round(a, 2), "to": round(b, 2), "offset": round(o, 4)} for a, b, o in pieces]}
if report_path:
    json.dump(report, open(report_path, "w"), indent=1)
print(f"wrote {out_wav} (source gain {report['gain_db']:+.1f} dB)")
