"""Builds every game model with Blender and exports them as .glb files.

Run:  python tools/build_models.py            (with the `bpy` module installed)
  or: blender -b -P tools/build_models.py

Models face +Y in Blender, which is -Z (forward) in Godot. Colours are vertex
colours; faces use one of two materials, "Body" (lit) or "Glow" (unlit). Named
parts (Turret, LegL, Rotor, ...) stay separate objects so the game can animate them.
"""
import math
import os
import random

import bpy  # must come first: it provides bmesh and mathutils
import bmesh
from mathutils import Euler, Matrix, Vector

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models")

# --- palette (sRGB hex) ---
HULL, HULL_D, STEEL, DARK = "#d9dde3", "#8d97a6", "#56606f", "#252b35"
TEAM, TEAM_D = "#ff8a2b", "#b9541a"
CYAN, AMBER, GREEN = "#6ff2ff", "#ffc04d", "#7dffa0"
CHIT, CHIT_D, CHIT_L, FLESH = "#4b2a5e", "#26142f", "#7a4a8c", "#a8456b"
BONE, ACID, MAGENTA = "#dbc9a8", "#b6ff3c", "#ff4fb0"


def rgb(h, k=1.0):
    h = h.lstrip("#")
    out = []
    for i in (0, 2, 4):
        c = int(h[i:i + 2], 16) / 255
        c = c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        out.append(min(1.0, c * k))
    return (*out, 1.0)


class Part:
    """One exported object. Coordinates are in model space; pivot becomes the origin."""

    def __init__(self, name, pivot=(0, 0, 0)):
        self.name, self.pivot = name, Vector(pivot)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")

    def _finish(self, geom_faces, mat, col, glow, shade=0.0, smooth=False):
        verts = {v for f in geom_faces for v in f.verts}
        for v in verts:
            v.co = mat @ v.co
        zs = [v.co.z for v in verts]
        lo, hi = min(zs), max(zs)
        for f in geom_faces:
            f.material_index = 1 if glow else 0
            f.smooth = smooth
            for l in f.loops:
                k = 1.0
                if not glow and hi > lo:
                    k = 0.72 + 0.28 * (l.vert.co.z - lo) / (hi - lo)
                c = rgb(col, k)
                l[self.col] = c

    def _new(self, op, **kw):
        before = set(self.bm.faces)
        op(self.bm, **kw)
        return [f for f in self.bm.faces if f not in before]

    def box(self, c, s, col, rot=(0, 0, 0), bevel=0.06, taper=1.0, glow=False):
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            if v.co.z > 0:
                v.co.x *= taper
                v.co.y *= taper
            v.co.x *= s[0]
            v.co.y *= s[1]
            v.co.z *= s[2]
        if bevel > 0:
            bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=min(bevel, min(s) * 0.3),
                            segments=1, affect="EDGES")
        self._merge(tmp, c, rot, col, glow)
        return self

    def cyl(self, c, r1, r2, h, col, rot=(0, 0, 0), segs=12, glow=False, bevel=0.0):
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, segments=segs, radius1=r1,
                              radius2=max(r2, 0.001), depth=h)
        if bevel > 0:
            edges = [e for e in tmp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-5]
            bmesh.ops.bevel(tmp, geom=edges, offset=bevel, segments=1, affect="EDGES")
        self._merge(tmp, c, rot, col, glow)
        return self

    def ball(self, c, s, col, rot=(0, 0, 0), sub=2, glow=False, noise=0.0, seed=0, smooth=False):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1.0)
        rnd = random.Random(seed)
        s = (s, s, s) if isinstance(s, (int, float)) else s
        for v in tmp.verts:
            k = 1 + rnd.uniform(-noise, noise)
            v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2])) * k
        self._merge(tmp, c, rot, col, glow, smooth)
        return self

    def tube(self, pts, radii, col, segs=7, glow=False):
        """Tapered tube through points: legs, tusks, tendrils, pipes."""
        tmp = bmesh.new()
        pts = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            q = d.to_track_quat("Z", "Y")
            rings.append([tmp.verts.new(p + q @ Vector((math.cos(a) * radii[i], math.sin(a) * radii[i], 0)))
                          for a in [2 * math.pi * k / segs for k in range(segs)]])
        for a, b in zip(rings, rings[1:]):
            for k in range(segs):
                tmp.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
        tmp.faces.new(list(reversed(rings[0])))
        tmp.faces.new(rings[-1])
        self._merge(tmp, (0, 0, 0), (0, 0, 0), col, glow)
        return self

    def _merge(self, tmp, c, rot, col, glow, smooth=False):
        mat = Matrix.Translation(Vector(c) - self.pivot) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        me = bpy.data.meshes.new("tmp")
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        tmp.to_mesh(me)
        tmp.free()
        n = len(self.bm.faces)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        self.bm.faces.ensure_lookup_table()
        self._finish(self.bm.faces[n:], mat, col, glow, smooth=smooth)

    def mirror_x(self, fn):
        for sx in (-1, 1):
            fn(sx)
        return self


def export(name, parts):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = []
    for m in ("Body", "Glow"):
        mat = bpy.data.materials.new(m)
        mats.append(mat)
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    tris = 0
    for p in parts:
        me = bpy.data.meshes.new(p.name)
        for m in mats:
            me.materials.append(m)
        p.bm.to_mesh(me)
        p.bm.free()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        me.color_attributes.active_color = me.color_attributes["Color"]
        ob = bpy.data.objects.new(p.name, me)
        ob.location = p.pivot
        ob.parent = root
        bpy.context.scene.collection.objects.link(ob)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              export_vertex_color="NAME", export_vertex_color_name="Color",
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False, export_yup=True, export_animations=False)
    print(f"{name}: {tris} tris, {len(parts)} parts")


