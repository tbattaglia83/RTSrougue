"""The human buildings, and what goes with them: assets/look/<name>.glb + textures + clip table.

    blender -b -P tools/town.py -- cottage smithy scaffold ...      [QUICK=1 rough bake, GPU=1 bake on the card]

Uses the machinery of convert.py. The sculptures are in tools/sculpt (builds.py, air.py, hall.py). Every moving
part becomes a skin of its own on one stiff bone; cloth and flames get a few bones along their length.
Clips: idle and work loop, attack plays once. Matrices are in the sculptor's space: forward -Y, up Z.
"""
import json
import os
import sys

_here = os.path.dirname(os.path.abspath(__file__))
_names = sys.argv[sys.argv.index("--") + 1:]
exec(compile(open(_here + "/convert.py", encoding="utf-8").read().split("\nfor name in sys.argv")[0], "convert.py", "exec"))     # everything but its last lines
import units, builds, air                # noqa: E402,E401
from air import *                        # noqa: E402,F403
from hall import clod as clod_           # noqa: E402

TAU = 2 * math.pi
sin, cos = math.sin, math.cos
# ropes and chains thinner than a finger vanish from the game's camera
for _m in (units, builds, air): _m.rope = lambda n, p, r, m: tubemesh(n, [np.array(q) for q in p], [max(r * 1.7, .035)] * len(p), m, 7)


def turn(ax, deg, at=(0, 0, 0), move=(0, 0, 0)):
    a = nrm(V(dict(x=(1, 0, 0), y=(0, 1, 0), z=(0, 0, 1))[ax] if isinstance(ax, str) else ax)); r = math.radians(deg); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    R = np.eye(3) + sin(r) * K + (1 - cos(r)) * K @ K; M = np.eye(4); M[:3, :3] = R; M[:3, 3] = V(at) - R @ V(at) + V(move); return M


def ease(t, *keys):
    for (a, x), (b, y) in zip(keys, keys[1:]):
        if t <= b: u = min(1, max(0, (t - a) / max(b - a, 1e-6))); return x + (y - x) * u * u * (3 - 2 * u)
    return keys[-1][1]


class Cloth:
    """n bones from the pole to the loose end; `wave` returns their matrices"""
    def __init__(s, name, a, b, n=3, amp=13., up=(0, 0, 1)): s.name = name; s.a = V(a); s.b = V(b); s.n = n; s.amp = amp; s.up = up
    def bones(s): return [s.name + str(i) for i in range(s.n)]
    def weights(s, X):
        d = s.b - s.a; t = np.clip((X - s.a) @ d / (d @ d), 0, 1) * s.n - .5; W = np.zeros((len(X), s.n))
        for i in range(s.n): W[:, i] = np.clip(1 - np.abs(np.clip(t, 0, s.n - 1) - i), 0, 1)
        return W
    def wave(s, t, k=1):
        out = {}; M = np.eye(4)
        for i in range(s.n): p = s.a + (s.b - s.a) * i / s.n; M = M @ turn(s.up, s.amp * (.35 + .5 * i) * sin(TAU * (k * t - .19 * i)), p); out[s.name + str(i)] = M
        return out


class Fire(Cloth):
    """a still foot and three tongues that lick upwards"""
    def __init__(s, c, r, h_): s.name = "flame"; s.n = 4; s.c = V(c); s.r = r; s.h = h_; s.a = s.c
    def weights(s, X):
        q = X - s.c; up = np.clip(q[:, 2] / s.h, 0, 1) ** 1.1; W = np.zeros((len(X), 4)); W[:, 0] = 1 - up; an = np.arctan2(q[:, 1], q[:, 0])
        for i in range(3): W[:, i + 1] = np.clip(cos_(an - i * TAU / 3) + .55, 0, None) ** 2
        W[:, 1:] *= (up / np.maximum(W[:, 1:].sum(1), 1e-6))[:, None]; return W
    def wave(s, t, k=1):
        o = {"flame0": np.eye(4)}
        for i in range(3): a = TAU * (k * t * 2 + i / 3.); b = TAU * (k * t * 3 + i * .41); o["flame%d" % (i + 1)] = turn((cos(i * 2.1), sin(i * 2.1), 0), 7 * sin(a), s.c, (.1 * s.r * sin(b), .1 * s.r * cos(a + 1), s.h * (.13 * sin(b) + .07 * sin(a * 2 + i))))
        return o


cos_ = np.cos


def box_of(obs):
    X = np.concatenate([grab(evaluated(o)) for o in obs if o.type == "MESH"]); return X.min(0), X.max(0)


def pick(o, *parts): return [x for x in o if x["part"] in parts]


def body_of(o, moving):
    """splits off thin cloth: returns body, cards"""
    b = [x for x in o if x["part"] not in moving]; c = [x for x in b if "_ban" in x.name]; return [x for x in b if x not in c], c


def make(o, moving, tris, far, scale, clips, skins=(), size=2048, voxel=.03, soft=None, points={}, turning=None, hits=None, hair_=None, hide=None, vox={}, lean=.22, tall={}):
    """moving: {part: (triangles, bone or Cloth)}"""
    body, cards = body_of(o, moving); used = {x["part"] for x in o}; g = [("base", body, tris, voxel)]
    for p, (n, b) in moving.items():
        if p in used: g.append((b, pick(o, p), n, vox.get(p, .022)))
    return dict(groups=g, cards=[("base", c) for c in cards], far=far, scale=scale, clips=clips, size=size, points=points, turn=turning, hit=hits, hair=hair_ or {}, hide=hide, lean=lean, tall=tall)


