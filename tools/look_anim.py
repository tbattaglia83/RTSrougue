"""Clips for the shared 15-bone skeleton, written as key poses and solved with IK.

Every clip is a table of channels: time (0..1 of the clip) -> value. Keys are eased, then most channels
run through a loose spring, which gives weight, drag and overshoot for free. The same tables fit any
two-legged model: positions are offsets from its own rest pose. Blender space: forward -Y, up Z, metres.
"""
import math

import numpy as np

FPS = 30
BONES = ["pelvis", "chest", "head", "armL", "foreL", "handL", "armR", "foreR", "handR",
         "thighL", "shinL", "footL", "thighR", "shinR", "footR"]
# channel: (spring frequency in Hz, damping). 0 = follow the keys exactly
SPRING = dict(pel=(7, .7), pr=(6, .6), cr=(5, .5), hr=(4, .42), hL=(5, .5), hLr=(4, .42), hR=(9, .62), hRr=(7, .5),
              fL=(0, 1), fR=(0, 1), fLr=(0, 1), fRr=(0, 1))


def V(*a): return np.array(a[0] if len(a) == 1 else a, dtype=float)
def nrm(v): return v / max(np.linalg.norm(v), 1e-9)


def eul(x=0, y=0, z=0):
    x, y, z = np.radians([x, y, z]); c, s = np.cos, np.sin
    X = np.array([[1, 0, 0], [0, c(x), -s(x)], [0, s(x), c(x)]])
    Y = np.array([[c(y), 0, s(y)], [0, 1, 0], [-s(y), 0, c(y)]])
    Z = np.array([[c(z), -s(z), 0], [s(z), c(z), 0], [0, 0, 1]])
    return Z @ X @ Y


def walk(st):
    """st: stride and how heavy the walk is. on: the share of a step that a foot is on the ground (.55 walks, .38 runs)"""
    S, up, roll, lean, on = st["stride"], st["lift"], st["roll"], st["lean"], st.get("on", .55); hop = max(0., .55 - on) * .5
    T = np.linspace(0, 1, 13)
    foot, pitch = [], []
    for t in T:            # one foot: on the ground 0..on sliding back, then swinging forward
        if t < on:
            k = t / on; foot.append((0, -S + 2 * S * k, .03 * max(0, k - .8) * 5)); pitch.append(-14 * (1 - k * 6) if k < .16 else 28 * max(0, k - .7) / .3)
        else:
            k = (t - on) / (1 - on); e = k * k * (3 - 2 * k); foot.append((0, S - 2 * S * e, up * math.sin(math.pi * k) ** .8)); pitch.append(28 * (1 - k * 1.6) if k < .6 else -14 * (k - .4) / .6)
    foot, pitch = np.array(foot), np.array(pitch)
    sh = lambda A: np.concatenate([A[6:-1], A[:7]])
    ch = lambda f: [(t, f(2 * math.pi * t)) for t in T]
    tab = lambda A: [(t, a) for t, a in zip(T, A)]
    rx = lambda A: [(t, (a, 0, 0)) for t, a in zip(T, A)]
    s, c = math.sin, math.cos
    return dict(fL=tab(foot), fR=tab(sh(foot)), fLr=rx(pitch), fRr=rx(sh(pitch)),
                pel=ch(lambda a: (-.035 * s(a) * roll, -.02, -.035 + hop * .5 - (.045 + hop) * c(2 * a + .5))),
                pr=ch(lambda a: (lean * .4, 5 * roll * s(a), 9 * c(a))),
                cr=ch(lambda a: (lean, -4 * roll * s(a), -16 * c(a) * roll)),
                hr=ch(lambda a: (-lean * .9 + 4 * c(2 * a), 0, 8 * c(a))),
                hL=ch(lambda a: (0, -.05 * c(a), .035 * c(2 * a))), hLr=ch(lambda a: (3 * c(2 * a), 5 * s(a), 0)),
                hR=ch(lambda a: (0, .14 * c(a), .04 * c(2 * a) + .03)), hRr=ch(lambda a: (-14 * c(a) - 8, 0, 0)))


