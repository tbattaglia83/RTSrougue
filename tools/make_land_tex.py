"""Paints assets/world/paint.png, the tiling brushwork of the land (see shaders/land.gdshaderinc).

Channels: r = blades of grass, g = earth with pebbles, b = rock with ledges and cracks, a = dabs of a
broad brush (leaf litter, snow, ash). All grey: the shader gives them the colours of each land.
Run:  python tools/make_land_tex.py            (needs numpy, scipy and Pillow)
"""
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

N = 1024
rng = np.random.default_rng(11)


def noise(power, low=0, high=N):
    f = np.fft.fftfreq(N) * N
    r = np.hypot(*np.meshgrid(f, f))
    r[0, 0] = 1
    s = np.fft.fft2(rng.standard_normal((N, N))) / r ** power
    s[(r < low) | (r > high)] = 0
    o = np.fft.ifft2(s).real
    return o.ravel().argsort().argsort().reshape(N, N) / (N * N - 1)


def strokes(n, length, width, lean, seed_noise, lo=40, hi=235):
    """Many short strokes over each other, wrapped round the edges; later ones are lighter."""
    im = Image.new("L", (N, N), 90)
    d = ImageDraw.Draw(im)
    for i in range(n):
        x, y = rng.random(2) * N
        t = i / n
        v = seed_noise[int(y), int(x)]
        a = lean + rng.normal() * .5 + (v - .5) * 2.0
        L = length * rng.uniform(.6, 1.4)
        dx, dy = np.sin(a) * L, -np.cos(a) * L
        c = int(np.clip(lo + (hi - lo) * (.15 + .55 * t + .3 * (v - .5) + rng.normal() * .13), 0, 255))
        w = width * rng.uniform(.7, 1.3)
        nx, ny = np.cos(a) * w / 2, np.sin(a) * w / 2
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                if -60 < x + ox < N + 60 and -60 < y + oy < N + 60:
                    X, Y = x + ox, y + oy
                    d.polygon([(X - nx, Y - ny), (X + nx, Y + ny), (X + dx * .6 + nx * .8, Y + dy * .6 + ny * .8), (X + dx, Y + dy), (X + dx * .6 - nx * .8, Y + dy * .6 - ny * .8)], fill=c)
    return np.asarray(im, float) / 255


def cells(n):
    p = rng.random((n, 2)) * N
    q = np.concatenate([p + [i * N, j * N] for i in (-1, 0, 1) for j in (-1, 0, 1)])
    yy, xx = np.mgrid[0:N, 0:N]
    wx, wy = (noise(2, 3) - .5) * 30, (noise(2, 3) - .5) * 30
    d, k = cKDTree(q).query(np.stack([xx + wx, yy + wy], -1).reshape(-1, 2), k=2)
    return d[:, 0].reshape(N, N), (d[:, 1] - d[:, 0]).reshape(N, N), (k[:, 0] % n).reshape(N, N)


def spread(a, lo=.02, hi=.98):
    l, h = np.quantile(a, [lo, hi])
    return np.clip((a - l) / (h - l), 0, 1)


grass = spread(gaussian_filter(strokes(26000, 30, 5.5, .25, noise(1.8, 2)), .6, mode="wrap"))
# earth: soft lumps, and pebbles lit from the upper left
d, e, k = cells(2600)
size = rng.random(2600)[k]
peb = np.clip(1 - d / (3 + 9 * size ** 3), 0, 1) ** .6 * (rng.random(2600)[k] < .34)
sh = np.roll(peb, (4, 4), (0, 1))
soil = noise(1.7, 3) * .5 + noise(1.0, 20) * .28 + .12
earth = spread(np.where(peb > .05, .55 + .42 * peb * (.6 + .4 * rng.random(2600)[k]), soil * (1 - .55 * np.clip(sh * 1.6, 0, 1))), .005, .995)
# rock: cracks between big blocks, ledges, grain
d, e, k = cells(90)
yy = np.mgrid[0:N, 0:N][0] / N
led = (yy * 14 + (noise(2.0, 2) - .5) * 5) % 1
rock = .35 * noise(1.5, 3) + .2 * noise(.9, 20) + .3 * rng.random(90)[k] + .3 * led ** 2
rock = spread(rock * np.clip(.35 + e / 9, 0, 1), .01, .99)
dabs = spread(gaussian_filter(strokes(9000, 26, 17, 1.2, noise(1.8, 2)), .8, mode="wrap"))
img = np.stack([grass, earth, rock, dabs], -1)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "world", "paint.png")
Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(out, optimize=True)
g = Image.fromarray((np.concatenate([np.concatenate([grass, earth], 1), np.concatenate([rock, dabs], 1)]) * 255).astype(np.uint8))
import sys
if len(sys.argv) > 1:
    g.resize((1024, 1024)).save(sys.argv[1])
print(os.path.getsize(out) // 1024, "KB")
