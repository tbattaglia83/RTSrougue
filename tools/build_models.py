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
    bake_ao(parts, min(size * .55, 2.5), name not in ("owl", "vulture", "money"))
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


# ----------------------------------------------------- newer player buildings
def airfield():
    """A wide lit landing deck with a hangar and a slim control tower behind it."""
    b, lit = Part("Body"), Part("Lit")
    legs4(b, 1.6, 1.6, .42)
    b.box((0, 0, .5), (3.7, 3.7, .24), DARK, bevel=.05)
    b.box((0, 0, .7), (3.9, 3.9, .2), HULL_D, bevel=.06)
    b.box((0, 0, .66), (3.96, 3.96, .07), TEAM, bevel=.02)
    for x in (-1.3, 0, 1.3):        # deck plates with seams between them
        for y in (-.2, 1.2):
            b.box((x, y, .82), (1.24, 1.34, .05), STEEL if (x == 0) == (y > 0) else HULL_D, bevel=.02)
    # landing pad
    c = (.38, .5)
    b.cyl((*c, .86), 1.4, 1.36, .1, DARK, segs=24, bevel=.02)
    b.ring((*c, .925), 1.26, 1.1, .03, TEAM, segs=24)
    b.cyl((*c, .915), 1.08, 1.08, .02, RUBBER, segs=24)
    for a in (45, 135):
        b.box((*c, .935), (1.3, .17, .02), HULL, rot=(0, 0, a), bevel=0)
    b.ring((*c, .94), .5, .42, .02, HAZARD, segs=20)
    for k in range(12):
        a = 2 * math.pi * k / 12
        x, y = c[0] + math.cos(a) * 1.33, c[1] + math.sin(a) * 1.33
        b.lamp((x, y, .93), .045, CYAN if k % 3 else AMBER)
        lit.cyl((x, y, .97), .075, .05, .04, "#fff0b0", segs=8, glow=True)
    b.stripes((.38, 1.9, .84), (2.3, .1, .03), 16)
    for k in range(3):      # approach arrows, brighter while a Gunship is on its way
        for sx in (-1, 1):
            b.box((-1.42 + sx * .11, 1.6 - k * .34, .86), (.3, .09, .03), HAZARD, rot=(0, 0, sx * -32), bevel=0)
            lit.box((-1.42 + sx * .11, 1.6 - k * .34, .875), (.28, .07, .03), AMBER, rot=(0, 0, sx * -32), bevel=0, glow=True)
    # hangar along the back
    arc = [(math.cos(math.radians(a)), math.sin(math.radians(a))) for a in range(0, 181, 20)]
    for x, w, k, col in ((.72, 2.1, 1.0, HULL), (-.2, .14, 1.07, TEAM), (.72, .14, 1.07, STEEL), (1.64, .14, 1.07, TEAM)):
        b.prism([(-1.38 + .52 * k, .8)] + [(-1.38 + .52 * k * a, 1.05 + .5 * k * z) for a, z in arc] + [(-1.38 - .52 * k, .8)], w, col, c=(x, 0, 0), bevel=0)
    b.box((.72, -.84, 1.1), (1.5, .1, .5), DARK, bevel=.03)
    for k in range(4):
        b.box((.72, -.78, .93 + k * .11), (1.36, .03, .075), GLASS, bevel=0)
        lit.box((.72, -.77, .93 + k * .11), (1.34, .04, .065), CYAN, bevel=0, glow=True)
    for x in (.25, 1.18):
        b.grille((x, -1.38, 1.57), (.5, .4, .05), 4)
    # control tower
    b.box((-1.28, -1.28, 1.08), (1.1, 1.1, .6), HULL, bevel=.08, taper=.9)
    b.box((-1.28, -.74, 1.1), (.44, .06, .34), DARK, bevel=.02)
    b.box((-1.28, -.7, 1.12), (.32, .03, .2), CYAN, bevel=0, glow=True)
    b.box((-1.28, -1.28, 1.8), (.6, .6, .95), HULL_D, bevel=.05, taper=.84)
    b.box((-1.28, -1.28, 1.62), (.62, .62, .09), TEAM, bevel=.02)
    b.tube([(-.9, -1.4, 1.35), (-.92, -1.4, 1.8), (-1.02, -1.36, 2.15)], [.05, .05, .05], COPPER, segs=6)
    turn = (0, 0, 22.5)
    b.cyl((-1.28, -1.28, 2.3), .42, .62, .16, STEEL, segs=8, rot=turn)
    b.cyl((-1.28, -1.28, 2.5), .6, .7, .28, GLASS, segs=8, rot=turn)
    for k in range(8):
        b.frame((-1.28, -1.28, 0), (0, 0, k * 45))
        b.box((0, .61, 2.5), (.4, .03, .17), CYAN, rot=(-14, 0, 0), bevel=0, glow=True)
    b.frame()
    b.cyl((-1.28, -1.28, 2.69), .8, .66, .12, TEAM, segs=8, rot=turn, bevel=.03)
    b.hatch((-1.5, -1.45, 2.76), .14, HULL_D)
    b.cyl((-.92, -1.6, 3.0), .02, .012, .6, STEEL, segs=4)
    b.lamp((-.92, -1.6, 3.3), .045, "#ff5a4a")
    # fuel tanks at the side
    for y in (-.3, .16):
        b.lathe([(.04, 0), (.17, .04), (.2, .12), (.2, .5), (.14, .6), (.04, .63)], HULL, c=(-1.62, y, .82), segs=10)
        b.cyl((-1.62, y, 1.1), .21, .21, .08, TEAM, segs=10)
    b.tube([(-1.5, .3, .95), (-1.3, .5, .93), (-1.05, .5, .9)], [.045] * 3, COPPER, segs=6)
    d = Part("Spin", (-1.28, -1.28, 2.76))
    d.cyl((-1.28, -1.28, 2.84), .06, .05, .2, DARK, segs=8)
    d.box((-1.28, -1.28, 3.0), (.95, .08, .2), HULL, rot=(10, 0, 0), bevel=.02)
    d.box((-1.28, -1.22, 3.0), (.8, .04, .08), STEEL, rot=(10, 0, 0), bevel=0)
    return [b, lit, d]


def workshop():
    """Saw-tooth roof with skylights, a big cog turning on a tower and a stamping press."""
    b, lit = Part("Body"), Part("Lit")
    legs4(b, 1.12, 1.12, .36)
    b.box((0, 0, .44), (2.7, 2.7, .2), DARK, bevel=.05)
    b.box((0, 0, .6), (2.86, 2.86, .14), TEAM, bevel=.04)
    b.box((-.4, -.05, 1.02), (1.86, 2.5, .72), HULL, bevel=.08)
    b.box((-.4, -.05, .8), (1.92, 2.56, .12), STEEL, bevel=.02)
    for k in range(3):      # saw teeth: the lit face looks to the front
        y = -.86 + k * .82
        b.prism([(y - .4, 1.36), (y + .4, 1.36), (y + .4, 1.86), (y + .3, 1.88)], 1.84, HULL_D, c=(-.4, 0, 0), bevel=.02)
        b.prism([(y - .38, 1.41), (y + .3, 1.92), (y + .34, 1.88), (y - .34, 1.38)], 1.3, TEAM, c=(-.4, 0, 0), bevel=0)
        b.box((-.4, y + .41, 1.62), (1.6, .03, .34), GLASS, bevel=0)
        for x in (-.93, -.4, .13):
            b.box((x, y + .425, 1.62), (.42, .03, .1), AMBER, bevel=0, glow=True)
            lit.box((x, y + .43, 1.62), (.48, .04, .3), "#ffd98a", bevel=0, glow=True)
    b.box((-1.36, -.1, 1.05), (.08, 1.3, .36), HULL_D, bevel=.02)
    b.grille((-1.41, -.1, 1.05), (1.0, .28, .05), 4, rot=(90, 0, -90))
    gate(b, lit, -.4, 1.24, 1.05, .72, z0=.16, col=CYAN, panes=4)
    # tower that carries the cog
    b.cyl((.95, .3, .82), .5, .46, .3, DARK, segs=10, bevel=.03)
    b.cyl((.95, .3, 1.32), .38, .32, .9, STEEL, segs=10, bevel=.04)
    b.cyl((.95, .3, 1.12), .42, .42, .1, TEAM, segs=10)
    b.cyl((.95, .3, 1.58), .37, .37, .07, CYAN, segs=10, glow=True)
    b.ring((.95, .3, 1.82), .4, .26, .1, DARK, segs=12)
    for k in range(4):
        r = math.radians(45 + 90 * k)
        b.box((.95 + math.cos(r) * .39, .3 + math.sin(r) * .39, 1.3), (.08, .08, .8), HULL_D, rot=(0, 0, 45 + 90 * k), bevel=0)
    # stack, tank and pipes at the back
    b.cyl((1.0, -.98, 1.0), .27, .25, .7, DARK, segs=10, bevel=.03)
    b.cyl((1.0, -.98, 1.75), .2, .16, 1.0, STEEL, segs=10)
    b.cyl((1.0, -.98, 2.18), .2, .2, .13, TEAM, segs=10, bevel=.02)
    b.ring((1.0, -.98, 2.28), .18, .11, .08, DARK, segs=10)
    b.cyl((1.0, -.98, 2.26), .11, .11, .04, "#ff7a2a", segs=8, glow=True)
    b.tube([(1.0, -.7, 1.2), (1.25, -.5, 1.2), (1.28, -.1, 1.1), (1.2, .1, 1.0)], [.07] * 4, COPPER, segs=6)
    b.tube([(.75, -1.0, 1.45), (.45, -1.05, 1.55), (.2, -1.1, 1.5)], [.05] * 3, COPPER, segs=6)
    # crates and a lamp post beside the gate
    b.box((.98, 1.05, .86), (.5, .46, .36), HULL_D, rot=(0, 0, 12), bevel=.05)
    b.box((.98, 1.05, .87), (.54, .1, .38), TEAM, rot=(0, 0, 12), bevel=.01)
    b.box((1.0, 1.02, 1.12), (.28, .26, .18), STEEL, rot=(0, 0, -14), bevel=.03)
    b.lamp((-1.2, 1.25, 1.44), .06, AMBER, rot=(-70, 0, 0))
    g = Part("Spin", (.95, .3, 1.95))
    g.ring((.95, .3, 2.0), .58, .4, .18, HULL, segs=16)
    g.cyl((.95, .3, 2.0), .17, .15, .26, DARK, segs=10)
    g.cyl((.95, .3, 2.15), .1, .08, .06, AMBER, segs=8, glow=True)
    for k in range(8):
        a = 2 * math.pi * k / 8
        g.box((.95 + math.cos(a) * .64, .3 + math.sin(a) * .64, 2.0), (.22, .18, .16), HULL_D if k % 4 else TEAM, rot=(0, 0, math.degrees(a)), bevel=.03)
        if k % 2:
            g.box((.95 + math.cos(a) * .3, .3 + math.sin(a) * .3, 2.0), (.34, .1, .1), STEEL, rot=(0, 0, math.degrees(a)), bevel=0)
    p = Part("Pump", (.42, .55, 1.4))
    p.cyl((.44, .62, 1.62), .06, .06, .5, STEEL, segs=8)
    p.box((.44, .62, 1.9), (.24, .24, .14), HAZARD, bevel=.03)
    return [b, lit, g, p]