# ---------------------------------------------------------------- player units
def worker():
    b = Part("Body")
    b.box((0, -.05, .62), (.8, 1.0, .5), TEAM, bevel=.12, taper=.85)
    b.box((0, .3, .85), (.56, .42, .34), DARK, bevel=.08, taper=.8)
    b.box((0, .5, .86), (.42, .06, .16), CYAN, bevel=0, glow=True)
    b.box((0, -.5, .78), (.6, .3, .5), HULL_D, bevel=.06)
    b.cyl((.2, -.55, 1.1), .07, .07, .3, STEEL, segs=8)
    for sx in (-1, 1):
        b.box((sx * .5, 0, .3), (.24, 1.15, .42), DARK, bevel=.1)
        b.box((sx * .5, 0, .3), (.27, .75, .2), STEEL, bevel=.05)
    arm = Part("Tool", (0, .45, .6))
    arm.box((0, .7, .55), (.14, .5, .14), STEEL, bevel=.03)
    arm.cyl((0, 1.05, .5), .17, .02, .36, HULL, rot=(-90, 0, 0), segs=8)
    cargo = Part("Cargo", (0, -.45, 1.0))
    cargo.ball((0, -.45, 1.12), (.26, .24, .24), CYAN, sub=1, noise=.2, seed=3, glow=True)
    return [b, arm, cargo]


def leg(name, x, z, col, foot):
    p = Part(name, (x, 0, z))
    p.box((x, 0, z * .68), (.2, .24, z * .55), col, bevel=.05)
    p.box((x, .04, z * .25), (.24, .3, z * .5), foot, bevel=.06, taper=.85)
    p.box((x, .1, .07), (.26, .44, .14), DARK, bevel=.04)
    return p


def trooper():
    b = Part("Body")
    b.box((0, 0, 1.02), (.58, .42, .52), HULL, bevel=.1)
    b.box((0, .2, 1.05), (.36, .1, .3), TEAM, bevel=.03)
    b.box((0, 0, .74), (.4, .32, .16), DARK, bevel=.04)
    b.box((0, -.3, 1.06), (.46, .26, .5), STEEL, bevel=.06)
    for sx in (-1, 1):
        b.ball((sx * .42, 0, 1.2), (.24, .25, .2), TEAM, sub=1)
        b.box((sx * .42, .1, .93), (.17, .2, .36), HULL_D, rot=(25, 0, 0), bevel=.04)
        b.cyl((sx * .15, -.4, 1.3), .06, .04, .2, DARK, segs=6)
    b.ball((0, .02, 1.45), (.21, .23, .23), HULL, sub=2)
    b.box((0, .2, 1.45), (.3, .08, .12), AMBER, bevel=.02, glow=True)
    gun = Part("Gun", (.3, .1, 1.0))
    gun.box((.25, .42, .96), (.15, .8, .2), DARK, bevel=.03)
    gun.box((.25, .3, 1.1), (.08, .34, .1), STEEL, bevel=.02)
    gun.cyl((.25, .95, .97), .05, .05, .3, STEEL, rot=(90, 0, 0), segs=8)
    return [b, gun, leg("LegL", -.17, .72, HULL_D, HULL), leg("LegR", .17, .72, HULL_D, HULL)]


def mender():
    b = Part("Body")
    b.box((0, 0, 1.0), (.5, .4, .52), HULL, bevel=.12)
    b.box((0, .21, 1.05), (.1, .04, .28), GREEN, bevel=0, glow=True)
    b.box((0, .21, 1.05), (.28, .04, .1), GREEN, bevel=0, glow=True)
    b.box((0, 0, .74), (.4, .32, .16), DARK, bevel=.04)
    b.cyl((0, -.32, 1.1), .2, .2, .62, "#3f8f6a", segs=10, bevel=.05)
    b.cyl((0, -.32, 1.44), .13, .13, .08, GREEN, segs=10, glow=True)
    for sx in (-1, 1):
        b.ball((sx * .36, 0, 1.18), (.2, .22, .17), "#3f8f6a", sub=1)
        b.box((sx * .38, .14, .94), (.14, .2, .34), HULL_D, rot=(30, 0, 0), bevel=.04)
    b.ball((0, .02, 1.42), (.2, .22, .22), HULL, sub=2)
    b.box((0, .19, 1.42), (.26, .08, .11), GREEN, bevel=.02, glow=True)
    gun = Part("Gun", (.3, .1, 1.0))
    gun.box((.28, .36, .92), (.17, .4, .2), HULL, bevel=.05)
    gun.ball((.28, .6, .93), .11, GREEN, sub=1, glow=True)
    return [b, gun, leg("LegL", -.16, .72, HULL_D, "#3f8f6a"), leg("LegR", .16, .72, HULL_D, "#3f8f6a")]


