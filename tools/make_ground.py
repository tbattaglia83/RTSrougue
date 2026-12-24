"""Bakes assets/models/ground.png, the tiling detail texture for ground.gdshader.

Channels: r = soft clouds, g = distance to the nearest crack, b = fine grain, a = other clouds.
Run:  python tools/make_ground.py            (needs numpy and Pillow)
"""
import os

import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(7)


def noise(power, low=0, high=N):
    f = np.fft.fftfreq(N) * N
    r = np.hypot(*np.meshgrid(f, f))
    r[0, 0] = 1
    spec = np.fft.fft2(rng.standard_normal((N, N))) / r ** power
    spec[(r < low) | (r > high)] = 0
    out = np.fft.ifft2(spec).real
    rank = out.ravel().argsort().argsort().reshape(N, N) / (N * N - 1)    # even spread of 0..1
    return rank


def cracks(cells):
    pts = rng.random((cells, 2)) * N
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    xx += (noise(2.0, 3) - .5) * 26
    yy += (noise(2.0, 3) - .5) * 26
    a = np.full((N, N), 1e9)
    b = a.copy()
    for x, y in pts:
        dx = np.abs(xx - x) % N
        dy = np.abs(yy - y) % N
        d = np.hypot(np.minimum(dx, N - dx), np.minimum(dy, N - dy))
        b = np.where(d < a, a, np.minimum(b, d))
        a = np.minimum(a, d)
    return np.clip((b - a) / 45, 0, 1)


img = np.stack([noise(1.9), cracks(60), noise(.55, 12, 200) * .6 + noise(1.3, 6) * .4, noise(1.8)], -1)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models", "ground.png")
Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(out, optimize=True)
print("ground.png", os.path.getsize(out) // 1024, "KB")