def flagcloth(o, info_top, L=1.1, ang=15.):
    d = V(cos(math.radians(ang)), sin(math.radians(ang)), 0); a = V(info_top); return Cloth("flag", a, a + d * L)


# ------------------------------------------------------------------ the nine
def keep_():
    o, i = hall((0, 0, 0), 0., 1., False, False, 2.); f = [x for x in o if x.name.startswith("hall_pen")][0]; bell = [x for x in o if x.name == "hall_bell"]; [x.__setitem__("part", "body") for x in o]; f["part"] = "flag"; [x.__setitem__("part", "bell") for x in bell]
    lo, hi = box_of([f]); C = Cloth("flag", (lo[0], hi[1], hi[2]), (hi[0], lo[1], hi[2])); bl, bh = box_of(bell); at = ((bl[0] + bh[0]) / 2, (bl[1] + bh[1]) / 2, bh[2])
    idle = lambda t: {**C.wave(t, 2), "bell": turn("y", 3 * sin(TAU * t), at)}
    work = lambda t: {**C.wave(t, 2), "bell": turn("y", 30 * sin(TAU * 2 * t), at)}
    return make(o, dict(bell=(900, "bell"), flag=(0, C)), 32000, 9000, .72, dict(idle=(3., idle), work=(3., work)), tall=dict(bell=at[2]), points=dict(smoke=(1.55, 1.3, 7.2)))


def cottage_():
    o, i = cottage(runes=False, glow=2., tight=True); hub = i["wheel"]
    f = lambda t: {"wheel": turn("y", 120 * t, hub)}
    return make(o, dict(wheel=(1500, "wheel")), 17000, 6000, .53, dict(idle=(3., f)), size=1024, lean=.42, voxel=.024, tall=dict(wheel=hub[2]), points=dict(smoke=i["smoke"] - V(0, 0, .3)), hair_={"cot_wheat": (75, .06, 1.)})


def barracks_():
    o, i = barracks(runes=False, glow=2.); C = flagcloth(o, i["flag"], 1.25, 12); d = i["dummy"]
    idle = lambda t: {**C.wave(t, 2), "dummy": np.eye(4)}
    def work(t):                                                         # struck twice: it rocks and spins round
        w = (t * 2) % 1; return {**C.wave(t, 2), "dummy": turn("z", ease(w, (0, 0), (.08, 40), (.3, -14), (.5, 6), (.7, 0), (1, 0)), d) @ turn("x", ease(w, (0, 0), (.06, -13), (.22, 8), (.4, -4), (.6, 0), (1, 0)), d)}
    return make(o, dict(flag=(0, C), dummy=(2300, "dummy")), 27000, 8000, .66, dict(idle=(3., idle), work=(3., work)))


def siege_yard_():
    o, i = siege_yard(runes=False, glow=2.); C = flagcloth(o, i["flag"], 1.1, 165); c, l, w = i["crane"], i["load"], i["wheel"]
    def f(t, a, k):
        M = turn("z", a * sin(TAU * t), c); L = M @ turn("y", 5 * sin(TAU * 2 * t + 1), l) @ turn("x", 3 * sin(TAU * 2 * t), l); return {**C.wave(t, 3), "crane": M, "load": L, "wheel": turn("x", k * 45 * (1 - cos(TAU * t)) * 2, w)}
    return make(o, dict(flag=(0, C), crane=(2600, "crane"), load=(3600, "load"), wheel=(1800, "wheel")), 23000, 8500, .585, dict(idle=(5., lambda t: f(t, 5, 0)), work=(5., lambda t: f(t, 26, 1))), tall=dict(crane=c[2], load=c[2], wheel=w[2]), points=dict(sparks=(-1., -1.1, .9)))


def roost_():
    o, i = roost(runes=False, glow=2.); p = i["flag"]; C = Cloth("sock", p + V(.1, 0, 0), p + V(1.45, 0, -.3), 3, 9.); h_ = i["perch"]; n = V(-1.95, -.55, 3.3)
    def f(t, b=0): return {**C.wave(t, 2), "perch": turn("x", 9 * sin(TAU * t), h_), "owlet": turn("z", ease(t, (0, 0), (.1, 0), (.2, 34), (.42, 34), (.55, -30), (.8, -30), (.92, 0), (1, 0)), n, (0, 0, .03 * abs(sin(TAU * 2 * t)) * (1 + 2 * b)))}
    return make(o, dict(flag=(700, C), perch=(700, "perch"), owlet=(2600, "owlet")), 26000, 8500, .70, dict(idle=(4., f), work=(4., lambda t: f(t, 1))), points=dict(land=i["land"]), tall=dict(perch=h_[2], owlet=n[2]), vox=dict(perch=.03, flag=.03))


