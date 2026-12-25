"""Turns a sculpted showpiece (tools/sculpt) into a game model: assets/look/<name>.glb + _col, _orm, _nrm.png

    blender -b -P tools/convert.py -- footman raider keep pine rock        [Q=1.35 voxel size, QUICK=1 rough bake]

Each model is one entry in MODELS: a function that builds the sculpture in its bind pose and says which
objects belong to the body, the weapon and the shield. Everything after that is automatic:
fuse to one skin -> reduce -> unwrap -> bake in Cycles (then look_paint.py paints) -> weights -> clips -> .glb
_orm.png: r occlusion, g roughness, b metal. Alpha of _col.png: glow.
"""
import math
import os
import sys
import time

T0 = time.time()
ROOT = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [ROOT, ROOT + "/sculpt"]
from studio_min import reset            # noqa: E402
reset()
import bpy                              # noqa: E402
import numpy as np                      # noqa: E402
from mathutils import Matrix            # noqa: E402
from mathutils.kdtree import KDTree     # noqa: E402
from air import *                       # noqa: E402,F403   sk, mats, orc, gear, hmats, hum, hall, heavy, units, builds
from heroes import wizard, archmage, marshal, ranger  # noqa: E402
from gear import cleaver_wpn, door, orc as _  # noqa: E402,F401
import hum, orc as orc_mod              # noqa: E402,E401
import json                             # noqa: E402
import look_anim                        # noqa: E402
import look_rig                         # noqa: E402
import look_paint                       # noqa: E402

OUT = os.path.abspath(ROOT + "/../assets/look")
os.makedirs(OUT, exist_ok=True)
QUICK = bool(os.environ.get("QUICK"))
say = lambda *a: print("LOOK", round(time.time() - T0), *a, flush=True)


# ------------------------------------------------------------------ hair
def cpos(o):
    n = len(o.data.curves); P = np.zeros(len(o.data.points) * 3, f32); o.data.position_data.foreach_get("vector", P); return P.reshape(n, -1, 3)


def strands_mesh(o, thick=1.6, sides=4):
    """hair curves -> thin tubes, because only meshes can be baked from"""
    P = cpos(o); n, m, _ = P.shape; rad = np.zeros(n * m, f32); o.data.attributes["radius"].data.foreach_get("value", rad); rnd = np.zeros(n, f32); o.data.attributes["rnd"].data.foreach_get("value", rnd)
    T = np.gradient(P, axis=1); T /= np.maximum(np.linalg.norm(T, axis=2, keepdims=True), 1e-9); u = np.cross(T, V(.21, .13, 1.)); u /= np.maximum(np.linalg.norm(u, axis=2, keepdims=True), 1e-9); w = np.cross(T, u)
    a = np.arange(sides) / sides * 6.2832; r = rad.reshape(n, m, 1, 1) * thick
    X = P[:, :, None] + r * (np.cos(a)[None, None, :, None] * u[:, :, None] + np.sin(a)[None, None, :, None] * w[:, :, None])
    i, j, k = np.meshgrid(np.arange(n), np.arange(m - 1), np.arange(sides), indexing="ij"); i, j, k = i.ravel(), j.ravel(), k.ravel(); ix = lambda j, k: (i * m + j) * sides + k % sides
    return mkmesh(o.name + "_m", X.reshape(-1, 3), np.stack([ix(j, k), ix(j, k + 1), ix(j + 1, k + 1), ix(j + 1, k)], 1), o.data.materials[0],
                  {"ht": np.tile(np.repeat(np.linspace(0, 1, m), sides), n), "rnd": np.repeat(rnd, m * sides)})