def uplink():
    """A big tilted dish on a lattice mast, with server blocks round its foot."""
    b = Part("Body")
    turn = (0, 0, 22.5)
    b.cyl((0, 0, .14), 1.42, 1.36, .28, DARK, segs=8, rot=turn, bevel=.05)
    b.cyl((0, 0, .32), 1.38, 1.3, .12, TEAM, segs=8, rot=turn, bevel=.03)
    b.cyl((0, 0, .44), 1.24, 1.1, .16, HULL, segs=8, rot=turn, bevel=.04)
    b.cyl((0, 0, .54), .62, .56, .1, STEEL, segs=12, bevel=.02)
    for i in range(3):
        a = 120 * i + 30
        b.frame(rot=(0, 0, a))
        b.tube([(1.0, 0, .45), (.56, 0, 1.2), (.23, 0, 2.0)], [.12, .095, .075], HULL, segs=6)      # mast legs
        b.prism([(-.2, .46), (.2, .46), (.13, .74), (-.13, .74)], .34, TEAM, c=(1.0, 0, 0), bevel=.03)
        b.ring((.56, 0, 1.2), .13, .08, .12, STEEL, rot=(0, -30, 0), segs=8)
        b.frame(rot=(0, 0, a + 60))
        b.box((.82, 0, .74), (.44, .46, .46), HULL_D, bevel=.05)
        b.box((1.05, 0, .76), (.03, .34, .3), DARK, bevel=.01)
        for z in (.68, .76, .84):
            b.box((1.07, 0, z), (.02, .26, .035), CYAN if z != .76 else AMBER, bevel=0, glow=True)
        b.grille((.82, 0, .98), (.32, .32, .04), 3)
        b.tube([(.6, 0, .62), (.36, 0, .66), (.18, 0, .9)], [.045] * 3, COPPER, segs=6)
        b.frame()
        r0, r1 = math.radians(a), math.radians(a + 120)
        for q0, z0, q1, z1 in ((.8, .8, .56, 1.2), (.56, 1.2, .36, 1.64), (.56, 1.2, .56, 1.2)):
            b.tube([(math.cos(r0) * q0, math.sin(r0) * q0, z0), (math.cos(r1) * q1, math.sin(r1) * q1, z1)], [.03, .03], STEEL, segs=5)
    b.stripes((0, 1.18, .5), (.7, .1, .03), 8)
    b.box((0, 1.14, .47), (.8, .2, .04), STEEL, bevel=0)
    b.cyl((0, 0, 1.3), .11, .1, 1.6, STEEL, segs=8)
    b.cyl((0, 0, 1.6), .16, .16, .08, AMBER, segs=8, glow=True)
    b.cyl((0, 0, 2.04), .33, .27, .16, DARK, segs=10, bevel=.02)
    b.cyl((-.62, -.95, 1.0), .02, .012, 1.0, STEEL, segs=4)
    b.lamp((-.62, -.95, 1.5), .04, "#ff5a4a")
    d = Part("Spin", (0, 0, 2.12))
    d.cyl((0, 0, 2.18), .3, .3, .12, TEAM, segs=10, bevel=.02)
    for sx in (-1, 1):
        d.prism([(-.24, 2.2), (.2, 2.2), (.26, 2.62), (.04, 2.72)], .08, HULL_D, c=(sx * .24, 0, 0), bevel=.02)
        d.cyl((sx * .3, .1, 2.56), .1, .1, .06, TEAM, rot=(0, 90, 0), segs=10)
    d.box((0, -.42, 2.42), (.36, .4, .28), HULL_D, bevel=.05)       # counterweight
    d.box((0, -.63, 2.42), (.22, .03, .12), CYAN, bevel=0, glow=True)
    d.frame((0, .14, 2.62), (-52, 0, 0))
    d.lathe([(.16, -.12), (.4, -.02), (.82, .16), (1.24, .44), (1.28, .44), (1.28, .5), (1.2, .48), (.8, .24), (.4, .08), (.02, .04)], HULL, segs=20)
    d.ring((0, 0, .46), 1.3, 1.21, .07, TEAM, segs=20)
    d.ring((0, 0, .27), .86, .82, .03, STEEL, segs=20)
    d.cyl((0, 0, .08), .26, .22, .06, CYAN, segs=12, glow=True)
    for k in range(8):      # stiffeners behind the dish
        a = 2 * math.pi * k / 8
        c, s_ = math.cos(a), math.sin(a)
        d.tube([(c * .2, s_ * .2, -.12), (c * .8, s_ * .8, .1), (c * 1.24, s_ * 1.24, .4)], [.035, .035, .025], STEEL, segs=4)
    for k in range(3):
        a = 2 * math.pi * k / 3 + .5
        d.tube([(math.cos(a) * .98, math.sin(a) * .98, .36), (math.cos(a) * .07, math.sin(a) * .07, 1.1)], [.03, .025], STEEL, segs=5)
    d.cyl((0, 0, 1.12), .13, .09, .2, DARK, segs=8)
    d.ball((0, 0, 1.26), .09, AMBER, sub=1, glow=True)
    d.frame()
    return [b, d]


def mortar():
    """A short fat barrel that points at the sky, in a ring of blast plates."""
    b = Part("Body")
    b.cyl((0, 0, .12), .98, .94, .24, DARK, segs=8, rot=(0, 0, 22.5), bevel=.04)
    b.cyl((0, 0, .29), .8, .74, .12, STEEL, segs=16)
    b.ring((0, 0, .37), .72, .6, .05, AMBER, segs=16, glow=True)
    b.cyl((0, 0, .36), .58, .58, .05, RUBBER, segs=14)
    for i in range(6):
        if i == 4:
            continue        # the way in for the shells
        b.frame(rot=(0, 0, 60 * i - 60))
        b.prism([(.66, .2), (.62, .74), (.74, .8), (.96, .34), (.98, .14)], .78, HULL, bevel=.04)
        b.box((0, .87, .56), (.46, .03, .16), TEAM, rot=(26, 0, 0), bevel=.01)
        for sx in (-1, 1):
            b.cyl((sx * .31, .9, .5), .035, .035, .05, STEEL, rot=(-64, 0, 0), segs=6)
        if i % 2:
            b.lamp((0, .7, .8), .045, CYAN)
    b.frame()
    b.box((0, -.84, .3), (.8, .3, .1), STEEL, bevel=.02)
    for x in (-.27, -.09, .09, .27):    # shells standing ready
        b.lathe([(.075, 0), (.08, .26), (.06, .4), (.01, .5)], HULL_D, c=(x, -.84, .34), segs=8)
        b.cyl((x, -.84, .5), .083, .083, .06, HAZARD, segs=8)
    t = Part("Turret", (0, 0, .38))
    t.cyl((0, 0, .46), .56, .48, .16, HULL_D, segs=12, bevel=.03)
    for sx in (-1, 1):
        t.prism([(-.38, .52), (.34, .52), (.16, 1.12), (-.12, 1.14)], .15, HULL, c=(sx * .44, 0, 0), bevel=.03)
        t.box((sx * .525, -.02, .72), (.03, .34, .14), TEAM, bevel=.01)
        t.cyl((sx * .53, .0, .96), .14, .14, .08, STEEL, rot=(0, 90, 0), segs=10)
        t.cyl((sx * .57, .0, .96), .06, .06, .04, DARK, rot=(0, 90, 0), segs=8)
        t.tube([(sx * .3, .42, .55), (sx * .3, .52, 1.05)], [.055, .045], COPPER, segs=6)
    t.box((-.36, -.42, .72), (.24, .26, .3), DARK, bevel=.03)
    t.box((-.36, -.56, .76), (.14, .03, .1), CYAN, bevel=0, glow=True)
    g = Part("Barrel", (0, 0, .85), "Turret")
    g.frame((0, 0, .85), (-28, 0, 0))
    g.ball((0, 0, -.12), (.35, .35, .32), DARK, sub=2)
    g.cyl((0, 0, .38), .31, .29, .95, STEEL, segs=14)
    g.cyl((0, 0, .12), .36, .36, .2, HULL_D, segs=14, bevel=.02)
    g.cyl((0, 0, .5), .34, .34, .12, TEAM, segs=14, bevel=.02)
    g.ring((0, 0, .9), .39, .24, .24, HULL, segs=14)
    g.cyl((0, 0, .8), .24, .24, .04, RUBBER, segs=12)
    g.ring((0, 0, .99), .27, .23, .05, "#ff8a3a", segs=14, glow=True)
    g.box((.36, .1, .4), (.1, .16, .4), HULL_D, bevel=.02)
    g.frame()
    return [b, t, g]


# --------------------------------------------------------- organic shapes (hive, loot, rocks)
# Everything below is made of one primitive: a grid of points with a colour for each point.
def hx(c):
    return rgb(c)[:3] if isinstance(c, str) else tuple(c[:3])


def ramp(t, *stops):
    """Colour at t from (position, colour) stops."""
    if t <= stops[0][0]:
        return hx(stops[0][1])
    for (a, ca), (b_, cb) in zip(stops, stops[1:]):
        if t <= b_:
            return mix(hx(ca), hx(cb), (t - a) / max(b_ - a, 1e-5))
    return hx(stops[-1][1])


def skin(dark, mid, light, tail=None):
    """Dark belly, light back. tail: colour that the far end fades to."""
    def fn(t, a):
        s = math.sin(a)
        c = mix(hx(mid), hx(dark), min(1, -s * 1.4)) if s < 0 else mix(hx(mid), hx(light), s ** 1.5)
        return mix(c, hx(tail), max(0, t * 2 - 1) ** 1.5) if tail else c
    return fn


def grid(b, P, C, wrap=True, smooth=True, close=True, fix=True):
    """Rows of points become a surface. A row may be a single point (a pole). C has the
    same layout as P: colours, where a 4th value of 0 makes that point glow."""
    tmp = bmesh.new()
    rows, cols = [], []
    for row, crow in zip(P, C):
        rows.append([tmp.verts.new(Vector(p) - b.pivot) for p in row])
        cols += [(*c, 1.0) if len(c) == 3 else tuple(c) for c in crow]
    for r0, r1 in zip(rows, rows[1:]):
        n = max(len(r0), len(r1))
        for i in range(n if wrap else n - 1):
            j = (i + 1) % n
            if len(r0) == 1:
                f = (r0[0], r1[j], r1[i])
            elif len(r1) == 1:
                f = (r0[i], r0[j], r1[0])
            else:
                f = (r0[i], r0[j], r1[j], r1[i])
            tmp.faces.new(f)
    if close and wrap:
        for r in (rows[0], rows[-1]):
            if len(r) > 2:
                tmp.faces.new(r)
    if fix:
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    me = bpy.data.meshes.new("tmp")
    tmp.verts.index_update()
    tmp.to_mesh(me)
    tmp.free()
    nv, nf = len(b.bm.verts), len(b.bm.faces)
    b.bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    b.bm.verts.index_update()
    b.bm.faces.ensure_lookup_table()
    for f in b.bm.faces[nf:]:
        f.smooth = smooth
        f.normal_update()
        for l in f.loops:
            l[b.col] = cols[l.vert.index - nv]


def spline(pts, steps):
    """Catmull-Rom through the points, any number of values each."""
    if steps <= 1:
        return [tuple(p) for p in pts]
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for s in range(steps):
            t = s / steps
            out.append(tuple(.5 * (2 * b_ + (c - a) * t + (2 * a - 5 * b_ + 4 * c - d) * t * t + (3 * b_ - a - 3 * c + d) * t ** 3)
                             for a, b_, c, d in zip(p0, p1, p2, p3)))
    return out + [tuple(pts[-1])]


def sweep(b, pts, radii, col, segs=8, steps=2, smooth=True, glow=None, bump=None):
    """Smooth tapered body, limb, horn or vein. A radius may be (sideways, upwards).
    col: colour or fn(t, angle), sin(angle) = 1 on the back. glow: fn(t, angle) -> bool.
    bump: fn(t, angle) -> factor on the radius."""
    rad = [(r, r) if isinstance(r, (int, float)) else r for r in radii]
    data = spline([(*p, *r) for p, r in zip(pts, rad)], steps)
    ps = [Vector(d[:3]) for d in data]
    n = len(ps)
    side, P, C = None, [], []

    def colour(t, a):
        c = hx(col(t, a)) if callable(col) else hx(col)
        return (*c, 0.0) if glow and glow(t, a) else c
    for i, p in enumerate(ps):
        d = (ps[min(i + 1, n - 1)] - ps[max(i - 1, 0)]).normalized()
        if side is None:
            side = d.cross(Vector((0, 0, 1))) if abs(d.z) < .95 else Vector((1, 0, 0))
        side = (side - d * side.dot(d)).normalized()
        up = side.cross(d)
        rx, rz = max(data[i][3], 0), max(data[i][4], 0)
        t = i / (n - 1)
        if max(rx, rz) < .013:
            P.append([p])
            C.append([colour(t, math.pi / 2)])
            continue
        row, crow = [], []
        for k in range(segs):
            a = 2 * math.pi * (k + .5) / segs
            m = bump(t, a) if bump else 1
            row.append(p + side * math.cos(a) * rx * m + up * math.sin(a) * rz * m)
            crow.append(colour(t, a))
        if i == 0:
            P.append([p - d * min(rx, rz) * .5])
            C.append([colour(0, math.pi / 2)])
        P.append(row)
        C.append(crow)
        if i == n - 1:
            P.append([p + d * min(rx, rz) * .5])
            C.append([colour(1, math.pi / 2)])
    grid(b, P, C, smooth=smooth)


def orb(b, c, s, col, segs=8, rings=5, rot=(0, 0, 0), glow=False, smooth=True, shape=None):
    """Ellipsoid. col: colour or fn(height 0..1, angle). shape: fn(unit vector) -> factor."""
    s = (s, s, s) if isinstance(s, (int, float)) else s
    q = Euler([math.radians(v) for v in rot]).to_matrix()
    P, C = [], []
    for j in range(rings + 1):
        e = math.pi * j / rings
        row, crow = [], []
        for i in range(1 if j in (0, rings) else segs):
            a = 2 * math.pi * (i + .5 * (j % 2)) / segs
            u = Vector((math.sin(e) * math.cos(a), math.sin(e) * math.sin(a), -math.cos(e)))
            k = shape(u) if shape else 1
            row.append(Vector(c) + q @ Vector((u.x * s[0] * k, u.y * s[1] * k, u.z * s[2] * k)))
            cc = hx(col(j / rings, a)) if callable(col) else hx(col)
            crow.append((*cc, 0.0) if glow else cc)
        P.append(row)
        C.append(crow)
    grid(b, P, C, smooth=smooth)