def smithy_():
    o, i = smithy(runes=False, glow=2.); C = flagcloth(o, (2.75, 1.75, 3.7), 1., 15); h_ = i["hammer"]
    idle = lambda t: {**C.wave(t, 2), "hammer": np.eye(4)}
    work = lambda t: {**C.wave(t, 2), "hammer": turn("y", ease((t * 2) % 1, (0, 0), (.12, 0), (.72, 26), (.82, 26), (.93, 0), (.96, 3), (1, 0)), h_)}
    return make(o, dict(flag=(0, C), hammer=(1500, "hammer")), 26000, 8000, .50, dict(idle=(2.4, idle), work=(2.4, work)), lean=.32, tall=dict(hammer=h_[2]), points=dict(smoke=i["smoke"], fire=i["fire"], sparks=i["spark"]))


def beacon_():
    o, i = beacon(runes=False, glow=2.); F = Fire((0, 0, 5.05), .8, 1.7); f = lambda t: {**F.wave(t, 3), "mirror": turn("z", 360 * t, (0, 0, 0))}
    return make(o, dict(flame=(1700, F), mirror=(2200, "mirror")), 22000, 7500, .84, dict(idle=(8., f)), points=dict(fire=i["fire"]), tall=dict(mirror=4.6), vox=dict(flame=.035, mirror=.03))


def strings(o, tip, nut, n):
    """a bowstring in two halves, so that it can snap straight"""
    out = []
    for q, k in ((1, "string_l"), (-1, "string_r")): s_ = tubemesh(n + k, [np.array([V(q * tip[0], *tip[1:]), V(0, *nut[1:])])], [.04], ropem(), 7); s_["part"] = k; out.append(s_)
    return [x for x in o if x["part"] != "string"] + out


def watchtower_():
    o, i = watchtower(runes=False, glow=2.); C = flagcloth(o, i["top"], 1., 25); d = nrm(V(0, -1, -.06)); u = nrm(V(0, 0, 1) - d * d[2]); A = lambda x, y, z: V(0, .3, 5.78) + (V(x, 0, 0) + d * y + u * z) * 1.8; tip = A(.97, .53, .09); nut = A(0, .17, .13); o = strings(o, tip, nut, "wt")
    for x in o:                                                          # a wooden bow: the steel one glares like snow from above
        if x.name.startswith("wt_x_wpn_bow"): x.data.materials[0] = wood(2)
    ang = math.degrees(math.atan2((nut - A(0, .53, .1)) @ -d, tip[0]))
    def f(t, shot=False):
        w = {} if not shot else {}; k = 0.; out = C.wave(t, 2 if not shot else 1); H = np.eye(4); go = 0.; drop = 0.
        if shot: k = ease(t, (0, 0), (.05, 1), (.35, 1), (.8, 0), (1, 0)); H = turn("x", 0, (0, 0, 0), -d * ease(t, (0, 0), (.06, .2), (.3, 0), (1, 0))); go = 0 if t < .03 else 3.4 if t < .1 else 0; drop = 0 if t < .1 or t > .86 else -2.6
        out["head"] = H; out["bolt"] = H @ turn("x", 0, (0, 0, 0), d * go + V(0, 0, drop))
        for q, n in ((1, "string_l"), (-1, "string_r")): out[n] = H @ turn(u, -q * ang * k, V(q * tip[0], *tip[1:]))
        return out
    return make(o, dict(flag=(0, C), head=(4300, "head"), bolt=(420, "bolt"), string_l=(60, "string_l"), string_r=(60, "string_r")), 20000, 6500, .68, dict(idle=(3., f), attack=(1.2, lambda t: f(t, True))), size=1024, voxel=.028,
                points=dict(muzzle=i["muzzle"]), turning=dict(bones=["head", "bolt", "string_l", "string_r"], at=(0, 0, 0)), hits=dict(attack=.05), tall=dict.fromkeys(("head", "bolt", "string_l", "string_r"), 4.24), vox=dict(bolt=.016, string_l=.02, string_r=.02), hide=dict(bolt=["bolt"]))


def catapult_():
    o, i = catapult(runes=False, glow=2., tight=True); C = flagcloth(o, (-1.55, .75, 2.75), .95, 160); ax = i["axle"]
    def f(t, shot=False):
        a = ease(t, (0, 0), (.1, -4), (.2, 112), (.3, 104), (.42, 106), (.85, 0), (1, 0)) if shot else 0.; M = turn("x", a, ax); gone = shot and .185 < t < .88
        return {**C.wave(t, 2), "head": np.eye(4), "arm": M, "rock": turn("x", 0, ax, (0, -1.6, -1.6)) if gone else M}
    return make(o, dict(flag=(0, C), head=(3000, "head"), arm=(2600, "arm"), rock=(260, "rock")), 15000, 6000, .52, dict(idle=(3., f), attack=(2., lambda t: f(t, True))), size=1024, lean=0., voxel=.028, points=dict(cup=i["cup"], muzzle=(0, -.6, 4.2)), turning=dict(bones=["head", "arm", "rock"], at=(0, 0, 0)), hits=dict(attack=.36), hide=dict(rock=["rock"]))