# what the game has to know: seconds until the blow lands, metres a second at which the feet of `walk` stand still
SAME = dict(ranger="crossbow", archmage="wizard")            # who moves like whom


def info(kind):
    kind = SAME.get(kind, kind)
    hit = dict(raider=.57, footman=.41, villager=.4, crossbow=.1, friar=.36, wizard=.44, marshal=.52).get(kind, .41)
    S, on, T = dict(raider=(.46, .38, .62), friar=(.3, .45, .56), wizard=(.3, .45, .56)).get(kind, (.44, .38, .58)); return dict(hit={"attack": hit} | ({"cast": dict(wizard=.57, marshal=.96)[kind]} if kind in ("wizard", "marshal") else {}), stride=round(2 * S / (on * T), 2))


def key(*rows): return [(t, tuple(v)) for t, v in rows]


def folk(kind):
    """villager, crossbowman and friar: the footman's clips with their own work and weapons"""
    base = clips("footman"); O = (0, 0, 0); L = math.pi * 2; n = np.linspace(0, 1, 9)
    if kind == "villager":
        # both hands on the tool: up over the right shoulder, down in front, a jolt and a short rest
        def swing(t0, t1, t2): return dict(
            pel=key((0, O), (t0, (0, .07, .03)), (t1, (0, -.14, -.12)), (t2, (0, -.12, -.1)), (1, O)),
            cr=key((0, (3, 0, 0)), (t0, (-20, 0, -26)), (t1, (32, 0, 16)), (t2, (28, 0, 12)), (1, (3, 0, 0))),
            hr=key((0, O), (t0, (10, 0, 24)), (t1, (-24, 0, -14)), (t2, (-20, 0, -10)), (1, O)),
            hR=key((0, O), (t0, (.18, .1, .98)), (t1, (.42, -.5, .14)), (t2, (.42, -.46, .1)), (1, O)),
            hRr=key((0, O), (t0, (-58, 0, 0)), (t1, (74, 0, 6)), (t2, (70, 0, 6)), (1, O)),
            hL=key((0, O), (t0, (-.42, -.06, 1.0)), (t1, (-.44, -.52, .16)), (t2, (-.44, -.48, .12)), (1, O)),
            fL=key((0, O), (t1, (0, -.12, 0)), (t2, (0, -.12, 0)), (1, O)))
        base["attack"] = (.9, False, swing(.28, .46, .66)); base["work"] = (1.05, True, swing(.4, .56, .7)); return base
    if kind == "crossbow":
        a = (.05, -.02, .3); T13 = np.linspace(0, 1, 13)             # the bow lies at the shoulder during the whole clip
        base["attack"] = (.62, False, dict(
            pel=key((0, (0, .04, -.04)), (.16, (0, .05, -.04)), (.24, (0, .13, -.05)), (.6, (0, .05, -.04)), (1, (0, .04, -.04))),
            cr=key((0, (0, 0, -8)), (.16, (0, 0, -8)), (.25, (-13, 0, -14)), (.6, (2, 0, -8)), (1, (0, 0, -8))),
            hr=key((0, (0, 8, 6)), (.25, (4, 10, 8)), (.6, (0, 8, 6)), (1, (0, 8, 6))),
            hR=key((0, a), (.16, a), (.25, (.05, .12, .37)), (.5, a), (1, a)), hL=key((0, a), (.16, a), (.25, (.05, .12, .4)), (.42, (.02, .24, .2)), (.62, (.02, .3, .24)), (.8, a), (1, a)),
            hRr=key((0, O), (.16, O), (.26, (-13, 0, 0)), (.5, (3, 0, 0)), (1, O)), fL=key((0, (.02, -.2, 0)), (1, (.02, -.2, 0))), fR=key((0, (-.03, .2, 0)), (1, (-.03, .2, 0)))))
        lift = [(t, (0, 0, .018 * math.sin(L * t))) for t in n]; base["idle"][2].update(hR=lift, hL=lift, hRr=key((0, O), (1, O)))
        sway = [(t, (0, .03 * math.cos(L * t), .04 * math.cos(2 * L * t))) for t in T13]; base["walk"][2].update(hR=sway, hL=sway, hRr=[(t, (4 * math.cos(2 * L * t), 0, 0)) for t in T13])
        return base
    if kind == "wizard":                                            # draws the staff back, then thrusts the crystal forward; `cast`: both arms high for the big spell
        base["attack"] = (1.05, False, dict(
            pel=key((0, O), (.28, (0, .1, -.04)), (.42, (0, -.16, -.03)), (.6, (0, -.13, -.02)), (1, O)), cr=key((0, O), (.28, (-10, 0, -24)), (.42, (12, 0, 24)), (.6, (9, 0, 18)), (1, O)), hr=key((0, O), (.28, (4, 0, 20)), (.42, (-8, 0, -20)), (.6, (-6, 0, -14)), (1, O)),
            hR=key((0, O), (.28, (-.05, .2, .3)), (.42, (.16, -.42, .42)), (.6, (.14, -.36, .38)), (1, O)), hRr=key((0, O), (.28, (-24, 0, 0)), (.42, (34, 0, 0)), (.6, (28, 0, 0)), (1, O)),
            hL=key((0, O), (.28, (.1, -.2, .3)), (.42, (.2, .16, .34)), (.6, (.18, .14, .28)), (1, O)), fL=key((0, O), (.3, O), (.4, (0, -.1, .1)), (.46, (0, -.2, 0)), (.74, (0, -.2, 0)), (.88, (0, -.08, .06)), (1, O))))
        base["cast"] = (1.3, False, dict(
            pel=key((0, O), (.24, (0, .03, -.1)), (.44, (0, -.02, .1)), (.74, (0, -.02, .09)), (1, O)), cr=key((0, O), (.24, (12, 0, 0)), (.44, (-16, 0, 0)), (.74, (-14, 0, 0)), (1, O)), hr=key((0, O), (.24, (6, 0, 0)), (.44, (-20, 0, 0)), (.74, (-18, 0, 0)), (1, O)),
            hR=key((0, O), (.24, (.05, .02, -.1)), (.44, (.02, -.08, .78)), (.74, (.02, -.06, .74)), (1, O)), hRr=key((0, O), (.44, (8, 0, 0)), (.74, (6, 0, 0)), (1, O)), hL=key((0, O), (.24, (0, 0, -.1)), (.44, (.06, .02, .82)), (.74, (.08, .02, .78)), (1, O)), hLr=key((0, O), (.44, (-70, 0, 0)), (.74, (-66, 0, 0)), (1, O))))
        base["walk"] = (.56, True, walk(dict(stride=.3, lift=.13, roll=1.2, lean=7, on=.45))); base["walk"][2].update(hRr=[(t, (5 * math.cos(L * t), 0, 0)) for t in np.linspace(0, 1, 13)]); return base
    if kind == "marshal":                                           # the hammer comes from behind the shoulder; the mug stays level
        att = dict(base["attack"][2]); att.update(hL=key((0, O), (.3, (.1, -.1, .12)), (.5, (.12, .14, .06)), (1, O)), hLr=key((0, O), (1, O)), hR=key((0, O), (.26, (0, .3, .85)), (.38, (.08, .4, .98)), (.47, (.2, -.36, .6)), (.54, (.34, -.5, -.06)), (.7, (.34, -.46, -.08)), (1, O)), hRr=key((0, O), (.26, (-44, 0, 0)), (.38, (-66, 0, 0)), (.47, (34, 0, 8)), (.54, (88, 0, 12)), (.7, (84, 0, 12)), (1, O)))
        base["attack"] = (1.05, False, att); O2 = key((0, O), (1, O))
        base["cast"] = (1.5, False, dict(                            # a long drink, then a shout
            cr=key((0, O), (.2, (-10, 0, 0)), (.5, (-20, 0, 0)), (.64, (8, 0, 0)), (.8, (4, 0, 0)), (1, O)), hr=key((0, O), (.2, (-14, 0, 0)), (.5, (-34, 0, 0)), (.64, (-6, 0, 0)), (.8, (-10, 0, 0)), (1, O)), pel=key((0, O), (.5, (0, .04, .0)), (.64, (0, -.08, -.04)), (1, O)),
            hL=key((0, O), (.2, (-.52, -.06, .6)), (.5, (-.56, -.06, .74)), (.64, (.1, -.14, .3)), (.8, (.08, -.1, .2)), (1, O)), hLr=key((0, O), (.2, (-30, 0, 0)), (.5, (-84, 0, 0)), (.64, (0, 0, 0)), (1, O)), hR=key((0, O), (.5, (0, 0, .05)), (.66, (-.02, -.1, .95)), (.82, (-.02, -.1, .9)), (1, O)), hRr=key((0, O), (.5, O), (.66, (-20, 0, 0)), (1, O))))
        base["walk"][2]["hLr"] = O2; base["idle"][2]["hLr"] = O2; return base
    base["attack"] = (.95, False, dict(                              # the lantern goes up, the other hand blesses
        pel=key((0, O), (.38, (0, -.03, .05)), (.66, (0, -.03, .04)), (1, O)), cr=key((0, O), (.2, (6, 0, 0)), (.38, (-12, 0, 10)), (.66, (-10, 0, 8)), (1, O)), hr=key((0, O), (.38, (-12, 0, -8)), (.66, (-10, 0, -8)), (1, O)),
        hR=key((0, O), (.14, (0, 0, -.06)), (.38, (0, -.14, .56)), (.66, (0, -.12, .52)), (1, O)), hRr=key((0, O), (.38, (9, 0, 0)), (.5, (-6, 0, 0)), (.66, (4, 0, 0)), (1, O)),
        hL=key((0, O), (.38, (.14, -.08, .56)), (.66, (.16, -.06, .52)), (1, O)), hLr=key((0, O), (.38, (-50, 0, 0)), (.66, (-46, 0, 0)), (1, O))))
    base["walk"] = (.56, True, walk(dict(stride=.3, lift=.13, roll=1.5, lean=8, on=.45))); base["walk"][2].update(hRr=[(t, (5 * math.cos(L * t), 0, 0)) for t in np.linspace(0, 1, 13)])
    return base