def locks(o, n, r, seed=0, tip=.12, grow=1.):
    """n chunky locks that follow the hair: the solid shape of a mane, beard or fur"""
    P = cpos(o); rg = np.random.default_rng(seed); m = P.shape[1]; F = np.concatenate([P[:, 0], P[:, m * 2 // 3]], 1); pick = [int(rg.integers(len(P)))]; d = np.full(len(P), 1e9)
    for _ in range(n - 1): d = np.minimum(d, np.linalg.norm(F - F[pick[-1]], axis=1)); pick.append(int(d.argmax()))
    b = S(.011); mid = []; tt = []; who = []
    for i in pick:
        near = np.linalg.norm(F - F[i], axis=1).argsort()[:12]; Q = P[near].mean(0); Q = Q[0] + (Q - Q[0]) * grow; q = r * rg.uniform(.85, 1.2)
        b.tube(Q, [q * .8, q, q * .85, q * .5, q * tip], 9, k=.012); L = spl(Q, 9); mid.append(L); tt.append(np.linspace(0, 1, 9)); who.append(np.full(9, rg.random()))
    b.disp(lambda p: ridge(p, (22, 22, 7), 2, 4) * .008, "lk"); m = b.mesh(o.name + "_locks", o.data.materials[0])
    mid, tt, who = map(np.concatenate, (mid, tt, who)); T = KDTree(len(mid)); [T.insert(p, i) for i, p in enumerate(mid)]; T.balance(); at = np.array([T.find(p)[1] for p in grab(m.data)])
    for nm, x in (("ht", .3 + .7 * tt[at]), ("rnd", who[at])): m.data.attributes.new(nm, "FLOAT", "POINT").data.foreach_set("value", x.astype(f32))
    return m


# ------------------------------------------------------------------ models
def scaled(obs, c, s): return group(obs, V(c) * (1 - s), None, s)


def footman():
    orc_mod.HANDS = hum.HANDS = 1.3
    hL, hR, ax = V(.74, -.40, .94), V(-.76, -.32, .96), nrm(V(-.05, -.5, .86))
    J = dict(hd=(0, -.17, 1.55), hr=eul(4), elL=(.72, .0, 1.0), haL=hL, elR=(-.74, .07, 1.0), haR=hR, ftL=(.29, .0, .09), ftR=(-.29, .0, .09), toL=(.3, -1, 0), toR=(-.3, -1, 0))
    o, d = hum.soldier_("ft", J, "roar", {"L": ("grip", (0, 0, 1), (0, 1, 0), .035), "R": ("grip", ax, (-.6, .5, 0), .036)}, "ginger", "walrus", hs=1.36, look=(0, -1, -.05), visor=True, eyec="#3f86c8", seed=1, nose=1.2)
    Rs = rot("z", 0) @ np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
    sh = scaled(shield("fts", hL + Rs @ V(-.06, -.04, .15), Rs, False, 0), hL, 1.1); sw = scaled(sword("ftw", hR, ax, (0, -1, 0), 1.05, 1.8), hR, 1.18)
    for x in o:                                                          # hair a shade brighter than in the close-up
        if x.name == "ft_plume": x.data.materials[0] = fur("#1a3fa0", "#5aa0ff", "#2f6cf0")
        if x.name == "ft_fh": x.data.materials[0] = fur("#a04a18", "#f08a3c", "#c8641e")
    hair_ = {"ft_fh": (44, .032, 1.1), "ft_plume": (26, .05, 1.2)}
    rules = [("_paul", "arm"), ("_helm", "head"), ("_plume", "head"), ("_fh", "head"), ("_eye", "head"), ("_skin", "head"), ("_teeth", "head"), ("_tab", "skirt"), ("_belt", "pelvis"), ("_bk", "pelvis"), ("_mail", "trunk"), ("", "any")]
    return dict(body=o, weapon=sw, shield=sh, hair=hair_, rules=rules, j=d["j"], F=d["F"], tris=(6200, 700, 700), skip=("_teeth",), stance=dict(pel=(0, 0, -.05), cr=(2, 0, 14), hr=(-36, 0, -12), hL=(-.12, -.08, .02), hLr=(-18, 0, -6), fL=(.03, -.12, 0), fR=(-.04, .14, 0)))


GREEN = lambda: skin("#5f9238", "#8f8a3a", "#365a24", "#f2e8cc", "#a85a34")


def raider():
    orc_mod.HANDS = 1.3; orc_mod.FLAP = "#c4260f"
    hL, hR, ax = V(.84, -.50, 1.04), V(-.90, -.40, 1.1), nrm(V(-.08, -.45, .88))
    J = dict(pel=(0, .08, .72), che=(0, -.08, 1.18), hd=(0, -.44, 1.52), hr=eul(-2), shL=(.5, -.04, 1.38), shR=(-.5, -.04, 1.38), elL=(.86, -.05, 1.1), haL=hL, elR=(-.9, .04, 1.14), haR=hR, knL=(.32, -.1, .4), knR=(-.32, -.1, .4), ftL=(.37, .02, .08), ftR=(-.37, .02, .08), toL=(.3, -1, 0), toR=(-.3, -1, 0))
    o, d = orc_mod.orc("cleav", J, "grin", "L", GREEN(), 1.36, "band", hands={"R": ("grip", ax, (-.6, .5, 0), .045), "L": ("grip", (0, 0, 1), (0, 1, 0), .035)}, look=(0, -1, -.04), fur_tip="#c89a62", maneL=.9)
    cv = scaled(cleaver_wpn("clv", hR, ax, (0, -1, .1)), hR, 1.14); dr = door("door", hL + V(.02, -.18, -.12), rot("z", 0))
    cv[0].data.materials[0] = iron("#a9b0b4", .42, 13.); dr[0].data.materials[0] = wood(2, "#c8351c", "#6a140a", "#f4e6c0")
    # manes are the orc's colour at a distance: hot orange-red
    for x in o:
        if x.name.endswith(("_mantle", "_kiltf")): x.data.materials[0] = fur("#4a2e18", "#d2a468", "#96683c")
        if x.name.endswith("_mane") or x.name.endswith("_braids"): x.data.materials[0] = fur("#7a1c0a", "#f0661e", "#c83c12")
    hair_ = {"cleav_mantle": (40, .06, 1.), "cleav_kiltf": (34, .055, 1.1), "cleav_mane": (24, .062, 1.1), "cleav_braids": (0, 0, 0)}
    br = next(x for x in o if x.name == "cleav_braids"); P = cpos(br).reshape(3, 240, 40, 3).mean(1); b = S(.011)
    for q in P: b.tube(q, [.046, .062, .06, .06, .035], 20, k=0)
    b.disp(lambda p: ridge(p, 20, 2, 2) * .008, "br"); o.append(b.mesh("cleav_braidlow", br.data.materials[0]))
    rules = [("_mane", "head"), ("_braid", "head"), ("_teeth", "head"), ("_cap", "head"), ("_eye", "head"), ("_mantle", "trunk"), ("_kilt", "skirt"), ("_fl", "skirt"), ("_belt", "pelvis"), ("_buckle", "pelvis"), ("", "any")]
    return dict(body=o, weapon=cv, shield=dr, hair=hair_, rules=rules, j=d["j"], F=d["F"], tris=(6600, 500, 700), skip=("_riv", "_ropes", "_rings", "_brings", "_nails"), stance=dict(pel=(0, 0, -.09), cr=(4, 0, 12), hr=(-22, 0, -10), hL=(.0, -.06, -.02), hLr=(-30, 0, 6), hR=(-.08, .06, -.1), hRr=(-26, 0, 24), fL=(.05, -.16, 0), fR=(-.06, .18, 0)))


def keep():
    o, _ = hall((0, 0, 0), 0., 1., False, False, 2.)
    thin = [x for x in o if x.name.startswith(("hall_pen", "hall_ban"))]
    return dict(body=[x for x in o if x not in thin], cards=thin, tris=(33000,), size=2048, voxel=.03, far=9000, reach=(.1, .3), skip=())


# ---- the human side: the sculptor's functions tag every object with obj["part"]
SIZE = dict(footman=.74, raider=.76, villager=.74, crossbow=.7, friar=.78, wizard=.78, archmage=.92, marshal=.92, ranger=.86, wagon=.5, owl=.56)


def by_part(o):
    g = {}
    for x in flat(o): g.setdefault(x["part"], []).append(x)
    return g


def folk(name):
    """villager, crossbowman, friar: the shared skeleton, bound in the sculptor's rest pose"""
    hum.HANDS = 1.25; make = dict(villager=villager, crossbow=crossbow, friar=friar, wizard=wizard, archmage=archmage, marshal=marshal, ranger=ranger)[name]; gear_ = ("weapon", "string", "bolt", "load", "mug"); hide_ = {}
    o, i = make((0, 0, 0), 0., "rest", 1., **(dict(tool="pick", load="gold") if name == "villager" else {})); g = by_part(o); body = [x for k in g for x in g[k] if k not in gear_]
    if name == "villager":
        extra = [("pick", "handR", g["weapon"], 450), ("gold", "chest", g["load"], 900)]
        for tool, load, k, bone, bn, n in (("axe", None, "weapon", "axe", "handR", 450), ("pick", "wood", "load", "wood", "chest", 900)): extra.append((bone, bn, by_part(villager((0, 0, 0), 0., "rest", 1., tool, load)[0])[k], n))
        J = dict(pel=(0, .04, .63), che=(0, 0, 1.), hd=(0, -.13, 1.4)); hs, mx, stance = 1.36, 6000, dict(pel=(0, 0, -.04), cr=(4, 0, 8), hr=(-16, 0, -8), hR=(.1, -.12, .1), hRr=(-14, 0, 0), fL=(.02, -.08, 0), fR=(-.02, .1, 0)); hide_ = {k: [k] for k in ("pick", "axe", "gold", "wood")}
    elif name in ("crossbow", "ranger"):
        extra = [("bow", "handR", [x for k in gear_ for x in g.get(k, [])], 1100)]
        J = dict(pel=(0, .05, .95), che=(0, .03, 1.4), hd=(0, -.13, 1.86)); hs, mx, stance = 1.2, 6200, dict(pel=(0, 0, -.05), cr=(5, 0, 6), hr=(-27, 0, -6), fL=(.03, -.12, 0), fR=(-.03, .12, 0))
    elif name in ("wizard", "archmage"):
        extra = [("staff", "handR", g["weapon"], 1000)]
        J = dict(pel=(0, .04, .62), che=(0, .02, 1.08), hd=(0, -.15, 1.55)); hs, mx, stance = 1.26, 6600, dict(cr=(3, 0, 6), hr=(-22, 0, -6))
    elif name == "marshal":
        extra = [("hammer", "handR", g["weapon"], 900), ("mug", "handL", g["mug"], 500)]
        J = dict(pel=(0, .04, .74), che=(0, 0, 1.19), hd=(0, -.12, 1.68)); hs, mx, stance = 1.24, 8200, dict(pel=(0, 0, -.05), cr=(2, 0, 10), hr=(-22, 0, -8), hR=(-.04, -.04, .08), fL=(.03, -.12, 0), fR=(-.04, .14, 0))
    else:
        extra = [("staff", "handR", g["weapon"], 800)]
        J = dict(pel=(0, .05, .5), che=(0, 0, .95), hd=(0, -.2, 1.42)); hs, mx, stance = 1.34, 5600, dict(cr=(3, 0, 6), hr=(-14, 0, -6))
    v = i["pivot"]; j = {k: V(x) for k, x in J.items()}
    for k in "LR":
        q = k.lower(); j.update({a + k: V(v[b + q]) for a, b in (("sh", "arm_"), ("el", "elbow_"), ("ha", "hand_"), ("hp", "leg_"), ("kn", "knee_"))}); j["to" + k] = V(0, -1, 0); f = j["kn" + k]; j["ft" + k] = V(f[0] * 1.08, -.1 if name == "friar" else .0, .09)
    return dict(body=body, parts=extra, tris=(mx,), j=j, F=Fr(J["hd"], eul(0), hs), stance=stance, bypart=True, skip=("_teeth", "_nails", "_nail", "_hfr"), info=dict(hide=hide_))


def machine(name):
    o, i = dict(wagon=wagon, owl=owl)[name]((0, 0, 0), 0., "rest", 1.); g = by_part(o); P = {k: V(x) for k, x in {**i, **i.get("pivot", {})}.items() if k != "pivot"}
    for k in [k for k in g if k.startswith("rocket")]: g["body"] += g.pop(k)
    if name == "owl": n = dict(body=3400, head=1500, rider=1500, rider_head=1300, wing_l=750, wing_r=750, wingtip_l=700, wingtip_r=700, tail=350, cape=250)
    else: n = dict(body=6500, crew=2200, arm=700, wheel_fl=480, wheel_fr=480, wheel_bl=560, wheel_br=560, flag=160)
    clips, info = getattr(look_rig, name)(P); info["points"] = {k: P[k] for k in ("smoke", "muzzle", "ember", "cup") if k in P}
    return dict(body=g.pop("body"), parts=[(k, None, x, n.get(k, 260)) for k, x in g.items()], tris=(n["body"],), voxel=.022, far=3000, reach=(.09, .24), clips=clips, info=info, skip=("_claw", "_spk", "_fuse"))


def pine():
    b = S(.035); rg = np.random.default_rng(1); b.cone((0, 0, -.2), (0, 0, 1.), .19, .14, k=.02); b.mtube("dirt", [(0, 0, -.3), (0, 0, .75)], .25, .05)
    for t in range(5):
        z = .75 + t * .62; R = 1.2 - .2 * t; b.cone((0, 0, z), (0, 0, z + .95), R * .62, .06, k=.03)
        for q in range(11): a = q / 11 * 6.283 + t * .5 + rg.normal() * .1; u = V(math.cos(a), math.sin(a), 0); b.tube([V(0, 0, z + .45) + u * R * .35, V(0, 0, z + .1) + u * R * .75, V(0, 0, z - .14 + rg.normal() * .05) + u * R * rg.uniform(.95, 1.15)], [.2, .17, .04], 7, k=.05)
    b.disp(lambda p: ridge(p, (4, 4, 7), 3, 1) * .07, "pn1"); n = NT("pine"); g = n.noise(5, 6, .7); col = n.mix(n.mr(g, .35, .65), h("#1f4a24"), h("#6fa340")); col = n.mix(n.mr(n.attr("cav"), .4, .95, .9, 0), col, h("#0d2016")); col = n.mix(n.mr(n.attr("dirt"), .3, .7), col, h("#5a3a20"))
    return dict(body=[b.mesh("pine", n.bsdf(col, .8, n.bump(n.noise(16, 5, .7), .9, .05)), (.06, .25))], tris=(2600,), size=1024, voxel=.04, far=900, reach=(.08, .25), skip=())


def rock_():
    rg = np.random.default_rng(12); b = S(.02)
    for k in range(5): b.box(rg.normal(size=3) * (.45, .3, .16) + (0, 0, .2), rg.uniform(.25, .5, 3), eul(*rg.uniform(0, 90, 3)), rd=.05, k=.06)
    b.disp(lambda p: fbm(p, 1.8, 4, 2) * .1 + ridge(p, (3, 3, 7), 4, 2) * .03, "rk"); return dict(body=[b.mesh("rock", rock("#8d8f96", "#55575f", .6), (.05, .2))], tris=(900,), size=512, voxel=.03, far=300, reach=(.06, .2), skip=())


MODELS = dict(footman=footman, raider=raider, keep=keep, pine=pine, rock=rock_)
MODELS.update({n: (lambda n=n: folk(n)) for n in ("villager", "crossbow", "friar", "wizard", "archmage", "marshal", "ranger")})
MODELS.update({n: (lambda n=n: machine(n)) for n in ("wagon", "owl")})
LOCKS = {"_top_fh": (26, .04, 1.0), "_collar_fh": (54, .045, 1.05), "_fh": (30, .032, 1.1), "_plume": (24, .05, 1.2)}      # hair -> solid shape: how many locks, how thick, how long


# ------------------------------------------------------------------ low mesh
def evaluated(o):
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg); me.transform(o.matrix_world); return me


def grab(me): v = np.zeros(len(me.vertices) * 3, f32); me.vertices.foreach_get("co", v); return v.reshape(-1, 3)


def link(me, name): o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o


def only(obs, act):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs: o.hide_set(False); o.select_set(True)
    bpy.context.view_layer.objects.active = act


def join(obs, name): only(obs, obs[0]); bpy.ops.object.join(); o = bpy.context.view_layer.objects.active; o.name = name; return o


def tri_count(me): me.calc_loop_triangles(); return len(me.loop_triangles)


def reduce(o, n):
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1., n / max(1, tri_count(o.data))); m.use_collapse_triangulate = True; me = evaluated(o); o2 = link(me, o.name + "_r"); bpy.data.objects.remove(o); return o2


def fuse(obs, n, vox, name):
    """many overlapping parts -> one closed skin of about n triangles"""
    parts = []
    for o in obs:
        for m in o.modifiers:
            if m.type == "SOLIDIFY": keep_ = m.thickness; m.thickness = max(keep_, vox * 3.2)
        parts.append(link(evaluated(o), "p"))
        for m in o.modifiers:
            if m.type == "SOLIDIFY": m.thickness = keep_
    j = join(parts, name); j.data.materials.clear(); m = j.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = vox; m.use_smooth_shade = True
    o = link(evaluated(j), name); bpy.data.objects.remove(j)
    # drop crumbs and closed rooms nobody sees
    return reduce(o, n)


def drop_small(o, share=.004):
    import bmesh
    bm = bmesh.new(); bm.from_mesh(o.data); bm.verts.ensure_lookup_table(); seen = set(); kill = []
    for v in bm.verts:
        if v.index in seen: continue
        st = [v]; seen.add(v.index); isl = []
        while st:
            x = st.pop(); isl.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen: seen.add(y.index); st.append(y)
        fs = {f for x in isl for f in x.link_faces}; vol = sum(f.verts[0].co.dot(f.normal) * f.calc_area() for f in fs) / 3
        if len(isl) < share * len(bm.verts) or vol < 0: kill += isl
    bmesh.ops.delete(bm, geom=kill, context="VERTS"); bm.to_mesh(o.data); bm.free()


def merged(obs):
    """one object instead of a hundred: Blender looks for hits object by object, so this bakes many times faster"""
    M = [np.array(o.matrix_world) for o in obs]; same = [o for o, m in zip(obs, M) if np.allclose(m, M[0], atol=1e-5)]; rest = [o for o in obs if o not in same]
    if len(same) < 2: return obs
    dg = bpy.context.evaluated_depsgraph_get(); new = []
    for o in same: n = link(bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg), "m"); n.matrix_world = o.matrix_world; new.append(n)
    return [join(new, "merged")] + rest