# ------------------------------------------------------------------ building site, clod, ruins (made for a footprint of 4 x 4, "fits" tells the game)
def scaffold_():
    B = Build("scf", 21); rg = B.rg; W = 2.05; H = 3.1; P = []
    for x in (-W, 0, W):
        for y in (-W, W): P.append((x, y))
    P += [(-W, 0), (W, 0)]
    for x, y in P: B.bm.append(beam((x, y, -.1), (x * .985, y * .985, H + rg.uniform(-.1, .5)), .15, .15))
    for z in (1.35, 2.7):
        for q in (1, -1): B.bm += [beam((-W - .25, q * W + q * .1, z), (W + .25, q * W + q * .1, z), .12, .12), beam((q * W + q * .1, -W - .25, z), (q * W + q * .1, W + .25, z), .12, .12)]
        for k in range(16):                                              # planks, a few missing
            x = -W + (k + .5) * 2 * W / 16
            for q in (1, -1):
                if rg.random() > .12: B.bm.append((V(x, q * (W - .22), z + .09), V(.12, .36 + rg.normal() * .02, .035), rot("z", rg.normal() * 2)))
                if rg.random() > .12 and abs(x) < W - .6: B.bm.append((V(q * (W - .22), x, z + .09), V(.36 + rg.normal() * .02, .12, .035), rot("z", rg.normal() * 2)))
    for a, b in (((-W, -W, .1), (0, -W, 1.35)), ((W, -W, 1.4), (0, -W, 2.7)), ((-W, W, 1.4), (0, W, 2.7)), ((W, W, .1), (0, W, 1.35)), ((-W, 0, .1), (-W, -W, 1.35)), ((W, 0, 1.4), (W, W, 2.7))): d = V(1.07, 1.07, 1); B.bm.append(beam(V(a) * d, V(b) * d, .1, .1, (a[0] == b[0], a[1] == b[1], 0)))
    for q in (0, .42): B.bm.append(beam((.75 + q, -W - .75, 0), (.75 + q, -W - .12, 3.0), .09, .09))
    for k in range(9): t = (k + .6) / 9.5; B.bm.append(beam((.7, -W - .75 + .63 * t, 3. * t), (1.22, -W - .75 + .63 * t, 3. * t), .075, .075))
    # hoist, stones, bucket, lime tub
    hc = V(-W + .1, -W - .55, 3.75); B.bm.append(beam((-W, -W, 2.6), (-W, -W, 4.0), .17, .17)); B.bm.append(beam((-W, -W + .7, 3.9), (-W, -W - .85, 3.9), .15, .15)); B.bm.append(beam((-W, -W, 3.2), (-W, -W - .6, 3.85), .1, .1))
    for x, y, z in ((1.5, -2.6, .14), (1.95, -2.65, .14), (1.72, -2.62, .41), (-1.1, -2.55, .14), (-.7, -2.7, .14)): B.st.append((V(x, y, z), V(.21, .15, .13), rot("z", rg.normal() * 14)))
    for k in range(4): B.st.append((V(-.95 + .5 * k + rg.normal() * .03, -W + .55, .14), V(.24, .15, .14), None))
    o = B.done(); f = flap("scf_ban", [(-W + .1 + 1.75 * u, -W - .22, 2.66) for u in np.linspace(0, 1, 7)], (0, -.05, -1), 1.12, hcloth(dev="#f0b83c"), 50, 50, .05, 2, .05, .014, 3, (0, -1, 0)); o.append(f); [x.__setitem__("part", "body") for x in o]
    p = hc - V(.1, .15, 0); bk = S(.012); bc = p - V(0, 0, 1.6); bk.cyl(bc, bc + V(0, 0, .42), .24, .03); bk.op("s", f_cyl(bc + V(0, 0, .32), bc + V(0, 0, .8), .19), .01, sig="scb"); b = [bk.mesh("scf_bucket", wood(2)), tubemesh("scf_rope", [np.array([p, bc + V(0, 0, .42)])], [.04], ropem(), 7), solid("scf_bs", [(bc + V(.03, 0, .38), V(.13, .11, .09), rot("z", 20))], blockm())]; [x.__setitem__("part", "bucket") for x in b]; o += b
    f_ = lambda t: {"bucket": turn("x", 7 * sin(TAU * t), p) @ turn("y", 5 * sin(TAU * t + 1.4), p)}
    return make(o, dict(bucket=(700, "bucket")), 9500, 3500, 1., dict(idle=(3., f_)), size=1024, voxel=.032, tall=dict(bucket=p[2])) | dict(fits=dict(size=4.4, height=3.0))


def clod__():
    o = clod_("cld", 2.35, 2.35, 1.6, 5, None, False, None) + rstones("cld", 2.05, 2.05, 12, 1.); [x.__setitem__("part", "body") for x in o]
    return make(o, {}, 7000, 2200, 1., {}, size=1024, lean=0., voxel=.05) | dict(fits=dict(size=4))


