"""Builds every game model with Blender and exports them as .glb files.

Run:  python tools/build_models.py            (with the `bpy` module installed)
  or: blender -b -P tools/build_models.py

Models face +Y in Blender, which is -Z (forward) in Godot. Colours are vertex
colours with baked ambient occlusion; an alpha of 0 marks a face that glows. Named
parts (Turret, LegL, Rotor, ...) stay separate objects so the game can animate them.
"""
import math
import os
import random
import sys

import bpy  # must come first: it provides bmesh and mathutils
import bmesh
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models")

# --- palette (sRGB hex) ---
HULL, HULL_D, STEEL, DARK = "#c2c9d4", "#8792a3", "#56606f", "#2c333f"
TEAM, TEAM_D = "#ff8a2b", "#b9541a"
CYAN, AMBER, GREEN = "#6ff2ff", "#ffc04d", "#7dffa0"
UNDER, UNDER_L, FLESH = "#54306a", "#76478f", "#d9627f"     # hive undersides
ROSE, ROSE_L = "#d8408c", "#ff8fc0"                        # skitter
VIOLET, VIOLET_L = "#6a5fe0", "#a6a0ff"                    # spitter
PURPLE, PURPLE_L = "#9447c8", "#cf8cf2"                    # brute and hive buildings
AZURE, AZURE_L = "#3f7fe0", "#8fc4ff"                      # wasp
BONE, ACID, MAGENTA = "#f0dfba", "#b6ff3c", "#ff4fb0"


def mix(a, b, k):
    return tuple(x + (y - x) * k for x, y in zip(a, b))


def rgb(h, k=1.0):
    # Kept as sRGB on purpose: Godot's Compatibility renderer uses vertex colours as they
    # are, without converting them. Linear values come out far too dark and too red.
    h = h.lstrip("#")
    return (*(min(1.0, int(h[i:i + 2], 16) / 255 * k) for i in (0, 2, 4)), 1.0)


class Part:
    """One exported object. Coordinates are in model space; pivot becomes the origin."""

    def __init__(self, name, pivot=(0, 0, 0)):
        self.name, self.pivot = name, Vector(pivot)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")

    def _finish(self, faces, mat, col, glow, smooth=False, top=None):
        verts = {v for f in faces for v in f.verts}
        for v in verts:
            v.co = mat @ v.co
        lo, hi = min(v.co.z for v in verts), max(v.co.z for v in verts)
        base, up = rgb(col), rgb(top or col)
        for f in faces:
            f.smooth = smooth
            f.normal_update()
            edge = f.material_index == 1    # bevelled edges catch the light
            f.material_index = 0
            for l in f.loops:
                z = (l.vert.co.z - lo) / max(hi - lo, 1e-5)
                c = mix(base, up, min(1.0, max(0.0, z * 1.6 - .55))) if top else base
                if glow:
                    l[self.col] = (*c[:3], 0.0)
                else:
                    k = .9 + .1 * z
                    c = [min(1.0, x * k) for x in c[:3]]
                    if edge:
                        c = [x + (min(1.0, x * 1.22 + .05) - x) * .8 for x in c]
                    l[self.col] = (*c, 1.0)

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
            new = bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=min(bevel, min(s) * 0.3),
                                  segments=1, affect="EDGES")
            for f in new["faces"]:
                f.material_index = 1
        self._merge(tmp, c, rot, col, glow)
        return self

    def cyl(self, c, r1, r2, h, col, rot=(0, 0, 0), segs=12, glow=False, bevel=0.0):
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, segments=segs, radius1=r1,
                              radius2=max(r2, 0.001), depth=h)
        if bevel > 0:
            edges = [e for e in tmp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-5]
            new = bmesh.ops.bevel(tmp, geom=edges, offset=bevel, segments=1, affect="EDGES")
            for f in new["faces"]:
                f.material_index = 1
        self._merge(tmp, c, rot, col, glow)
        return self

    def ball(self, c, s, col, rot=(0, 0, 0), sub=2, glow=False, noise=0.0, seed=0, smooth=False, top=None):
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1.0)
        rnd = random.Random(seed)
        s = (s, s, s) if isinstance(s, (int, float)) else s
        for v in tmp.verts:
            k = 1 + rnd.uniform(-noise, noise)
            v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2])) * k
        self._merge(tmp, c, rot, col, glow, smooth, top)
        return self

    def tube(self, pts, radii, col, segs=7, glow=False, smooth=False, top=None):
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
        self._merge(tmp, (0, 0, 0), (0, 0, 0), col, glow, smooth, top)
        return self

    def _merge(self, tmp, c, rot, col, glow, smooth=False, top=None):
        mat = Matrix.Translation(Vector(c) - self.pivot) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        me = bpy.data.meshes.new("tmp")
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        tmp.to_mesh(me)
        tmp.free()
        n = len(self.bm.faces)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        self.bm.faces.ensure_lookup_table()
        self._finish(self.bm.faces[n:], mat, col, glow, smooth, top)

    def mirror_x(self, fn):
        for sx in (-1, 1):
            fn(sx)
        return self


def sphere_dirs(n):
    out = []
    for i in range(n):
        z = 1 - 2 * (i + .5) / n
        r, a = math.sqrt(1 - z * z), i * 2.39996
        out.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    return out


def bake_ao(parts, reach, ground, strength=.42):
    """Darkens corners that are hidden by the rest of the model or by the ground."""
    verts, polys = [], []
    for p in parts:
        n = len(verts)
        p.bm.verts.index_update()
        p.bm.normal_update()
        verts += [v.co + p.pivot for v in p.bm.verts]
        polys += [[v.index + n for v in f.verts] for f in p.bm.faces]
    tree = BVHTree.FromPolygons(verts, polys)
    dirs = sphere_dirs(40)
    for p in parts:
        for f in p.bm.faces:
            mid = f.calc_center_median() + p.pivot
            for l in f.loops:
                c = l[p.col]
                if c[3] == 0:
                    continue
                n = l.vert.normal if f.smooth else f.normal
                at = (l.vert.co + p.pivot).lerp(mid, .12) + f.normal * reach * .02
                total = hidden = 0.0
                for d in dirs:
                    w = d.dot(n)
                    if w <= .05:
                        continue
                    total += w
                    if ground and d.z < 0 and at.z / -d.z < reach:
                        hidden += w * .7
                    else:
                        hit = tree.ray_cast(at, d, reach)
                        if hit[0] is not None:
                            hidden += w * (1 - .6 * hit[3] / reach)
                k = 1 - strength * hidden / max(total, 1e-5)
                l[p.col] = (c[0] * k, c[1] * k, c[2] * k, 1.0)


def export(name, parts):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    size = max(max(abs(x) for x in v.co + p.pivot) for p in parts for v in p.bm.verts)
    bake_ao(parts, min(size * .55, 2.5), name not in ("gunship", "wasp", "money"))
    mat = bpy.data.materials.new("Body")
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    tris = 0
    for p in parts:
        me = bpy.data.meshes.new(p.name)
        me.materials.append(mat)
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
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False,
                              export_texcoords=False, export_yup=True, export_animations=False)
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
    s = Part("Struts", (0, 0, 0))
    for sx in (-1, 1):
        for sy in (-1, 1):
            s.tube([(sx * .8, sy * .7, .7), (sx * 1.2, sy * .95, .78), (sx * 1.62, sy * 1.2, .1)], [.13, .13, .09], HULL_D, segs=6)
            s.box((sx * 1.22, sy * .97, .84), (.34, .3, .2), TEAM, rot=(0, 0, sx * sy * 32), bevel=.05)
            s.cyl((sx * 1.62, sy * 1.2, .09), .34, .22, .18, STEEL, segs=8, bevel=.03)
            s.cyl((sx * 1.62, sy * 1.2, .2), .1, .1, .06, AMBER, segs=8, glow=True)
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


