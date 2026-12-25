"""Sculpts a wall of rock from real blocks and bakes it into assets/world/rock_wall.png.

Run:  blender -b -P tools/make_rock_wall.py
The wall is 8 units wide and repeats sideways; from the foot (bottom) to the rim (top) it is used once.
Channels: r, g = normal (sideways, up), b = painted grey (cracks, worn edges, shade), a = what looks up:
there moss, snow or dust lies. rock_depth.png is the same wall very small: how far each part sticks out.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_world import Kit, rot, fbm, unit      # noqa: E402

W, H = 1024, 512
WIDE, TALL = 8.0, 4.0
m = Kit(77)
rg = m.rg
tones = []


def block(x, z, w, h, d, y):
    """One upright block, and its twin where the wall repeats."""
    st = rg.bit_generator.state
    k = m.k
    for off in (-WIDE, 0, WIDE):
        rg.bit_generator.state = st
        m.k = k
        m.rock((x + off, y, z), (w, d, h), sub=5, cuts=15, R=rot(rg.uniform(-5, 5), rg.uniform(-5, 5), rg.uniform(-14, 14)), rough=.05, lay=.02, slab=False)
        tones.append((len(m.F[-1]), st["state"]["state"] % 997 / 997))


x = 0.0
while x < WIDE - .4:           # tall columns
    w = rg.uniform(.55, 1.0)
    block(x + w * .8, rg.uniform(1.3, 2.3), w, rg.uniform(1.7, 2.6), .75, rg.uniform(-.1, .35))
    x += w * 1.25
for i in range(15):            # shorter ones in front: ledges
    block((i + rg.uniform(.1, .9)) * WIDE / 15, rg.uniform(.1, 1.5), rg.uniform(.4, .75), rg.uniform(.5, 1.0), .6, rg.uniform(-.45, -.05))
for i in range(9):             # brow stones under the rim
    block((i + rg.uniform(.1, .9)) * WIDE / 9, rg.uniform(3.2, 3.7), rg.uniform(.5, .9), rg.uniform(.35, .6), .6, rg.uniform(-.35, .0))
for i in range(26):            # rubble at the foot
    s = rg.uniform(.14, .34)
    block(rg.uniform(0, WIDE), s * .5, s * 1.2, s, s, rg.uniform(-.85, -.55))
P, F, C, N, U, ao = m.arrays()
tone = np.concatenate([np.full(n, t) for n, t in tones])
tree = BVHTree.FromPolygons(P.tolist(), F.tolist())
depth = np.full((H, W), 1.0)
part = np.zeros((H, W))
ahead = Vector((0, 1, 0))
for j in range(H):
    z = (H - .5 - j) / H * TALL
    for i in range(W):
        h = tree.ray_cast(Vector(((i + .5) / W * WIDE, -4, z)), ahead, 6)
        if h[0] is not None:
            depth[j, i] = min(h[0].y, 1.0)
            part[j, i] = tone[h[2]]
out = -depth                   # larger = nearer to the viewer


def blur(a, r):
    """Soft copy; wraps sideways, holds the edge up and down."""
    k = np.exp(-.5 * (np.arange(-3 * r, 3 * r + 1) / r) ** 2)
    k /= k.sum()
    n = len(k) // 2
    b = np.pad(a, ((0, 0), (n, n)), mode="wrap")
    b = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), 1, b)
    b = np.pad(b, ((n, n), (0, 0)), mode="edge")
    return np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), 0, b)


# grain on a cylinder, so that it repeats
a = (np.arange(W) + .5) / W * 2 * math.pi
zz = (H - np.arange(H)) / H * TALL
ring = np.stack([np.broadcast_to(np.cos(a) * 1.27, (H, W)), np.broadcast_to(np.sin(a) * 1.27, (H, W)), np.broadcast_to(zz[:, None] * .8, (H, W))], -1)
grain = fbm(ring.reshape(-1, 3), 3.0, 5, 4).reshape(H, W)
relief = blur(out, 1) + grain * .06
px = WIDE / W
gx = (np.roll(relief, -1, 1) - np.roll(relief, 1, 1)) / (2 * px)
gy = -np.gradient(relief, px, axis=0)
n = unit(np.stack([-gx * .8, -gy * .8, np.ones((H, W))], -1))
near, mid, far = (relief - blur(relief, r) for r in (3, 10, 34))
shade = np.clip(1 + 2.6 * np.minimum(near, 0) + 1.7 * np.minimum(mid, 0) + .9 * np.minimum(far, 0), .12, 1)
worn = np.clip(near * 4, 0, .55) * .4 + np.clip(mid * 1.6, 0, 1) * .22
grey = (.5 + .2 * (part - .5) + .2 * grain + worn + .1 * n[..., 1]) * shade
v = (H - .5 - np.arange(H)) / H
grey *= (.5 + .5 * np.clip(v / .3, 0, 1) ** .8)[:, None]          # shade at the foot
grey += (.16 * np.clip((v - .78) / .2, 0, 1))[:, None] * shade     # pale, worn top
up = np.clip((blur(n[..., 1], 2) - .22) * 2.2, 0, 1) * np.clip(shade * 1.3 - .2, 0, 1)
img = np.stack([n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, np.clip(grey, 0, 1), np.clip(up, .004, 1)], -1)


def write(name, a):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=True, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(a[::-1].astype(np.float32).ravel())
    im.filepath_raw = os.path.join(HERE, "..", "assets", "world", name + ".png")
    im.file_format = "PNG"
    im.save()


write("rock_wall", img)
small = blur(out, 14)[8::16, 8::16]
small = (small - small.min()) / np.ptp(small)
write("rock_depth", np.stack([small, small, small, np.ones_like(small)], -1))
print("BAKED", len(F), "tris", flush=True)