def ruin(big):
    n = "ruin" + str(int(big)); B = Build(n, 31 + big); rg = B.rg; R = 2.0 if big else 1.0; ob = []
    m = S(.04 if big else .025); m.ell((0, 0, -.1), (R * .92, R * .85, .5 if big else .3), k=.2)
    for i in range(9 if big else 6): a = i * 2.4; r = R * .62 * math.sqrt((i + .5) / 9); m.ell((r * cos(a), r * sin(a), .1), (R * .34, R * .3, .34 if big else .2), k=.2)
    m.disp(lambda p: fbm(p, 2.4, 5, 3) * .16 * (1 if big else .6), "ash%d" % big); a_ = NT("ash"); g = a_.noise(5, 6, .7); em = a_.mr(a_.noise(3.2, 7, .7), .66, .72); c_ = a_.mix(em, a_.mix(a_.mr(g, .35, .65), h("#241e1a"), h("#54483e")), (1, .36, .03)); ob.append(m.mesh(n + "_heap", a_.bsdf(c_, .95, a_.bump(g, .9, .06), em=c_, ems=a_.ma("MULTIPLY", em, 1.6))))
    k = 1. if big else .62
    for i in range(70 if big else 34): a = rg.uniform(0, TAU); r = R * 1.05 * math.sqrt(rg.random()); B.st.append((V(r * cos(a), r * sin(a), .12 + .42 * k * max(0, 1 - r / R) + rg.uniform(-.04, .1)), V(.23, .16, .14) * k * rg.uniform(.7, 1.25), eul(*rg.uniform(-40, 40, 2), rg.uniform(0, 180))))
    if big:                                                              # a broken corner still stands
        hgt = lambda x: 1.75 - .95 * abs(x) + .25 * sin(x * 9); B.wall(Fr((-1.45, 1.2, 0)), -.35, 1.7, 0, 1.75, .27, .46, .13, 0, (lambda x, z: z > 1.75 - .8 * max(x, 0) + .2 * sin(x * 9),)); B.wall(Fr((-1.75, .5, 0), rot("z", -90)), -.8, .85, 0, 1.75, .27, .46, .13, 0, (lambda x, z: z > 1.7 - .75 * abs(x + .8),))
        B.pn = []
    nb = []
    for i in range(13 if big else 7): a = i * 2.4 + rg.normal() * .3; r = R * .55 * rg.uniform(.2, 1); c = V(r * cos(a), r * sin(a), .25 * k); d = nrm(V(cos(a * 1.7), sin(a * 1.7), rg.uniform(.25, 1.1))); L = rg.uniform(.7, 1.5) * k; nb.append(beam(c - d * L * .4, c + d * L, .17 * k, .15 * k, (d[1], -d[0], .1)))
    ob.append(bricks(n + "_char", nb, beamm("#3a2a20", "#0e0a08"), .02, .02, (-1, -.9, -.5, 0, .5, .9, 1), 1)); ob[-1].data.materials[0].name = "charred"
    for i in range(46 if big else 20): a = rg.uniform(0, TAU); r = R * .95 * math.sqrt(rg.random()); B.sh.append((V(r * cos(a), r * sin(a), .3 * k + .4 * k * max(0, 1 - r / R) + rg.random() * .1), V(.17, .19, .028) * (1 if big else .75), eul(*rg.uniform(-45, 45, 2), rg.uniform(0, 180))))
    o = B.done() + ob; [x.__setitem__("part", "body") for x in o]
    return make(o, {}, 8000 if big else 3500, 2500 if big else 1200, 1., {}, size=1024, lean=0., voxel=.03 if big else .02, points=dict(smoke=(0, 0, .8 * k))) | dict(fits=dict(size=4 if big else 2))


def merlons(B, W, z, sides=(0, 1, 2, 3)):
    """a string course and battlements round a square of half width W"""
    for i in sides:
        F = Fr(rot("z", i * 90) @ V(0, -W, z), rot("z", i * 90)); B.st += [(F(x, .1, .1), V(.29, .17, .11), F.R) for x in np.linspace(-W + .3, W - .3, 5)] + [(F(x, .13, .42), V(.25, .15, .22), F.R) for x in np.linspace(-W + .27, W - .27, 3)]


def wall_():
    """one piece of wall. It fills its square to the edge, so that pieces join in every direction"""
    n = "wall"; B = Build(n, 41); W = 1.52; H = 2.35; I = np.eye(3); B.o.append(solid(n + "_c", [(V(0, 0, H / 2), (W - .05, W - .05, H / 2), I)], darkm()))
    for i in range(4): R = rot("z", i * 90); B.wall(Fr(R @ V(0, -W + .06, 0), R), -W, W, 0, H, .33, .56, .1)
    B.o.append(solid(n + "_f", [(V(0, 0, H + .03), (W - .1, W - .1, .05), I)], beamm())); merlons(B, W, H); o = B.done(2.); [x.__setitem__("part", "body") for x in o]
    return make(o, {}, 4200, 1300, .66, {}, size=1024, lean=0., voxel=.026) | dict(fits=dict(size=2))


