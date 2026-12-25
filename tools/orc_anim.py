"""Bones and clips of the orc models (tools/convert_orcs.py).

Two legs: the 15 bones and the key-pose solver of look_anim.py, plus loose things (ears, bag, rack ...) that drag behind by themselves.
Four legs: the tusker, with its own solver. Buildings: cloth and fire move; in `death` they break into lumps and fall down.
rig(name, saved design) -> .names .at (rest place of each bone) .seg .special (for the weights) .bake() -> name -> (loops, frames x bones x 4 x 4)
Blender space: forward -Y, up Z, metres. .info goes into <name>.json (tools/MODELS.md).
"""
import math
import re

import numpy as np

import look_anim as la
from look_anim import FPS, V, eul, nrm, track

LOOPS = ["idle", "walk", "work", "hop", "carry", "chop", "charge", "dive", "limp", "guard"]
SPRING6 = (5, .5)
TAU = 2 * math.pi
s_, c_ = math.sin, math.cos


def xf(R, pivot, pos=(0, 0, 0)): m = np.eye(4); m[:3, :3] = R; m[:3, 3] = V(pivot) + V(pos) - R @ V(pivot); return m
def at(M, p): return (M @ np.r_[p, 1])[:3]


def rotvec(v):
    a = np.linalg.norm(v)
    if a < 1e-6: return np.eye(3)
    x, y, z = v / a; K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]]); return np.eye(3) + s_(a) * K + (1 - c_(a)) * K @ K


def wave(f, n=17): return [(t, f(TAU * t)) for t in np.linspace(0, 1, n)]
def six(p=(0, 0, 0), r=(0, 0, 0)): return tuple(p) + tuple(r)
def on(c, **k): d = dict(c); d.update(k); return d
def size(c, k): return {n: ([(t, tuple(V(v) * k)) for t, v in q] if n in ("pel", "hL", "hR", "fL", "fR") else q) for n, q in c.items()}
def plus(q, add): return [(t, tuple(V(v) + V(add))) for t, v in q]


SCALE = dict(raider=.76, goblin=.86, runner=.82, potter=.77, labourer=.75, shaman=.79, tusker=.7, great_hall=.74, war_tent=.6, spike_tower=.72, vulture=.62, drum=.8, loot_pile=.62, hex_totem=.66, boss=.66, chest_small=1.35, chest_large=1.15, chest_legend=1.2)


class Rig:
    info = {}

    soft = .035; smooth = 3; special = {}; hide = {}; post = None; all_soft = False

    def drag(s, frames, loop):
        """loose things: a weight on a spring follows its place on the parent, and the thing turns towards it"""
        for b, (parent, piv, far, f, z, lim) in s.loose.items():
            i, p = s.names.index(b), s.names.index(parent); r = V(far) - V(piv); q = np.array([at(M[p], far) for M in frames]); w = TAU * f; x = q[0].copy(); v = x * 0; dt = 1 / FPS / 6
            for rep in range(3 if loop else 1):
                for k in range(len(frames)):
                    if k or rep:
                        a0 = q[k - 1] if k else q[-1]
                        for u in range(6): v = v + (w * w * (a0 + (q[k] - a0) * (u + 1) / 6 - x) - 2 * z * w * v) * dt; x = x + v * dt
                    P = frames[k][p]; d = P[:3, :3].T @ (x - q[k]); rv = np.cross(r, d) / (r @ r); n = np.linalg.norm(rv); m = math.radians(lim); rv = rv * (m * math.tanh(n / m) / max(n, 1e-9))
                    own = s.own[k].get(b, np.zeros(6)); frames[k][i] = P @ xf(eul(*own[3:]) @ rotvec(rv), piv, own[:3])

    def bake(s):
        out = {}
        for name, (sec, loop, ch) in s.clips.items():
            n = int(round(sec * FPS)); T = {c: track(k, n, loop, s.spring(c)) for c, k in ch.items()}; F = []; s.own = []
            for i in range(n + 1): v = {c: t[i] for c, t in T.items()}; s.own.append(v); F.append(s.pose(v))
            s.drag(F, loop)
            for b, (t0, t1) in s.hide.get(name, {}).items():             # out of sight: under the ground
                for i in range(n + 1):
                    if t0 <= i / n <= t1: F[i][s.names.index(b)] = xf(np.eye(3), (0, 0, 0), (0, 0, -7))
            if s.post: s.post(name, F, n)
            out[name] = (loop, np.array(F))
        return out


# ------------------------------------------------------------------ two legs
class Biped(Rig):
    def __init__(s, d, clips, stance, loose, ears=False, hide={}, post=None):
        j = s.j = {k: V(v) for k, v in d["j"].items() if k != "hr"}; o, R, k_ = d["F"]; F = lambda *p: V(o) + R @ (V(*p) * k_); s.loose = dict(loose); s.stance = stance; s.clips = clips; s.hide = hide; s.post = post
        if ears: s.loose.update(earL=("head", F(.26, .03, .1), F(.62, .1, .16), 3.6, .2, 55), earR=("head", F(-.26, .03, .1), F(-.62, .1, .16), 3.4, .2, 55))
        s.names = list(la.BONES) + list(s.loose); s.at = dict(pelvis=j["pel"], chest=j["che"], head=j["hd"])
        s.at.update({a + k: j[b + k] for k in "LR" for a, b in (("arm", "sh"), ("fore", "el"), ("hand", "ha"), ("thigh", "hp"), ("shin", "kn"), ("foot", "ft"))}); s.at.update({b: V(x[1]) for b, x in s.loose.items()})
        q = np.linalg.norm(j["shL"] - j["shR"]) / .94; c = lambda a, k: j[a + k]
        s.seg = dict(pelvis=(j["pel"], j["pel"] + V(0, 0, .01), .3 * q), chest=(j["che"] - V(0, 0, .02) * q, j["che"] + V(0, 0, .16) * q, .36 * q), head=(F(0, 0, -.05), F(0, .03, .15), .3 * k_))
        for k in "LR":
            s.seg["arm" + k] = (c("sh", k), c("el", k), .16 * q); s.seg["fore" + k] = (c("el", k), c("ha", k) + (c("el", k) - c("ha", k)) * .4, .14 * q); s.seg["hand" + k] = (c("ha", k), c("ha", k) + V(0, -.02, 0), .15 * q)
            s.seg["thigh" + k] = (c("hp", k), c("kn", k), .17 * q); s.seg["shin" + k] = (c("kn", k), c("ft", k) + V(0, 0, .1) * q, .13 * q); s.seg["foot" + k] = (c("ft", k), c("ft", k) + nrm(c("to", k)) * .2 * q, .12 * q)
        s.soft = .035 * q

    def spring(s, c): return la.SPRING.get(c, SPRING6)

    def pose(s, v): return list(la.solve(s.j, s.stance, {k: x for k, x in v.items() if len(x) == 3})) + [np.eye(4) for _ in s.loose]


ORC = la.clips("raider"); MAN = la.clips("footman")


def orc_walk(sec=.84, **st): return (sec, True, la.walk(dict(dict(stride=.31, lift=.17, roll=1.5, lean=13), **st)))


def raider(d):
    c = {k: ORC[k] for k in ("idle", "walk", "attack", "hit", "death")}
    return Biped(d, c, dict(pel=(0, 0, -.05), cr=(1, 0, 8), hr=(-23, 0, -8), hR=(-.08, .06, -.04), hRr=(-20, 0, 26), fL=(.03, -.1, 0), fR=(-.04, .12, 0)), {})


def goblin(d):
    K = .62; w = la.walk(dict(stride=.46, lift=.34, roll=1.7, lean=20)); w["pel"] = wave(lambda a: (-.05 * s_(a), -.04, -.04 - .13 * c_(2 * a + .4)), 13); w["hR"] = wave(lambda a: (-.04, .2 * c_(a) - .1, .1 * c_(2 * a) + .1), 13); w["hRr"] = wave(lambda a: (34 + 12 * c_(2 * a), 0, 0), 13); w["hL"] = wave(lambda a: (.08, -.3 * c_(a), .2 + .14 * s_(2 * a)), 13)
    idle = dict(pel=wave(lambda a: (.05 * s_(a), 0, -.07 - .035 * c_(4 * a))), cr=wave(lambda a: (8 + 4 * c_(4 * a), 0, 9 * s_(a))),
                hr=[(0, (0, 0, -8)), (.12, (-4, 0, 38)), (.3, (-6, 6, 40)), (.38, (4, 0, -34)), (.58, (0, -8, -38)), (.66, (-10, 0, 4)), (.85, (4, 10, 0)), (1, (0, 0, -8))],
                hL=wave(lambda a: (.05 * s_(4 * a), -.06, .07 + .05 * c_(4 * a))), hR=wave(lambda a: (0, 0, .05 * c_(4 * a + 1))), hRr=wave(lambda a: (5 * s_(4 * a), 0, 0)))
    foot = [(0, (0, -.22, 0)), (.24, (0, .32, 0)), (.42, (0, .38, .46)), (.62, (0, -.24, .62)), (.78, (0, -.44, .02)), (1, (0, -.22, 0))]
    hop = dict(pel=[(0, (0, -.02, -.22)), (.1, (0, -.03, -.3)), (.28, (0, -.12, .16)), (.5, (0, -.06, .72)), (.7, (0, 0, .2)), (.82, (0, .04, -.3)), (1, (0, -.02, -.22))], cr=[(0, (20, 0, 0)), (.12, (30, 0, 0)), (.3, (-2, 0, 0)), (.55, (6, 0, 0)), (.82, (34, 0, 0)), (1, (20, 0, 0))],
               hr=[(0, (-14, 0, 0)), (.3, (-20, 0, 0)), (.6, (6, 0, 0)), (.82, (-24, 0, 0)), (1, (-14, 0, 0))], fL=foot, fR=[(t, tuple(V(v) * (1, .9, .85))) for t, v in foot], fLr=[(0, (0, 0, 0)), (.24, (30, 0, 0)), (.45, (40, 0, 0)), (.7, (-16, 0, 0)), (1, (0, 0, 0))], fRr=[(0, (0, 0, 0)), (.24, (30, 0, 0)), (.45, (50, 0, 0)), (.7, (-16, 0, 0)), (1, (0, 0, 0))],
               hL=[(0, (.1, 0, 0)), (.3, (.2, .1, .3)), (.55, (.3, 0, .75)), (.82, (.1, 0, -.05)), (1, (.1, 0, 0))], hR=[(0, (0, 0, 0)), (.3, (-.1, .1, .2)), (.55, (-.2, .1, .6)), (.82, (0, 0, -.05)), (1, (0, 0, 0))], hRr=[(0, (24, 0, 0)), (.5, (10, 0, 0)), (.8, (40, 0, 0)), (1, (24, 0, 0))])
    att = dict(pel=[(0, (0, 0, 0)), (.26, (0, .3, -.24)), (.34, (0, .3, -.26)), (.48, (0, -.4, .5)), (.6, (0, -.74, -.12)), (.76, (0, -.62, -.08)), (1, (0, 0, 0))], pr=[(0, (0, 0, 0)), (.34, (-6, 0, -22)), (.6, (16, 0, 18)), (.78, (10, 0, 10)), (1, (0, 0, 0))],
               cr=[(0, (6, 0, 0)), (.34, (4, 0, -44)), (.5, (12, 0, 20)), (.6, (30, 0, 40)), (.78, (24, 0, 30)), (1, (6, 0, 0))], hr=[(0, (0, 0, 0)), (.34, (0, 0, 50)), (.6, (-36, 0, -40)), (.78, (-30, 0, -30)), (1, (0, 0, 0))],
               hR=[(0, (0, 0, 0)), (.3, (.0, .55, .5)), (.36, (.0, .6, .55)), (.5, (.16, -.2, .5)), (.58, (.3, -.85, .3)), (.76, (.28, -.7, .25)), (1, (0, 0, 0))], hRr=[(0, (0, 0, 0)), (.24, (84, 0, 0)), (.36, (92, 0, 0)), (.58, (76, 0, -26)), (.78, (74, 0, -20)), (1, (0, 0, 0))],
               hL=[(0, (0, 0, 0)), (.34, (-.1, -.6, .5)), (.58, (.3, .5, .6)), (.78, (.2, .3, .4)), (1, (0, 0, 0))], fL=[(0, (0, 0, 0)), (.34, (0, 0, 0)), (.48, (0, -.5, .6)), (.58, (0, -.95, 0)), (.8, (0, -.95, 0)), (.92, (0, -.4, .16)), (1, (0, 0, 0))], fR=[(0, (0, 0, 0)), (.36, (0, 0, 0)), (.5, (0, .1, .5)), (.62, (0, -.2, 0)), (.86, (0, -.2, 0)), (.94, (0, -.1, .1)), (1, (0, 0, 0))],
               fRr=[(0, (0, 0, 0)), (.36, (20, 0, 0)), (.5, (60, 0, 0)), (.64, (26, 0, 0)), (.85, (20, 0, 0)), (1, (0, 0, 0))], pan=[(0, six()), (.5, six()), (.62, six((0, 0, .16), (8, 0, 0))), (.74, six()), (1, six())])
    die = on(MAN["death"][2], pel=[(0, (0, 0, 0)), (.1, (0, .2, .3)), (.3, (0, .85, .75)), (.5, (0, 1.4, -.3)), (.6, (0, 1.55, -.1)), (.72, (0, 1.6, -.3)), (1, (0, 1.6, -.3))], pr=[(0, (0, 0, 0)), (.14, (-40, 0, -10)), (.34, (-140, 0, -16)), (.5, (-258, 0, -16)), (.62, (-250, 0, -16)), (.74, (-260, 0, -16)), (1, (-260, 0, -16))], hr=[(0, (0, 0, 0)), (.14, (-22, 0, 8)), (.4, (30, 0, 0)), (.54, (-50, 0, 0)), (.7, (-34, 0, 20)), (1, (-34, 0, 24))],
             fL=[(0, (0, 0, 0)), (.12, (0, 0, .1)), (.3, (.1, .9, 1.2)), (.5, (.1, 1.9, .15)), (.6, (.1, 2.0, .3)), (.74, (.1, 2.05, .06)), (1, (.1, 2.05, .06))], fR=[(0, (0, 0, 0)), (.12, (0, 0, .1)), (.3, (-.1, .8, 1.3)), (.5, (-.14, 1.85, .2)), (.62, (-.14, 1.95, .3)), (.76, (-.14, 2.0, .06)), (1, (-.14, 2.0, .06))], fLr=[(0, (0, 0, 0)), (.3, (-140, 0, 0)), (.5, (-280, 0, 14)), (1, (-280, 0, 14))], fRr=[(0, (0, 0, 0)), (.3, (-140, 0, 0)), (.5, (-284, 0, -14)), (1, (-284, 0, -14))],
             pan=[(0, six()), (.1, six()), (.4, six((0, 0, .5), (60, 0, 0))), (.6, six((.1, .1, .7), (150, 20, 0))), (.72, six((.1, .1, .62), (170, 20, 0))), (1, six((.1, .1, .62), (170, 20, 0)))])
    c = dict(idle=(2.6, True, size(idle, K)), walk=(.44, True, size(w, K)), hop=(.66, True, size(hop, K)), attack=(.86, False, size(att, K)), hit=(.36, False, size(on(MAN["hit"][2], pel=[(0, (0, 0, 0)), (.3, (0, .2, .16)), (.6, (0, .12, -.08)), (1, (0, 0, 0))]), K)), death=(1.25, False, size(die, K)))
    o, R, k = d["F"]; F = lambda *p: V(o) + R @ (V(*p) * k)
    return Biped(d, c, dict(pel=(0, 0, -.03), cr=(4, 0, 6), hr=(-14, 0, 0), hRr=(8, 0, 0)), dict(pan=("head", F(0, .1, .13), F(0, .08, .5), 5, .22, 16)), ears=True)


