"""Builds the models of the land (rocks, trees, ruins, landmarks, the gold mine) as .glb files.

Run:  blender -b -P tools/make_world.py                       (everything)
      blender -b -P tools/make_world.py -- tree_a gold_mine   (only these)
      blender -b -P tools/make_world.py -- sheet=C:/x.png tree_a ...   (also renders a contact sheet)

Everything is made of numpy arrays: position, colour and normal per point. Colours are sRGB
vertex colours with shade painted in; alpha 0 marks a glowing face. UV.x says how far the wind
moves a point, UV.y is a random number per leaf. The front of a model is -Y here, +Z in Godot:
it faces the camera.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models")


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def rot(rx=0, ry=0, rz=0):
    a, b, c = (math.radians(x) for x in (rx, ry, rz))
    X = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    Y = np.array([[math.cos(b), 0, math.sin(b)], [0, 1, 0], [-math.sin(b), 0, math.cos(b)]])
    Z = np.array([[math.cos(c), -math.sin(c), 0], [math.sin(c), math.cos(c), 0], [0, 0, 1]])
    return Z @ Y @ X


# ------------------------------------------------------------------ noise
def _hash(i):
    i = i.astype(np.int64)
    n = (i[..., 0] * 73856093 ^ i[..., 1] * 19349663 ^ i[..., 2] * 83492791) & 0x7fffffff
    n = (n ^ (n >> 13)) * 1274126177 & 0x7fffffff
    return ((n ^ (n >> 16)) & 0xffff) / 65535.0


def noise(p, f=1.0, seed=0):
    p = np.asarray(p, float) * f + seed * 17.31 + 1000
    i = np.floor(p)
    t = p - i
    t = t * t * (3 - 2 * t)
    r = 0
    for x in (0, 1):
        for y in (0, 1):
            for z in (0, 1):
                w = (t[..., 0] if x else 1 - t[..., 0]) * (t[..., 1] if y else 1 - t[..., 1]) * (t[..., 2] if z else 1 - t[..., 2])
                r = r + w * _hash(i + np.array([x, y, z]))
    return r * 2 - 1


def fbm(p, f=1.0, o=4, seed=0):
    return sum(noise(p, f * 2 ** k, seed + k) * .5 ** k for k in range(o)) / 1.6


# ------------------------------------------------------------------ mesh
class Mesh:
    def __init__(self):
        self.P, self.F, self.C, self.N, self.U, self.ao = [], [], [], [], [], []
        self.n = 0

    def add(self, P, F, C, N=None, U=None, ao=True, smooth=True):
        """F: list of index arrays (triangles or quads). Without smooth every face gets its own points."""
        P = np.asarray(P, float)
        C = np.asarray(C, float)
        if C.ndim == 1:
            C = np.repeat(C[None], len(P), 0)
        if C.shape[1] == 3:
            C = np.c_[C, np.ones(len(C))]
        F = np.asarray(F, int)
        if not smooth:
            k = F.shape[1]
            P, C = P[F].reshape(-1, 3), C[F].reshape(-1, 4)
            U = None if U is None else np.asarray(U)[F].reshape(-1, np.shape(U)[1])
            F = np.arange(len(P)).reshape(-1, k)
        if N is None:
            N = normals(P, F)
        if U is None:
            U = np.zeros((len(P), 2))
        U = np.asarray(U, float)
        if U.shape[1] == 2:            # no leaf texture
            U = np.c_[U, np.zeros((len(U), 2))]
        if F.shape[1] == 4:
            F = np.r_[F[:, [0, 1, 2]], F[:, [0, 2, 3]]]
        self.P.append(P); self.C.append(C); self.N.append(N); self.U.append(np.asarray(U, float))
        self.F.append(F + self.n); self.ao.append(np.full(len(P), bool(ao)))
        self.n += len(P)
        return self

    def join(self, m, at=(0, 0, 0), R=None, s=1.0):
        R = np.eye(3) if R is None else R
        s = np.ones(3) * s
        off = self.n
        for P, F, C, N, U, a in zip(m.P, m.F, m.C, m.N, m.U, m.ao):
            self.P.append((P * s) @ R.T + np.asarray(at, float)); self.C.append(C.copy()); self.U.append(U.copy())
            self.N.append(unit(N / s) @ R.T); self.F.append(F + off); self.ao.append(a.copy())
        self.n += m.n
        return self

    def arrays(self):
        return [np.concatenate(x) for x in (self.P, self.F, self.C, self.N, self.U, self.ao)]


def normals(P, F):
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    n = np.cross(b - a, c - a)
    if F.shape[1] == 4:
        n = n + np.cross(c - a, P[F[:, 3]] - a)
    N = np.zeros_like(P)
    for k in range(F.shape[1]):
        np.add.at(N, F[:, k], n)
    return unit(N)


def edges_light(P, F, N, amount=.35, scale=1.0):
    """Painted look: edges that stick out get lighter, dents darker."""
    acc, cnt = np.zeros_like(P), np.zeros(len(P))
    k = F.shape[1]
    for i in range(k):
        a, b = F[:, i], F[:, (i + 1) % k]
        np.add.at(acc, a, P[b]); np.add.at(cnt, a, 1)
        np.add.at(acc, b, P[a]); np.add.at(cnt, b, 1)
    d = ((acc / np.maximum(cnt, 1)[:, None] - P) * N).sum(1)
    d = -d / (np.abs(d).std() * 2.2 + 1e-6) * scale
    return 1 + amount * np.clip(d, -1, 1.2)


_ico = {}


def ico(sub):
    if sub not in _ico:
        import bmesh
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
        bm.verts.index_update()
        _ico[sub] = (np.array([v.co[:] for v in bm.verts]), np.array([[v.index for v in f.verts] for f in bm.faces]))
        bm.free()
    return _ico[sub]


_cube = {}


def cube(k):
    """A cube of k x k squares a side, points shared; -1..1."""
    if k not in _cube:
        idx, P, F = {}, [], []

        def pt(p):
            key = tuple(np.round(p, 5))
            if key not in idx:
                idx[key] = len(P)
                P.append(p)
            return idx[key]
        for ax in range(3):
            for s in (-1, 1):
                for i in range(k):
                    for j in range(k):
                        q = []
                        for a, b in ((0, 0), (1, 0), (1, 1), (0, 1)):
                            p = [0, 0, 0]
                            p[ax] = s
                            p[(ax + 1) % 3] = -1 + 2 * (i + a) / k
                            p[(ax + 2) % 3] = -1 + 2 * (j + b) / k
                            q.append(pt(p))
                        F.append(q if s > 0 else q[::-1])
        _cube[k] = (np.array(P, float), np.array(F))
    return _cube[k]


class Kit(Mesh):
    """Shapes. rg is this model's own random generator."""

    def __init__(self, seed=1):
        super().__init__()
        self.rg = np.random.default_rng(seed)
        self.k = 0

    def rock(self, c, s, col="#77726a", sub=4, cuts=16, R=None, rough=.07, lay=0.0, tone=.12, slab=False):
        """Boulder: a ball with flats cut off it, then roughened. slab: starts from a squared block instead."""
        P, F = ico(sub)
        P = P.copy()
        if slab:
            P, F = cube(9)
            P = P * .72 + unit(P) * .34
        self.k += 1
        for i in range(cuts):
            n = unit(self.rg.normal(size=3))
            d = self.rg.uniform(.78, 1.12) if slab else self.rg.uniform(.55, .86)
            P -= np.maximum(P @ n - d, 0)[:, None] * n * .94
        s = np.ones(3) * s
        P *= s
        q = P + self.k * 7.7
        n0 = normals(P, F)
        big = float(np.mean(s))
        P += n0 * (fbm(q, 1.3 / big, 3, 3) * rough * big)[:, None]
        if lay:
            P[:, :2] *= 1 + lay * np.sin(P[:, 2:3] / big * 9 + noise(q, .8 / big)[:, None] * 2)
        if R is not None:
            P = P @ R.T
        N = normals(P, F)
        col = rgb(col) if isinstance(col, str) else col
        v = 1 + tone * fbm(q, .9 / big, 3, 9) + self.rg.uniform(-.06, .06)
        C = col[None] * (v * edges_light(P, F, N, .3))[:, None]
        self.add(P + np.asarray(c, float), F, np.clip(C, 0, 1), N)
        return self

    def block(self, c, s, col, R=None, k=2, round_=.25, jit=.06, tone=.1, edge=.22, glow=False, U=None):
        """A hewn block, stone or beam with soft edges. s = full size."""
        P, F = cube(k)
        self.k += 1
        s = np.asarray(s, float)
        ball = unit(P) * 1.15
        P = P * (1 - round_) + ball * round_
        P = P + noise(P * 1.3 + self.k * 3.1, 1.0)[:, None] * P * jit + self.rg.normal(size=P.shape) * jit * .25
        P = P * s / 2
        N = normals(P, F)
        col = rgb(col) if isinstance(col, str) else col
        C = col[None] * ((1 + self.rg.uniform(-tone, tone)) * (1 + .06 * noise(P + self.k * 5, 6)) * edges_light(P, F, N, edge))[:, None]
        C = np.c_[np.clip(C, 0, 1), np.full(len(P), 0.0 if glow else 1.0)]
        if R is not None:
            P, N = P @ R.T, N @ R.T
        self.add(P + np.asarray(c, float), F, C, N, ao=not glow, U=None if U is None else np.repeat([U], len(P), 0))
        return self

    def beam(self, a, b, w, col="#6b4a2e", d=None, k=2, tone=.14, jit=.05, segs=None, bend=0.0):
        """A squared timber from a to b, with grain and darker ends."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        L = np.linalg.norm(b - a)
        z = (b - a) / L
        x = unit(np.cross(z, [0, 0, 1] if abs(z[2]) < .9 else [0, 1, 0]))
        y = np.cross(z, x)
        d = d or w
        n = segs or max(2, int(L / .7) + 1)
        ring = np.array([(-1, -.72), (-.72, -1), (.72, -1), (1, -.72), (1, .72), (.72, 1), (-.72, 1), (-1, .72)]) * .5
        self.k += 1
        P, C = [], []
        col = rgb(col) if isinstance(col, str) else col
        base = 1 + self.rg.uniform(-tone, tone)
        for i in range(n + 1):
            t = i / n
            o = a + (b - a) * t + x * math.sin(t * math.pi) * bend * L + (x * self.rg.normal() + y * self.rg.normal()) * w * jit
            sw = 1 + self.rg.normal() * jit
            P.append(o + ring[:, :1] * w * sw * x + ring[:, 1:] * d * sw * y)
            g = base * (1 + self.rg.normal(size=8) * .07) * (.82 if i in (0, n) else 1)
            g[[0, 1, 2, 3, 4, 5, 6, 7]] *= 1.06
            C.append(col[None] * g[:, None])
        P, C = np.concatenate(P), np.clip(np.concatenate(C), 0, 1)
        i, j = np.meshgrid(np.arange(n), np.arange(8), indexing="ij")
        i, j = i.ravel(), j.ravel()
        F = np.stack([i * 8 + j, i * 8 + (j + 1) % 8, (i + 1) * 8 + (j + 1) % 8, (i + 1) * 8 + j], 1)
        self.add(P, F, C, smooth=False)
        for e, flip in ((0, True), (n, False)):
            q = np.arange(8) + e * 8
            m = len(P[q])
            cap = np.r_[P[q], [P[q].mean(0)]]
            f = np.array([[8, u, (u + 1) % 8] for u in range(m)])
            self.add(cap, f[:, ::-1] if flip else f, np.clip(np.r_[C[q] * 1.15, [C[q].mean(0) * 1.3]], 0, 1), smooth=False)
        return self

    def tube(self, pts, rad, col, sides=7, sway=0.0, twist=0.0, tone=.12, cap=True, flat=False):
        """A round thing along a line: trunk, branch, rope, bone."""
        pts = np.asarray(pts, float)
        n = len(pts)
        rad = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(np.atleast_1d(rad))), np.atleast_1d(rad))
        T = unit(np.gradient(pts, axis=0))
        x = unit(np.cross(T[0], [.3, .9, .1]))
        P, C, U = [], [], []
        col = rgb(col) if isinstance(col, str) else np.asarray(col)
        self.k += 1
        for i in range(n):
            x = unit(x - T[i] * (x @ T[i]))
            y = np.cross(T[i], x)
            a = np.arange(sides) / sides * 2 * math.pi + twist * i
            rr = rad[i] * (1 + .16 * noise(np.c_[np.cos(a), np.sin(a), np.full(sides, i * .4)] + self.k * 3, 1.6))
            P.append(pts[i] + (np.cos(a) * rr)[:, None] * x + (np.sin(a) * rr)[:, None] * y)
            C.append(np.repeat(col[None], sides, 0) * (1 + tone * noise(np.c_[np.cos(a) * 2, np.sin(a) * 2, np.full(sides, i * .3)] + self.k, 1.7))[:, None])
            U.append(np.repeat([[sway * (i / max(n - 1, 1)) ** 1.5, 0]], sides, 0))
        P, C, U = np.concatenate(P), np.clip(np.concatenate(C), 0, 1), np.concatenate(U)
        i, j = np.meshgrid(np.arange(n - 1), np.arange(sides), indexing="ij")
        i, j = i.ravel(), j.ravel()
        F = np.stack([i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j], 1)
        self.add(P, F, C, U=U, smooth=not flat)
        if cap:
            for e, flip in ((0, True), (n - 1, False)):
                q = np.arange(sides) + e * sides
                f = np.array([[sides, u, (u + 1) % sides] for u in range(sides)])
                self.add(np.r_[P[q], [pts[e]]], f[:, ::-1] if flip else f, np.r_[C[q], [np.clip(col * 1.25, 0, 1)]], U=np.r_[U[q], [U[q][0]]], smooth=False)
        return self

    def lathe(self, prof, c=(0, 0, 0), col="#888888", sides=16, smooth=True, R=None, glow=False):
        """prof: list of (radius, height)."""
        prof = np.asarray(prof, float)
        a = np.arange(sides) / sides * 2 * math.pi
        P = np.concatenate([np.c_[np.cos(a) * r, np.sin(a) * r, np.full(sides, z)] for r, z in prof])
        n = len(prof)
        i, j = np.meshgrid(np.arange(n - 1), np.arange(sides), indexing="ij")
        i, j = i.ravel(), j.ravel()
        F = np.stack([i * sides + j, i * sides + (j + 1) % sides, (i + 1) * sides + (j + 1) % sides, (i + 1) * sides + j], 1)
        if R is not None:
            P = P @ R.T
        col = rgb(col) if isinstance(col, str) else col
        C = np.repeat(np.r_[col, 0.0 if glow else 1.0][None], len(P), 0)
        C[:, :3] *= (1 + .08 * noise(P + 3, 2.5))[:, None]
        self.add(P + np.asarray(c, float), F, np.clip(C, 0, 1), smooth=smooth, ao=not glow)
        return self

    def quad(self, pts, col, glow=False, U=None, both=True):
        C = np.r_[rgb(col) if isinstance(col, str) else col, 0.0 if glow else 1.0]
        self.add(pts, [[0, 1, 2, 3]], C, ao=not glow, U=U)
        if both:
            self.add(pts, [[3, 2, 1, 0]], C, ao=not glow, U=U)
        return self

    # ---------------------------------------------------------------- foliage
    def leaves(self, c, r, n, dark, light, size=.36, sway=.12, squash=1.0, centre=None, low=-.55, hang=0.0, long_=1.35):
        """A round clump of leaves around a dark core. Normals point out of the clump, so that light rolls over it."""
        rg = self.rg
        c = np.asarray(c, float)
        r = np.ones(3) * r
        dark, light = (rgb(x) if isinstance(x, str) else x for x in (dark, light))
        P, F = ico(1)
        core = P * r * .74 * (1 + .12 * noise(P + self.k, 2))[:, None]
        self.k += 1
        self.add(core + c, F, np.repeat((dark * .62)[None], len(P), 0) * (.8 + .3 * (P[:, 2:3] + 1) / 2), U=np.repeat([[sway * .6, .01]], len(P), 0), ao=False)
        # cards with a painted clump of small leaves, one for about seven leaves
        n, size = max(8, int(n / 8)), size * 2.65
        i = np.arange(n) + .5
        z = 1 - i / n * (1 - low)
        a = i * 2.399963 + rg.uniform(0, 6)
        q = np.sqrt(np.maximum(0, 1 - z * z))
        D = unit(np.c_[np.cos(a) * q, np.sin(a) * q, z] + rg.normal(size=(n, 3)) * .1)
        O = D * r * rg.uniform(.78, .98, (n, 1)) + c
        up = unit(D + rg.normal(size=(n, 3)) * .33 + [0, -.12, .3])
        t = unit(np.cross(up, rg.normal(size=(n, 3))))
        b = np.cross(up, t)
        s = size * rg.uniform(.75, 1.2, (n, 1)) * .5
        V = np.stack([O + (-t - b) * s, O + (t - b) * s, O + (t + b) * s, O + (-t + b) * s], 1)
        k = np.clip(.5 + .5 * D[:, 2] + rg.normal(size=n) * .1, 0, 1)[:, None]
        col = (dark + (light - dark) * k ** 1.15) * rg.uniform(.92, 1.08, (n, 1))
        mid = c if centre is None else np.asarray(centre, float)
        Nn = unit((V - c) / r * .8 + (V - mid) / r * .3 + [0, 0, .25])      # as on a ball: light rolls over the clump
        f = np.arange(n * 4).reshape(-1, 4)
        w = np.zeros((n, 4, 4))
        w[:, :, 0] = sway
        w[:, :, 1] = np.maximum(rg.random(n), .02)[:, None]
        w[:, :, 2:] = np.array([(.01, .01), (.49, .01), (.49, .99), (.01, .99)])
        self.add(V.reshape(-1, 3), f, np.clip(np.repeat(col, 4, 0) * 1.3, 0, 1), N=Nn.reshape(-1, 3), U=w.reshape(-1, 4), ao=False)
        return self

    def frond(self, o, d, L, w, dark, light, droop=.5, sway=.1, pairs=5):
        """A branch of a fir: a drooping spine with needles to both sides."""
        rg = self.rg
        d = unit(d)
        side = unit(np.cross(d, [0, 0, 1]))
        t = np.array([0, .5, 1.0])
        S = np.asarray(o, float) + d * (t * L)[:, None] + np.array([0, 0, -1.0]) * (droop * L * t ** 1.8)[:, None]
        ph = max(rg.random(), .02)
        wd = w * 1.5 * rg.uniform(.9, 1.15)
        P, C, N, U = [], [], [], []
        for i in range(3):
            for s in (-1, 1):
                P.append(S[i] + side * s * wd - [0, 0, .22 * wd])
                C.append((dark + (light - dark) * t[i]) * 1.3)
                N.append(unit(np.array([0, 0, .9]) + d * .8 + side * s * .3))
                U.append([sway * t[i] * 1.2, ph, .505 + .485 * t[i], .5 + .49 * s])
        self.add(P, [[0, 2, 3, 1], [2, 4, 5, 3]], np.clip(np.array(C) * rg.uniform(.9, 1.1), 0, 1), N=np.array(N), U=np.array(U), ao=False)
        return self


def shade(m, strength=.75, reach=None, rays=28, ground=True):
    """Paints in soft shade, measured with rays, and returns the arrays."""
    P, F, C, N, U, ao = m.arrays()
    # faces that share a place would shade each other: rays start a bit off the surface
    tree = BVHTree.FromPolygons(P.tolist(), F.tolist())
    size = np.ptp(P, 0).max()
    reach = reach or min(size * .4, 2.0)
    i = np.arange(rays) + .5
    z = 1 - 2 * i / rays
    a = i * 2.399963
    D = np.c_[np.cos(a) * np.sqrt(1 - z * z), np.sin(a) * np.sqrt(1 - z * z), z]
    vis = {}
    for v in np.nonzero(ao & (C[:, 3] > 0))[0]:
        key = tuple(np.round(np.r_[P[v] * 40, N[v] * 4]))
        if key not in vis:
            w = D @ N[v]
            tot = hid = 0.0
            o = Vector(P[v] + N[v] * reach * .025)
            for d, ww in zip(D, w):
                if ww < .08:
                    continue
                tot += ww
                if ground and d[2] < 0 and o.z / -d[2] < reach:
                    hid += ww * .6
                    continue
                h = tree.ray_cast(o, Vector(d), reach)
                if h[0] is not None:
                    hid += ww * (1 - .55 * h[3] / reach)
            vis[key] = 1 - strength * hid / max(tot, 1e-6)
        k = vis[key]
        # shade is a little cooler than light
        C[v, :3] *= np.array([k, k ** .96, k ** .88])
    return P, F, C, N, U


def build_object(name, arr):
    P, F, C, N, U = arr
    me = bpy.data.meshes.new(name)
    me.from_pydata(P.tolist(), [], F.tolist())
    at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    at.data.foreach_set("color", np.clip(C, 0, 1).astype(np.float32).ravel())
    uv = me.uv_layers.new(name="UVMap")
    li = np.zeros(len(me.loops), int)
    me.loops.foreach_get("vertex_index", li)
    # Blender turns v upside down on export: undo it here
    uv.data.foreach_set("uv", np.c_[U[li, 0], 1 - U[li, 1]].astype(np.float32).ravel())
    if U[:, 2:].any():         # leaves: where on assets/world/leaves.png
        uv = me.uv_layers.new(name="Leaf")
        uv.data.foreach_set("uv", np.c_[U[li, 2], 1 - U[li, 3]].astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
    me.normals_split_custom_set_from_vertices(unit(N).tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def save(name, parts):
    """parts: {node name: (Mesh, pivot, strength of the shade)}"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mat = bpy.data.materials.new("Land")
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    tris = 0
    for part, (m, pivot, k) in parts.items():
        arr = shade(m, k, ground=part == "Body")
        arr[0][:] -= np.asarray(pivot, float)
        ob = build_object(part, arr)
        ob.data.materials.append(mat)
        ob.location = pivot
        ob.parent = root
        tris += len(arr[1])
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_vertex_color="NAME", export_vertex_color_name="Color",
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False,
                              export_texcoords=True, export_yup=True, export_animations=False)
    print(f"MADE {name}: {tris} tris, {os.path.getsize(path) // 1024} KB", flush=True)