def gate_():
    """the same piece with a way through along Y and two leaves that swing inwards"""
    n = "gate"; B = Build(n, 43); W = 1.52; H = 2.75; I = np.eye(3); w = .98; top = 2.0; hole = lambda x, z: abs(x) < w and z < top
    for s in (1, -1): B.o.append(solid(n + "_c%d" % (s > 0), [(V(s * (W + w) / 2, 0, H / 2), ((W - w) / 2 - .06, W - .06, H / 2), I)], darkm()))
    B.o.append(solid(n + "_l", [(V(0, 0, (H + top) / 2 + .06), (W - .06, W - .06, (H - top) / 2 - .06), I)], darkm()))
    for i in range(4): R = rot("z", i * 90); B.wall(Fr(R @ V(0, -W + .06, 0), R), -W, W, 0, H, .33, .5, .1, 0, (hole,) if i % 2 == 0 else ())
    for s in (1, -1): B.wall(Fr(V(s * w, 0, 0), rot("z", s * 90)), -W + .1, W - .1, 0, top, .33, .5, .06)
    for y in (-1, 1): B.bm.append(beam(V(-w - .25, y * (W - .02), top + .06), V(w + .25, y * (W - .02), top + .06), .26, .24, V(0, y, 0))); [B.bm.append(beam(V(s * w, y * (W - .02), 0), V(s * w, y * (W - .02), top), .2, .2, V(0, y, 0))) for s in (1, -1)]
    B.o.append(solid(n + "_f", [(V(0, 0, H + .03), (W - .1, W - .1, .05), I)], beamm())); merlons(B, W, H); [B.lantern((s * 1.28, y * (W + .22), 1.75)) for s, y in ((1, -1), (-1, 1))]
    B.banner((0, -W - .1, H + .1), (.62, 0, 0), .62, 1); o = B.done(2.); [x.__setitem__("part", "body") for x in o]
    for s, k in ((-1, "leaf_l"), (1, "leaf_r")):
        L = Build(n + k, 3); q = w - .12
        for i in range(4): L.bm.append((V(s * (q - (i + .5) * q / 4), 0, top / 2), V(q / 8 - .008, .06, top / 2 - .04), I))
        for z in (.4, 1.55): [L.ir.box(V(s * q / 2, y * .075, z), (q / 2, .02, .06), rd=.01) for y in (-1, 1)]
        d = L.done(); [x.__setitem__("part", k) for x in d]; o += d
    f = lambda a: lambda t: {k: turn("z", s * a, (s * (w - .12), 0, 0)) for s, k in ((-1, "leaf_l"), (1, "leaf_r"))}
    return make(o, dict(leaf_l=(300, "leaf_l"), leaf_r=(300, "leaf_r")), 6000, 2000, .66, dict(idle=(1., f(0)), work=(1., f(84))), size=1024, lean=0., voxel=.024, vox=dict(leaf_l=.02, leaf_r=.02)) | dict(fits=dict(size=2))


TOWN = dict(wall=wall_, gate=gate_, keep=keep_, cottage=cottage_, barracks=barracks_, siege_yard=siege_yard_, roost=roost_, smithy=smithy_, beacon=beacon_, watchtower=watchtower_, catapult=catapult_, scaffold=scaffold_, clod=clod__, ruin_big=lambda: ruin(True), ruin_small=lambda: ruin(False))


# ------------------------------------------------------------------ the gold mine and the finds: in metres, front +Z in Godot, not turned by the game
import finds                             # noqa: E402


def find_(o, moving, tris, far, clips, **k):
    return make(o, moving, tris, far, 1., clips, **(dict(size=1024, voxel=.024, lean=.12) | k)) | dict(prop=True)


def gold_mine_():
    o, i = finds.gold_mine(); return find_(o, {}, 11000, 3200, {}, lean=0., voxel=.034, points=dict(lamp=i["lamp"]))


def merchant_():
    o, i = finds.merchant(); m, n = i["man"], i["neck"]
    def f(t, k=0):                                                       # he bows and rubs his hands; the mule shakes its head: no
        no = ease(t, (0, 0), (.55, 0), (.6, 12), (.66, -12), (.72, 10), (.78, -6), (.84, 0), (1, 0)); return {"man": turn("z", (7 + 9 * k) * sin(TAU * t), m) @ turn("x", (3 + 7 * k) * (1 - cos(TAU * 2 * t)) / 2, m), "mulehead": turn("z", no, n) @ turn("x", 3 * sin(TAU * t), n)}
    return find_(o, dict(man=(3300, "man"), mulehead=(1500, "mulehead")), 9000, 3400, dict(idle=(5., f), work=(2.5, lambda t: f(t, 1))), tall=dict(man=0., mulehead=1.2), vox=dict(man=.015, mulehead=.015))


def shrine_():
    o, i = finds.shrine(); L, R = i["lidl"], i["lidr"]; lift = lambda a: turn("x", a, L)
    peek = lambda t: {"lidl": lift(ease(t, (0, 0), (.62, 0), (.68, -20), (.8, -20), (.86, 0), (1, 0))), "lidr": np.eye(4)}
    wide = lambda t: {"lidl": lift(-78 + ease(t, (0, 0), (.46, 0), (.5, 78), (.54, 0), (1, 0))), "lidr": turn("x", -8 * (1 + sin(TAU * t)) / 2, R)}
    return find_(o, dict(lidl=(260, "lidl"), lidr=(260, "lidr")), 10000, 3000, dict(idle=(6., peek), work=(4., wide)), tall=dict(lidl=L[2], lidr=R[2]), vox=dict(lidl=.012, lidr=.012))


def cage_ogre_():
    o, i = finds.cage_ogre(); return find_(o, {}, 9500, 3600, {}, voxel=.022, points=dict(inside=i["inside"]), lean=0.)


def cage_knight_():
    o, i = finds.cage_knight(); return find_(o, {}, 9500, 3600, {}, voxel=.018, points=dict(inside=i["inside"]), lean=0.)