def crawler():
    b = Part("Body")
    b.box((0, 0, .62), (1.2, 1.9, .44), HULL, bevel=.12, taper=.86)
    b.box((0, .82, .66), (.9, .3, .24), TEAM, rot=(-20, 0, 0), bevel=.05)
    b.box((0, -.86, .74), (.8, .26, .3), DARK, bevel=.05)
    for sx in (-1, 1):
        b.box((sx * .74, 0, .38), (.4, 2.2, .66), DARK, bevel=.18)
        b.box((sx * .76, 0, .66), (.44, 1.5, .12), TEAM, bevel=.04)
        for y in (-.7, -.23, .23, .7):
            b.cyl((sx * .95, y, .34), .2, .2, .08, STEEL, rot=(0, 90, 0), segs=10)
        b.box((sx * .3, -1.0, .72), (.16, .05, .1), AMBER, bevel=0, glow=True)
    t = Part("Turret", (0, -.1, .85))
    t.cyl((0, -.1, .9), .5, .46, .14, STEEL, segs=14)
    t.box((0, -.12, 1.16), (.86, 1.0, .44), HULL, bevel=.12, taper=.8)
    t.box((0, -.55, 1.2), (.62, .3, .34), TEAM, bevel=.05)
    t.box((.26, .3, 1.28), (.16, .1, .1), CYAN, bevel=0, glow=True)
    t.box((0, .5, 1.14), (.34, .3, .3), STEEL, bevel=.06)
    t.cyl((0, 1.15, 1.15), .11, .09, 1.3, DARK, rot=(-90, 0, 0), segs=10)
    t.cyl((0, 1.78, 1.15), .15, .15, .22, STEEL, rot=(-90, 0, 0), segs=10)
    s = Part("Struts", (0, 0, .5))
    for sx in (-1, 1):
        for sy in (-1, 1):
            s.box((sx * 1.15, sy * .75, .35), (.7, .18, .16), STEEL, rot=(0, sx * 28, 0), bevel=.03)
            s.cyl((sx * 1.42, sy * .75, .1), .2, .16, .16, TEAM, segs=8)
    return [b, t, s]


def gunship():
    b = Part("Body")
    b.box((0, .1, .5), (.62, 1.7, .46), HULL, bevel=.16, taper=.8)
    b.ball((0, .82, .56), (.27, .5, .24), DARK, sub=2)
    b.ball((0, .95, .62), (.2, .34, .18), CYAN, sub=2, glow=True)
    b.box((0, -.75, .62), (.34, .7, .3), HULL_D, bevel=.08)
    b.box((0, -1.05, .95), (.08, .4, .5), TEAM, rot=(-22, 0, 0), bevel=.02)
    for sx in (-1, 1):
        b.box((sx * .7, .0, .56), (.95, .62, .1), TEAM, rot=(0, sx * 6, 0), bevel=.03)
        b.box((sx * .62, .32, .38), (.2, .56, .18), DARK, bevel=.04)
        b.cyl((sx * .62, .68, .38), .05, .05, .3, STEEL, rot=(90, 0, 0), segs=8)
        b.cyl((sx * 1.2, 0, .56), .4, .4, .22, HULL, segs=16, bevel=.04)
        b.cyl((sx * 1.2, 0, .44), .3, .24, .06, CYAN, segs=16, glow=True)
    parts = [b]
    for n, sx in (("RotorL", -1), ("RotorR", 1)):
        r = Part(n, (sx * 1.2, 0, .7))
        r.cyl((sx * 1.2, 0, .7), .08, .08, .1, DARK, segs=8)
        for a in (0, 60, 120):
            r.box((sx * 1.2, 0, .7), (.72, .1, .03), STEEL, rot=(0, 0, a), bevel=0)
        parts.append(r)
    return parts


# ------------------------------------------------------------ player buildings
def legs4(b, x, y, h=.5):
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * x, sy * y, h * .55), (.42, .42, h * 1.1), STEEL, bevel=.08)
            b.cyl((sx * x, sy * y, .08), .38, .32, .16, DARK, segs=8)
            b.cyl((sx * x * .72, sy * y * .72, .3), .3, .22, .3, DARK, segs=10)


def core():
    b = Part("Body")
    legs4(b, 2.0, 2.0)
    b.cyl((0, 0, .85), 2.35, 2.45, .7, HULL_D, segs=8, rot=(0, 0, 22.5), bevel=.12)
    b.cyl((0, 0, 1.55), 2.3, 1.7, .8, HULL, segs=8, rot=(0, 0, 22.5), bevel=.1)
    b.cyl((0, 0, 1.2), 2.42, 2.42, .12, TEAM, segs=8, rot=(0, 0, 22.5))
    b.cyl((0, 0, 2.3), 1.25, 1.05, .8, HULL, segs=8, rot=(0, 0, 22.5), bevel=.1)
    b.cyl((0, 0, 2.42), 1.2, 1.12, .22, AMBER, segs=8, rot=(0, 0, 22.5), glow=True)
    b.cyl((0, 0, 2.85), .9, .6, .35, TEAM, segs=8, rot=(0, 0, 22.5), bevel=.06)
    b.box((0, 2.25, .75), (1.5, .5, .95), DARK, bevel=.08)
    b.box((0, 2.5, .72), (1.1, .06, .62), AMBER, bevel=0, glow=True)
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        b.cyl((math.cos(r) * 1.95, math.sin(r) * 1.95, 1.55), .36, .3, 1.0, STEEL, segs=10, bevel=.06)
        b.cyl((math.cos(r) * 1.95, math.sin(r) * 1.95, 2.1), .2, .2, .12, CYAN, segs=10, glow=True)
    d = Part("Spin", (0, 0, 3.1))
    d.cyl((0, 0, 3.15), .12, .12, .4, STEEL, segs=8)
    d.box((0, 0, 3.42), (1.5, .34, .16), HULL, bevel=.05)
    d.box((.72, 0, 3.46), (.12, .3, .2), CYAN, bevel=0, glow=True)
    return [b, d]