def plate(b, c, w, h, l, dark, mid, edge, tilt=0, segs=8, arc=100, point=.0, thick=.05, flare=.12, narrow=.72, roll=0, yaw=0):
    """One curved shell plate, open below. It overlaps whatever lies behind it: the back
    edge is lifted, pale and, with point > 0, drawn out to a tip."""
    q = Euler([math.radians(v) for v in (tilt, roll, yaw)]).to_matrix()
    P, C = [], []
    rows = ((0, narrow, 0), (.4, .96, 0), (.8, 1, 0), (1, 1 + flare, 0), (.96, 1 + flare, 1))
    for v, k, under in rows:
        row, crow = [], []
        for i in range(segs + 1):
            u = 2 * i / segs - 1
            a = math.radians(arc) * u
            kk = k - (thick / max(w, .01) if under else 0)
            y = l * (.5 - v) - point * (1 - abs(u)) ** 1.5 * v * v
            row.append(Vector(c) + q @ Vector((math.sin(a) * w * kk, y, math.cos(a) * h * kk)))
            m = mix(hx(mid), hx(dark), min(1, abs(u) ** 2 * .9 + (1 - v) * .35))
            crow.append(hx(dark) if under else hx(edge) if v == 1 else m)
        P.append(row)
        C.append(crow)
    grid(b, P, C, wrap=False)


def spike(b, base, tip, r, col=None, root=None, bend=(0, 0, 0), segs=5, flat=1.0, steps=1):
    """Horn, claw or tooth from base to tip, bent by `bend` in the middle."""
    p0, p2 = Vector(base), Vector(tip)
    p1 = p0.lerp(p2, .5) + Vector(bend)
    col = col or BONE
    root = root or mix(hx(col), (.35, .2, .22), .45)
    sweep(b, [p0, p1, p2], [(r, r * flat), (r * .72, r * .72 * flat), 0],
          lambda t, a: ramp(t, (0, root), (.35, col), (1, mix(hx(col), (1, 1, 1), .35))), segs=segs, steps=steps)


def crawl_leg(name, roots, z, r, dark, mid, light, lift=.32, foot=BONE, segs=5, x0=None):
    """Legs that sweep back and forth together: thick thigh, sharp knee, thin pointed shin.
    roots: (x, y, reach outwards, reach forwards) of each leg."""
    p = Part(name, (roots[0][0], sum(q[1] for q in roots) / len(roots), z))
    for x, y, out, fwd in roots:
        o = out * (1 if x > 0 else -1)
        pts = [(x - o * .12, y, z - .02), (x + o * .22, y + fwd * .2, z + lift * .7), (x + o * .5, y + fwd * .5, z + lift),
               (x + o * .72, y + fwd * .74, z * .62 + lift * .3), (x + o, y + fwd, 0)]
        sweep(p, pts, [r * .8, r * 1.3, r * .92, r * .78, 0], lambda t, a: ramp(t, (0, dark), (.3, mid), (.5, light), (.72, mid), (.8, dark), (1, foot)),
              segs=segs, steps=1)
        spike(p, (x + o * .47, y + fwd * .47, z + lift), (x + o * .62, y + fwd * .5, z + lift + r * 2.4), r * .6, col=light, root=mid, segs=4)
    return p


def crystal_shard(b, base, dirn, h, w, dark, mid, tip, segs=6, twist=0.0):
    """Six-sided crystal: dark root, glowing point."""
    d = Vector(dirn).normalized()
    side = d.orthogonal().normalized()
    up = side.cross(d)
    P, C = [], []
    for z, k, c, g in ((0, .72, dark, 1), (.42, 1.0, mid, 1), (.74, .9, tip, 1)):
        row = []
        for i in range(segs):
            a = 2 * math.pi * i / segs + twist
            m = k * (1 + .16 * math.cos(a * 2 + twist * 3))
            zz = z + (.07 * math.cos(a + twist) if z > .5 else 0)
            row.append(Vector(base) + d * h * zz + (side * math.cos(a) + up * math.sin(a)) * w * m)
        P.append(row)
        C.append([hx(c)] * segs)
    P.append([Vector(base) + d * h + side * w * .15])
    C.append([(*hx(mix(hx(tip), (1, 1, 1), .5)), 0.0)])
    grid(b, P, C, smooth=False)


