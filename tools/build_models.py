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
SHELL, SHELL_L = "#3b1f5c", "#6a3a96"                      # brute shell plates
AZURE, AZURE_L = "#3f7fe0", "#8fc4ff"                      # wasp
GLASS, RUBBER, COPPER, HAZARD = "#1d3b57", "#1c2028", "#b57647", "#ffc62e"   # player details
BONE, ACID, MAGENTA = "#f0dfba", "#b6ff3c", "#ff4fb0"


def mix(a, b, k):
    return tuple(x + (y - x) * k for x, y in zip(a, b))


def rgb(h, k=1.0):
    # Kept as sRGB on purpose: Godot's Compatibility renderer uses vertex colours as they
    # are, without converting them. Linear values come out far too dark and too red.
    h = h.lstrip("#")
    return (*(min(1.0, int(h[i:i + 2], 16) / 255 * k) for i in (0, 2, 4)), 1.0)


class Part:
    """One exported object. Coordinates are in model space; pivot becomes the origin.
    With a parent (the name of another part) it moves along with that part."""

    def __init__(self, name, pivot=(0, 0, 0), parent=None):
        self.name, self.pivot, self.parent = name, Vector(pivot), parent
        self.space = Matrix()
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

    def frame(self, c=(0, 0, 0), rot=(0, 0, 0)):
        """Everything added from now on is placed inside this frame. Call without arguments to end."""
        self.space = Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        return self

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
        mat = Matrix.Translation(-self.pivot) @ self.space @ Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        me = bpy.data.meshes.new("tmp")
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        tmp.to_mesh(me)
        tmp.free()
        n = len(self.bm.faces)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        self.bm.faces.ensure_lookup_table()
        self._finish(self.bm.faces[n:], mat, col, glow, smooth, top)

    # --- hard-surface details, for vehicles and buildings
    def prism(self, pts, w, col, c=(0, 0, 0), rot=(0, 0, 0), bevel=0.05, glow=False):
        """A side view pulled out to width w. pts are (y, z) or (y, z, width factor), in order."""
        tmp = bmesh.new()
        sides = [[tmp.verts.new((sx * w / 2 * (q[2] if len(q) > 2 else 1), q[0], q[1])) for q in pts] for sx in (-1, 1)]
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new((sides[0][i], sides[0][j], sides[1][j], sides[1][i]))
        tmp.faces.new(sides[0])
        tmp.faces.new(list(reversed(sides[1])))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        if bevel > 0:
            new = bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
            for f in new["faces"]:
                f.material_index = 1
        self._merge(tmp, c, rot, col, glow)
        return self

    def lathe(self, pts, col, c=(0, 0, 0), rot=(0, 0, 0), segs=12, glow=False, smooth=False, closed=False):
        """Turns (radius, z) points around the z axis: domes, dishes, nozzles. closed joins the
        last point to the first, for rings."""
        tmp = bmesh.new()
        rows = [[tmp.verts.new((max(r, .001) * math.cos(a), max(r, .001) * math.sin(a), z))
                 for a in (2 * math.pi * (k + .5) / segs for k in range(segs))] for r, z in pts]
        for a, b in list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if closed else []):
            for k in range(segs):
                tmp.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
        if not closed:
            tmp.faces.new(list(reversed(rows[0])))
            tmp.faces.new(rows[-1])
        self._merge(tmp, c, rot, col, glow, smooth)
        return self

    def ring(self, c, r_out, r_in, h, col, rot=(0, 0, 0), segs=16, glow=False):
        return self.lathe([(r_out, -h / 2), (r_out, h / 2), (r_in, h / 2), (r_in, -h / 2)], col, c, rot, segs, glow, closed=True)

    def grille(self, c, s, n, rot=(0, 0, 0), col=None, slat=None, glow=False):
        """A vent lying flat: a dark tray of size s = (x, y, z) with n raised slats across it."""
        old = self.space
        self.space = old @ Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        self.box((0, 0, 0), s, col or RUBBER, bevel=0, glow=glow)
        for i in range(n):
            y = (i + .5) / n * s[1] - s[1] / 2
            self.box((0, y, s[2] * .6), (s[0] * .92, s[1] / n * .42, s[2] * .7), slat or STEEL, rot=(24, 0, 0), bevel=0)
        self.space = old
        return self

    def hatch(self, c, r, col, rot=(0, 0, 0), segs=10):
        """A round lid with a rim and a handle, lying flat."""
        old = self.space
        self.space = old @ Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        self.cyl((0, 0, 0), r, r, r * .22, DARK, segs=segs)
        self.cyl((0, 0, r * .16), r * .82, r * .7, r * .22, col, segs=segs)
        self.box((0, 0, r * .32), (r * .8, r * .16, r * .14), STEEL, bevel=0)
        self.space = old
        return self

    def lamp(self, c, r, col, rot=(0, 0, 0)):
        """A small light in a dark socket, shining along its own z axis."""
        self.cyl(c, r * 1.35, r * 1.35, r * .9, DARK, rot=rot, segs=8)
        up = Euler([math.radians(a) for a in rot]).to_matrix() @ Vector((0, 0, r * .5))
        self.cyl(Vector(c) + up, r, r * .8, r * .5, col, rot=rot, segs=8, glow=True)
        return self

    def stripes(self, c, s, n, rot=(0, 0, 0)):
        """Black and yellow warning strip along x."""
        old = self.space
        self.space = old @ Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        for i in range(n):
            self.box(((i + .5) / n * s[0] - s[0] / 2, 0, 0), (s[0] / n, s[1], s[2]), HAZARD if i % 2 else RUBBER, bevel=0)
        self.space = old
        return self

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
    made = {}
    for p in parts:
        me = bpy.data.meshes.new(p.name)
        me.materials.append(mat)
        p.bm.to_mesh(me)
        p.bm.free()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        me.color_attributes.active_color = me.color_attributes["Color"]
        ob = bpy.data.objects.new(p.name, me)
        made[p.name] = (ob, p.pivot)
        up, at = made.get(p.parent, (root, Vector()))    # a parent has to come before its children
        ob.location = p.pivot - at
        ob.parent = up
        bpy.context.scene.collection.objects.link(ob)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              export_vertex_color="NAME", export_vertex_color_name="Color",
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False,
                              export_texcoords=False, export_yup=True, export_animations=False)
    print(f"{name}: {tris} tris, {len(parts)} parts")


