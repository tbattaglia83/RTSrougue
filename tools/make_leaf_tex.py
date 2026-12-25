"""Paints assets/world/leaves.png: left a clump of small leaves, right a branch of a fir.

Grey in rgb (the trees bring the colour), alpha cuts the shape out.
Run:  python tools/make_leaf_tex.py            (needs numpy and Pillow)
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024           # painted twice as large
rng = np.random.default_rng(5)
im = Image.new("RGBA", (S * 2, S), (90, 90, 90, 0))
d = ImageDraw.Draw(im)


def leaf(x, y, a, L, w, c, vein=True):
    f, s = np.array([np.cos(a), np.sin(a)]), np.array([-np.sin(a), np.cos(a)])
    t = np.linspace(0, 1, 9)
    k = np.sin(t ** .8 * np.pi) * w / 2
    o = np.array([x, y])
    up = [tuple(o + f * L * q + s * r) for q, r in zip(t, k)]
    lo = [tuple(o + f * L * q - s * r) for q, r in zip(t, k)]
    g = lambda v: (int(np.clip(v, 0, 255)),) * 3 + (255,)
    d.polygon(up + lo[::-1], fill=g(c))
    d.polygon(up + [tuple(o + f * L * q) for q in t[::-1]], fill=g(c * 1.13))
    if vein:
        d.line([tuple(o), tuple(o + f * L * .9)], fill=g(c * .85), width=2)


n = 300
for i in range(n):             # from the rim to the middle, dark to light, larger lumps lit from the top
    t = i / n
    r = (1 - t) ** .6 * S * .41 * rng.uniform(.55, 1.08)
    a = rng.uniform(0, 6.283)
    x, y = S / 2 + np.cos(a) * r, S / 2 + np.sin(a) * r
    out = a + rng.normal() * .7
    leaf(x - np.cos(out) * 40, y - np.sin(out) * 40, out, rng.uniform(72, 112), rng.uniform(32, 48), 95 + 105 * t + rng.normal() * 16 + 22 * (S / 2 - y) / S)
# fir: a twig from the left edge to the right, with needles
twigs = [((S + 20, S / 2), 0.0, S * .93, 1.0)]
for i in range(8):
    x = S + 60 + i * 105
    L = (S * .5) * (1 - i / 9.5)
    for s in (-1, 1):
        twigs.append(((x, S / 2), s * rng.uniform(.75, .95), L, .8))
for (o, a, L, k) in twigs[::-1]:
    m = int(L / 9)
    for j in range(m):
        t = j / m
        p = np.array(o) + np.array([np.cos(a), np.sin(a)]) * L * t
        for s in (-1, 1):
            b = a + s * rng.uniform(.55, .85)
            q = p + np.array([np.cos(b), np.sin(b)]) * 74 * k * (1 - .45 * t)
            c = int(np.clip(95 + 95 * t + rng.normal() * 18 + 25 * k, 0, 255))
            if S + 4 < q[0] < 2 * S - 4 and 4 < q[1] < S - 4:
                d.line([tuple(p), tuple(q)], fill=(c, c, c, 255), width=11)
    e = np.array(o) + np.array([np.cos(a), np.sin(a)]) * L
    d.line([tuple(o), tuple(e)], fill=(74, 74, 74, 255), width=9)
im = im.resize((S, S // 2), Image.LANCZOS)
A = np.asarray(im).copy()
solid = np.asarray(im.filter(ImageFilter.GaussianBlur(6))).astype(float)      # no dark seam round the leaves
w = A[..., 3:] / 255
rgb = np.where(w > .5, A[..., :3], np.clip(solid[..., :3] * 1.1, 80, 200))
A[..., :3] = rgb
A[0:3, 0:3] = 255              # the corner is solid: trunks and cores read it
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "world", "leaves.png")
Image.fromarray(A, "RGBA").save(out, optimize=True)
print(os.path.getsize(out) // 1024, "KB")