def barracks():
    b = Part("Body")
    legs4(b, 1.55, 1.45, .4)
    b.box((0, 0, .95), (3.6, 3.2, 1.1), HULL, bevel=.18, taper=.92)
    b.box((0, 0, .62), (3.72, 3.32, .14), TEAM, bevel=.03)
    b.box((-.7, -.3, 1.85), (1.8, 2.2, .8), HULL_D, bevel=.14, taper=.88)
    b.box((-.7, .8, 1.9), (1.1, .1, .2), AMBER, bevel=0, glow=True)
    b.box((1.0, 0, 1.62), (1.1, 2.4, .26), TEAM, bevel=.06)
    b.box((.85, 1.62, .78), (1.2, .3, .95), DARK, bevel=.06)
    b.box((.85, 1.78, .72), (.86, .06, .66), CYAN, bevel=0, glow=True)
    for y in (-.8, 0, .8):
        b.cyl((1.1, y, 1.85), .24, .24, .3, STEEL, segs=10, bevel=.04)
    b.cyl((-1.3, -1.1, 2.9), .05, .03, 1.5, STEEL, segs=6)
    b.ball((-1.3, -1.1, 3.65), .1, AMBER, sub=1, glow=True)
    return [b]


def foundry():
    b = Part("Body")
    legs4(b, 1.55, 1.5, .4)
    b.box((0, 0, .9), (3.7, 3.4, 1.0), HULL_D, bevel=.16)
    b.box((0, 0, .55), (3.8, 3.5, .14), TEAM, bevel=.03)
    b.box((0, .35, 1.75), (2.6, 2.4, .9), HULL, bevel=.2, taper=.8)
    b.box((0, 1.72, 1.0), (2.2, .24, 1.3), DARK, bevel=.05)
    for i in range(4):
        b.box((0, 1.86, .55 + i * .3), (1.9, .05, .1), AMBER, bevel=0, glow=True)
    for x in (-1.2, 1.2):
        b.cyl((x, -1.2, 2.0), .42, .32, 1.8, STEEL, segs=12, bevel=.06)
        b.cyl((x, -1.2, 2.72), .36, .35, .16, TEAM, segs=12)
        b.cyl((x, -1.2, 2.92), .24, .24, .06, AMBER, segs=12, glow=True)
    d = Part("Spin", (0, .3, 2.3))
    d.cyl((0, .3, 2.4), .2, .2, .4, STEEL, segs=8)
    d.box((0, .8, 2.62), (.26, 1.9, .2), TEAM, bevel=.04)
    d.box((0, 1.6, 2.4), (.12, .12, .35), DARK, bevel=.02)
    return [b, d]


def habitat():
    b = Part("Body")
    b.box((0, 0, .22), (1.9, 1.9, .34), STEEL, bevel=.1)
    b.cyl((0, 0, .7), .86, .86, .7, HULL, segs=16, bevel=.08)
    b.cyl((0, 0, .72), .89, .89, .14, TEAM, segs=16)
    b.ball((0, 0, 1.02), (.78, .78, .6), HULL_D, sub=2)
    b.cyl((0, 0, 1.4), .34, .28, .3, AMBER, segs=12, glow=True)
    b.cyl((0, 0, 1.58), .36, .3, .1, HULL, segs=12)
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        b.box((math.cos(r) * .92, math.sin(r) * .92, .5), (.24, .24, .85), DARK, rot=(0, 0, a), bevel=.05)
    return [b]


def turret():
    b = Part("Body")
    b.box((0, 0, .2), (1.8, 1.8, .36), STEEL, bevel=.14)
    b.cyl((0, 0, .75), .62, .42, .9, HULL, segs=10, bevel=.08)
    b.cyl((0, 0, .55), .62, .62, .12, TEAM, segs=10)
    t = Part("Turret", (0, 0, 1.25))
    t.ball((0, 0, 1.45), (.5, .56, .42), HULL, sub=2)
    t.box((0, -.42, 1.5), (.5, .4, .4), TEAM, bevel=.07)
    t.box((0, .48, 1.62), (.24, .1, .1), AMBER, bevel=0, glow=True)
    for sx in (-1, 1):
        t.box((sx * .46, .1, 1.42), (.24, .6, .3), DARK, bevel=.05)
        t.cyl((sx * .46, .75, 1.42), .08, .07, .9, STEEL, rot=(-90, 0, 0), segs=8)
    return [b, t]


# ---------------------------------------------------------------------- enemy
def bug_leg(name, x, y, out, z=.5, r=.07, col=CHIT, fwd=0.0):
    sx = 1 if x > 0 else -1
    p = Part(name, (x, y, z))
    p.tube([(x, y, z), (x + sx * out * .5, y + fwd * .5, z + out * .45), (x + sx * out, y + fwd, .02)],
           [r, r * 1.15, r * .25], col, segs=6)
    return p