# ---------------------------------------------------------------- player units
def worker():
    """Mining rig: tracked chassis, forward cab, open ore bin at the back and a drill arm."""
    b = Part("Body")
    b.prism([(-.62, .34), (-.62, .6), (.42, .62), (.66, .46), (.6, .3)], .66, STEEL, bevel=.04)
    for sx in (-1, 1):
        # tracks: a slanted loop with wheels and a mudguard
        b.prism([(-.68, .3), (-.5, .5), (.44, .5), (.7, .32), (.5, .04), (-.5, .04)], .25, RUBBER, c=(sx * .47, 0, 0), bevel=.04)
        for y in (-.42, 0, .42):
            b.cyl((sx * .6, y, .22), .15, .13, .06, HULL_D, rot=(0, sx * 90, 0), segs=8)
        for i in range(6):
            b.box((sx * .47, -.42 + i * .17, .5), (.25, .06, .05), DARK, bevel=0)
        b.prism([(-.66, .54), (-.6, .6), (.48, .6), (.68, .46), (.66, .42), (.46, .54)], .3, TEAM, c=(sx * .47, 0, 0), bevel=.015)
        b.lamp((sx * .27, .63, .55), .055, AMBER, rot=(-75, 0, 0))
        b.box((sx * .29, -.42, .84), (.07, .62, .36), TEAM, rot=(0, sx * 10, 0), bevel=.02)
    # cab with a wraparound windscreen
    b.prism([(-.02, .58), (-.02, 1.08), (.08, 1.16), (.3, 1.14), (.46, .84), (.52, .58)], .54, TEAM, bevel=.045)
    b.prism([(.3, 1.08), (.485, .8), (.52, .72), (.36, .72)], .44, CYAN, bevel=.02, glow=True)
    for sx in (-1, 1):
        b.box((sx * .275, .19, .93), (.02, .24, .22), GLASS, bevel=0)
    b.box((0, .12, 1.18), (.4, .22, .06), HULL, bevel=.02)
    for sx in (-1, 1):
        b.lamp((sx * .14, .26, 1.2), .045, AMBER, rot=(-70, 0, 0))
    # ore bin
    b.box((0, -.42, .7), (.52, .62, .08), DARK, bevel=0)
    b.box((0, -.73, .82), (.62, .06, .32), HULL_D, rot=(-8, 0, 0), bevel=.02)
    b.stripes((0, -.77, .84), (.56, .02, .1), 6, rot=(-8, 0, 0))
    b.box((0, -.09, .9), (.6, .06, .42), HULL_D, bevel=.02)
    b.tube([(.36, .0, .66), (.38, -.02, 1.1), (.38, -.1, 1.26)], [.05, .05, .055], STEEL, segs=7)
    b.cyl((-.3, -.04, 1.3), .012, .008, .4, STEEL, segs=4)
    arm = Part("Tool", (0, .45, .6))
    arm.prism([(.44, .52), (.44, .68), (.86, .6), (.86, .46)], .2, TEAM, bevel=.03)
    arm.cyl((0, .5, .6), .11, .11, .3, DARK, rot=(0, 90, 0), segs=8)
    for sx in (-1, 1):
        arm.tube([(sx * .13, .5, .45), (sx * .1, .84, .5)], [.035, .035], HULL, segs=5)
    arm.cyl((0, .9, .52), .16, .16, .12, DARK, rot=(-90, 0, 0), segs=10)
    drill = Part("Drill", (0, .96, .52), "Tool")
    drill.lathe([(.15, 0), (.17, .05), (.1, .22), (.02, .42)], HULL, c=(0, .96, .52), rot=(-90, 0, 0), segs=6)
    for i in range(6):
        a = i * 1.05
        drill.box((math.cos(a) * (.15 - .018 * i), 1.0 + i * .055, .52 + math.sin(a) * (.15 - .018 * i)), (.07, .05, .07), COPPER,
                  rot=(0, -math.degrees(a), 0), bevel=0)
    cargo = Part("Cargo", (0, -.45, 1.0))
    for x, y, z, r, k in ((0, -.42, .96, .2, 3), (-.15, -.55, .9, .13, 5), (.16, -.32, .9, .13, 7), (.13, -.58, .88, .1, 9)):
        cargo.ball((x, y, z), (r, r, r * 1.25), CYAN, rot=(k * 9, k * 7, 0), sub=1, noise=.18, seed=k, glow=True)
    return [b, arm, drill, cargo]


def leg(name, x, z, col, foot):
    p = Part(name, (x, 0, z))
    out = 1 if x > 0 else -1
    p.ball((x, 0, z), .13, RUBBER, sub=1)
    p.box((x, .0, z * .74), (.21, .26, z * .42), col, bevel=.05)
    p.box((x + out * .1, 0, z * .78), (.05, .2, z * .3), foot, bevel=.015)
    p.cyl((x, -.01, z * .47), .09, .09, .22, RUBBER, rot=(0, 90, 0), segs=7)
    p.box((x, .13, z * .5), (.2, .1, .17), foot, rot=(8, 0, 0), bevel=.03, taper=.8)       # knee pad
    p.prism([(-.12, .1), (-.15, z * .42), (.12, z * .42), (.16, .1)], .25, foot, c=(x, 0, 0), bevel=.035)
    p.prism([(-.17, 0), (-.16, .1), (-.02, .19), (.12, .16), (.31, .08), (.32, 0)], .27, DARK, c=(x, 0, 0), bevel=.025)
    return p


def trooper():
    """Heavy infantry: broad shoulder plates, a jet pack and a long rifle held across the chest."""
    b = Part("Body")
    b.cyl((0, 0, .84), .2, .22, .22, RUBBER, segs=8)
    b.box((0, 0, .72), (.44, .34, .14), DARK, bevel=.04)
    b.box((0, .18, .7), (.16, .05, .13), HULL_D, bevel=.02)
    for sx in (-1, 1):
        b.box((sx * .23, .06, .71), (.1, .16, .15), STEEL, bevel=.025)
    # chest: wide at the top, with a split team-coloured breastplate
    b.prism([(-.2, .88), (-.22, 1.26), (.14, 1.3), (.26, 1.16), (.2, .9)], .62, HULL, bevel=.05)
    for sx in (-1, 1):
        b.box((sx * .155, .245, 1.09), (.25, .07, .25), TEAM, rot=(10, 0, sx * -8), bevel=.03)
    b.lamp((0, .265, .98), .035, CYAN, rot=(-90, 0, 0))
    b.box((0, .02, 1.3), (.3, .3, .1), DARK, bevel=.04)
    for sx in (-1, 1):
        # shoulder plate with a pale rim, then the arm underneath
        b.prism([(-.2, 1.1), (-.24, 1.3), (-.1, 1.42), (.1, 1.42), (.24, 1.3), (.2, 1.1)], .27, TEAM, c=(sx * .45, 0, 0), bevel=.06)
        b.box((sx * .47, 0, 1.1), (.3, .44, .055), HULL, bevel=.02)
        b.box((sx * .6, 0, 1.24), (.03, .16, .1), HULL, bevel=0)
    b.tube([(.44, 0, 1.14), (.5, .02, .92), (.34, .3, .9)], [.095, .09, .075], RUBBER, segs=7)
    b.tube([(-.44, 0, 1.14), (-.46, .16, .93), (-.1, .5, .94)], [.095, .09, .07], RUBBER, segs=7)
    b.box((.43, .17, .915), (.17, .28, .17), HULL, rot=(0, 0, 28), bevel=.035)
    b.box((-.29, .35, .94), (.16, .3, .16), HULL, rot=(0, 0, -46), bevel=.035)
    # helmet
    b.prism([(-.2, 1.36), (-.22, 1.55), (-.1, 1.7), (.1, 1.69), (.22, 1.56), (.2, 1.42), (.12, 1.34)], .36, HULL, bevel=.055)
    b.prism([(.13, 1.46), (.13, 1.59), (.21, 1.59), (.25, 1.53), (.22, 1.46)], .32, AMBER, bevel=.015, glow=True)
    b.box((0, -.02, 1.7), (.09, .34, .05), TEAM, bevel=.015)
    for sx in (-1, 1):
        b.cyl((sx * .19, -.02, 1.52), .075, .075, .05, STEEL, rot=(0, 90, 0), segs=8)
    b.cyl((-.2, -.08, 1.72), .012, .008, .34, STEEL, segs=4)
    # jet pack
    b.box((0, -.32, 1.12), (.4, .2, .46), STEEL, bevel=.05, taper=.88)
    b.grille((0, -.425, 1.12), (.2, .24, .03), 4, rot=(90, 0, 0))
    for sx in (-1, 1):
        b.cyl((sx * .24, -.36, 1.14), .1, .1, .42, HULL_D, segs=8, bevel=.03)
        b.cyl((sx * .24, -.36, .9), .07, .1, .1, DARK, segs=8)
        b.cyl((sx * .24, -.36, 1.37), .06, .06, .05, TEAM, segs=8)
    gun = Part("Gun", (.3, .1, 1.0))
    gun.frame((.18, .36, .96), (0, 0, 14))
    gun.prism([(-.26, -.09), (-.3, .07), (.3, .1), (.34, -.04), (.1, -.1)], .14, DARK, bevel=.025)
    gun.box((0, -.1, -.16), (.07, .1, .16), DARK, rot=(-14, 0, 0), bevel=.02)
    gun.box((0, .08, -.15), (.09, .13, .19), STEEL, rot=(10, 0, 0), bevel=.02)
    gun.box((0, .46, .03), (.12, .34, .12), HULL_D, bevel=.03)
    gun.cyl((0, .74, .03), .042, .042, .34, STEEL, rot=(90, 0, 0), segs=8)
    gun.cyl((0, .92, .03), .065, .065, .12, DARK, rot=(90, 0, 0), segs=8)
    gun.cyl((0, .1, .16), .045, .045, .24, STEEL, rot=(90, 0, 0), segs=8)
    gun.cyl((0, .225, .16), .035, .035, .02, CYAN, rot=(90, 0, 0), segs=8, glow=True)
    gun.box((0, .02, .1), (.15, .16, .03), TEAM, bevel=0)
    return [b, gun, leg("LegL", -.17, .72, HULL_D, HULL), leg("LegR", .17, .72, HULL_D, HULL)]