def chiselled(b, c, s, seed, dark, light, sub=2, cuts=14, depth=(.55, .8), flat_top=None):
    """Boulder with broad broken faces: a sphere cut by random planes."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=sub, radius=1.0)
    rnd = random.Random(seed)
    planes = [(Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(.15, .8))).normalized(), rnd.uniform(*depth)) for _ in range(cuts)]
    if flat_top:
        planes.append((Vector((.1, .06, 1)).normalized(), flat_top))
    for v in tmp.verts:
        for n, d in planes * 2:
            over = v.co.dot(n) - d
            if over > 0:
                v.co -= n * over
    bmesh.ops.dissolve_limit(tmp, angle_limit=math.radians(15), verts=tmp.verts[:], edges=tmp.edges[:])
    for v in tmp.verts:
        v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2])) + Vector(c) - b.pivot
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    me = bpy.data.meshes.new("tmp")
    tmp.to_mesh(me)
    tmp.free()
    nf = len(b.bm.faces)
    b.bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    b.bm.faces.ensure_lookup_table()
    for f in b.bm.faces[nf:]:
        f.smooth = False
        f.normal_update()
        k = max(0, f.normal.z) * .75 + rnd.uniform(0, .3)
        for l in f.loops:
            z = (l.vert.co.z + b.pivot.z - c[2]) / s[2]
            l[b.col] = (*mix(hx(dark), hx(light), min(1, max(0, k + z * .2))), 1.0)


# ---------------------------------------------------------------------- enemy
def skitter():
    """Low and narrow, with two long scythes held forward and a raised tail."""
    b = Part("Body")
    d, m, li, e = "#43102f", "#d23582", "#ff6cab", "#ffdcea"
    sweep(b, [(0, .05, .5), (0, -.35, .55), (0, -.75, .56), (0, -1.05, .72), (0, -1.12, 1.02)],
          [(.2, .16), (.3, .22), (.2, .16), (.09, .08), 0], lambda t, a: ramp(t, (0, d), (.6, "#7a1c52"), (.8, m), (1, BONE)), segs=7, steps=1)
    for y, w, z, tl in ((-.66, .25, .54, 14), (-.38, .34, .53, 6), (-.06, .38, .52, -4)):
        plate(b, (0, y, z), w, w * .72, .42, d, m, e, tilt=tl, segs=6, point=.16)
    sweep(b, [(0, .1, .55), (0, .42, .58), (0, .66, .56), (0, .92, .42)], [(.2, .16), (.2, .15), (.19, .12), (.05, .04)],
          skin(d, m, li), segs=7, steps=1)
    plate(b, (0, .58, .56), .23, .19, .4, m, li, e, tilt=-14, segs=4, point=.22)
    for sx in (-1, 1):
        orb(b, (sx * .16, .7, .6), (.06, .09, .055), "#ffe14f", segs=5, rings=3, glow=True)
        spike(b, (sx * .07, .86, .44), (sx * .03, 1.12, .3), .045, segs=4, bend=(sx * .08, 0, 0))
        sweep(b, [(sx * .16, .22, .56), (sx * .42, .3, .88), (sx * .6, .5, 1.02), (sx * .56, .84, .9)], [.07, .11, .085, .1],
              lambda t, a: ramp(t, (0, d), (.5, m), (.7, li), (1, m)), segs=5, steps=1)
        sweep(b, [(sx * .56, .74, .96), (sx * .54, 1.1, .94), (sx * .42, 1.46, .68), (sx * .24, 1.66, .2)], [(.05, .1), (.045, .15), (.035, .11), 0],
              lambda t, a: ramp(t, (0, m), (.22, "#e8b48c"), (.45, BONE), (1, "#fffbea")) if math.sin(a) > -.8 else hx("#fffbea"), segs=4, steps=2)
    legs = []
    for n, sx, y, f in (("LegL", -1, .08, .34), ("LegR", 1, .08, .34), ("LegL2", -1, -.32, -.42), ("LegR2", 1, -.32, -.42)):
        legs.append(crawl_leg(n, [(sx * .2, y, .72, f)], .48, .075, d, m, li, lift=.34))
    return [b] + legs


def spitter():
    """A swollen glowing sac behind, a raised neck with a frill in front."""
    b = Part("Body")
    d, m, li, e = "#231c52", VIOLET, "#9d95ff", "#d9d5ff"
    sweep(b, [(0, .34, .74), (0, 0, .66), (0, -.45, .56), (0, -.95, .56), (0, -1.28, .72)], [(.2, .2), (.36, .27), (.42, .26), (.28, .2), 0],
          skin(d, m, m), segs=8, steps=1)

    def sac(t, a):
        return ramp(t, (0, "#4f9a18"), (.45, "#93e02a"), (.8, "#d8ff58"), (1, "#f4ffb0"))
    orb(b, (0, -.6, 1.02), (.56, .66, .54), sac, segs=12, rings=8, glow=True, rot=(-12, 0, 0))
    for sx in (-1, 1):
        orb(b, (sx * .44, -.22, .84), (.2, .24, .2), sac, segs=7, rings=4, glow=True)
        for y, k in ((-.3, .92), (-.68, 1.0), (-1.02, .72)):     # fingers that hold the sac
            sweep(b, [(sx * .3 * k, y, .56), (sx * .62 * k, y, .88), (sx * .5 * k, y - .02, 1.3 * (.6 + .4 * k)), (sx * .14, y - .04, 1.2 + .42 * k)],
                  [.08, .075, .055, 0], lambda t, a: ramp(t, (0, d), (.35, m), (.7, li), (1, e)), segs=5, steps=1)
    plate(b, (0, .06, .7), .4, .36, .5, d, m, e, tilt=6, segs=6, point=.12)
    sweep(b, [(0, .15, .74), (0, .44, .92), (0, .58, 1.2), (0, .74, 1.42)], [(.25, .22), (.19, .18), (.15, .16), (.17, .15)],
          skin("#6fae2a", m, li), segs=7, steps=1)
    # frill: five fingers with skin between them, bright along the edge
    P, C = [[], [], []], [[], [], []]
    for i in range(9):
        a = math.radians(-112 + 28 * i)
        r = .62 if i % 2 == 0 else .44
        for j, (k, y, c) in enumerate(((.12, .72, m), (.62, .56, m if i % 2 else li), (1, .36, "#c8ff4a" if i % 2 == 0 else "#7be03a"))):
            P[j].append((math.sin(a) * r * k, y, 1.42 + math.cos(a) * r * k))
            C[j].append((*hx(c), 0.0) if j == 2 else hx(c))
    back = [[(x, y - .035, z) for x, y, z in reversed(r)] for r in reversed(P)]
    grid(b, P + back, C + [[hx(d)] * 9] * 3, wrap=False)
    sweep(b, [(0, .62, 1.42), (0, .86, 1.5), (0, 1.14, 1.42), (0, 1.36, 1.34)], [(.15, .13), (.22, .15), (.15, .09), (.07, .045)],
          skin(m, li, e), segs=7, steps=1)
    sweep(b, [(0, .8, 1.36), (0, 1.04, 1.22), (0, 1.26, 1.14)], [(.13, .06), (.12, .05), (.05, .03)], m, segs=5, steps=1)
    orb(b, (0, 1.02, 1.32), (.1, .22, .07), ACID, segs=6, rings=3, glow=True)
    for sx in (-1, 1):
        orb(b, (sx * .17, .98, 1.55), (.055, .085, .05), "#ffe14f", segs=5, rings=3, glow=True)
        spike(b, (sx * .07, 1.28, 1.36), (sx * .06, 1.34, 1.12), .035, segs=4)
        spike(b, (sx * .12, .74, 1.56), (sx * .2, .4, 1.92), .06, segs=4, bend=(0, .03, .08))
    legs = []
    for n, sx, y, f in (("LegL", -1, .12, .36), ("LegR", 1, .12, .36), ("LegL2", -1, -.5, -.4), ("LegR2", 1, -.5, -.4)):
        legs.append(crawl_leg(n, [(sx * .3, y, .74, f)], .6, .1, d, m, li, lift=.4))
    return [b] + legs


def brute():
    """A walking wall: overlapping shell plates, glowing seams and a horned head shield."""
    b = Part("Body")
    d, m, li, e = "#3a1a52", "#8a3cc4", "#b867ea", "#f0c8ff"
    sweep(b, [(0, 1.0, 1.05), (0, .5, 1.1), (0, -.2, 1.08), (0, -.9, .95), (0, -1.35, .8)], [(.4, .36), (.78, .55), (.86, .6), (.66, .48), 0],
          skin("#2a1238", d, d), segs=10, steps=1)
    for y, w, z, tl, h in ((-1.0, .74, .92, 26, .56), (-.6, .96, 1.0, 14, .74), (-.12, 1.1, 1.05, 4, .88), (.4, 1.06, 1.06, -10, .88)):
        plate(b, (0, y, z), w, h, .74, d, m, e, tilt=tl, segs=10, point=.2, thick=.09, arc=104, flare=.09)
        yy = y - .3
        sweep(b, [(-w * .95, yy, z + .02), (-w * .66, yy - .04, z + h * .66), (0, yy - .06, z + h * .9), (w * .66, yy - .04, z + h * .66), (w * .95, yy, z + .02)],
              [.05] * 5, "#ff5ac0", segs=4, steps=1, glow=lambda t, a: True)
        for x in (-.62, .62):
            a = math.radians(x * 62)
            at = (math.sin(a) * w, y - .18, z + math.cos(a) * h * .97)
            spike(b, at, (at[0] * 1.35, y - .62, at[2] + .4), .13, segs=5, bend=(0, .08, .06))
    for y, z, k in ((-.86, 1.6, .8), (-.42, 1.86, 1), (.1, 1.94, 1.1)):
        spike(b, (0, y, z - .1), (0, y - .42 * k, z + .52 * k), .16, segs=5, bend=(0, .12, .06))
    # head: bone shield with a frill of points, two tusks, a nose horn and an open jaw
    sweep(b, [(0, .8, 1.1), (0, 1.15, 1.02), (0, 1.5, .84), (0, 1.72, .74)], [(.46, .4), (.44, .36), (.3, .22), (.16, .1)], skin(d, m, li), segs=8, steps=1)
    P, C = [], []
    for v, wd, y, z in ((0, .2, 1.86, .92), (.35, .36, 1.62, 1.14), (.7, .56, 1.3, 1.4), (1, .72, 1.02, 1.74)):
        row, crow = [], []
        for i in range(9):
            u = i / 4 - 1
            tip = .16 if v == 1 and i % 2 == 0 else 0
            row.append((u * wd * (1 + tip * .5), y - abs(u) ** 2 * .3 * (1 - v * .4), z - abs(u) ** 2 * (.12 + .3 * v) + tip * 1.4))
            crow.append(ramp(v + (.2 if i % 2 else 0), (0, "#fff4da"), (.45, BONE), (.8, "#c9a184"), (1, "#fff4da")))
        P.append(row)
        C.append(crow)
    back = [[(x, y - .1, z - .06) for x, y, z in reversed(r)] for r in reversed(P)]
    grid(b, P + back, C + [[hx("#7d5a5e")] * 9] * 4, wrap=False, smooth=False)
    spike(b, (0, 1.66, 1.06), (0, 2.1, 1.56), .13, segs=6, bend=(0, .1, -.06))
    sweep(b, [(0, 1.1, .8), (0, 1.5, .6), (0, 1.78, .6)], [(.32, .1), (.26, .08), (.1, .05)], d, segs=6, steps=1)
    orb(b, (0, 1.42, .7), (.22, .3, .08), "#ff5ac0", segs=6, rings=3, glow=True)
    for sx in (-1, 1):
        orb(b, (sx * .36, 1.48, 1.0), (.09, .11, .07), "#ffe14f", segs=6, rings=4, glow=True)
        sweep(b, [(sx * .34, 1.2, .84), (sx * .72, 1.56, .72), (sx * .74, 2.0, .86), (sx * .44, 2.36, 1.24)], [.17, .16, .11, 0],
              lambda t, a: ramp(t, (0, "#8a6660"), (.3, BONE), (1, "#fffbea")), segs=6, steps=2)
        for y in (1.6, 1.74):
            spike(b, (sx * .16, y, .66), (sx * .17, y + .04, .84), .035, segs=4)
        plate(b, (sx * .86, .58, 1.12), .36, .34, .62, d, m, e, roll=sx * 52, segs=5, point=.1)
        plate(b, (sx * .84, -.62, 1.0), .33, .3, .6, d, m, e, roll=sx * 52, segs=5, point=.1)
    parts = [b]
    for n, x, y in (("LegL", -.8, .5), ("LegR", .8, .5), ("LegL2", -.76, -.68), ("LegR2", .76, -.68)):
        p = Part(n, (x, y, .95))
        s = 1 if x > 0 else -1
        sweep(p, [(x, y, 1.08), (x + s * .3, y + .02, .82), (x + s * .3, y + .1, .42), (x + s * .24, y + .06, .1)], [.28, .32, .21, .27],
              lambda t, a: ramp(t, (0, d), (.35, m), (.62, "#5c2a86"), (1, d)), segs=7, steps=1)
        plate(p, (x + s * .32, y + .06, .62), .27, .28, .5, d, m, e, tilt=-78, roll=s * 14, segs=4, point=.1)
        for k in (-.17, 0, .17):
            spike(p, (x + s * .24 + k, y + .2, .1), (x + s * .24 + k * 1.5, y + .52, .02), .085, segs=4, bend=(0, 0, .08))
        parts.append(p)
    return parts


def wing(name, sx, root, outlines, col, tip, vein):
    """Thin double-sided wings with dark veins. outlines: fans of (outwards, forwards, up)."""
    w = Part(name, root)
    for pts in outlines:
        o = Vector(root)
        rim = [o + Vector((sx * x, y, z)) for x, y, z in spline(pts, 3)]
        mid = [o.lerp(p, .55) + Vector((0, 0, .02)) for p in rim]
        n = len(rim)
        for h in (0, -.02):
            rows = [[p + Vector((0, 0, h)) for p in r] for r in ([o], mid, rim)]
            cols = [[hx(vein)], [hx(mix(hx(col), hx(vein), .45)) if i % 3 == 0 else hx(col) for i in range(n)], [hx(tip)] * n]
            if (h == 0) != (sx > 0):    # one sheet looks up, the other down
                rows, cols = [r[::-1] for r in rows], [c[::-1] for c in cols]
            grid(w, rows, cols, wrap=False, smooth=False, fix=False)
        for i in range(0, n, 3):
            sweep(w, [o, rim[i]], [.03, .008], vein, segs=3, steps=1)
    return w


def wasp():
    """Slim and blue, wide pale wings, big eyes and a banded tail that hangs down."""
    b = Part("Body")
    d, m, li, e = "#152a5c", AZURE, "#6fb2ff", "#cfe6ff"
    orb(b, (0, .16, .54), (.27, .36, .27), lambda t, a: ramp(t, (0, d), (.5, m), (1, li)), segs=8, rings=5)
    plate(b, (0, .2, .56), .29, .3, .5, d, m, e, tilt=-4, segs=6, point=.12)
    sweep(b, [(0, .4, .54), (0, .62, .54), (0, .8, .46)], [(.14, .14), (.19, .16), (.08, .07)], skin(d, m, li), segs=7, steps=1)

    def bands(t, a):
        return hx("#c9ff4a") if int(t * 10.99) in (2, 5, 8) else ramp(t, (0, m), (.6, m), (1, d))
    sweep(b, [(0, -.08, .52), (0, -.3, .55), (0, -.6, .54), (0, -.95, .36), (0, -1.2, .02), (0, -1.18, -.36)],
          [.09, .2, .265, .23, .12, 0], bands, segs=8, steps=2, glow=lambda t, a: int(t * 10.99) in (2, 5, 8))
    spike(b, (0, -1.2, .04), (0, -1.06, -.5), .06, segs=4, bend=(0, -.06, 0))
    for sx in (-1, 1):
        orb(b, (sx * .15, .7, .6), (.1, .14, .12), lambda t, a: ramp(t, (0, "#ff9a2a"), (1, "#ffe96a")), segs=7, rings=4, glow=True)
        spike(b, (sx * .07, .8, .42), (sx * .03, .98, .22), .045, segs=4, bend=(sx * .1, .02, 0))
        sweep(b, [(sx * .06, .8, .64), (sx * .2, 1.02, .84), (sx * .34, 1.24, .8)], [.025, .02, 0], d, segs=3, steps=1)
        for y, k in ((.36, 1), (.14, 1.1), (-.06, 1.2)):
            sweep(b, [(sx * .18, y, .4), (sx * .44, y + .05, .32), (sx * .4, y - .12 * k, -.02), (sx * .3, y - .3 * k, -.22)], [.05, .05, .03, 0],
                  lambda t, a: ramp(t, (0, d), (.35, li), (1, d)), segs=4, steps=1)
    parts = [b]
    for n, sx in (("WingL", -1), ("WingR", 1)):
        parts.append(wing(n, sx, (sx * .16, .2, .78), [
            [(.5, .4, .04), (1.25, .56, .12), (1.72, .4, .16), (1.5, .12, .13), (.7, -.02, .05)],
            [(.6, -.06, .02), (1.1, -.22, .05), (1.02, -.52, .04), (.4, -.36, .01)]], "#dfe9ff", "#8fc4ff", d))
    return parts


def gatherer():
    """A round pale grub with a shovel of a jaw. No blades: harmless at a glance."""
    b = Part("Body")
    d, m, li = "#a8485e", "#f09a8e", "#ffd9c2"

    def rings_(t, a):
        k = abs(math.sin(t * math.pi * 5))
        return mix(hx(d), skin(d, m, li)(0, a), .25 + .75 * k ** .5)
    sweep(b, [(0, .38, .44), (0, .16, .5), (0, -.15, .54), (0, -.5, .48), (0, -.82, .34)], [(.27, .22), (.4, .33), (.47, .4), (.38, .3), (.12, .1)],
          rings_, segs=10, steps=5, bump=lambda t, a: .9 + .12 * abs(math.sin(t * math.pi * 5)) ** .6)
    for sx in (-1, 1):
        for i, y in enumerate((.2, -.08, -.36)):
            orb(b, (sx * (.38, .45, .4)[i], y, .5), (.05, .07, .06), "#ffb03c", segs=5, rings=3, glow=True)
        orb(b, (sx * .13, .7, .54), (.05, .06, .05), "#ffe14f", segs=5, rings=3, glow=True)
        sweep(b, [(sx * .14, .6, .34), (sx * .34, .82, .28), (sx * .28, 1.04, .16), (sx * .04, 1.12, .1)], [(.07, .06), (.05, .1), (.04, .11), (.02, .06)],
              lambda t, a: ramp(t, (0, "#9a5a4a"), (.4, BONE), (1, "#fffbea")), segs=5, steps=1)
    orb(b, (0, .56, .44), (.25, .26, .21), lambda t, a: ramp(t, (0, "#7a2f44"), (.6, "#d9627f"), (1, "#ff9db0")), segs=8, rings=5)
    plate(b, (0, .46, .46), .28, .24, .3, "#a8485e", "#d9627f", li, segs=6, point=.1, tilt=-6)
    cargo = Part("Cargo", (0, -.2, .9))
    for i, (x, y, h) in enumerate(((0, -.18, .62), (.17, -.32, .44), (-.18, -.26, .48), (.02, .06, .4))):
        crystal_shard(cargo, (x * .6, y, .78), (x * 1.6, (y + .18) * 1.3, 1), h, .11, "#1f6f9e", "#4cc4ea", "#a8f6ff", segs=5, twist=i)
    c = ("#7a2f44", "#d9627f", "#ff9db0")
    return [b, cargo,
            crawl_leg("LegL", [(-.3, .26, .4, .22), (-.28, -.44, .4, -.24)], .36, .065, *c, lift=.16),
            crawl_leg("LegR", [(.3, .26, .4, .22), (.28, -.44, .4, -.24)], .36, .065, *c, lift=.16),
            crawl_leg("LegL2", [(-.36, -.08, .42, 0)], .36, .065, *c, lift=.16),
            crawl_leg("LegR2", [(.36, -.08, .42, 0)], .36, .065, *c, lift=.16)]


def coin(b, c, r, rot=(0, 0, 0), glow=False):
    q = Euler([math.radians(v) for v in rot]).to_matrix()
    n = 12
    P, C = [], []
    for z, k, col in ((-.14, .78, "#ffe27a"), (-.18, .84, "#c98a22"), (-.18, 1, "#f0b030"), (.18, 1, "#f0b030"), (.18, .84, "#c98a22"), (.14, .78, "#ffe27a")):
        P.append([Vector(c) + q @ Vector((math.cos(2 * math.pi * i / n) * r * k, math.sin(2 * math.pi * i / n) * r * k, z * r)) for i in range(n)])
        g = 0.0 if glow and k < .8 else 1.0
        C.append([(*hx(col), g)] * n)
    grid(b, P, C, smooth=False)


def courier():
    """The enemy that walks out to buy chests: a gold scarab with a bulging sack of credits
    and a big coin (Spin) floating above it."""
    b = Part("Body")
    d, m, li, e = "#5a3410", "#d9921e", "#ffd050", "#fff0b0"
    sweep(b, [(0, .62, .66), (0, .3, .68), (0, -.2, .66), (0, -.66, .6), (0, -.84, .55)], [(.26, .2), (.46, .27), (.52, .3), (.34, .22), 0],
          skin("#3a200c", d, m), segs=9, steps=1)
    for sx in (-1, 1):      # wing cases, split along the back
        plate(b, (sx * .2, -.16, .66), .4, .34, .98, m, li, e, roll=sx * 24, segs=6, arc=80, point=.12)
        orb(b, (sx * .17, .98, .82), (.07, .09, .075), MAGENTA, segs=6, rings=4, glow=True)
        sweep(b, [(sx * .1, .98, .92), (sx * .26, 1.22, 1.22), (sx * .5, 1.42, 1.26)], [.035, .028, .02], m, segs=4, steps=2)
        orb(b, (sx * .52, 1.44, 1.26), .06, "#ffe98a", segs=6, rings=3, glow=True)
        spike(b, (sx * .1, 1.04, .62), (sx * .05, 1.26, .5), .05, segs=4, bend=(sx * .1, 0, 0))
    plate(b, (0, .42, .68), .44, .36, .42, d, m, e, segs=8, point=.1, tilt=-8)
    orb(b, (0, .82, .72), (.25, .27, .2), lambda t, a: ramp(t, (0, d), (.6, m), (1, li)), segs=8, rings=5)
    # the sack, tied to the back, full to bursting

    def cloth(t, a):
        return mix(ramp(t, (0, "#7a5230"), (.5, "#c39a5e"), (1, "#ecd3a0")), (.42, .26, .14), .35 * (math.sin(a * 5) > .3) * (t > .55))
    sweep(b, [(0, -.3, .86), (.02, -.34, 1.12), (0, -.3, 1.4), (0, -.24, 1.58), (0, -.2, 1.7), (0, -.18, 1.84)], [.42, .54, .4, .17, .15, .27],
          cloth, segs=11, steps=1, bump=lambda t, a: 1 + .05 * math.sin(a * 5 + t * 3))
    sweep(b, [(-.18, -.24, 1.6), (0, -.06, 1.6), (.18, -.24, 1.6), (0, -.42, 1.6), (-.18, -.24, 1.6)], [.05] * 5, MAGENTA, segs=5, steps=2)
    for i, (x, y) in enumerate(((.1, -.1), (-.12, -.16), (.02, -.3))):
        coin(b, (x, y, 1.82 + i * .03), .15, rot=(50 - i * 40, 20 * i - 20, 0))
    for sx in (-1, 1):      # straps over the shell
        sweep(b, [(sx * .1, .12, 1.02), (sx * .42, -.2, 1.0), (sx * .5, -.3, .7)], [.045] * 3, "#6b2a4a", segs=4, steps=2)
    c = Part("Spin", (0, -.1, 2.6))
    coin(c, (0, -.1, 2.6), .46, rot=(90, 0, 0), glow=True)
    c.box((0, -.1, 2.6), (.1, .22, .46), "#c98a22", bevel=.02)
    k = (d, m, li)
    return [b, c,
            crawl_leg("LegL", [(-.36, .42, .58, .3), (-.34, -.5, .58, -.34)], .56, .085, *k, lift=.24, foot="#3a200c"),
            crawl_leg("LegR", [(.36, .42, .58, .3), (.34, -.5, .58, -.34)], .56, .085, *k, lift=.24, foot="#3a200c"),
            crawl_leg("LegL2", [(-.44, -.04, .6, 0)], .56, .085, *k, lift=.24, foot="#3a200c"),
            crawl_leg("LegR2", [(.44, -.04, .6, 0)], .56, .085, *k, lift=.24, foot="#3a200c")]


def lumpy(seed, amount, waves=3):
    """Slow bumps for orb(shape=...), the same for the same seed."""
    rnd = random.Random(seed)
    w = [(Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * waves, rnd.uniform(0, 6)) for _ in range(4)]
    return lambda u: 1 + amount * sum(math.sin(u.dot(v) + o) for v, o in w) / 2


def mound(b, r, h, seed, lobes, dark="#2c1838", mid="#4f2b66", light="#8a55a8"):
    """Fleshy foot of a hive building: folds run down it, thicker towards the ground."""
    rnd = random.Random(seed)
    off = [rnd.uniform(0, 6) for _ in range(3)]
    n = lobes * 3
    P, C = [], []
    for v, k, z in ((0, 1, -.05), (.18, .95, .3), (.45, .78, .62), (.75, .5, .85), (1, .22, 1)):
        row, crow = [], []
        for i in range(n):
            a = 2 * math.pi * i / n
            f = math.sin(a * lobes + off[0])
            m = 1 + (1 - v) * (.07 * f + .05 * math.sin(a * 2 + off[1]))
            row.append((math.cos(a) * r * k * m, math.sin(a) * r * k * m, z * h * (1 + .08 * f)))
            crow.append(mix(ramp(v, (0, dark), (.3, mid), (1, light)), hx(dark), .3 if f < -.2 else 0))
        P.append(row)
        C.append(crow)
    grid(b, P, C)


def roots(b, n, r0, r1, seed, rad=.2, col=("#8a55a8", "#4f2b66")):
    """Tentacles that creep out over the ground."""
    rnd = random.Random(seed)
    for i in range(n):
        a = 2 * math.pi * (i + rnd.uniform(-.25, .25)) / n
        w = rnd.choice((-1, 1)) * rnd.uniform(.12, .3)
        r2 = r1 * rnd.uniform(.86, 1.0)
        pts = []
        for t, z in ((0, .3), (.4, .22), (.75, .1), (1, .02)):
            rr, aa = r0 + (r2 - r0) * t, a + w * math.sin(t * 3.6)
            pts.append((math.cos(aa) * rr, math.sin(aa) * rr, z * rad * 4))
        sweep(b, pts, [rad, rad * .8, rad * .5, 0], lambda t, a_: ramp(t, (0, col[1]), (.4, col[0]), (1, col[1])), segs=5, steps=1)


def heart():
    """The core of a hive: a beating heart in a cage of bone-tipped ribs."""
    b = Part("Body")
    d, m, li = "#3a1a52", "#8a3cc4", "#c98af2"
    mound(b, 2.45, .95, 20, 8)
    roots(b, 9, 1.9, 2.75, 21, .24)
    for i in range(8):
        a = 2 * math.pi * (i + .5) / 8
        c, s = math.cos(a), math.sin(a)
        k = 1.0 if i % 2 == 0 else .84
        sweep(b, [(c * 2.2, s * 2.2, .2), (c * 2.36, s * 2.36, 1.15 * k), (c * 1.98, s * 1.98, 2.35 * k), (c * 1.1, s * 1.1, 3.3 * k), (c * .42, s * .42, 3.62 * k)],
              [(.34, .4), (.25, .34), (.2, .28), (.13, .17), 0],
              lambda t, a_: ramp(t, (0, d), (.25, m), (.6, li if math.sin(a_) > .2 else m), (.74, "#c9a184"), (.84, BONE), (1, "#fffbea")), segs=6, steps=2)
        for z, r, l in ((1.0, 2.62, .5), (1.75, 2.46, .42), (2.42, 2.1, .32)):
            q = Vector((c, s, 0))
            spike(b, q * r * (.98 if k == 1 else .97) + Vector((0, 0, z * k)), q * (r + l) + Vector((0, 0, z * k + l * .8)), .13, segs=4, bend=(c * .06, s * .06, -.05))
        a += math.pi / 8        # between the ribs: eggs and arteries by turns
        c, s = math.cos(a), math.sin(a)
        if i % 2 == 0:
            for j, (r, o, z, w) in enumerate(((2.0, 0, .62, .3), (2.3, .13, .4, .2), (2.24, -.15, .4, .17))):
                at = (math.cos(a + o) * r, math.sin(a + o) * r, z)
                orb(b, at, (w, w, w * 1.25), lambda t, a_: ramp(t, (0, "#7a1650"), (.6, "#f03fa0"), (1, "#ffb0e0")), segs=7, rings=5, glow=True)
                sweep(b, [(at[0], at[1], z - w * 1.4), (at[0], at[1], z - w * .3)], [w * 1.1, w * 1.06], "#5c2a72", segs=7, steps=1)
        else:
            sweep(b, [(c * 2.1, s * 2.1, .3), (c * 1.85, s * 1.85, 1.0), (c * 1.35, s * 1.35, 1.3), (c * .9, s * .9, 1.5)], [.27, .2, .2, .26],
                  lambda t, a_: ramp(.5 + .5 * math.sin(a_), (0, "#6b1f45"), (1, "#d9507e")), segs=7, steps=2, bump=lambda t, a_: 1 + .09 * math.sin(t * 40))
    p = Part("Pulse", (0, 0, 1.6))

    def lobes(u):
        a = math.atan2(u.y, u.x)
        side = max(0, 1 - abs(u.z - .1) * .8)
        return 1 + side * (.07 * math.cos(a * 4) - .10 * math.exp(-(math.sin(a - .5) / .22) ** 2)) + .12 * max(0, -u.z)

    def flesh(t, a):
        g = math.exp(-(math.sin(a - .5) / .25) ** 2)
        return mix(ramp(t, (0, "#5a1436"), (.45, "#c23a66"), (.8, "#ff7f9c"), (1, "#ffc0c8")), hx("#6b1238"), g * .75)
    orb(p, (0, 0, 1.75), (1.4, 1.32, 1.3), flesh, segs=20, rings=12, shape=lobes)
    for i in range(4):          # arteries out of the top
        a = 2 * math.pi * i / 4 + .4
        c, s = math.cos(a), math.sin(a)
        sweep(p, [(c * .25, s * .25, 2.7), (c * .42, s * .42, 3.15), (c * .95, s * .95, 3.12), (c * 1.3, s * 1.3, 2.35)], [.26, .2, .16, .12],
              lambda t, a_: ramp(.5 + .5 * math.sin(a_), (0, "#8a2350"), (1, "#ff8fa8")), segs=6, steps=2)
    orb(p, (0, 0, 2.92), (.36, .36, .4), lambda t, a: ramp(t, (0, "#ff3fa8"), (1, "#ffd0f0")), segs=8, rings=5, glow=True)
    rnd = random.Random(22)
    for i in range(9):          # glowing veins that wander down the outside
        a, pts = 2 * math.pi * i / 9 + .2, []
        for j in range(6):
            e = .5 + j * .36
            aa = a + math.sin(j * 1.7 + i) * .16
            u = Vector((math.sin(e) * math.cos(aa), math.sin(e) * math.sin(aa), math.cos(e)))
            k = lobes(u) * 1.0
            pts.append((u.x * 1.4 * k, u.y * 1.32 * k, 1.75 + u.z * 1.3 * k))
        sweep(p, pts, [.05, .07, .06, .05, .04, 0], "#ff5cc0", segs=4, steps=1, glow=lambda t, a_: True)
    return [b, p]


def spawner():
    """Brood pit: a toothed crater with eggs swelling out of a glowing pool."""
    b = Part("Body")
    d, m, li = "#2c1838", "#6a3590", "#b878dc"
    n = 24
    P, C = [], []
    for v, r, z in ((0, 1.6, -.05), (.15, 1.5, .28), (.35, 1.3, .66), (.55, 1.12, .86), (.7, .95, .84), (.85, .8, .6), (1, .74, .34)):
        row, crow = [], []
        for i in range(n):
            a = 2 * math.pi * i / n
            f = math.cos(a * 8)
            k = 1 + (.06 * f if v < .6 else .03 * f)
            row.append((math.cos(a) * r * k, math.sin(a) * r * k, z * (1 + .1 * f)))
            crow.append(mix(ramp(v, (0, d), (.3, m), (.55, li), (.7, "#ff8fb0"), (1, "#7a1f48")), hx(d), .35 if f < 0 and v < .5 else 0))
        P.append(row)
        C.append(crow)
    grid(b, P, C, close=False)
    orb(b, (0, 0, .42), (.8, .8, .1), lambda t, a: ramp(t, (0, "#5aa81c"), (1, "#b6ff3c")), segs=12, rings=4, glow=True)
    roots(b, 7, 1.1, 1.8, 26, .17)
    for i in range(8):
        a = 2 * math.pi * i / 8
        c, s, k = math.cos(a), math.sin(a), 1.0 if i % 2 == 0 else .62
        sweep(b, [(c * 1.28, s * 1.28, .5), (c * 1.46, s * 1.46, .5 + .55 * k), (c * 1.3, s * 1.3, .5 + 1.05 * k), (c * .92, s * .92, .5 + 1.42 * k)],
              [(.19, .22), (.15, .19), (.1, .13), 0], lambda t, a_: ramp(t, (0, d), (.3, m), (.45, "#b58a90"), (.62, BONE), (1, "#fffbea")), segs=6, steps=2)
    for a, w in ((.35, .24), (2.5, .28), (4.4, .22)):
        for o, k in ((0, 1), (.24, .65)):
            at = (math.cos(a + o) * 1.5, math.sin(a + o) * 1.5, .3 * k)
            orb(b, at, (w * k, w * k, w * k * 1.2), lambda t, a_: ramp(t, (0, "#7a1650"), (.6, "#f03fa0"), (1, "#ffb0e0")), segs=7, rings=4, glow=True)
    p = Part("Pulse", (0, 0, .9))
    for i, (x, y, r, z, t_) in enumerate(((.36, .24, .42, .98, 12), (-.4, .16, .38, .9, -14), (0, -.38, .46, 1.05, 4))):
        rot = (-t_ if i == 2 else 0, t_, 0)
        orb(p, (x, y, z), (r, r, r * 1.45), lambda t, a: ramp(t, (0, "#3f7a14"), (.5, "#9be82e"), (1, "#f0ff9a")), segs=9, rings=7, glow=True, rot=rot)
        q = Euler([math.radians(v) for v in rot]).to_matrix()
        for j in range(4):      # a cup of flesh fingers around every egg
            a = 2 * math.pi * j / 4 + i
            c, s = math.cos(a), math.sin(a)
            pts = [Vector((x, y, z)) + q @ Vector((c * r * k, s * r * k, r * h)) for k, h in ((.8, -1.1), (1.08, -.3), (.98, .55), (.5, 1.28))]
            sweep(p, pts, [.13, .1, .07, 0], lambda t, a_: ramp(t, (0, "#7a1f48"), (.5, "#e0607f"), (1, "#ffb8c0")), segs=5, steps=1)
    return [b, p]


def spine():
    """Living tower: a plated neck with a hood, and open jaws full of acid."""
    b = Part("Body")
    d, m, li, e = "#3a1a52", "#8a3cc4", "#b867ea", "#f0c8ff"
    mound(b, 1.0, .5, 30, 5)
    roots(b, 6, .7, 1.25, 31, .14)
    for i in range(5):
        a = 2 * math.pi * i / 5 + .4
        c, s = math.cos(a), math.sin(a)
        spike(b, (c * .72, s * .72, .15), (c * .82, s * .82, 1.02), .16, segs=5, bend=(c * .28, s * .28, 0), steps=2)
    t = Part("Turret", (0, 0, .3))
    neck = [(0, 0, .2), (0, -.34, .7), (0, -.42, 1.2), (0, -.16, 1.68), (0, .26, 1.96)]
    sweep(t, neck, [(.5, .5), (.44, .4), (.36, .32), (.3, .26), (.24, .2)],
          lambda k, a: ramp(math.sin(a), (-1, m), (0, d), (1, "#b98ad6" if math.sin(k * 40) > -.2 else "#5c2a72")), segs=8, steps=3,
          bump=lambda k, a: 1 + (.08 * math.sin(k * 40) if math.sin(a) > 0 else 0))     # ribbed throat in front
    for y, z, w, tl in ((-.14, .52, .54, 108), (-.34, .96, .5, 90), (-.34, 1.38, .44, 64), (-.06, 1.74, .37, 36)):
        plate(t, (0, y + .1, z), w, w, .6, d, m, e, tilt=tl, segs=6, point=.2)
    for sx in (-1, 1):          # hood
        for z, l in ((1.02, .5), (1.32, .66), (1.62, .54)):
            y = -.34 + (z - 1.0) * .45
            sweep(t, [(sx * .18, y, z), (sx * (.2 + l * .55), y - .1, z + .1), (sx * (.2 + l), y - .3, z + .02)], [(.12, .07), (.1, .05), 0],
                  lambda k, a: ramp(k, (0, m), (.6, li), (1, BONE)), segs=5, steps=1)
    sweep(t, [(0, .16, 1.98), (0, .5, 2.2), (0, .92, 2.16), (0, 1.36, 1.98)], [(.24, .2), (.33, .23), (.24, .14), (.06, .05)], skin(d, m, li), segs=8, steps=1)
    plate(t, (0, .42, 2.16), .35, .3, .56, m, li, e, segs=6, point=.24, tilt=4)
    sweep(t, [(0, .3, 1.92), (0, .66, 1.8), (0, 1.12, 1.62)], [(.2, .1), (.22, .08), (.05, .04)], d, segs=6, steps=1)
    orb(t, (0, .66, 1.98), (.2, .36, .13), lambda k, a: ramp(k, (0, "#9be82e"), (1, "#f0ff9a")), segs=7, rings=4, glow=True)
    for sx in (-1, 1):
        orb(t, (sx * .25, .74, 2.3), (.07, .11, .06), "#ffe14f", segs=6, rings=3, glow=True)
        spike(t, (sx * .2, .4, 2.3), (sx * .42, -.08, 2.82), .1, segs=5, bend=(sx * .1, .02, .1), steps=2)
        for y, z in ((1.2, 2.0), (1.0, 2.06)):
            spike(t, (sx * .12, y, z), (sx * .11, y + .04, z - .28), .045, segs=4)
        spike(t, (sx * .1, 1.0, 1.68), (sx * .1, 1.06, 1.9), .04, segs=4)
    return [b, t]


def hoard():
    """What the hive has stolen: a pile of gold and chests under a cage of ribs."""
    b = Part("Body")
    d, m, li = "#3a1a52", "#8a3cc4", "#c98af2"
    mound(b, 1.45, .5, 40, 6)
    roots(b, 7, 1.15, 1.8, 41, .15)
    bone = lambda t, a_: ramp(t, (0, d), (.16, m), (.32, "#c9a184"), (.45, BONE), (1, "#fffbea"))
    for i in range(4):          # ribs from both sides that nearly meet over the pile
        y = -.98 + i * .62
        k = 1 - abs(y + .05) * .2
        for sx in (-1, 1):
            sweep(b, [(sx * 1.2 * k, y, .1), (sx * 1.52 * k, y, .8), (sx * 1.2 * k, y + .05, 1.55), (sx * .55 * k, y + .12, 2.0), (sx * .1, y + .17, 2.06)],
                  [(.2, .24), (.15, .19), (.12, .16), (.09, .11), 0], bone, segs=6, steps=2)
            spike(b, (sx * 1.46 * k, y, .95), (sx * 1.82 * k, y - .05, 1.3), .09, segs=4, bend=(sx * .05, 0, -.05))
    sweep(b, [(0, -1.4, .25), (0, -1.42, 1.2), (0, -.85, 2.05), (0, .2, 2.24), (0, 1.1, 2.02), (0, 1.62, 1.6)],
          [(.27, .22), (.22, .18), (.19, .16), (.17, .14), (.12, .1), 0], skin(d, m, li), segs=8, steps=3, bump=lambda t, a: 1 + .1 * math.sin(t * 46))
    for y, z in ((-1.02, 1.98), (-.45, 2.26), (.2, 2.36), (.8, 2.24)):
        spike(b, (0, y, z - .06), (0, y - .16, z + .36), .1, segs=5)
    for x, y, a, shell, seam in ((-.76, .82, 24, "#8f9aa8", "#58f0ff"), (.8, .58, -34, "#3f9a5e", "#8dff6a"), (.12, 1.12, 6, "#a02a38", "#ff7a5a")):
        b.box((x, y, .46), (.64, .44, .34), shell, rot=(10, 8, a), bevel=.06)       # chests from earlier raids
        b.box((x, y, .69), (.68, .47, .14), "#39404e", rot=(10, 8, a), bevel=.05)
        b.box((x, y, .6), (.67, .465, .05), seam, rot=(10, 8, a), bevel=0, glow=True)
    for a, r, w in ((3.5, 1.34, .24), (3.8, 1.42, .16), (5.6, 1.36, .22), (5.3, 1.46, .15)):
        orb(b, (math.cos(a) * r, math.sin(a) * r, .36), (w, w, w * 1.25), lambda t, a_: ramp(t, (0, "#7a1650"), (.6, "#f03fa0"), (1, "#ffb0e0")), segs=7, rings=5, glow=True)
    p = Part("Pulse", (0, 0, .4))
    rnd = random.Random(42)
    lump = [rnd.uniform(-.08, .08) for _ in range(12)]
    orb(p, (0, -.1, .5), (.9, .86, .72), lambda t, a: ramp(t, (0, "#5a3608"), (.55, "#c98a1c"), (1, "#ffe07a")), segs=12, rings=7,
        shape=lambda u: 1 + lump[int((math.atan2(u.y, u.x) + math.pi) / (2 * math.pi) * 11.99)])
    for i in range(30):
        a, r = rnd.uniform(0, 2 * math.pi), .84 * math.sqrt(rnd.uniform(.02, 1))
        z = .52 + .72 * math.sqrt(max(0, 1 - (r / .9) ** 2))
        coin(p, (math.cos(a) * r, -.1 + math.sin(a) * r, z), .14, rot=(rnd.uniform(-50, 50), rnd.uniform(-50, 50), 0), glow=i % 3 == 0)
    return [b, p]


def shroud():
    """A tall stalk under a drooping bell that breathes out the cloud."""
    b = Part("Body")
    d, m, li, glow = "#2c1d5c", "#6f45d0", "#b79aff", "#cf8cff"
    mound(b, .95, .4, 44, 5)
    roots(b, 7, .6, 1.2, 45, .12)
    sweep(b, [(0, 0, .15), (.12, .05, .85), (-.08, -.05, 1.65), (0, 0, 2.5)], [.36, .22, .17, .26], skin(d, m, li), segs=9, steps=4,
          bump=lambda t, a: 1 + .1 * math.sin(t * 52))
    for i, z in enumerate((.72, 1.12, 1.52, 1.9)):       # glowing pores round the stalk
        for k in range(3):
            a = 2 * math.pi * k / 3 + i * .9
            x = .1 * math.sin(z * 2)
            orb(b, (x + math.cos(a) * .2, math.sin(a) * .2, z), (.09, .09, .12), glow, segs=6, rings=4, glow=True)
    for i in range(5):
        a = 2 * math.pi * i / 5 + .3
        spike(b, (math.cos(a) * .66, math.sin(a) * .66, .12), (math.cos(a) * .82, math.sin(a) * .82, .74), .11, segs=5, bend=(math.cos(a) * .16, math.sin(a) * .16, 0), steps=2)
    p = Part("Pulse", (0, 0, 2.4))
    n = 24
    P, C = [], []
    for v, r, z in ((0, .16, 2.44), (.2, .7, 2.3), (.34, 1.02, 2.12), (.42, 1.14, 2.1), (.55, 1.1, 2.36), (.7, .92, 2.74), (.85, .56, 3.04), (1, .2, 3.14)):
        row, crow = [], []
        for i in range(n):
            a = 2 * math.pi * i / n
            f = math.cos(a * 8)
            k = 1 + .05 * f * (1 - abs(v - .5))
            row.append((math.cos(a) * r * k, math.sin(a) * r * k, z - (.1 * f if .3 < v < .5 else 0)))
            c = ramp(v, (0, "#5a1f8a"), (.3, "#8a3cc4"), (.42, "#efd6ff"), (.52, m), (.8, "#9a78f0"), (1, "#d9c4ff"))
            crow.append(mix(c, hx(d), .45 if f < -.5 and v > .5 else 0))
        P.append(row)
        C.append(crow)
    grid(p, P, C)
    orb(p, (0, 0, 2.3), (.62, .62, .16), lambda t, a: ramp(t, (0, "#e7b8ff"), (1, "#8a3cc4")), segs=12, rings=4, glow=True)
    orb(p, (0, 0, 3.16), (.24, .24, .2), glow, segs=8, rings=5, glow=True)
    for i in range(8):          # threads hang from the rim, each with a light at its end
        a = 2 * math.pi * i / 8 + math.pi / 8
        c, s = math.cos(a), math.sin(a)
        l = (.55, .95, .7, 1.1)[i % 4]
        sweep(p, [(c * 1.0, s * 1.0, 2.16), (c * 1.1, s * 1.1, 2.1 - l * .4), (c * .94, s * .94, 2.1 - l)], [.08, .055, .03],
              lambda t, a_: ramp(t, (0, m), (1, "#e2c8ff")), segs=5, steps=2)
        orb(p, (c * .94, s * .94, 2.06 - l), (.085, .085, .11), glow, segs=6, rings=4, glow=True)
        a += math.pi / 8
        orb(p, (math.cos(a) * .82, math.sin(a) * .82, 2.8), (.15, .15, .1), glow, segs=7, rings=4, glow=True)
    for i in range(4):
        a = 2 * math.pi * i / 4 + .4
        c, s = math.cos(a), math.sin(a)
        spike(p, (c * .3, s * .3, 3.04), (c * .42, s * .42, 3.62), .09, segs=5, bend=(c * .14, s * .14, 0), steps=2)
    return [b, p]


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
def prism(p, x0, x1, prof, col, end=None, smooth=False):
    """A bar along x with the outline prof: [(y, z), ...] going round once."""
    C = [hx(col(i / len(prof))) if callable(col) else hx(col) for i in range(len(prof))]
    rows = [[(x, y, z) for y, z in prof] for x in (x0, x1)]
    grid(p, rows, [C, C], smooth=smooth)


def lid_arc(d, z, rise, n, grow=0.0, floor=0.0):
    """Outline of a rounded lid, d deep, sitting at height z."""
    r = d / 2 + grow
    return [(math.cos(math.pi * i / n) * r, z + floor + math.sin(math.pi * i / n) ** .8 * (rise + grow - floor)) for i in range(n + 1)]


def gem(b, c, r, dark, col, depth=.5):
    """Cut stone set into a face that looks forward (+Y)."""
    n = 6
    P, C = [], []
    for k, y, cc in ((1, 0, dark), (.92, depth * .5, col), (.5, depth, mix(hx(col), (1, 1, 1), .22))):
        P.append([(c[0] + math.cos(2 * math.pi * i / n) * r * k, c[1] + y * r, c[2] + math.sin(2 * math.pi * i / n) * r * k) for i in range(n)])
        C.append([(*hx(cc), 0.0)] * n)
    grid(b, P, C, smooth=False)


def tub(b, w, d, h, wall, col, inner, glow_col, k):
    """Open box with thick walls, a glowing heap inside."""
    for sy in (-1, 1):
        b.box((0, sy * (d - wall) / 2, h / 2), (w, wall, h), col, bevel=.035 * k)
    for sx in (-1, 1):
        b.box((sx * (w - wall) / 2, 0, h / 2), (wall, d - wall, h), col, bevel=.03 * k)
    b.box((0, 0, h * .2), (w - wall, d - wall, h * .3), inner, bevel=0)
    orb(b, (0, 0, h * .42), (w * .43, d * .38, h * .42), glow_col, segs=8, rings=4, glow=True, smooth=False)


def loot(b, w, d, h, k, seed, n, gems):
    rnd = random.Random(seed)
    for i in range(n):
        x, y = rnd.uniform(-.36, .36) * w, rnd.uniform(-.28, .28) * d
        z = h * .84 - (abs(x) / w + abs(y) / d) * h * .3
        if i % 3 < 2:
            coin(b, (x, y, z), .13 * k, rot=(rnd.uniform(-50, 50), rnd.uniform(-50, 50), 0))
        else:
            crystal_shard(b, (x, y, z - .1 * k), (rnd.uniform(-.5, .5), rnd.uniform(-.5, .5), 1), .34 * k, .07 * k, *gems, segs=5)


def chest_small():
    """Supply crate: plain steel, one lamp. Useful, not fancy."""
    b, k = Part("Body"), 1.0
    w, d, h = 1.3, .9, .56
    steel, dark, trim = "#8d99a8", "#39424f", "#c4ced9"
    tub(b, w, d, h, .1, steel, dark, CYAN, k)
    loot(b, w, d, h, k, 1, 5, ("#1f6f9e", "#4cc4ea", "#a8f6ff"))
    for sx in (-1, 1):
        for sy in (-1, 1):      # corner guards double as feet
            b.box((sx * w * .46, sy * d * .45, h * .47), (.2, .2, h * 1.02), dark, bevel=.045)
        b.box((sx * (w / 2 + .05), 0, h * .62), (.06, .44, .07), trim, bevel=.02)
        for y in (-.19, .19):
            b.box((sx * (w / 2 + .02), y, h * .62), (.1, .07, .11), dark, bevel=.02)
        b.box((sx * .34, d / 2 + .012, h * .4), (.3, .03, .26), dark, bevel=.012)
        for i in range(3):
            b.box((sx * .34, d / 2 + .03, h * .4 - .08 + i * .08), (.22, .02, .028), trim, bevel=0)
    b.box((0, d / 2 + .03, h * .5), (.26, .08, .42), dark, bevel=.03)
    gem(b, (0, d / 2 + .06, h * .52), .085, "#1b7f9a", CYAN)
    lid = Part("Lid", (0, -d / 2, h))
    prism(lid, -w * .5, w * .5, [(d * .5, h), (d * .5, h + .13), (d * .34, h + .3), (-d * .34, h + .3), (-d * .5, h + .13), (-d * .5, h)],
          lambda t: mix(hx(steel), (1, 1, 1), .28 if .2 < t < .5 else .05))
    for sx in (-1, 0, 1):
        x, ww = sx * w * .42, .1 if sx else .15
        prism(lid, x - ww, x + ww, [(d * .53, h - .02), (d * .53, h + .15), (d * .36, h + .345), (-d * .36, h + .345), (-d * .53, h + .15), (-d * .53, h - .02)], dark)
    lid.box((0, 0, h + .36), (.1, d * .5, .03), CYAN, bevel=0, glow=True)
    for sx in (-1, 1):
        lid.box((sx * .27, d * .5 + .012, h + .075), (.2, .03, .035), CYAN, bevel=0, glow=True)
    lid.box((0, d * .54, h + .05), (.2, .07, .16), trim, bevel=.03)
    return [b, lid]


def chest_large():
    """Armoury chest: green armour plates, silver bands, power cells on both sides."""
    b, k = Part("Body"), 1.3
    w, d, h = 1.3 * k, .9 * k, .6 * k
    green, dark, silver = "#2f8f55", "#17452e", "#dfe7ec"
    tub(b, w, d, h, .13, green, dark, GREEN, k)
    loot(b, w, d, h, k, 2, 8, ("#1f8a4a", "#58e08a", "#d0ffe0"))
    b.box((0, 0, .05), (w * 1.04, d * 1.06, .14), dark, bevel=.04)
    for sx in (-1, 1):
        b.box((sx * w * .27, 0, h * .5), (.17, d * 1.09, h * 1.02), silver, bevel=.04)
        for sy in (-1, 1):
            b.box((sx * w * .47, sy * d * .46, h * .45), (.24, .24, h * 1.0), silver, bevel=.06)
        for z in (.2, .58):
            b.cyl((sx * w * .27, d * .55, z), .035, .03, .04, dark, rot=(-90, 0, 0), segs=6)
        # power cells
        b.cyl((sx * (w / 2 + .13), 0, h * .5), .13, .13, d * .5, GREEN, rot=(90, 0, 0), segs=10, glow=True)
        for y in (-.27, 0, .27):
            b.cyl((sx * (w / 2 + .13), y * k * .8, h * .5), .17, .17, .1, dark if y else silver, rot=(90, 0, 0), segs=10, bevel=.02)
    b.box((0, d * .53, h * .55), (.5, .12, .52), silver, bevel=.06)
    b.box((0, d * .53 + .05, h * .55), (.36, .06, .38), dark, bevel=.03)
    gem(b, (0, d * .53 + .07, h * .55), .15, "#1d9a4c", "#7dffa0")
    lid = Part("Lid", (0, -d / 2, h))
    prism(lid, -w * .5, w * .5, lid_arc(d, h, .5, 7), lambda t: ramp(math.sin(t * math.pi * 1.1), (0, "#26784a"), (1, "#55c883")))
    for x, ww in ((-w * .27, .085), (w * .27, .085), (-w * .47, .1), (w * .47, .1)):
        prism(lid, x - ww, x + ww, lid_arc(d, h, .5, 7, .05, -.02), lambda t: ramp(math.sin(t * math.pi * 1.1), (0, "#aebbc4"), (1, "#ffffff")))
    for x in (-.17, 0, .17):    # chevrons of light on the lid
        prism(lid, x - .035, x + .035, [(y, z + .015) for y, z in lid_arc(d * .8, h + .05, .47, 6)], GREEN)
    for f in lid.bm.faces[-24:]:
        for l in f.loops:
            l[lid.col] = (*hx(GREEN), 0.0)
    for sx in (-1, 1):      # end plates with a lamp
        x = sx * (w * .47 + .1)
        prism(lid, x, x + sx * .025, lid_arc(d * .78, h + .04, .4, 7), "#26784a")
        lid.box((x + sx * .03, 0, h + .2), (.03, .4, .07), GREEN, bevel=0, glow=True)
    lid.box((0, d * .55, h + .06), (.3, .12, .24), silver, bevel=.05)
    return [b, lid]


def chest_legend():
    """The prize: red lacquer in a gold frame, claw feet, a crown of horns and a great gem."""
    b, k = Part("Body"), 1.55
    w, d, h = 1.3 * k, .9 * k, .6 * k
    red, dark, gold, gold_l, gold_d = "#a81f33", "#4a0e1c", "#f0b030", "#ffd55e", "#a86a1c"
    fire = ("#a81430", "#ff4a4a", "#ffd0b0")
    tub(b, w, d, h, .15, red, dark, "#ffb060", k)
    loot(b, w, d, h, k, 3, 13, fire)
    for z, hh, g in ((.09, .15, .1), (h - .05, .12, .06)):
        b.box((0, 0, z), (w + g, d + g, hh) if z < .2 else (w + g, .01, .01), gold, bevel=.04 if z < .2 else 0)
    for sy in (-1, 1):
        b.box((0, sy * d * .5, h - .06), (w + .06, .1, .12), gold, bevel=.03)
    for sx in (-1, 1):
        b.box((sx * w * .5, 0, h - .06), (.1, d, .12), gold, bevel=.03)
        for sy in (-1, 1):
            sweep(b, [(sx * w * .47, sy * d * .47, h), (sx * w * .53, sy * d * .54, h * .66), (sx * w * .5, sy * d * .5, h * .3), (sx * w * .56, sy * d * .6, .02)],
                  [.13, .15, .11, .13], lambda t, a: ramp(t, (0, gold), (.35, gold_l), (.7, gold_d), (1, gold)), segs=6, steps=2)
            for o in (-.5, .1, .7):
                a = math.atan2(sy, sx) + (o - .1)
                spike(b, (sx * w * .56, sy * d * .6, .08), (sx * w * .56 + math.cos(a) * .3, sy * d * .6 + math.sin(a) * .3, .0), .06, col=gold_l, root=gold_d, segs=4, bend=(0, 0, .06))
        # curling gold on the front panels
        sweep(b, [(sx * .36, d * .52, h * .22), (sx * .62, d * .53, h * .24), (sx * .74, d * .53, h * .5), (sx * .56, d * .53, h * .66), (sx * .46, d * .53, h * .48)],
              [.035, .045, .045, .035, .02], gold_l, segs=4, steps=2)
        b.cyl((sx * (w * .5 + .06), 0, h * .55), .13, .1, .1, gold, rot=(0, sx * 90, 0), segs=8, bevel=.02)
        sweep(b, [(sx * (w * .5 + .1), -.2, h * .56), (sx * (w * .5 + .16), -.17, h * .3), (sx * (w * .5 + .16), .17, h * .3), (sx * (w * .5 + .1), .2, h * .56)],
              [.045] * 4, gold_l, segs=5, steps=2)
    b.cyl((0, d * .52, h * .56), .3, .24, .14, gold, rot=(-90, 0, 0), segs=8, bevel=.03)
    gem(b, (0, d * .52 + .06, h * .56), .2, fire[0], fire[1], .6)
    lid = Part("Lid", (0, -d / 2, h))
    prism(lid, -w * .49, w * .49, lid_arc(d, h, .62, 9), lambda t: ramp(math.sin(t * math.pi * 1.08), (0, "#8a1830"), (.7, "#c92f42"), (1, "#ff6a62")))
    for x, ww in ((-w * .47, .11), (w * .47, .11), (-w * .2, .06), (w * .2, .06)):
        prism(lid, x - ww, x + ww, lid_arc(d, h, .62, 9, .06, -.03), lambda t: ramp(math.sin(t * math.pi * 1.08), (0, gold_d), (.6, gold), (1, gold_l)))
    lid.box((0, 0, h + .66), (w * .92, .12, .09), gold, bevel=.03)
    for x, s_ in ((0, .5), (-.3, .36), (.3, .36), (-.6, .26), (.6, .26)):   # crest
        spike(lid, (x, 0, h + .62), (x * 1.35, -.05, h + .68 + s_), .1, col=gold_l, root=gold_d, segs=4)
    for sx in (-1, 1):
        x = sx * (w * .47 + .11)
        prism(lid, x, x + sx * .03, lid_arc(d * .8, h + .05, .5, 9), "#8a1830")
        spike(lid, (sx * w * .5, .1, h + .4), (sx * (w * .5 + .34), .02, h + 1.02), .12, segs=6, bend=(sx * .2, 0, -.1), steps=2)
        gem(lid, (sx * .52, d * .4, h + .24), .1, fire[0], fire[1])
    lid.cyl((0, d * .5, h + .16), .16, .13, .12, gold, rot=(-90, 0, 0), segs=8, bevel=.02)
    gem(lid, (0, d * .5 + .05, h + .16), .09, "#b86a10", "#ffd23c")
    return [b, lid]


def crystal(seed, n, spread, tall):
    b = Part("Body")
    rnd = random.Random(seed)
    for i in range(5):
        a = 2 * math.pi * i / 5 + rnd.uniform(-.4, .4)
        r = spread * rnd.uniform(.35, .75)
        s = rnd.uniform(.3, .5)
        chiselled(b, (math.cos(a) * r, math.sin(a) * r, .04), (s, s * .9, s * .55), seed + i, "#3a3442", "#7d7488", sub=1, cuts=5)
    cols = ("#0f4a86", "#2394d4", "#7fecff")
    for i in range(n):
        ring = 0 if i == 0 else 1 if i <= n * .5 else 2
        a = i * 2.4 + rnd.uniform(-.3, .3)
        r = spread * (0, .42, .7)[ring] * rnd.uniform(.85, 1.1)
        lean = (.06, .3, .62)[ring]
        h = tall * (1.3, .92, .5)[ring] * rnd.uniform(.8, 1.12)
        dirn = (math.cos(a) * lean, math.sin(a) * lean, 1)
        crystal_shard(b, (math.cos(a) * r, math.sin(a) * r, -.05), dirn, h, h * (.17, .17, .22)[ring], *cols, twist=i * 1.3)
    return [b]


def vent():
    """A crusty chimney: flux glows in the crater and through cracks in its side."""
    b = Part("Body")
    n = 14
    rnd = random.Random(60)
    wob = [1 + rnd.uniform(-.07, .07) for _ in range(n)]
    P, C = [], []
    rows = ((1.05, -.05, "#2f3a30"), (.98, .16, "#4a584a"), (.8, .22, "#6d7d66"), (.74, .42, "#46533f"), (.6, .5, "#7f9174"), (.52, .78, "#56654c"), (.5, .9, "#a9bf90"),
            (.4, .92, "#c8e6a0"), (.33, .74, "#3f7a3a"))
    for j, (r, z, c) in enumerate(rows):
        P.append([(math.cos(2 * math.pi * i / n) * r * wob[i], math.sin(2 * math.pi * i / n) * r * wob[i], z + (wob[(i + j) % n] - 1) * .7) for i in range(n)])
        C.append([(*hx(GREEN), 0.0) if i % 5 == 1 and j in (3, 5) else hx(c) for i in range(n)])
    grid(b, P, C, smooth=False, close=False)
    orb(b, (0, 0, .76), (.36, .36, .1), lambda t, a: ramp(t, (0, "#2fbf6a"), (1, "#d8ffd8")), segs=9, rings=4, glow=True)
    for i in range(6):
        a = 2 * math.pi * i / 6 + rnd.uniform(-.3, .3)
        r, k = rnd.uniform(.8, .98), rnd.uniform(.1, .2)
        if i % 2:
            orb(b, (math.cos(a) * r, math.sin(a) * r, .14 + k * .4), (k, k, k * 1.1), lambda t, a_: ramp(t, (0, "#1f8a4a"), (1, "#c8ffd0")), segs=6, rings=4, glow=True)
        else:
            chiselled(b, (math.cos(a) * r, math.sin(a) * r, .08), (k * 1.7, k * 1.4, k * 1.3), 61 + i, "#3a4638", "#8a9a80", sub=1, cuts=5)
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
    n = 22
    wob = [1 + rnd.uniform(-.1, .03) for _ in range(n)]
    P, C = [], []
    for k, z, c in ((1.02, -.1, GREY_D), (.96, .1, GREY), (.88, .15, GREY_L), (.8, .3, GREY), (.68, .35, GREY_L), (.3, .38, GREY)):
        P.append([(math.cos(2 * math.pi * i / n) * k * wob[(i * (1 if k > .85 else 5)) % n], math.sin(2 * math.pi * i / n) * k * wob[(i * (1 if k > .85 else 5)) % n],
                   z + rnd.uniform(-.03, .03)) for i in range(n)])
        C.append([mix(hx(c), hx(GREY_D), rnd.uniform(.35, .85)) for i in range(n)])
    grid(b, P, C, smooth=False)
    for i in range(14):
        a = 2 * math.pi * i / 14 + rnd.uniform(-.2, .2)
        k = rnd.uniform(.05, .16)
        d = rnd.uniform(.74, .95)
        chiselled(b, (math.cos(a) * d, math.sin(a) * d, .14), (k, k * rnd.uniform(.7, 1), k * 1.1), 71 + i, GREY_D, GREY_L, sub=1, cuts=5)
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


def rock_b():
    """Three broken boulders leaning on each other. Every stage uses it, so it stays grey."""
    b = Part("Body")
    chiselled(b, (.12, 0, .26), (.98, .8, .66), 85, GREY_D, GREY_L, cuts=12)
    chiselled(b, (-.72, -.3, .12), (.5, .46, .4), 86, GREY_D, GREY_L, cuts=8)
    chiselled(b, (.5, .68, .08), (.42, .34, .3), 87, GREY_D, GREY_L, cuts=8)
    chiselled(b, (-.5, .52, .02), (.22, .26, .18), 88, GREY_D, GREY_L, sub=1, cuts=6)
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


def mesa(seed, tall, steps):
    """Table rock of red and pale beds. Hard beds stick out, soft ones are worn back, and
    gullies cut down through all of them."""
    b = Part("Body")
    rnd = random.Random(seed)
    n = 17
    out = [1 + .1 * math.sin(2 * math.pi * i / n * 2 + seed) + rnd.uniform(-.08, .08) for i in range(n)]
    cut = [rnd.uniform(.1, .2) if i % 5 == seed % 5 or i % 7 == 3 else 0 for i in range(n)]
    hard, soft, red, pale = "#f4e8da", "#b89c8a", "#d4ae98", "#fff6ea"
    P, C = [], []

    def row(r, z, c, rough=.02):
        P.append([(math.cos(2 * math.pi * i / n) * r * out[i] * (1 - cut[i] * min(1, .3 + z / tall)),
                   math.sin(2 * math.pi * i / n) * r * out[i] * (1 - cut[i] * min(1, .3 + z / tall)), z + rnd.uniform(-rough, rough) * tall) for i in range(n)])
        C.append([mix(hx(c), hx(soft), .5 if cut[i] else rnd.uniform(0, .18)) for i in range(n)])
    z, r = 0.0, .9
    row(1.02, -.1, soft)
    row(.96, tall * .06, red)
    for i in range(steps):
        h = tall * rnd.uniform(.9, 1.1) / steps
        row(r - .02, z + h * .12, soft)
        row(r - .05, z + h * .48, red if i % 2 else soft)
        row(r + .005, z + h * .56, hard)
        row(r - .01, z + h * .93, pale if i % 2 else hard)
        r2 = r * rnd.uniform(.76, .88)
        if i < steps - 1:
            row(r2 + .03, z + h * 1.0, red)
        z += h
        last, r = r, r2
    row(last * .82, z - tall * .015, pale)
    row(last * .4, z - tall * .03, hard)
    grid(b, P, C, smooth=False)
    for i in range(5):          # fallen blocks at the foot and on the ledges
        a = rnd.uniform(0, 6.28)
        k = rnd.uniform(.08, .17)
        chiselled(b, (math.cos(a) * .92, math.sin(a) * .92, .08), (k, k * .8, k * .9), seed + i, soft, hard, sub=1, cuts=5)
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


def scrub():
    """Dry thorn bush: bent twigs, straw blades and a few seed heads."""
    b = Part("Body")
    rnd = random.Random(200)
    for i in range(13):
        a = 2.4 * i
        c, s, h, l = math.cos(a), math.sin(a), rnd.uniform(.38, .72), rnd.uniform(.18, .55)
        w = rnd.uniform(.03, .045)
        side = Vector((-s, c, 0)) * w
        P, C = [], []
        for t, k, col in ((0, 1, "#7d5f33"), (.45, 1.1, "#b8944c"), (.8, .7, "#dcc078")):
            q = Vector((c * (.05 + l * t ** 1.6), s * (.05 + l * t ** 1.6), h * math.sin(t * 1.75)))
            P.append([q - side * k, q + Vector((0, 0, w * .7)), q + side * k])
            C.append([hx(col)] * 3)
        P.append([Vector((c * (.05 + l), s * (.05 + l), h * .96))])
        C.append([hx("#f0dc9a")])
        grid(b, P, C, smooth=False)
    for i in range(4):
        a = 1.57 * i + .4
        c, s = math.cos(a), math.sin(a)
        sweep(b, [(0, 0, 0), (c * .14, s * .14, .4), (c * .1 + .05, s * .1, .84)], [.018, .014, .01], "#8a6a3c", segs=3, steps=1)
        orb(b, (c * .1 + .05, s * .1, .87), (.045, .045, .085), "#c8703c", segs=5, rings=3)
    return [b]


def stones(seed, col):
    b = Part("Body")
    rnd = random.Random(seed)
    for i in range(6):
        k = rnd.uniform(.08, .26) if i else .3
        r = rnd.uniform(.25, .55) if i else 0
        chiselled(b, (math.cos(i * 1.3) * r, math.sin(i * 1.3) * r, k * .22), (k, k * rnd.uniform(.65, 1), k * .72), seed + i,
                  mix(hx(col), (.1, .05, .05), .3), mix(hx(col), (1, 1, 1), .22), sub=1, cuts=6)
    return [b]


def cactus():
    """Ribbed column with two raised arms, spines and a flower."""
    b = Part("Body")

    def green(t, a):
        k = .5 + .5 * math.cos(a * 6)
        return mix(ramp(t, (0, "#4a5a30"), (.6, "#5f7a3c"), (1, "#86a050")), hx("#c9d688"), k * .45)
    ribs_ = lambda t, a: 1 + .13 * math.cos(a * 6)
    sweep(b, [(0, 0, -.05), (0, 0, .3), (.02, 0, .8), (.02, 0, 1.08)], [.17, .2, .19, .12], green, segs=12, steps=1, bump=ribs_)
    sweep(b, [(.12, 0, .42), (.34, .02, .44), (.4, .03, .6), (.4, .03, .86)], [.09, .11, .11, .07], green, segs=8, steps=1)
    sweep(b, [(-.1, .04, .58), (-.29, .08, .58), (-.34, .09, .72), (-.33, .09, .9)], [.08, .09, .09, .055], green, segs=8, steps=1)
    for x, y, z, r in ((.02, 0, 1.13, .1), (-.33, .09, .93, .06)):
        for i in range(5):
            a = 2 * math.pi * i / 5
            spike(b, (x, y, z - .03), (x + math.cos(a) * r * 1.3, y + math.sin(a) * r * 1.3, z + r * .7), r * .5, col="#ff8a5a", root="#d9405a", segs=3)
        orb(b, (x, y, z + r * .25), r * .4, "#ffe08a", segs=5, rings=3)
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
    "villager": worker, "crossbow": trooper, "friar": mender, "wagon": crawler, "owl": gunship,
    "keep": core, "barracks": barracks, "siege_yard": foundry, "cottage": habitat, "watchtower": turret,
    "roost": airfield, "smithy": workshop, "beacon": uplink, "catapult": mortar, "loot_pile": hoard, "hex_totem": shroud,
    "goblin": skitter, "potter": spitter, "tusker": brute, "vulture": wasp, "labourer": gatherer,
    "runner": courier, "great_hall": heart, "war_tent": spawner, "spike_tower": spine, "boss": boss,
    "chest_small": chest_small, "chest_large": chest_large, "chest_legend": chest_legend,
    "ore_a": lambda: crystal(50, 11, .8, 1.55), "ore_b": lambda: crystal(54, 9, .75, 1.3),
    "vent": vent, "money": money,
    "rock_a": lambda: boulder(80, (1.1, 1.0, .9)), "rock_b": rock_b,
    "spire": spire, "arch": arch, "rubble": rubble,
    "mesa_a": lambda: mesa(90, 1.6, 3), "mesa_b": lambda: mesa(93, 1.0, 2),
    "ice_a": lambda: ice(100, 6, 1.5), "ice_b": lambda: ice(104, 5, 1.0),
    "mossy_a": lambda: boulder(110, (1.0, 1.0, .95), "#8ba063"), "mossy_b": lambda: boulder(117, (1.2, .85, .7), "#8ba063"),
    "basalt_a": lambda: basalt(120, 1.45), "basalt_b": lambda: basalt(124, .85),
    "ribs": ribs, "growth": growth, "fangs_a": lambda: fangs(130, 5, 1.5), "fangs_b": lambda: fangs(134, 4, 1.0),
}
PROPS = {
    "scrub": scrub, "cactus": cactus, "stones": lambda: stones(210, "#a58a74"),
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