def runner(d):
    K = .62; w = la.walk(dict(stride=.44, lift=.26, roll=1.2, lean=12)); w["pel"] = wave(lambda a: (-.09 * s_(a), -.05, -.12 - .1 * c_(2 * a + .4)), 13); w["pr"] = wave(lambda a: (6, 9 * s_(a), 8 * c_(a)), 13); w["cr"] = wave(lambda a: (12 + 3 * c_(2 * a), -4 * s_(a), -7 * c_(a)), 13); w["hr"] = wave(lambda a: (-14 + 5 * c_(2 * a), 8 * s_(a), 14 * s_(a)), 13)
    for h in "LR": w["h" + h] = [(0, (0, 0, 0)), (1, (0, 0, 0))]; w["h%sr" % h] = [(0, (0, 0, 0)), (1, (0, 0, 0))]
    w["bag"] = wave(lambda a: six((0, 0, .06 * c_(2 * a - .9)), (3 * c_(2 * a - 1), 8 * s_(a - .7), 0)), 13)
    idle = dict(pel=wave(lambda a: (.05 * s_(a), 0, -.1 - .05 * c_(3 * a))), cr=wave(lambda a: (9 + 6 * c_(3 * a), 3 * s_(a), 0)), hr=[(0, (4, 0, 0)), (.2, (10, 0, 6)), (.34, (-8, 0, 42)), (.52, (-8, 6, 44)), (.62, (-6, 0, -40)), (.8, (-6, -6, -42)), (1, (4, 0, 0))], bag=wave(lambda a: six((0, 0, .02 * c_(3 * a - 1)), (2 * c_(3 * a - 1), 5 * s_(a - .5), 0))))
    att = dict(pel=[(0, (0, 0, 0)), (.34, (.06, .16, -.16)), (.52, (0, -.3, -.04)), (.7, (0, -.26, -.1)), (1, (0, 0, 0))], pr=[(0, (0, 0, 0)), (.36, (0, -6, -38)), (.54, (6, 8, 46)), (.7, (4, 4, 34)), (1, (0, 0, 0))], cr=[(0, (6, 0, 0)), (.36, (2, 0, -36)), (.54, (16, 0, 60)), (.7, (14, 0, 44)), (1, (6, 0, 0))],
               hr=[(0, (0, 0, 0)), (.36, (0, 0, 60)), (.54, (-10, 0, -60)), (.7, (-8, 0, -50)), (1, (0, 0, 0))], bag=[(0, six()), (.36, six((0, 0, 0), (0, 0, -20))), (.58, six((0, 0, .15), (0, 0, 40))), (.75, six((0, 0, 0), (0, 0, 16))), (1, six())])
    die = on(ORC["death"][2], hL=[(0, (0, 0, 0)), (.3, (.3, -.1, .3)), (.6, (.6, .1, .5)), (1, (.6, .1, .5))], hR=[(0, (0, 0, 0)), (.3, (-.3, -.1, .3)), (.6, (-.6, .1, .5)), (1, (-.6, .1, .5))], hLr=[(0, (0, 0, 0)), (1, (0, 0, 0))], hRr=[(0, (0, 0, 0)), (1, (0, 0, 0))],
             bag=[(0, six()), (.16, six((0, .1, .1), (-10, 0, 0))), (.6, six((0, -.1, .1), (0, 0, 0))), (.7, six((0, -.16, -.1), (0, 8, 0))), (.78, six((0, -.1, -.02), (0, 10, 0))), (.88, six((0, -.16, -.1), (0, 12, 0))), (1, six((0, -.16, -.1), (0, 12, 0)))])
    hit = on(MAN["hit"][2], hL=[(0, (0, 0, 0)), (1, (0, 0, 0))], hR=[(0, (0, 0, 0)), (1, (0, 0, 0))])
    c = dict(idle=(2.6, True, size(idle, K)), walk=(.46, True, size(w, K)), attack=(.8, False, size(att, K)), hit=(.4, False, size(hit, K)), death=(1.35, False, size(die, K)))
    return Biped(d, c, dict(pel=(0, 0, -.03), hr=(-12, 0, 0)), dict(bag=("chest", (0, .35, .55), d["info"]["bag"] + V(0, 0, .3), 2.6, .22, 24)), ears=True)


def potter(d):
    j = d["j"]; idle = on(ORC["idle"][2], hr=[(0, (0, 0, -6)), (.2, (4, 0, -34)), (.45, (4, 4, -36)), (.6, (-4, 0, 16)), (.85, (-2, 0, 14)), (1, (0, 0, -6))], hR=wave(lambda a: (0, 0, .035 * s_(a))), hRr=wave(lambda a: (0, 4 * s_(a), 0)))
    w = la.walk(dict(stride=.3, lift=.17, roll=1.3, lean=9)); w["hR"] = wave(lambda a: (0, .03 * c_(a), .035 * c_(2 * a) + .1), 13); w["hRr"] = [(0, (-8, 0, 0)), (1, (-8, 0, 0))]
    att = dict(pel=[(0, (0, 0, 0)), (.18, (0, .16, .0)), (.24, (0, .17, .02)), (.32, (0, -.26, -.12)), (.42, (0, -.22, -.1)), (.62, (0, .05, .0)), (1, (0, 0, 0))], pr=[(0, (0, 0, 0)), (.22, (-6, 0, -20)), (.33, (10, 0, 22)), (.44, (8, 0, 14)), (.64, (0, 0, -8)), (1, (0, 0, 0))],
               cr=[(0, (3, 0, 0)), (.22, (-20, -6, -36)), (.33, (28, 6, 36)), (.44, (20, 4, 24)), (.64, (-4, 0, -14)), (.8, (0, 0, -4)), (1, (3, 0, 0))], hr=[(0, (0, 0, 0)), (.22, (6, 0, 34)), (.33, (-20, 0, -30)), (.44, (-14, 0, -20)), (.64, (-6, 0, -30)), (.8, (0, 0, -20)), (1, (0, 0, 0))],
               hR=[(0, (0, 0, 0)), (.16, (.1, .3, .75)), (.24, (.16, .42, .86)), (.3, (.3, -.4, .85)), (.35, (.4, -.75, .1)), (.44, (.4, -.6, -.05)), (.58, (.3, .2, .8)), (.66, (.42, .52, .82)), (.72, (.4, .5, .9)), (.84, (.1, .05, .6)), (1, (0, 0, 0))],
               hRr=[(0, (0, 0, 0)), (.2, (-36, 0, 0)), (.25, (-44, 0, 0)), (.34, (70, 0, 10)), (.44, (60, 0, 10)), (.64, (-34, 0, 0)), (.8, (-20, 0, 0)), (1, (0, 0, 0))], hL=[(0, (0, 0, 0)), (.22, (-.1, -.4, .55)), (.34, (.2, .4, .1)), (.5, (.1, .2, .1)), (1, (0, 0, 0))],
               fL=[(0, (0, 0, 0)), (.16, (0, 0, 0)), (.26, (0, -.2, .24)), (.32, (0, -.32, 0)), (.5, (0, -.32, 0)), (.58, (0, -.14, .1)), (.66, (0, 0, 0)), (1, (0, 0, 0))], fRr=[(0, (0, 0, 0)), (.26, (0, 0, 0)), (.34, (26, 0, 0)), (.48, (18, 0, 0)), (.6, (0, 0, 0)), (1, (0, 0, 0))])

    def fly(name, F, n):
        i, h = r.names.index("jar"), r.names.index("handR"); k0 = int(.3 * n)
        for f, M in enumerate(F):
            M[i] = M[h].copy() if name != "attack" or f <= k0 or f / n >= .7 else F[k0][i].copy()
            if name == "attack" and k0 < f and f / n < .7: M[i][:3, 3] += V(0, -.55, .12) * (f - k0) if f - k0 < 3 else V(0, 0, -9)     # gone: the game's own burning jar flies from here
    die = on(ORC["death"][2])
    c = dict(idle=(2.2, True, idle), walk=(.86, True, w), attack=(1.7, False, att), hit=ORC["hit"], death=(1.6, False, die))
    r = Biped(d, c, dict(pel=(0, 0, -.05), cr=(2, 0, 0), hr=(-20, 0, -4), fL=(.03, -.08, 0), fR=(-.04, .1, 0)), dict(rack=("chest", (0, .32, 1.2), (0, .55, 2.0), 4, .25, 12), jar=("handR", j["haR"], d["info"]["jar"], 4, .3, 1)), post=fly); return r