MEDIC, MEDIC_D = "#3f9f72", "#2b6e50"


def mender():
    """Field medic: slim, hooded helmet, a big glowing tank on the back and a healing lance."""
    b = Part("Body")
    b.cyl((0, 0, .84), .17, .2, .22, RUBBER, segs=8)
    b.box((0, 0, .72), (.42, .32, .13), DARK, bevel=.04)
    for sx in (-1, 1):
        b.box((sx * .2, .0, .6), (.07, .3, .26), MEDIC, rot=(0, sx * -10, 0), bevel=.025)
        b.box((sx * .24, .1, .73), (.1, .13, .13), HULL, bevel=.025)
    b.prism([(-.18, .88), (-.2, 1.24), (.12, 1.28), (.23, 1.14), (.18, .9)], .52, HULL, bevel=.05)
    b.box((0, .235, 1.08), (.085, .05, .24), GREEN, rot=(8, 0, 0), bevel=0, glow=True)
    b.box((0, .235, 1.08), (.24, .05, .085), GREEN, rot=(8, 0, 0), bevel=0, glow=True)
    b.box((0, .0, 1.29), (.32, .32, .08), MEDIC_D, bevel=.03)
    for sx in (-1, 1):
        b.ball((sx * .36, 0, 1.2), (.17, .21, .16), MEDIC, sub=2)
        b.ring((sx * .36, 0, 1.13), .2, .13, .05, HULL, segs=10)
    b.tube([(.36, 0, 1.13), (.43, .06, .93), (.33, .28, .9)], [.08, .075, .065], RUBBER, segs=7)
    b.tube([(-.36, 0, 1.13), (-.4, .16, .95), (-.02, .42, .9)], [.08, .075, .06], RUBBER, segs=7)
    b.box((.39, .16, .92), (.14, .22, .14), HULL, rot=(0, 0, 24), bevel=.03)
    b.box((-.23, .29, .925), (.13, .26, .13), HULL, rot=(0, 0, -54), bevel=.03)
    b.ball((0, .0, 1.5), (.185, .215, .2), HULL, sub=2)
    b.prism([(-.24, 1.4), (-.25, 1.6), (-.08, 1.73), (.08, 1.7), (-.04, 1.4)], .4, MEDIC, bevel=.05)
    b.prism([(.1, 1.44), (.08, 1.57), (.19, 1.57), (.22, 1.5), (.19, 1.44)], .27, GREEN, bevel=.015, glow=True)
    # tank with a visible glowing core between two caps
    b.box((0, -.22, 1.1), (.34, .1, .5), STEEL, bevel=.03)
    b.cyl((0, -.38, 1.12), .155, .155, .34, GREEN, segs=10, glow=True)
    for z in (.9, 1.12, 1.34):
        b.cyl((0, -.38, z), .19, .19, .1 if z != 1.12 else .05, MEDIC if z != 1.12 else HULL_D, segs=10, bevel=.02)
    b.lathe([(.17, 0), (.13, .08), (.05, .11)], HULL, c=(0, -.38, 1.39), segs=10)
    b.tube([(.1, -.4, 1.44), (.3, -.36, 1.4), (.44, -.12, 1.1), (.42, .12, .86)], [.03] * 4, DARK, segs=5)
    gun = Part("Gun", (.3, .1, 1.0))
    gun.box((.2, .3, .9), (.13, .38, .15), HULL, bevel=.035)
    gun.box((.2, .3, .99), (.06, .26, .04), MEDIC, bevel=0)
    gun.cyl((.2, .54, .9), .085, .06, .12, STEEL, rot=(-90, 0, 0), segs=8)
    for a in (90, 210, 330):
        r = math.radians(a)
        x, z = math.cos(r), math.sin(r)
        gun.tube([(.2 + x * .06, .58, .9 + z * .06), (.2 + x * .13, .68, .9 + z * .13), (.2 + x * .07, .82, .9 + z * .07)], [.025, .025, .01], HULL_D, segs=4)
    gun.ball((.2, .7, .9), .075, GREEN, sub=1, glow=True)
    return [b, gun, leg("LegL", -.16, .72, HULL_D, MEDIC), leg("LegR", .16, .72, HULL_D, MEDIC)]


