"""Checks sounds without ears: a table of measurements, and sheets of waveforms with spectrograms to look at.
python tools/look_at_sfx.py <folder or .npz with samples> <out folder> [names...]     (.ogg must be decoded first, see sound_files.py)"""
import os
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import signal
from sfx_kit import SR, loudness


def measure(x):
    m = x if x.ndim == 1 else x.mean(axis=1)
    pk = np.abs(x).max()
    e = np.abs(signal.hilbert(m)) if len(m) < 400000 else np.abs(m)
    k = max(1, int(.002 * SR))
    e = np.convolve(e, np.ones(k) / k, "same")
    top = e.max()
    start = np.argmax(e > top * .1) / SR
    peak = np.argmax(e > top * .9) / SR
    f, P = signal.welch(m, SR, nperseg=min(2048, len(m)))
    c = (f * np.sqrt(P)).sum() / (np.sqrt(P).sum() + 1e-12)
    low = P[f < 120].sum() / (P.sum() + 1e-12)
    high = P[f > 5000].sum() / (P.sum() + 1e-12)
    quiet = np.convolve(m ** 2, np.ones(441) / 441, "same") < 10 ** (-7)
    return dict(sec=len(m) / SR, peak=20 * np.log10(pk + 1e-9), lufs=loudness(x), onset=start * 1000, attack=(peak - start) * 1000, centre=c, low=low * 100, high=high * 100,
        edge=20 * np.log10(max(np.abs(m[:8]).max(), np.abs(m[-8:]).max()) / (pk + 1e-9) + 1e-6), clipped=int((np.abs(x) >= .999).sum()), silent=quiet.mean() * 100)


PAL = np.array([[8, 8, 24], [60, 20, 90], [160, 40, 80], [240, 120, 40], [255, 240, 170]], float)


def picture(name, x, w=300, h=190):
    m = x if x.ndim == 1 else x.mean(axis=1)
    im = Image.new("RGB", (w, h), (20, 20, 26))
    d = ImageDraw.Draw(im)
    n = 1024
    hop = max(16, len(m) // w)
    f, t, S = signal.stft(np.pad(m, (0, n)), SR, nperseg=n, noverlap=max(0, n - hop) if hop < n else 0)
    S = 20 * np.log10(np.abs(S) + 1e-7)
    S = np.clip((S - S.max() + 72) / 72, 0, 1)
    H = 130
    rows = np.geomspace(60, 20000, H)[::-1]
    S = S[np.clip((rows / (SR / n)).astype(int), 0, S.shape[0] - 1)]
    S = S[:, np.linspace(0, S.shape[1] - 1, w - 4).astype(int)]
    i = S * 3.999
    lo = i.astype(int)
    rgb = PAL[lo] + (PAL[lo + 1] - PAL[lo]) * (i - lo)[..., None]
    im.paste(Image.fromarray(rgb.astype(np.uint8)), (2, 16))
    for k in range(w - 4):
        s = m[k * len(m) // (w - 4):max((k + 1) * len(m) // (w - 4), k * len(m) // (w - 4) + 1)]
        d.line((k + 2, 168 - s.max() * 20, k + 2, 168 - s.min() * 20), fill=(120, 200, 255))
    for hz in (200, 1000, 5000):
        y = 16 + np.argmin(np.abs(rows - hz))
        d.line((2, y, 8, y), fill=(255, 255, 255))
    d.text((4, 2), "%s  %.2fs" % (name, len(m) / SR), fill=(255, 255, 255))
    return im


if __name__ == "__main__":
    src, out = sys.argv[1:3]
    d = np.load(src)
    names = [k for k in d.files if not sys.argv[3:] or any(k.startswith(n) for n in sys.argv[3:])]
    os.makedirs(out, exist_ok=True)
    print("%-20s %6s %6s %6s %6s %6s %7s %5s %5s %6s %4s %4s" % ("name", "sec", "peak", "loud", "onset", "attack", "centre", "low%", "high%", "edge", "clip", "sil%"))
    for k in names:
        m = measure(d[k].astype(float))
        print("%-20s %6.2f %6.1f %6.1f %6.0f %6.0f %7.0f %5.0f %5.1f %6.0f %4d %4.0f" % (k, m["sec"], m["peak"], m["lufs"], m["onset"], m["attack"], m["centre"], m["low"], m["high"], m["edge"], m["clipped"], m["silent"]))
    per = 6 * 5
    for s in range(0, len(names), per):
        part = names[s:s + per]
        im = Image.new("RGB", (6 * 304, ((len(part) + 5) // 6) * 194))
        for i, k in enumerate(part):
            im.paste(picture(k, d[k].astype(float)), (i % 6 * 304, i // 6 * 194))
        im.save(os.path.join(out, "sheet_%02d.png" % (s // per)))
