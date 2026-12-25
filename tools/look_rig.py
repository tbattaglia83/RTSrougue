"""Clips for things without a body: machines and birds. Every moving part is one stiff bone.

A clip is (seconds, loops, f) where f(t) with t 0..1 gives {part: 4x4 matrix}; parts it leaves out stay where they are.
Blender space: forward -Y, up Z, metres. P holds the pivots that the sculptor's functions return.
"""
import math

import numpy as np

FPS = 30
TAU = math.pi * 2
s, c = math.sin, math.cos
GONE = .002


def V(*a): return np.array(a[0] if len(a) == 1 else a, dtype=float)


def turn(axis, deg, at=(0, 0, 0), move=(0, 0, 0), size=1.):
    """turn about an axis through a point, then move; `size` grows it about that point"""
    a = V(dict(x=(1, 0, 0), y=(0, 1, 0), z=(0, 0, 1))[axis] if isinstance(axis, str) else axis); a = a / np.linalg.norm(a); r = math.radians(deg); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    R = (np.eye(3) + s(r) * K + (1 - c(r)) * K @ K) * size; M = np.eye(4); M[:3, :3] = R; M[:3, 3] = V(at) - R @ V(at) + V(move); return M


def ease(t, *keys):
    """keys (time, value), eased"""
    for (a, x), (b, y) in zip(keys, keys[1:]):
        if t <= b: u = min(1, max(0, (t - a) / max(b - a, 1e-6))); return x + (y - x) * u * u * (3 - 2 * u)
    return keys[-1][1]


def align(a, b, at, size):
    """turns direction a into b"""
    a, b = V(a), V(b); a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); x = np.cross(a, b); n = np.linalg.norm(x); return turn(x if n > 1e-6 else "x", math.degrees(math.atan2(n, a @ b)), at, (0, 0, 0), size)


def bake(clips, parts):
    """name -> (loops, frames x parts x 4 x 4)"""
    out = {}
    for name, (sec, loop, f) in clips.items():
        n = int(round(sec * FPS)); F = [f(i / n) for i in range(n + 1)]; out[name] = (loop, np.array([[m.get(p, np.eye(4)) for p in parts] for m in F]))
    return out


def throw(t, at, sweep, hit, back):
    """a throwing arm and its rock: whips over, bounces, is wound back; a new rock lies in the cup at the end"""
    a = ease(t, (0, 0), (hit * .45, -7), (hit, sweep * .8), (hit * 1.35, sweep), (hit * 1.8, sweep * .9), (hit * 2.3, sweep * .96), (back, 0), (1, 0))
    return turn("x", a, at), turn("x", a, at, size=1. if t < hit or t > back else GONE)