# ------------------------------------------------------------------ baking
class Passes:
    """swaps what every material puts out: its colour, its surface values, plain clay, or itself"""
    def __init__(s, mats):
        s.m = []
        for m in mats:
            t = m.node_tree; out = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL"); src = out.inputs[0].links[0].from_socket; b = src.node; s.m.append((t, out, src, b))

    def on(s, kind):
        for t, out, src, b in s.m:
            if kind == "real": t.links.new(src, out.inputs[0]); continue
            if kind == "clay":
                n = t.nodes.new("ShaderNodeBsdfDiffuse"); n.inputs[0].default_value = (.8, .8, .8, 1); t.links.new(n.outputs[0], out.inputs[0]); continue
            e = t.nodes.new("ShaderNodeEmission"); t.links.new(e.outputs[0], out.inputs[0]); g = lambda *k: next((b.inputs[x] for x in k if x in b.inputs), None)
            def feed(sock, to, dflt):
                if sock is None: to.default_value = dflt
                elif sock.links: t.links.new(sock.links[0].from_socket, to)
                else: to.default_value = sock.default_value
            es = g("Emission Strength"); lamp = b.type == "BSDF_PRINCIPLED" and (es.links or es.default_value > .3)
            if kind == "col": feed(g("Emission Color") if lamp else g("Base Color", "Color"), e.inputs[0], (1, 1, 1, 1))
            else:                                                        # red: how much it glows
                c = t.nodes.new("ShaderNodeCombineColor"); hair_ = b.type != "BSDF_PRINCIPLED"; c.inputs[0].default_value = 0
                if lamp: feed(es, c.inputs[0], 0.)
                elif b.type == "EMISSION": c.inputs[0].default_value = 1
                feed(None if hair_ else g("Roughness"), c.inputs[1], .62); feed(None if hair_ else g("Metallic"), c.inputs[2], 0.); t.links.new(c.outputs[0], e.inputs[0])


