"""The loose things of a fight: rocks, beams, dropped shields and helmets, bolts. All of them in one file with one
texture: assets/look/loose.glb + loose_col.png (scripts/bits.gd reads them; its node names are the kinds there).

    blender -b -P tools/loose.py -- loose        [QUICK=1 rough bake, GPU=1 bake on the card]

Uses the machinery of convert.py. Sculptor's space: forward -Y, up Z. Thrown things lie flat around their middle;
bolts have their tip at the origin and point forward.
"""
import os
import sys

_here = os.path.dirname(os.path.abspath(__file__))
exec(compile(open(_here + "/convert.py", encoding="utf-8").read().split("\nfor name in sys.argv")[0], "convert.py", "exec"))     # everything but its last lines
from hum import strawhat, helm      # noqa: E402

sin, cos = math.sin, math.cos
FWD = (0, -1, 0)
FLAT = np.array([[-1., 0, 0], [0, -1, 0], [0, 0, 1]])                    # x right, y forward, z up
R_DOOR = np.stack([V(-1, 0, 0), V(0, 0, -1), V(0, -1, 0)], 1)


def pebble(seed, n, k):
    rg = np.random.default_rng(seed); b = S(.016)
    b.ell((0, 0, 0), (.4, .36, .3), eul(*rg.uniform(0, 90, 3)))
    for _ in range(n): b.ell(rg.normal(size=3) * .17, rg.uniform(.2, .32, 3), eul(*rg.uniform(0, 90, 3)), k=.12)
    for _ in range(4): u = nrm(rg.normal(size=3)); b.box(u * .62, (.5, .5, .2), frame_to(u), rd=.04, k=.06, m="s")     # a few flat, broken sides
    b.disp(lambda p: fbm(p, 3., 4, seed) * .035 + ridge(p, 5, 3, seed) * .012, "pb%d" % seed)
    return [b.mesh("pebble%d" % seed, rock("#a89a86", "#6d6154", k), (.05, .2))]


def beam():
    rg = np.random.default_rng(3); b = S(.012); b.box((0, 0, 0), (.115, .8, .1), rd=.03)
    for s in (1, -1):
        for _ in range(6): x, z = rg.uniform(-.075, .075), rg.uniform(-.06, .06); b.cone((x, s * .68, z), (x * 1.15, s * rg.uniform(.86, 1.02), z), .05, .012, k=.02)
    b.dent([(-.05, -.5, .1), (.02, 0, .1), (-.03, .45, .1)], .012, .02); b.disp(lambda p: fbm(p, (13, 1.6, 13), 4, 2) * .02, "bm")
    m = S(.01)
    for y in (-.42, .46):
        m.box((0, y, 0), (.13, .055, .115), rd=.015)
        for x in (-.07, .07): m.ell((x, y, .115), .024, k=.004)
    m.disp(lambda p: fbm(p, 12, 3, 1) * .005, "bi")
    return [b.mesh("bm_w", wood(1, "#a06a3a", "#54331a")), m.mesh("bm_i", iron("#6f6c70", .3))]


def chip():
    b = S(.004); b.cone((0, -.17, 0), (0, .05, 0), .012, .045, k=.01); b.cone((.01, .15, .005), (0, .0, 0), .014, .042, k=.02); b.disp(lambda p: fbm(p, (40, 5, 40), 3, 2) * .012, "ch")
    return [b.mesh("chip", wood(1, "#b98250", "#6b4424"))]


def wheel():
    b = S(.01); b.tor((0, 0, 0), (0, 0, 1), .42, .068, sq=1.15); b.cyl((0, 0, -.1), (0, 0, .1), .11, .03)
    for i in range(8): a = i * math.tau / 8; b.tube([(.08 * cos(a), .08 * sin(a), 0), (.4 * cos(a), .4 * sin(a), 0)], [.048, .036], 4, k=.02)
    b.disp(lambda p: fbm(p, 9, 3, 2) * .012, "wh"); m = S(.01); m.tor((0, 0, 0), (0, 0, 1), .487, .03, sq=2.); m.cyl((0, 0, -.125), (0, 0, .125), .055, .02); m.tor((0, 0, .1), (0, 0, 1), .1, .018)
    return [b.mesh("wh_w", wood(1, "#a06a3a", "#54331a")), m.mesh("wh_i", iron("#77747a", .3))]


def cap():
    """an orc's cap of hide with two horns"""
    b = S(.007); b.ell((0, 0, 0), (.25, .27, .2)); b.box((0, 0, -.2), (.5, .5, .17), m="s", rd=.01, k=.02); b.tor((0, 0, -.02), (0, 0, 1), .245, .035, k=.02)
    for i in range(3): a = i * math.pi / 3; b.dent([(.25 * cos(a), .27 * sin(a), 0), (0, 0, .21), (-.25 * cos(a), -.27 * sin(a), 0)], .012, .018)
    b.disp(lambda p: fbm(p, 10, 3, 2) * .01, "cp"); n = S(.007)
    for s in (1, -1): n.tube([(s * .2, 0, .06), (s * .33, -.01, .1), (s * .4, -.03, .24)], [.06, .045, .008], 9)
    return [b.mesh("cap_l", leather("#8a5230", "#4a2814")), n.mesh("cap_h", bone("#eadcb4"))]


