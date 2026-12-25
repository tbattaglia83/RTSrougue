"""Turns the orc designs (tools/orcs) into game models: assets/look/<name>.glb + _col, _orm, _nrm.png

    blender -b -P tools/convert_orcs.py -- goblin tusker           [Q=1.35 voxel size, GPU=1, QUICK=1 rough bake]
    blender -b -P tools/convert_orcs.py -- rig goblin tusker       only weights and clips again, from the saved bake (seconds)

Same line and same files as tools/convert.py (see there), but driven by part names: every object of a design is
called <asset>.<part>.<thing>, and MODELS says which bones a part may follow. Clips are in tools/orc_anim.py.
"""
import json
import math
import os
import pickle
import re
import subprocess
import sys
import time

T0 = time.time()
ROOT = os.path.dirname(os.path.abspath(__file__))
os.environ.setdefault("Q", "1.35")
sys.path[:0] = [ROOT, ROOT + "/orcs"]
from studio import reset                # noqa: E402
reset()
import bpy                              # noqa: E402
import numpy as np                      # noqa: E402
from mathutils import Matrix            # noqa: E402
from mathutils.kdtree import KDTree     # noqa: E402
import horde                            # noqa: E402
from horde import *                     # noqa: E402,F403
import orc_anim                         # noqa: E402

OUT = os.path.abspath(ROOT + "/../assets/look")
WORK = ROOT + "/orcs/bake"
os.makedirs(OUT, exist_ok=True); os.makedirs(WORK, exist_ok=True)
QUICK = bool(os.environ.get("QUICK")); COMPARE = bool(os.environ.get("COMPARE"))       # bakes the same mesh without and with the short cuts, saves <name>_slow.npz and <name>_fast.npz and stops
say = lambda *a: print("LOOK", round(time.time() - T0), *a, flush=True)

# ------------------------------------------------------------------ the designs
SEEN = []                                                                # joints of every body the design builds
PUSH = [0.]


def watched(f):
    def g(name, J, *a, **k):
        for s, x in (("L", 1), ("R", -1)):                               # elbows a little out, so arms do not melt into the belly
            if PUSH[0] and "el" + s in J: J["el" + s] = V(J["el" + s]) + V(x * PUSH[0], 0, 0)
        o, d = f(name, J, *a, **k); SEEN.append(d); return o, d
    return g


horde.orc = watched(horde.orc); horde.gob = watched(horde.gob)
import beast as beast_mod               # noqa: E402
beast_mod.orc = watched(beast_mod.orc)

def swap(**k):
    """the same material by another recipe, in every module of the designs"""
    for m in [m for n, m in sys.modules.items() if n in ("mats", "beast", "camp", "props", "gear", "orc", "env", "horde", "horde2", "boss", "__main__")]:
        for n, f in k.items():
            if hasattr(m, n): setattr(m, n, f)


def hot(name, z0, h_, cols):
    """fire for a bake: hot at the root, dark at the tips, streaks between; no part of it depends on where the viewer stands"""
    n = NT(name); t = n.new("ShaderNodeSeparateXYZ"); n.put(t.inputs[0], n.obj()); f = 1.6 / max(h_, .2); q = n.ma("ADD", n.mr(t.outputs[2], z0 - .05 * h_, z0 + h_ * .95), n.ma("MULTIPLY", n.ma("SUBTRACT", n.noise(4 * f, 4, .6, n.scl(n.obj(), (1, 1, .35))), .5), .9))
    e = n.new("ShaderNodeEmission"); n.put(e.inputs[0], n.ramp(q, cols)); n.t.links.new(e.outputs[0], n.out.inputs[0]); return n.m


@memo
def firemat_(z0, h_): return hot("fire", z0, h_, [(0, (1, .66, .12)), (.22, (1, .42, .03)), (.5, (.95, .17, .008)), (.8, (.5, .035, .004)), (1, (.22, .012, .004))])
@memo
def hexfire_(z0, h_): return hot("hexfire", z0, h_, [(0, (.7, 1, .25)), (.25, (.25, .85, .05)), (.55, (.03, .45, .06)), (1, (.004, .12, .07))])


@memo
def gold_(a="#a8650c", b="#f2b436", bumps=.5, f=9.):
    n = NT("gold"); g = n.noise(f, 5, .65); c = n.mix(n.mr(g, .36, .66), h(a), h(b)); c = n.mix(n.mr(n.attr("cav"), .35, .9, .95, 0), c, h("#3a1a04")); c = n.mix(n.mr(n.new("ShaderNodeNewGeometry").outputs["Pointiness"], .52, .6, 0, .7), c, h("#ffe08a"))
    return n.bsdf(c, .38, n.bump(g, bumps, .02), metal=.9)


swap(firemat=firemat_, goldm=gold_, coinm=lambda: gold_("#9a5a0c", "#ffc648", .2, 16.), goldp=lambda: gold_("#b8780f", "#f6bc3e", .2, 5.))
import horde2                           # noqa: E402
import boss as boss_mod                 # noqa: E402
swap(hexfire=hexfire_, orc=horde.orc, gob=horde.gob)
horde.blade = blade = lambda: iron("#8f989e", .45, 13.)                   # the designs' own steel burns out white in the sun
horde.GREEN = lambda i=0: skin(*[("#5f9238", "#8f8a3a", "#365a24"), ("#56883a", "#8a8438", "#2f5224"), ("#5f9238", "#8f8a3a", "#365a24"), ("#76983a", "#a08c3c", "#46642a")][i], "#f2e8cc", "#a85a34")

BIPED = {"torso": ["pelvis", "chest"], "head": ["head"], "arm_l": ["chest", "armL"], "arm_r": ["chest", "armR"], "hand_l": ["foreL", "handL"], "hand_r": ["foreR", "handR"],
         "leg_l": ["thighL", "shinL", "footL"], "leg_r": ["thighR", "shinR", "footR"]}
SKIRT = [(r"\.torso\.(kilt|fl)", ["pelvis", "thighL", "thighR"]), (r"\.torso\.(belt|buckle)", ["pelvis"]), (r"\.torso\.(mantle|scarf|bald)", ["chest"])]
for m_ in (horde2, boss_mod): m_.blade = horde.blade; m_.GREEN = horde.GREEN
MANE = lambda: fur("#2e0a05", "#ee6420", "#b83410")
BRAID = lambda: fur("#8a1c0a", "#f0661e", "#c83c12")
PELT = lambda: fur("#22130a", "#cda066", "#8a5e36")


def recolour(o, **k):
    for x in o:
        for pat, m in k.items():
            if re.search(pat, x.name): x.data.materials[0] = m
    return o