def skitter():
    b = Part("Body")
    b.ball((0, -.32, .5), (.32, .46, .28), CHIT, sub=2, noise=.05, seed=1)
    b.ball((0, .2, .5), (.26, .32, .23), CHIT_L, sub=2, noise=.05, seed=2)
    b.ball((0, .52, .52), (.18, .22, .16), CHIT_D, sub=1)
    for i in range(3):
        b.cyl((0, -.55 + i * .28, .78), .07, 0, .28, BONE, rot=(30, 0, 0), segs=5)
    for sx in (-1, 1):
        b.ball((sx * .1, .68, .58), .055, MAGENTA, sub=1, glow=True)
        b.tube([(sx * .12, .6, .45), (sx * .3, .9, .5), (sx * .1, 1.15, .42)], [.06, .05, .01], BONE, segs=5)
    return [b, bug_leg("LegL", -.2, .15, .5, fwd=.25), bug_leg("LegR", .2, .15, .5, fwd=.25),
            bug_leg("LegL2", -.22, -.2, .55, fwd=-.25), bug_leg("LegR2", .22, -.2, .55, fwd=-.25)]


def spitter():
    b = Part("Body")
    b.ball((0, -.3, .72), (.44, .56, .42), CHIT, sub=2, noise=.05, seed=4)
    b.ball((0, -.42, .95), (.3, .34, .28), ACID, sub=2, glow=True)
    for y in (-.62, -.36, -.1):
        b.tube([(-.34, y, .8), (0, y, 1.26), (.34, y, .8)], [.05, .06, .05], CHIT_D, segs=5)
    b.tube([(0, .1, .75), (0, .42, 1.15), (0, .72, 1.25)], [.24, .17, .14], CHIT_L, segs=8)
    b.ball((0, .82, 1.25), (.2, .28, .17), CHIT_D, sub=1)
    b.ball((0, 1.05, 1.2), (.09, .1, .07), ACID, sub=1, glow=True)
    for sx in (-1, 1):
        b.ball((sx * .13, .92, 1.36), .05, ACID, sub=1, glow=True)
        b.cyl((sx * .2, .62, 1.4), .07, 0, .4, BONE, rot=(40, sx * 20, 0), segs=5)
    return [b, bug_leg("LegL", -.3, .15, .5, .6, .09, fwd=.2), bug_leg("LegR", .3, .15, .5, .6, .09, fwd=.2),
            bug_leg("LegL2", -.32, -.4, .55, .6, .09, fwd=-.2), bug_leg("LegR2", .32, -.4, .55, .6, .09, fwd=-.2)]


def brute():
    b = Part("Body")
    b.ball((0, -.2, 1.15), (.85, 1.05, .75), CHIT, sub=2, noise=.05, seed=6)
    b.ball((0, .05, 1.5), (.95, .8, .5), CHIT_D, sub=2, noise=.06, seed=7)
    b.ball((0, .85, 1.1), (.46, .48, .42), CHIT_L, sub=2, noise=.04, seed=8)
    b.box((0, 1.2, 1.28), (.62, .26, .26), BONE, rot=(-25, 0, 0), bevel=.07)
    for i, x in enumerate((-.55, 0, .55)):
        b.cyl((x, -.2, 2.05), .16, 0, .6, BONE, rot=(25, x * 40, 0), segs=6)
        b.cyl((x * .8, -.75, 1.8), .14, 0, .5, BONE, rot=(45, x * 40, 0), segs=6)
    for sx in (-1, 1):
        b.ball((sx * .2, 1.22, 1.06), .07, MAGENTA, sub=1, glow=True)
        b.tube([(sx * .35, 1.0, .95), (sx * .62, 1.5, .85), (sx * .4, 1.95, 1.15)], [.15, .12, .02], BONE, segs=6)
        b.box((sx * .6, .1, 1.25), (.06, .5, .1), MAGENTA, rot=(0, sx * 35, 0), bevel=0, glow=True)
    parts = [b]
    for n, x, y in (("LegL", -.65, .45), ("LegR", .65, .45), ("LegL2", -.65, -.65), ("LegR2", .65, -.65)):
        p = Part(n, (x, y, .95))
        p.tube([(x, y, 1.0), (x * 1.25, y, .5), (x * 1.2, y + .05, .05)], [.3, .22, .26], CHIT, segs=8)
        p.ball((x * 1.2, y + .15, .1), (.26, .3, .12), CHIT_D, sub=1)
        parts.append(p)
    return parts


def wasp():
    b = Part("Body")
    b.ball((0, .15, .5), (.3, .4, .28), CHIT, sub=2, noise=.04, seed=9)
    b.tube([(0, -.1, .5), (0, -.6, .48), (0, -1.0, .25), (0, -1.15, -.05)], [.22, .26, .15, .02], CHIT_L, segs=8)
    b.ball((0, -.6, .52), (.2, .24, .2), ACID, sub=1, glow=True)
    b.ball((0, .6, .52), (.2, .22, .18), CHIT_D, sub=1)
    for sx in (-1, 1):
        b.ball((sx * .12, .76, .58), .07, MAGENTA, sub=1, glow=True)
        b.tube([(sx * .1, .7, .42), (sx * .2, .9, .25), (sx * .06, 1.0, .1)], [.05, .04, .01], BONE, segs=5)
    parts = [b]
    for n, sx in (("WingL", -1), ("WingR", 1)):
        w = Part(n, (sx * .18, .15, .72))
        w.box((sx * .85, .1, .74), (1.35, .42, .03), "#c78bd6", rot=(0, 0, sx * 12), bevel=0, taper=.8)
        w.box((sx * .7, -.28, .72), (.95, .3, .03), CHIT_L, rot=(0, 0, sx * -22), bevel=0, taper=.8)
        w.tube([(sx * .18, .15, .74), (sx * 1.5, .42, .77)], [.05, .015], CHIT_D, segs=5)
        parts.append(w)
    return parts