def shaman(d):
    """shakes the staff, throws the fire of his other hand, or slams the staff for the big curse"""
    j = d["j"]; O = (0, 0, 0); f = lambda b, k=1.: wave(lambda a: six((.012 * s_(3 * a + b), .012 * c_(4 * a), 0), (7 * s_(4 * a + b) * k, 7 * c_(3 * a) * k, 0)))
    idle = on(ORC["idle"][2], hr=[(0, (0, 0, -6)), (.25, (4, 5, 16)), (.5, (-4, -5, 4)), (.75, (4, 5, -18)), (1, (0, 0, -6))], hR=wave(lambda a: (0, 0, .03 * abs(s_(2 * a)))), hRr=wave(lambda a: (3 * s_(2 * a), 0, 0)), hL=wave(lambda a: (0, 0, .05 * s_(a))), fire=f(0), palm=f(1))
    w = la.walk(dict(stride=.3, lift=.18, roll=1.7, lean=10)); w["hR"] = wave(lambda a: (0, .12 * c_(a), .07 * c_(2 * a) + .07), 13); w["hRr"] = wave(lambda a: (-8 * c_(a), 0, 0), 13); w["hL"] = wave(lambda a: (0, 0, .04 * c_(2 * a)), 13); w["fire"] = f(0, 1.6); w["palm"] = f(1, 1.6)
    att = dict(pel=[(0, O), (.3, (0, .14, -.05)), (.45, (0, -.22, -.08)), (.62, (0, -.18, -.06)), (1, O)], pr=[(0, O), (.3, (0, 0, 20)), (.45, (6, 0, -22)), (.62, (4, 0, -16)), (1, O)], cr=[(0, (3, 0, 0)), (.3, (-12, 0, 34)), (.45, (18, 0, -34)), (.62, (12, 0, -24)), (1, (3, 0, 0))], hr=[(0, O), (.3, (4, 0, -30)), (.45, (-14, 0, 30)), (.62, (-10, 0, 20)), (1, O)],
               hL=[(0, O), (.18, (.05, .3, .2)), (.3, (.1, .5, .55)), (.38, (-.1, -.2, .6)), (.45, (-.25, -.62, .3)), (.62, (-.22, -.5, .2)), (1, O)], hLr=[(0, O), (.3, (-30, 0, 0)), (.45, (50, 0, 0)), (.62, (40, 0, 0)), (1, O)], hR=[(0, O), (.3, (0, -.1, .12)), (.45, (-.05, .16, .06)), (1, O)], fR=[(0, O), (.3, O), (.4, (0, -.12, .16)), (.48, (0, -.24, 0)), (.74, (0, -.24, 0)), (.88, (0, -.1, .1)), (1, O)], fire=f(0, 2.), palm=[(0, six()), (.3, six((0, 0, .08))), (.44, six()), (1, six())])
    slam = dict(pel=[(0, O), (.36, (0, .06, .12)), (.5, (0, -.1, -.24)), (.7, (0, -.08, -.2)), (1, O)], cr=[(0, (3, 0, 0)), (.36, (-22, 0, 0)), (.5, (26, 0, 0)), (.7, (20, 0, 0)), (1, (3, 0, 0))], hr=[(0, O), (.36, (-20, 0, 0)), (.5, (-10, 0, 0)), (.7, (-16, 0, 0)), (1, O)], hR=[(0, O), (.34, (.12, .0, .8)), (.4, (.12, 0, .84)), (.5, (.2, -.26, .0)), (.7, (.2, -.24, .04)), (1, O)],
                hL=[(0, O), (.36, (.1, .1, .8)), (.5, (.3, -.1, .55)), (.7, (.3, -.1, .6)), (1, O)], hRr=[(0, O), (.36, (-10, 0, 0)), (.5, (4, 0, 0)), (1, O)], fire=[(0, six()), (.36, six((0, 0, .1), (0, 0, 0))), (.5, six((0, 0, -.05))), (.6, six((0, 0, .16))), (1, six())], palm=f(2, 2.))
    away = {"attack": dict(palm=(.45, .8)), "death": dict(palm=(.12, 1), fire=(.5, 1))}
    c = dict(idle=(2.6, True, idle), walk=(.86, True, w), attack=(1.2, False, att), cast=(1.3, False, slam), hit=ORC["hit"], death=(1.6, False, ORC["death"][2]))
    I = d["info"]; return Biped(d, c, dict(pel=(0, 0, -.05), cr=(2, 0, 0), hr=(-20, 0, -4), fL=(.03, -.08, 0), fR=(-.04, .1, 0)), dict(fire=("handR", I["fire"] - V(0, 0, .2), I["fire"] + V(0, 0, .2), 5, .25, 26), palm=("handL", I["ember"] - V(0, 0, .15), I["ember"] + V(0, 0, .1), 5, .25, 26)), hide=away)


def labourer(d):
    free = lambda ch, a=(.34, .06, -.55): on(ch, hL=plus(ch.get("hL", [(0, (0, 0, 0)), (1, (0, 0, 0))]), a), hLr=plus(ch.get("hLr", [(0, (0, 0, 0)), (1, (0, 0, 0))]), (50, 0, 20))); chop = on(ORC['attack'][2], hR=[(0, (0, 0, 0)), (.32, (.05, .34, 1.02)), (.42, (.1, .42, 1.1)), (.5, (.2, -.35, .72)), (.56, (.32, -.5, .2)), (.72, (.3, -.44, .14)), (1, (0, 0, 0))], hRr=[(0, (0, 0, 0)), (.32, (-52, 0, 0)), (.42, (-72, 0, 0)), (.5, (20, 0, 8)), (.56, (58, 0, 14)), (.72, (54, 0, 12)), (1, (0, 0, 0))])
    mine = dict(pel=[(0, (0, 0, -.04)), (.3, (0, .12, .05)), (.42, (0, .12, .06)), (.56, (0, -.16, -.2)), (.66, (0, -.13, -.17)), (.76, (0, -.15, -.18)), (1, (0, 0, -.04))], pr=[(0, (0, 0, 0)), (.42, (-6, 0, -10)), (.56, (12, 0, 10)), (.76, (12, 0, 8)), (1, (0, 0, 0))],
                cr=[(0, (6, 0, 0)), (.42, (-20, -6, -26)), (.56, (34, 5, 22)), (.66, (28, 3, 16)), (.76, (32, 3, 18)), (1, (6, 0, 0))], hr=[(0, (0, 0, 0)), (.42, (4, 0, 24)), (.56, (-22, 0, -14)), (.76, (-18, 0, -10)), (1, (0, 0, 0))],
                hR=[(0, (0, 0, .1)), (.3, (.05, .3, 1.0)), (.42, (.1, .4, 1.1)), (.52, (.24, -.4, .6)), (.57, (.36, -.5, .2)), (.66, (.34, -.45, .27)), (.76, (.36, -.49, .22)), (1, (0, 0, .1))], hRr=[(0, (-8, 0, 0)), (.3, (-50, 0, 0)), (.42, (-66, 0, 0)), (.52, (40, 0, 6)), (.57, (58, 0, 8)), (.66, (50, 0, 8)), (.76, (56, 0, 8)), (1, (-8, 0, 0))],
                hL=[(0, (0, -.05, .1)), (.42, (-.1, -.2, .5)), (.57, (.1, .1, .1)), (.76, (.1, .1, .1)), (1, (0, -.05, .1))])
    side = dict(pel=[(0, (0, 0, -.06)), (.34, (-.08, .08, -.08)), (.44, (-.08, .08, -.08)), (.56, (.1, -.14, -.12)), (.74, (.08, -.12, -.12)), (1, (0, 0, -.06))], pr=[(0, (0, 0, 0)), (.42, (0, 0, -24)), (.56, (6, 0, 26)), (.74, (6, 0, 22)), (1, (0, 0, 0))], cr=[(0, (6, 0, 0)), (.42, (2, -8, -50)), (.56, (14, 8, 40)), (.74, (12, 6, 34)), (1, (6, 0, 0))],
                hr=[(0, (0, 0, 0)), (.42, (0, 0, 54)), (.56, (-8, 0, -44)), (.74, (-6, 0, -38)), (1, (0, 0, 0))], hR=[(0, (0, 0, .2)), (.4, (-.1, .4, .62)), (.5, (.1, -.35, .5)), (.57, (.5, -.6, .3)), (.74, (.48, -.55, .3)), (1, (0, 0, .2))], hRr=[(0, (0, 0, 0)), (.4, (20, -50, 0)), (.5, (70, -20, 30)), (.57, (86, 0, 62)), (.66, (84, 0, 56)), (.74, (86, 0, 60)), (1, (0, 0, 0))], hL=[(0, (0, 0, .1)), (.42, (0, -.4, .4)), (.57, (.2, .3, .3)), (1, (0, 0, .1))])
    load = la.walk(dict(stride=.24, lift=.13, roll=1.9, lean=17)); load["hL"] = [(0, (0, 0, 0)), (1, (0, 0, 0))]; load["hLr"] = [(0, (0, 0, 0)), (1, (0, 0, 0))]; load["load_gold"] = load["load_wood"] = wave(lambda a: six((0, 0, .03 * c_(2 * a - .8)), (0, 5 * s_(a - .6), 0)), 13); wk = la.walk(dict(stride=.29, lift=.16, roll=1.4, lean=8)); wk["hL"] = wave(lambda a: (0, -.22 * c_(a), .05 * c_(2 * a)), 13)
    idle = on(ORC["idle"][2], hr=[(0, (0, 0, -5)), (.3, (6, 0, 20)), (.5, (-22, 0, 6)), (.62, (-26, 6, 0)), (.8, (8, 0, -8)), (1, (0, 0, -5))])                       # a big yawn
    c = dict(idle=(2.8, True, free(idle)), walk=(.84, True, free(wk)), carry=(.98, True, load), work=(1.15, True, free(mine)), chop=(1.0, True, free(side)), attack=(1.05, False, free({k: v for k, v in chop.items() if k not in ("hL", "hLr")})), hit=(.45, False, free(ORC["hit"][2])), death=(1.5, False, free(ORC["death"][2])))
    j = d["j"]; h, I = j["haR"], d["info"]; still = lambda far: ("handR", h, far, 5, .4, .01)
    r = Biped(d, c, dict(pel=(0, 0, -.05), cr=(1, 0, 0), hr=(-25, 0, 0), hR=(-.1, .04, 0), hRr=(-12, 0, 24), fL=(.03, -.06, 0), fR=(-.04, .08, 0)), dict(load_gold=("chest", V(.3, .1, 1.45), I["sack"], 3, .25, 20), load_wood=("chest", V(0, .2, 1.5), V(0, .7, 1.4), 4, .3, 10), pick=still(I["pick"]), axe=still(I["pick"])))
    r.more = dict(hide=dict(gold=["load_gold"], wood=["load_wood"], pick=["pick"], axe=["axe"])); return r


# ------------------------------------------------------------------ four legs
def ik(a0, b0, c0, a1, c1, pole):
    l1, l2 = np.linalg.norm(b0 - a0), np.linalg.norm(c0 - b0); d = c1 - a1; D = np.linalg.norm(d); D2 = np.clip(D, abs(l1 - l2) + .05, (l1 + l2) * .995); u = nrm(d); k = (l1 * l1 - l2 * l2 + D2 * D2) / (2 * D2); h = math.sqrt(max(l1 * l1 - k * k, 0)); p = nrm(pole - u * np.dot(pole, u)); b1 = a1 + u * k + p * h; c1 = a1 + u * D2
    n0 = nrm(np.cross(b0 - a0, c0 - b0)); n1 = nrm(np.cross(b1 - a1, c1 - b1)); out = []
    if n0 @ n1 < -.2: n1 = -n1
    for x0, y0, x1, y1 in ((a0, b0, a1, b1), (b0, c0, b1, c1)): m = np.eye(4); R = la.basis(y1 - x1, n1) @ la.basis(y0 - x0, n0).T; m[:3, :3] = R; m[:3, 3] = x1 - R @ x0; out.append(m)
    return out[0], out[1], c1


def gait(phase, S, up, duty, n=25, bend=30):
    q = []
    for t in np.linspace(0, 1, n):
        u = (t + phase) % 1
        if u < duty: k = u / duty; q.append((t, (0, -S + 2 * S * k, 0, 14 * max(0, k - .75) * 4, 0, 0)))
        else: k = (u - duty) / (1 - duty); e = k * k * (3 - 2 * k); q.append((t, (0, S - 2 * S * e, up * s_(math.pi * k) ** .8, bend * c_(math.pi * k * .8), 0, 0)))
    return q