def find_catapult_():
    o, i = finds.broken_catapult(); h_ = i["hen"]
    f = lambda t: {"hen": turn("z", ease(t, (0, 0), (.1, 0), (.16, 28), (.4, 28), (.46, -20), (.7, -20), (.78, 0), (1, 0)), h_, (0, 0, .015 * abs(sin(TAU * 3 * t))))}
    return find_(o, dict(hen=(800, "hen")), 9500, 3000, dict(idle=(4., f)), voxel=.018, tall=dict(hen=h_[2]), vox=dict(hen=.008))


def camp_():
    o, i = finds.camp(); C = Cloth("flag", i["flag"], i["flag"] - V(0, 0, 1.7), 4, 9.); C.up = V(1., 0, 0); F = Fire(i["fire"], .35, 1.1); s = i["spit"]
    f = lambda t: {**C.wave(t, 2), **F.wave(t, 2), "spit": turn("x", 360 * t, s)}
    return find_(o, dict(flag=(0, C), flame=(700, F), spit=(800, "spit")), 9000, 3000, dict(idle=(6., f)), tall=dict(spit=s[2]), vox=dict(flame=.025, spit=.016), points=dict(fire=i["fire"] + V(0, 0, .6), smoke=i["fire"] + V(0, 0, 1.3)))


def cart_():
    o, i = finds.treasure_cart(); return find_(o, {}, 11000, 3400, {}, voxel=.018)


TOWN |= dict(gold_mine=gold_mine_, find_merchant=merchant_, find_shrine=shrine_, find_cage_ogre=cage_ogre_, find_cage_knight=cage_knight_, find_catapult=find_catapult_, find_camp=camp_, find_cart=cart_)


# ------------------------------------------------------------------ the line
def skeleton(lows, name, bones, at, clips, push):
    """as rig() in convert.py, for any set of stiff bones"""
    Z = np.diag([FLIP, FLIP, 1, 1]); arm = bpy.data.armatures.new(name); ob = bpy.data.objects.new(name, arm); bpy.context.scene.collection.objects.link(ob); only([ob], ob); bpy.ops.object.mode_set(mode="EDIT")
    for b in bones: e = arm.edit_bones.new(b); p = V(at.get(b, (0, 0, 0))) * (FLIP, FLIP, 1); e.head = p; e.tail = p + V(0, 0, .3)
    bpy.ops.object.mode_set(mode="OBJECT"); rest = {b: np.array(arm.bones[b].matrix_local) for b in bones}
    for o in lows: o.parent = ob; o.modifiers.new("a", "ARMATURE").object = ob
    ob.animation_data_create()
    for clip, (sec, f) in clips.items():
        act = bpy.data.actions.new(clip); ob.animation_data.action = act; n = round(sec * 30); last = {}
        for k in range(n + 1):
            M = f(k / n)
            for b in bones:
                X = Matrix((np.linalg.inv(rest[b]) @ Z @ turn("x", 0, (0, 0, 0), (0, push.get(b, 0), 0)) @ M.get(b, np.eye(4)) @ turn("x", 0, (0, 0, 0), (0, -push.get(b, 0), 0)) @ Z @ rest[b]).tolist()); q = X.to_quaternion()
                if b in last and q.dot(last[b]) < 0: q.negate()
                last[b] = q; pb = ob.pose.bones[b]; pb.rotation_mode = "QUATERNION"; pb.location = X.to_translation(); pb.rotation_quaternion = q; pb.keyframe_insert("location", frame=k); pb.keyframe_insert("rotation_quaternion", frame=k)
        t = ob.animation_data.nla_tracks.new(); t.name = clip; t.strips.new(clip, 0, act); ob.animation_data.action = None
    return ob