def crawler():
    """Siege tank: slanted hull, skirted tracks, wedge turret and a long gun that kicks back."""
    b = Part("Body")
    b.prism([(-1.0, .3), (-1.08, .66), (-.9, .84), (.45, .84), (1.04, .56), (.92, .26)], 1.14, HULL, bevel=.05)
    b.prism([(.4, .87), (.98, .59), (1.0, .54), (.4, .8)], .74, TEAM, bevel=.015)
    b.box((0, .98, .4), (.7, .1, .16), DARK, rot=(-16, 0, 0), bevel=.03)
    for sx in (-1, 1):
        b.prism([(-1.12, .42), (-.92, .7), (.86, .7), (1.16, .46), (.86, .03), (-.86, .03)], .42, RUBBER, c=(sx * .76, 0, 0), bevel=.05)
        for i in range(12):
            b.box((sx * .76, -.85 + i * .155, .71), (.42, .07, .05), DARK, bevel=0)
        for i in range(4):
            b.box((sx * .76, 1.03 - i * .075, .24 + abs(i - 2) * .0 - i * .055 + .06), (.42, .05, .06), DARK, rot=(-55, 0, 0), bevel=0)
        for y in (-.72, -.36, 0, .36, .72):
            b.cyl((sx * .97, y, .22), .19, .16, .08, STEEL, rot=(0, sx * 90, 0), segs=10)
            b.cyl((sx * 1.02, y, .22), .07, .06, .05, HULL_D, rot=(0, sx * 90, 0), segs=6)
        # skirt in three plates, and a mudguard
        for y, l in ((-.62, .56), (0, .6), (.62, .56)):
            b.box((sx * .985, y, .52), (.07, l, .3), TEAM if y else HULL, rot=(0, sx * -7, 0), bevel=.03)
        b.prism([(-1.18, .5), (-.95, .79), (.88, .79), (1.2, .52), (1.18, .46), (.86, .73), (-.93, .73), (-1.14, .46)], .46, HULL_D, c=(sx * .76, 0, 0), bevel=.015)
        b.lamp((sx * .5, .97, .62), .065, AMBER, rot=(-70, 0, 0))
        b.box((sx * .42, -1.09, .56), (.18, .04, .09), "#ff5a4a", bevel=0, glow=True)
        b.cyl((sx * .24, -1.08, .4), .09, .09, .2, DARK, rot=(90, 0, 0), segs=8)
        b.box((sx * .78, .25, .8), (.3, 1.1, .05), TEAM, bevel=.015)
        b.box((sx * .76, -.62, .85), (.3, .4, .12), STEEL, bevel=.03)
    b.grille((0, -.86, .855), (.78, .32, .04), 4)
    t = Part("Turret", (0, -.1, .85))
    t.cyl((0, -.1, .9), .54, .5, .13, DARK, segs=16)
    t.prism([(-.74, 1.0, .8), (-.78, 1.3, .7), (-.6, 1.42, .66), (.2, 1.42, .66), (.62, 1.16, .56), (.56, .98, .7), (.1, .95, 1), (-.4, .95, 1)], 1.12, HULL, bevel=.05)
    for sx in (-1, 1):
        t.box((sx * .47, -.12, 1.25), (.1, .66, .28), TEAM, rot=(0, sx * -24, sx * 5), bevel=.03)
        for i in range(3):    # smoke launchers
            t.cyl((sx * (.4 + i * .055), .32 - i * .075, 1.36), .038, .038, .18, DARK, rot=(-52, 0, sx * -24), segs=6)
    t.box((0, -.86, 1.18), (.72, .22, .28), STEEL, bevel=.05)
    t.stripes((0, -.98, 1.18), (.6, .02, .1), 6)
    t.hatch((-.2, -.3, 1.45), .2, HULL_D)
    t.cyl((.22, -.34, 1.47), .13, .11, .12, STEEL, segs=10)
    t.box((.22, -.24, 1.49), (.16, .06, .07), CYAN, bevel=0, glow=True)
    t.box((.24, .18, 1.46), (.17, .22, .13), DARK, bevel=.03)
    t.box((.24, .295, 1.47), (.11, .02, .07), CYAN, bevel=0, glow=True)
    t.box((-.05, .02, 1.435), (.12, .34, .03), TEAM, bevel=0)
    t.cyl((-.38, -.66, 1.75), .014, .008, .75, STEEL, segs=4)
    t.prism([(.42, .99), (.44, 1.32), (.66, 1.29), (.78, 1.21), (.74, 1.05)], .4, STEEL, bevel=.04)
    g = Part("Barrel", (0, .6, 1.15), "Turret")
    g.cyl((0, .95, 1.15), .135, .12, .5, HULL_D, rot=(-90, 0, 0), segs=10, bevel=.02)
    g.cyl((0, 1.45, 1.15), .085, .075, 1.0, DARK, rot=(-90, 0, 0), segs=10)
    g.cyl((0, 1.38, 1.15), .115, .115, .22, STEEL, rot=(-90, 0, 0), segs=10, bevel=.02)
    g.box((0, 1.98, 1.15), (.3, .24, .17), STEEL, bevel=.04)
    g.box((0, 1.98, 1.15), (.32, .07, .1), RUBBER, bevel=0)
    g.cyl((0, 2.11, 1.15), .055, .055, .02, RUBBER, rot=(-90, 0, 0), segs=8)
    s = Part("Struts", (0, 0, 0))
    for sx in (-1, 1):
        for sy in (-1, 1):
            s.tube([(sx * .8, sy * .7, .7), (sx * 1.2, sy * .95, .78), (sx * 1.62, sy * 1.2, .1)], [.13, .13, .08], HULL_D, segs=6)
            s.tube([(sx * .95, sy * .72, .5), (sx * 1.45, sy * 1.08, .32)], [.05, .05], HULL, segs=6)
            s.box((sx * 1.22, sy * .97, .84), (.34, .3, .2), TEAM, rot=(0, 0, sx * sy * 32), bevel=.05)
            s.cyl((sx * 1.62, sy * 1.2, .09), .34, .22, .18, STEEL, segs=8, bevel=.03)
            s.cyl((sx * 1.62, sy * 1.2, .2), .1, .1, .06, AMBER, segs=8, glow=True)
    return [b, t, g, s]