class Tusker(Rig):
    soft = .09; smooth = 5
    LEGS = {"fl": (1, 0), "fr": (-1, 0), "bl": (1, 1), "br": (-1, 1)}

    def __init__(s, d, clips):
        I = d["info"]; r = {k: V(v) for k, v in d["j"].items() if k != "hr"}; s.clips = clips; s.names = ["body", "neck", "jaw", "tail", "flank", "howdah", "catapult", "banner"]; s.at = dict(body=V(0, .3, 1.7), neck=I["neck"], jaw=I["jaw"], tail=I["tail"], flank=V(0, .6, 2.6), howdah=V(0, .55, 2.5), catapult=I["catapult"], banner=V(-.8, 1.35, 4.98))
        s.par = dict(neck="body", jaw="neck", rbody="body", rhead="rbody", rarmL="rbody", rarmR="rbody", rforeL="rarmL", rforeR="rarmR"); s.leg = {}
        for q, (x, b) in s.LEGS.items():
            A = [V(x * .5, 1.3, 1.5), V(x * .68, 1.05, .82), V(x * .66, 1.38, .14)] if b else [V(x * .6, -.8, 1.55), V(x * .74, -.98, .85), V(x * .72, -.85, .14)]; s.leg[q] = A; s.names += [k + q for k in ("up_", "low_", "foot_")]; s.at.update({k + q: a for k, a in zip(("up_", "low_", "foot_"), A)})
        s.names += ["rbody", "rhead", "rarmL", "rforeL", "rarmR", "rforeR"]; s.at.update(rbody=r["pel"], rhead=r["che"] * .4 + r["hd"] * .6, rarmL=r["shL"], rforeL=r["elL"], rarmR=r["shR"], rforeR=r["elR"])
        s.loose = dict(tail=("body", s.at["tail"], V(.15, 2.45, 1.4), 1.6, .15, 40), flank=("body", s.at["flank"], V(0, .6, 1.6), 2.2, .2, 9), howdah=("body", s.at["howdah"], V(0, .55, 3.5), 2.6, .22, 7), catapult=("howdah", s.at["catapult"], V(0, 1.5, 4.6), 2.2, .16, 12), banner=("howdah", s.at["banner"], V(-.8, 1.3, 3.9), 1.5, .14, 35))
        s.seg = dict(body=(V(0, -.8, 1.9), V(0, 1.3, 1.6), .9), rbody=(r["pel"], r["che"], .4), rhead=(r["hd"], r["hd"] + V(0, 0, .05), .36), rarmL=(r["shL"], r["elL"], .17), rarmR=(r["shR"], r["elR"], .17), rforeL=(r["elL"], r["haL"], .17), rforeR=(r["elR"], r["haR"], .17))
        for q, A in s.leg.items(): s.seg["up_" + q] = (A[0], A[1], .36); s.seg["low_" + q] = (A[1], A[2] + V(0, 0, .16), .27); s.seg["foot_" + q] = (A[2], A[2] + V(0, -.12, 0), .24)

        def reins(X): k = np.clip((X[:, 1] + 3.4) / 1.7, 0, 1); return dict(neck=1 - k, rforeL=k)
        s.special = dict(reins=reins)

    def spring(s, c): return (0, 1) if c.startswith("foot") or c == "stick" else (4.5, .5) if c in ("body", "neck") else (6, .45)

    def pose(s, v):
        z = np.zeros(6); g = lambda k: v.get(k, z); M = {}; b = g("body"); M["body"] = xf(eul(*b[3:]), s.at["body"], b[:3]); k = v.get("stick", [0])[0]
        for n, p in s.par.items(): q = g(n); M[n] = M[p] @ xf(eul(*q[3:]), s.at[n], q[:3])
        for q, A in s.leg.items():
            f = g("foot_" + q); tg = (A[2] + f[:3]) * (1 - k) + at(M["body"], A[2] + f[:3]) * k; back = s.LEGS[q][1]; pole = M["body"][:3, :3] @ V(0, -1, 0)
            M["up_" + q], M["low_" + q], e = ik(A[0], A[1], A[2], at(M["body"], A[0]), tg, pole); R = eul(*f[3:]); R = (M["body"][:3, :3] @ R) if k > .5 else R; m = np.eye(4); m[:3, :3] = R; m[:3, 3] = e - R @ A[2]; M["foot_" + q] = m
        return [M.get(n, np.eye(4)) for n in s.names]


def tusker(d):
    six0 = six(); feet = lambda ph, *a, **k: {"foot_" + q: gait(p, *a, **k) for q, p in ph.items()}; hold = [(0, six0), (1, six0)]
    walk = dict(feet(dict(bl=0, fl=.78, br=.5, fr=.28), .4, .34, .62), body=wave(lambda a: six((.07 * s_(a), 0, -.05 - .07 * c_(2 * a)), (2.2 * s_(2 * a), 4 * s_(a), 3 * c_(a)))), neck=wave(lambda a: six((0, 0, 0), (5 + 6 * c_(2 * a - .8), 4 * s_(a - .5), 9 * c_(a - .4)))), jaw=wave(lambda a: six((0, 0, 0), (5 + 5 * c_(2 * a), 0, 0))),
                rbody=wave(lambda a: six((0, 0, .03 * c_(2 * a - 1)), (5 * c_(2 * a - 1.2), -6 * s_(a - .4), 0))), rhead=wave(lambda a: six((0, 0, 0), (4 * c_(2 * a - 2), 0, 12 * s_(a)))), rarmR=wave(lambda a: six((0, 0, 0), (8 * c_(2 * a - 1.6), 0, 0))))
    charge = dict(feet(dict(bl=0, br=.9, fl=.48, fr=.38), .72, .5, .42, bend=46), body=wave(lambda a: six((0, -.1, -.1 + .14 * s_(a + .6)), (4 + 8 * c_(a + .3), 2 * s_(a), 0))), neck=wave(lambda a: six((0, -.1, .12), (16 + 8 * c_(a - .8), 0, 4 * s_(a)))), jaw=wave(lambda a: six((0, 0, 0), (14, 0, 0))),
                  rbody=wave(lambda a: six((0, -.05, .09 * s_(a - .4)), (18 + 9 * c_(a - .8), 0, 0))), rhead=wave(lambda a: six((0, 0, 0), (-18 + 6 * c_(a - 1.6), 0, 0))), rarmR=wave(lambda a: six((0, 0, 0), (-60 + 34 * c_(a - 1), 0, 0))), rforeR=wave(lambda a: six((0, 0, 0), (-10 + 24 * c_(a - 1.7), 0, 0))))
    idle = dict(body=wave(lambda a: six((.05 * s_(a), 0, -.03 - .025 * c_(2 * a)), (.8 * c_(2 * a), 1.6 * s_(a), 0))), neck=[(0, six0), (.18, six((0, 0, 0), (12, 0, 14))), (.3, six((0, 0, 0), (16, 8, 18))), (.42, six((0, 0, 0), (-12, -6, 0))), (.52, six((0, 0, 0), (6, 4, -12))), (.75, six((0, 0, 0), (8, 0, -14))), (1, six0)], jaw=[(0, six0), (.36, six0), (.44, six((0, 0, 0), (22, 0, 0))), (.6, six((0, 0, 0), (4, 0, 0))), (1, six0)],
                foot_fr=[(0, six0), (.56, six0), (.64, six((0, .3, .3), (40, 0, 0))), (.7, six((0, -.2, .1), (0, 0, 0))), (.78, six((0, .3, .02), (20, 0, 0))), (.86, six((0, -.1, .16), (20, 0, 0))), (.92, six0), (1, six0)], rbody=wave(lambda a: six((0, 0, 0), (2 * c_(2 * a - .8), 2 * s_(a), 0))), rhead=[(0, six0), (.15, six((0, 0, 0), (0, 0, 28))), (.4, six((0, 0, 0), (0, 0, 24))), (.55, six((0, 0, 0), (0, 0, -30))), (.8, six((0, 0, 0), (0, 0, -26))), (1, six0)])
    gore = dict(body=[(0, six0), (.3, six((0, .4, -.22), (7, 0, 0))), (.38, six((0, .42, -.24), (8, 0, 0))), (.52, six((0, -.65, -.05), (-4, 0, 0))), (.62, six((0, -.55, .12), (-9, 0, 0))), (.78, six((0, -.3, -.06), (0, 0, 0))), (1, six0)], neck=[(0, six0), (.3, six((0, 0, .1), (17, 0, 0))), (.4, six((0, 0, .1), (19, 0, 0))), (.5, six((0, -.1, .05), (14, 0, 0))), (.6, six((0, 0, 0), (-44, 10, 14))), (.72, six((0, 0, 0), (-26, 4, 6))), (1, six0)],
                jaw=[(0, six0), (.5, six0), (.6, six((0, 0, 0), (30, 0, 0))), (.8, six((0, 0, 0), (8, 0, 0))), (1, six0)], foot_fl=[(0, six0), (.38, six0), (.46, six((0, -.3, .4), (30, 0, 0))), (.53, six((0, -.6, 0))), (.78, six((0, -.6, 0))), (.88, six((0, -.25, .2), (20, 0, 0))), (.96, six0), (1, six0)], foot_br=[(0, six0), (.42, six0), (.5, six((0, -.2, .25), (30, 0, 0))), (.57, six((0, -.4, 0))), (.84, six((0, -.4, 0))), (.92, six((0, -.2, .15))), (1, six0)],
                rbody=[(0, six0), (.36, six((0, 0, 0), (16, 0, 0))), (.6, six((0, .05, .12), (-26, 0, 0))), (.75, six((0, 0, 0), (8, 0, 0))), (1, six0)], rarmR=[(0, six0), (.36, six((0, 0, 0), (-50, 0, 0))), (.56, six((0, 0, 0), (50, 0, 0))), (.75, six((0, 0, 0), (30, 0, 0))), (1, six0)])
    up = [(0, six0), (.16, six0), (.34, six((0, -.35, 1.15), (46, 0, 0))), (.44, six((0, -.3, 1.25), (50, 0, 0))), (.53, six((0, -.25, 0))), (.85, six((0, -.25, 0))), (.92, six((0, -.1, .12))), (1, six0)]
    stomp = dict(body=[(0, six0), (.14, six((0, .1, -.22), (4, 0, 0))), (.36, six((0, .28, .5), (-27, 0, 0))), (.44, six((0, .28, .54), (-29, 0, 0))), (.54, six((0, -.1, -.34), (9, 0, 0))), (.62, six((0, -.06, -.12), (2, 0, 0))), (.72, six((0, -.05, -.18), (4, 0, 0))), (1, six0)], neck=[(0, six0), (.38, six((0, 0, 0), (-16, 0, 0))), (.55, six((0, 0, .12), (12, 0, 0))), (.7, six((0, 0, 0), (6, 0, 0))), (1, six0)], jaw=[(0, six0), (.3, six((0, 0, 0), (32, 0, 0))), (.5, six((0, 0, 0), (32, 0, 0))), (.6, six((0, 0, 0), (0, 0, 0))), (1, six0)],
                 foot_fl=up, foot_fr=[(t, tuple(V(v) * (1, 1, .85, 1, 1, 1))) for t, v in up], rbody=[(0, six0), (.38, six((0, 0, 0), (24, 0, 0))), (.56, six((0, 0, .1), (-20, 0, 0))), (.64, six((0, 0, .22), (6, 0, 0))), (.76, six((0, 0, 0), (12, 0, 0))), (1, six0)], rarmR=[(0, six0), (.4, six((0, 0, 0), (-70, 0, 0))), (.55, six((0, 0, 0), (40, 0, 0))), (1, six0)])
    shout = dict(body=idle["body"], neck=[(0, six0), (.3, six((0, 0, 0), (-14, 0, 16))), (.5, six((0, 0, 0), (-18, 0, -16))), (.7, six((0, 0, 0), (-10, 0, 10))), (1, six0)], jaw=[(0, six0), (.25, six((0, 0, 0), (26, 0, 0))), (.7, six((0, 0, 0), (26, 0, 0))), (1, six0)],
                 rbody=[(0, six0), (.12, six((0, 0, -.05), (14, 0, 0))), (.26, six((0, 0, .2), (-16, 0, -10))), (.42, six((0, 0, .14), (-10, 0, 10))), (.56, six((0, 0, .2), (-16, 0, -10))), (.72, six((0, 0, .14), (-10, 0, 8))), (1, six0)], rhead=[(0, six0), (.26, six((0, 0, 0), (-26, 0, 14))), (.7, six((0, 0, 0), (-26, 0, -14))), (1, six0)], rarmR=[(0, six0), (.24, six((0, 0, .05), (-80, 0, 0))), (.36, six((0, 0, 0), (-36, 0, 0))), (.48, six((0, 0, .05), (-80, 0, 0))), (.6, six((0, 0, 0), (-36, 0, 0))), (.72, six((0, 0, .05), (-80, 0, 0))), (1, six0)])
    hit = dict(body=[(0, six0), (.25, six((.06, .2, -.12), (-4, 5, 0))), (1, six0)], neck=[(0, six0), (.25, six((0, 0, 0), (-20, 10, 18))), (1, six0)], jaw=[(0, six0), (.25, six((0, 0, 0), (26, 0, 0))), (1, six0)], rbody=[(0, six0), (.3, six((0, 0, .05), (-20, 8, 0))), (1, six0)])
    fold = lambda x: [(0, six0), (.14, six0), (.26, six((0, .5, .12), (60, 0, 0))), (.44, six((x * .1, .5, .3), (70, 0, 0))), (.64, six((x * .1, .2, .55), (50, 0, 0))), (1, six((x * .1, .1, .5), (44, 0, 0)))]
    die = dict(body=[(0, six0), (.1, six((0, .15, .06), (-7, 0, 0))), (.27, six((0, -.3, -.62), (17, -3, 0))), (.4, six((.05, -.3, -.62), (15, 4, 0))), (.6, six((.7, -.2, -.58), (4, 76, 4))), (.68, six((.72, -.2, -.5), (4, 70, 4))), (.76, six((.72, -.2, -.6), (4, 78, 4))), (1, six((.72, -.2, -.6), (4, 78, 4)))], neck=[(0, six0), (.1, six((0, 0, 0), (-34, 0, 14))), (.28, six((0, 0, .1), (-12, 0, 0))), (.45, six((0, 0, 0), (-16, 0, 10))), (.64, six((0, 0, 0), (6, 6, -14))), (1, six((0, 0, 0), (8, 6, -12)))],
               jaw=[(0, six0), (.12, six((0, 0, 0), (34, 0, 0))), (.6, six((0, 0, 0), (30, 0, 0))), (1, six((0, 0, 0), (16, 0, 0)))], stick=[(0, (0,)), (.42, (0,)), (.58, (1,)), (1, (1,))], foot_fl=fold(1), foot_fr=fold(-1), foot_bl=[(0, six0), (.4, six0), (.62, six((0, .25, .3), (30, 0, 0))), (1, six((0, .2, .2), (24, 0, 0)))], foot_br=[(0, six0), (.4, six0), (.62, six((0, -.1, .35), (10, 0, 0))), (1, six((0, 0, .2), (14, 0, 0)))],
               rbody=[(0, six0), (.12, six((0, 0, .1), (-24, 0, 0))), (.3, six((0, -.1, .1), (26, 0, 0))), (.44, six((0, 0, .1), (-10, -20, 0))), (.6, six((-.2, -.7, .3), (20, 20, 30))), (1, six((-.3, -.8, .3), (24, 24, 40)))], rarmR=[(0, six0), (.4, six((0, 0, 0), (-70, 0, 0))), (.66, six((0, 0, 0), (-20, 30, 0))), (1, six((0, 0, 0), (-10, 30, 0)))], rhead=[(0, six0), (.4, six((0, 0, 0), (-20, 0, 0))), (.66, six((0, 0, 0), (14, 0, 20))), (1, six((0, 0, 0), (18, 0, 24)))])
    fire = dict(body=[(0, six0), (.3, six((0, 0, -.06), (2, 0, 0))), (.42, six((0, .12, -.14), (-3, 0, 0))), (.6, six((0, 0, 0), (1, 0, 0))), (1, six0)], neck=[(0, six0), (.42, six((0, 0, 0), (12, 0, 0))), (1, six0)], catapult=[(0, six0), (.18, six((0, 0, 0), (-8, 0, 0))), (.28, six((0, 0, 0), (-8, 0, 0))), (.38, six((0, 0, 0), (62, 0, 0))), (.5, six((0, 0, 0), (56, 0, 0))), (.92, six0), (1, six0)],
                rbody=[(0, six0), (.25, six((0, 0, .05), (-8, 0, 0))), (.4, six((0, -.1, -.05), (26, 0, 0))), (.6, six((0, 0, 0), (8, 0, 0))), (1, six0)], rarmR=[(0, six0), (.25, six((0, 0, 0), (-70, 0, 0))), (.38, six((0, 0, 0), (20, 0, 0))), (1, six0)])
    return Tusker(d, dict(fire=(1.3, False, fire), idle=(3.6, True, idle), walk=(1.3, True, walk), charge=(.6, True, charge), attack=(1.3, False, gore), stomp=(1.6, False, stomp), shout=(1.7, False, shout), hit=(.5, False, hit), death=(2.3, False, die)))