# groups: pattern, voxel, triangles. The first is the body and takes what no other pattern wants. rules: pattern -> bones
def u_raider():
    PUSH[0] = .05; o, i = horde.raider(); recolour(o, mane=MANE(), braids=BRAID(), mantle=PELT(), kiltf=PELT())
    return dict(o=o, i=i, groups=[("", .014, 6600), (r"\.weapon\.", .01, 600), (r"\.shield\.", .01, 700)], rules=SKIRT + [(r"\.weapon\.", ["handR"]), (r"\.shield\.", ["handL"])],
                hair={"mantle": (120, .031, 1.05), "kiltf": (90, .029, 1.1), "mane": (90, .03, 1.15)})


def u_goblin():
    PUSH[0] = .04; o, i = horde.goblin()
    recolour(o, **{r"head\.pan": iron("#8f8a86", .4, 9)})
    return dict(o=o, i=i, groups=[("", .0095, 5400), (r"\.weapon\.", .009, 500), (r"head\.pan", .009, 500)], rules=[(r"\.weapon\.", ["handR"]), (r"head\.pan", ["pan"]), (r"torso\.(vest|belt)", ["pelvis", "chest"])], ears=True)


def u_runner():
    PUSH[0] = .03; o, i = horde.runner()
    return dict(o=o, i=i, groups=[("", .0095, 5000), (r"\.bag\.", .018, 1800)], rules=[(r"\.bag\.straps", ["bag"]), (r"\.bag\.", ["bag"])], ears=True)


def u_potter():
    PUSH[0] = .05; o, i = horde.potter(); recolour(o, mane=MANE(), kiltf=PELT())
    return dict(o=o, i=i, groups=[("", .013, 5000), (r"\.jar\.", .012, 500), (r"\.rack\.", .013, 2400)], rules=SKIRT + [(r"\.jar\.", ["jar"]), (r"\.rack\.", ["rack"])], hair={"kiltf": (90, .029, 1.1), "mane": (60, .029, 1.1)})


def u_shaman():
    PUSH[0] = .04; o, i = horde2.shaman(); recolour(o, mane=MANE(), kiltf=PELT())
    return dict(o=o, i=i, groups=[("", .013, 6400), (r"\.weapon\.", .0105, 1000), (r"\.(fire|palm)\.", .018, 500)], rules=SKIRT + [(r"\.weapon\.", ["handR"]), (r"\.fire\.", ["fire"]), (r"\.palm\.", ["palm"]), (r"torso\.(cloak|fangs|cord)", ["chest"])],
                hair={"kiltf": (90, .029, 1.1), "mane": (60, .029, 1.1)})


def u_labourer():
    PUSH[0] = .05; o, i = horde.labourer(); recolour(o, braids=BRAID(), kiltf=PELT()); n = "labourer"
    hR = i["grip_r"]; ax = nrm(V(-.22, -.2, .95)); w = S(.009); w.tube([hR - ax * .55, hR, hR + ax * .78], [.045, .04, .05], 10); m = S(.008); t = hR + ax * .7; f = nrm(V(0, -1, 0) - ax * -ax[1]); sd = np.cross(ax, f)     # an axe for the trees
    m.box(t, (.055, .1, .1), np.stack([sd, f, ax], 1), rd=.015, k=.02); horde.poly(m, [(.02, -.07), (.2, -.1), (.36, -.25), (.42, 0), (.36, .25), (.2, .1), (.02, .07)], t, np.stack([f, ax, np.cross(f, ax)], 1), .032, .008, .06); m.disp(lambda p: fbm(p, 10, 3, 2) * .008, "p"); o += tagname([w.mesh("axeh", wood(2, "#8a5a30", "#4a2a14")), m.mesh("axe", blade())], n, "axe")
    l = S(.014); C = V(.05, .62, 1.3)                                    # three logs across his back
    for k, (y, z) in enumerate(((0, 0), (.27, .03), (.12, .25))): a = C + V(-.78 + .06 * k, y, z); b = C + V(.74 + .05 * k, y + .03, z + .04); l.cone(a, b, .15, .14); l.mask("paint", lambda P, a=a, b=b: .015 - np.minimum(np.abs(P[..., 0] - a[0]), np.abs(P[..., 0] - b[0])), .02)
    l.disp(lambda p: fbm(p, (3, 9, 9), 4, 2) * .02, "lg"); bd = [[C + V(x + .004 * a, .12 + .33 * math.sin(a), .1 + .33 * math.cos(a)) for a in np.linspace(0, 12.6, 50)] for x in (-.4, .38)]; o += tagname([l.mesh("logs", wood(1, "#8a5a30", "#4a2a14", "#e2b878")), rope("lrope", bd, .03, ropem())], n, "logs")
    return dict(o=o, i=i, groups=[("", .013, 5700), (r"\.pick\.", .01, 400), (r"\.sack\.", .014, 800), (r"\.axe\.", .01, 400), (r"\.logs\.", .016, 450)], rules=SKIRT + [(r"\.pick\.", ["pick"]), (r"\.axe\.", ["axe"]), (r"\.sack\.", ["load_gold"]), (r"\.logs\.", ["load_wood"])], hair={"kiltf": (90, .029, 1.1)})


def u_tusker():
    PUSH[0] = .04; o, i = horde.tusker(); d = SEEN[-1]; sc = 1.05; off = V(0, -1.02, 2.72)
    d["j"] = {k: (v if k == "hr" else V(v) * sc + off) for k, v in d["j"].items()}
    hotf = fur("#2e0e06", "#e06a26", "#a43e16"); shag = fur("#160c08", "#8c5432", "#553526")
    recolour(o, **{r"(torso|leg_..|jaw|head|tail)\.fur": shag, "beast_lock": hotf, "beast_tail": hotf, r"rider.*mane": MANE(), r"rider.*braids": BRAID(), r"rider.*(mantle|kiltf)": PELT()})
    R = [(r"\.rider\..*(eye|teeth|cap|rings|mane|braid|brings)", ["rhead"]), (r"\.rider\..*goad", ["rforeR"]), (r"\.rider\..*(kilt|fl|belt|buckle|bald)", ["rbody"]), (r"\.rider\.", ["rbody", "rhead", "rarmL", "rforeL", "rarmR", "rforeR"]),
         (r"\.banner\.", ["banner"]), (r"\.reins\.", ["reins"]), (r"\.catapult\.", ["catapult"]), (r"\.howdah\.", ["howdah"]), (r"\.flank\.", ["flank"]), (r"\.jaw\.", ["jaw"]), (r"\.tail\.", ["tail"]), (r"\.head\.", ["neck"]), (r"\.torso\.", ["body"])] + [(r"\.leg_%s\." % q, ["up_" + q, "low_" + q, "foot_" + q]) for q in ("fl", "fr", "bl", "br")]
    return dict(o=o, i=i, groups=[("", .02, 9000), (r"\.(howdah|catapult|banner|reins)\.", .02, 3000), (r"\.rider\.", .015, 3000)], rules=R, far=5000, reach=(.09, .24), thick=2.2,
                hair={"torso.fur": (900, .05, 1.5), "head.fur": (190, .042, 1.4), "jaw.fur": (50, .036, 1.4), "leg_..\\.fur": (110, .042, 1.5), "lock": (70, .04, 1.3), "beast_tail": (16, .05, 1.), "mantle": (70, .034, 1.), "kiltf": (50, .03, 1.), "mane": (60, .034, 1.1)})