def gatherer():
    b = Part("Body")
    b.ball((0, -.05, .5), (.42, .55, .34), FLESH, sub=2, noise=.05, seed=11)
    b.ball((0, -.15, .7), (.38, .46, .24), CHIT, sub=2, noise=.05, seed=12)
    b.ball((0, .5, .44), (.2, .2, .18), CHIT_D, sub=1)
    for sx in (-1, 1):
        b.ball((sx * .1, .64, .5), .05, MAGENTA, sub=1, glow=True)
        b.tube([(sx * .2, .45, .4), (sx * .34, .8, .35), (sx * .1, .98, .25)], [.08, .06, .02], BONE, segs=5)
    cargo = Part("Cargo", (0, -.2, .9))
    cargo.ball((0, -.2, 1.0), .22, CYAN, sub=1, noise=.2, seed=3, glow=True)
    return [b, cargo, bug_leg("LegL", -.3, .2, .35, .4, .07), bug_leg("LegR", .3, .2, .35, .4, .07),
            bug_leg("LegL2", -.3, -.3, .35, .4, .07), bug_leg("LegR2", .3, -.3, .35, .4, .07)]


def courier():
    """The enemy that walks out to buy chests: a beetle with a sack of credits."""
    b = Part("Body")
    b.ball((0, 0, .75), (.5, .72, .4), CHIT_L, sub=2, noise=.04, seed=14)
    b.ball((0, .74, .72), (.28, .3, .24), CHIT_D, sub=1)
    b.ball((0, -.2, 1.25), (.52, .56, .46), "#8a6a2f", sub=2, noise=.07, seed=15)
    b.tube([(-.3, -.2, 1.62), (0, -.2, 1.72), (.3, -.2, 1.62)], [.07, .1, .07], BONE, segs=6)
    for i, (x, y) in enumerate(((0, .12), (.2, -.05), (-.2, 0), (.05, -.45))):
        b.cyl((x, y, 1.68), .13, .13, .05, AMBER, rot=(20 * i, 15, 0), segs=10, glow=True)
    for sx in (-1, 1):
        b.ball((sx * .14, .95, .82), .07, AMBER, sub=1, glow=True)
        b.tube([(sx * .1, .9, .9), (sx * .3, 1.2, 1.3), (sx * .45, 1.3, 1.25)], [.04, .03, .02], BONE, segs=5)
    return [b, bug_leg("LegL", -.4, .35, .5, .65, .09, fwd=.2), bug_leg("LegR", .4, .35, .5, .65, .09, fwd=.2),
            bug_leg("LegL2", -.4, -.4, .5, .65, .09, fwd=-.2), bug_leg("LegR2", .4, -.4, .5, .65, .09, fwd=-.2)]


def heart():
    b = Part("Body")
    b.ball((0, 0, .1), (2.6, 2.6, .55), CHIT_D, sub=3, noise=.06, seed=20)
    for i in range(7):
        a = 2 * math.pi * i / 7
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * 2.5, s * 2.5, .1), (c * 2.1, s * 2.1, 1.4), (c * 1.3, s * 1.3, 2.7), (c * .5, s * .5, 3.5)],
               [.42, .34, .24, .05], CHIT, segs=7)
        b.cyl((c * 2.25, s * 2.25, 1.35), .14, 0, .6, BONE, rot=(0, 60, math.degrees(a)), segs=5)
        b.ball((c * 2.4, s * 2.4, .45), .2, MAGENTA, sub=1, glow=True)
    p = Part("Pulse", (0, 0, 1.6))
    p.ball((0, 0, 1.6), (1.35, 1.35, 1.3), FLESH, sub=3, noise=.04, seed=21)
    p.ball((0, 0, 2.05), (.95, .95, 1.0), MAGENTA, sub=2, glow=True, noise=.03, seed=22)
    for i in range(5):
        a = 2 * math.pi * i / 5 + .3
        p.tube([(math.cos(a) * 1.35, math.sin(a) * 1.35, 1.2), (math.cos(a) * 1.2, math.sin(a) * 1.2, 2.2),
                (0, 0, 3.05)], [.1, .12, .08], CHIT_D, segs=6)
    return [b, p]


def spawner():
    b = Part("Body")
    b.ball((0, 0, .1), (1.55, 1.55, .4), CHIT_D, sub=2, noise=.08, seed=24)
    for i in range(5):
        a = 2 * math.pi * i / 5
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * 1.45, s * 1.45, .1), (c * 1.35, s * 1.35, 1.1), (c * .9, s * .9, 1.75)], [.26, .2, .04], CHIT, segs=6)
    p = Part("Pulse", (0, 0, .9))
    for i, (x, y, r) in enumerate(((.4, .35, .62), (-.45, .2, .56), (.05, -.5, .6))):
        p.ball((x, y, .85), (r, r, r * 1.35), FLESH, sub=2, noise=.03, seed=25 + i)
        p.ball((x, y, 1.3), (r * .62, r * .62, r * .75), ACID, sub=2, glow=True)
    return [b, p]