def gunship():
    """Twin tilt-fan attack craft: faceted nose, glass canopy, stub wings with rocket pods, twin tail."""
    b = Part("Body")
    b.prism([(1.3, .44, .3), (1.24, .56, .4), (.72, .74, .9), (-.5, .8, 1), (-1.0, .68, .6), (-1.02, .5, .55), (-.5, .24, .9), (.7, .24, .85)], .64, HULL, bevel=.05)
    b.prism([(1.33, .42, .3), (1.2, .36, .5), (.55, .2, .9), (.5, .34, 1), (.9, .46, .85)], .6, DARK, bevel=.02)
    b.prism([(1.06, .62, .55), (.78, .86, .75), (.34, .94, .8), (.06, .8, .95), (.2, .7, 1), (.9, .6, .9)], .5, GLASS, bevel=.02)
    b.prism([(1.0, .66, .5), (.8, .83, .62), (.62, .885, .66), (.6, .82, .8)], .47, CYAN, c=(0, .012, .012), bevel=0, glow=True)
    b.box((0, .33, .93), (.05, .62, .04), HULL_D, rot=(-3, 0, 0), bevel=0)
    # spine, intakes and engines
    b.prism([(.06, .78), (-.05, .96), (-.75, .9), (-.95, .7)], .3, TEAM, bevel=.035)
    b.grille((0, -.42, .955), (.18, .36, .03), 4, rot=(4, 0, 0))
    for sx in (-1, 1):
        b.prism([(.12, .5), (.12, .8), (-.8, .78), (-.92, .52)], .2, HULL_D, c=(sx * .34, 0, 0), bevel=.035)
        b.box((sx * .34, .13, .65), (.13, .03, .2), RUBBER, bevel=0)
        b.lathe([(.12, 0), (.14, .16), (.1, .16), (.08, .05)], STEEL, c=(sx * .32, -.88, .64), rot=(90, 0, 0), segs=10)
        b.cyl((sx * .32, -.97, .64), .085, .085, .04, CYAN, rot=(90, 0, 0), segs=8, glow=True)
        # tail
        b.box((sx * .2, -1.12, .62), (.07, .5, .1), HULL_D, bevel=.02)
        b.prism([(-1.0, .62), (-1.24, 1.14), (-1.44, 1.14), (-1.4, .62)], .05, TEAM, c=(sx * .28, 0, 0), rot=(0, sx * 12, 0), bevel=.012)
        b.box((sx * .39, -1.34, 1.13), (.05, .22, .04), AMBER, bevel=0, glow=True)
        # stub wing with a pale edge, pod and gun
        b.prism([(.3, .56), (.24, .64), (-.3, .62), (-.34, .56)], .62, TEAM, c=(sx * .6, 0, 0), rot=(0, sx * 5, 0), bevel=.02)
        b.box((sx * .58, .3, .6), (.6, .06, .05), HULL, rot=(0, sx * 5, 0), bevel=0)
        b.cyl((sx * .62, .04, .4), .13, .13, .56, STEEL, rot=(90, 0, 0), segs=8, bevel=.02)
        for a in range(4):
            r = math.radians(45 + a * 90)
            b.cyl((sx * .62 + math.cos(r) * .065, .33, .4 + math.sin(r) * .065), .04, .015, .08, "#ff5a4a", rot=(-90, 0, 0), segs=6)
        # fan duct: an open ring with a hub and spokes
        b.ring((sx * 1.2, 0, .58), .45, .36, .26, HULL, segs=16)
        b.ring((sx * 1.2, 0, .68), .465, .4, .07, TEAM, segs=16)
        b.ring((sx * 1.2, 0, .46), .37, .3, .03, CYAN, segs=16, glow=True)
        for a in (0, 90):
            b.box((sx * 1.2, 0, .52), (.74, .05, .05), DARK, rot=(0, 0, a + 45), bevel=0)
        b.cyl((sx * 1.2, 0, .56), .09, .09, .16, DARK, segs=8)
    b.cyl((0, .95, .2), .1, .08, .1, STEEL, segs=8)
    for sx in (-1, 1):
        b.cyl((sx * .04, 1.2, .2), .028, .028, .5, DARK, rot=(90, 0, 0), segs=6)
    parts = [b]
    for n, sx in (("RotorL", -1), ("RotorR", 1)):
        r = Part(n, (sx * 1.2, 0, .66))
        r.lathe([(.09, -.03), (.08, .05), (.02, .1)], TEAM, c=(sx * 1.2, 0, .66), segs=8)
        for a in (0, 60, 120):
            r.box((sx * 1.2, 0, .66), (.7, .1, .025), HULL_D, rot=(12, 0, a), bevel=0)
        parts.append(r)
    return parts


# ------------------------------------------------------------ player buildings
# Built with the door towards +Y like everything else; Models.make turns buildings round, so
# that the door faces the camera. Parts the game moves: Spin turns, Pump goes up and down and
# Lit (windows and gates) shows only while the building trains something.
def legs4(b, x, y, h=.5):
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * x, sy * y, h * .75), (.42, .42, h * .9), HULL_D, bevel=.08)
            b.cyl((sx * x, sy * y, h * .42), .13, .13, h * .7, STEEL, segs=8)
            b.tube([(sx * x * .74, sy * y * .74, h * 1.0), (sx * x, sy * y, .2)], [.08, .08], STEEL, segs=6)
            b.cyl((sx * x, sy * y, .07), .4, .32, .14, DARK, segs=8)
            b.lathe([(.16, .3), (.2, .16), (.3, 0), (.24, 0), (.14, .14)], DARK, c=(sx * x * .68, sy * y * .68, .16), segs=10)


def gate(b, lit, x, y, w, h, z0=.12, col=AMBER, panes=4):
    """A framed roller door with a ramp. The bright version of its panes goes into the Lit part."""
    b.box((x, y, z0 + h / 2 + .06), (w + .34, .34, h + .3), DARK, bevel=.07)
    b.box((x, y + .13, z0 + h + .17), (w + .4, .2, .1), TEAM, bevel=.03)
    for i in range(panes):
        z = z0 + .08 + (i + .5) * (h - .1) / panes
        b.box((x, y + .18, z), (w, .04, (h - .1) / panes * .72), GLASS, bevel=0)
        lit.box((x, y + .19, z), (w * .98, .05, (h - .1) / panes * .64), col, bevel=0, glow=True)
    for sx in (-1, 1):
        b.box((x + sx * (w / 2 + .09), y + .19, z0 + h / 2), (.1, .06, h), HAZARD, bevel=0)
        b.lamp((x + sx * (w / 2 + .1), y + .2, z0 + h + .17), .055, col, rot=(-90, 0, 0))
    b.prism([(y + .1, z0 + .06), (y + .56, .03), (y + .56, 0), (y + .1, 0)], w + .1, STEEL, c=(x, 0, 0), bevel=0)
    b.stripes((x, y + .5, .055), (w + .1, .09, .02), 8)