def bake(high, low, size, reach):
    sc = bpy.context.scene; sc.cycles.use_denoising = False; sc.cycles.device = "GPU" if os.environ.get("GPU") else "CPU"; R = {}; big = size * (1 if QUICK or size > 1024 else 2)
    mats_ = {m for o in high for m in o.data.materials if m}; P = Passes(mats_); m = bpy.data.materials.new("lowm"); m.use_nodes = True; low.data.materials.clear(); low.data.materials.append(m)
    w = sc.world.node_tree; bg = w.nodes["Background"]; tc = w.nodes.new("ShaderNodeTexCoord"); sx = w.nodes.new("ShaderNodeSeparateXYZ"); mr = w.nodes.new("ShaderNodeMapRange"); w.links.new(tc.outputs["Generated"], sx.inputs[0]); w.links.new(sx.outputs[2], mr.inputs[0])
    for i, x in enumerate((-1, 1, .12, 1.5)): mr.inputs[i + 1].default_value = x     # light from above, a little from below
    w.links.new(mr.outputs[0], bg.inputs[1]); bg.inputs[0].default_value = (1, 1, 1, 1)
    for kind, typ, spp in (("col", "EMIT", 6), ("orm", "EMIT", 4), ("real", "NORMAL", 6), ("clay", "COMBINED", 24 if QUICK else 96)):
        P.on(kind); im = bpy.data.images.new("b_" + kind, big, big, alpha=True, float_buffer=True, is_data=True); im.generated_color = (0, 0, 0, 0); n = m.node_tree.nodes.new("ShaderNodeTexImage"); n.image = im; m.node_tree.nodes.active = n; sc.cycles.samples = spp
        only(high + [low], low); bpy.ops.object.bake(type=typ, use_selected_to_active=True, cage_extrusion=reach[0], max_ray_distance=reach[1], margin=12, margin_type="EXTEND", use_clear=True, normal_space="TANGENT")
        a = np.zeros(big * big * 4, f32); im.pixels.foreach_get(a); a = a.reshape(big, big, 4)
        if big != size: a = a.reshape(size, 2, size, 2, 4).mean((1, 3))
        R[kind] = a[..., :3]; bpy.data.images.remove(im); say("baked", kind)
    P.on("real"); return R