def building(o, i, tris, far, vox, **k):
    o = [x for x in o if not re.search(r"\.(clod|runes)\.", x.name)]
    return dict(o=o, i=i, groups=[("", vox, tris), (r"\.(fire)\.", .03, 900)], rules=[(r"\.fire\.", ["fire"]), (r"\.flag\.|\.banner\.", ["banner"])], cards=r"\.(flag|banner)\.", size=2048, far=far, reach=(.1, .3), thick=1.5, **k)


def b_great_hall():
    o, i = horde.great_hall(on_clod=False, runes=False); return building(o, i, 30000, 9000, .036, chunks=16)


def b_war_tent():
    o, i = horde.war_tent(on_clod=False, runes=False); return building(o, i, 17000, 5000, .027, chunks=18)


def b_spike_tower():
    o, i = horde.spike_tower(on_clod=False, runes=False); m = building(o, i, 12000, 4200, .024, chunks=16); m["size"] = 1024
    m["groups"] = [("", .024, 12000), (r"\.head\.", .018, 3800), (r"\.bolt\.", .015, 400)]; m["rules"] = [(r"\.bolt\.", ["bolt"]), (r"\.head\.", ["head"])]; return m


def moved(O_, sc=1.):
    """joints and face of the rider, where the design has put him"""
    d = SEEN[-1]; d["j"] = {k: (v if k == "hr" else V(v) * sc + V(O_)) for k, v in d["j"].items()}; f = d["F"]; f.o = V(f.o) * sc + V(O_); f.s *= sc


def u_vulture():
    PUSH[0] = .03; o, i = horde2.vulture(); moved((0, .02, 1.55)); n = r"\."
    R = [(n + "reins" + n, ["reins"]), (n + "jar" + n, ["jar"]), (n + "(rider_arm_l|rider_hand_l)" + n, ["rarmL", "rforeL"]), (n + "(rider_arm_r|rider_hand_r)" + n, ["rarmR", "rforeR"]), (n + "weapon" + n, ["rforeR"]), (n + "rider_head" + n, ["rhead"]), (n + "rider" + n, ["rbody"]),
         (n + "(wing|wingtip)_l" + n, ["wingL", "tipL"]), (n + "(wing|wingtip)_r" + n, ["wingR", "tipR"]), (n + "leg_l" + n, ["legL"]), (n + "leg_r" + n, ["legR"]), (n + "tail" + n, ["tail"]), (n + "jaw" + n, ["jaw"]), (n + "head" + n, ["head"]), (n + "neck" + n, ["body", "neck", "head"]), (n + "torso" + n, ["body"])]
    return dict(o=o, i=i, groups=[("", .018, 4200), (r"\.(wing|wingtip)_", .02, 3200), (r"\.(rider\w*|weapon)\.", .0115, 2900), (r"\.jar\.", .014, 400)], rules=R, far=2400, reach=(.05, .14), thick=1.8, ears="rhead", hair={"ruff": (60, .04, 1.), "tuft": (16, .03, 1.)})


def u_drum():
    PUSH[0] = .03; o, i = horde2.drum(); moved((0, 1.32, 1.66), 1.12); n = r"\."
    for x in o:
        if ".skin" in x.name: m = x.modifiers.new("s", "SOLIDIFY"); m.thickness = .05
    R = [(n + "stick_l" + n, ["stickL"]), (n + "stick_r" + n, ["stickR"]), (n + "(arm_l|hand_l)" + n, ["armL", "foreL"]), (n + "(arm_r|hand_r)" + n, ["armR", "foreR"]), (n + "head" + n, ["head"]), (n + "gob" + n, ["gob"]), (n + "body" + n, ["body"])]
    return dict(o=o, i=i, groups=[("", .024, 5200), (r"\.(gob|head|arm_.|hand_.|stick_.)\.", .0125, 4300)], rules=R, far=2400, reach=(.07, .2), thick=1.8, ears="head", hair={"crest": (40, .032, 1.)})


def chest(f, vox, tris, **k):
    """baked shut but apart, so that the inside is painted as well; the lid is a clip"""
    def g():
        o, i = f(pose="open"); ang = dict(chest_small=105, chest_large=108, chest_legend=104)[f.__name__]; horde2.rigid([x for x in o if ".lid." in x.name], i["hinge"], horde2.rot("x", ang)); o = [x for x in o if not re.search(r"\.lock\.|glow\.rays", x.name)]
        if f is horde2.chest_large: q, _ = f(pose="closed"); o += [x for x in q if ".lock." in x.name]
        recolour(o, **{r"\.(iron|hoops)$": iron("#565c62", .35), r"\.frame$|lid\.crown$": gold_("#7a4206", "#cf8a22", .5, 6.), "orb": hot("orb", float(i["loot"][2]) + .2, .45, [(0, (.9, .3, .02)), (.45, (1, .6, .1)), (1, (1, .8, .35))])})
        R = [(r"\.lid\.", ["lid"]), (r"\.lock\.", ["lock"]), (r"\.glow\.", ["glow"]), (r"\.loot\.", ["loot"]), (r".", ["base"])]
        return dict(o=o, i=i, groups=[("", vox, tris[0]), (r"\.lid\.", vox, tris[1]), (r"\.loot\.", vox * 1.2, tris[2]), (r"\.lock\.", vox * .8, 400), (r"\.glow\.", .02, 240)], rules=R, far=k["far"], reach=(.035, .1), thick=1.6)
    return g


def b_loot_pile():
    o, i = horde2.loot_pile(on_clod=False, runes=False); m = building(o, i, 13000, 4200, .026, chunks=12); m["groups"] += [(r"\.guard(_head)?\.", .013, 3000)]; m["rules"] = []; return m


def b_hex_totem():
    o, i = horde2.hex_totem(on_clod=False, runes=False); m = building(o, i, 11000, 4000, .022, chunks=14); m["size"] = 1024; m["groups"] = [("", .022, 11000), (r"\.ring\.", .018, 2600), (r"\.fire\.", .025, 1200)]; return m