# ------------------------------------------------------------------ anything else that is made of parts
class Parts(Rig):
    """bones: name -> (parent, turning point). A channel is six numbers of a bone: way and turn about that point. legs: name -> hip, knee, ankle"""
    def __init__(s, clips, bones, seg={}, loose={}, legs={}, special={}, hide={}, soft=.05, smooth=3, spring=(6, .5), stiff=(), more={}):
        s.clips = clips; s.par = {b: p for b, (p, _) in bones.items()}; s.legs = legs; s.loose = dict(loose); s.special = special; s.hide = hide; s.soft = soft; s.smooth = smooth; s.sp = spring; s.stiff = stiff; s.more = more; s.seg = dict(seg)
        s.at = {b: V(a) for b, (_, a) in bones.items()}; s.at.update({b: V(x[1]) for b, x in loose.items()})
        for q, A in legs.items(): s.at["leg_" + q] = A[0]; s.at["shin_" + q] = A[1]
        s.names = list(s.at)

    def spring(s, c): return (0, 1) if c.startswith("foot_") or c == "fold" or c in s.stiff else s.sp

    def pose(s, v):
        z = np.zeros(6); M = {}
        for b, p in s.par.items(): q = v.get(b, z); m = xf(eul(*q[3:]), s.at[b], q[:3]); M[b] = M[p] @ m if p else m
        fold = v.get("fold", [0])[0]; Bd = M[s.names[0]]
        for q, (h, k, a) in s.legs.items():                              # a pillar of a leg: the shin stays nearly upright, the thigh reaches for the knee
            f = v.get("foot_" + q, z); hip = at(Bd, h); _, low, _ = ik(h, k, a, hip, a + f[:3], V(0, -1, 0) + V(h[0], 0, 0) * .25 * (1 + 2 * fold)); R = low[:3, :3]; w = math.acos(np.clip((np.trace(R) - 1) / 2, -1, 1)); ax = V(R[2, 1] - R[1, 2], R[0, 2] - R[2, 0], R[1, 0] - R[0, 1])
            R = eul(*f[3:]) @ rotvec(nrm(ax) * w * (.35 + .5 * fold)); m = xf(R, a, f[:3]); M["shin_" + q] = m; kn = at(m, k); d0 = Bd[:3, :3] @ (k - h); d1 = kn - hip; c = np.cross(nrm(d0), nrm(d1)); n = np.linalg.norm(c)
            T = np.eye(4); T[:3, :3] = rotvec(c / max(n, 1e-9) * math.atan2(n, nrm(d0) @ nrm(d1))) @ Bd[:3, :3]; T[:3, 3] = hip - T[:3, :3] @ h; M["leg_" + q] = T
        return [M.get(n, np.eye(4)) for n in s.names]


def K(*rows): return [(r[0], six(*r[1:])) for r in rows]


O3 = (0, 0, 0)


def vulture(d):
    I = d["info"]; j = d["j"]; o, R, k_ = d["F"]; F = lambda *p: V(o) + R @ (V(*p) * k_)
    B = dict(body=(None, (0, .1, 1.45)), neck=("body", I["neck"]), head=("neck", I["head"]), jaw=("head", I["jaw"]), wingL=("body", I["wing_l"]), wingR=("body", I["wing_r"]), tipL=("wingL", I["wingtip_l"]), tipR=("wingR", I["wingtip_r"]), legL=("body", I["leg_l"]), legR=("body", I["leg_r"]),
             rbody=("body", (0, .08, 1.95)), rhead=("rbody", I["rider_head"]), rarmL=("rbody", j["shL"]), rforeL=("rarmL", j["elL"]), rarmR=("rbody", j["shR"]), rforeR=("rarmR", j["elR"]))
    loose = dict(tail=("body", I["tail"], I["tail"] + V(0, .9, 0), 2.4, .3, 22), jar=("body", I["jar"] + V(0, .05, .35), I["jar"] - V(0, 0, .15), 1.7, .16, 34), earL=("rhead", F(.26, .03, .1), F(.62, .1, .16), 3.6, .2, 60), earR=("rhead", F(-.26, .03, .1), F(-.62, .1, .16), 3.4, .2, 60))
    seg = dict(body=(V(0, .4, 1.5), V(0, -.55, 1.6), .3), neck=(V(0, -1., 1.6), V(0, -1.3, 1.75), .1), head=(V(0, -1.55, 2.), V(0, -1.75, 2.1), .15))
    for s, x in (("L", 1), ("R", -1)): w, t = V(I["wing_" + s.lower()]), V(I["wingtip_" + s.lower()]); seg["wing" + s] = (w, t + (w - t) * .06, 0); seg["tip" + s] = (t + (t - w) * .06, t + V(x * 1.1, .5, .2), 0); seg["rarm" + s] = (j["sh" + s], j["el" + s], .05); seg["rfore" + s] = (j["el" + s], j["ha" + s], .05)

    def beat(up, tip, base=0., tb=0., amp=lambda t: 1., n=1, sweep=0., N=49):
        q = {b: [] for b in ("wingL", "wingR", "tipL", "tipR")}
        for t in np.linspace(0, 1, N):
            a = TAU * n * t; e = amp(t); u = base + up * e * (c_(a) + .18 * c_(2 * a)); w = tb + tip * e * c_(a - 1.15); y = sweep + 7 * e * s_(a)
            for s, x in (("L", 1), ("R", -1)): q["wing" + s].append((t, six(O3, (5 * e * s_(a), -x * u, -x * y)))); q["tip" + s].append((t, six(O3, (0, -x * w, -x * max(0., -c_(a - .6)) * 9 * e))))
        return q
    amp = lambda t: float(np.clip(min(t / .06 + .12, (.8 - t) / .1), .12, 1))                                                                # three beats, then it glides
    N = np.linspace(0, 1, 49); lift = [(t, six((.05 * s_(TAU * t), 0, -.15 * amp(t) * c_(TAU * 4 * t - 2.2)), (3 * amp(t) * s_(TAU * 4 * t), 4 * s_(TAU * t), 0))) for t in N]
    idle = dict(beat(34, 26, 5, 0, amp, 4), body=lift, neck=[(t, six(O3, (-4 * amp(t) * s_(TAU * 4 * t - .5), 0, 14 * s_(TAU * t)))) for t in N], head=[(t, six(O3, (-4 * amp(t) * s_(TAU * 4 * t - .9), 0, 16 * s_(TAU * t)))) for t in N], jaw=K((0, O3), (.78, O3), (.84, O3, (18, 0, 0)), (.92, O3, (4, 0, 0)), (1, O3)), legL=[(t, six(O3, (12 + 5 * amp(t) * s_(TAU * 4 * t - 1), 0, 0))) for t in N], legR=[(t, six(O3, (12 + 5 * amp(t) * s_(TAU * 4 * t - 1.3), 0, 0))) for t in N],
                rbody=[(t, six((0, 0, .03 * amp(t) * c_(TAU * 4 * t)), (6 + 6 * amp(t) * s_(TAU * 4 * t - 1.4), 0, 0))) for t in N], rhead=[(t, six(O3, (-4 - 5 * amp(t) * s_(TAU * 4 * t - 2.2), 0, 26 * s_(TAU * t + 1)))) for t in N], rarmR=[(t, six(O3, (-8 + 8 * amp(t) * s_(TAU * 4 * t - 2), 0, 0))) for t in N])
    dive = dict(beat(5, 7, 34, 14, n=3, sweep=16), body=wave(lambda a: six((0, 0, .03 * s_(3 * a)), (27 + 2 * s_(2 * a), 3 * s_(a), 0)), 25), neck=wave(lambda a: six(O3, (-10, 0, 3 * s_(2 * a))), 25), head=wave(lambda a: six(O3, (-8, 0, 0)), 25), jaw=wave(lambda a: six(O3, (24 + 4 * s_(3 * a), 0, 0)), 25), rbody=wave(lambda a: six((0, -.03, 0), (14, 0, 0)), 25), rhead=wave(lambda a: six(O3, (-18, 0, 5 * s_(2 * a))), 25), rarmR=wave(lambda a: six(O3, (-34 + 5 * s_(3 * a), 0, 0)), 25), legL=wave(lambda a: six(O3, (34, 0, 0)), 25), legR=wave(lambda a: six(O3, (34, 0, 0)), 25))
    w = lambda *r: {n: [(t, six(O3, (0, x * (-u if "wing" in n else -v), -x * y))) for t, u, v, y in r] for n, x in (("wingL", 1), ("wingR", -1), ("tipL", 1), ("tipR", -1))}
    att = dict(w((0, 0, 0, 0), (.2, 44, 20, 8), (.36, 38, 12, 24), (.5, -26, -22, 0), (.62, 40, 26, 0), (.78, -20, -14, 0), (1, 0, 0, 0)), body=K((0, O3), (.2, (0, .1, .22), (-14, 0, 0)), (.38, (0, -.35, -.3), (30, 0, 0)), (.52, (0, -.3, .1), (-6, 0, 0)), (.7, (0, -.05, .25), (-14, 0, 0)), (1, O3)), neck=K((0, O3), (.2, O3, (-20, 0, 0)), (.4, O3, (22, 0, 0)), (.6, O3, (-14, 0, 0)), (1, O3)), jaw=K((0, O3), (.14, O3, (30, 0, 0)), (.44, O3, (34, 0, 0)), (.6, O3), (1, O3)),
               legL=K((0, O3, (12, 0, 0)), (.25, O3, (34, 0, 0)), (.42, O3, (-46, 0, 0)), (.6, O3, (-10, 0, 0)), (1, O3, (12, 0, 0))), legR=K((0, O3, (12, 0, 0)), (.25, O3, (34, 0, 0)), (.42, O3, (-46, 0, 0)), (.6, O3, (-10, 0, 0)), (1, O3, (12, 0, 0))), jar=K((0, O3), (.36, O3), (.42, (0, -.5, -.2)), (1, O3)), rbody=K((0, O3), (.2, O3, (-14, 0, 0)), (.42, O3, (24, 0, 0)), (.65, O3, (-6, 0, 0)), (1, O3)), rarmR=K((0, O3), (.2, O3, (-70, 0, 0)), (.42, O3, (30, 0, 0)), (1, O3)))
    hit = dict(w((0, 0, 0, 0), (.3, 34, 30, 10), (.65, -12, -10, 0), (1, 0, 0, 0)), body=K((0, O3), (.3, (.05, .15, -.14), (-8, 12, 0)), (1, O3)), neck=K((0, O3), (.3, O3, (-24, 0, 20)), (1, O3)), jaw=K((0, O3), (.25, O3, (34, 0, 0)), (1, O3)), rbody=K((0, O3), (.3, (0, 0, .08), (-16, 8, 0)), (1, O3)))
    die = dict(w((0, 0, 0, 0), (.14, 50, 40, 20), (.36, 62, 30, 20), (.46, 10, -8, 0), (.58, -4, -10, 0), (.68, -12, -8, 0), (1, -12, -8, 0)), body=K((0, O3), (.14, (0, 0, .15), (-24, 10, 0)), (.4, (0, 0, -.55), (44, 24, 0)), (.47, (0, -.1, -.95), (12, 10, 0)), (.55, (0, -.25, -.72), (4, 6, 0)), (.64, (0, -.35, -.98), (8, 8, 0)), (1, (0, -.35, -1.), (8, 8, 0))), neck=K((0, O3), (.14, O3, (-30, 0, 20)), (.44, O3, (-20, 0, 0)), (.6, O3, (26, 0, 20)), (1, O3, (30, 0, 26))), head=K((0, O3), (.45, O3, (-20, 0, 0)), (.62, O3, (10, 0, 14)), (1, O3, (12, 0, 20))),
               jaw=K((0, O3), (.12, O3, (36, 0, 0)), (.6, O3, (30, 0, 0)), (1, O3, (14, 0, 0))), legL=K((0, O3), (.4, O3, (80, 0, 0)), (1, O3, (84, 20, 0))), legR=K((0, O3), (.4, O3, (80, 0, 0)), (1, O3, (84, -20, 0))), rbody=K((0, O3), (.16, (0, 0, .12), (-30, 0, 0)), (.42, (0, -.1, .3), (20, 0, 0)), (.56, (.5, -1.2, .5), (150, 0, 30)), (.68, (.8, -1.9, -.55), (262, 0, 40)), (.76, (.8, -2., -.4), (256, 0, 40)), (.84, (.8, -2., -.62), (264, 0, 40)), (1, (.8, -2., -.62), (264, 0, 40))), rarmR=K((0, O3), (.2, O3, (-90, 0, 0)), (.6, O3, (-120, 0, 0)), (1, O3, (-110, 0, 0))), rarmL=K((0, O3), (.2, O3, (-90, 0, 0)), (1, O3, (-100, 0, 0))))
    e = lambda X: dict(rforeL=np.clip((X[:, 1] + 1.6) / 1.1, 0, 1), head=1 - np.clip((X[:, 1] + 1.6) / 1.1, 0, 1))
    r = Parts(dict(idle=(2.9, True, idle), dive=(1.1, True, dive), attack=(1.15, False, att), hit=(.45, False, hit), death=(1.7, False, die)), B, seg, loose, special=dict(reins=e), hide=dict(attack=dict(jar=(.42, .8)), death=dict(jar=(.12, 1.))), soft=.05, spring=(7, .6), stiff=("jar",)); r.all_soft = True; return r