def clips(kind):
    """name -> (seconds, loops, channels). `kind` picks the fighting style."""
    kind = SAME.get(kind, kind)
    if kind in ("villager", "crossbow", "friar", "wizard", "marshal"): return folk(kind)
    orc = kind == "raider"
    L = math.pi * 2
    n = np.linspace(0, 1, 9)
    idle = dict(pel=[(t, (.012 * math.sin(L * t), 0, -.03 - .018 * math.cos(L * t))) for t in n],
                cr=[(t, (3 + 2.4 * math.cos(L * t), 0, 3 * math.sin(L * t))) for t in n],
                hr=[(0, (0, 0, -5)), (.35, (-2, 0, 14)), (.6, (-1, 3, 12)), (.8, (0, 0, -8)), (1, (0, 0, -5))],
                hL=[(t, (0, 0, .02 * math.sin(L * t))) for t in n],
                hR=[(t, (0, .02 * math.sin(L * t), .03 * math.sin(L * t - .6))) for t in n],
                hRr=[(t, (7 * math.sin(L * t - .8), 0, 0)) for t in n])
    hit = dict(pel=[(0, (0, 0, 0)), (.22, (0, .11, -.07)), (1, (0, 0, 0))], cr=[(0, (0, 0, 0)), (.2, (-24, 6, -14)), (1, (0, 0, 0))],
               hr=[(0, (0, 0, 0)), (.25, (-26, 8, 10)), (1, (0, 0, 0))], hL=[(0, (0, 0, 0)), (.25, (.12, .05, .14)), (1, (0, 0, 0))],
               hR=[(0, (0, 0, 0)), (.25, (-.12, .08, .16)), (1, (0, 0, 0))], fR=[(0, (0, 0, 0)), (.2, (0, .12, .05)), (.5, (0, .14, 0)), (1, (0, 0, 0))])
    if orc:
        attack = (1.05, dict(                                      # huge overhead chop with the whole body behind it
            pel=[(0, (0, 0, 0)), (.36, (0, .15, .05)), (.42, (0, .15, .06)), (.54, (0, -.27, -.15)), (.7, (0, -.24, -.12)), (1, (0, 0, 0))],
            pr=[(0, (0, 0, 0)), (.4, (-6, 0, -16)), (.54, (12, 0, 16)), (.72, (9, 0, 12)), (1, (0, 0, 0))],
            cr=[(0, (3, 0, 0)), (.4, (-20, -8, -34)), (.54, (30, 6, 34)), (.7, (24, 4, 26)), (1, (3, 0, 0))],
            hr=[(0, (0, 0, 0)), (.4, (8, 0, 34)), (.54, (-18, 0, -24)), (.7, (-14, 0, -16)), (1, (0, 0, 0))],
            hR=[(0, (0, 0, 0)), (.32, (.05, .34, 1.02)), (.42, (.1, .42, 1.1)), (.5, (.2, -.35, .72)), (.56, (.32, -.52, -.12)), (.72, (.3, -.46, -.16)), (1, (0, 0, 0))],
            hRr=[(0, (0, 0, 0)), (.32, (-52, 0, 0)), (.42, (-72, 0, 0)), (.5, (30, 0, 8)), (.56, (96, 0, 14)), (.72, (92, 0, 12)), (1, (0, 0, 0))],
            hL=[(0, (0, 0, 0)), (.4, (-.05, -.12, .12)), (.56, (.22, .3, -.04)), (.75, (.15, .2, 0)), (1, (0, 0, 0))],
            hLr=[(0, (0, 0, 0)), (.4, (8, 0, -10)), (.56, (-10, 0, 40)), (.75, (-6, 0, 28)), (1, (0, 0, 0))],
            fL=[(0, (0, 0, 0)), (.3, (0, 0, 0)), (.44, (0, -.18, .2)), (.54, (0, -.3, 0)), (.78, (0, -.3, 0)), (.9, (0, -.12, .08)), (1, (0, 0, 0))],
            fRr=[(0, (0, 0, 0)), (.42, (0, 0, 0)), (.56, (24, 0, 0)), (.75, (20, 0, 0)), (1, (0, 0, 0))]))
        death = (1.5, dict(                                        # knees first, then flat on its face
            pel=[(0, (0, 0, 0)), (.14, (0, .1, .02)), (.34, (0, -.1, -.36)), (.46, (0, -.12, -.34)), (.7, (0, -.5, -.52)), (.76, (0, -.52, -.47)), (.84, (0, -.52, -.53)), (1, (0, -.52, -.53))],
            pr=[(0, (0, 0, 0)), (.14, (-10, 0, -8)), (.36, (10, 0, 0)), (.48, (14, 0, 4)), (.7, (84, 4, 8)), (1, (84, 4, 8))],
            cr=[(0, (0, 0, 0)), (.14, (-26, 8, -16)), (.36, (12, 0, 6)), (.5, (4, 0, 6)), (.7, (4, 0, 4)), (1, (2, 0, 4))],
            hr=[(0, (0, 0, 0)), (.14, (-24, 10, 12)), (.38, (24, 0, 0)), (.5, (10, 0, 0)), (.7, (-42, 0, 14)), (1, (-34, 12, 20))],
            hR=[(0, (0, 0, 0)), (.16, (-.2, .2, .5)), (.4, (-.14, 0, -.1)), (.7, (-.2, .1, .5)), (1, (-.2, .22, .46))],
            hRr=[(0, (0, 0, 0)), (.16, (-60, 0, 0)), (.4, (40, 0, 0)), (.7, (-46, 0, -30)), (1, (-30, 0, -36))],
            hL=[(0, (0, 0, 0)), (.16, (.25, .1, .3)), (.45, (.1, .1, -.05)), (.7, (.2, .32, .35)), (1, (.2, .4, .3))],
            hLr=[(0, (0, 0, 0)), (.2, (-20, 0, 20)), (.7, (6, 0, 10)), (1, (2, 0, 10))],
            fL=[(0, (0, 0, 0)), (.3, (0, .1, 0)), (.5, (0, .22, .02)), (.75, (.04, .3, .02)), (1, (.04, .3, .02))],
            fR=[(0, (0, 0, 0)), (.3, (0, .16, 0)), (.5, (0, .28, .02)), (.75, (-.06, .36, .02)), (1, (-.06, .36, .02))],
            fLr=[(0, (0, 0, 0)), (.34, (40, 0, 0)), (.7, (80, 0, 0)), (1, (80, 0, 0))], fRr=[(0, (0, 0, 0)), (.34, (44, 0, 0)), (.7, (84, 0, 0)), (1, (84, 0, 0))]))
        st = dict(stride=.46, lift=.2, roll=1.5, lean=15, on=.38)
        idle["cr"] = [(t, (8 + 4 * math.cos(L * t), 0, 5 * math.sin(L * t))) for t in n]
        return dict(idle=(1.8, True, idle), walk=(.62, True, walk(st)), attack=(attack[0], False, attack[1]), hit=(.45, False, hit), death=(death[0], False, death[1]))
    attack = (.9, dict(                                            # step in behind the shield, cut across and down
        pel=[(0, (0, 0, 0)), (.3, (0, .1, -.02)), (.46, (0, -.2, -.1)), (.66, (0, -.18, -.08)), (1, (0, 0, 0))],
        pr=[(0, (0, 0, 0)), (.32, (0, 0, -20)), (.48, (4, 0, 20)), (.66, (4, 0, 16)), (1, (0, 0, 0))],
        cr=[(0, (3, 0, 0)), (.32, (-9, 0, -30)), (.48, (18, 0, 36)), (.66, (14, 0, 28)), (1, (3, 0, 0))],
        hr=[(0, (0, 0, 0)), (.32, (4, 0, 34)), (.48, (-10, 0, -34)), (.66, (-8, 0, -26)), (1, (0, 0, 0))],
        hR=[(0, (0, 0, 0)), (.24, (-.06, .3, .75)), (.34, (0, .36, .86)), (.43, (.18, -.32, .5)), (.5, (.42, -.46, .02)), (.66, (.46, -.4, -.02)), (1, (0, 0, 0))],
        hRr=[(0, (0, 0, 0)), (.24, (-40, 0, 0)), (.34, (-62, 0, 0)), (.43, (40, 0, 12)), (.5, (84, 0, 34)), (.66, (82, 0, 36)), (1, (0, 0, 0))],
        hL=[(0, (0, 0, 0)), (.3, (-.12, -.14, .06)), (.5, (.12, .2, 0)), (.7, (.1, .14, 0)), (1, (0, 0, 0))],
        hLr=[(0, (0, 0, 0)), (.3, (6, 0, -16)), (.5, (-4, 0, 26)), (.7, (0, 0, 18)), (1, (0, 0, 0))],
        fL=[(0, (0, 0, 0)), (.24, (0, 0, 0)), (.36, (0, -.14, .14)), (.46, (0, -.24, 0)), (.76, (0, -.24, 0)), (.9, (0, -.1, .06)), (1, (0, 0, 0))],
        fRr=[(0, (0, 0, 0)), (.36, (0, 0, 0)), (.5, (24, 0, 0)), (.7, (18, 0, 0)), (1, (0, 0, 0))]))
    death = (1.3, dict(                                            # knocked off his feet, bounces on his back
        pel=[(0, (0, 0, 0)), (.12, (0, .16, .06)), (.34, (0, .5, -.12)), (.5, (0, .62, -.44)), (.6, (0, .66, -.35)), (.72, (0, .68, -.45)), (1, (0, .68, -.45))],
        pr=[(0, (0, 0, 0)), (.14, (-24, 0, -10)), (.5, (-88, 0, -16)), (.6, (-80, 0, -16)), (.74, (-88, 0, -16)), (1, (-88, 0, -16))],
        cr=[(0, (0, 0, 0)), (.14, (-16, 6, -14)), (.4, (18, 0, 0)), (.52, (-4, 0, 0)), (.62, (10, 0, 0)), (.76, (0, 0, 0)), (1, (0, 0, 0))],
        hr=[(0, (0, 0, 0)), (.14, (-22, 0, 8)), (.4, (34, 0, 0)), (.54, (-10, 0, 0)), (.64, (16, 0, 8)), (.8, (4, 0, 24)), (1, (4, 0, 26))],
        hL=[(0, (0, 0, 0)), (.2, (.2, -.1, .4)), (.52, (.3, .26, .1)), (1, (.32, .3, .02))], hLr=[(0, (0, 0, 0)), (.2, (-20, 0, 20)), (.55, (6, 0, 34)), (1, (4, 0, 34))],
        hR=[(0, (0, 0, 0)), (.2, (-.2, -.1, .7)), (.52, (-.24, .32, .5)), (1, (-.24, .34, .46))], hRr=[(0, (0, 0, 0)), (.2, (-50, 0, 0)), (.52, (-62, 0, 40)), (1, (-64, 0, 44))],
        fL=[(0, (0, 0, 0)), (.14, (0, 0, .02)), (.38, (.05, -.16, .5)), (.52, (.08, -.06, .1)), (.62, (.08, -.06, .16)), (.74, (.08, -.06, .02)), (1, (.08, -.06, .02))],
        fR=[(0, (0, 0, 0)), (.14, (0, .1, 0)), (.4, (-.05, -.1, .34)), (.54, (-.1, .06, .06)), (.64, (-.1, .06, .1)), (.76, (-.1, .06, .02)), (1, (-.1, .06, .02))],
        fLr=[(0, (0, 0, 0)), (.38, (-60, 0, 0)), (.55, (-56, 0, 14)), (1, (-60, 0, 18))], fRr=[(0, (0, 0, 0)), (.4, (-50, 0, 0)), (.55, (-60, 0, -20)), (1, (-62, 0, -24))]))
    st = dict(stride=.44, lift=.18, roll=1., lean=11, on=.38)
    return dict(idle=(2., True, idle), walk=(.58, True, walk(st)), attack=(attack[0], False, attack[1]), hit=(.4, False, hit), death=(death[0], False, death[1]))