def u_boss():
    PUSH[0] = .04; o, i = boss_mod.boss(); n = r"\."; b = lambda p: n + p + n
    o = [x for x in o if "fletch" not in x.name]; R = [(b("warlord_cape"), ["cape"]), (b("warlord_(weapon|hand_r)"), ["wforeR"]), (b("warlord_hand_l"), ["wforeL"]), (b("warlord_arm_l"), ["warmL"]), (b("warlord_arm_r"), ["warmR"]), (b("warlord_head"), ["whead"]), (b("warlord"), ["wbody"])]
    R += [(b("turret_%s" % s), ["turret" + s.upper()]) for s in "lr"] + [(b("stake_%s" % s), ["stake" + s.upper()]) for s in "lr"] + [(b(p + "_" + q), [p + "_" + q]) for p in ("leg", "shin") for q in ("fl", "fr", "ml", "mr", "bl", "br")]
    R += [(r"\.banner\.top", ["flag"]), (r"\.banner\.flank1", ["banL"]), (r"\.banner\.flank-1", ["banR"]), (b("fire"), ["fire"]), (b("jaw"), ["jaw"]), (b("head"), ["head"]), (b("tail"), ["tail"]), (".", ["body"])]
    return dict(o=o, i=i, groups=[("", .055, 13500), (r"\.(fort|banner)\.", .05, 14000), (r"\.(turret|stake)_.\.", .032, 2400), (r"\.warlord\w*\.", .02, 3800), (r"\.fire\.", .04, 700)], rules=R, cards=r"\.banner\.(top|flank)", size=2048, far=8000, reach=(.16, .5), thick=1.7,
                hair={"torso.fur": (300, .13, 1.2), "head.mane": (90, .12, 1.), "beard": (16, .11, 1.), "collar": (50, .06, 1.), "warlord.*mane": (50, .05, 1.)})


def u_boss_gate():
    """the hoardings that go up round the platform of the Stronghold; the lower end is the ground of the model"""
    o = []; rg = np.random.default_rng(4); at = [(s * 3.85, y, s * 90) for s in (1, -1) for y in (-3.5, -1.65, .2, 2.05, 3.8)] + [(x, -5.15, 0) for x in (-2.3, 0, 2.3)] + [(x, 5., 180) for x in (-2.2, 0, 2.2)]
    for k, (x, y, a) in enumerate(at):
        q = boss_mod.door("gate%d" % k, (0, 0, 0), np.eye(3), boss_mod.REDP); boss_mod.group(q, (x, y, 1.35 + .12 * rg.random()), boss_mod.rot("z", a) @ boss_mod.rot("x", 9) @ boss_mod.rot("y", 7 * rg.normal()), 1.75); o += q
    return dict(o=o, i={}, groups=[("", .034, 9000)], rules=[], still=True, far=2600, size=1024, reach=(.1, .3), thick=1.7)


def u_boss_bolt():
    """a stake from the bows of the Stronghold, on its own, lying with its point forward"""
    q = [x for x in boss_mod.ballista("b") if ".stake" in x.name]; boss_mod.group(q, (0, 0, -.77), np.eye(3), 1.); return dict(o=q, i={}, groups=[("", .02, 420)], rules=[], still=True, far=160, size=256, reach=(.05, .15), thick=1.5)


def worn(d, stage):
    """The Stronghold after a beating: 2 = the great tent has burnt through, 3 = its ribs are left, the palisade is broken. Same corners, colours and bones, fewer faces."""
    X, tri = d["X"], d["tri"]; C = X[tri].mean(1); own = np.array([d["names"][l] for l in d["own"][tri[:, 0]]]); rg = np.random.default_rng(3); ph = rg.random(6) * 6.28
    a = np.arctan2(C[:, 1] - 1.15, C[:, 0]); n = .5 * np.sin(3 * a + ph[0]) + .35 * np.sin(5 * a + ph[1] + 2 * C[:, 2]) + .3 * np.sin(9 * a - 3 * C[:, 2] + ph[2]); part = lambda *p: np.isin(own, ["boss.fort." + q for q in p])
    roof = part("roof"); up = (C[:, 2] - 10.5) / 3.8; gone = roof & (up > .08) & (up < .8) & (n > (.12 if stage == 2 else -.42)); edge = (roof & ~gone & (n > (-.2 if stage == 2 else -.95)))
    if stage == 3:
        r2 = part("roof2", "hutroof1", "hutroof-1"); m = np.sin(4 * np.arctan2(C[:, 1] - 2, C[:, 0]) + 2.2 * C[:, 2]); gone |= r2 & (m > .25); edge |= r2 & (m <= .25) & (m > -.4)
        wall = part("timber", "tusks") & (C[:, 2] > 6.2) & (C[:, 2] < 9.) & ((abs(C[:, 0]) > 2.85) | (C[:, 1] < -3.9) | (C[:, 1] > 4.)); g = np.sin(2 * a + 1.1) + .5 * np.sin(5 * a + .4); top = 6.9 + .55 * np.abs(np.sin(23 * a)) + .3 * np.sin(61 * a); hole = g > .25
        gone |= wall & hole & (C[:, 2] > top); edge |= wall & hole & (C[:, 2] > top - .35) & (C[:, 2] <= top); gone |= np.array([bool(re.search(r"fort\.door[13]_|banner\.back1", q)) for q in own])
    keep = ~gone; cloth = part("roof", "roof2", "hutroof1", "hutroof-1", "timber") & keep & (C[:, 2] > 6.2); uv = d["uv"].reshape(-1, 3, 2).copy(); uv[edge & keep] = d["soot"]
    ids, back = np.unique(tri[cloth][:, ::-1], return_inverse=True); back = back.reshape(-1, 3) + len(X); ub = np.broadcast_to(d["soot"], (len(back), 3, 2)); return dict(d, X=np.concatenate([X, X[ids]]), again=ids, tri=np.concatenate([tri[keep], back]), uv=np.concatenate([uv[keep], ub]).reshape(-1, 2))


def soot(name):
    """a place on the colour picture that is nearly black, dull and flat"""
    R = np.load(f"{WORK}/{name}.npz"); c = R["col"][..., :3].astype(f32); v = c.max(-1) + 2 * R["orm"][..., 2] + 9 * (R["clay"].mean(-1) < .05); k = 5; s = sum(np.roll(np.roll(v, i, 0), j, 1) for i in range(-k, k + 1, 2) for j in range(-k, k + 1, 2))
    y, x = np.unravel_index(s.argmin(), s.shape); say("soot", c[y, x]); return np.array([(x + .5) / s.shape[1], (y + .5) / s.shape[0]])


def ring(n, R, seed):
    def f():
        return dict(o=tagname(horde.runestones(R, seed=seed, n=n), "r", "runes"), i={}, groups=[("", .022, 260 * n)], rules=[], still=True, far=70 * n, reach=(.05, .15))
    return f


def clod_():
    return dict(o=[horde.camp_clod(4.35, 1.3, 1)], i={}, groups=[("", .07, 3200)], rules=[], still=True, far=900, reach=(.12, .35))