def drum(d):
    j = d["j"]; o, R, k_ = d["F"]; F = lambda *p: V(o) + R @ (V(*p) * k_)
    B = dict(body=(None, (1.15, 0, 0)), gob=(None, j["pel"]), head=("gob", F(0, .16, -.12)), armL=("gob", j["shL"]), foreL=("armL", j["elL"]), stickL=("foreL", j["haL"]), armR=("gob", j["shR"]), foreR=("armR", j["elR"]), stickR=("foreR", j["haR"]))
    seg = {k + s: (j[a + s], j[b + s], .05) for s in "LR" for k, a, b in (("arm", "sh", "el"), ("fore", "el", "ha"))}; loose = dict(earL=("head", F(.26, .03, .1), F(.62, .1, .16), 3.6, .2, 60), earR=("head", F(-.26, .03, .1), F(-.62, .1, .16), 3.4, .2, 60))
    def arm(hits):                                                       # up high, a short rest, then down on the skin
        q = {}
        for t in hits: q.update({round(t % 1, 3): 0., round((t + .05) % 1, 3): .3, round((t - .07) % 1, 3): .95, round((t - .17) % 1, 3): 1., round((t + .18) % 1, 3): .72})
        T = sorted(q); T0 = [(t, q[t]) for t in T]; T0 = ([(0., q[T[-1]])] if T[0] > 0 else []) + T0 + [(1., q[T[0]] if T[0] == 0 else q[T[-1]])]; X = np.linspace(0, 1, 41); return X, np.interp(X, [t for t, _ in T0], [v for _, v in T0])
    up = lambda s, x, hits: {"arm" + s: [(t, six(O3, (-62 * v, 0, x * 14 * v))) for t, v in zip(*arm(hits))], "fore" + s: [(t, six(O3, (-34 * v, 0, 0))) for t, v in zip(*arm(hits))], "stick" + s: [(t, six(O3, (-26 * v, 0, 0))) for t, v in zip(*arm(hits))]}
    HL, HR = (.0, .625), (.375, .75); beats = HL + HR; kick = lambda t, w=.05: sum(math.exp(-((t - h) % 1) / w) for h in beats); X = np.linspace(0, 1, 49)
    idle = dict(up("L", 1, HL), **up("R", -1, HR), body=[(t, six((0, 0, .035 * kick(t) * abs(s_(t * 90))), (0, 0, 0))) for t in X], gob=[(t, six((.05 * s_(TAU * t), 0, .07 * c_(2 * TAU * t + 2.6)), (9 * kick(t, .08) - 6, 0, 8 * s_(TAU * t + .5)))) for t in X], head=[(t, six(O3, (12 * kick(t, .07) - 8, 7 * s_(TAU * t), 10 * s_(TAU * t + 2)))) for t in X])
    hit = dict(body=K((0, O3), (.3, (0, .05, .03), (0, 3, 0)), (1, O3)), gob=K((0, O3), (.25, (0, .1, .16), (-18, 0, 10)), (1, O3)), head=K((0, O3), (.3, O3, (-20, 0, 16)), (1, O3)), armL=K((0, O3), (.3, O3, (-90, 0, 20)), (1, O3)), armR=K((0, O3), (.3, O3, (-80, 0, -20)), (1, O3)))
    die = dict(body=K((0, O3), (.08, (0, 0, .1), (-4, 0, 0)), (.16, (0, 0, .22), (0, 8, 0)), (.4, (.1, 0, 0), (0, 40, 8)), (.5, (.15, 0, 0), (0, 33, 10)), (.6, (.15, 0, 0), (0, 39, 10)), (1, (.15, 0, 0), (0, 38, 10))), gob=K((0, O3), (.1, (0, .1, .3), (-20, 0, 0)), (.3, (-.3, .9, .9), (-150, 0, 20)), (.5, (-.5, 1.7, -1.9), (-262, 0, 30)), (.58, (-.5, 1.85, -1.65), (-255, 0, 30)), (.68, (-.5, 1.9, -1.95), (-266, 0, 30)), (1, (-.5, 1.9, -1.95), (-266, 0, 30))),
               armL=K((0, O3), (.2, O3, (-110, 0, 30)), (1, O3, (-100, 0, 50))), armR=K((0, O3), (.2, O3, (-110, 0, -30)), (1, O3, (-100, 0, -50))), head=K((0, O3), (.5, O3, (-24, 0, 0)), (1, O3, (-10, 0, 24))), stickL=K((0, O3), (.12, O3), (.4, (.4, -.6, .6), (-220, 0, 60)), (1, (.3, -.5, .3), (-260, 0, 60))), stickR=K((0, O3), (.12, O3), (.4, (-.4, -.5, .5), (-200, 0, -60)), (1, (-.3, -.4, .25), (-240, 0, -60))))
    return Parts(dict(idle=(2.4, True, idle), hit=(.4, False, hit), death=(1.8, False, die)), B, seg, loose, soft=.05, spring=(7, .55), stiff=("body", "gob"))


def chest(name, d):
    I = d["info"]; ang = dict(chest_small=105, chest_large=108, chest_legend=104)[name]; c = I["loot"]; has = lambda p: any(p in n for n in d["names"]); B = dict(base=(None, (0, 0, 0)), lid=("base", I["hinge"]), loot=("base", c))
    if has(".lock."): L = V(0, -.68, .52); B["lock"] = ("base", L)
    if has(".glow."): B["glow"] = ("base", c + V(0, .05, .42))
    low = six((0, 0, -.42), O3); shake = lambda t0, n=7, a=4.: [(0, six())] + [(t0 + .012 * i, six((0, 0, .02 * (i % 2)), (0, a * (-1) ** i * (1 - i / n), 0))) for i in range(1, n)] + [(t0 + .012 * n, six()), (1, six())]
    rat = lambda t0, n=7: [(0, six())] + [(t0 + .012 * i, six(O3, (-(9 if i % 2 else 1) * (1 - i / n), 0, 0))) for i in range(1, n)] + [(t0 + .012 * n, six()), (1, six())]
    q = name != "chest_small"; idle = dict(base=shake(.55) if q else K((0, O3), (1, O3)), lid=rat(.55) if q else K((0, O3), (1, O3)))
    op = dict(base=K((0, O3), (.07, (0, 0, -.02), (3, 0, 0)), (.16, (0, 0, .16), (-5, 0, 0)), (.26, (0, 0, 0), (0, 0, 0)), (1, O3)), lid=K((0, O3), (.1, O3), (.16, O3, (-20, 0, 0)), (.3, O3, (-ang - 12, 0, 0)), (.42, O3, (-ang + 7, 0, 0)), (.54, O3, (-ang - 2, 0, 0)), (.64, O3, (-ang, 0, 0)), (1, O3, (-ang, 0, 0))), loot=K((0, (0, 0, -.12)), (.12, (0, 0, -.12)), (.26, (0, 0, .1)), (.38, (0, 0, -.03)), (.5, O3), (1, O3)))
    idle["loot"] = [(0, six((0, 0, -.12))), (1, six((0, 0, -.12)))]
    if "lock" in B: op["lock"] = K((0, O3), (.06, O3), (.1, (0, -.05, .02), (0, 0, 14)), (.2, (.1, -.3, .25), (-30, 0, 50)), (.34, (.36, -.5, -.4), (-84, 0, 30)), (.4, (.38, -.53, -.3), (-80, 0, 30)), (.48, (.4, -.55, -.4), (-86, 0, 30)), (1, (.4, -.55, -.4), (-86, 0, 30)))
    if "glow" in B: idle["glow"] = [(0, low), (1, low)]; op["glow"] = [(0, low), (.16, low), (.36, six((0, 0, .5), (0, 0, 60))), (.5, six((0, 0, .32), (0, 0, 120))), (.75, six((0, 0, .42), (0, 0, 200))), (1, six((0, 0, .36), (0, 0, 280)))]
    r = Parts(dict(idle=(5., True, idle), open=(1.5, False, op)), B, soft=.02, smooth=0, stiff=tuple(B), more=dict(hide=dict(loot=[b for b in ("loot", "glow") if b in B]))); return r