def core():
    """The flagship: an octagonal keep with an open command deck, dish, thrusters and gate."""
    b, lit = Part("Body"), Part("Lit")
    turn = (0, 0, 22.5)
    legs4(b, 1.82, 1.82, .55)
    b.cyl((0, 0, .62), 2.0, 2.4, .3, DARK, segs=8, rot=turn)
    b.cyl((0, 0, .98), 2.45, 2.45, .5, HULL_D, segs=8, rot=turn, bevel=.08)
    b.cyl((0, 0, 1.27), 2.48, 2.44, .12, TEAM, segs=8, rot=turn, bevel=.03)
    b.cyl((0, 0, 1.62), 2.34, 1.68, .62, HULL, segs=8, rot=turn, bevel=.05)
    b.cyl((0, 0, 1.97), 1.74, 1.7, .12, STEEL, segs=8, rot=turn, bevel=.03)
    for i in range(8):
        a = i * 45
        b.frame(rot=(0, 0, a))
        # lower wall: windows on the straight sides, vents on the diagonal ones
        if i % 2 == 0 and i:
            b.box((0, 2.27, .98), (1.0, .06, .26), DARK, bevel=.02)
            for x in (-.3, 0, .3):
                b.box((x, 2.31, .98), (.24, .03, .15), CYAN, bevel=0, glow=True)
        elif i % 2:
            b.grille((0, 2.28, .98), (.7, .28, .05), 3, rot=(-90, 0, 0))
        # sloping roof plates with a seam between them
        b.box((0, 1.88, 1.64), (1.12, .52, .06), HULL if i % 2 else HULL_D, rot=(-43, 0, 0), bevel=.03)
        if i % 2 == 0:
            b.box((-.3, 1.86, 1.68), (.16, .4, .05), TEAM, rot=(-43, 0, 0), bevel=0)
            b.box((.18, 1.9, 1.66), (.44, .24, .05), STEEL, rot=(-43, 0, 0), bevel=.015)
        b.tube([(.93, 2.18, 1.3), (.66, 1.58, 2.0)], [.06, .05], STEEL, segs=5)
    b.frame()
    # deck and command tower
    b.cyl((0, 0, 2.2), 1.2, 1.08, .46, HULL_D, segs=8, rot=turn, bevel=.05)
    b.cyl((0, 0, 2.5), 1.16, 1.24, .2, GLASS, segs=8, rot=turn)
    for i in range(8):
        b.frame(rot=(0, 0, i * 45))
        b.box((0, 1.1, 2.5), (.72, .04, .14), AMBER, rot=(6, 0, 0), bevel=0, glow=True)
        lit.frame(rot=(0, 0, i * 45))
        lit.box((0, 1.12, 2.5), (.8, .05, .19), "#fff0b0", rot=(6, 0, 0), bevel=0, glow=True)
    b.frame()
    lit.frame()
    b.cyl((0, 0, 2.68), 1.32, 1.2, .16, TEAM, segs=8, rot=turn, bevel=.04)
    b.cyl((0, 0, 2.8), 1.0, .85, .12, HULL, segs=8, rot=turn, bevel=.03)
    b.hatch((-.55, .3, 2.88), .2, HULL_D)
    b.grille((.5, -.35, 2.88), (.4, .34, .05), 3)
    b.cyl((.6, .45, 3.2), .025, .015, .8, STEEL, segs=5)
    b.lamp((.6, .45, 3.6), .05, "#ff5a4a")
    b.cyl((0, 0, 2.95), .3, .24, .22, STEEL, segs=10)
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        x, y = math.cos(r) * 1.98, math.sin(r) * 1.98
        b.cyl((x, y, 1.5), .36, .32, .9, HULL_D, segs=10, bevel=.05)
        b.cyl((x, y, 1.72), .37, .37, .1, TEAM, segs=10)
        b.cyl((x, y, 1.35), .39, .39, .1, STEEL, segs=10)
        b.ring((x, y, 1.99), .3, .19, .12, DARK, segs=10)
        b.cyl((x, y, 1.97), .19, .19, .06, CYAN, segs=10, glow=True)
        b.tube([(x * .84, y * .84, 1.6), (x * .7, y * .7, 1.9), (x * .55, y * .55, 2.05)], [.07, .07, .07], COPPER, segs=6)
    gate(b, lit, 0, 2.22, 1.25, .78, z0=.2)
    d = Part("Spin", (0, 0, 3.1))
    d.cyl((0, 0, 3.12), .16, .12, .22, DARK, segs=8)
    d.box((0, 0, 3.27), (.5, .2, .14), STEEL, bevel=.03)
    d.lathe([(.06, 0), (.34, .06), (.55, .2), (.6, .3), (.53, .24), (.32, .12), (.05, .07)], HULL, c=(.05, 0, 3.45), rot=(0, 62, 0), segs=12)
    d.tube([(.3, 0, 3.6), (.62, 0, 3.78)], [.025, .02], STEEL, segs=4)
    d.ball((.64, 0, 3.79), .07, CYAN, sub=1, glow=True)
    d.box((-.36, 0, 3.34), (.3, .3, .26), TEAM, bevel=.05)
    return [b, lit, d]


def barracks():
    """A long hall under a ribbed barrel roof, a muster gate and a control tower."""
    b, lit = Part("Body"), Part("Lit")
    legs4(b, 1.6, 1.55, .42)
    b.box((0, 0, .5), (3.7, 3.6, .24), DARK, bevel=.05)
    b.box((0, 0, .68), (3.8, 3.7, .14), TEAM, bevel=.04)
    # hall along y on the left
    arc = [(math.cos(math.radians(a)), math.sin(math.radians(a))) for a in range(0, 181, 20)]
    b.prism([(.62 + 0, .72)] + [(-.62 + .0 + 1.24 * (x + 1) / 2 * 1.0, 1.25 + z * .72) for x, z in arc] + [(-.62, .72)], 3.3, HULL,
            c=(-.75, 0, 0), rot=(0, 0, 90), bevel=0)
    b.box((-.75, 0, 1.0), (1.72, 3.36, .62), HULL_D, bevel=.06)
    for i, y in enumerate((-1.5, -.75, 0, .75, 1.5)):
        b.prism([(.7, .72)] + [(-.7 + 1.4 * (x + 1) / 2, 1.25 + z * .8) for x, z in arc] + [(-.7, .72)], .16, STEEL if i % 2 else TEAM,
                c=(-.75, y, 0), rot=(0, 0, 90), bevel=0)
        if i < 4:
            for sx in (-1, 1):
                b.box((-.75 + sx * .87, y + .375, 1.06), (.05, .44, .2), DARK, bevel=.01)
                b.box((-.75 + sx * .89, y + .375, 1.06), (.04, .36, .11), "#a8804a", bevel=0)
                lit.box((-.75 + sx * .9, y + .375, 1.06), (.04, .38, .13), AMBER, bevel=0, glow=True)
            b.box((-.75, y + .375, 2.0), (.34, .4, .08), HULL_D, bevel=.02)
    b.grille((-.75, .375, 2.06), (.24, .3, .04), 3)
    b.grille((-.75, -.375, 2.06), (.24, .3, .04), 3)
    b.box((-.75, 1.7, 1.42), (.62, .05, .34), TEAM, bevel=.02)       # chevron board over the end wall
    for z in (1.36, 1.48):
        for sx in (-1, 1):
            b.box((-.75 + sx * .09, 1.74, z), (.2, .03, .05), HULL, rot=(0, sx * 28, 0), bevel=0)
    b.box((-.75, 1.7, .98), (.9, .06, .2), DARK, bevel=.01)
    b.box((-.75, 1.74, .98), (.8, .03, .1), AMBER, bevel=0, glow=True)
    # entrance block with a flat roof
    b.box((1.02, .35, 1.1), (1.45, 2.4, .8), HULL, bevel=.1)
    b.box((1.02, .35, 1.53), (1.2, 2.1, .1), STEEL, bevel=.03)
    gate(b, lit, 1.02, 1.74, .9, .86, z0=.16, col=CYAN, panes=3)
    b.box((1.02, .95, 1.6), (.62, .5, .12), HULL_D, bevel=.03)
    b.cyl((1.02, .95, 1.66), .2, .2, .06, DARK, segs=12)
    b.grille((1.3, .1, 1.6), (.44, .6, .06), 5)
    b.box((.7, .05, 1.66), (.3, .5, .2), STEEL, bevel=.04)
    b.tube([(.62, -.2, 1.66), (.3, -.5, 1.62), (.1, -.5, 1.5)], [.06, .06, .06], COPPER, segs=6)
    # tower at the back
    b.box((1.05, -1.2, 1.4), (1.1, 1.0, 1.5), HULL_D, bevel=.09, taper=.86)
    b.box((1.05, -1.2, 2.2), (1.2, 1.1, .1), STEEL, bevel=.03)
    b.box((1.05, -1.2, 2.42), (1.0, .92, .36), GLASS, bevel=.03, taper=1.12)
    for sy in (-1, 1):
        b.box((1.05, -1.2 + sy * .49, 2.42), (.8, .03, .16), CYAN, rot=(sy * -8, 0, 0), bevel=0, glow=True)
    for sx in (-1, 1):
        b.box((1.05 + sx * .535, -1.2, 2.42), (.03, .7, .16), CYAN, rot=(0, sx * 8, 0), bevel=0, glow=True)
    b.box((1.05, -1.2, 2.66), (1.24, 1.12, .12), TEAM, bevel=.04)
    b.hatch((1.25, -1.35, 2.74), .17, HULL_D)
    b.cyl((.68, -1.52, 3.1), .03, .015, .85, STEEL, segs=5)
    b.lamp((.68, -1.52, 3.53), .05, "#ff5a4a")
    b.box((1.62, -.55, .95), (.36, .7, .5), STEEL, bevel=.05)
    d = Part("Spin", (.95, -1.05, 2.8))
    d.cyl((.95, -1.05, 2.82), .06, .05, .24, DARK, segs=8)
    d.box((.95, -1.05, 2.98), (.74, .07, .2), HULL, bevel=.02)
    d.box((.95, -1.0, 2.98), (.62, .04, .08), STEEL, bevel=0)
    return [b, lit, d]