def town(name):
    global FLIP
    t0 = time.time(); reset(); sys.modules["mats"]._c.clear(); d = TOWN[name](); FLIP = 1. if d.get("prop") else -1.; say(name, "sculpted"); lows = []; high = []; who = []; bpy.context.view_layer.update()
    for bone, obs, n, vox in d["groups"]:
        cloth = isinstance(bone, Cloth) and n == 0
        if cloth: obs = [x for x in obs if any(m.type == "SUBSURF" for m in x.modifiers)]
        src = []; hi = []
        if not cloth:
            for o in obs:
                if o.type == "CURVES":
                    hi.append(strands_mesh(o, 2.)); o.hide_render = True
                    if o.name in d["hair"]: k, r, grow = d["hair"][o.name]; l = locks(o, k, r, grow=grow); hi.append(l); src.append(l)
                else: hi.append(o); src.append(o)
            bpy.context.view_layer.update(); lo = fuse(src, n, vox, "g%d" % len(lows)); drop_small(lo, .002); lows.append(lo); high.append(hi); who.append(bone)
        else:
            for o in obs: lows.append(card(o)); high.append([o]); who.append(bone)
    for bone, o in d["cards"]: lows.append(card(o)); high.append([o]); who.append(bone)
    # Blender syncs the whole scene once for every detailed object it bakes from: one per part is many times quicker
    for i, g in enumerate(high):
        m = [link(evaluated(o), "hi") for o in g]; [setattr(o, "hide_render", True) for o in g]; high[i] = [join(m, "high%d" % i) if len(m) > 1 else m[0]]
    say("low", [(w if isinstance(w, str) else w.name, tri_count(o.data)) for o, w in zip(lows, who)]); off = [V(14. * i, 0, 0) for i in range(len(lows))]
    part = np.concatenate([np.full(len(o.data.vertices), i) for i, o in enumerate(lows)])
    for i, (lo, hi) in enumerate(zip(lows, high)):
        for o in [lo] + hi: o.matrix_world = Matrix.Translation(off[i].tolist()) @ o.matrix_world
    bpy.context.view_layer.update(); lo = join(lows, name); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); lo.data.polygons.foreach_set("use_smooth", np.ones(len(lo.data.polygons), bool))
    for a in list(lo.data.uv_layers): lo.data.uv_layers.remove(a)
    only([lo], lo); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(78), island_margin=.0, area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.002, rotate=True); bpy.ops.object.mode_set(mode="OBJECT")
    hi = [o for g in high for o in g]
    for o in bpy.data.objects: o.hide_render = o not in hi and o is not lo
    R = bake(hi, lo, d["size"], (.08, .25)); R["normal"] = R.pop("real"); os.makedirs(ROOT + "/sculpt/bake", exist_ok=True); np.savez(f"{ROOT}/sculpt/bake/{name}.npz", **{k: x.astype(np.float16) for k, x in R.items()})
    v = grab(lo.data) - np.array([off[p] for p in part]); bones = []; at = {}
    # the camera looks down steeply: walls lean away from it so that doors and fronts show. The foot stays flat,
    # and moving parts are only pushed back as a whole, so they still turn truly.
    lean = d["lean"]; push = {}
    for i, w in enumerate(who):
        ix = part == i; z = w.a[2] if isinstance(w, Cloth) else d["tall"].get(w, 0.)
        if w != "base":
            for b in (w.bones() if isinstance(w, Cloth) else [w]): push[b] = lean * z
    at0 = v.copy()
    for i, w in enumerate(who): ix = part == i; v[ix, 1] += lean * v[ix, 2] if w == "base" else push[w.bones()[0] if isinstance(w, Cloth) else w]
    if d["clips"]:
        for w in who:
            for b in (w.bones() if isinstance(w, Cloth) else [w]):
                if b not in bones: bones.append(b); at[b] = w.a if isinstance(w, Cloth) else (0, 0, 0)
        for b in bones: lo.vertex_groups.new(name=b)
        for i, w in enumerate(who):
            ix = np.nonzero(part == i)[0]
            if isinstance(w, str): lo.vertex_groups[w].add(ix.tolist(), 1., "REPLACE"); continue
            W = w.weights(at0[ix]); W[np.arange(len(W))[:, None], np.argsort(-W, 1)[:, 3:]] = 0; W /= W.sum(1, keepdims=True)
            for j, b in enumerate(w.bones()):
                for k in np.nonzero(W[:, j] > .01)[0]: lo.vertex_groups[b].add([int(ix[k])], float(W[k, j]), "REPLACE")
    v[:, :2] *= FLIP; lo.data.vertices.foreach_set("co", v.astype(f32).ravel()); lo.data.update(); lo.data.materials.clear(); lo.name = "near"
    far = lo.copy(); far.data = lo.data.copy(); bpy.context.scene.collection.objects.link(far); far.name = "far"; only([far], far); m = far.modifiers.new("d", "DECIMATE"); m.ratio = min(1, d["far"] / tri_count(far.data)); bpy.ops.object.modifier_apply(modifier="d")
    out = [lo, far]; ext = (v.max(0) - v.min(0)) * d["scale"]; say("near", tri_count(lo.data), "far", tri_count(far.data), "size in the game", ext.round(2).tolist(), "bones", len(bones))
    if d["clips"]: out.append(skeleton(out, name, bones, at, d["clips"], push))
    only(out, out[-1]); bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", use_selection=True, export_format="GLB", export_animations=bool(d["clips"]), export_animation_mode="NLA_TRACKS", export_materials="NONE", export_yup=True, export_optimize_animation_size=False, export_force_sampling=True)
    gd = lambda p: [round(float(FLIP * p[0]), 3), round(float(p[2]), 3), round(float(-FLIP * p[1]), 3)]    # sculptor's axes -> Godot's
    js = dict(scale=d["scale"]) if not d.get("prop") else {}; js |= {k: d[k] for k in ("hit", "hide", "fits") if d.get(k)}
    if d["turn"]: js["turn"] = dict(bones=d["turn"]["bones"], at=gd(V(d["turn"]["at"]) + V(0, push[d["turn"]["bones"][0]], 0)))
    if d["points"]: js["points"] = {k: gd(V(p) + V(0, lean * p[2], 0)) for k, p in d["points"].items()}
    open(f"{OUT}/{name}.json", "w", newline="\n").write(json.dumps(js, indent=1) + "\n"); say("DONE", name, "in", round(time.time() - t0), "s")


def card(o):
    sm = next(m for m in o.modifiers if m.type == "SOLIDIFY"); ss = next(m for m in o.modifiers if m.type == "SUBSURF"); a = ss.levels; ss.levels = ss.render_levels = 0; c = link(evaluated(o), "card"); ss.levels = ss.render_levels = a; return reduce(c, 420)


for name in _names:
    town(name)
    look_paint.run_outside(name)