# ------------------------------------------------------------------ skin and clips
def weights(low, d, bodies, part, groups):
    j, F = d["j"], d["F"]; B = look_anim.BONES; X = grab(low.data); n = len(X); c = lambda s, k: j[s + k]
    seg = dict(pelvis=(j["pel"], j["pel"] + V(0, 0, .01), .3), chest=(j["che"] - V(0, 0, .02), j["che"] + V(0, 0, .16), .36), head=(F(0, 0, -.05), F(0, .03, .15), .3 * F.s))
    for k in "LR":
        seg["arm" + k] = (c("sh", k), c("el", k), .15); seg["fore" + k] = (c("el", k), c("ha", k) + (c("el", k) - c("ha", k)) * .35, .14); seg["hand" + k] = (c("ha", k), c("ha", k) + V(0, -.02, 0), .15)
        seg["thigh" + k] = (c("hp", k), c("kn", k), .17); seg["shin" + k] = (c("kn", k), c("ft", k) + V(0, 0, .1), .13); seg["foot" + k] = (c("ft", k), c("ft", k) + nrm(c("to", k)) * .2, .12)
    D = np.zeros((n, len(B)))
    for i, b in enumerate(B):
        a, e, r = seg[b]; ab = e - a; t = np.clip(((X - a) @ ab) / max(ab @ ab, 1e-9), 0, 1); D[:, i] = np.linalg.norm(X - a - t[:, None] * ab, axis=1) - r
    W = np.exp(-(D - D.min(1, keepdims=True)) / .035); Id = {b: i for i, b in enumerate(B)}
    def among(mask, bones, soft=.06):
        q = np.full((n, len(B)), 1e9); ii = [Id[b] for b in bones]; q[:, ii] = D[:, ii]; w = np.exp(-(q - q.min(1, keepdims=True)) / soft); W[mask] = w[mask]
    kd = []; lab = []                                                    # which sculpted part is each vertex on?
    for o in bodies:
        v = grab(evaluated(o) if o.modifiers else o.data); M = np.array(o.matrix_world); v = v @ M[:3, :3].T + M[:3, 3] if not o.modifiers else v; v = v[:: max(1, len(v) // 6000)]; kd.append(v); lab += [o.get("part", "body") if d.get("bypart") else next(r for k, r in d["rules"] if k in o.name)] * len(v)
    kd = np.concatenate(kd); T = KDTree(len(kd)); [T.insert(p, i) for i, p in enumerate(kd)]; T.balance(); lab = np.array(lab)[[T.find(p)[1] for p in X]]
    among(lab == "head", ["head"]); among(lab == "pelvis", ["pelvis"]); among(lab == "trunk", ["pelvis", "chest"], .12); among(lab == "skirt", ["pelvis", "thighL", "thighR"], .16)
    if d.get("bypart"):
        among(lab == "body", ["pelvis", "chest", "thighL", "thighR"], .13); among(lab == "cape", ["pelvis", "chest"], .2)
        for k in "LR": among(lab == "arm_" + k.lower(), ["chest", "arm" + k, "fore" + k, "hand" + k], .035); among(lab == "leg_" + k.lower(), ["pelvis", "thigh" + k, "shin" + k, "foot" + k], .04)
    side = np.where(X[:, 0] > 0, Id["armL"], Id["armR"]); q = lab == "arm"; W[q] = 0; W[q, side[q]] = .6; W[q, Id["chest"]] = .4
    for p, b in enumerate(groups):
        if b: W[part == p] = 0; W[part == p, Id[b]] = 1
    o = np.argsort(-W, 1); W[np.arange(n)[:, None], o[:, 4:]] = 0; W /= W.sum(1, keepdims=True); return W


def rig(lows, d, name, B, own):
    """own: extra bones that follow another one -> that one"""
    if "j" in d:
        j = d["j"]; at = dict(pelvis=j["pel"], chest=j["che"], head=j["hd"]); at.update({a + k: j[b + k] for k in "LR" for a, b in (("arm", "sh"), ("fore", "el"), ("hand", "ha"), ("thigh", "hp"), ("shin", "kn"), ("foot", "ft"))}); at.update({b: at[p] for b, p in own.items()})
        clips = {k: (l, np.concatenate([M, M[:, [look_anim.BONES.index(p) for p in own.values()]]], 1) if own else M) for k, (l, M) in look_anim.bake(name, d["j"], d["stance"]).items()}
    else: at = {b: V(0, 0, 0) for b in B}; clips = look_rig.bake(d["clips"], B)
    Z = np.diag([-1., -1, 1, 1]); arm = bpy.data.armatures.new(name); ao_ = bpy.data.objects.new(name, arm); bpy.context.scene.collection.objects.link(ao_); only([ao_], ao_); bpy.ops.object.mode_set(mode="EDIT")
    for b in B: e = arm.edit_bones.new(b); p = V(at[b]) * (-1, -1, 1); e.head = p; e.tail = p + V(0, 0, .12)
    bpy.ops.object.mode_set(mode="OBJECT"); rest = {b: np.array(arm.bones[b].matrix_local) for b in B}
    for o in lows: o.parent = ao_; o.modifiers.new("a", "ARMATURE").object = ao_
    ao_.animation_data_create()
    for clip, (loop, M) in clips.items():
        act = bpy.data.actions.new(clip); ao_.animation_data.action = act
        for i, b in enumerate(B):
            pb = ao_.pose.bones[b]; pb.rotation_mode = "QUATERNION"; last = None
            for f in range(len(M)):
                X = Matrix((np.linalg.inv(rest[b]) @ Z @ M[f, i] @ Z @ rest[b]).tolist()); q = X.to_quaternion()
                if last is not None and q.dot(last) < 0: q.negate()
                last = q; pb.location = X.to_translation(); pb.rotation_quaternion = q; pb.keyframe_insert("location", frame=f); pb.keyframe_insert("rotation_quaternion", frame=f)
                if "j" not in d: pb.scale = X.to_scale(); pb.keyframe_insert("scale", frame=f)
        t = ao_.animation_data.nla_tracks.new(); t.name = clip; t.strips.new(clip, 0, act); ao_.animation_data.action = None
    return ao_


# ------------------------------------------------------------------ the line
def convert(name):
    t0 = time.time(); reset(); mats_mod = sys.modules["mats"]; mats_mod._c.clear(); d = MODELS[name](); say(name, "sculpted"); size = d.get("size", 1024); vox = d.get("voxel", .014); tris = d["tris"]
    parts = [(b, b, d[k], tris[i + 1]) for i, (k, b) in enumerate((("weapon", "handR"), ("shield", "handL"))) if k in d] + list(d.get("parts", []))      # bone, the bone it follows, objects, triangles
    own = {b: p for b, p, _, _ in parts if p and b != p}; tris = [tris[0]] + [p[3] for p in parts]; joint = [None if "j" in d else "body"] + [p[0] for p in parts]; bones = look_anim.BONES + list(own) if "j" in d else joint
    groups = [d["body"]] + [p[2] for p in parts]; high = []; lows = []; body_src = []
    for gi, g in enumerate(groups):
        src = []; hi = []
        for o in g:
            if o.type == "CURVES":
                n, r, grow = d.get("hair", {}).get(o.name) or next((x for k, x in LOCKS.items() if o.name.split(".")[0].endswith(k)), (0, 0, 0)); hi.append(strands_mesh(o)); o.hide_render = True
                if n: l = locks(o, n, r, grow=grow); l["part"] = o.get("part", "body"); hi.append(l); src.append(l)
            else:
                if o.name.endswith("_braidlow"): src.append(o); continue
                hi.append(o)
                if not o.name.split(".")[0].endswith(d["skip"] or ("//",)): src.append(o)
        bpy.context.view_layer.update(); lo = fuse(src, tris[gi], vox if gi == 0 else (.01 if "j" in d else vox * .7), name + str(gi)); drop_small(lo); lows.append(lo); high.append(hi)
        if gi == 0: body_src = src
    if "cards" in d:                                                     # cloth too thin to fuse
        for o in d["cards"]:
            sm = next(m for m in o.modifiers if m.type == "SOLIDIFY"); ss = next(m for m in o.modifiers if m.type == "SUBSURF"); a = ss.levels; ss.levels = ss.render_levels = 0; c = link(evaluated(o), "card"); ss.levels = ss.render_levels = a; lows.append(reduce(c, 260)); high.append([o])
    say("low", [tri_count(o.data) for o in lows]); off = [V(d.get("spread", 9.) * i, 0, 0) for i in range(len(lows))]; part = np.concatenate([np.full(len(o.data.vertices), i) for i, o in enumerate(lows)])
    for i, (lo, hi) in enumerate(zip(lows, high)):                       # pulled apart, so that no part is baked onto another
        for o in [lo] + hi: o.matrix_world = Matrix.Translation(off[i].tolist()) @ o.matrix_world
    bpy.context.view_layer.update(); lo = join(lows, name); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); lo.data.polygons.foreach_set("use_smooth", np.ones(len(lo.data.polygons), bool))
    for a in list(lo.data.uv_layers): lo.data.uv_layers.remove(a)
    only([lo], lo); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(78), island_margin=.0, area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.003, rotate=True); bpy.ops.object.mode_set(mode="OBJECT")
    lo2 = lo; high = [merged(g) for g in high]; hi = [o for g in high for o in g]
    for o in bpy.data.objects: o.hide_render = o not in hi and o is not lo2
    if not (os.environ.get("REUSE") and os.path.exists(f"{ROOT}/sculpt/bake/{name}.npz")):      # REUSE=1: only the clips or the weights changed
        R = bake(hi, lo2, size, d.get("reach", (.05, .13))); R["normal"] = R.pop("real"); os.makedirs(ROOT + "/sculpt/bake", exist_ok=True); np.savez(f"{ROOT}/sculpt/bake/{name}.npz", **{k: x.astype(np.float16) for k, x in R.items()})
    v = grab(lo.data) - np.array([off[p] for p in part]); lo.data.vertices.foreach_set("co", v.astype(f32).ravel())
    for i, (g, _) in enumerate(zip(high, off)):
        for o in g: o.matrix_world = Matrix.Translation((-off[i]).tolist()) @ o.matrix_world
    bpy.context.view_layer.update()
    rigged = "j" in d or "clips" in d
    if rigged:
        if "j" in d: W = weights(lo, d, body_src, part, [own.get(b, b) for b in joint])
        for i, b in enumerate(bones):
            vg = lo.vertex_groups.new(name=b)
            if "j" not in d or b in own: vg.add([int(k) for k in np.nonzero(part == joint.index(b))[0]], 1., "REPLACE"); continue
            for k in np.nonzero(W[:, i] > .01)[0]:
                if joint[part[k]] not in own: vg.add([int(k)], float(W[k, i]), "REPLACE")
    v[:, :2] *= -1; lo.data.vertices.foreach_set("co", v.astype(f32).ravel()); lo.data.update(); lo.data.materials.clear(); lo.name = "near"
    far = lo.copy(); far.data = lo.data.copy(); bpy.context.scene.collection.objects.link(far); far.name = "far"; only([far], far); m = far.modifiers.new("d", "DECIMATE"); m.ratio = d.get("far", 1700) / tri_count(far.data); bpy.ops.object.modifier_apply(modifier="d")
    out = [lo, far]; say("near", tri_count(lo.data), "far", tri_count(far.data))
    if rigged: out.append(rig(out, d, name, bones, own))
    only(out, out[-1]); bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", use_selection=True, export_format="GLB", export_animations=rigged, export_animation_mode="NLA_TRACKS", export_materials="NONE", export_yup=True, export_optimize_animation_size=False, export_force_sampling=True)
    gd = lambda p: [round(float(x), 3) for x in (-p[0], p[2], p[1])]; info = dict(scale=SIZE.get(name, 1.), **(look_anim.info(name) if "j" in d else {})); info.update(d.get("info", {}))
    if "points" in info: info["points"] = {k: gd(p) for k, p in info["points"].items()}
    if "turn" in info: info["turn"] = dict(info["turn"], at=gd(info["turn"]["at"]))
    json.dump(info, open(f"{OUT}/{name}.json", "w"), indent="\t")
    say("DONE", name, "in", round(time.time() - t0), "s")


for name in sys.argv[sys.argv.index("--") + 1:]:
    convert(name)
    look_paint.run_outside(name)