MODELS = dict(raider=u_raider, goblin=u_goblin, runner=u_runner, potter=u_potter, labourer=u_labourer, shaman=u_shaman, tusker=u_tusker, great_hall=b_great_hall, war_tent=b_war_tent, spike_tower=b_spike_tower,
              runes_great_hall=ring(14, 4.85, 1), runes_war_tent=ring(12, 4.25, 5), runes_spike_tower=ring(9, 2.85, 7), runes_loot_pile=ring(10, 3.25, 9), runes_hex_totem=ring(8, 2.25, 11),
              vulture=u_vulture, drum=u_drum, loot_pile=b_loot_pile, hex_totem=b_hex_totem, boss=u_boss, boss_gate=u_boss_gate, boss_bolt=u_boss_bolt,
              chest_small=chest(horde2.chest_small, .01, (1300, 900, 900), far=900), chest_large=chest(horde2.chest_large, .014, (2000, 1300, 1300), far=1300), chest_legend=chest(horde2.chest_legend, .015, (2900, 2300, 1500), far=1900), orc_clod=clod_)
PAINTED_ON = re.compile(r"[._]riv|rope$|ropes|rings|nails|belt_|_teeth$|\.teeth$")     # too thin for the skin: only baked onto it


# ------------------------------------------------------------------ hair (as in convert.py)
def cpos(o):
    n = len(o.data.curves); P = np.zeros(len(o.data.points) * 3, f32); o.data.position_data.foreach_get("vector", P); return P.reshape(n, -1, 3)


def strands_mesh(o, thick=1.6, sides=3, most=6000):
    """hair curves -> thin tubes; fewer and thicker ones where there are very many"""
    P = cpos(o); n, m, _ = P.shape; rad = np.zeros(n * m, f32); o.data.attributes["radius"].data.foreach_get("value", rad); rnd = np.zeros(n, f32); o.data.attributes["rnd"].data.foreach_get("value", rnd)
    if n > most and "braids" not in o.name: k = np.random.default_rng(1).permutation(n)[:most]; thick *= math.sqrt(n / most) * .85; P, rnd, rad = P[k], rnd[k], rad.reshape(n, m)[k].ravel(); n = most
    T = np.gradient(P, axis=1); T /= np.maximum(np.linalg.norm(T, axis=2, keepdims=True), 1e-9); u = np.cross(T, V(.21, .13, 1.)); u /= np.maximum(np.linalg.norm(u, axis=2, keepdims=True), 1e-9); w = np.cross(T, u)
    a = np.arange(sides) / sides * 6.2832; r = rad.reshape(n, m, 1, 1) * thick
    X = P[:, :, None] + r * (np.cos(a)[None, None, :, None] * u[:, :, None] + np.sin(a)[None, None, :, None] * w[:, :, None])
    i, j, k = np.meshgrid(np.arange(n), np.arange(m - 1), np.arange(sides), indexing="ij"); i, j, k = i.ravel(), j.ravel(), k.ravel(); ix = lambda j, k: (i * m + j) * sides + k % sides
    q = mkmesh(o.name + "_m", X.reshape(-1, 3), np.stack([ix(j, k), ix(j, k + 1), ix(j + 1, k + 1), ix(j + 1, k)], 1), o.data.materials[0],
               {"ht": np.tile(np.repeat(np.linspace(0, 1, m), sides), n), "rnd": np.repeat(rnd, m * sides)}); q.matrix_world = o.matrix_world.copy(); return q