def spine():
    b = Part("Body")
    b.ball((0, 0, .08), (1.0, 1.0, .34), CHIT_D, sub=2, noise=.08, seed=30)
    for i in range(4):
        a = 2 * math.pi * i / 4 + .4
        b.cyl((math.cos(a) * .7, math.sin(a) * .7, .45), .14, 0, .7, BONE, rot=(0, 25, math.degrees(a)), segs=5)
    t = Part("Turret", (0, 0, .3))
    t.tube([(0, 0, .2), (0, -.35, .95), (0, -.15, 1.7), (0, .35, 2.05)], [.42, .32, .25, .2], CHIT, segs=8)
    t.ball((0, .5, 2.05), (.28, .42, .24), CHIT_L, sub=2)
    t.ball((0, .86, 2.0), .13, ACID, sub=1, glow=True)
    t.tube([(0, .5, 2.2), (0, .9, 2.5), (0, 1.4, 2.35)], [.1, .08, .01], BONE, segs=5)
    for sx in (-1, 1):
        t.ball((sx * .16, .7, 2.2), .06, MAGENTA, sub=1, glow=True)
    return [b, t]


def boss():
    """Final boss: a walking hive about nine units tall."""
    b = Part("Body")
    b.ball((0, -.6, 5.0), (2.3, 3.0, 1.9), CHIT, sub=3, noise=.04, seed=40)
    b.ball((0, -.5, 6.1), (2.5, 2.6, 1.3), CHIT_D, sub=3, noise=.05, seed=41)
    b.ball((0, 1.6, 4.7), (1.5, 1.4, 1.2), CHIT_L, sub=2, noise=.04, seed=42)
    b.ball((0, -.4, 3.6), (1.3, 1.6, .9), MAGENTA, sub=2, glow=True)
    for y in (-1.8, -.9, 0, .9):
        b.tube([(-1.9, y, 4.6), (-1.0, y, 3.0), (0, y, 2.6), (1.0, y, 3.0), (1.9, y, 4.6)], [.22, .2, .16, .2, .22], CHIT_D, segs=6)
    for i in range(5):
        y = -2.4 + i * .95
        h = 2.0 - abs(i - 2) * .35
        b.cyl((0, y, 7.5), .38, 0, h, BONE, rot=(18, 0, 0), segs=6)
        for sx in (-1, 1):
            b.cyl((sx * 1.4, y, 7.0), .28, 0, h * .8, BONE, rot=(18, sx * 32, 0), segs=6)
            b.ball((sx * 2.0, y * .8, 5.6), (.2, .3, .3), ACID, sub=1, glow=True)
    h = Part("Head", (0, 2.4, 4.8))
    h.ball((0, 3.1, 4.8), (1.05, 1.3, .85), CHIT_D, sub=2, noise=.04, seed=43)
    h.box((0, 3.7, 5.35), (1.7, 1.1, .5), BONE, rot=(-20, 0, 0), bevel=.16, taper=.7)
    h.ball((0, 4.1, 4.5), (.42, .3, .25), ACID, sub=1, glow=True)
    for sx in (-1, 1):
        h.ball((sx * .55, 4.15, 5.0), (.2, .16, .13), MAGENTA, sub=1, glow=True)
        h.ball((sx * .85, 3.85, 4.9), (.13, .13, .1), MAGENTA, sub=1, glow=True)
        h.tube([(sx * .7, 3.6, 4.3), (sx * 1.3, 4.6, 3.9), (sx * .9, 5.7, 4.5)], [.32, .26, .03], BONE, segs=7)
        h.tube([(sx * .8, 3.1, 5.4), (sx * 1.7, 3.3, 6.5), (sx * 1.5, 4.4, 7.4)], [.3, .22, .03], BONE, segs=7)
    parts = [b, h]
    for n, sx, y in (("LegL", -1, 1.2), ("LegR", 1, 1.2), ("LegL2", -1, -2.0), ("LegR2", 1, -2.0)):
        p = Part(n, (sx * 1.9, y, 5.0))
        f = .6 if y > 0 else -.6
        p.tube([(sx * 1.8, y, 5.0), (sx * 3.6, y + f, 6.0), (sx * 4.1, y + f * 1.5, 2.6), (sx * 4.3, y + f * 1.8, .1)],
               [.75, .62, .5, .3], CHIT, segs=8)
        p.ball((sx * 3.6, y + f, 6.0), .75, CHIT_D, sub=2, noise=.06, seed=45)
        p.cyl((sx * 4.0, y + f, 6.7), .24, 0, 1.2, BONE, rot=(0, sx * 25, 0), segs=6)
        p.ball((sx * 4.3, y + f * 1.8, .25), (.62, .7, .3), CHIT_D, sub=1)
        for k in (-1, 0, 1):
            p.cyl((sx * 4.3 + k * .35, y + f * 1.8 + .65, .16), .15, 0, .6, BONE, rot=(-90, 0, 0), segs=5)
        parts.append(p)
    return parts


# --------------------------------------------------------- chests and resources
def chest(main, trim, glow_col, k):
    b = Part("Body")
    w, d, h = 1.3 * k, .9 * k, .6 * k
    b.box((0, 0, h / 2), (w, d, h), main, bevel=.08 * k)
    b.box((0, 0, h * .95), (w * .9, d * .86, .06), glow_col, bevel=0, glow=True)
    for sx in (-1, 1):
        b.box((sx * w * .42, 0, h / 2), (.16 * k, d * 1.08, h * 1.04), trim, bevel=.03)
    b.box((0, d * .52, h * .78), (.28 * k, .1, .28 * k), trim, bevel=.03)
    b.box((0, d * .52 + .06, h * .78), (.13 * k, .04, .13 * k), glow_col, bevel=0, glow=True)
    lid = Part("Lid", (0, -d / 2, h))
    lid.box((0, 0, h + .17 * k), (w * 1.02, d * 1.02, .32 * k), main, bevel=.1 * k, taper=.8)
    for sx in (-1, 1):
        lid.box((sx * w * .42, 0, h + .18 * k), (.17 * k, d * 1.06, .36 * k), trim, bevel=.05, taper=.82)
    return [b, lid]