def tusk():
    b = S(.01); b.tube([(0, .4, 0), (.03, .1, 0), (0, -.2, 0), (-.14, -.44, 0)], [.115, .1, .07, .012], 16); b.disp(lambda p: fbm(p, (12, 3, 12), 3, 2) * .008, "tk"); m = S(.008)
    for y in (.3, .38): m.tor((.012, y, 0), (0, 1, 0), .112, .026, sq=1.4)
    return [b.mesh("tk_b", bone("#f0e2bc")), m.mesh("tk_g", hbrass())]


CLAY = lambda: rock("#c8683a", "#8a3c1e", 0)


def shard():
    b = S(.005); b.ell((0, 0, -.3), .36); b.ell((0, 0, -.3), .315, m="s", k=.01); q = np.array([(.13, .02), (.05, .13), (-.09, .1), (-.13, -.05), (.02, -.13)]); poly(b, q, (0, 0, 0), np.eye(3), .3, .01, m="i"); b.disp(lambda p: fbm(p, 16, 3, 2) * .005, "sd")
    return [b.mesh("shard", CLAY())]


def jar():
    b = S(.01); rev(b, (0, 0, -.45), (0, 0, 1), [(0, .03), (.2, .03), (.37, .24), (.35, .5), (.17, .7), (.16, .78), (.22, .85)], .035, n=30); b.ell((0, 0, -.1), (.36, .36, .33)); b.disp(lambda p: fbm(p, 7, 3, 1) * .012, "jr"); r = S(.008)
    for z in (.27, .31): r.tor((0, 0, z), (0, 0, 1), .18, .024)
    c = S(.008); c.tube([(0, 0, .36), (.03, 0, .52), (-.02, .02, .68)], [.13, .09, .02], 10); c.disp(lambda p: fbm(p, 9, 3, 1) * .03, "rg"); s = S(.008); s.tor((0, 0, -.12), (0, 0, 1), .372, .03, sq=2.)
    return [b.mesh("jr_c", CLAY()), r.mesh("jr_r", ropem()), c.mesh("jr_g", hcloth("#ffb040", "#e0661c", 1., None, 0)), s.mesh("jr_b", hcloth("#f0cf80", "#c8963c", 1., None, 0))]


def shaft(L, r, head, feather, col):
    b = S(max(.006, r * .16)); b.tube([(0, head * .8, 0), (0, L, 0)], r, 6); b.disp(lambda p: fbm(p, (20, 2, 20), 3, 1) * r * .15, ("sf", r)); m = S(max(.006, r * .16)); m.cone((0, .02, 0), (0, head * .75, 0), .012, r * 2.1, k=0); m.cone((0, head * .75, 0), (0, head, 0), r * 2.1, r * 1.15, k=.01)
    m.tor((0, head * 1.1, 0), (0, 1, 0), r * 1.1, r * .35); f = S(max(.006, r * .16))
    for i in range(3):
        a = math.pi / 2 + i * math.tau / 3; u = V(cos(a), 0, sin(a)); poly(f, [(0, L - feather), (r * 4.2, L - feather * .7), (r * 4.6, L + .02), (0, L - .06)], (0, 0, 0), np.stack([u, V(0, 1, 0), np.cross(u, V(0, 1, 0))], 1), max(.012, r * .3), .004)
    return [b.mesh("sf_w", wood(1, "#b98250", "#6b4424")), m.mesh("sf_i", steel("#c3c9d2", .05)), f.mesh("sf_f", hcloth(col, col, 1., None, .1))]


def helmet():
    o = [x for x in flat(helm("lh", Fr((0, 0, 0)), plume=False, visor=True)) if x.type == "MESH"]; X = np.concatenate([grab(evaluated(x)) for x in o]); lo, hi = X.min(0), X.max(0); c = S(.012)
    c.tube([(0, lo[1] + .1, hi[2] - .08), (0, (lo[1] + hi[1]) / 2, hi[2] + .1), (0, hi[1] + .06, hi[2] - .12), (0, hi[1] + .1, hi[2] - .4)], [.04, .085, .09, .02], 16); c.disp(lambda p: ridge(p, (14, 4, 4), 2, 3) * .02, "crest")
    return o + [c.mesh("lh_crest", hcloth("#2f6cf0", "#1a3fa0", 1., None, .1))]


def bow():
    return [x for x in flat(bigbow("lb", (0, 0, 0), FWD, (0, 0, 1), 1., False)) if x.type == "MESH"]


def flat(o): return [y for x in o for y in flat(x)] if isinstance(o, (list, tuple)) else [o] if hasattr(o, "name") else []