def locks(o, n, r, grow=1., seed=0, tip=.1):
    """n chunky locks that follow the hair: the solid shape of a mane, beard or fur"""
    P = cpos(o); rg = np.random.default_rng(seed); m = P.shape[1]; F = np.concatenate([P[:, 0], P[:, m * 2 // 3]], 1); pick = [int(rg.integers(len(P)))]; d = np.full(len(P), 1e9)
    for _ in range(n - 1): d = np.minimum(d, np.linalg.norm(F - F[pick[-1]], axis=1)); pick.append(int(d.argmax()))
    b = S(max(.011, r * .16)); mid = []; tt = []; who = []
    for i in pick:
        near = np.linalg.norm(F - F[i], axis=1).argsort()[:12]; Q = P[near].mean(0); Q = Q[0] + (Q - Q[0]) * grow; q = r * rg.uniform(.85, 1.2)
        b.tube(Q, [q * .8, q, q * .85, q * .5, q * tip], 9, k=.012); L = spl(Q, 9); mid.append(L); tt.append(np.linspace(0, 1, 9)); who.append(np.full(9, rg.random()))
    f = .06 / r; b.disp(lambda p: ridge(p, (22 * f, 22 * f, 7 * f), 2, 4) * .13 * r, "lk%g" % r); q = b.mesh(o.name + "_locks", o.data.materials[0])
    mid, tt, who = map(np.concatenate, (mid, tt, who)); T = KDTree(len(mid)); [T.insert(p, i) for i, p in enumerate(mid)]; T.balance(); at = np.array([T.find(p)[1] for p in grab(q.data)])
    for nm, x in (("ht", .02 + .98 * tt[at]), ("rnd", who[at])): q.data.attributes.new(nm, "FLOAT", "POINT").data.foreach_set("value", x.astype(f32))
    q.matrix_world = o.matrix_world.copy(); return q


def braids_low(o):
    P = cpos(o); n = P.shape[0] // 240; P = P[:n * 240].reshape(n, 240, -1, 3).mean(1); b = S(.011)
    for q in P: b.tube(q, [.046, .062, .06, .06, .035], 20, k=0)
    b.disp(lambda p: ridge(p, 20, 2, 2) * .008, "br"); q = b.mesh(o.name + "_low", o.data.materials[0]); q.matrix_world = o.matrix_world.copy(); return q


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


def as_few(obs):
    """Blender bakes the whole picture once for every detailed object, so: one object for all that share a place (materials look at local coordinates)"""
    by = {}; dg = bpy.context.evaluated_depsgraph_get()
    for o in obs: by.setdefault(tuple(np.round(np.array(o.matrix_world).ravel(), 5)), []).append(o)
    out = []
    for g in by.values():
        M = g[0].matrix_world.copy(); q = [link(bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg), "hi") for o in g]; j = join(q, "hi") if len(q) > 1 else q[0]; j.matrix_world = M; out.append(j)
    return out


def tri_count(me): me.calc_loop_triangles(); return len(me.loop_triangles)


def reduce(o, n):
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = min(1., n / max(1, tri_count(o.data))); m.use_collapse_triangulate = True; me = evaluated(o); o2 = link(me, o.name + "_r"); bpy.data.objects.remove(o); return o2


def fuse(obs, n, vox, name, thick=3.2):
    """many overlapping parts -> one closed skin of about n triangles"""
    parts_ = []
    for o in obs:
        sol = [m for m in o.modifiers if m.type == "SOLIDIFY"]; was = [m.thickness for m in sol]
        for m in sol: m.thickness = max(m.thickness, vox * thick)
        bpy.context.view_layer.update(); parts_.append(link(evaluated(o), "p"))
        for m, t in zip(sol, was): m.thickness = t
    j = join(parts_, name); j.data.materials.clear(); m = j.modifiers.new("r", "REMESH"); m.mode = "VOXEL"; m.voxel_size = vox; m.use_smooth_shade = True
    o = link(evaluated(j), name); bpy.data.objects.remove(j); return reduce(o, n)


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


# ------------------------------------------------------------------ baking (as in convert.py, and fire made of mixed shaders)
class Passes:
    def __init__(s, mats, slow=False):
        s.m = []
        for m in mats:
            t = m.node_tree; out = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL"); src = out.inputs[0].links[0].from_socket; b = src.node
            if b.type == "BSDF_HAIR_PRINCIPLED" and not slow:                         # the real hair shader makes a bake ten times slower
                q = t.nodes.new("ShaderNodeBsdfDiffuse"); l = b.inputs["Color"].links; t.links.new(l[0].from_socket, q.inputs[0]) if l else None; t.links.new(q.outputs[0], out.inputs[0]); src = q.outputs[0]; b = q
            if b.type == "MIX_SHADER": b = next(n for n in t.nodes if n.type == "EMISSION")
            s.m.append((t, out, src, b))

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
            else:
                c = t.nodes.new("ShaderNodeCombineColor"); hair_ = b.type != "BSDF_PRINCIPLED"; c.inputs[0].default_value = 0
                if lamp: feed(es, c.inputs[0], 0.)
                elif b.type == "EMISSION": c.inputs[0].default_value = 1
                feed(None if hair_ else g("Roughness"), c.inputs[1], .62); feed(None if hair_ else g("Metallic"), c.inputs[2], 0.); t.links.new(c.outputs[0], e.inputs[0])


def bake(high, low, size, reach, slow=False):
    sc = bpy.context.scene; sc.cycles.use_denoising = False; sc.cycles.device = "GPU" if os.environ.get("GPU") else "CPU"; R = {}; big = size * (1 if QUICK or size > 1024 else 2)
    mats_ = {m for o in high for m in o.data.materials if m}; P = Passes(mats_, slow); m = bpy.data.materials.new("lowm"); m.use_nodes = True; low.data.materials.clear(); low.data.materials.append(m)
    w = sc.world.node_tree; bg = w.nodes["Background"]; tc = w.nodes.new("ShaderNodeTexCoord"); sx = w.nodes.new("ShaderNodeSeparateXYZ"); mr = w.nodes.new("ShaderNodeMapRange"); w.links.new(tc.outputs["Generated"], sx.inputs[0]); w.links.new(sx.outputs[2], mr.inputs[0])
    for i, x in enumerate((-1, 1, .12, 1.5)): mr.inputs[i + 1].default_value = x
    w.links.new(mr.outputs[0], bg.inputs[1]); bg.inputs[0].default_value = (1, 1, 1, 1)
    for kind, typ, spp in (("col", "EMIT", 2), ("orm", "EMIT", 1), ("real", "NORMAL", 2), ("clay", "COMBINED", 24 if QUICK or big == size else 28)):
        spp *= 4 if slow else 1; P.on(kind); im = bpy.data.images.new("b_" + kind, big, big, alpha=True, float_buffer=True, is_data=True); im.generated_color = (0, 0, 0, 0); n = m.node_tree.nodes.new("ShaderNodeTexImage"); n.image = im; m.node_tree.nodes.active = n; sc.cycles.samples = spp
        only(high + [low], low); bpy.ops.object.bake(type=typ, use_selected_to_active=True, cage_extrusion=reach[0], max_ray_distance=reach[1], margin=12, margin_type="EXTEND", use_clear=True, normal_space="TANGENT")
        a = np.zeros(big * big * 4, f32); im.pixels.foreach_get(a); a = a.reshape(big, big, 4)
        if big != size: a = a.reshape(size, 2, size, 2, 4).mean((1, 3))
        R[kind] = a[..., :3]; bpy.data.images.remove(im); say("baked", kind)
    P.on("real"); return R


def sculpt(name):
    """design -> low mesh with textures; everything the second half needs goes to tools/orcs/bake"""
    d = MODELS[name](); say(name, "sculpted", len(d["o"])); size = d.get("size", 1024); groups = d["groups"]; H = d.get("hair", {}); sets = [[] for _ in groups]; cards = []
    for o in d["o"]:
        if d.get("cards") and re.search(d["cards"], o.name) and any(m.type == "SOLIDIFY" for m in o.modifiers): cards.append(o); continue
        gi = next((i for i in range(1, len(groups)) if re.search(groups[i][0], o.name)), 0); sets[gi].append(o)
    lows = []; high = []; kd = []; lab = []; names = []
    for (pat, vox, tris), g in zip(groups, sets):
        if not g: continue
        src = []; hi = []
        for o in g:
            if o.type == "CURVES":
                nm = o.name; hi.append(strands_mesh(o)); o.hide_render = True
                if "braids" in nm: src.append(braids_low(o)); hi.append(src[-1])
                else:
                    r = next((v for k, v in H.items() if re.search(k, nm)), None)
                    if r: l = locks(o, *r); hi.append(l); src.append(l)
            else:
                hi.append(o)
                if not PAINTED_ON.search(o.name): src.append(o)
        bpy.context.view_layer.update(); lo = fuse(src, tris, vox, name, d.get("thick", 3.2)); drop_small(lo); lows.append(lo); high.append(hi)
        for o in src:                                                    # which sculpted thing is where: decides the bones later
            v = grab(evaluated(o)); v = v[::max(1, len(v) // 5000)]; kd.append(v); lab += [len(names)] * len(v); names.append((len(lows) - 1, o.name))
    for o in cards:
        sm = [m for m in o.modifiers if m.type == "SUBSURF"]; was = [(m.levels, m.render_levels) for m in sm]
        for m in sm: m.levels = m.render_levels = 0
        bpy.context.view_layer.update(); c = link(evaluated(o), "card")
        for m, (a, b) in zip(sm, was): m.levels, m.render_levels = a, b
        v = grab(c.data); kd.append(v); lab += [len(names)] * len(v); names.append((len(lows), o.name)); lows.append(reduce(c, 300)); high.append([o])
    bpy.context.view_layer.update(); raw = [list(g) for g in high]; high = [as_few(g) for g in high]; bpy.context.view_layer.update()
    say("low", [tri_count(o.data) for o in lows]); off = [V(14. * i, 0, 0) for i in range(len(lows))]; part = np.concatenate([np.full(len(o.data.vertices), i) for i, o in enumerate(lows)])
    for i, (lo, hi) in enumerate(zip(lows, high)):
        for o in [lo] + hi + (raw[i] if COMPARE else []): o.matrix_world = Matrix.Translation(off[i].tolist()) @ o.matrix_world
    bpy.context.view_layer.update(); lo = join(lows, name); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); lo.data.polygons.foreach_set("use_smooth", np.ones(len(lo.data.polygons), bool))
    for a in list(lo.data.uv_layers): lo.data.uv_layers.remove(a)
    only([lo], lo); bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.smart_project(angle_limit=math.radians(78), island_margin=.0, area_weight=.3); bpy.ops.uv.average_islands_scale(); bpy.ops.uv.pack_islands(margin=.003, rotate=True); bpy.ops.object.mode_set(mode="OBJECT")
    hi = [o for g in high for o in g]
    if COMPARE:
        for what, l in (("slow", [o for g in raw for o in g]), ("fast", hi)):
            for o in bpy.data.objects: o.hide_render = o not in l and o is not lo
            np.savez(f"{WORK}/{name}_{what}.npz", **bake(l, lo, 512, d.get("reach", (.05, .13)), what == "slow")); say("saved", what)
        sys.exit()
    for o in bpy.data.objects: o.hide_render = o not in hi and o is not lo
    R = bake(hi, lo, size, d.get("reach", (.05, .13))); R["normal"] = R.pop("real"); np.savez(f"{WORK}/{name}.npz", **{k: x.astype(np.float16) for k, x in R.items()})
    X = grab(lo.data) - np.array([off[p] for p in part]); lab = np.array(lab); own = np.zeros(len(X), int); allkd = np.concatenate(kd)
    for p in range(len(lows)):                                           # nearest sculpted thing, within the same group
        ii = np.nonzero(np.array([names[l][0] for l in lab]) == p)[0]; T = KDTree(len(ii)); [T.insert(allkd[i], int(i)) for i in ii]; T.balance()
        for v in np.nonzero(part == p)[0]: own[v] = lab[T.find(X[v])[1]]
    me = lo.data; tri = np.zeros(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", tri); uv = np.zeros(len(me.loops) * 2, f32); me.uv_layers[0].data.foreach_get("uv", uv)
    j = {}; F = None
    if SEEN: j = {k: (np.array(v) if k == "hr" else V(v)) for k, v in SEEN[-1]["j"].items()}; f = SEEN[-1]["F"]; F = (f.o, f.R, f.s)
    pickle.dump(dict(X=X, tri=tri.reshape(-1, 3), uv=uv.reshape(-1, 2), own=own, names=[n for _, n in names], part=part, j=j, F=F, info={k: V(v) for k, v in d["i"].items()}, rules=d["rules"],
                     far=d.get("far", 1700), chunks=d.get("chunks", 0), ears=d.get("ears", False), still=d.get("still", False)), open(f"{WORK}/{name}.pkl", "wb")); say("saved", name)


# ------------------------------------------------------------------ weights
def seg_dist(X, a, b): ab = b - a; t = np.clip(((X - a) @ ab) / max(ab @ ab, 1e-9), 0, 1); return np.linalg.norm(X - a - t[:, None] * ab, axis=1)


def weights(d, rig):
    X, own, tri, B = d["X"], d["own"], d["tri"], rig.names; Id = {b: i for i, b in enumerate(B)}; n = len(X); W = np.zeros((n, len(B))); hard = np.zeros(n, bool)
    rules = d["rules"] + [(r"\.%s\." % k, v) for k, v in BIPED.items()]
    for l in np.unique(own):
        q = own == l; bones = next((v for k, v in rules if re.search(k, d["names"][l])), [B[0]]); bones = [b for b in bones if b in Id or b in rig.special]
        if len(bones) == 1:
            if bones[0] in rig.special:
                for b, w in rig.special[bones[0]](X[q]).items(): W[q, Id[b]] = w
            else: W[q, Id[bones[0]]] = 1
            continue
        D = np.stack([seg_dist(X[q], rig.seg[b][0], rig.seg[b][1]) - rig.seg[b][2] for b in bones], 1)
        w = np.exp(-(D - D.min(1, keepdims=True)) / rig.soft); W[np.ix_(q, [Id[b] for b in bones])] = w / w.sum(1, keepdims=True)
    e = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]); e = np.concatenate([e, e[:, ::-1]]); deg = np.maximum(np.bincount(e[:, 0], minlength=n), 1)[:, None]
    body = d["part"] == 0
    for _ in range(rig.smooth):                                          # joints bend softly
        A = np.zeros_like(W); np.add.at(A, e[:, 0], W[e[:, 1]]); W = np.where((body | rig.all_soft)[:, None], W * .4 + .6 * A / deg, W)
    if d["ears"]:                                                        # floppy: the further out, the more
        o, R, s = d["F"]; hb = Id[d["ears"] if isinstance(d["ears"], str) else "head"]; q = (X - o) @ R / s; hd = W[:, hb] > .9
        for b, sg in (("earL", 1), ("earR", -1)): k = np.clip((q[:, 0] * sg - .26) / .3, 0, 1) * hd * (q[:, 1] > -.12); W[:, Id[b]] += W[:, hb] * k; W[:, hb] *= 1 - k
    o = np.argsort(-W, 1); W[np.arange(n)[:, None], o[:, 3:]] = 0; return W / W.sum(1, keepdims=True)


def shatter(d, k):
    """a building that can fall down: cuts the skin into k lumps, each with its own bone"""
    X, tri = d["X"], d["tri"]; C = X[tri].mean(1); rg = np.random.default_rng(2); q = d["part"][tri[:, 0]] == 0; P = C[q] * (1, 1, .8); m = [P[rg.integers(len(P))]]; dd = np.full(len(P), 1e9)
    for _ in range(k - 1): dd = np.minimum(dd, np.linalg.norm(P - m[-1], axis=1)); m.append(P[dd.argmax()])
    m = np.array(m)
    for _ in range(12): a = np.linalg.norm(P[:, None] - m[None], axis=2).argmin(1); m = np.array([P[a == i].mean(0) if (a == i).any() else m[i] for i in range(k)])
    face = np.full(len(tri), -1); face[q] = a; key = {}; vX = []; vo = []; vp = []; vc = []; nt = np.zeros_like(tri)
    for f, t in enumerate(tri):
        for i, v in enumerate(t):
            c = face[f]; z = key.get((v, c))
            if z is None: z = key[(v, c)] = len(vX); vX.append(X[v]); vo.append(d["own"][v]); vp.append(d["part"][v]); vc.append(c)
            nt[f, i] = z
    d.update(X=np.array(vX), own=np.array(vo), part=np.array(vp), tri=nt); return np.array(vc), m / (1, 1, .8)


# ------------------------------------------------------------------ rig, clips, file
def smooth_normals(d, me, src):
    """lumps keep the round shading of the whole"""
    n0 = np.zeros(len(src.vertices) * 3, f32); src.vertices.foreach_get("normal", n0); T = KDTree(len(src.vertices)); [T.insert(v.co, i) for i, v in enumerate(src.vertices)]; T.balance(); n0 = n0.reshape(-1, 3)
    me.normals_split_custom_set_from_vertices([n0[T.find(v.co)[1]].tolist() for v in me.vertices])


def mesh_of(d, name):
    X = d["X"] * (-1, -1, 1); me = bpy.data.meshes.new(name); me.from_pydata(X.tolist(), [], d["tri"].tolist()); u = me.uv_layers.new(name="UVMap"); u.data.foreach_set("uv", d["uv"].ravel().astype(f32)); me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool)); me.update(); return me