def track(keys, n, loop, spring):
    """eased keys sampled at n frames (n + 1 for a clip that ends), then sprung"""
    T = np.array([k[0] for k in keys]); X = np.array([k[1] for k in keys], dtype=float); f, z = spring
    dt = 1 / 120; steps = 4

    def at(t):
        if loop: t = t % 1
        i = int(np.clip(np.searchsorted(T, t, side="right") - 1, 0, len(T) - 2)); u = np.clip((t - T[i]) / max(T[i + 1] - T[i], 1e-6), 0, 1)
        if len(T) > 7 and loop: return X[i] + (X[i + 1] - X[i]) * u       # already smooth
        return X[i] + (X[i + 1] - X[i]) * u * u * (3 - 2 * u)
    if f == 0: return np.array([at(i / n) for i in range(n + 1)])
    w = 2 * math.pi * f; x = at(0).copy(); v = x * 0; out = []
    for rep in range(3 if loop else 1):
        out = [x.copy()]
        for i in range(n):
            for s in range(steps):
                a = w * w * (at((i + (s + 1) / steps) / n) - x) - 2 * z * w * v; v = v + a * dt; x = x + v * dt
            out.append(x.copy())
    return np.array(out)


def basis(d, side):
    x = nrm(d); z = nrm(np.cross(x, side)); return np.stack([x, np.cross(z, x), z], 1)