# ================================================================== the land
STONE, STONE_D, STONE_W = "#8f8a80", "#6a665f", "#a59a86"
WOOD, WOOD_D, WOOD_L, CHAR = "#7a5333", "#4c3220", "#a77a4c", "#2b2320"
GOLD, GOLD_L, FIRE, LAMP = "#d99a22", "#ffd35a", "#ff8a2a", "#ffcf6a"
STRAW, STRAW_D = "#e0b458", "#a87a30"
ROPE, IRON, PLASTER = "#b08a52", "#4a4b50", "#cdb994"
MODELS = {}


def model(f):
    MODELS[f.__name__] = f
    return f


def cliff(seed, w, h, d, n, col=STONE):
    """A piece of rock face: upright blocks with ledges, front towards -Y, back in the hill."""
    m = Kit(seed)
    rg = m.rg
    for i in range(n):
        x = (i + .5) / n * w - w / 2 + rg.normal() * .1
        hh = h * rg.uniform(.66, 1.05) * (1 - .25 * (abs(x) / (w / 2)) ** 2)
        ww = w / n * rg.uniform(.6, .78)
        y = rg.uniform(-.2, .3) + abs(x) / w * .7
        m.rock((x, y + d * .5, hh * .3), (ww, d * rg.uniform(.55, .7), hh * .68), rgb(col) * rg.uniform(.86, 1.08), cuts=16,
               R=rot(rg.normal() * 3 - 7, rg.normal() * 4, rg.normal() * 14), rough=.05, lay=.05, tone=.2, slab=True)
        if rg.random() < .8:      # a ledge half way up
            k = rg.uniform(.3, .55)
            m.rock((x + rg.normal() * .2, y + .1, hh * k * .5), (ww * .9, d * .45, hh * k * .62), rgb(col) * rg.uniform(.92, 1.14), cuts=14,
                   R=rot(rg.normal() * 4 - 4, rg.normal() * 5, rg.normal() * 20), rough=.05, lay=.05, tone=.2, slab=True)
    for i in range(n + 1):    # fallen stones at the foot
        x = rg.uniform(-.5, .5) * w
        s = rg.uniform(.22, .5)
        m.rock((x, -.1 + rg.uniform(-.1, .4), s * .3), (s * 1.2, s, s * .8), rgb(col) * rg.uniform(.92, 1.12), sub=3, cuts=12, R=rot(*rg.normal(size=3) * 25))
    return {"Body": (m, (0, 0, 0), .85)}


@model
def cliff_a(): return cliff(3, 4.2, 4.0, 2.0, 4)


@model
def cliff_b(): return cliff(8, 3.4, 4.8, 2.0, 3)


@model
def cliff_c(): return cliff(15, 5.0, 3.0, 2.2, 4)


@model
def boulder_a():
    m = Kit(4)
    m.rock((0, 0, .55), (1, .85, .8), STONE, sub=3, cuts=18, lay=.03).rock((.95, -.35, .25), (.45, .4, .36), STONE_W, sub=2).rock((-.8, -.5, .16), (.32, .3, .24), STONE, sub=2)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def boulder_b():
    m = Kit(9)
    m.rock((0, .1, .75), (.75, .7, 1.05), STONE, sub=3, cuts=20, R=rot(8, -12, 20), lay=.04).rock((.62, -.3, .35), (.55, .5, .5), STONE_W, sub=2).rock((-.6, -.25, .22), (.42, .36, .32), STONE, sub=2)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def pebbles():
    m = Kit(5)
    for i in range(9):
        a, r, s = m.rg.uniform(0, 6.3), m.rg.uniform(.1, .9), m.rg.uniform(.07, .2)
        m.rock((math.cos(a) * r, math.sin(a) * r, s * .3), (s * 1.2, s, s * .7), rgb(STONE_W) * m.rg.uniform(.8, 1.1), sub=1, cuts=8, R=rot(0, 0, m.rg.uniform(0, 360)))
    return {"Body": (m, (0, 0, 0), .6)}


# -------------------------------------------------------------------- trees
def bark(m, h, r, col, lean=(0, 0), roots=5, sway=.05):
    rg = m.rg
    t = np.linspace(0, 1, 7)
    pts = np.c_[lean[0] * t ** 1.5 + noise(np.c_[t * 3, t * 0, t * 0] + m.k * 9 + 3) * r * .7, lean[1] * t ** 1.5 + noise(np.c_[t * 3, t * 0 + 5, t * 0] + 7) * r * .7, t * h - .05]
    m.tube(pts, [r * 1.35, r * 1.0, r * .85, r * .72, r * .6, r * .45], col, sides=9, sway=sway, tone=.25)
    for i in range(roots):
        a = i / roots * 6.283 + rg.uniform(-.3, .3)
        d = np.array([math.cos(a), math.sin(a), 0])
        m.tube([d * r * .5 + [0, 0, r * 1.5], d * r * 1.3 + [0, 0, r * .55], d * r * 2.3 + [0, 0, -.04]], [r * .5, r * .38, r * .1], col, sides=6)
    return pts