def foundry():
    """Heavy works: smelter with a glowing throat, two stacks, pipes, a tank and a gantry crane."""
    b, lit = Part("Body"), Part("Lit")
    legs4(b, 1.6, 1.55, .42)
    b.box((0, 0, .5), (3.7, 3.6, .24), DARK, bevel=.05)
    b.box((0, 0, .7), (3.8, 3.7, .18), STEEL, bevel=.05)
    # assembly bay in front, with a slanted roof
    b.prism([(-.35, .75), (-.35, 1.9), (.9, 1.9), (1.62, 1.5), (1.62, .75)], 2.7, HULL, c=(-.35, 0, 0), bevel=.08)
    b.prism([(.95, 1.93), (1.56, 1.59), (1.52, 1.52), (.95, 1.84)], 1.9, TEAM, c=(-.35, 0, 0), bevel=.01)
    gate(b, lit, -.35, 1.76, 1.8, .96, z0=.18, panes=5)
    for x in (-1.25, -.35, .55):
        b.box((x, .3, 1.93), (.09, 1.1, .1), STEEL, bevel=.02)
    for x in (-.8, .1):      # skylights
        b.box((x, .3, 1.92), (.66, .86, .06), DARK, bevel=.02)
        for y in (.08, .5):
            b.box((x, y, 1.95), (.54, .34, .04), GLASS, bevel=0)
            lit.box((x, y, 1.965), (.54, .34, .04), AMBER, bevel=0, glow=True)
    b.box((-1.74, .6, 1.2), (.1, 1.5, .5), HULL_D, bevel=.03)
    b.grille((-1.8, .6, 1.2), (1.2, .36, .05), 4, rot=(90, 0, -90))
    # smelter at the back with a molten throat
    b.cyl((-.75, -1.0, 1.3), .92, .8, 1.2, HULL_D, segs=12, bevel=.06)
    b.cyl((-.75, -1.0, 1.05), .96, .96, .14, STEEL, segs=12)
    b.cyl((-.75, -1.0, 1.55), .9, .88, .14, TEAM, segs=12)
    b.ring((-.75, -1.0, 1.98), .74, .5, .2, DARK, segs=12)
    b.cyl((-.75, -1.0, 1.93), .5, .5, .06, "#c8501c", segs=12, glow=True)
    lit.cyl((-.75, -1.0, 1.99), .48, .48, .04, "#ffc45a", segs=12, glow=True)
    for a in range(6):
        r = math.radians(a * 60)
        b.box((-.75 + math.cos(r) * .92, -1.0 + math.sin(r) * .92, 1.3), (.1, .1, 1.1), STEEL, rot=(0, 0, a * 60), bevel=0)
    # stacks
    for x, y, h in ((.62, -1.3, 1.9), (1.3, -1.3, 1.6)):
        b.cyl((x, y, .9), .36, .34, .4, DARK, segs=12, bevel=.03)
        b.cyl((x, y, .9 + h / 2), .29, .22, h, STEEL, segs=12)
        b.cyl((x, y, .9 + h * .55), .27, .26, .14, HULL_D, segs=12)
        b.cyl((x, y, .84 + h), .27, .27, .16, TEAM, segs=12, bevel=.02)
        b.ring((x, y, .95 + h), .24, .15, .1, DARK, segs=12)
        b.cyl((x, y, .92 + h), .15, .15, .05, "#ff7a2a", segs=10, glow=True)
    # pressure tank and pipes on the right
    b.lathe([(.05, 0), (.28, .05), (.4, .18), (.4, .95), (.28, 1.08), (.05, 1.13)], HULL, c=(1.42, .42, .78), segs=12)
    b.cyl((1.42, .42, 1.15), .415, .415, .1, TEAM, segs=12)
    b.cyl((1.42, .42, 1.95), .09, .09, .16, STEEL, segs=8)
    b.tube([(1.42, .42, 2.0), (1.42, .1, 2.02), (1.42, -.5, 1.7), (1.3, -1.0, 1.4)], [.07] * 4, COPPER, segs=6)
    b.tube([(1.12, .3, 1.0), (.95, -.3, 1.0), (.6, -.7, 1.0), (.1, -.9, 1.0)], [.08] * 4, COPPER, segs=6)
    b.tube([(1.12, .55, 1.3), (1.05, .3, 1.35), (.95, -.4, 1.35)], [.055] * 3, HULL_D, segs=6)
    b.box((1.45, 1.35, 1.02), (.62, .7, .5), HULL_D, bevel=.06)
    b.box((1.45, 1.71, 1.08), (.4, .03, .16), CYAN, bevel=0, glow=True)
    b.grille((1.45, 1.35, 1.28), (.4, .44, .05), 4)
    # crane
    b.cyl((.62, -.2, 1.9), .2, .17, 1.5, STEEL, segs=8, bevel=.02)
    b.cyl((.62, -.2, 2.62), .25, .25, .12, DARK, segs=10)
    d = Part("Spin", (.62, -.2, 2.7))
    d.box((.62, -.2, 2.82), (.36, .42, .26), TEAM, bevel=.05)
    d.box((.62, .02, 2.86), (.2, .03, .12), CYAN, bevel=0, glow=True)
    d.box((.62, .62, 2.98), (.16, 1.7, .1), HAZARD, bevel=.02)
    for i in range(5):
        d.box((.62, .1 + i * .3, 2.88), (.05, .05, .2), STEEL, rot=(40 if i % 2 else -40, 0, 0), bevel=0)
    d.box((.62, -.56, 2.88), (.34, .32, .26), DARK, bevel=.04)
    d.cyl((.62, 1.3, 2.72), .015, .015, .5, DARK, segs=4)
    d.box((.62, 1.3, 2.44), (.2, .14, .12), HAZARD, bevel=.02)
    p = Part("Pump", (.05, -1.62, 1.4))
    p.cyl((.05, -1.55, 1.5), .17, .17, .3, HULL, segs=10, bevel=.03)
    p.cyl((.05, -1.55, 1.2), .07, .07, .5, STEEL, segs=8)
    b.cyl((.05, -1.55, .95), .2, .2, .4, DARK, segs=10)
    return [b, lit, d, p]