def solve(j, stance, ch):
    """rest joints + channel values -> rigid 4x4 (deform) matrix per bone"""
    g = lambda k: V(ch.get(k, (0, 0, 0))) + V(stance.get(k, (0, 0, 0)))
    M = {}

    def put(b, R, a, to): m = np.eye(4); m[:3, :3] = R; m[:3, 3] = to - R @ a; M[b] = m
    Rp = eul(*g("pr")); P = j["pel"]; put("pelvis", Rp, P, P + g("pel")); ap = lambda b, p: (M[b] @ np.r_[p, 1])[:3]
    waist = P * .75 + j["che"] * .25; Rc = Rp @ eul(*g("cr")); put("chest", Rc, waist, ap("pelvis", waist))
    neck = j["che"] * .45 + j["hd"] * .55; put("head", Rc @ eul(*g("hr")), neck, ap("chest", neck))

    def limb(a0, b0, c0, a1, c1, pole, names):
        l1, l2 = np.linalg.norm(b0 - a0), np.linalg.norm(c0 - b0); d = c1 - a1; D = np.linalg.norm(d); D2 = np.clip(D, abs(l1 - l2) + .02, (l1 + l2) * .995); u = nrm(d); c1 = a1 + u * D2
        k = (l1 * l1 - l2 * l2 + D2 * D2) / (2 * D2); h = math.sqrt(max(l1 * l1 - k * k, 0)); p = nrm(pole - u * np.dot(pole, u)); b1 = a1 + u * k + p * h
        n0 = nrm(np.cross(b0 - a0, c0 - b0)); n1 = nrm(np.cross(b1 - a1, c1 - b1))
        for nme, x0, y0, x1, y1 in ((names[0], a0, b0, a1, b1), (names[1], b0, c0, b1, c1)):
            put(nme, basis(y1 - x1, n1) @ basis(y0 - x0, n0).T, x0, x1)
        return c1
    for s in "LR":
        a, e, h = j["sh" + s], j["el" + s], j["ha" + s]
        k = np.dot(e - a, nrm(h - a)); pole = nrm(e - a - nrm(h - a) * k)
        w = limb(a, e, h, ap("chest", a), ap("chest", h + g("h" + s)), Rc @ pole, ("arm" + s, "fore" + s)); put("hand" + s, Rc @ eul(*g("h%sr" % s)), h, w)
        a, e, h = j["hp" + s], j["kn" + s], j["ft" + s]; k = np.dot(e - a, nrm(h - a)); pole = nrm(nrm(e - a - nrm(h - a) * k) + V(0, -1, 0))
        ankle = h + V(0, 0, .02); tg = ankle + g("f" + s)
        w = limb(a, e, ankle, ap("pelvis", a), tg, Rp @ pole, ("thigh" + s, "shin" + s)); put("foot" + s, eul(*g("f%sr" % s)), ankle, w)
    return np.array([M[b] for b in BONES])


def bake(kind, joints, stance):
    """name -> (loops, array frames x bones x 4 x 4)"""
    j = {k: V(v) for k, v in joints.items() if k not in ("hr",)}; out = {}
    for name, (sec, loop, ch) in clips(kind).items():
        n = int(round(sec * FPS)); T = {c: track(k, n, loop, SPRING[c]) for c, k in ch.items()}
        out[name] = (loop, np.array([solve(j, stance, {c: t[i] for c, t in T.items()}) for i in range(n + 1)]))
    return out