def boss(d):
    I = d["info"]; w = lambda k: I["warlord_" + k]; C = V(0, 1.15, 0); legs = {}
    for q, (x, y) in dict(fl=(1, -2.9), fr=(-1, -2.9), ml=(1, .15), mr=(-1, .15), bl=(1, 3.1), br=(-1, 3.1)).items(): legs[q] = (V(x * 1.75, y, 3.9), V(x * 2.35, y - .42, 2.2), V(x * 2.3, y + .02, .75))
    pel = (w("hip_l") + w("hip_r")) / 2; B = dict(body=(None, (0, .4, 4.2)), head=("body", I["neck"]), jaw=("head", I["jaw"]), turretL=("body", I["turret_l"]), turretR=("body", I["turret_r"]), stakeL=("turretL", I["turret_l"] + V(0, 0, .75)), stakeR=("turretR", I["turret_r"] + V(0, 0, .75)),
                 wbody=("body", pel), whead=("wbody", w("neck")), warmL=("wbody", w("shoulder_l")), wforeL=("warmL", w("elbow_l")), warmR=("wbody", w("shoulder_r")), wforeR=("warmR", w("elbow_r")), fire=("body", (0, 0, 9)))
    Z = 6.75; loose = dict(tail=("body", I["tail"], V(.5, 7., 2.4), .75, .2, 34), cape=("wbody", w("neck") + V(0, .4, -.2), w("neck") + V(0, .8, -2.2), 1.3, .2, 30), flag=("body", C + V(.1, 0, Z + 4.1 + 5.45), C + V(2.3, .2, Z + 4.1 + 5.2), 1.1, .14, 45), banL=("body", (3.3, -1., 6.25), (3.6, -1., 3.9), 1., .15, 28), banR=("body", (-3.3, -1., 6.25), (-3.6, -1., 3.9), 1.1, .15, 28))
    Q = ("bl", "ml", "fl", "br", "mr", "fr"); flick = wave(lambda a: six((0, 0, .08 * s_(9 * a) + .05 * s_(13 * a)), (0, 0, 3 * s_(7 * a))), 61); feet = lambda ph, *a, **k: {"foot_" + q: gait(p, *a, **k) for q, p in ph.items()}; wv = lambda f, n=33: wave(lambda a: six(*f(a)), n)
    flagw = wv(lambda a: (O3, (0, 5 * s_(3 * a), 16 * s_(4 * a) + 7 * s_(7 * a))), 49)
    idle = dict(body=wv(lambda a: ((.05 * s_(a), 0, -.06 - .07 * c_(2 * a)), (.7 * s_(2 * a), .9 * s_(a), 0))), head=K((0, O3), (.2, O3, (5, 0, 13)), (.42, O3, (-3, 4, 10)), (.62, O3, (6, 0, -12)), (.85, O3, (0, -3, -8)), (1, O3)), jaw=K((0, O3, (3, 0, 0)), (.38, O3, (3, 0, 0)), (.46, O3, (17, 0, 0)), (.6, O3, (3, 0, 0)), (1, O3, (3, 0, 0))), turretL=wv(lambda a: (O3, (0, 0, 16 * s_(a) + 8))), turretR=wv(lambda a: (O3, (0, 0, 14 * s_(a + 2) - 8))), wbody=wv(lambda a: (O3, (1.5 * s_(2 * a), 0, 5 * s_(a)))), whead=K((0, O3), (.25, O3, (0, 0, 26)), (.5, O3, (0, 0, 20)), (.65, O3, (0, 0, -28)), (.88, O3, (0, 0, -20)), (1, O3)), warmR=wv(lambda a: (O3, (4 * s_(2 * a), 0, 0))), fire=flick, flag=flagw)
    ph = dict(bl=0, ml=.33, fl=.66, br=.5, mr=.83, fr=.16)
    walk = dict(feet(ph, 1.2, .85, .68, bend=16), body=wv(lambda a: ((.16 * s_(a), 0, -.14 - .07 * c_(6 * a)), (1. * s_(2 * a + .4), 2.6 * s_(a), 1.6 * c_(a)))), head=wv(lambda a: ((0, 0, 0), (3 + 4 * c_(2 * a - .7), 2.5 * s_(a - .4), 7 * c_(a - .5)))), jaw=wv(lambda a: (O3, (6 + 5 * c_(2 * a), 0, 0))), wbody=wv(lambda a: (O3, (2 * s_(2 * a), -3 * s_(a - .5), 0))), whead=wv(lambda a: (O3, (0, 0, 10 * s_(a)))), warmR=wv(lambda a: (O3, (7 * s_(2 * a - 1), 0, 0))), turretL=wv(lambda a: (O3, (0, 0, 10 * s_(a)))), turretR=wv(lambda a: (O3, (0, 0, -10 * s_(a + 1)))), fire=flick, flag=flagw)
    charge = dict(feet(dict(bl=0, mr=.08, fl=.2, br=.5, ml=.58, fr=.7), 1.05, .95, .56, bend=22), body=wv(lambda a: ((0, -.1, -.1 + .13 * c_(2 * a)), (3 + 3 * c_(2 * a + 1), 2 * s_(a), 0))), head=wv(lambda a: ((0, -.15, .1), (11 + 4 * c_(2 * a), 0, 5 * s_(a)))), jaw=wv(lambda a: (O3, (20 + 4 * c_(2 * a), 0, 0))), wbody=wv(lambda a: (O3, (8 + 3 * c_(2 * a), 0, 0))), warmR=wv(lambda a: (O3, (-60 + 12 * c_(2 * a), 0, 0))), warmL=wv(lambda a: (O3, (-35, 0, 0))), fire=flick, flag=flagw)
    limp = dict(walk, foot_fr=gait(.16, .85, .22, .48, bend=5), body=wv(lambda a: ((-.2 - .28 * max(0, s_(a - .5)), 0, -.38 - .3 * max(0, s_(a - .5)) - .06 * c_(6 * a)), (3 + 2.5 * s_(2 * a + .4), 3 + 6 * max(0, s_(a - .5)), 1.6 * c_(a)))), head=wv(lambda a: ((0, 0, -.15), (11 + 7 * s_(a - .5), 3 * s_(a - .4), 6 * c_(a - .5)))), jaw=wv(lambda a: (O3, (15 + 8 * s_(2 * a), 0, 0))), turretR=wv(lambda a: (O3, (10, -7, -16 + 4 * s_(a)))))
    guard = dict(body=wv(lambda a: ((0, 0, -1.05), O3)), fold=[(0, (.35,)), (1, (.35,))], head=wv(lambda a: ((0, .5, -.05), (15 + 1.5 * s_(a), 0, 3 * s_(a)))), jaw=wv(lambda a: (O3, (2, 0, 0))), turretL=wv(lambda a: (O3, (0, 0, 30 + 9 * s_(a)))), turretR=wv(lambda a: (O3, (0, 0, -30 + 9 * s_(a + 1)))), wbody=wv(lambda a: ((0, .25, -1.15), (16 + 3 * s_(2 * a), 0, 0))), warmR=wv(lambda a: (O3, (-115 + 12 * s_(2 * a), 0, 0))), fire=flick, flag=flagw)
    lands = lambda ph, S, sec: sorted([round((1 - p) % 1 * sec, 3), round(-legs[q][2][0], 2), round(legs[q][2][1] - S, 2)] for q, p in ph.items())
    up = lambda k: [(t, tuple(V(v) * (1, 1, k, 1, 1, 1))) for t, v in K((0, O3), (.12, O3), (.32, (0, -.6, 2.1), (22, 0, 0)), (.43, (0, -.7, 2.35), (26, 0, 0)), (.52, (0, -.35, 0)), (.84, (0, -.35, 0)), (.91, (0, -.15, .25)), (1, O3))]
    stomp = dict(body=K((0, O3), (.12, (0, .15, -.32), (3, 0, 0)), (.36, (0, .5, .75), (-17, 0, 0)), (.44, (0, .5, .8), (-18.5, 0, 0)), (.53, (0, -.15, -.5), (5, 0, 0)), (.63, (0, -.05, -.15), (0, 0, 0)), (.74, (0, 0, -.28), (1.5, 0, 0)), (1, O3)), head=K((0, O3), (.4, O3, (-13, 0, 0)), (.55, O3, (10, 0, 0)), (.75, O3, (3, 0, 0)), (1, O3)), jaw=K((0, O3), (.25, O3, (26, 0, 0)), (.5, O3, (26, 0, 0)), (.62, O3), (1, O3)), foot_fl=up(1), foot_fr=up(.85), wbody=K((0, O3), (.4, O3, (14, 0, 0)), (.56, (0, 0, .2), (-14, 0, 0)), (.7, O3, (6, 0, 0)), (1, O3)), warmR=K((0, O3), (.36, O3, (-75, 0, 0)), (.54, O3, (25, 0, 0)), (1, O3)), turretL=K((0, O3), (.54, O3, (-9, 0, 12)), (.7, O3, (4, 0, -5)), (1, O3)), turretR=K((0, O3), (.54, O3, (-9, 0, -12)), (.7, O3, (4, 0, 5)), (1, O3)), fire=flick)
    shot = lambda t, yaw: K((0, O3), (t - .13, O3, (0, 0, yaw)), (t - .02, O3, (3, 0, yaw)), (t + .03, (0, .5, .1), (-12, 0, yaw)), (t + .2, O3, (0, 0, yaw)), (.88, O3, (0, 0, yaw * .3)), (1, O3)); go = lambda t: K((0, O3), (t - .02, O3), (t + .02, (0, -4, .1)), (t + .06, (0, -13, .4)), (t + .3, (0, 1.3, .4), (-8, 0, 0)), (t + .42, (0, .2, .03)), (t + .48, O3), (1, O3))
    fire = dict(body=K((0, O3), (.27, (0, 0, -.05)), (.32, (0, .14, -.08), (-1.6, 0, 0)), (.42, (0, .12, -.06), (-1.2, 0, 0)), (.7, O3), (1, O3)), head=K((0, O3), (.3, O3, (-6, 0, 0)), (.6, O3, (4, 0, 0)), (1, O3)), turretL=shot(.28, 14), turretR=shot(.38, -14), stakeL=go(.28), stakeR=go(.38), wbody=K((0, O3), (.2, O3, (-7, 0, 0)), (.3, O3, (12, 0, 0)), (.7, O3), (1, O3)), warmL=K((0, O3), (.18, O3, (-120, 0, 0)), (.3, O3, (-62, 0, 0)), (.65, O3, (-60, 0, 0)), (1, O3)), whead=K((0, O3), (.3, O3, (-12, 0, 0)), (1, O3)), fire=flick)
    roar = dict(body=K((0, O3), (.18, (0, .25, -.3), (3, 0, 0)), (.36, (0, -.2, .18), (-6, 0, 0)), (.7, (0, -.2, .16), (-5, 0, 0)), (1, O3)), head=[(0, six()), (.18, six(O3, (12, 0, 0)))] + [(t, six(O3, (-17 + 2 * (-1) ** i, 0, 10 * s_(9 * t)))) for i, t in enumerate(np.linspace(.32, .74, 11))] + [(1, six())], jaw=K((0, O3), (.2, O3), (.34, O3, (29, 0, 0)), (.74, O3, (27, 0, 0)), (.88, O3), (1, O3)), wbody=K((0, O3), (.36, O3, (-8, 0, 0)), (.75, O3, (-6, 0, 0)), (1, O3)), whead=K((0, O3), (.36, O3, (-18, 0, 0)), (.75, O3, (-16, 0, 0)), (1, O3)), warmR=K((0, O3), (.32, O3, (-105, 0, 0)), (.45, O3, (-90, 0, 0)), (.58, O3, (-108, 0, 0)), (.74, O3, (-95, 0, 0)), (1, O3)), warmL=K((0, O3), (.34, O3, (-80, 0, 20)), (.74, O3, (-76, 0, 20)), (1, O3)), fire=flick)
    att = dict(fire); att.update(head=K((0, O3), (.14, O3, (6, 0, 0)), (.3, O3, (-15, 0, 8)), (.55, O3, (-13, 0, -8)), (.8, O3, (2, 0, 0)), (1, O3)), jaw=K((0, O3), (.14, O3), (.28, O3, (28, 0, 0)), (.6, O3, (24, 0, 0)), (.75, O3), (1, O3)))
    hit = dict(body=K((0, O3), (.3, (0, .12, -.12), (-1.2, 1.5, 0)), (1, O3)), head=K((0, O3), (.3, O3, (-10, 0, 9)), (1, O3)), jaw=K((0, O3), (.3, O3, (18, 0, 0)), (1, O3)), wbody=K((0, O3), (.3, O3, (-9, 0, 0)), (1, O3)))
    slide = lambda x, y, t0: K((0, O3), (t0, O3), (t0 + .16, (x, y, 0), (0, 0, x * -8)), (1, (x, y, 0), (0, 0, x * -8)))
    die = dict(body=K((0, O3), (.1, (0, .4, .3), (-9, 2, 0)), (.2, (.1, .3, .1), (-6, -4, 0)), (.33, (0, -.5, -1.2), (11, 2, 0)), (.4, (0, -.5, -1.05), (9, 3, 0)), (.52, (.1, -.4, -1.3), (7, 5, 0)), (.64, (.25, -.4, -2.05), (2, 11, 1)), (.7, (.25, -.4, -1.9), (2, 9, 1)), (.77, (.25, -.4, -2.08), (2, 11, 1)), (1, (.25, -.4, -2.1), (2, 11, 1))), fold=[(0, (0,)), (.2, (0,)), (.36, (.8,)), (.64, (1,)), (1, (1,))], head=K((0, O3), (.1, O3, (-20, 0, 12)), (.24, O3, (-17, 0, -14)), (.35, O3, (10, 0, 0)), (.5, O3, (-12, 0, 8)), (.66, O3, (3, -8, 14)), (.8, O3, (8, -10, 16)), (1, O3, (8, -10, 16))), jaw=K((0, O3), (.08, O3, (30, 0, 0)), (.3, O3, (28, 0, 0)), (.5, O3, (24, 0, 0)), (.8, O3, (12, 0, 0)), (1, O3, (12, 0, 0))),
               foot_fl=slide(.5, -.9, .2), foot_fr=slide(-.5, -.7, .22), foot_ml=slide(.7, -.1, .46), foot_mr=slide(-.6, .1, .48), foot_bl=slide(.6, .5, .5), foot_br=slide(-.6, .6, .5),
               turretL=K((0, O3), (.33, O3, (0, 0, 20)), (.4, O3, (16, 0, 30)), (.64, (.3, -.2, 0), (22, 20, 40)), (.8, (2.4, -1.4, -3.6), (70, 80, 60)), (.86, (2.6, -1.6, -3.3), (66, 86, 60)), (1, (2.7, -1.7, -3.7), (70, 88, 60))), turretR=K((0, O3), (.36, O3, (-10, 0, -20)), (.66, O3, (14, -8, -26)), (1, O3, (16, -10, -28))), stakeL=K((0, O3), (.6, O3), (.75, (.3, -1., .4), (40, 0, 30)), (1, (.3, -1.2, .3), (40, 0, 30))),
               wbody=K((0, O3), (.12, O3, (-16, 0, 0)), (.3, (0, -.2, .3), (24, 0, 0)), (.4, (.2, -1.6, 1.0), (80, 0, 20)), (.52, (.9, -4.6, -3.0), (190, 0, 40)), (.58, (1., -5.2, -5.0), (262, 0, 50)), (.63, (1.1, -5.4, -4.5), (256, 0, 50)), (.7, (1.1, -5.5, -5.05), (266, 0, 50)), (1, (1.1, -5.5, -5.05), (266, 0, 50))), warmR=K((0, O3), (.14, O3, (-100, 0, 0)), (.5, O3, (-130, 0, 0)), (1, O3, (-110, 0, -20))), warmL=K((0, O3), (.14, O3, (-90, 0, 20)), (.5, O3, (-130, 0, 20)), (1, O3, (-100, 0, 30))), fire=K((0, O3), (.6, O3), (.8, (0, 0, -1.2)), (1, (0, 0, -1.8))))
    r = Parts(dict(idle=(5.2, True, idle), walk=(2.4, True, walk), limp=(2.8, True, limp), guard=(3., True, guard), charge=(1.15, True, charge), attack=(2.3, False, att), fire=(2.3, False, fire), stomp=(2.6, False, stomp), roar=(2.6, False, roar), hit=(.7, False, hit), death=(4.8, False, die)), B, {}, loose, legs, soft=.1, smooth=4, spring=(4, .6), stiff=("stakeL", "stakeR", "fire", "flag"),
              more=dict(steps=dict(walk=lands(ph, 1.2, 2.4), limp=lands(ph, 1.2, 2.8), charge=lands(dict(bl=0, mr=.08, fl=.2, br=.5, ml=.58, fr=.7), 1.05, 1.15)))); return r