def broad(seed, h, crown, dark, light, col="#6d4c33", blobs=9, leaves=1000, size=.4, r=.24, flat=.8, rise=.0):
    m = Kit(seed)
    rg = m.rg
    top = bark(m, h * .62, r, col, (rg.normal() * .25, rg.normal() * .2))
    mid = np.array([top[-1][0], top[-1][1], h * .68 + rise])
    pts = []
    for i in range(blobs):
        a = i * 2.4 + rg.uniform(-.3, .3)
        k = math.sqrt((i + .4) / blobs)
        z = (1 - k * k) * .75 - .22
        pts.append((mid + np.array([math.cos(a) * crown * k * .72, math.sin(a) * crown * k * .72, z * crown * flat + rg.normal() * .12]), crown * rg.uniform(.42, .58) * (1.08 - .25 * k)))
    for c, rr in pts:
        s = top[3 + int(rg.integers(0, 3))]
        m.tube([s, (s + c) / 2 + [0, 0, -.1], c], [r * .42, r * .25, r * .1], col, sides=5, sway=.06, cap=False)
    dark, light = rgb(dark), rgb(light)
    sh = Kit(seed)
    sh.tube(top, [r, r * .6], col, sides=5, cap=False)
    for c, rr in pts:
        P, F = ico(1)
        sh.add(P * (rr, rr, rr * .82) * sh.rg.uniform(.8, 1.12, (len(P), 1)) + c, F, dark, ao=False)
        lift = np.clip((c[2] - mid[2]) / crown, -.3, .7)
        v = rg.uniform(.93, 1.08)
        m.leaves(c, (rr, rr, rr * .82), leaves // blobs, dark * (.9 + .25 * lift) * v, light * (.95 + .2 * lift) * v, size=size, centre=mid)
    return {"Body": (m, (0, 0, 0), .8), "Shadow": (sh, (0, 0, 0), 0)}


@model
def tree_a(): return broad(21, 4.6, 1.75, "#2c4a1a", "#86a83a", blobs=11, leaves=1800, size=.34, r=.27)


@model
def tree_b(): return broad(33, 5.6, 1.4, "#274619", "#74993a", "#7d6a55", blobs=11, leaves=1600, size=.32, r=.2, flat=1.5, rise=-.2)


@model
def tree_c(): return broad(45, 4.2, 1.6, "#7a3a12", "#d98f34", "#5b4030", blobs=10, leaves=1600, size=.33, r=.24)


def fir(seed, h, R, dark, light, tiers=11, col="#5d4230", droop=.42, n0=13, gap=.16):
    m = Kit(seed)
    rg = m.rg
    bark(m, h * .8, .17 + h * .012, col, (rg.normal() * .1, 0), roots=4)
    dark, light = rgb(dark), rgb(light)
    sh = Kit(seed)
    for i in range(tiers):
        t = i / (tiers - 1)
        z = h * (gap + (1 - gap) * t ** .92)
        r = R * (1 - t) ** .85 + .16
        n = int(n0 * (1 - .55 * t))
        if i % 2 == 0:
            a = np.arange(12) / 12 * 6.283 + i
            k = np.where(np.arange(12) % 2, .72, 1.08) * r
            sh.add(np.r_[np.c_[np.cos(a) * k, np.sin(a) * k, np.full(12, z - r * .4)], [[0, 0, z + h * .16]]], [[j, (j + 1) % 12, 12] for j in range(12)], rgb(col), ao=False)
        # a dark cone inside, so that nobody can look through the tree
        m.lathe([(r * .62, z - r * .42), (r * .34, z - .02), (.03, z + h * .1)], col=dark * .85, sides=9)
        m.ao[-1][:] = False
        m.U[-1][:, :2] = (.03, .3)          # not bark: it takes snow, and goes when the tree thins out
        for j in range(n):
            a = (j + .5 * (i % 2)) / n * 6.283 + rg.uniform(-.14, .14)
            L = r * rg.uniform(.86, 1.16)
            v = rg.uniform(.9, 1.1) * (.82 + .3 * t)
            m.frond((0, 0, z + rg.normal() * .05), (math.cos(a), math.sin(a), .1 + .5 * t), L, .34 + .2 * r * .6, dark * v, light * v, droop=droop * (1 - .35 * t), sway=.05 + .1 * t)
    m.tube([(0, 0, h * .95), (0, 0, h * 1.07)], [.05, .015], "#5a6b2c", sides=4, sway=.15)
    m.U[-1][:, 1] = .3
    return {"Body": (m, (0, 0, 0), .8), "Shadow": (sh, (0, 0, 0), 0)}


@model
def tree_d(): return fir(51, 5.8, 1.75, "#1d3b1e", "#6c9a45")


@model
def pine_a(): return fir(61, 6.6, 1.6, "#1c3a2c", "#56855c", tiers=12)


@model
def pine_b(): return fir(67, 4.6, 1.5, "#1f4030", "#5f9067", tiers=9)


@model
def tree_stump():
    m = Kit(6)
    bark(m, .62, .27, "#6d4c33", roots=6)
    m.lathe([(.25, .5), (.235, .53), (.001, .535)], col="#d8ab6c", sides=10, smooth=False)
    m.lathe([(.16, .537), (.12, .54), (.001, .541)], col="#b98549", sides=10, smooth=False)
    for i in range(7):
        a = m.rg.uniform(0, 6.28)
        m.block((math.cos(a) * m.rg.uniform(.5, .9), math.sin(a) * m.rg.uniform(.5, .9), .03), (.16, .07, .03), "#d8ab6c", R=rot(0, 0, m.rg.uniform(0, 180)), k=1)
    return {"Body": (m, (0, 0, 0), .7)}


@model
def bush():
    m = Kit(12)
    for x, y, r in ((0, 0, .55), (.5, .1, .42), (-.45, .15, .4), (.1, -.38, .36)):
        m.leaves((x, y, r * .62), (r, r, r * .8), 150, "#2a4a1c", "#80a23c", size=.22, sway=.05, low=-.3)
    return {"Body": (m, (0, 0, 0), .5)}


@model
def fallen_log():
    m = Kit(14)
    m.tube([(-1.5, 0, .22), (-.5, .08, .27), (.6, .02, .25), (1.4, -.1, .2)], [.27, .25, .22, .17], "#6a4a33", sides=10, tone=.25)
    m.tube([(.2, 0, .3), (.45, -.3, .62), (.5, -.35, .85)], [.1, .07, .04], "#6a4a33", sides=6)
    for i in range(5):
        m.lathe([(.001, .05), (.1, .04), (.11, .0), (.001, -.02)], (-1 + i * .42, -.24, .3 + .05 * (i % 2)), "#c98f4a", sides=7, R=rot(25, 0, 0))
    return {"Body": (m, (0, 0, 0), .7)}


# ---------------------------------------------------------------- buildings
def wall(m, a, b, h, col=STONE, t=.42, ragged=0.0, keep=None, sz=.46):
    """Courses of rough stones from a to b. h: number, or function of 0..1 along the wall."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    L = np.linalg.norm(b - a)
    d = (b - a) / L
    ang = math.degrees(math.atan2(d[1], d[0]))
    hf = h if callable(h) else (lambda k: h)
    z, row = 0.0, 0
    while z < 9:
        ch = sz * .62 * m.rg.uniform(.85, 1.1)
        x = -(row % 2) * sz * .5
        some = False
        while x < L:
            w = sz * m.rg.uniform(.75, 1.35)
            mid = np.clip((x + w / 2) / L, 0, 1)
            if x + w / 2 > 0 and x + w / 2 < L and z + ch * .5 < hf(mid) - m.rg.uniform(0, ragged) and (keep is None or keep(mid * L, z)):
                p = a + d * (x + w / 2)
                m.block((p[0], p[1], z + ch / 2), (w * .97, t * m.rg.uniform(.9, 1.1), ch * .97), rgb(col) * m.rg.uniform(.84, 1.12), R=rot(0, 0, ang + m.rg.normal() * 2), k=2, round_=.3)
                some = True
            x += w
        z += ch
        row += 1
        if not some:
            break


def flame(m, c, s=1.0):
    for i in range(3):
        a = i * 2.1
        m.lathe([(.001, 0), (.13 * s, .12 * s), (.09 * s, .3 * s), (.001, (.62 + .1 * i) * s)], np.asarray(c) + [math.cos(a) * .1 * s, math.sin(a) * .1 * s, 0], (FIRE, "#ffb43a", "#ff6a1a")[i], sides=6, glow=True)


def embers(m, c, r, n=12):
    for i in range(n):
        a, k = m.rg.uniform(0, 6.28), r * math.sqrt(m.rg.random())
        hot = i % 4 == 0
        m.block((c[0] + math.cos(a) * k, c[1] + math.sin(a) * k, c[2] + .04), (.1, .08, .06) if hot else (.2, .15, .1), "#e0501a" if hot else "#1d1816", R=rot(0, 0, m.rg.uniform(0, 90)), k=1, glow=hot)


@model
def ruin_a():
    """A burnt cottage: stone foot, chimney still standing, black rafters fallen in."""
    m = Kit(31)
    X, Y = 2.5, 1.9
    jag = lambda k: 1.0 + .5 * math.sin(k * 5 + 1) + (.9 if k > .82 else 0)
    wall(m, (-X, -Y), (X, -Y), lambda k: 1.0 + .35 * math.sin(k * 7), keep=lambda x, z: not 1.9 < x < 3.0, ragged=.25)
    wall(m, (X, -Y), (X, Y), lambda k: .7 + 1.5 * k, ragged=.3)
    wall(m, (X, Y), (-X, Y), lambda k: 2.0 - .8 * k, ragged=.3)
    wall(m, (-X, Y), (-X, -Y), jag, ragged=.3)
    # chimney against the back
    for z in np.arange(0, 4.3, .29):
        s = 1.25 - .13 * z
        for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            m.block((1.2 + sx * s * .26, Y - .1 + sy * s * .24, z + .15), (s * .55, s * .5, .29), rgb("#7c7168") * m.rg.uniform(.75, 1.1) * (1 - .06 * z), k=2, round_=.3)
    m.block((1.2, Y - .1, 4.4), (1.0, .95, .16), STONE_D, k=2)
    # posts and frame
    for x, y, h in ((-X, -Y, 2.5), (X, -Y, 1.9), (-X, Y, 2.8), (.1, -Y, 2.2), (-.65, -Y, 2.2)):
        m.beam((x, y, .1), (x + m.rg.normal() * .1, y, h), .24, CHAR)
    m.beam((-X - .1, -Y, 2.25), (.3, -Y, 2.3), .22, CHAR)
    m.beam((-X, -Y, 2.4), (-X, Y, 2.7), .22, CHAR)
    for i in range(5):
        x = -2.2 + i * .85
        m.beam((x, -Y - .1 + .2 * i, 2.3 - .5 * i), (x + .5 + m.rg.normal() * .2, 1.3, 3.4 - .75 * i), .15, rgb(CHAR) * m.rg.uniform(.8, 1.5))
    for i in range(6):
        a = m.rg.uniform(0, 360)
        c = np.array([m.rg.uniform(-1.6, 1.6), m.rg.uniform(-1.2, 1.0), .2])
        d = np.array([math.cos(a), math.sin(a), m.rg.uniform(-.1, .35)]) * .9
        m.beam(c - d, c + d, .13, rgb(CHAR) * m.rg.uniform(.9, 1.6))
    # what is left of the thatch
    for i in range(26):
        x, k = m.rg.uniform(-2.7, -1.0), m.rg.random()
        m.block((x, -Y - .2 + k * 1.7, 2.28 + k * 1.0), (.42, .5, .16), rgb("#8b6a36") * m.rg.uniform(.5, 1.0), R=rot(32, 0, m.rg.normal() * 12), k=1)
    m.quad([(-X, -Y, .03), (X, -Y, .03), (X, Y, .03), (-X, Y, .03)], "#1f1a18", both=False)
    embers(m, (.4, .1, 0), 1.4, 26)
    flame(m, (.9, .6, .05), .9)
    return {"Body": (m, (0, 0, 0), .85)}


@model
def ruin_b():
    """Half a cottage: the gable end stands with its timbers and plaster, the rest is gone."""
    m = Kit(37)
    X, Y = 2.2, 1.7
    wall(m, (-X, -Y), (X, -Y), lambda k: .55 + .5 * k, ragged=.25, keep=lambda x, z: not 1.5 < x < 2.5)
    wall(m, (X, -Y), (X, Y), .95, ragged=.1)
    wall(m, (X, Y), (-X, Y), lambda k: .95 - .4 * k, ragged=.25)
    wall(m, (-X, Y), (-X, -Y), .5, ragged=.3)
    # gable on +X
    P = lambda y, z: (X, y, z)
    m.add([P(-Y, .9), P(Y, .9), P(Y, 2.3), P(.55, 3.3), P(.2, 3.05), P(-.25, 3.5), P(-Y, 2.35)], [[6, 0, 1, 2], [6, 2, 3, 4]], rgb(PLASTER) * .85, smooth=False)
    m.add([P(-Y, .9), P(Y, .9), P(Y, 2.3), P(.55, 3.3), P(.2, 3.05), P(-.25, 3.5), P(-Y, 2.35)], [[2, 1, 0, 6], [4, 3, 2, 6], [6, 5, 4, 4]], rgb(PLASTER) * .7, smooth=False)
    w = "#54392a"
    for a, b in ((P(-Y, .8), P(-Y, 2.5)), (P(Y, .8), P(Y, 2.5)), (P(-Y, 2.3), P(Y, 2.3)), (P(0, .9), P(0, 3.3)), (P(-Y - .2, 2.25), P(.15, 3.9)), (P(Y + .2, 2.25), P(.1, 3.7)), (P(-Y, 1.0), P(-.1, 2.2)), (P(Y, 1.0), P(.1, 2.2))):
        m.beam(a, b, .2, w, d=.22)
    m.block((X, 0.62, 1.65), (.1, .5, .6), "#1a1512", k=1)
    m.beam((X + .1, .1, 3.7), (.3, .0, 3.35), .19, w)          # broken ridge
    for i in range(4):
        k = i / 4
        m.beam((X - .5 - i * .55, -Y - .25, 1.9 - k * 1.1), (X - .5 - i * .5, .0, 3.6 - k * 2.4), .13, rgb(w) * m.rg.uniform(.7, 1.1))
    for i in range(16):       # roof shingles that hold on near the gable
        k = m.rg.random()
        m.block((X - m.rg.uniform(0, 1.0), -Y - .25 + k * 1.75, 2.05 + k * 1.7), (.4, .46, .08), rgb("#7c4a36") * m.rg.uniform(.7, 1.1), R=rot(44, 0, m.rg.normal() * 6), k=1)
    for i in range(8):
        c = np.array([m.rg.uniform(-1.9, 1.2), m.rg.uniform(-1.2, 1.2), .14])
        a = m.rg.uniform(0, 3.1)
        d = np.array([math.cos(a), math.sin(a), m.rg.uniform(0, .2)]) * m.rg.uniform(.5, 1)
        m.beam(c - d, c + d, .13, rgb(CHAR) * m.rg.uniform(1, 2))
    for i in range(12):
        m.block((m.rg.uniform(-2, 2), m.rg.uniform(-1.5, 1.5), .1), (.42, .34, .24), rgb(STONE) * m.rg.uniform(.7, 1.05), R=rot(*m.rg.uniform(0, 90, 3)), k=2)
    # barrel and a table that survived
    m.lathe([(.001, 0), (.26, 0), (.33, .2), (.35, .38), (.33, .56), (.26, .76), (.22, .74), (.001, .7)], (-1.4, .9, 0), WOOD, sides=10, smooth=False)
    embers(m, (-.3, .2, 0), 1.0, 12)
    return {"Body": (m, (0, 0, 0), .85)}


@model
def ruin_c():
    """Only a hearth, a door frame and low walls."""
    m = Kit(41)
    X, Y = 1.9, 1.6
    wall(m, (-X, -Y), (X, -Y), lambda k: .75 - .4 * k, ragged=.3, keep=lambda x, z: not 1.3 < x < 2.3)
    wall(m, (-X, Y), (-X, -Y), lambda k: 1.3 - .6 * k, ragged=.3)
    wall(m, (X, Y), (-X, Y), lambda k: .4 + 1.2 * k, ragged=.4)
    for z in np.arange(0, 2.9, .3):
        s = 1.3 - .15 * z
        for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            if z < .8 and sy < 0 and abs(sx) and m.rg.random() < .4:
                continue
            m.block((-1.0 + sx * s * .27, Y - .15 + sy * s * .25, z + .15), (s * .56, s * .5, .3), rgb("#7c7168") * m.rg.uniform(.75, 1.1), k=2, round_=.3)
    m.beam((-.55, -Y, 0), (-.55, -Y, 2.2), .22, WOOD_D)
    m.beam((.42, -Y, 0), (.36, -Y, 2.15), .22, WOOD_D)
    m.beam((-.8, -Y, 2.15), (.75, -Y, 2.2), .24, WOOD_D)
    m.block((.2, -Y - .55, .95), (.08, .95, 1.8), WOOD, R=rot(0, 6, 14), k=2, round_=.08)
    for i in range(5):
        m.beam((-.5 + i * .5, 1.2, .1), (.1 + i * .35, -1.0, .55 + .25 * (i % 2)), .13, rgb(CHAR) * m.rg.uniform(1, 1.8))
    flame(m, (-1.0, 1.05, .05), .7)
    embers(m, (0, .1, 0), 1.2, 16)
    return {"Body": (m, (0, 0, 0), .85)}


@model
def windmill():
    """The landmark of Harrowfield: a stone mill with a torn cap. The sails are a part of their own."""
    m = Kit(43)
    z, row = 0.0, 0
    while z < 5.0:
        r = 1.75 - .13 * z
        ch = .36
        n = int(2 * math.pi * r / .62)
        for i in range(n):
            a = (i + .5 * (row % 2)) / n * 6.283
            if z < 1.7 and abs(((a - 4.712 + 3.14159) % 6.28318) - 3.14159) < .36:
                continue
            if z > 3.6 and .2 < (a % 6.283) < 1.3 and z > 3.6 + m.rg.random():      # a hole where a rock hit
                continue
            m.block((math.cos(a) * r, math.sin(a) * r, z + ch / 2), (.6, .42, ch * .98), rgb("#b3a68e") * m.rg.uniform(.82, 1.1), R=rot(0, -4, math.degrees(a) + 90), k=2, round_=.28)
        z += ch
        row += 1
    m.lathe([(1.5, 0), (.95, 5.0)], col="#1c1613", sides=14)
    m.lathe([(1.5, .05), (.001, .05)], col="#1c1613", sides=14)
    m.block((0, -1.5, .85), (.95, .12, 1.7), WOOD, k=2, round_=.06)
    m.beam((-.6, -1.66, 0), (-.56, -1.6, 1.8), .18, WOOD_D).beam((.6, -1.66, 0), (.56, -1.6, 1.8), .18, WOOD_D).beam((-.75, -1.64, 1.8), (.75, -1.64, 1.8), .2, WOOD_D)
    m.block((0, -1.38, 3.1), (.5, .3, .62), "#2a1c14", k=1)
    for s in (-1, 1):
        m.block((s * .42, -1.45, 3.1), (.3, .08, .68), "#3e64a8", R=rot(0, 0, s * 18), k=1)
    # gallery
    for i in range(14):
        a = i / 14 * 6.283
        d = np.array([math.cos(a), math.sin(a), 0])
        if i in (2, 3):
            continue
        m.beam(d * 1.35 + [0, 0, 2.15], d * 2.15 + [0, 0, 2.35], .13, WOOD_D)
        a2 = a + 6.283 / 14
        e = np.array([math.cos(a2), math.sin(a2), 0])
        for r in (1.55, 1.8, 2.05):
            m.beam(d * r + [0, 0, 2.42], e * r + [0, 0, 2.42], .22, rgb(WOOD) * m.rg.uniform(.8, 1.1), d=.07)
        m.beam(d * 2.12 + [0, 0, 2.4], d * 2.16 + [0, 0, 3.0], .09, WOOD_D)
        m.beam(d * 2.15 + [0, 0, 2.95], e * 2.15 + [0, 0, 2.95], .08, WOOD)
    # cap of shingles, partly burnt
    for ring in range(6):
        r = 1.32 * (1 - ring / 6.4)
        zz = 5.0 + ring * .3
        n = max(5, int(2 * math.pi * r / .36))
        for i in range(n):
            a = (i + .5 * (ring % 2)) / n * 6.283
            if .1 < a < 1.4 and ring < 5 and m.rg.random() < .75:
                continue
            m.block((math.cos(a) * r, math.sin(a) * r, zz), (.4, .1, .5), rgb("#8e4a34") * m.rg.uniform(.7, 1.15), R=rot(-52, 0, math.degrees(a) - 90), k=1)
    for i in range(7):
        a = i / 7 * 6.283
        m.beam((math.cos(a) * 1.15, math.sin(a) * 1.15, 4.95), (0, 0, 6.75), .13, CHAR)
    m.beam((0, 0, 6.6), (0, 0, 7.3), .1, IRON)
    m.beam((0, -.2, 4.75), (0, -1.75, 4.75), .26, WOOD_D)
    for i in range(3):
        m.block((1.9 + i * .1, -1.1 + i * .55, .3), (.52, .42, .55), "#c2a878", k=2, round_=.55)     # flour sacks
    s = Kit(44)
    s.block((0, -1.85, 4.75), (.42, .3, .42), WOOD_D, k=2)
    for q in range(4):
        a = math.radians(q * 90 + 24)
        d = np.array([math.cos(a), 0, math.sin(a)])
        e = np.array([-math.sin(a), 0, math.cos(a)])
        o = np.array([0, -1.9, 4.75])
        L = 3.5 if q != 2 else 2.3
        s.beam(o, o + d * L, .15, WOOD)
        for i in range(int((L - .7) / .36)):
            c = o + d * (.7 + i * .36)
            s.beam(c - e * .05, c + e * .85, .06, WOOD_L)
        s.beam(o + d * .7 + e * .85, o + d * (L - .1) + e * .85, .07, WOOD_L)
        n = 6
        for i in range(n):        # torn cloth
            if (q == 2 and i > 1) or (q + i * 3) % 7 == 0:
                continue
            c0, c1 = o + d * (.7 + i * (L - .8) / n), o + d * (.7 + (i + 1) * (L - .8) / n)
            w = .82 if (q * 5 + i) % 4 else .45
            off = np.array([0, -.05, 0])
            s.quad([c0 + off, c1 + off, c1 + e * w + off * 2, c0 + e * w + off * 1.4], rgb("#e2d3b0") * s.rg.uniform(.8, 1.0))
    return {"Body": (m, (0, 0, 0), .8), "Sails": (s, (0, -1.85, 4.75), .4)}


@model
def well():
    m = Kit(47)
    for row in range(3):
        for i in range(10):
            a = (i + .5 * (row % 2)) / 10 * 6.283
            m.block((math.cos(a) * .78, math.sin(a) * .78, .15 + row * .27), (.5, .32, .28), rgb(STONE) * m.rg.uniform(.85, 1.15), R=rot(0, 0, math.degrees(a) + 90), k=2, round_=.35)
    m.lathe([(.7, .45), (.001, .45)], col="#1e4a5e", sides=12)
    for s in (-1, 1):
        m.beam((s * .82, 0, .3), (s * .82, 0, 2.05), .17, WOOD)
        m.beam((s * .82, 0, 1.55), (s * .5, 0, 1.95), .1, WOOD_D)
    m.beam((-1.0, 0, 2.05), (1.0, 0, 2.05), .16, WOOD_D)
    m.tube([(-.8, 0, 1.5), (.8, 0, 1.5)], [.1], WOOD_L, sides=7)
    m.tube([(.1, 0, 1.5), (.1, 0, .95)], [.03], ROPE, sides=4)
    m.lathe([(.001, .7), (.13, .7), (.17, .95), (.15, .95), (.001, .75)], (.1, 0, 0), WOOD, sides=8, smooth=False)
    for s in (-1, 1):
        for r in range(3):
            for i in range(6):
                m.block((-.95 + i * .38, s * (.18 + r * .27), 2.55 - r * .24), (.4, .36, .07), rgb("#3f68b0") * m.rg.uniform(.75, 1.15), R=rot(s * -41, 0, 0), k=1)
    return {"Body": (m, (0, 0, 0), .8)}


def wheel(m, c, R, r=.55):
    c = np.asarray(c, float)
    n = 12
    ring = [c + R @ np.array([math.cos(i / n * 6.283) * r, 0, math.sin(i / n * 6.283) * r]) for i in range(n + 1)]
    for i in range(n):
        m.beam(ring[i], ring[i + 1], .11, WOOD, d=.13, segs=1)
    for i in range(6):
        m.beam(c, ring[i * 2], .06, WOOD_L, segs=1)
    m.tube([c + R @ np.array([0, -.12, 0]), c + R @ np.array([0, .12, 0])], [.12], WOOD_D, sides=8)


@model
def cart_broken():
    m = Kit(53)
    T = rot(0, 13, 0)
    o = np.array([0, 0, .55])
    f = lambda x, y, z: o + T @ np.array([x, y, z])
    for i in range(6):
        m.beam(f(-1.15, -.5 + i * .2, 0), f(1.15 - .2 * (i % 2), -.5 + i * .2, 0), .19, rgb(WOOD) * m.rg.uniform(.8, 1.15), d=.07)
    for y in (-.62, .62):
        for z in (.2, .43):
            m.beam(f(-1.15, y, z), f(1.1 if y > 0 else .3, y, z), .2, rgb(WOOD_L) * m.rg.uniform(.75, 1.0), d=.06)
        for x in (-1.0, 0, 1.0):
            m.beam(f(x, y, -.05), f(x, y, .6), .09, WOOD_D)
    m.beam(f(-1.18, -.6, .25), f(-1.18, .6, .25), .2, WOOD, d=.07)
    m.beam(f(1.1, -.3, 0), f(2.4, -.4, -.42), .1, WOOD_D).beam(f(1.1, .3, 0), f(2.3, .5, -.44), .1, WOOD_D)
    wheel(m, (-.55, .85, .52), rot(0, 0, 3))
    wheel(m, (-.55, -.85, .52), rot(8, 0, -4))
    wheel(m, (1.0, -1.35, .12), rot(82, 0, 20))
    for i in range(16):        # spilled straw and cabbages
        a = m.rg.uniform(-.6, 1.2)
        m.block((.9 + math.cos(a) * m.rg.uniform(.2, 1.4), math.sin(a) * m.rg.uniform(.2, 1.2), .08), (.34, .3, .14), rgb(STRAW) * m.rg.uniform(.7, 1.05), R=rot(0, 0, m.rg.uniform(0, 90)), k=1)
    for x, y in ((1.7, .2), (1.35, -.5), (2.1, -.25), (.2, .1), (-.4, -.15)):
        z = .17 if x > 1 else .82
        m.leaves((x, y, z), .2, 22, "#4b7a34", "#a9cf6c", size=.24, sway=0, low=-.6)
    return {"Body": (m, (0, 0, 0), .8)}


def fence_part(seed, broken):
    m = Kit(seed)
    for x in (-1, 1):
        m.beam((x, 0, -.1), (x + m.rg.normal() * .05, m.rg.normal() * .05, 1.0 + m.rg.uniform(-.08, .1)), .17, WOOD_D)
    if broken:
        m.beam((-1.1, -.09, .42), (.35, -.12, .3), .13, WOOD, d=.07).beam((-1.1, -.09, .78), (-.15, -.1, .66), .13, WOOD_L, d=.07)
        m.beam((.1, -.35, .05), (1.2, -.2, .08), .13, WOOD, d=.07)
    else:
        for z in (.4, .76):
            m.beam((-1.15, -.09, z + m.rg.normal() * .04), (1.15, -.09, z + m.rg.normal() * .04), .14, rgb(WOOD) * m.rg.uniform(.9, 1.25), d=.07, bend=.01)
    return {"Body": (m, (0, 0, 0), .6)}


@model
def fence(): return fence_part(57, False)


@model
def fence_broken(): return fence_part(58, True)


@model
def bridge():
    """Stone bridge along X, 11 long and 6.4 wide. The deck is level with the ground, so everyone walks on 0."""
    m = Kit(61)
    L, W = 11.0, 6.4
    n = 17
    for i in range(n):         # cobbled deck
        x = -L / 2 + (i + .5) * L / n
        k = 9
        off = .5 * (i % 2)
        for j in range(k + (i % 2)):
            y = -W / 2 + .55 + (j - off + .5) * (W - 1.1) / k
            y = min(max(y, -W / 2 + .7), W / 2 - .7)
            m.block((x, y, -.1), (L / n * .97, (W - 1.1) / k * .97, .27), rgb("#a2937a") * m.rg.uniform(.8, 1.12), R=rot(m.rg.normal() * 1.5, m.rg.normal() * 1.5, m.rg.normal() * 3), k=1, round_=.12, jit=.03)
    m.block((0, 0, -.3), (L, W - .3, .3), "#4a4239", k=2, round_=.02)
    for s in (-1, 1):
        y = s * (W / 2 - .28)
        for i in range(19):    # parapet
            x = -L / 2 + (i + .5) * L / 19
            hh = .55 + .12 * math.cos(x / L * 3.1)
            m.block((x, y, hh / 2 - .1), (L / 19 * .98, .5, hh), rgb(STONE) * m.rg.uniform(.85, 1.1), k=2, round_=.22)
            if i % 2 == 0:
                m.block((x + .29, y, hh + .02), (L / 19 * 1.96, .6, .2), rgb(STONE_W) * m.rg.uniform(.9, 1.12), k=2, round_=.28)
        for x in (-L / 2 + .1, L / 2 - .1):      # end posts with a lamp
            m.block((x, y, .55), (.72, .72, 1.5), rgb(STONE) * .95, k=3, round_=.16)
            m.block((x, y, 1.38), (.9, .9, .2), STONE_W, k=2)
            m.block((x, y, 1.68), (.32, .32, .42), LAMP, k=1, glow=True)
            m.lathe([(.32, 1.88), (.05, 2.12), (.001, 2.2)], (x, y, 0), IRON, sides=6, smooth=False)
        # arches down to the river bed
        for i in range(13):
            t = i / 12 * math.pi
            x, z = -math.cos(t) * 2.5, -2.3 + math.sin(t) * 1.75
            m.block((x, s * (W / 2 - .2), z), (.72, .55, .62), rgb(STONE_W) * m.rg.uniform(.8, 1.05), R=rot(0, -math.degrees(t) + 90, 0), k=2, round_=.2)
        for x in (-4.2, -3.4, 3.4, 4.2):
            for z in (-.6, -1.1, -1.6):
                m.block((x, s * (W / 2 - .3), z), (.85, .55, .5), rgb(STONE) * m.rg.uniform(.75, 1.05), k=2, round_=.2)
    return {"Body": (m, (0, 0, 0), .8)}


def menhir(seed, h, w, runes=False):
    m = Kit(seed)
    m.rock((0, 0, h * .36), (w * .72, w * .42, h * .62), "#8b8d86", cuts=14, R=rot(m.rg.normal() * 3, m.rg.normal() * 5, 0), lay=.03, rough=.05, slab=True)
    for i in range(4):
        a = i * 1.7 + 1
        m.rock((math.cos(a) * w * 1.1, math.sin(a) * w * .9, .06), (.25, .22, .16), "#7d7f77", sub=2)
    if runes:
        for i, z in enumerate((.42, .56, .7)):
            y = -w * .56
            for dx, r in (((0, 25), (.1, -30)), ((0, -20), (0, 40)), ((-.05, 0), (.09, 60)))[i]:
                m.block((dx, y, h * z), (.06, .1, .32), "#7fd8ff", R=rot(0, r, 0), k=1, glow=True)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def menhir_a(): return menhir(71, 3.4, .72, True)


@model
def menhir_b(): return menhir(74, 2.6, .8)


@model
def trilithon():
    m = Kit(77)
    for s in (-1, 1):
        m.rock((s * 1.25, 0, 1.4), (.48, .42, 1.75), "#8b8d86", cuts=14, slab=True, R=rot(0, s * 2, s * 5), lay=.03, rough=.05)
    m.rock((0, 0, 3.3), (2.0, .52, .36), "#96978f", cuts=12, slab=True, R=rot(0, 2, 2), rough=.05)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def haystack():
    m = Kit(81)
    P, F = ico(4)
    P = P.copy()
    P[:, 2] = np.maximum(P[:, 2], -.35)
    S = P * [1.05, 1.0, 1.35] + [0, 0, .45]
    S[:, :2] *= (1.05 - .24 * np.clip(S[:, 2:3], 0, 2))
    S += normals(S, F) * (fbm(S * [5, 5, 1.2], 2, 3) * .1)[:, None]
    N = normals(S, F)
    m.add(S, F, np.clip(rgb(STRAW)[None] * (.86 + .3 * noise(S * [6, 6, 1.0], 2.2) + .15 * (S[:, 2] / 1.8))[:, None], 0, 1), N)
    for i in range(70):
        a, z = m.rg.uniform(0, 6.28), m.rg.uniform(0, 1.5)
        r = 1.08 - .32 * z
        d = np.array([math.cos(a), math.sin(a), 0])
        m.quad([d * r + [0, 0, z + .16], d * r + [.05, .05, z + .16], d * (r + .13) + [.05, .05, z - .14], d * (r + .13) + [0, 0, z - .14]], rgb(STRAW) * m.rg.uniform(.8, 1.15))
    m.beam((.5, -.3, .9), (1.0, -1.15, 2.0), .07, WOOD_L)
    return {"Body": (m, (0, 0, 0), .7)}


@model
def scarecrow():
    m = Kit(83)
    m.beam((0, 0, 0), (0, 0, 2.0), .11, WOOD_D).beam((-.85, 0, 1.45), (.85, 0, 1.52), .09, WOOD_D)
    m.block((0, 0, 1.2), (.55, .34, .8), "#3f68b0", k=3, round_=.35)
    m.block((0, -.02, .98), (.6, .38, .12), "#5b3b26", k=2)
    for s in (-1, 1):
        m.block((s * .5, 0, 1.47), (.62, .27, .27), "#35589a", k=2, round_=.3, R=rot(0, s * 6, 0))
        for i in range(5):
            m.beam((s * .8, 0, 1.47), (s * 1.12, m.rg.normal() * .1, 1.4 + m.rg.normal() * .12), .04, STRAW, segs=1)
        m.block((s * .15, 0, .62), (.26, .28, .6), "#6b5138", k=2, round_=.3)
    m.block((0, 0, 1.9), (.44, .42, .46), "#d8b98a", k=3, round_=.75)
    m.block((-.1, -.21, 1.94), (.08, .05, .08), "#1c1512", k=1).block((.1, -.21, 1.94), (.08, .05, .08), "#1c1512", k=1).block((0, -.21, 1.78), (.22, .05, .04), "#1c1512", k=1)
    m.lathe([(.55, 2.06), (.5, 2.1), (.26, 2.12), (.2, 2.42), (.001, 2.5)], col=STRAW_D, sides=12)
    return {"Body": (m, (0, 0, 0), .6)}


@model
def signpost():
    m = Kit(87)
    m.beam((0, 0, 0), (.04, 0, 2.1), .17, WOOD_D)
    m.beam((-.15, -.1, 1.75), (1.05, -.14, 1.85), .26, WOOD_L, d=.07).beam((.2, -.1, 1.35), (-1.0, -.12, 1.3), .26, WOOD, d=.07)
    for i in range(5):
        a = i * 1.3
        m.rock((math.cos(a) * .3, math.sin(a) * .3, .08), (.2, .17, .15), STONE, sub=2)
    return {"Body": (m, (0, 0, 0), .6)}


# ---------------------------------------------------------------- gold mine
@model
def gold_mine():
    """About 6 wide and 4.5 deep. The way in is 1.9 wide and 2.2 high, at the front (-Y), 2.6 deep."""
    m = Kit(91)
    rg = m.rg
    c = "#857a6b"
    R = [((-2.1, .5, 1.1), (1.25, 1.7, 1.75)), ((2.1, .5, 1.0), (1.25, 1.65, 1.65)), ((0, 1.5, 3.25), (1.9, 1.5, 1.15)), ((-1.25, 1.2, 2.9), (1.2, 1.4, 1.3)), ((1.35, 1.3, 2.7), (1.25, 1.35, 1.25)),
         ((0, 2.6, 1.7), (2.3, .9, 2.1)), ((-2.9, .3, .6), (.8, .9, .9)), ((2.95, .1, .5), (.75, .9, .8)), ((.2, 1.4, 4.1), (1.0, .9, .65)), ((-1.75, -.7, .5), (.55, .55, .75)), ((1.85, -.8, .42), (.5, .5, .6))]
    for p, s in R:
        m.rock(p, s, rgb(c) * rg.uniform(.9, 1.1), sub=3, cuts=18, R=rot(*rg.normal(size=3) * 8), lay=.035)
    sh = Kit(91)
    for p, s in R:
        P, F = ico(2)
        sh.add(P * s * .84 + p, F, rgb(c), ao=False)
    sh.beam((-1.5, -.7, 2.6), (1.5, -.7, 2.6), 1.7, WOOD, d=.2, segs=1)
    arr = m.arrays()
    tree = BVHTree.FromPolygons(arr[0].tolist(), arr[1].tolist())
    # tunnel: dark inside, with a warm light at the end
    m.add([(-1.0, -.7, .02), (1.0, -.7, .02), (1.0, 1.9, .02), (-1.0, 1.9, .02)], [[0, 1, 2, 3]], rgb("#4b3a2a"))
    for s in (-1, 1):
        m.add([(s * 1.02, -.5, 0), (s * 1.02, 1.9, 0), (s * 1.02, 1.9, 2.3), (s * 1.02, -.5, 2.3)], [[0, 1, 2, 3] if s < 0 else [3, 2, 1, 0]], [rgb("#5a4634"), rgb("#2a1f18"), rgb("#1d1511"), rgb("#3a2d22")])
    m.add([(-1.02, 1.85, 0), (1.02, 1.85, 0), (1.02, 1.85, 2.3), (-1.02, 1.85, 2.3)], [[0, 1, 2, 3]], np.c_[np.array([rgb("#c8722a"), rgb("#c8722a"), rgb("#5a2c14"), rgb("#5a2c14")]), [.35, .35, .7, .7]], ao=False)
    # timbers
    for y, w in ((-1.0, .36), (.1, .28), (1.0, .26)):
        for s in (-1, 1):
            m.beam((s * 1.22, y, -.05), (s * 1.08, y, 2.35), w, rgb(WOOD) * rg.uniform(.9, 1.1))
        m.beam((-1.6, y, 2.45), (1.6, y, 2.5), w * 1.1, WOOD)
    for s in (-1, 1):
        m.beam((s * 1.15, -1.02, 1.75), (s * .55, -1.02, 2.35), .2, WOOD_D)
        m.block((s * 1.15, -1.21, 2.42), (.3, .06, .34), IRON, k=1)
        for dz in (-.08, .1):
            m.block((s * 1.15, -1.26, 2.42 + dz), (.07, .05, .07), "#8c8d92", k=1)
    for i in range(9):          # plank roof over the way in
        x = -1.55 + i * .39
        m.beam((x, -1.5 + rg.normal() * .05, 2.62 + rg.normal() * .02), (x + rg.normal() * .04, .2, 2.98), .35, rgb(WOOD_L) * rg.uniform(.7, 1.0), d=.09)
    # lamps
    for s in (-1, 1):
        x = s * 1.55
        m.beam((s * 1.2, -1.15, 2.2), (s * 1.75, -1.3, 2.25), .09, IRON)
        m.tube([(x, -1.27, 2.2), (x, -1.27, 2.0)], [.02], IRON, sides=4)
        m.block((x, -1.27, 1.8), (.22, .22, .3), LAMP, k=1, glow=True)
        m.lathe([(.2, 1.96), (.08, 2.06), (.001, 2.08)], (x, -1.27, 0), IRON, sides=6, smooth=False)
        m.block((x, -1.27, 1.62), (.28, .28, .06), IRON, k=1)
    # rails and cart
    for s in (-1, 1):
        m.beam((s * .42, -3.1, .1), (s * .42, 1.7, .1), .08, "#6f7178", segs=2)
    for i in range(11):
        m.beam((-.68, -3.0 + i * .43, .04), (.68, -3.0 + i * .43 + rg.normal() * .04, .04), .17, WOOD_D, d=.08)
    cy = -2.35
    m.add(*_tub((0, cy, .32), .62, .82, .78, .62), rgb(WOOD), smooth=False)
    for z in (.42, .88):
        for a, b in (((-.7, -.68), (.7, -.68)), ((.7, -.68), (.7, .68)), ((.7, .68), (-.7, .68)), ((-.7, .68), (-.7, -.68))):
            k = .86 if z < .5 else 1.06
            m.beam((a[0] * k, cy + a[1] * k * .8, z), (b[0] * k, cy + b[1] * k * .8, z), .08, IRON, segs=1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.tube([(sx * .38, cy + sy * .4, .24), (sx * .5, cy + sy * .4, .24)], [.19], IRON, sides=10)
    for i in range(20):
        a, r = rg.uniform(0, 6.28), rg.uniform(0, .5)
        nugget(m, (math.cos(a) * r, cy + math.sin(a) * r * .8, .95 + (.5 - r) * .4), rg.uniform(.11, .2))
    # veins of gold in the rock: nuggets where rays from outside hit it
    n = 0
    while n < 60:
        a, z = rg.uniform(math.pi * .95, math.pi * 2.05), rg.uniform(.3, 4.6)
        o = Vector((math.cos(a) * 6, math.sin(a) * 6 + 1, z + rg.uniform(0, 2.5)))
        h = tree.ray_cast(o, (Vector((rg.uniform(-1.5, 1.5), 1.2, z * .8)) - o).normalized())
        if h[0] is None or (abs(h[0].x) < 1.35 and h[0].z < 2.9):
            continue
        for k in range(rg.integers(2, 5)):
            nugget(m, np.array(h[0]) + rg.normal(size=3) * .16, rg.uniform(.09, .24))
            n += 1
    for i in range(9):          # dropped on the way
        nugget(m, (rg.uniform(-1.6, 1.6), rg.uniform(-3.0, -1.4), .05), rg.uniform(.06, .12))
    # tools and a sack
    m.beam((-1.35, -1.75, .02), (-1.5, -1.25, 1.15), .07, WOOD_L)
    m.tube([(-1.8, -1.28, 1.0), (-1.5, -1.26, 1.18), (-1.15, -1.25, 1.02)], [.03, .07, .03], "#8c8d92", sides=5)
    m.block((1.75, -1.75, .32), (.62, .55, .66), "#a98d5e", k=3, round_=.6)
    m.block((1.75, -1.75, .68), (.26, .24, .18), "#8a6f45", k=2, round_=.4)
    for i in range(4):
        nugget(m, (1.4 + i * .1, -2.1 + i * .05, .07), .1)
    return {"Body": (m, (0, 0, 0), .85), "Shadow": (sh, (0, 0, 0), 0)}
def nugget(m, c, s):
    glow = m.rg.random() < .3
    P, F = ico(0)
    P = P * s * m.rg.uniform(.6, 1.2, 3) @ rot(*m.rg.uniform(0, 360, 3)).T
    col = rgb(GOLD_L if glow else GOLD) * m.rg.uniform(.85, 1.1)
    C = np.r_[np.clip(col, 0, 1), .45 if glow else .8]
    m.add(P + np.asarray(c, float), F, C, smooth=False, ao=False)


def _tub(c, w0, w1, h, d):
    c = np.asarray(c, float)
    k = d / w0 * .92
    q = lambda w, z: [c + [x * w, y * w * k, z] for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    P = np.array(q(w0, 0) + q(w1, h) + q(w1 * .9, h) + q(w0 * .9, .1))
    F = [[i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i] for i in range(4)] + [[4 + i, 4 + (i + 1) % 4, 8 + (i + 1) % 4, 8 + i] for i in range(4)]
    F += [[8 + i, 8 + (i + 1) % 4, 12 + (i + 1) % 4, 12 + i] for i in range(4)] + [[12, 13, 14, 15]]
    return P, F


@model
def bones():
    """Leftovers of the horde: ribs, a skull with horns, a few sharpened stakes."""
    m = Kit(95)
    B = "#d9ccab"
    for i in range(4):
        for s in (-1, 1):
            t = np.linspace(0, 1, 5)
            m.tube(np.c_[s * (.05 + .34 * np.sin(t * 2.4)), np.full(5, -.3 + i * .2), .08 + .42 * np.sin(t * 3.0) * (1 - .1 * i)], [.05, .045, .02], B, sides=5)
    m.tube([(0, -.45, .1), (0, .5, .07)], [.06, .04], B, sides=5)
    m.rock((.1, -.75, .17), (.2, .25, .19), B, sub=2, cuts=6)
    for s in (-1, 1):
        m.block((.1 + s * .08, -.96, .2), (.07, .06, .07), "#1a1210", k=1)
        m.tube([(.1 + s * .16, -.7, .28), (.1 + s * .36, -.75, .36), (.1 + s * .42, -.85, .58)], [.055, .045, .01], "#8d7450", sides=5)
    for i in range(3):
        a = .5 + i * .5
        m.tube([(-.75 + i * .1, .2 + i * .22, -.05), (-.95 + i * .06, .1 + i * .3, .95 + .1 * i)], [.07, .06, .005], WOOD_D, sides=5, flat=True)
    return {"Body": (m, (0, 0, 0), .7)}


# ------------------------------------------------------- the other lands
def dead(seed, h, r, col, moss=None, spread=1.0, splits=5, lantern=0):
    """A bare, crooked tree. moss: colour of what hangs from it."""
    m = Kit(seed)
    rg = m.rg
    sh = Kit(seed)
    top = bark(m, h * .55, r, col, (rg.normal() * .5, rg.normal() * .3), roots=4)
    sh.tube(top, [r, r * .5], col, sides=5, cap=False)
    tips = []
    for i in range(splits):
        a = i / splits * 6.283 + rg.uniform(-.4, .4)
        o = top[3 + i % 4]
        L = h * rg.uniform(.38, .55) * spread
        d = np.array([math.cos(a), math.sin(a), 0])
        p = [o, o + d * L * .35 + [0, 0, L * .18], o + d * L * .62 + [0, 0, L * .55], o + d * L * .95 + [0, 0, L * rg.uniform(.5, .95)]]
        m.tube(p, [r * .55, r * .4, r * .24, .02], col, sides=5, sway=.05, cap=False)
        sh.tube(p, [r * .55, r * .3, .04], col, sides=4, cap=False)
        for k in range(3):
            b = p[1 + k % 2] + (p[2 + k % 2] - p[1 + k % 2]) * rg.random()
            e = unit(d * rg.uniform(.2, 1) + rg.normal(size=3) * .6 + [0, 0, .4]) * L * .4
            m.tube([b, b + e * .5 + [0, 0, .05], b + e], [r * .2, r * .12, .01], col, sides=3, sway=.08, cap=False)
            tips.append(b + e * .8)
        tips += p[2:]
    if moss:
        a, b = rgb(moss[0]), rgb(moss[1])
        for t in tips:
            for k in range(7):
                q = t + rg.normal(size=3) * [.22, .22, .06]
                w, L = rg.uniform(.05, .11), rg.uniform(.35, 1.0)
                c = a + (b - a) * rg.random()
                an = rg.uniform(0, 3.14)
                x = np.array([math.cos(an), math.sin(an), 0]) * w
                m.add([q - x, q + x, q + x * .3 - [0, 0, L], q - x * .3 - [0, 0, L]], [[0, 1, 2, 3]], np.array([a * .8, a * .8, c * 1.1, c * 1.1]).clip(0, 1),
                      N=np.repeat([unit([x[1], -x[0], .8])], 4, 0), U=[[.05, .3], [.05, .3], [.45, .7], [.45, .7]], ao=False)
    for i in range(lantern):
        t = tips[i * 3 % len(tips)]
        m.tube([t, t - [0, 0, .5]], [.02], "#2a2620", sides=3)
        m.block(t - [0, 0, .66], (.24, .24, .32), "#b8ff8a", k=1, glow=True)
        m.lathe([(.2, .0), (.06, .12), (.001, .14)], t - [0, 0, .5], IRON, sides=6, smooth=False)
    return {"Body": (m, (0, 0, 0), .7), "Shadow": (sh, (0, 0, 0), 0)}


@model
def dead_a(): return dead(101, 5.0, .26, "#5c5044", ("#4d5f33", "#8fa060"))


@model
def dead_b(): return dead(104, 3.8, .2, "#64574a", ("#4d5f33", "#93a866"), splits=4)


@model
def dead_c(): return dead(107, 4.6, .24, "#2e2826")


@model
def dead_d(): return dead(109, 3.4, .22, "#3a302b", splits=4)


@model
def tree_swamp(): return broad(111, 4.4, 1.9, "#2c3d22", "#77914a", "#574a3c", blobs=9, leaves=1300, size=.34, r=.34, flat=.55)


@model
def old_tree():
    """Landmark of Mirkmoor: a giant crooked tree hung with lanterns."""
    return dead(113, 10.0, .75, "#574b3f", ("#4a5c33", "#9ab068"), spread=1.0, splits=7, lantern=7)


@model
def caps_giant():
    m = Kit(117)
    for x, y, h, r, c in ((0, 0, 2.9, 1.35, "#a8482e"), (1.3, -.5, 1.8, .85, "#b85a34"), (-1.1, -.6, 1.4, .7, "#93402c"), (.4, -1.4, .9, .45, "#c06a3a"), (-.5, 1.0, 2.1, .8, "#a04630")):
        t = np.linspace(0, 1, 5)
        m.tube(np.c_[x + .15 * np.sin(t * 3), np.full(5, y), t * h], [r * .24, r * .17, r * .2], "#cfc3a4", sides=9)
        P = [(r * .18, h - .12 * r), (r * .7, h - .16 * r), (r, h - .2 * r), (r * 1.02, h - .08 * r), (r * .82, h + .28 * r), (r * .45, h + .5 * r), (.001, h + .58 * r)]
        m.lathe(P[:3], (x + .02, y, 0), "#7de0b0", sides=16, glow=True)
        m.lathe(P[2:], (x + .02, y, 0), c, sides=16)
        for i in range(9):
            a, k = m.rg.uniform(0, 6.28), m.rg.uniform(.25, .85)
            z = h + r * (.58 - .5 * k ** 2.6)
            m.block((x + math.cos(a) * k * r, y + math.sin(a) * k * r, z), (r * .24, r * .24, r * .14), "#e8dcb8", k=2, round_=.8)
    return {"Body": (m, (0, 0, 0), .7)}


@model
def tower_sunken():
    """A watch tower that sinks into the bog, leaning, with a light in the last window."""
    m = Kit(119)
    T = Kit(120)
    for row in range(17):
        z = row * .38
        r = 1.6 - .02 * row
        n = 13
        for i in range(n):
            a = (i + .5 * (row % 2)) / n * 6.283
            if row > 11 and math.sin(a * 1.0 + 1) * 3 + 14 < row + T.rg.random():
                continue
            if 7 <= row <= 9 and abs(((a - 4.7 + 3.14) % 6.283) - 3.14) < .3:
                continue
            T.block((math.cos(a) * r, math.sin(a) * r, z), (.76, .44, .37), rgb("#7d8074") * T.rg.uniform(.8, 1.12), R=rot(0, 0, math.degrees(a) + 90), k=2, round_=.28)
    T.lathe([(1.35, -.2), (1.3, 6)], col="#12140f", sides=12)
    T.block((0, -1.25, 3.05), (.75, .1, 1.1), "#e8ff9a", k=1, glow=True)
    T.beam((-1.4, -1.1, 4.4), (1.3, -1.6, 4.1), .2, WOOD_D)
    for i in range(5):
        T.beam((-.9 + i * .4, .2, 5.4 - .3 * i), (-1.3 + i * .5, 1.3, 6.4 - .5 * i), .14, WOOD_D)
    m.join(T, (0, 0, -.7), rot(9, 13, 0))
    for i in range(10):
        a = m.rg.uniform(0, 6.28)
        m.block((math.cos(a) * 2.3, math.sin(a) * 2.2, .1), m.rg.uniform(.35, .7, 3), rgb("#7d8074") * m.rg.uniform(.8, 1.1), R=rot(*m.rg.uniform(0, 90, 3)), k=2)
    return {"Body": (m, (0, 0, 0), .85)}


@model
def reeds_a():
    m = Kit(121)
    for i in range(26):
        a, r = m.rg.uniform(0, 6.28), m.rg.uniform(0, .5)
        o = np.array([math.cos(a) * r, math.sin(a) * r, 0])
        h = m.rg.uniform(.7, 1.5)
        an = m.rg.uniform(0, 3.14)
        x = np.array([math.cos(an), math.sin(an), 0]) * .035
        l = m.rg.normal(size=3) * [.18, .18, 0]
        g = rgb("#6d7a3a") * m.rg.uniform(.7, 1.2)
        m.add([o - x, o + x, o + l + x * .4 + [0, 0, h], o + l - x * .4 + [0, 0, h]], [[0, 1, 2, 3]], np.array([g * .5, g * .5, g, g]), N=np.repeat([[0, -.3, 1.0]], 4, 0), U=[[0, .2], [0, .2], [.3, .6], [.3, .6]], ao=False)
        if i % 4 == 0:
            m.tube([o + l + [0, 0, h - .05], o + l + [0, 0, h + .24]], [.05], "#5b3a22", sides=5, sway=.3)
            m.U[-3][:, 0] = m.U[-2][:, 0] = m.U[-1][:, 0] = .3
    return {"Body": (m, (0, 0, 0), .4)}


@model
def ship_ice():
    """Landmark of Stillwater: a longship caught in the ice, mast broken. About 11 long, bow to +X."""
    m = Kit(123)
    T = Kit(124)
    n = 15
    def rib(t):      # half width, height of the rail, along -1..1
        return 1.75 * (1 - abs(t) ** 2.6) + .06, 1.25 + 1.7 * abs(t) ** 3.2
    for row in range(6):
        k0 = row / 6
        for s in (-1, 1):
            for i in range(n):
                t0, t1 = -1 + 2 * i / n, -1 + 2 * (i + 1) / n
                if (row, s, i) in ((4, -1, 5), (5, -1, 5), (5, -1, 6), (3, -1, 6)):
                    continue
                pts = []
                for t in (t0, t1):
                    w, h = rib(t)
                    a = k0 * 1.25 + .15
                    pts.append(np.array([t * 5.3, s * w * math.sin(min(a * 1.15, 1.571)), h * (.02 + k0 * 1.02)]))
                T.beam(pts[0], pts[1], .34, rgb("#7b5638") * T.rg.uniform(.75, 1.12), d=.1, segs=1)
    for i in range(1, n):
        t = -1 + 2 * i / n
        w, h = rib(t)
        T.beam((t * 5.3, -w * .8, .35), (t * 5.3, w * .8, .35), .16, WOOD_D, segs=1)
    for i in range(9):
        T.beam((-3.6 + i * .8, -1.35, .45), (-3.6 + i * .8, 1.35, .45), .62, rgb("#6a4a30") * T.rg.uniform(.8, 1.1), d=.08, segs=1)
    for s in (-1, 1):       # curled stem and stern
        t = np.linspace(0, 1, 8)
        T.tube(np.c_[s * (5.2 + .7 * np.sin(t * 2.6)), np.zeros(8), 2.6 + 2.1 * t], [.2, .17, .1], "#5a3d26", sides=7)
        T.lathe([(.001, -.2), (.24, -.1), (.24, .1), (.001, .2)], (s * 5.45, 0, 4.7), "#b98a3a", sides=9, R=rot(90, 0, 0))
    T.tube([(0, 0, .3), (.1, .05, 2.4), (.25, .1, 4.1)], [.22, .17, .14], WOOD, sides=8)
    T.beam((.3, .1, 4.0), (2.9, -1.9, 1.2), .2, WOOD)
    T.beam((.9, -2.6, 2.0), (2.4, 1.6, 2.1), .13, WOOD_L)
    for i in range(7):       # rags of the sail
        a, b = np.array([1.0 + i * .2, -2.4 + i * .55, 2.0]), np.array([1.2 + i * .2, -1.85 + i * .55, 2.0])
        L = T.rg.uniform(.6, 1.5)
        T.quad([a, b, b + [.2, 0, -L], a + [.2, 0, -L * T.rg.uniform(.6, 1)]], ("#d8d0bc", "#8c2f2a")[i % 2])
    for i in range(6):       # shields on the rail
        t = -.6 + i * .24
        w, h = rib(t)
        T.lathe([(.001, .1), (.32, .04), (.34, 0), (.001, -.02)], (t * 5.3, -w - .06, h * 1.0), ("#35589a", "#d8d0bc")[i % 2], sides=12, R=rot(90, 0, 0), smooth=False)
    m.join(T, (0, 0, -.25), rot(9, -5, 0))
    for i in range(22):      # ice pressed up around the hull
        a = i / 22 * 6.283
        c = np.array([math.cos(a) * 5.5, math.sin(a) * 2.2, .1])
        m.rock(c, m.rg.uniform((.4, .3, .25), (.95, .6, .7)), "#bfe0ee", sub=2, cuts=10, R=rot(*(m.rg.normal(size=3) * 25)))
    return {"Body": (m, (0, 0, 0), .8)}


@model
def ice_hut():
    m = Kit(127)
    for x, y in ((-.9, -.7), (.9, -.7), (-.9, .7), (.9, .7)):
        m.beam((x, y, 0), (x * .95, y * .95, 1.55), .16, WOOD_D)
    for i in range(6):
        for y in (-.72, .72):
            if y < 0 and i in (2, 3):
                continue
            m.beam((-.85 + i * .34, y, .05), (-.85 + i * .34, y, 1.5), .31, rgb(WOOD) * m.rg.uniform(.8, 1.15), d=.08)
    for i in range(5):
        for x in (-.92, .92):
            m.beam((x, -.6 + i * .3, .05), (x, -.6 + i * .3, 1.55), .28, rgb(WOOD) * m.rg.uniform(.8, 1.15), d=.08)
    for s in (-1, 1):
        for i in range(5):
            m.beam((s * .0, -1.0 + i * .5, 2.22), (s * 1.25, -1.0 + i * .5, 1.4), .48, rgb(WOOD_L) * m.rg.uniform(.7, 1.0), d=.09)
    m.beam((0, -1.3, 2.26), (0, 1.3, 2.26), .2, WOOD_D)
    m.block((0, -.5, .7), (.5, .05, .9), LAMP, k=1, glow=True)
    m.tube([(.55, .3, 1.7), (.55, .3, 2.6)], [.12], IRON, sides=8)
    for i in range(3):       # drying fish
        m.beam((1.5, -.9 + i * .1, 0), (1.5, -.9 + i * .1, .01), .02, WOOD, segs=1)
        m.block((1.35 + i * .28, -1.0, .95), (.1, .06, .42), "#8fa9b8", k=2, round_=.5)
    m.beam((1.1, -1.0, 0), (1.15, -1.0, 1.35), .09, WOOD_D).beam((2.15, -1.0, 0), (2.1, -1.0, 1.35), .09, WOOD_D).beam((1.0, -1.0, 1.25), (2.25, -1.0, 1.25), .07, WOOD_D)
    m.lathe([(.42, .02), (.40, .05), (.001, .03)], (-1.7, -.6, 0), "#123c52", sides=12)
    for i in range(8):
        a = i / 8 * 6.283
        m.rock((-1.7 + math.cos(a) * .5, -.6 + math.sin(a) * .5, .05), (.18, .14, .11), "#d8eef5", sub=2)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def ribs_giant():
    """Landmark of Cinder Pass: the skeleton of something huge, half in the ash. About 11 long, skull to -X."""
    m = Kit(131)
    B = "#d6c8a8"
    x = np.linspace(-3.2, 5.6, 14)
    for i in range(13):
        m.rock((x[i], .1 * math.sin(i), .35 + .5 * math.sin(i / 13 * 3)), (.42, .34, .34), B, sub=2, cuts=8)
        m.tube([(x[i], 0, .7 + .5 * math.sin(i / 13 * 3)), (x[i] + .25, 0, 1.4 + .6 * math.sin(i / 13 * 3))], [.13, .03], B, sides=5)
    for i in range(7):
        k = math.sin((i + 1) / 8 * 3.14)
        for s in (-1, 1):
            t = np.linspace(0, 1, 8 if (i, s) != (3, 1) else 5)
            m.tube(np.c_[-1.9 + i * .82 + .5 * t, s * (.3 + (1.5 + .9 * k) * np.sin(t * 2.5)), .5 + (2.2 + 1.7 * k) * np.sin(t * 2.0 + .1)], [.21, .19, .15, .05], B, sides=7)
    m.rock((-4.6, 0, .95), (1.25, .85, .85), B, cuts=14)
    m.rock((-5.75, 0, .55), (.85, .55, .45), B, cuts=12)
    for s in (-1, 1):
        m.rock((-5.0, s * .62, 1.15), (.3, .18, .27), "#17110f", sub=2, cuts=4)
        t = np.linspace(0, 1, 7)
        m.tube(np.c_[-4.1 + 1.0 * t, s * (.7 + 1.5 * np.sin(t * 1.9)), 1.4 + 1.9 * t ** 1.6], [.3, .24, .15, .03], "#8d7a5a", sides=8)
        for i in range(4):
            m.tube([(-6.3 + i * .25, s * .4, .4), (-6.4 + i * .25, s * .45, -.05)], [.08, .01], "#efe4c8", sides=5)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def fire_cone():
    """A small volcano: a cone of slag with lava in its mouth and down one side."""
    m = Kit(133)
    for ring in range(5):
        n = 11 - ring
        for i in range(n):
            a = (i + .5 * (ring % 2)) / n * 6.283
            r = 2.5 - ring * .42
            m.rock((math.cos(a) * r, math.sin(a) * r, .3 + ring * .62), (.75 - .05 * ring, .6, .6), rgb("#4a4244") * m.rg.uniform(.8, 1.15), sub=3, cuts=14, R=rot(0, 0, math.degrees(a)), lay=.05)
    m.lathe([(.95, 2.95), (.001, 2.8)], col="#ff7a1e", sides=12, glow=True)
    p = [(0, -.7, 3.0), (.1, -1.15, 2.75), (.0, -1.6, 2.1), (.25, -2.2, 1.35), (.1, -2.8, .55), (.3, -3.3, .06)]
    m.tube(p, [.3, .26, .24, .3, .42], "#ff6a18", sides=7)
    m.C[-1][:, 3] = m.C[-2][:, 3] = m.C[-3][:, 3] = 0
    return {"Body": (m, (0, 0, 0), .85)}


@model
def shard_a():
    m = Kit(137)
    for x, y, h, w, t in ((0, 0, 2.8, .5, 6), (.65, .15, 1.9, .38, 20), (-.6, -.1, 1.6, .36, -22), (.2, -.55, 1.1, .3, 8), (-.25, .5, 2.1, .36, -10)):
        P = np.array([(math.cos(a) * w * f, math.sin(a) * w * f * .8, z) for f, z in ((1, -.2), (.86, h * .7), (.0, h)) for a in np.arange(5) / 5 * 6.283])
        F = [[r * 5 + j, r * 5 + (j + 1) % 5, r * 5 + 5 + (j + 1) % 5, r * 5 + 5 + j] for r in range(2) for j in range(5)]
        C = np.repeat([rgb("#3a3440")], len(P), 0) * np.repeat([[.8], [1.1], [1.7]], 5, 0)
        m.add(P @ rot(0, t, 0).T + [x, y, 0], F, C, smooth=False)
    return {"Body": (m, (0, 0, 0), .8)}


RED, HIDE = "#a8281e", "#7a4a2c"


@model
def palisade():
    """Two units of sharpened stakes, lashed together."""
    m = Kit(141)
    for i in range(6):
        x = -.95 + i * .38
        h = m.rg.uniform(1.35, 1.9)
        l = m.rg.normal() * .06
        m.tube([(x, 0, -.1), (x + l, -.05, h - .35), (x + l, -.08, h)], [.17, .16, .01], rgb("#6d4a30") * m.rg.uniform(.75, 1.15), sides=7, flat=True, cap=False)
    m.beam((-1.15, -.17, .6), (1.15, -.17, .66), .11, WOOD_D).beam((-1.15, -.18, 1.05), (1.15, -.18, 1.0), .11, WOOD_D)
    for i in (1, 4):
        m.block((-.95 + i * .38, -.17, .63), (.2, .2, .22), ROPE, k=2)
    m.block((.15, -.24, .98), (.42, .06, .5), RED, k=2, round_=.1)
    return {"Body": (m, (0, 0, 0), .7)}


@model
def totem():
    """Three carved faces, horns and rags: the landmark of Tuskhold."""
    m = Kit(143)
    z = 0
    for i, (h, w, c) in enumerate(((1.7, 1.25, "#74503a"), (1.5, 1.1, "#8a5c3a"), (1.4, .98, "#6d4a34"))):
        m.block((0, 0, z + h / 2), (w, w * .9, h * .98), c, k=4, round_=.22)
        f = -w * .45
        for s in (-1, 1):
            m.block((s * w * .24, f - .03, z + h * .66), (w * .26, .14, h * .17), "#ffb03a", k=1, glow=True)
            m.beam((s * w * .06, f - .1, z + h * .74), (s * w * .46, f - .06, z + h * .88), .15, WOOD_D, segs=1)
            m.tube([(s * w * .3, f - .02, z + h * .2), (s * w * .36, f - .22, z + h * .3), (s * w * .33, f - .24, z + h * .52)], [.1, .08, .01], "#e8dcbc", sides=6)
        m.block((0, f - .1, z + h * .5), (w * .2, .24, h * .22), rgb(c) * 1.15, k=2)
        m.block((0, f - .02, z + h * .24), (w * .62, .12, h * .16), "#1c1210", k=1)
        m.block((0, 0, z + h * .97), (w * 1.1, w * 1.0, .13), WOOD_L, k=2, round_=.1)
        m.block((0, f - .04, z + h * .97), (w * 1.14, .16, .2), RED, k=2, round_=.1)
        z += h
    for s in (-1, 1):
        t = np.linspace(0, 1, 7)
        m.tube(np.c_[s * (.4 + 1.5 * np.sin(t * 1.7)), np.zeros(7), 4.3 + 1.7 * t ** 1.7], [.24, .19, .12, .02], "#d8c8a0", sides=7)
        for i in range(3):
            m.quad([(s * (.6 + i * .35), 0, 4.4 + .1 * i), (s * (.8 + i * .35), 0, 4.45 + .1 * i), (s * (.8 + i * .35), -.1, 3.6), (s * (.62 + i * .35), -.1, 3.75)], RED)
    for i in range(7):
        a = i / 7 * 6.283
        m.rock((math.cos(a) * 1.05, math.sin(a) * 1.0, .12), (.38, .32, .26), STONE_D, sub=2)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def drum_big():
    m = Kit(147)
    m.lathe([(.001, .25), (.95, .25), (1.22, .75), (1.25, 1.2), (1.05, 1.75), (1.0, 1.78)], col="#7c3a26", sides=18)
    m.lathe([(1.08, 1.7), (1.1, 1.8), (1.02, 1.86), (.5, 1.84), (.001, 1.83)], col="#dcc79a", sides=18)
    m.lathe([(.32, 1.862), (.24, 1.865)], col=RED, sides=14)
    for i in range(9):
        a, b = i / 9 * 6.283, (i + .5) / 9 * 6.283
        for q in (a, a + .698):
            m.tube([(math.cos(q) * 1.1, math.sin(q) * 1.1, 1.72), (math.cos(b) * 1.27, math.sin(b) * 1.27, 1.0), (math.cos(b) * 1.0, math.sin(b) * 1.0, .32)], [.03], ROPE, sides=4)
        m.tube([(math.cos(a) * 1.05, math.sin(a) * 1.05, 1.72), (math.cos(a) * 1.35, math.sin(a) * 1.35, 1.95)], [.06, .01], "#e8dcbc", sides=5)
    for i in range(4):
        a = i / 4 * 6.283 + .78
        m.beam((math.cos(a) * 1.2, math.sin(a) * 1.2, 0), (math.cos(a) * .7, math.sin(a) * .7, .6), .2, WOOD_D)
    for s in (-1, 1):
        m.tube([(s * .5, -.2, 1.95), (s * 1.3, .5, 2.1)], [.05], WOOD_L, sides=6)
        m.rock((s * .45, -.25, 1.98), (.18, .18, .15), HIDE, sub=2)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def bone_arch():
    """Two tusks taller than a house, with a skull and rags between them. Walked round, not through."""
    m = Kit(151)
    for s in (-1, 1):
        t = np.linspace(0, 1, 10)
        m.tube(np.c_[s * (2.3 * np.cos(t * 1.35) + .15), .2 * np.sin(t * 5), 5.0 * np.sin(t * 1.45)], [.42, .38, .28, .16, .05], "#dccfac", sides=9)
        for i in range(8):
            a = m.rg.uniform(0, 6.28)
            m.rock((s * 2.4 + math.cos(a) * .55, math.sin(a) * .55, .15), (.36, .32, .28), STONE_D, sub=2)
        for i in range(3):
            m.lathe([(.44 - .03 * i, 0), (.46 - .03 * i, .1), (.42 - .03 * i, .2)], (s * (2.4 - .12 * i), 0, .8 + i * .55), RED if i % 2 else ROPE, sides=10)
    m.tube([(-1.2, 0, 4.2), (0, 0, 3.75), (1.2, 0, 4.2)], [.05], ROPE, sides=5)
    m.rock((0, -.1, 3.45), (.5, .5, .48), "#d6c8a8", sub=3, cuts=10)
    for s in (-1, 1):
        m.block((s * .19, -.52, 3.5), (.17, .12, .17), "#1a1210", k=1)
        m.tube([(s * .4, 0, 3.6), (s * .85, -.05, 3.8), (s * 1.0, -.1, 4.25)], [.12, .09, .01], "#8d7450", sides=6)
        m.quad([(s * .7, 0, 3.9), (s * 1.05, 0, 4.05), (s * 1.0, .05, 3.1), (s * .8, .05, 3.0)], RED)
    return {"Body": (m, (0, 0, 0), .8)}


@model
def war_pen():
    """A round pen of stakes, open to the front, with a beast's bones and a trough in it."""
    m = Kit(161)
    for i in range(19):
        a = -1.05 + (i + .5) / 19 * 4.2
        x, y = math.cos(a + .0) * 2.1, math.sin(a) * 2.1
        h = m.rg.uniform(1.3, 1.9)
        m.tube([(x, y, -.1), (x * 1.05, y * 1.05, h - .3), (x * 1.1, y * 1.1, h)], [.15, .13, .01], rgb("#6d4a30") * m.rg.uniform(.75, 1.15), sides=6, flat=True, cap=False)
    for z in (.6, 1.05):
        a = np.linspace(-1.0, 3.1, 12)
        m.tube(np.c_[np.cos(a) * 1.95, np.sin(a) * 1.95, np.full(12, z)], [.06], WOOD_D, sides=5)
    for s, a in ((1, -1.08), (-1, 3.2)):
        x, y = math.cos(a) * 2.15, math.sin(a) * 2.15
        m.tube([(x, y, -.1), (x, y, 2.4)], [.2, .16], "#5a3a26", sides=7)
        m.rock((x, y - .05, 2.6), (.3, .34, .3), "#d6c8a8", sub=2, cuts=9)
        m.tube([(x + s * .2, y, 2.7), (x + s * .6, y, 2.85), (x + s * .7, y, 3.25)], [.09, .07, .01], "#8d7450", sides=5)
        m.quad([(x - .22, y - .2, 2.2), (x + .22, y - .2, 2.2), (x + .16, y - .26, 1.2), (x - .2, y - .24, 1.4)], RED)
    for i in range(5):
        for s in (-1, 1):
            t = np.linspace(0, 1, 5)
            m.tube(np.c_[-.7 + i * .32 + .1 * t, .3 + s * .5 * np.sin(t * 2.5), .15 + .75 * np.sin(t * 2)], [.06, .05, .02], "#d6c8a8", sides=5)
    m.beam((-.9, -.9, .3), (.5, -1.1, .3), .5, WOOD, d=.4)
    return {"Body": (m, (0, 0, 0), .75)}


@model
def banner_torn():
    """A leaning pole with a cross beam and a rag that storms have torn to strips."""
    m = Kit(163)
    m.tube([(0, 0, -.1), (.06, 0, 1.8), (.02, 0, 3.9)], [.11, .09, .05], "#4a3428", sides=7)
    m.tube([(.02, 0, 3.8), (.02, 0, 4.4)], [.1, .005], IRON, sides=5)
    m.beam((-.95, 0, 3.5), (.95, 0, 3.6), .12, WOOD_D)
    for i in range(6):
        x = -.85 + i * .29
        L = m.rg.uniform(.9, 2.4)
        z = 3.5 + i * .012
        for k in range(3):
            a, b = k / 3, (k + 1) / 3
            f = lambda t: (.34 * t * t + .1 * math.sin(i * 1.7 + t * 4) * t)
            w0, w1 = .15 * (1 - .15 * a), (.15 * (1 - .15 * b) if k < 2 else .03)
            m.quad([(x - w0 + f(a), -.1 - f(a), z - a * L), (x + w0 + f(a), -.1 - f(a), z - a * L), (x + w1 + f(b), -.1 - f(b), z - b * L), (x - w1 + f(b), -.1 - f(b), z - b * L)], rgb(RED) * (1.15 - .3 * a) if i != 3 else rgb("#d8c8a0") * (1 - .3 * a))
    m.rock((0, -.08, 3.62), (.24, .22, .24), "#d6c8a8", sub=2, cuts=8)
    for i in range(4):
        a = i * 1.57 + .4
        m.rock((math.cos(a) * .28, math.sin(a) * .28, .08), (.22, .2, .17), STONE_D, sub=2)
    return {"Body": (m, (0, 0, 0), .6)}


@model
def spire():
    """Black needles of rock, broken by lightning: the high plateau of the last land."""
    m = Kit(167)
    for x, y, h, w, t in ((0, 0, 4.2, .75, 5), (.9, .1, 2.9, .55, 16), (-.8, .1, 2.4, .55, -15), (.35, -.8, 1.5, .5, 8), (-.45, -.75, 1.1, .42, -12), (.1, .8, 3.3, .5, -4)):
        n = 6
        P = np.array([(math.cos(a + z * .12) * w * f, math.sin(a + z * .12) * w * f * .85, z) for f, z in ((1.05, -.2), (.95, h * .35), (.72, h * .72), (.4, h * .93), (.0, h)) for a in np.arange(n) / n * 6.283])
        P += noise(P + x * 9, 1.3)[:, None] * .1
        F = [[r * n + j, r * n + (j + 1) % n, r * n + n + (j + 1) % n, r * n + n + j] for r in range(4) for j in range(n)]
        C = np.repeat([rgb("#77747c")], len(P), 0) * np.repeat([[.6], [.85], [1.0], [1.35], [1.6]], n, 0)
        m.add(P @ rot(0, t, 0).T + [x, y, 0], F, C, smooth=False)
    return {"Body": (m, (0, 0, 0), .85)}


@model
def lantern_post():
    """A crooked pole with a green-gold lamp, along the roads of Mirkmoor."""
    m = Kit(157)
    m.tube([(0, 0, -.1), (.08, .02, 1.1), (-.04, 0, 2.1), (.2, 0, 2.7), (.62, 0, 2.75)], [.12, .1, .08, .06], "#4a3c30", sides=7)
    m.tube([(.6, 0, 2.75), (.6, 0, 2.45)], [.015], "#2a2620", sides=3)
    m.block((.6, 0, 2.2), (.42, .42, .52), "#ffd76a", k=1, glow=True)
    m.lathe([(.27, 0), (.08, .16), (.001, .2)], (.6, 0, 2.41), IRON, sides=6, smooth=False)
    m.lathe([(.001, 0), (.24, .02), (.24, .06), (.001, .07)], (.6, 0, 1.95), IRON, sides=6, smooth=False)
    for i in range(4):
        a = i * 1.57 + .4
        m.rock((math.cos(a) * .22, math.sin(a) * .22, .05), (.16, .14, .12), STONE_D, sub=2)
    return {"Body": (m, (0, 0, 0), .7)}


@model
def fire_bowl():
    m = Kit(153)
    for i in range(3):
        a = i / 3 * 6.283 + .5
        m.tube([(math.cos(a) * .7, math.sin(a) * .7, 0), (math.cos(a) * .2, math.sin(a) * .2, .95), (-math.cos(a) * .15, -math.sin(a) * .15, 1.35)], [.09, .07, .05], WOOD_D, sides=6)
    m.lathe([(.001, .85), (.4, .92), (.62, 1.2), (.66, 1.32), (.55, 1.26), (.001, 1.15)], col=IRON, sides=12)
    flame(m, (0, 0, 1.15), 1.5)
    return {"Body": (m, (0, 0, 0), .7)}


# ================================================================== contact sheet
def sheet(path, names):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    x = 0.0
    mat = bpy.data.materials.new("v")
    mat.use_nodes = True
    nt = mat.node_tree
    at = nt.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Color"
    g = nt.nodes.new("ShaderNodeGamma")
    g.inputs[1].default_value = 2.2
    bs = nt.nodes["Principled BSDF"]
    bs.inputs["Roughness"].default_value = .9
    nt.links.new(at.outputs[0], g.inputs[0])
    nt.links.new(g.outputs[0], bs.inputs["Base Color"])
    n = len(names)
    cols = math.ceil(math.sqrt(n * 1.6))
    cell = 9.0
    for i, name in enumerate(names):
        parts = MODELS[name]()
        big = max(np.ptp(np.concatenate(m.P), 0).max() for m, _, _ in parts.values())
        for m, _, k in parts.values():
            ob = build_object(name, shade(m, k))
            ob.data.materials.append(mat)
            ob.location = ((i % cols) * cell, -(i // cols) * cell * 1.0, 0)
            ob.scale = [7.0 / big] * 3
    rows = math.ceil(n / cols)
    bpy.ops.mesh.primitive_plane_add(size=400)
    gm = bpy.data.materials.new("g")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.12, .16, .06, 1)
    bpy.context.object.data.materials.append(gm)
    sun = bpy.data.lights.new("s", "SUN")
    sun.energy = 4
    sun.color = (1, .9, .75)
    so = bpy.data.objects.new("s", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(-60))
    sc.collection.objects.link(so)
    wd = bpy.data.worlds.new("w")
    wd.use_nodes = True
    wd.node_tree.nodes["Background"].inputs[0].default_value = (.45, .55, .75, 1)
    sc.world = wd
    sc.view_settings.view_transform = "Standard"
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    w, h = cols * cell, rows * cell * .83 + 5
    cam.ortho_scale = max(w, h * 1.78)
    co = bpy.data.objects.new("c", cam)
    mid = Vector(((cols - 1) * cell / 2, -(rows - 1) * cell / 2, 2.0))
    d = Vector((0, -math.cos(math.radians(56)), math.sin(math.radians(56))))
    co.location = mid + d * 60
    co.rotation_euler = (math.radians(34), 0, 0)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.resolution_x, sc.render.resolution_y = 2000, 1125
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    pic = [a[6:] for a in args if a.startswith("sheet=")]
    names = [a for a in args if "=" not in a] or list(MODELS)
    for nm in names:
        save(nm, MODELS[nm]())
    if pic:
        sheet(pic[0], names)