ALL = [("boulder", lambda: pebble(5, 5, .35), 1.05, 420), ("stone", lambda: pebble(9, 3, .1), .3, 90), ("beam", beam, 1.9, 300), ("chip", chip, .32, 40), ("wheel", wheel, 1., 520), ("cap", cap, .66, 260), ("tusk", tusk, .92, 200),
       ("shard", shard, .26, 60), ("jar", jar, 1.1, 420), ("bolt", lambda: shaft(.92, .032, .2, .3, "#e8ecf4"), 0, 160), ("lance", lambda: shaft(1.9, .066, .42, .5, "#e4d4a4"), 0, 220),
       ("shield", lambda: shield("ls", (0, 0, 0), FLAT, False, 0), 1.2, 420), ("door", lambda: [x for x in door("ld", (0, 0, 0), R_DOOR) if "_ar" not in x.name and "_fl" not in x.name], 1.25, 420), ("helmet", helmet, .72, 420),
       ("sword", lambda: sword("lw", (0, 0, 0), FWD, (1, 0, 0), .74, 1.6), 1.15, 240), ("cleaver", lambda: cleaver_wpn("lc", (0, 0, 0), FWD, (1, 0, 0)), 1.2, 260), ("crossbow", bow, 1.1, 360), ("hat", lambda: [x for x in flat(strawhat("lt", Fr((0, 0, 0)))) if x.type == "MESH"], .8, 260)]


def loose():
    reset(); sys.modules["mats"]._c.clear(); lows = []; highs = []
    for i, (kind, f, long, n) in enumerate(ALL):
        obs = f(); bpy.context.view_layer.update(); hi = [link(evaluated(o), "hi") for o in obs]
        for o in obs: o.hide_render = True
        hi = join(hi, "high_" + kind) if len(hi) > 1 else hi[0]; X = grab(hi.data); lo_, up = X.min(0), X.max(0); s = long / max(up - lo_) if long else 1.; mid = (lo_ + up) / 2 if long else V(0, 0, 0)
        hi.data.vertices.foreach_set("co", ((X - mid) * s).astype(f32).ravel()); hi.data.update(); ext = (up - lo_) * s
        lo = fuse([hi], n, max(.006, min(.02, float(ext.min()) / 7)), kind); drop_small(lo, .01); say(kind, ext.round(2).tolist(), tri_count(lo.data)); lows.append(lo); highs.append(hi)
    off = [V(4. * i, 0, 0) for i in range(len(lows))]; part = np.concatenate([np.full(len(o.data.vertices), i) for i, o in enumerate(lows)])
    for lo, hi, t in zip(lows, highs, off):
        for o in (lo, hi): o.matrix_world = Matrix.Translation(t.tolist()) @ o.matrix_world
    bpy.context.view_layer.update(); lo = join(lows, "loose"); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); lo.data.polygons.foreach_set("use_smooth", np.ones(len(lo.data.polygons), bool))
    for a in list(lo.data.uv_layers): lo.data.uv_layers.remove(a)
    only([lo], lo); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(78), island_margin=.0, area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.003, rotate=True); bpy.ops.object.mode_set(mode="OBJECT")
    for o in bpy.data.objects: o.hide_render = o not in highs and o is not lo
    R = bake(highs, lo, 1024, (.03, .09)); R["normal"] = R.pop("real"); os.makedirs(ROOT + "/sculpt/bake", exist_ok=True); np.savez(f"{ROOT}/sculpt/bake/loose.npz", **{k: x.astype(np.float16) for k, x in R.items()})
    v = grab(lo.data) - np.array([off[p] for p in part]); v[:, :2] *= -1; lo.data.vertices.foreach_set("co", v.astype(f32).ravel()); lo.data.update(); lo.data.materials.clear(); out = []
    for i, (kind, *_x) in enumerate(ALL):                                # apart again, one mesh for each kind
        import bmesh
        o = lo.copy(); o.data = lo.data.copy(); bpy.context.scene.collection.objects.link(o); b = bmesh.new(); b.from_mesh(o.data); bmesh.ops.delete(b, geom=[x for x, p in zip(b.verts, part) if p != i], context="VERTS"); b.to_mesh(o.data); b.free(); o.name = kind; o.data.name = kind; out.append(o)
    only(out, out[0]); bpy.ops.export_scene.gltf(filepath=f"{OUT}/loose.glb", use_selection=True, export_format="GLB", export_animations=False, export_materials="NONE", export_yup=True); say("DONE")


loose()
look_paint.run_outside("loose")
import subprocess                   # noqa: E402    small things: half the size is enough, and no other maps
subprocess.run(["python", "-c", "import os, sys; from PIL import Image; d = sys.argv[1]; Image.open(d + '_col.png').convert('RGB').resize((512, 512), Image.LANCZOS).save(d + '_col.png'); [os.remove(d + x) for x in ('_nrm.png', '_orm.png')]", OUT + "/loose"], check=True, env={k: v for k, v in os.environ.items() if not k.startswith("PYTHON")})