def crystal(col, dark, seed, n, spread, tall):
    b = Part("Body")
    rnd = random.Random(seed)
    b.ball((0, 0, .05), (spread * 1.1, spread * .9, .22), "#4a4550", sub=2, noise=.12, seed=seed)
    for i in range(n):
        a = 2 * math.pi * i / n + rnd.uniform(-.3, .3)
        r = 0 if i == 0 else spread * rnd.uniform(.35, .75)
        h = tall * (1.25 if i == 0 else rnd.uniform(.5, .95))
        tilt = 0 if i == 0 else rnd.uniform(12, 32)
        rot = (0, tilt, math.degrees(a))
        w = h * .19
        q = Euler([math.radians(v) for v in rot]).to_matrix()
        base = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        b.cyl(base + q @ Vector((0, 0, h * .38)), w * .8, w, h * .76, dark, rot=rot, segs=6)
        b.cyl(base + q @ Vector((0, 0, h * .9)), w, 0, h * .3, col, rot=rot, segs=6, glow=True)
    return [b]


def vent():
    b = Part("Body")
    b.ball((0, 0, .1), (1.0, 1.0, .35), "#3d4a3a", sub=2, noise=.12, seed=60)
    b.cyl((0, 0, .5), .7, .42, .6, "#52614b", segs=9, bevel=.06)
    b.cyl((0, 0, .8), .36, .36, .06, GREEN, segs=9, glow=True)
    for i in range(5):
        a = 2 * math.pi * i / 5
        b.ball((math.cos(a) * .85, math.sin(a) * .85, .3), .15, GREEN, sub=1, glow=True, noise=.1, seed=i)
    return [b]


# --------------------------------------------------------------------- scenery
def rock(seed, s, col="#ffffff"):
    b = Part("Body")
    rnd = random.Random(seed)
    b.ball((0, 0, s[2] * .4), (s[0], s[1], s[2]), "#c9c4be", sub=2, noise=.16, seed=seed)
    for i in range(3):
        a = rnd.uniform(0, 6.28)
        k = rnd.uniform(.3, .5)
        b.ball((math.cos(a) * s[0] * .95, math.sin(a) * s[1] * .95, s[2] * .15), (s[0] * k, s[1] * k, s[2] * k),
               "#a8a29b", sub=1, noise=.16, seed=seed + i + 1)
    return [b]


def spire():
    b = Part("Body")
    for i, (x, y, r, h, t) in enumerate(((0, 0, .85, 4.2, 4), (.95, .3, .6, 2.6, 14), (-.8, -.4, .65, 3.0, -10), (.1, .95, .5, 1.8, -6))):
        b.cyl((x, y, h / 2 - .2), r, r * .42, h, "#c4beb6", rot=(t * .5, t, i * 31), segs=6, bevel=.08)
    return [b]


def arch():
    b = Part("Body")
    b.tube([(-1.7, 0, -.2), (-1.5, .1, 1.5), (-.6, 0, 2.7), (.6, -.1, 2.8), (1.5, 0, 1.7), (1.8, .1, -.2)],
           [.75, .55, .5, .48, .55, .8], "#c9c4be", segs=7)
    b.ball((-1.2, .7, .2), (.6, .5, .4), "#a8a29b", sub=1, noise=.15, seed=70)
    return [b]


def plant():
    b = Part("Body")
    for i in range(6):
        a = 2 * math.pi * i / 6
        c, s = math.cos(a), math.sin(a)
        b.tube([(0, 0, 0), (c * .22, s * .22, .5), (c * .6, s * .6, .62), (c * .85, s * .85, .35)], [.07, .08, .06, .01], "#ffffff", segs=5)
    b.ball((0, 0, .42), .15, "#ffffff", sub=1, glow=True)
    return [b]


def money():
    b = Part("Body")
    b.cyl((0, 0, .4), .34, .34, .1, AMBER, rot=(90, 0, 0), segs=14, glow=True)
    b.cyl((0, 0, .4), .4, .4, .07, "#a8741c", rot=(90, 0, 0), segs=14)
    return [b]


MODELS = {
    "worker": worker, "trooper": trooper, "mender": mender, "crawler": crawler, "gunship": gunship,
    "core": core, "barracks": barracks, "foundry": foundry, "habitat": habitat, "turret": turret,
    "skitter": skitter, "spitter": spitter, "brute": brute, "wasp": wasp, "gatherer": gatherer,
    "courier": courier, "heart": heart, "spawner": spawner, "spine": spine, "boss": boss,
    "chest_small": lambda: chest("#7d8794", "#3a4250", CYAN, 1.0),
    "chest_large": lambda: chest("#3f8f5a", "#dfe5ea", GREEN, 1.3),
    "chest_legend": lambda: chest("#8d2430", "#e7b65a", "#ff6a5a", 1.55),
    "ore_a": lambda: crystal("#8ff3ff", "#2a86b8", 50, 6, .85, 1.7),
    "ore_b": lambda: crystal("#8ff3ff", "#2a86b8", 54, 5, .8, 1.45),
    "vent": vent, "money": money,
    "rock_a": lambda: rock(80, (1.5, 1.3, 1.5)), "rock_b": lambda: rock(85, (2.0, 1.4, 1.1)),
    "spire": spire, "arch": arch, "plant": plant,
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for n, fn in MODELS.items():
        export(n, fn())