def wagon(P):
    F, B = 135., 108.; legs = {}
    for k, x, y in (("fl", 1, -.35), ("fr", -1, -.35), ("bl", 1, 2.75), ("br", -1, 2.75)):
        p = V(x, y, 1.22); r = V(x * 1.14, y + (-1.05 if y > 0 else 1.0), 1.42) - p; q = V(x * 2.05, y + (.35 if y > 0 else -.35), .08) - p; legs["leg_" + k] = (r, q, p, np.linalg.norm(q) / np.linalg.norm(r))

    def leg(u):
        o = {}
        for k, (r, q, p, L) in legs.items():
            m = r / np.linalg.norm(r) * (1 - u) + q / np.linalg.norm(q) * u + V(np.sign(p[0]) * .9, 0, .25) * math.sin(math.pi * u); o[k] = align(r, m, p, 1 + (L - 1) * u)
        return o

    def body(M): return {k: M for k in ("body", "crew", "flag", "arm", "rock") + tuple(legs)}

    def walk(t):
        M = turn("x", .9 * s(TAU * t), (0, 0, .8), (0, 0, .025 * abs(s(TAU * t)))) @ turn("y", 1.1 * s(TAU * t + 1), (0, 0, .8)); o = body(M); o["crew"] = M @ turn("x", 3 * s(TAU * t + 1), (0, .4, 1.6), (0, 0, .03 * s(TAU * 2 * t))); o["flag"] = M @ turn("z", 12 * s(TAU * t), (.9, 2.95, 0))
        for k in ("fl", "fr", "bl", "br"): o["wheel_" + k] = turn("x", (F if k[0] == "f" else B) * t, P["wheel_" + k])
        return o

    def idle(t):
        M = turn("x", .25 * s(TAU * 4 * t), (0, 0, .8)); o = body(M); o["crew"] = M @ turn("z", 9 * s(TAU * t), (0, .42, 0)); o["flag"] = M @ turn("z", 14 * s(TAU * t) + 5 * s(TAU * 2 * t), (.9, 2.95, 0)); return o

    def shot(t, dug):
        hit = .21; k = ease(t, (0, 0), (hit * .5, -1), (hit, 1), (hit * 2, .4), (.6, 0), (1, 0)); M = turn("x", (2 if dug else 4) * k, (0, 1.4, .9), (0, -.04 * k, .1 if dug else 0)); o = body(M); a, r = throw(t, P["arm"], 134, hit, .86); o["arm"] = M @ a; o["rock"] = M @ r
        o["crew"] = M @ turn("x", -10 * max(0, k), (0, .42, 1.6)); o.update({q: M @ m for q, m in leg(1. if dug else 0.).items()}); return o

    def siege(t): u = ease(t, (0, 0), (.6, 1), (1, 1)); M = turn("x", 0, move=(0, 0, ease(t, (0, 0), (.5, 0), (.72, .15), (1, .1)))); o = body(M); o.update({k: M @ m for k, m in leg(u).items()}); return o

    def death(t): u = ease(t, (0, 0), (.4, 1), (.55, .8), (.75, 1), (1, 1)); M = turn("y", 13 * u, (-1.2, 0, .2), (0, 0, -.32 * u)); o = body(M); o["arm"] = M @ turn("x", 60 * u, P["arm"]); o.update({"wheel_fl": turn("y", 62 * u, P["wheel_fl"], (.75 * u, -.3 * u, -.5 * u)), "wheel_br": turn("y", 40 * u, P["wheel_br"], (-.3 * u, 0, -.25 * u)), "wheel_fr": M, "wheel_bl": M}); return o
    return dict(idle=(3., True, idle), walk=(1., True, walk), attack=(1.2, False, lambda t: shot(t, False)), fire=(1.2, False, lambda t: shot(t, True)), siege=(.8, False, siege), death=(1., False, death)), dict(hit=dict(attack=.24, fire=.24), stride=round(math.radians(F) * .64, 2), hide=dict(rock=["rock"]))


def owl(P):
    up = ("body", "head", "tail", "leg_l", "leg_r", "rider", "rider_head", "rider_arm_l", "rider_arm_r", "cape", "wing_l", "wing_r", "wingtip_l", "wingtip_r")

    def fly(t, peck=0., amp=1.):
        w = TAU * t; beat = s(w); M = turn("x", 2.5 * c(w), (0, 0, 1.4), (0, 0, -.13 * s(w + .5) * amp)); o = {k: M for k in up}
        for q, k in ((1, "l"), (-1, "r")):
            W = M @ turn("y", -q * (8 + 33 * beat * amp), P["wing_" + k]) @ turn("x", -9 * c(w) * amp, P["wing_" + k]); o["wing_" + k] = W; o["wingtip_" + k] = W @ turn("y", -q * (4 + 30 * s(w - 1.1) * amp), P["wingtip_" + k]); o["leg_" + k] = M @ turn("x", 12 + 7 * s(w - .8 + q * .3), P["leg_" + k])
        o["head"] = M @ turn("x", -3 * c(w) + 20 * peck, P["head"], (0, -.12 * peck, 0)); o["tail"] = M @ turn("x", -6 * s(w - .9), P["tail"]); R = M @ turn("x", -4 * c(w - .6), P["rider"]); o["rider"] = R; o["rider_head"] = R @ turn("x", 5 * c(w - 1), P["rider_head"])
        o["rider_arm_l"] = R; o["rider_arm_r"] = R @ turn("x", -8 * s(w) + 62 * peck, P["rider_arm_r"]); o["cape"] = R @ turn("x", 9 * s(w - 1.4) - 6, P["rider"] + V(0, .3, .5)); return o

    def attack(t): return fly(t, ease(t, (0, 0), (.14, -.55), (.3, 1), (.5, .8), (1, 0)))

    def death(t):
        u = ease(t, (0, 0), (.7, 1), (1, 1)); M = turn("x", 28 * u, (0, 0, 1.2), (0, 0, -.75 * u)) @ turn("y", 24 * u, (0, 0, 1.2)); q = lambda k: turn("y", (-1 if k[-1] == "l" else 1) * -38 * u, P["wing_" + k[-1]]) if k.startswith("wing") else np.eye(4)
        return {k: M @ q(k) @ m for k, m in fly(0, 0).items()}
    return dict(idle=(.8, True, fly), attack=(.8, False, attack), death=(.6, False, death)), dict(hit=dict(attack=.2))