# ------------------------------------------------------------------ buildings
class Building(Rig):
    soft = .1; smooth = 1; loose = {}

    def __init__(s, d, sec=4.):
        s.tower = any(".head." in n for n in d["names"]); s.names = ["base"] + ["head", "bolt"] * s.tower; s.at = dict(base=V(0, 0, 0)); s.at.update(dict(head=d['info']['head'], bolt=d['info']['head'] + V(0, 0, .6)) if s.tower else {}); s.seg = {}; s.move = {}; X, own = d["X"], d["own"]; rg = np.random.default_rng(6); extra = []
        for l, n in enumerate(d["names"]):
            P = X[own == l]
            if not len(P): continue
            if re.search(r"\.(flag|banner)\.", n) and not re.search("pole|bpole", n) and (d["part"][own == l] > 0).all():      # cloth: three links that swing one after another
                k = len([b for b in s.names if b.startswith("cloth")]) // 2; side = ".flag." in n; ax = V(1, 0, 0) if side else V(0, 0, -1); h = P @ ax; lo, hi = h.min(), h.max(); c = P.mean(0); pts = [c + ax * (lo + (hi - lo) * u - c @ ax) for u in (0, .45, 1.)]; w = []
                for i in range(2): b = "cloth%d%s" % (k, "ab"[i]); s.names.append(b); s.at[b] = pts[i]; s.seg[b] = (pts[i], pts[i + 1], 0); w.append(b); s.move[b] = ("cloth", rg.random() * 6, i, side, w[-2] if i else "base")
                extra.append((re.escape(n) + "$", w))
            elif ".fire." in n:
                b = "fire%d" % len([b for b in s.names if b.startswith("fire")]); s.names.append(b); c = P.mean(0); c[2] = P[:, 2].min(); s.at[b] = c; s.move[b] = ("fire", rg.random() * 6, 0, 0, "base"); extra.append((re.escape(n) + "$", [b]))
        s.live = {}
        for p in ("guard", "guard_head", "ring"):                        # a goblin on the gold, a hoop that turns
            l = [i for i, n in enumerate(d["names"]) if ".%s." % p in n]
            if l: P = X[np.isin(own, l)]; s.names.append(p); s.at[p] = P.mean(0) if p != "guard_head" else V(P[:, 0].mean(), P[:, 1].max() * .4 + P[:, 1].mean() * .6, P[:, 2].min() + .1); s.live[p] = "guard" if p == "guard_head" else "base"; extra.append((r"\.%s\." % p, [p]))
        if "ring" in s.live: s.at["ring"] = V(d["info"]["ring"])
        if any("winglow" in n for n in d["names"]): s.names.append("glow"); s.at["glow"] = V(X[[i for i, l in enumerate(own) if "winglow" in d["names"][l]]].mean(0)); extra.append(("winglow", ["glow"]))
        d["rules"] = extra + [(r"\.bolt\.", ["bolt"]), (r"\.head\.", ["head"]), (r".", ["base"])]; s.sec = sec; s.top = X[:, 2].max(); s.fall = {}
        for i, c in enumerate(d.get("chunk_at", [])): b = "c%d" % i; s.names.append(b); s.at[b] = c
        for b in s.names[1:]:
            if b in ("head", "bolt"): continue
            c = s.at[b]; q = c[2] / s.top; r = rg.random; low = q < .16; s.fall[b] = (.02 + .16 * q + .1 * r(), .22 + .1 * c[2] + (.1 * r() if not low else 0), V(c[0], c[1], 0) * (.06 + .3 * q * r()) + rg.normal(size=3) * (.12, .12, 0), nrm(V(rg.normal(), rg.normal(), .4 * rg.normal())) * math.radians(8 if low else 25 + 55 * r()))

    def sway(s, t, k=1.):
        M = {"base": np.eye(4)}
        if s.tower: M["head"] = M["bolt"] = xf(eul(1.2 * s_(2 * TAU * t), 0, 7 * s_(TAU * t)), s.at["head"])
        if "guard" in s.live: a = TAU * t; M["guard"] = xf(eul(2 * s_(4 * a), 0, 2 * s_(a)), s.at["guard"], (0, 0, .015 * s_(4 * a))); M["guard_head"] = M["guard"] @ xf(eul(5 * s_(4 * a - .6) - 5 * max(0, s_(a)), 0, 24 * math.tanh(2.5 * s_(a))), s.at["guard_head"])
        if "ring" in s.live: M["ring"] = xf(eul(2 * s_(2 * TAU * t), 2 * c_(2 * TAU * t), 360 * t), s.at["ring"])
        t = t * round(s.sec / 4)
        for b in s.names[1:]:
            if b in M: continue
            if b not in s.move: M[b] = np.eye(4); continue
            what, ph, i, side, par = s.move[b]; a = TAU * t
            if what == "cloth": g = k * (5 + 5 * i); u = g * s_(2 * a + ph - i * 1.1) + g * .5 * s_(5 * a + ph * 2 - i * 1.4); R = eul(0, 5 * s_(3 * a + ph), 1.7 * u) if side else eul(u * .8 - 2, u * .25, .5 * u)
            else: R = eul(9 * s_(5 * a + ph) + 5 * s_(11 * a), 9 * s_(7 * a + ph * 2), 24 * s_(3 * a + ph))
            M[b] = M[par] @ xf(R, s.at[b], (0, 0, .07 * s_(9 * a + ph) + .04 * s_(13 * a) if what == "fire" else 0))
        return M

    def bake(s):
        n = int(s.sec * FPS); out = dict(idle=(True, np.array([[s.sway(i / n)[b] for b in s.names] for i in range(n + 1)])))
        if s.tower:
            sec = 1.5; n = int(sec * FPS); T = {k: track(q, n, False, (0, 1) if k == "bolt" else (7, .35)) for k, q in SHOT.items()}; F = []
            for i in range(n + 1):
                M = s.sway(sec / s.sec * i / n * 0); h, b = T["head"][i], T["bolt"][i]; M["head"] = xf(eul(*h[3:]), s.at["head"], h[:3]); M["bolt"] = M["head"] @ xf(eul(*b[3:]), s.at["bolt"], b[:3])
                if .2 <= i / n <= .55: M["bolt"] = xf(np.eye(3), (0, 0, 0), (0, 0, -7))
                F.append([M[b] for b in s.names])
            out["attack"] = (False, np.array(F))
        if len(s.fall) and any(b.startswith("c") and b[1:].isdigit() for b in s.names):
            sec = 2.2; n = int(sec * FPS); F = []
            for i in range(n + 1):
                t = i / FPS; M = s.sway(0, 1.); shake = .05 * s_(t * 60) * max(0, 1 - t / .5)
                if s.tower: u = min(max(t - .3, 0) / .62, 1); w = max(0, s_(min(max(t - .92, 0) / .25, 1) * math.pi)); M["head"] = M["bolt"] = xf(eul(14 * u * u, 62 * u * u - 7 * w, 24 * u), s.at["head"], (1.1 * u, -.5 * u, -2.35 * u * u + .16 * w))
                for b in s.names[1:]:
                    if b in ("head", "bolt"): continue
                    t0, z1, out_, rv = s.fall[b]; c = s.at[b]; h = max(c[2] - z1, 0); T = math.sqrt(2 * h / 13.) + .12; u = np.clip((t - .18 - t0) / T, 0, 1); e = max(0, t - .18 - t0 - T); hop = (.1 + .05 * h) * max(0, s_(min(e / .26, 1) * math.pi)); q = u * (1.12 if u >= 1 else 1) if False else u
                    if b.startswith("fire") or b == "glow": z1 = -1.6; h = c[2] - z1
                    if b.startswith("cloth") and b[-1] != "a": M[b] = M[s.move[b][4]] @ xf(eul(26 * q, 0, 14 * q), c); continue
                    M[b] = xf(rotvec(rv * (q + .08 * s_(min(e / .4, 1) * math.pi))), c, out_ * q + V(shake, shake * .6, hop - h * q * q))
                F.append([M[b] for b in s.names])
            out["death"] = (False, np.array(F))
        return out


SHOT = dict(head=[(0, six()), (.08, six((0, .04, 0), (-3, 0, 0))), (.12, six((0, .04, 0), (-3, 0, 0))), (.18, six((0, .42, .06), (-13, 0, 0))), (.32, six((0, .1, 0), (3, 0, 0))), (.46, six()), (1, six())],
            bolt=[(0, six()), (.12, six()), (.16, six((0, -2.6, 0))), (.2, six((0, -7, .1))), (.55, six((0, 1.7, .5), (-10, 0, 0))), (.62, six((0, 1.6, .4), (-8, 0, 0))), (.8, six((0, .3, .04))), (.86, six((0, -.05, 0))), (.9, six()), (1, six())])


def rig(name, d):
    f = dict(raider=raider, goblin=goblin, runner=runner, potter=potter, labourer=labourer, shaman=shaman, tusker=tusker, vulture=vulture, drum=drum, boss=boss).get(name); shut = name.startswith("chest_"); r = f(d) if f else chest(name, d) if shut else Building(d, 8. if name in ("loot_pile", "hex_totem") else 4.)
    names = list(r.clips) if f or shut else ["idle"]; r.info = dict(scale=SCALE.get(name, 1.), loops=[c for c in names if c in LOOPS])
    hit = dict(raider=dict(attack=.57), goblin=dict(attack=.5), runner=dict(attack=.42), potter=dict(attack=.51), shaman=dict(attack=.54, cast=.65), labourer=dict(attack=.57, work=.65, chop=.56), tusker=dict(attack=.75, stomp=.86, fire=.42), spike_tower=dict(attack=.18), vulture=dict(attack=.47), boss=dict(attack=.3, fire=.65, stomp=1.36)).get(name)
    if hit: r.info["hit"] = hit
    if name in ("raider", "goblin", "runner", "potter", "labourer", "shaman", "tusker", "boss"): r.info["stride"] = dict(shaman=1.27, raider=1.35, goblin=2.36, runner=2.16, potter=1.27, labourer=1.26, tusker=.99, boss=1.47)[name]
    if name == "spike_tower": r.info["turn"] = dict(bones=["head", "bolt"], at=[0, 0, 0])
    h = [b for b in ("head", "earL", "earR", "pan") if b in r.names]
    if "pelvis" in r.names and len(h) > 1: r.info["head"] = h
    r.info.update(getattr(r, "more", {})); return r