def rigged(name):
    reset(); d = pickle.load(open(f"{WORK}/{name}.pkl", "rb"))
    if name == "boss":                                                     # the loaded stakes fly off: no face may tie them to their bow
        st = np.array([".stake_" in q for q in d["names"]])[d["own"][d["tri"]]].sum(1); ok = (st == 0) | (st == 3); say("cut loose", int((~ok).sum())); d["uv"] = d["uv"].reshape(-1, 3, 2)[ok].reshape(-1, 2); d["tri"] = d["tri"][ok]
    whole = mesh_of(d, "whole"); chunk = None
    if d["chunks"]: chunk, centres = shatter(d, d["chunks"]); d["chunk_at"] = centres
    me = mesh_of(d, "near"); assert len(me.polygons) == len(d["tri"])
    if chunk is not None: smooth_normals(d, me, whole)
    lo = link(me, "near"); out = [lo]
    if not d["still"]:
        rig = orc_anim.rig(name, d); W = weights(d, rig); B = rig.names
        if chunk is not None:
            for v, c in enumerate(chunk):
                if c >= 0 and "winglow" not in d["names"][d["own"][v]]: W[v] = 0; W[v, B.index("c%d" % c)] = 1
        for i, b in enumerate(B):
            vg = lo.vertex_groups.new(name=b)
            for k in np.nonzero(W[:, i] > .01)[0]: vg.add([int(k)], float(W[k, i]), "REPLACE")
    far = lo.copy(); far.data = lo.data.copy(); bpy.context.scene.collection.objects.link(far); far.name = "far"; only([far], far); m = far.modifiers.new("d", "DECIMATE"); m.ratio = min(1, d["far"] / tri_count(far.data))
    bpy.ops.object.modifier_apply(modifier="d"); out.append(far)
    if name == "boss":
        d["soot"] = soot(name)
        for s in (2, 3):
            q = worn(d, s); W2 = np.concatenate([W, W[q["again"]]]); m2 = link(mesh_of(q, "worn%d_near" % s), "worn%d_near" % s)
            for b in B: m2.vertex_groups.new(name=b)
            for i, b in enumerate(B):
                for k in np.nonzero(W2[:, i] > .01)[0]: m2.vertex_groups[i].add([int(k)], float(W2[k, i]), "REPLACE")
            m2.data.validate(verbose=True); f2 = m2.copy(); f2.data = m2.data.copy(); bpy.context.scene.collection.objects.link(f2); f2.name = "worn%d_far" % s; only([f2], f2); m = f2.modifiers.new("d", "DECIMATE"); m.ratio = 8000 / tri_count(f2.data); bpy.ops.object.modifier_apply(modifier="d"); out += [m2, f2]; say("worn", s, tri_count(m2.data), tri_count(f2.data))
    if not d["still"]: out.append(armature(out, rig, name))
    write_table(name, d, None if d["still"] else rig)
    only(out, out[-1]); bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", use_selection=True, export_format="GLB", export_animations=not d["still"], export_animation_mode="NLA_TRACKS", export_materials="NONE", export_yup=True, export_optimize_animation_size=False, export_force_sampling=True, export_influence_nb=4)
    say("DONE", name, "near", tri_count(lo.data), "far", tri_count(far.data), "bones", 0 if d["still"] else len(B))