# ------------------------------------------------- newer buildings of both sides
def feet(b, x, y, h=.42):
    """Landing legs with a hydraulic ram and an engine bell beside each."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * x, sy * y, h * .55), (.4, .4, h * 1.1), STEEL, bevel=.08, taper=.8)
            b.cyl((sx * x, sy * y, .07), .36, .28, .14, DARK, segs=10, bevel=.03)
            b.cyl((sx * x * .68, sy * y * .68, h * .62), .3, .2, h * .7, DARK, segs=10)
            b.cyl((sx * x * .68, sy * y * .68, .09), .22, .22, .05, AMBER, segs=10, glow=True)


def airfield():
    """A flat lit deck with a slim control tower: the only wide and low building."""
    b = Part("Body")
    feet(b, 1.55, 1.55)
    b.box((0, 0, .62), (3.9, 3.9, .4), HULL_D, bevel=.12)
    b.box((0, 0, .5), (3.98, 3.98, .1), TEAM_D, bevel=.03)
    # landing pad: dark plates, a bright ring and guide lines
    b.cyl((.35, .35, .86), 1.52, 1.46, .12, STEEL, segs=24, bevel=.03)
    b.cyl((.35, .35, .935), 1.3, 1.3, .03, TEAM, segs=24)
    b.cyl((.35, .35, .95), 1.14, 1.14, .035, DARK, segs=24)
    for a in (0, 90):
        b.box((.35, .35, .975), (1.5, .16, .03), HULL, rot=(0, 0, a + 45), bevel=0)
    for i in range(12):
        a = 2 * math.pi * i / 12
        b.cyl((.35 + math.cos(a) * 1.4, .35 + math.sin(a) * 1.4, .95), .06, .05, .08, CYAN if i % 3 else AMBER, segs=6, glow=True)
    for k in range(3):    # approach arrows on the front edge
        b.box((-1.45, 1.55 - k * .36, .84), (.5, .1, .05), AMBER, bevel=0, glow=True)
    # tower at the back left corner
    b.box((-1.3, -1.3, 1.05), (1.15, 1.15, .7), HULL, bevel=.1, taper=.9)
    b.box((-1.3, -1.3, 1.75), (.62, .62, .9), HULL_D, bevel=.06, taper=.85)
    b.box((-1.3, -1.3, 1.55), (.7, .7, .08), TEAM, bevel=.02)
    b.cyl((-1.3, -1.3, 2.38), .46, .68, .4, DARK, segs=8, rot=(0, 0, 22.5), bevel=.04)
    b.cyl((-1.3, -1.3, 2.4), .53, .68, .2, CYAN, segs=8, rot=(0, 0, 22.5), glow=True)
    b.cyl((-1.3, -1.3, 2.64), .74, .56, .14, TEAM, segs=8, rot=(0, 0, 22.5), bevel=.04)
    # low hangar along the back with a lit shutter
    b.box((.55, -1.55, 1.12), (2.2, .72, .6), HULL, bevel=.14, taper=.88)
    b.box((.55, -1.2, 1.05), (1.7, .06, .38), DARK, bevel=.02)
    for i in range(3):
        b.box((.55, -1.16, .94 + i * .12), (1.5, .03, .045), AMBER, bevel=0, glow=True)
    for x in (.0, .55, 1.1):
        b.cyl((x, -1.6, 1.46), .13, .13, .12, STEEL, segs=8, bevel=.02)
    # fuel tanks and hose
    for y in (-.1, .42):
        b.cyl((-1.6, y, 1.02), .2, .2, .62, HULL, segs=12, bevel=.06)
        b.cyl((-1.6, y, 1.05), .215, .215, .1, TEAM, segs=12)
    b.tube([(-1.5, .7, .95), (-1.2, .95, 1.0), (-.95, .8, .92)], [.05, .05, .04], DARK, segs=6)
    d = Part("Spin", (-1.3, -1.3, 2.72))
    d.cyl((-1.3, -1.3, 2.8), .06, .05, .24, STEEL, segs=8)
    d.box((-1.3, -1.3, 2.98), (.95, .1, .22), HULL, rot=(12, 0, 0), bevel=.03)
    d.box((-1.3, -1.22, 2.98), (.8, .02, .1), CYAN, rot=(12, 0, 0), bevel=0, glow=True)
    return [b, d]


def workshop():
    """A saw-tooth roof with glowing skylights, and a big cog turning on a tower."""
    b = Part("Body")
    feet(b, 1.12, 1.12, .34)
    b.box((0, 0, .72), (2.8, 2.8, .7), HULL_D, bevel=.12)
    b.box((0, 0, .5), (2.88, 2.88, .12), TEAM, bevel=.03)
    b.box((-.35, 0, 1.2), (1.9, 2.55, .5), HULL, bevel=.08)
    for y in (-.86, 0, .86):    # saw teeth: a sloping back and a lit front
        b.box((-.35, y - .06, 1.6), (1.84, .8, .12), TEAM, rot=(33, 0, 0), bevel=.03)
        b.box((-.35, y + .3, 1.58), (1.7, .05, .32), AMBER, bevel=0, glow=True)
        b.box((-.35, y + .27, 1.6), (1.86, .06, .46), STEEL, bevel=.02)
        b.box((-.35, y + .31, 1.58), (.07, .06, .36), DARK, bevel=0)
    # gate with a work light
    b.box((-.35, 1.36, .82), (1.25, .16, .78), DARK, bevel=.04)
    b.box((-.35, 1.45, .7), (.95, .04, .5), CYAN, bevel=0, glow=True)
    for x in (-.65, -.35, -.05):
        b.box((x, 1.47, .7), (.05, .04, .54), DARK, bevel=0)
    # tower that carries the cog
    b.cyl((.98, .35, 1.35), .42, .36, 1.3, STEEL, segs=10, bevel=.05)
    b.cyl((.98, .35, 1.2), .45, .45, .12, TEAM, segs=10)
    b.cyl((.98, .35, 1.62), .4, .4, .07, CYAN, segs=10, glow=True)
    # chimney, crates and pipes
    b.cyl((1.05, -.95, 1.6), .22, .17, 1.5, HULL, segs=10, bevel=.04)
    b.cyl((1.05, -.95, 2.24), .22, .22, .14, TEAM, segs=10)
    b.cyl((1.05, -.95, 2.37), .12, .12, .05, AMBER, segs=10, glow=True)
    b.tube([(1.05, -.5, 1.05), (1.35, -.3, 1.0), (1.3, .05, 1.25)], [.08, .08, .07], DARK, segs=7)
    b.box((1.0, 1.15, 1.16), (.42, .42, .32), TEAM_D, rot=(0, 0, 14), bevel=.04)
    b.box((1.0, 1.15, 1.17), (.46, .1, .34), STEEL, rot=(0, 0, 14), bevel=.02)
    g = Part("Spin", (.98, .35, 2.02))
    g.cyl((.98, .35, 2.12), .56, .56, .2, HULL, segs=16, bevel=.04)
    g.cyl((.98, .35, 2.13), .36, .36, .24, DARK, segs=12)
    g.cyl((.98, .35, 2.24), .15, .13, .14, AMBER, segs=8, glow=True)
    for i in range(8):
        a = 2 * math.pi * i / 8
        g.box((.98 + math.cos(a) * .64, .35 + math.sin(a) * .64, 2.12), (.24, .2, .18), HULL_D, rot=(0, 0, math.degrees(a)), bevel=.03)
    return [b, g]


def uplink():
    """A big tilted dish on a lattice mast."""
    b = Part("Body")
    b.cyl((0, 0, .2), 1.4, 1.3, .32, STEEL, segs=8, rot=(0, 0, 22.5), bevel=.08)
    b.cyl((0, 0, .4), 1.22, 1.06, .2, HULL, segs=8, rot=(0, 0, 22.5), bevel=.05)
    b.cyl((0, 0, .34), 1.36, 1.36, .07, TEAM, segs=8, rot=(0, 0, 22.5))
    for i in range(3):
        a = 2 * math.pi * i / 3 + math.pi / 6
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * 1.02, s * 1.02, .4), (c * .58, s * .58, 1.2), (c * .24, s * .24, 2.0)], [.13, .1, .08], HULL, segs=6)
        b.box((c * 1.02, s * 1.02, .52), (.36, .3, .24), TEAM, rot=(0, 0, math.degrees(a)), bevel=.05)
        d = 2 * math.pi * (i + 1) / 3 + math.pi / 6
        for r0, z0, r1, z1 in ((.82, .8, .58, 1.2), (.58, 1.2, .38, 1.62)):
            b.tube([(c * r0, s * r0, z0), (math.cos(d) * r1, math.sin(d) * r1, z1)], [.035, .035], STEEL, segs=5)
        k = a + math.pi / 3
        b.box((math.cos(k) * .78, math.sin(k) * .78, .66), (.42, .34, .36), DARK, rot=(0, 0, math.degrees(k)), bevel=.05)
        b.box((math.cos(k) * .98, math.sin(k) * .98, .68), (.03, .22, .16), CYAN, rot=(0, 0, math.degrees(k)), bevel=0, glow=True)
    b.cyl((0, 0, 1.3), .12, .1, 1.7, STEEL, segs=8)
    b.cyl((0, 0, 1.55), .17, .17, .08, AMBER, segs=8, glow=True)
    b.cyl((0, 0, 2.06), .34, .28, .2, HULL_D, segs=10, bevel=.04)
    d = Part("Spin", (0, 0, 2.16))
    d.box((0, 0, 2.3), (.34, .3, .36), STEEL, bevel=.05)
    d.box((0, -.42, 2.42), (.4, .4, .3), TEAM, bevel=.06)
    tilt = Euler((math.radians(-52), 0, 0)).to_matrix()

    def on(z, r=0.0, a=0.0):
        return Vector((0, .12, 2.62)) + tilt @ Vector((math.cos(a) * r, math.sin(a) * r, z))
    rot = (-52, 0, 0)
    d.cyl(on(.0), .22, .5, .16, STEEL, rot=rot, segs=20)
    d.cyl(on(.15), .5, .98, .16, HULL_D, rot=rot, segs=20)
    d.cyl(on(.32), .98, 1.24, .2, HULL, rot=rot, segs=20)
    d.cyl(on(.43), 1.27, 1.27, .06, TEAM, rot=rot, segs=20)
    d.cyl(on(.45), 1.1, 1.16, .05, "#dfe6f0", rot=rot, segs=20)
    d.cyl(on(.465), .72, .72, .05, HULL_D, rot=rot, segs=20)
    d.cyl(on(.48), .3, .3, .05, CYAN, rot=rot, segs=14, glow=True)
    for i in range(3):
        a = 2 * math.pi * i / 3 + .5
        d.tube([on(.45, 1.0, a), on(1.15, .08, a)], [.035, .03], STEEL, segs=5)
    d.cyl(on(1.17), .15, .1, .2, DARK, rot=rot, segs=8)
    d.ball(on(1.32), .1, AMBER, sub=1, glow=True)
    return [b, d]


def mortar():
    """A short fat barrel that points at the sky, in a ring of blast plates."""
    b = Part("Body")
    b.cyl((0, 0, .14), .98, .9, .26, STEEL, segs=8, rot=(0, 0, 22.5), bevel=.06)
    b.cyl((0, 0, .3), .74, .7, .12, DARK, segs=16)
    b.cyl((0, 0, .36), .71, .71, .03, AMBER, segs=16, glow=True)
    for i in range(6):
        if i == 4:
            continue    # the way in for the shells
        a = 60 * i + 30
        r = math.radians(a)
        b.box((math.cos(r) * .82, math.sin(r) * .82, .48), (.16, .74, .52), HULL, rot=(0, -14, a), bevel=.05)
        b.box((math.cos(r) * .9, math.sin(r) * .9, .5), (.08, .5, .14), TEAM, rot=(0, -14, a), bevel=.02)
    for x in (-.24, 0, .24):    # shells standing ready
        b.cyl((x, -.84, .46), .1, .1, .34, HULL_D, segs=8)
        b.cyl((x, -.84, .7), .1, .02, .16, TEAM, segs=8)
    t = Part("Turret", (0, 0, .36))
    t.cyl((0, 0, .46), .56, .48, .18, HULL_D, segs=12, bevel=.04)
    for sx in (-1, 1):
        t.box((sx * .42, -.05, .82), (.16, .6, .7), HULL, bevel=.06, taper=.7)
        t.cyl((sx * .5, .0, .95), .17, .17, .08, TEAM, rot=(0, 90, 0), segs=12)
        t.tube([(sx * .3, .42, .55), (sx * .3, .55, 1.05)], [.06, .05], STEEL, segs=6)
    m = Euler((math.radians(-28), 0, 0)).to_matrix()

    def up(z):
        return Vector((0, 0, .8)) + m @ Vector((0, 0, z))
    rot = (-28, 0, 0)
    t.ball(up(-.1), (.36, .36, .34), DARK, sub=2)
    t.cyl(up(.42), .33, .3, 1.0, STEEL, rot=rot, segs=14, bevel=.03)
    t.cyl(up(.3), .37, .37, .16, TEAM, rot=rot, segs=14, bevel=.03)
    t.cyl(up(.96), .4, .4, .22, HULL, rot=rot, segs=14, bevel=.05)
    t.cyl(up(1.075), .27, .27, .02, "#ffb05a", rot=rot, segs=14, glow=True)
    t.box((-.34, .3, 1.28), (.13, .22, .13), DARK, bevel=.03)
    t.box((-.34, .42, 1.29), (.08, .03, .07), CYAN, bevel=0, glow=True)
    return [b, t]


def hoard():
    """Stolen treasure under a cage of ribs."""
    b = Part("Body")
    b.ball((0, 0, .08), (1.6, 1.6, .42), UNDER, sub=3, noise=.06, seed=40, top=UNDER_L, smooth=True)
    for i in range(4):    # ribs from both sides, meeting over the pile
        y = -.96 + i * .62
        k = 1 - abs(y) * .22
        for sx in (-1, 1):
            b.tube([(sx * 1.3 * k, y, .1), (sx * 1.52 * k, y, .85), (sx * 1.12 * k, y + .06, 1.65), (sx * .3 * k, y + .14, 2.08), (0, y + .18, 1.98)],
                   [.17, .15, .12, .08, .03], BONE, segs=6, smooth=True)
            b.ball((sx * 1.36 * k, y, .16), (.26, .26, .2), PURPLE, sub=2, top=PURPLE_L, smooth=True)
    b.tube([(0, -1.35, .3), (0, -1.3, 1.3), (0, -.7, 2.1), (0, .4, 2.22), (0, 1.25, 1.95), (0, 1.7, 1.62)], [.24, .2, .17, .15, .1, .02], PURPLE, segs=7, smooth=True, top=PURPLE_L)
    for y in (-.95, -.4, .2, .75):
        b.cyl((0, y, 2.32 - abs(y) * .12), .1, 0, .36, BONE, rot=(-14, 0, 0), segs=5)
    # chests from earlier raids, half swallowed
    for x, y, a, c, g in ((-.72, .78, 24, "#7d8794", CYAN), (.78, .52, -32, "#3f8f5a", GREEN), (.1, 1.08, 6, "#8d2430", "#ff6a5a")):
        b.box((x, y, .5), (.66, .44, .36), c, rot=(10, 8, a), bevel=.05)
        b.box((x, y, .72), (.68, .46, .12), "#3a4250", rot=(10, 8, a), bevel=.04)
        b.box((x, y + .02, .63), (.7, .47, .05), g, rot=(10, 8, a), bevel=0, glow=True)
    p = Part("Pulse", (0, 0, .4))
    p.ball((0, -.15, .55), (.86, .82, .62), "#a8741c", sub=3, noise=.05, seed=41, top="#ffd76a", smooth=True)
    rnd = random.Random(42)
    for i in range(26):
        a, r = rnd.uniform(0, 2 * math.pi), rnd.uniform(.1, .8)
        z = .55 + .62 * math.sqrt(max(0, 1 - (r / .86) ** 2))
        p.cyl((math.cos(a) * r, -.15 + math.sin(a) * r, z), .13, .13, .04, AMBER, rot=(rnd.uniform(-45, 45), rnd.uniform(-45, 45), 0), segs=8, glow=i % 2 == 0)
    return [b, p]


def shroud():
    """A tall stalk under a drooping bell, with glowing threads hanging down."""
    b = Part("Body")
    b.ball((0, 0, .06), (.98, .98, .34), UNDER, sub=2, noise=.08, seed=44, top=UNDER_L, smooth=True)
    for i in range(5):
        a = 2 * math.pi * i / 5
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * 1.0, s * 1.0, .05), (c * .55, s * .55, .3), (c * .2, s * .2, .85)], [.06, .13, .1], PURPLE, segs=6, smooth=True, top=PURPLE_L)
    b.tube([(0, 0, .2), (.1, .04, .9), (-.06, -.04, 1.7), (0, 0, 2.55)], [.3, .2, .16, .2], PURPLE, segs=9, smooth=True, top=PURPLE_L)
    for z in (.85, 1.35, 1.85):
        b.cyl((.02, 0, z), .215, .215, .06, "#c07aff", segs=9, glow=True)
    p = Part("Pulse", (0, 0, 2.4))
    p.cyl((0, 0, 2.42), 1.02, .92, .1, UNDER, segs=18)
    p.ball((0, 0, 2.42), (1.0, 1.0, .78), PURPLE, sub=3, noise=.02, seed=45, top="#e0b0ff", smooth=True)
    for i in range(9):
        a = 2 * math.pi * i / 9
        c, s = math.cos(a), math.sin(a)
        l = .55 + .4 * (i % 3) / 2
        p.tube([(c * .9, s * .9, 2.32), (c * 1.02, s * 1.02, 2.1 - l * .3), (c * .9, s * .9, 2.2 - l)], [.09, .06, .02], VIOLET_L, segs=5, smooth=True)
        p.ball((c * .9, s * .9, 2.2 - l), .075, "#d59aff", sub=1, glow=True)
        p.ball((c * .7, s * .7, 2.92), (.14, .14, .08), "#d59aff", sub=1, glow=True)
    p.ball((0, 0, 3.14), (.3, .3, .2), "#d59aff", sub=2, glow=True)
    for i in range(4):
        a = 2 * math.pi * i / 4 + .4
        p.tube([(math.cos(a) * .25, math.sin(a) * .25, 3.1), (math.cos(a) * .4, math.sin(a) * .4, 3.36), (math.cos(a) * .3, math.sin(a) * .3, 3.6)], [.07, .05, .01], BONE, segs=5)
    return [b, p]


# ---------------------------------------------------------------------- enemy
def bug_leg(name, x, y, out, z=.5, r=.07, col=UNDER_L, fwd=0.0, top=None):
    sx = 1 if x > 0 else -1
    p = Part(name, (x, y, z))
    p.tube([(x, y, z), (x + sx * out * .5, y + fwd * .5, z + out * .5), (x + sx * out, y + fwd, .02)],
           [r, r * 1.25, r * .3], col, segs=5, smooth=True, top=top)
    return p


def skitter():
    """Low and narrow, with two long blades held forward."""
    b = Part("Body")
    b.ball((0, -.42, .5), (.27, .52, .25), UNDER, sub=3, top=ROSE, smooth=True)
    b.ball((0, .12, .54), (.3, .34, .23), UNDER, sub=3, top=ROSE_L, smooth=True)
    b.ball((0, .5, .52), (.19, .25, .15), ROSE, sub=1, smooth=True)
    for i in range(3):
        b.cyl((0, -.72 + i * .27, .78), .08, 0, .34, BONE, rot=(38, 0, 0), segs=4)
    for sx in (-1, 1):
        b.ball((sx * .1, .64, .6), .06, "#ffe14f", sub=1, glow=True)
        b.tube([(sx * .22, .3, .56), (sx * .58, .55, .86), (sx * .5, .92, .74)], [.07, .08, .07], ROSE, segs=5, smooth=True)
        b.tube([(sx * .5, .84, .78), (sx * .36, 1.2, .62), (sx * .12, 1.52, .26)], [.1, .09, .01], BONE, segs=4)
    return [b, bug_leg("LegL", -.2, .1, .58, r=.075, fwd=.2, col=ROSE), bug_leg("LegR", .2, .1, .58, r=.075, fwd=.2, col=ROSE),
            bug_leg("LegL2", -.2, -.35, .62, r=.075, fwd=-.35, col=ROSE), bug_leg("LegR2", .2, -.35, .62, r=.075, fwd=-.35, col=ROSE)]


def spitter():
    """A swollen glowing sac behind, a raised neck in front."""
    b = Part("Body")
    b.ball((0, -.2, .68), (.42, .5, .34), UNDER, sub=3, top=VIOLET, smooth=True)
    b.ball((0, -.62, .92), (.5, .54, .46), ACID, sub=2, glow=True)
    b.ball((0, -.66, .74), (.55, .58, .4), UNDER, sub=3, top=VIOLET, smooth=True)
    for y in (-.95, -.62, -.28):
        k = 1 - abs(y + .62) * .7
        b.tube([(-.55 * k, y, .8), (-.36 * k, y, 1.24 * (.75 + .25 * k)), (0, y, 1.45 * (.75 + .25 * k)),
                (.36 * k, y, 1.24 * (.75 + .25 * k)), (.55 * k, y, .8)], [.06, .06, .07, .06, .06], VIOLET_L, segs=5, smooth=True)
    b.tube([(0, .1, .72), (0, .42, 1.0), (0, .66, 1.3)], [.25, .18, .15], VIOLET, segs=8, smooth=True)
    b.ball((0, .84, 1.32), (.25, .32, .19), VIOLET, sub=3, top=VIOLET_L, smooth=True)
    b.ball((0, 1.12, 1.24), (.12, .1, .08), ACID, sub=1, glow=True)
    for sx in (-1, 1):
        b.ball((sx * .17, .98, 1.42), .06, ACID, sub=1, glow=True)
        b.tube([(sx * .18, .7, 1.42), (sx * .42, .5, 1.7), (sx * .46, .2, 1.78)], [.07, .05, .01], BONE, segs=4)
    return [b, bug_leg("LegL", -.3, .15, .58, .6, .1, VIOLET, .25), bug_leg("LegR", .3, .15, .58, .6, .1, VIOLET, .25),
            bug_leg("LegL2", -.36, -.45, .62, .6, .1, VIOLET, -.25), bug_leg("LegR2", .36, -.45, .62, .6, .1, VIOLET, -.25)]


def brute():
    """A wide slab: three overlapping shell plates and a horned head plate."""
    b = Part("Body")
    b.ball((0, -.1, 1.0), (.86, 1.1, .66), UNDER, sub=2, top=PURPLE, smooth=True)
    for i, (y, w, z) in enumerate(((-.78, .8, 1.3), (-.2, 1.08, 1.5), (.42, 1.0, 1.42))):
        b.ball((0, y, z), (w, .56, .38), PURPLE, rot=(-16, 0, 0), sub=3 if i else 2, top=PURPLE_L, smooth=True)
        for x in (-.62, 0, .62):
            b.cyl((x * w, y - .22, z + .38 - abs(x) * .22), .13, 0, .62, BONE, rot=(38, x * 55, 0), segs=5)
    b.ball((0, .98, 1.05), (.5, .46, .4), PURPLE, sub=1, smooth=True)
    b.box((0, 1.2, 1.3), (.95, .42, .3), BONE, rot=(-28, 0, 0), bevel=.1, taper=.72)
    for sx in (-1, 1):
        b.ball((sx * .27, 1.42, 1.08), .085, "#ffe14f", sub=1, glow=True)
        b.tube([(sx * .42, 1.05, .95), (sx * .82, 1.5, .82), (sx * .52, 2.05, 1.12)], [.18, .15, .02], BONE, segs=6)
        b.tube([(sx * .42, 1.15, 1.42), (sx * .7, 1.25, 1.75), (sx * .66, 1.6, 1.98)], [.13, .1, .01], BONE, segs=5)
        b.box((sx * .82, .1, 1.2), (.08, .9, .1), MAGENTA, bevel=0, glow=True)
    parts = [b]
    for n, x, y in (("LegL", -.7, .5), ("LegR", .7, .5), ("LegL2", -.7, -.65), ("LegR2", .7, -.65)):
        p = Part(n, (x, y, .95))
        p.tube([(x, y, 1.05), (x * 1.38, y, .62), (x * 1.3, y + .05, .05)], [.32, .27, .3], PURPLE, segs=7, smooth=True)
        for k in (-.16, 0, .16):
            p.cyl((x * 1.3 + k, y + .36, .1), .09, 0, .3, BONE, rot=(-90, 0, 0), segs=4)
        parts.append(p)
    return parts


def wasp():
    """Slim and blue with wide pale wings and a banded tail."""
    b = Part("Body")
    b.ball((0, .18, .52), (.29, .38, .27), UNDER, sub=3, top=AZURE, smooth=True)
    b.tube([(0, -.05, .52), (0, -.35, .56), (0, -.7, .5), (0, -1.05, .28), (0, -1.3, -.1)], [.12, .25, .24, .13, .01],
           AZURE, segs=8, smooth=True)
    for y, r, z in ((-.35, .27, .56), (-.68, .255, .5)):
        b.cyl((0, y, z), r, r, .13, ACID, rot=(90, 0, 0), segs=8, glow=True)
    b.ball((0, .62, .54), (.21, .23, .18), AZURE, sub=1, top=AZURE_L, smooth=True)
    for sx in (-1, 1):
        b.ball((sx * .15, .74, .6), .08, "#ffe14f", sub=1, glow=True)
        b.tube([(sx * .1, .72, .42), (sx * .24, .98, .25), (sx * .08, 1.12, .1)], [.055, .045, .01], BONE, segs=4)
        b.tube([(sx * .2, .2, .4), (sx * .38, .1, .1), (sx * .3, -.12, -.12)], [.05, .04, .01], AZURE, segs=4)
    parts = [b]
    for n, sx in (("WingL", -1), ("WingR", 1)):
        w = Part(n, (sx * .18, .15, .72))
        for pts, col in (([(.1, .22), (.75, .52), (1.6, .5), (1.72, .3), (1.2, .02), (.1, .02)], "#e2d4ff"),
                         ([(.1, .02), (.95, -.08), (1.18, -.34), (.8, -.55), (.1, -.14)], AZURE_L)):
            tmp = bmesh.new()
            top = [tmp.verts.new((sx * (x + .08), y + .1, .74 + x * .08)) for x, y in pts]
            low = [tmp.verts.new((v.co.x, v.co.y, v.co.z - .03)) for v in top]
            tmp.faces.new(top)
            tmp.faces.new(list(reversed(low)))
            for i in range(len(top)):
                tmp.faces.new((top[i], low[i], low[(i + 1) % len(top)], top[(i + 1) % len(top)]))
            w._merge(tmp, (0, 0, 0), (0, 0, 0), col, False)
        w.tube([(sx * .18, .3, .76), (sx * .85, .62, .83), (sx * 1.7, .58, .89)], [.05, .035, .012], AZURE, segs=4)
        parts.append(w)
    return parts


def gatherer():
    """A round pale grub. No blades: harmless at a glance."""
    b = Part("Body")
    b.ball((0, -.08, .46), (.44, .6, .34), "#c46a72", sub=3, top="#ffc2ad", smooth=True)
    for y, k in ((-.42, .82), (-.1, 1.04), (.22, .86)):
        b.tube([(-.43 * k, y, .5), (-.3 * k, y, .5 + .27 * k), (0, y, .5 + .36 * k), (.3 * k, y, .5 + .27 * k), (.43 * k, y, .5)],
               [.05] * 5, FLESH, segs=5, smooth=True)
    b.ball((0, .52, .44), (.23, .22, .19), FLESH, sub=1, smooth=True)
    for sx in (-1, 1):
        b.ball((sx * .12, .68, .5), .05, "#ffe14f", sub=1, glow=True)
        b.tube([(sx * .2, .52, .38), (sx * .36, .85, .32), (sx * .12, 1.02, .22)], [.09, .07, .02], BONE, segs=4)
    cargo = Part("Cargo", (0, -.2, .9))
    cargo.ball((0, -.2, 1.0), .26, CYAN, sub=1, noise=.2, seed=3, glow=True)
    return [b, cargo, bug_leg("LegL", -.3, .2, .36, .4, .08, FLESH), bug_leg("LegR", .3, .2, .36, .4, .08, FLESH),
            bug_leg("LegL2", -.3, -.3, .36, .4, .08, FLESH), bug_leg("LegR2", .3, -.3, .36, .4, .08, FLESH)]


def courier():
    """The enemy that walks out to buy chests: a gold beetle with a sack of credits
    and a big coin (Spin) floating above it."""
    b = Part("Body")
    b.ball((0, .05, .7), (.52, .74, .38), "#8a5a1c", sub=3, top="#ffc23a", smooth=True)
    b.ball((0, .76, .72), (.29, .3, .24), "#c98a22", sub=1, smooth=True)
    b.ball((0, -.28, 1.12), (.5, .5, .44), "#b98a4a", sub=2, noise=.05, seed=15, top="#e8c48a", smooth=True)
    b.tube([(-.32, -.28, 1.5), (0, -.28, 1.6), (.32, -.28, 1.5)], [.08, .12, .08], MAGENTA, segs=5)
    for sx in (-1, 1):
        b.ball((sx * .15, .97, .82), .075, MAGENTA, sub=1, glow=True)
        b.tube([(sx * .1, .9, .9), (sx * .32, 1.2, 1.3), (sx * .48, 1.3, 1.25)], [.045, .035, .02], BONE, segs=4)
        b.box((sx * .5, .1, .78), (.06, .7, .08), AMBER, bevel=0, glow=True)
    c = Part("Spin", (0, -.1, 2.35))
    c.cyl((0, -.1, 2.35), .42, .42, .1, "#ffd23c", rot=(90, 0, 0), segs=14, glow=True)
    c.cyl((0, -.1, 2.35), .5, .5, .07, "#c98a22", rot=(90, 0, 0), segs=14)
    c.box((0, -.1, 2.35), (.1, .16, .5), "#c98a22", bevel=0)
    leg_ = "#c98a22"
    return [b, c, bug_leg("LegL", -.4, .35, .52, .6, .1, leg_, .2), bug_leg("LegR", .4, .35, .52, .6, .1, leg_, .2),
            bug_leg("LegL2", -.4, -.4, .52, .6, .1, leg_, -.2), bug_leg("LegR2", .4, -.4, .52, .6, .1, leg_, -.2)]


def heart():
    b = Part("Body")
    b.ball((0, 0, .1), (2.6, 2.6, .55), UNDER, sub=3, noise=.05, seed=20, top=UNDER_L, smooth=True)
    for i in range(7):
        a = 2 * math.pi * i / 7
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * 2.5, s * 2.5, .1), (c * 2.25, s * 2.25, 1.4), (c * 1.5, s * 1.5, 2.7), (c * .75, s * .75, 3.5)],
               [.46, .38, .26, .03], PURPLE, segs=7, smooth=True, top=PURPLE_L)
        b.tube([(c * 2.4, s * 2.4, 1.2), (c * 2.85, s * 2.85, 1.75), (c * 2.8, s * 2.8, 2.2)], [.16, .12, .01], BONE, segs=5)
        b.ball((c * 2.5, s * 2.5, .5), .24, MAGENTA, sub=1, glow=True)
    p = Part("Pulse", (0, 0, 1.6))
    p.ball((0, 0, 1.55), (1.4, 1.4, 1.3), FLESH, sub=3, noise=.03, seed=21, top="#ff9db0", smooth=True)
    p.ball((0, 0, 2.05), (.98, .98, 1.02), MAGENTA, sub=2, glow=True)
    for i in range(5):
        a = 2 * math.pi * i / 5 + .3
        p.tube([(math.cos(a) * 1.38, math.sin(a) * 1.38, 1.2), (math.cos(a) * 1.15, math.sin(a) * 1.15, 2.3),
                (0, 0, 3.08)], [.13, .14, .1], PURPLE, segs=6, smooth=True)
    return [b, p]


def spawner():
    b = Part("Body")
    b.ball((0, 0, .1), (1.55, 1.55, .4), UNDER, sub=2, noise=.07, seed=24, top=UNDER_L, smooth=True)
    for i in range(5):
        a = 2 * math.pi * i / 5
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * 1.45, s * 1.45, .1), (c * 1.4, s * 1.4, 1.0), (c * 1.0, s * 1.0, 1.7)], [.28, .22, .03], PURPLE, segs=6,
               smooth=True, top=PURPLE_L)
    p = Part("Pulse", (0, 0, .9))
    for i, (x, y, r) in enumerate(((.42, .36, .64), (-.47, .2, .58), (.05, -.52, .62))):
        p.ball((x, y, .85), (r, r, r * 1.3), FLESH, sub=2, noise=.03, seed=25 + i, top="#ff9db0", smooth=True)
        p.ball((x, y, 1.32), (r * .64, r * .64, r * .75), ACID, sub=2, glow=True)
    return [b, p]


def spine():
    b = Part("Body")
    b.ball((0, 0, .08), (1.0, 1.0, .34), UNDER, sub=2, noise=.07, seed=30, top=UNDER_L, smooth=True)
    for i in range(5):
        a = 2 * math.pi * i / 5 + .4
        c, s = math.cos(a), math.sin(a)
        b.tube([(c * .65, s * .65, .2), (c * 1.0, s * 1.0, .6), (c * .95, s * .95, 1.0)], [.16, .12, .01], BONE, segs=5)
    t = Part("Turret", (0, 0, .3))
    t.tube([(0, 0, .2), (0, -.4, .95), (0, -.2, 1.7), (0, .35, 2.05)], [.44, .34, .27, .22], PURPLE, segs=8, smooth=True, top=PURPLE_L)
    t.ball((0, .52, 2.05), (.34, .46, .28), PURPLE, sub=2, top=PURPLE_L, smooth=True)
    t.ball((0, .92, 1.98), .17, ACID, sub=1, glow=True)
    t.tube([(0, .4, 2.25), (0, .85, 2.62), (0, 1.45, 2.45)], [.13, .1, .01], BONE, segs=5)
    for z, y in ((.8, -.72), (1.3, -.72), (1.75, -.42)):
        t.cyl((0, y, z), .11, 0, .5, BONE, rot=(75, 0, 0), segs=5)
    for sx in (-1, 1):
        t.ball((sx * .2, .74, 2.2), .075, "#ffe14f", sub=1, glow=True)
        t.tube([(sx * .25, .7, 1.95), (sx * .42, 1.05, 1.85), (sx * .18, 1.35, 1.8)], [.08, .06, .01], BONE, segs=4)
    return [b, t]


def boss():
    """Final boss: a walking hive about nine units tall, a glowing brood chamber
    slung under a crown of bone."""
    b = Part("Body")
    hot, shell, shell_l = "#ff5a3c", "#7a2242", "#c23a56"
    b.ball((0, -.6, 5.0), (2.3, 3.0, 1.8), "#43203c", sub=3, top=shell, smooth=True)
    for y, w, z, r in ((-2.6, 1.5, 5.7, -34), (-1.5, 2.2, 6.25, -18), (-.2, 2.55, 6.45, -8), (1.0, 2.2, 6.1, 8)):
        b.ball((0, y, z), (w, 1.05, .8), shell, rot=(r, 0, 0), sub=3, top=shell_l, smooth=True)
    b.ball((0, 1.7, 4.8), (1.4, 1.4, 1.15), "#43203c", sub=3, top=shell, smooth=True)
    b.ball((0, -.6, 3.7), (1.55, 2.0, 1.1), hot, sub=2, glow=True)
    for y in (-2.0, -1.1, -.2, .7):
        k = 1 - abs(y + .6) * .16
        b.tube([(-2.1 * k, y, 4.7), (-1.45 * k, y, 3.2), (0, y, 3.7 - 1.25 * k), (1.45 * k, y, 3.2), (2.1 * k, y, 4.7)],
               [.24, .22, .18, .22, .24], BONE, segs=6, smooth=True)
    for i in range(5):
        y = -2.7 + i * .95
        h = 2.5 - abs(i - 2) * .4
        zz = (6.5, 7.0, 7.25, 7.15, 6.8)[i]
        b.tube([(0, y, zz - .2), (0, y - .15, zz + h * .55), (0, y - .7, zz + h)], [.42, .27, .02], BONE, segs=6)
        for sx in (-1, 1):
            b.tube([(sx * 1.35, y, zz - .6), (sx * 1.95, y - .1, zz + h * .3), (sx * 2.1, y - .6, zz + h * .65)], [.32, .21, .02], BONE, segs=5)
            b.ball((sx * 2.15 * (1 - abs(i - 2) * .1), y * .85, 5.55), (.2, .34, .34), "#ffb03c", sub=1, glow=True)
    h = Part("Head", (0, 2.4, 4.8))
    h.ball((0, 3.1, 4.8), (1.1, 1.3, .85), "#43203c", sub=3, top=shell, smooth=True)
    h.box((0, 3.65, 5.4), (2.1, 1.3, .55), BONE, rot=(-20, 0, 0), bevel=.18, taper=.66)
    h.ball((0, 4.15, 4.45), (.55, .35, .3), hot, sub=1, glow=True)
    for sx in (-1, 1):
        h.ball((sx * .6, 4.3, 5.0), (.24, .18, .15), "#ffe14f", sub=1, glow=True)
        h.ball((sx * .98, 3.95, 4.9), (.16, .15, .12), "#ffe14f", sub=1, glow=True)
        h.tube([(sx * .75, 3.6, 4.3), (sx * 1.5, 4.7, 3.9), (sx * 1.0, 5.9, 4.5)], [.38, .3, .03], BONE, segs=7, smooth=True)
        h.tube([(sx * .85, 3.1, 5.5), (sx * 2.0, 3.2, 6.6), (sx * 2.3, 4.2, 7.6), (sx * 1.7, 5.0, 8.1)], [.36, .3, .18, .02], BONE, segs=7,
               smooth=True)
    parts = [b, h]
    for n, sx, y in (("LegL", -1, 1.2), ("LegR", 1, 1.2), ("LegL2", -1, -2.0), ("LegR2", 1, -2.0)):
        p = Part(n, (sx * 1.9, y, 5.0))
        f = .6 if y > 0 else -.6
        p.tube([(sx * 1.8, y, 5.0), (sx * 2.8, y + f * .6, 5.9), (sx * 3.7, y + f, 6.0), (sx * 4.15, y + f * 1.5, 2.6), (sx * 4.3, y + f * 1.8, .1)],
               [.75, .72, .66, .5, .34], shell, segs=8, smooth=True, top=shell_l)
        p.ball((sx * 3.65, y + f, 6.05), .82, shell, sub=2, top=shell_l, smooth=True)
        p.tube([(sx * 3.8, y + f, 6.5), (sx * 4.3, y + f, 7.3), (sx * 4.2, y + f * 1.6, 8.0)], [.3, .2, .02], BONE, segs=5)
        p.tube([(sx * 4.2, y + f * 1.4, 4.6), (sx * 4.75, y + f * 1.5, 4.5), (sx * 5.0, y + f * 1.5, 3.9)], [.2, .14, .01], BONE, segs=5)
        p.ball((sx * 4.3, y + f * 1.8, .28), (.66, .74, .34), shell, sub=1, smooth=True)
        for k in (-1, 0, 1):
            p.cyl((sx * 4.3 + k * .4, y + f * 1.8 + .75, .2), .18, 0, .75, BONE, rot=(-90, 0, -k * 16), segs=5)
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
# Rocks have a footprint of about one unit, so that map_gen.gd can scale them to the
# blocked circle. They are light grey; the stage's rock colour tints them.
GREY, GREY_D, GREY_L = "#c4beb6", "#978f88", "#efeae2"


def ngon(rnd, n, r, wobble):
    return [(math.cos(2 * math.pi * i / n) * r * (1 + rnd.uniform(-wobble, wobble)),
             math.sin(2 * math.pi * i / n) * r * (1 + rnd.uniform(-wobble, wobble))) for i in range(n)]


def slab(b, ring, z0, z1, inset, col, top=None):
    """A flat-topped layer from an outline, narrowing upwards."""
    cx, cy = (sum(p[k] for p in ring) / len(ring) for k in (0, 1))
    tmp = bmesh.new()
    lo = [tmp.verts.new((x, y, z0)) for x, y in ring]
    hi = [tmp.verts.new((cx + (x - cx) * inset, cy + (y - cy) * inset, z1)) for x, y in ring]
    for i in range(len(ring)):
        j = (i + 1) % len(ring)
        tmp.faces.new((lo[i], lo[j], hi[j], hi[i]))
    tmp.faces.new(hi)
    b._merge(tmp, (0, 0, 0), (0, 0, 0), col, False, False, top)


def rubble():
    """The skirt under every rock cluster: shows exactly which ground is blocked."""
    b = Part("Body")
    rnd = random.Random(70)
    slab(b, ngon(rnd, 18, 1.0, .05), -.1, .16, .9, GREY_D)
    slab(b, ngon(rnd, 13, .84, .07), .1, .3, .86, GREY)
    for i in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        k = rnd.uniform(.05, .17)
        d = rnd.uniform(.72, .95)
        b.ball((math.cos(a) * d, math.sin(a) * d, .16), (k, k, k * 1.3), GREY_D, sub=1, noise=.2, seed=i, top=GREY_L)
    return [b]


def boulder(seed, s, moss=None):
    b = Part("Body")
    rnd = random.Random(seed)
    b.ball((0, 0, s[2] * .4), s, GREY_D, sub=2, noise=.1, seed=seed, top=moss or GREY_L)
    for i in range(3):
        a = rnd.uniform(0, 6.28)
        k = rnd.uniform(.3, .5)
        b.ball((math.cos(a) * s[0] * .85, math.sin(a) * s[1] * .85, s[2] * .15), (s[0] * k, s[1] * k, s[2] * k),
               GREY_D, sub=1, noise=.14, seed=seed + i + 1, top=moss or GREY)
    return [b]


def spire():
    b = Part("Body")
    for i, (x, y, r, h, t) in enumerate(((0, 0, .6, 2.9, 4), (.62, .2, .42, 1.8, 14), (-.55, -.3, .45, 2.1, -10), (.05, .65, .36, 1.2, -6))):
        b.cyl((x, y, h / 2 - .15), r, r * .42, h, GREY, rot=(t * .5, t, i * 31), segs=6, bevel=.07)
    return [b]


def arch():
    b = Part("Body")
    b.tube([(-1.7, 0, -.2), (-1.5, .1, 1.5), (-.6, 0, 2.7), (.6, -.1, 2.8), (1.5, 0, 1.7), (1.8, .1, -.2)],
           [.75, .55, .5, .48, .55, .8], GREY, segs=7, top=GREY_L)
    b.ball((-1.2, .7, .2), (.6, .5, .4), GREY_D, sub=1, noise=.15, seed=70)
    return [b]


def mesa(seed, tall):
    b = Part("Body")
    rnd = random.Random(seed)
    z, r = -.1, 1.0
    ring = ngon(rnd, 10, 1.0, .12)
    for i in range(4):
        h = tall * rnd.uniform(.22, .32)
        slab(b, [(x * r, y * r) for x, y in ring], z, z + h, rnd.uniform(.9, .96), (GREY_D, GREY_L, GREY, GREY_L)[i])
        z += h
        r *= rnd.uniform(.78, .9)
    return [b]


def ice(seed, n, tall):
    b = Part("Body")
    rnd = random.Random(seed)
    for i in range(n):
        a = 2 * math.pi * i / max(1, n - 1)
        r = 0 if i == 0 else .55
        h = tall * (1 if i == 0 else rnd.uniform(.45, .8))
        w = .42 if i == 0 else rnd.uniform(.26, .36)
        rot = (0, 0 if i == 0 else rnd.uniform(14, 30), math.degrees(a))
        q = Euler([math.radians(v) for v in rot]).to_matrix()
        at = Vector((math.cos(a) * r, math.sin(a) * r, -.1))
        b.cyl(at + q @ Vector((0, 0, h * .4)), w * .8, w, h * .8, "#9fb9cc", rot=rot, segs=5, )
        b.cyl(at + q @ Vector((0, 0, h * .95)), w, w * .12, h * .3, "#f2fbff", rot=rot, segs=5)
    return [b]


def basalt(seed, tall):
    b = Part("Body")
    rnd = random.Random(seed)
    s = .36
    for qx in range(-2, 3):
        for qy in range(-2, 3):
            x, y = s * 1.74 * (qx + qy * .5), s * 1.5 * qy
            d = math.hypot(x, y)
            if d > (1.0 if tall > 1 else .7):
                continue
            h = tall * max(.18, 1.05 - d * .75 + rnd.uniform(-.2, .2))
            b.cyl((x, y, h / 2 - .1), s, s * .97, h + .1, GREY_D, segs=6, bevel=.045 if tall > 1 else 0, rot=(0, 0, 30))
            b.cyl((x, y, h + .0), s * .8, s * .8, .03, GREY_L, segs=6, rot=(0, 0, 30))
    return [b]


def ribs():
    b = Part("Body")
    b.ball((0, 0, .1), (.95, 1.0, .5), GREY_D, sub=2, noise=.08, seed=140, top=GREY, smooth=True)
    for y, k in ((-.6, .75), (-.2, 1.0), (.2, .95), (.6, .7)):
        for sx in (-1, 1):
            b.tube([(sx * .8 * k, y, .1), (sx * .95 * k, y, .8 * k), (sx * .5 * k, y + .05, 1.35 * k), (sx * .12, y + .08, 1.4 * k)],
                   [.12, .11, .08, .02], "#f3e4d0", segs=5, smooth=True)
    return [b]


def growth():
    b = Part("Body")
    rnd = random.Random(150)
    for i in range(6):
        a = 2 * math.pi * i / 5
        r, k = (0, .62) if i == 5 else (.58, rnd.uniform(.3, .46))
        b.ball((math.cos(a) * r, math.sin(a) * r, k * .7), (k, k, k * 1.25), GREY_D, sub=2 if i == 5 else 1, noise=.05, seed=151 + i,
               top=GREY_L, smooth=True)
        b.ball((math.cos(a) * r, math.sin(a) * r, k * 1.85), (k * .3, k * .3, k * .16), "#ff8fe0", sub=1, glow=True)
    return [b]


def fangs(seed, n, tall):
    b = Part("Body")
    rnd = random.Random(seed)
    b.ball((0, 0, .05), (1.0, .95, .42), GREY_D, sub=2, noise=.08, seed=seed, top=GREY, smooth=True)
    for i in range(n):
        a = 2 * math.pi * i / n + rnd.uniform(-.3, .3)
        c, s = math.cos(a), math.sin(a)
        h = tall * rnd.uniform(.65, 1)
        b.tube([(c * .55, s * .55, .1), (c * .75, s * .75, h * .5), (c * .5, s * .5, h)], [.24, .18, .02], "#f3e4d0", segs=6, smooth=True)
    return [b]


# --- small props: no shadow, nothing blocks on them, colours are final ---
def tuft(seed, n, col, tip, tall, lean):
    b = Part("Body")
    rnd = random.Random(seed)
    for i in range(n):
        a = 2 * math.pi * i / n + rnd.uniform(-.3, .3)
        c, s, h, l = math.cos(a), math.sin(a), tall * rnd.uniform(.6, 1), lean * rnd.uniform(.6, 1.2)
        b.tube([(c * .06, s * .06, 0), (c * l * .4, s * l * .4, h * .65), (c * l, s * l, h)], [.05, .04, .004], col, segs=3, top=tip)
    return [b]


def stones(seed, col):
    b = Part("Body")
    rnd = random.Random(seed)
    for i in range(5):
        k = rnd.uniform(.1, .26)
        b.ball((rnd.uniform(-.5, .5), rnd.uniform(-.5, .5), k * .3), (k, k * .9, k * .7), col, sub=1, noise=.16, seed=seed + i)
    return [b]


def cactus():
    b = Part("Body")
    for x, y, r, h in ((0, 0, .2, .75), (.34, .1, .15, .42), (-.24, .26, .13, .34)):
        b.cyl((x, y, h / 2), r * .85, r, h, "#6f7f45", segs=7, bevel=.05)
        b.ball((x, y, h), (r * .95, r * .95, r * .6), "#8a9a55", sub=1, smooth=True)
        b.ball((x, y, h + r * .55), r * .35, "#ff9a5a", sub=1)
    return [b]


def snowdrift():
    b = Part("Body")
    b.ball((0, 0, -.02), (.8, .5, .2), "#b9cbd8", sub=2, top="#b4c3ce", smooth=True)
    b.ball((.5, .25, -.02), (.42, .36, .14), "#b9cbd8", sub=1, top="#b4c3ce", smooth=True)
    return [b]


def ice_chip():
    b = Part("Body")
    for x, y, h, t in ((0, 0, .7, 8), (.22, .1, .45, 28), (-.18, .12, .4, -26)):
        b.cyl((x, y, h * .4), .1, .0, h, "#7fc6dc", rot=(t * .4, t, 0), segs=5)
    return [b]


def fern():
    b = Part("Body")
    for i in range(6):
        a = 2 * math.pi * i / 6 + (i % 2) * .2
        c, s, k = math.cos(a), math.sin(a), .75 + .25 * (i % 2)
        tmp = bmesh.new()
        pts = []
        for r, z, w in ((.05, .05, .03), (.35, .42, .16), (.68, .46, .12), (.95, .22, .01)):
            pts.append([tmp.verts.new((c * r * k - s * w * e, s * r * k + c * w * e, z * k)) for e in (-1, 1)])
        for p, q in zip(pts, pts[1:]):
            tmp.faces.new((p[0], p[1], q[1], q[0]))
        b._merge(tmp, (0, 0, 0), (0, 0, 0), "#4f8a4a", False, False, "#9fd06a")
    for f in b.bm.faces:    # single-sided leaves: make sure they face up
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
    return [b]


def mushrooms():
    b = Part("Body")
    for x, y, h, r in ((0, 0, .6, .3), (.34, .12, .36, .2), (-.2, .28, .28, .16)):
        b.cyl((x, y, h / 2), .06, .045, h, "#d8d2b8", segs=5)
        b.cyl((x, y, h + r * .2), r, r * .35, r * .5, "#3f9a8a", segs=8)
        b.cyl((x, y, h - r * .06), r * .8, r * .8, .02, "#7dffd0", segs=8, glow=True)
        b.ball((x, y, h + r * .45), r * .28, "#a8ffe0", sub=1, glow=True)
    return [b]


def ember():
    b = Part("Body")
    b.cyl((0, 0, .14), .46, .24, .34, "#5c5054", segs=8, bevel=.03)
    b.cyl((0, 0, .31), .2, .2, .03, "#ff8a3c", segs=8, glow=True)
    b.ball((.45, .2, .05), .14, "#5c5054", sub=1, noise=.2, seed=3)
    return [b]


def stump():
    b = Part("Body")
    b.tube([(0, 0, 0), (.04, 0, .6), (.16, .05, 1.15)], [.14, .09, .02], "#7a6a68", segs=5)
    b.tube([(.03, 0, .5), (-.25, .1, .85), (-.3, .16, 1.05)], [.06, .04, .01], "#7a6a68", segs=4)
    b.tube([(.06, 0, .7), (.3, -.18, .9)], [.045, .01], "#7a6a68", segs=4)
    return [b]


def tendrils():
    b = Part("Body")
    for i in range(4):
        a = 2 * math.pi * i / 4 + .3
        c, s, h = math.cos(a), math.sin(a), .7 + .25 * (i % 2)
        b.tube([(c * .1, s * .1, 0), (c * .38, s * .38, h * .6), (c * .25, s * .25, h), (c * .02, s * .02, h * .92)],
               [.09, .07, .05, .015], "#7f5a96", segs=5, smooth=True, top="#c99be0")
    return [b]


def pods():
    b = Part("Body")
    for x, y, r in ((0, 0, .26), (.36, .12, .19), (-.2, .3, .16)):
        b.ball((x, y, r * .7), (r, r, r * 1.2), "#8a5a94", sub=1, top="#c48ac8", smooth=True)
        b.ball((x, y, r * 1.75), (r * .4, r * .4, r * .25), "#ff9ae6", sub=1, glow=True)
    return [b]


def polyps():
    b = Part("Body")
    for x, y, h, r in ((0, 0, .55, .17), (.26, .1, .35, .13), (-.16, .24, .42, .12), (.05, -.26, .26, .11)):
        b.cyl((x, y, h / 2), r * .6, r, h, "#7a6a9a", segs=7)
        b.cyl((x, y, h), r * .75, r * .75, .03, "#3a2a4a", segs=7)
    return [b]


def tooth():
    b = Part("Body")
    b.ball((0, 0, 0), (.36, .34, .16), "#7a3c48", sub=1, smooth=True)
    b.tube([(0, 0, 0), (.06, .05, .5), (.28, .1, .95)], [.17, .13, .01], "#e6d2b4", segs=6, smooth=True)
    b.tube([(-.2, .16, 0), (-.26, .24, .3), (-.2, .36, .5)], [.09, .07, .01], "#e6d2b4", segs=5, smooth=True)
    return [b]


def eyestalk():
    b = Part("Body")
    for x, y, h, r in ((0, 0, .75, .17), (.3, .14, .42, .12)):
        b.tube([(x, y, 0), (x + .08, y, h * .5), (x, y, h)], [.08, .05, .05], "#a84a5c", segs=5, smooth=True)
        b.ball((x, y, h + r * .6), r, "#f0d8c0", sub=1, smooth=True)
        b.ball((x, y + r * .55, h + r * .95), r * .55, "#ff6a3c", sub=1, glow=True)
    return [b]


def money():
    b = Part("Body")
    b.cyl((0, 0, .4), .34, .34, .1, AMBER, rot=(90, 0, 0), segs=14, glow=True)
    b.cyl((0, 0, .4), .4, .4, .07, "#a8741c", rot=(90, 0, 0), segs=14)
    return [b]


MODELS = {
    "worker": worker, "trooper": trooper, "mender": mender, "crawler": crawler, "gunship": gunship,
    "core": core, "barracks": barracks, "foundry": foundry, "habitat": habitat, "turret": turret,
    "airfield": airfield, "workshop": workshop, "uplink": uplink, "mortar": mortar, "hoard": hoard, "shroud": shroud,
    "skitter": skitter, "spitter": spitter, "brute": brute, "wasp": wasp, "gatherer": gatherer,
    "courier": courier, "heart": heart, "spawner": spawner, "spine": spine, "boss": boss,
    "chest_small": lambda: chest("#7d8794", "#3a4250", CYAN, 1.0),
    "chest_large": lambda: chest("#3f8f5a", "#dfe5ea", GREEN, 1.3),
    "chest_legend": lambda: chest("#8d2430", "#e7b65a", "#ff6a5a", 1.55),
    "ore_a": lambda: crystal("#8ff3ff", "#2a86b8", 50, 6, .85, 1.7),
    "ore_b": lambda: crystal("#8ff3ff", "#2a86b8", 54, 5, .8, 1.45),
    "vent": vent, "money": money,
    "rock_a": lambda: boulder(80, (1.1, 1.0, .9)), "rock_b": lambda: boulder(85, (1.25, .9, .7)),
    "spire": spire, "arch": arch, "rubble": rubble,
    "mesa_a": lambda: mesa(90, 1.25), "mesa_b": lambda: mesa(93, .8),
    "ice_a": lambda: ice(100, 6, 1.5), "ice_b": lambda: ice(104, 5, 1.0),
    "mossy_a": lambda: boulder(110, (1.0, 1.0, .95), "#8ba063"), "mossy_b": lambda: boulder(117, (1.2, .85, .7), "#8ba063"),
    "basalt_a": lambda: basalt(120, 1.45), "basalt_b": lambda: basalt(124, .85),
    "ribs": ribs, "growth": growth, "fangs_a": lambda: fangs(130, 5, 1.5), "fangs_b": lambda: fangs(134, 4, 1.0),
}
PROPS = {
    "scrub": lambda: tuft(200, 9, "#a8894e", "#d9bd74", .62, .5), "cactus": cactus, "stones": lambda: stones(210, "#a58a74"),
    "snowdrift": snowdrift, "frost_grass": lambda: tuft(203, 9, "#5f94a8", "#c4eef2", .55, .35), "ice_chip": ice_chip,
    "fern": fern, "mushrooms": mushrooms, "reeds": lambda: tuft(206, 8, "#4d7a44", "#a9cf62", 1.0, .25),
    "ember": ember, "stump": stump, "slag": lambda: stones(214, "#6d6266"),
    "tendrils": tendrils, "pods": pods, "polyps": polyps,
    "tooth": tooth, "eyestalk": eyestalk, "scab": lambda: stones(218, "#8a4c58"),
}
MODELS |= PROPS

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = [a for a in sys.argv[1:] if a in MODELS]    # name models to rebuild just those
    for n, fn in MODELS.items():
        if not only or n in only:
            export(n, fn())
