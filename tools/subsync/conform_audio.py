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

target, source, out_wav = sys.argv[1:4]
report_path = sys.argv[4] if len(sys.argv) > 4 else None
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
xt, xs = decode(target, SR_LO, 1), decode(source, SR_LO, 1)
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

# merge consecutive windows that agree on the offset (+-3 ms) into pieces
pieces = []  # [t_start, t_end, offset]
for t, off, _ in win:
    if pieces and abs(pieces[-1][2] - off) < 0.003 and t - pieces[-1][1] <= HOP + 0.01:
        pieces[-1][1] = t + WIN
    else:
        pieces.append([t, t + WIN, off])
pieces = [p for p in pieces if p[1] - p[0] >= WIN + HOP]  # a lone window is too thin to trust
# overlapping pieces (a seam inside a window): split the overlap at its middle
for a, b in zip(pieces, pieces[1:]):
    if b[0] < a[1]:
        mid = (b[0] + a[1]) / 2
        a[1], b[0] = mid, mid

dur_t = len(xt) / SR_LO
covered = sum(p[1] - p[0] for p in pieces)
print(f"{len(pieces)} pieces cover {covered / 60:.1f} of {dur_t / 60:.1f} min "
      f"({100 * covered / dur_t:.0f}%) with the source audio", flush=True)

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
    j0 = int((t0 + off) * SR_HI)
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