def write_table(name, d, rig):
    """<name>.json: what the game must know (tools/MODELS.md)"""
    info = dict(getattr(rig, "info", {})); pts = {k: v for k, v in d["info"].items() if re.match("fire|smoke|ember|jar$|tip$|door|mouth|hexlight|skin$|glow|loot$", k)}
    if pts: info["points"] = {k: [round(float(x), 2) for x in (-v[0], v[2], v[1])] for k, v in pts.items()}
    assert rig is None or len(rig.names) <= 31, len(rig.names)
    with open(f"{OUT}/{name}.json", "w", newline="\n") as f: json.dump(info, f, indent="\t"); f.write("\n")


def armature(lows, rig, name):
    B = rig.names; Z = np.diag([-1., -1, 1, 1]); arm = bpy.data.armatures.new(name); ao_ = bpy.data.objects.new(name, arm); bpy.context.scene.collection.objects.link(ao_); only([ao_], ao_); bpy.ops.object.mode_set(mode="EDIT")
    for b in B: e = arm.edit_bones.new(b); p = V(rig.at[b]) * (-1, -1, 1); e.head = p; e.tail = p + V(0, 0, .12)
    bpy.ops.object.mode_set(mode="OBJECT"); rest = {b: np.array(arm.bones[b].matrix_local) for b in B}
    for o in lows: o.parent = ao_; o.modifiers.new("a", "ARMATURE").object = ao_
    ao_.animation_data_create()
    for clip, (loop, M) in rig.bake().items():
        act = bpy.data.actions.new(clip); ao_.animation_data.action = act
        for i, b in enumerate(B):
            pb = ao_.pose.bones[b]; pb.rotation_mode = "QUATERNION"; last = None
            for f in range(len(M)):
                X = Matrix((np.linalg.inv(rest[b]) @ Z @ M[f, i] @ Z @ rest[b]).tolist()); q = X.to_quaternion()
                if last is not None and q.dot(last) < 0: q.negate()
                last = q; pb.location = X.to_translation(); pb.rotation_quaternion = q; pb.keyframe_insert("location", frame=f); pb.keyframe_insert("rotation_quaternion", frame=f)
        t = ao_.animation_data.nla_tracks.new(); t.name = clip; t.strips.new(clip, 0, act); ao_.animation_data.action = None
    return ao_


if __name__ == "__main__":
    todo = sys.argv[sys.argv.index("--") + 1:]; again = todo[0] == "rig"
    for name in todo[again:]:
        if not again:
            reset(); sys.modules["mats"]._c.clear(); SEEN.clear(); PUSH[0] = 0; sculpt(name)
            subprocess.run(["python", ROOT + "/orc_paint.py", name], check=True, env={k: v for k, v in os.environ.items() if not k.startswith("PYTHON")})
        try: rigged(name)
        except Exception:                                                # the bake is saved: fix and run "rig"
            import traceback; traceback.print_exc(); say("FAILED", name)