def habitat():
    """Living dome: ribbed shell with windows, an airlock and a turning roof fan."""
    b = Part("Body")
    b.box((0, 0, .1), (1.9, 1.9, .2), DARK, bevel=.05)
    b.cyl((0, 0, .3), .94, .9, .24, STEEL, segs=12, bevel=.04)
    b.cyl((0, 0, .5), .87, .87, .3, HULL_D, segs=12)
    b.cyl((0, 0, .68), .92, .9, .1, TEAM, segs=12, bevel=.02)
    b.lathe([(.86, .7), (.84, .92), (.72, 1.16), (.5, 1.36), (.3, 1.42)], HULL, segs=12)
    for i in range(12):
        a = i * 30
        b.frame(rot=(0, 0, a))
        if i % 2 == 0:
            b.tube([(0, .88, .68), (0, .86, .94), (0, .73, 1.19), (0, .5, 1.39)], [.045, .045, .04, .035], STEEL, segs=5)
        b.frame(rot=(0, 0, a + 15))
        if i not in (0, 11):
            b.box((0, .83, .5), (.24, .05, .14), DARK, bevel=0)
            b.box((0, .85, .5), (.18, .04, .08), AMBER if i % 3 else CYAN, bevel=0, glow=True)
        if i % 3 == 1:
            b.box((0, .79, .98), (.22, .05, .18), GLASS, rot=(28, 0, 0), bevel=.01)
        if i % 3 == 2:
            b.box((0, .66, 1.24), (.2, .2, .04), TEAM, rot=(-48, 0, 0), bevel=.01)
    b.frame()
    # airlock
    b.prism([(.55, .2), (.55, .82), (.72, .9), (1.02, .84), (1.08, .2)], .56, HULL_D, bevel=.05)
    b.box((0, 1.07, .48), (.36, .05, .5), DARK, bevel=.02)
    b.box((0, 1.09, .54), (.24, .04, .26), CYAN, bevel=0, glow=True)
    b.lamp((0, 1.06, .8), .04, AMBER, rot=(-90, 0, 0))
    b.stripes((0, 1.06, .21), (.5, .12, .02), 6)
    # corner equipment
    b.box((.74, -.74, .4), (.34, .34, .44), HULL, bevel=.05)
    b.grille((.74, -.74, .63), (.24, .24, .03), 3)
    b.lathe([(.03, 0), (.13, .04), (.15, .1), (.15, .5), (.11, .58), (.03, .61)], HULL, c=(-.76, -.72, .2), segs=8)
    b.cyl((-.76, -.72, .5), .16, .16, .07, TEAM, segs=8)
    b.tube([(-.76, -.72, .78), (-.6, -.6, .92), (-.5, -.5, .95)], [.035] * 3, COPPER, segs=5)
    b.box((-.76, .7, .34), (.3, .26, .3), STEEL, bevel=.04)
    b.cyl((.72, .72, .75), .018, .012, 1.1, STEEL, segs=4)
    b.lamp((.72, .72, 1.3), .035, "#ff5a4a")
    b.ring((0, 0, 1.45), .33, .25, .16, DARK, segs=12)
    b.cyl((0, 0, 1.4), .26, .26, .05, RUBBER, segs=12)
    d = Part("Spin", (0, 0, 1.47))
    d.cyl((0, 0, 1.48), .06, .05, .1, TEAM, segs=8)
    for a in (0, 60, 120):
        d.box((0, 0, 1.47), (.46, .09, .02), HULL_D, rot=(14, 0, a), bevel=0)
    return [b, d]


def turret():
    """Sentry: bunker foot, armoured collar and a wedge head with twin guns that kick back."""
    b = Part("Body")
    b.cyl((0, 0, .12), .98, .94, .24, DARK, segs=8, rot=(0, 0, 22.5), bevel=.04)
    b.cyl((0, 0, .32), .82, .7, .2, STEEL, segs=8, rot=(0, 0, 22.5), bevel=.03)
    for a in (45, 135, 225, 315):
        b.frame(rot=(0, 0, a))
        b.prism([(.4, .3), (.4, .78), (.6, .74), (1.12, .22), (1.12, .04), (.8, .04)], .26, HULL, bevel=.04)
        b.box((0, .84, .57), (.18, .34, .04), TEAM, rot=(-45, 0, 0), bevel=.01)
        b.cyl((0, 1.0, .1), .1, .1, .2, STEEL, segs=6)
    for a in (0, 90, 180, 270):
        b.frame(rot=(0, 0, a))
        b.box((0, .72, .46), (.3, .06, .16), DARK, bevel=.01)
        b.box((0, .76, .46), (.2, .03, .07), CYAN, bevel=0, glow=True)
    b.frame()
    b.cyl((0, 0, .72), .5, .42, .62, HULL_D, segs=10, bevel=.04)
    b.cyl((0, 0, 1.02), .5, .5, .1, TEAM, segs=10, bevel=.02)
    b.cyl((0, 0, 1.13), .4, .4, .14, DARK, segs=10)
    t = Part("Turret", (0, 0, 1.25))
    t.prism([(-.56, 1.2, .8), (-.6, 1.62, .7), (-.36, 1.78, .66), (.12, 1.76, .66), (.52, 1.46, .5), (.5, 1.24, .62)], .72, HULL, bevel=.05)
    t.prism([(-.3, 1.81), (.12, 1.79), (.48, 1.5), (.44, 1.46), (.1, 1.72), (-.3, 1.74)], .24, TEAM, bevel=.01)
    t.prism([(.36, 1.63), (.56, 1.46), (.56, 1.34), (.36, 1.38)], .3, AMBER, bevel=0, glow=True)
    t.box((0, -.64, 1.42), (.42, .2, .34), STEEL, bevel=.04)
    t.grille((0, -.75, 1.42), (.3, .22, .03), 3, rot=(90, 0, 0))
    t.cyl((-.2, -.36, 2.0), .014, .008, .55, STEEL, segs=4)
    t.box((.16, -.24, 1.83), (.14, .2, .12), DARK, bevel=.02)
    t.box((.16, -.13, 1.84), (.09, .02, .06), CYAN, bevel=0, glow=True)
    for sx in (-1, 1):
        t.box((sx * .46, -.02, 1.44), (.24, .62, .34), HULL_D, bevel=.06)
        t.box((sx * .59, -.02, 1.46), (.04, .4, .18), TEAM, bevel=.01)
        t.cyl((sx * .46, -.34, 1.42), .15, .15, .2, DARK, rot=(0, 90, 0), segs=10)
    g = Part("Barrel", (0, .3, 1.42), "Turret")
    for sx in (-1, 1):
        g.cyl((sx * .46, .5, 1.42), .1, .09, .5, STEEL, rot=(-90, 0, 0), segs=8)
        g.cyl((sx * .46, .9, 1.42), .055, .055, .6, DARK, rot=(-90, 0, 0), segs=8)
        g.cyl((sx * .46, 1.2, 1.42), .085, .085, .16, HULL_D, rot=(-90, 0, 0), segs=8)
    return [b, t, g]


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
    """A wide slab: three dark overlapping shell plates and a horned head plate. The pale lip
    and the glowing seam behind each plate keep it readable on purple ground."""
    b = Part("Body")
    b.ball((0, -.1, 1.0), (.86, 1.1, .66), UNDER, sub=2, top=PURPLE, smooth=True)
    for i, (y, w, z) in enumerate(((-.78, .8, 1.3), (-.2, 1.08, 1.5), (.42, 1.0, 1.42))):
        b.ball((0, y, z), (w, .56, .38), SHELL, rot=(-16, 0, 0), sub=3, top=SHELL_L, smooth=True)
        b.ball((0, y - .1, z - .015), (w * 1.05, .57, .35), BONE, rot=(-16, 0, 0), sub=3, smooth=True)
        b.ball((0, y - .155, z - .025), (w * 1.0, .57, .335), MAGENTA, rot=(-16, 0, 0), sub=3, glow=True)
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
