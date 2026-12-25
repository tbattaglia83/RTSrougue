"""Builds every sound effect in assets/sfx. The music is made by make_music.py.

  1. Unpack Kenney's Impact, Interface and Sci-fi sounds (CC0, kenney.nl) somewhere outside the repo and decode each:
     blender -b --factory-startup -P tools/sound_files.py -- read <folder> <work>/impact.npz     (then interface.npz, scifi.npz)
  2. SFX_PACKS=<work> BLENDER=<blender> python tools/make_sfx.py [names...]      without names: everything

Short sounds become <kind>_<number>.wav (mono, the game gives them a side and a distance); big moments are stereo;
those, loops and anything over 0.9 s are .ogg. A kind is a function below: @sound(variants, loudness).
"""
import os
import subprocess
import sys
import wave
import numpy as np
import sfx_kit as K
from sfx_kit import *

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("SFX_OUT", os.path.join(HERE, "..", "assets", "sfx"))
KINDS = {}


def sound(count, lufs=-16, ogg=0, loop=False):
    def keep(f):
        KINDS[f.__name__] = (f, count, lufs, ogg, loop)
        return f
    return keep


def u(a, b): return K.uni(a, b)


# ================================================================= steel, wood, flesh
@sound(5)
def sword_shield(i):
    """A blade caught on a wooden shield with an iron rim."""
    return reverb(mix((snap(.5), .011, 1.0), 
        (any_of("impact_wood_heavy", (1, 4), i), .012, 1.0), (tilt(any_of("impact_plank_medium", (3, 6), i + 2), 900, 6), .012, .5),
        (tilt(any_of("impact_metal_medium", (-1, 2), i), 1500, 6), .010, .55), (blade(.6, u(1150, 1500), .32, .8), .012, .13),
        (swish(.09, 700, 3000), 0, .12)), "yard", .2)


@sound(5)
def sword_armour(i):
    """Steel on steel: a hard crack, the ring of both, and a scrape as they slide off."""
    sc = glide_bp(white(.16), np.linspace(u(5200, 6500), u(3000, 3800), n_of(.16)), 3) * hit_env(.16, .02, .16)
    return reverb(mix((snap(.7), .005, 1.0), 
        (tilt(any_of("impact_metal_heavy", (4, 8), i), 1200, 8), .006, .9), (tilt(any_of("impact_plate_medium", (3, 7), i + 1), 1500, 6), .006, .45),
        (blade(.9, u(1500, 2100), .55, .95), .006, .2), (blade(.7, u(2300, 2700), .35, .9), .010, .10), (sc, .02, .5)), "yard", .22)


@sound(5)
def sword_flesh(i):
    """Leather and what is under it."""
    wet = bp(white(.07), 700, 3600, 1) * hit_env(.07, .004, .06)
    return reverb(mix(
        (swish(.12, 600, 3200), 0, .22), (tilt(any_of("impact_punch_medium", (0, 4), i), 700, 6), .055, 1.0),
        (tilt(any_of("impact_soft_medium", (5, 9), i), 500, 6), .055, .5), (tilt(any_of("footstep_carpet", (-2, 2), i), 900, 8), .058, .35), (wet, .058, .5)), "yard", .14)


@sound(5, -17)
def stab(i):
    """A goblin's short knife: quick and light."""
    return reverb(mix((snap(.25), .034, 1.0), 
        (swish(.08, 1200, 4600), 0, .3), (tilt(any_of("impact_generic_light", (0, 5), i), 800, 5), .035, .7), (tilt(any_of("impact_punch_medium", (6, 9), i + 1), 800, 6), .035, .55),
        (blade(.25, u(2600, 3300), .16, .7), .035, .05)), "yard", .14)


@sound(4)
def cleave_wood(i):
    """An edge biting into a wall or a roof beam."""
    return reverb(mix((snap(.45, 1500, 9000), .029, 1.0), 
        (swish(.1, 500, 2200), 0, .15), (tilt(any_of("impact_wood_heavy", (-2, 2), i), 900, 9), .03, 1.0), (tilt(any_of("impact_mining", (0, 4), i), 900, 8), .03, .5),
        (creak(.12, 260, 120), .06, .10), (tilt(any_of("impact_wood_light", (-5, 2), i), 900, 4), .09 + u(0, .04), .22)), "yard", .22)


@sound(4)
def tusk_hit(i):
    """A tusker's head going through something."""
    return reverb(mix(
        (any_of("impact_punch_heavy", (-4, -1), i), .0, 1.0), (tilt(any_of("impact_wood_heavy", (-5, -2), i), 800, 8), .004, .6), (any_of("impact_soft_heavy", (-2, 2), i), 0, .8),
        (tilt(any_of("impact_plank_medium", (-3, 1), i), 900, 8), .015, .45), (drum(58, .5, .35, .5, .1, 500), 0, .3)), "yard", .22)


@sound(5, -17)
def crossbow(i):
    """The nut lets go, the string slams the stock, the bolt leaves."""
    f = u(150, 185)
    t = T(.22)
    string = np.sin(2 * np.pi * np.cumsum(f * (1 + .5 * np.exp(-t / .018))) / SR) * hit_env(.22, .0006, .12)
    string = string + modes([f * 2.03, f * 3.1, f * 4.2, f * 6.4], [.08, .06, .05, .03], [.6, .5, .35, .3], .22)
    bolt = glide_bp(white(.2), np.linspace(u(3800, 4600), 1400, n_of(.2)), 1.6) * hit_env(.2, .012, .2)
    return reverb(mix((snap(.5), 0, 1.0), 
        (tilt(any_of("impact_wood_light", (5, 9), i), 1500, 9), 0, .7), (tilt(any_of("impact_wood_medium", (3, 7), i), 1200, 8), .006, .65),
        (string, .004, .55), (bolt, .008, .55)), "yard", .2)


@sound(4, -20)
def bolt_hit(i):
    """The other end of a crossbow shot."""
    return reverb(mix((snap(.25, 1500, 9000), 0, 1.0), (tilt(any_of("impact_wood_light", (-4, 0), i), 900, 6), 0, .8), (tilt(any_of("impact_punch_medium", (5, 8), i), 700, 5), 0, .6),
        (modes([u(170, 230), u(420, 520)], [.1, .06], [1, .5], .14), .003, .2)), "yard", .12)


@sound(3)
def ballista(i):
    """The watchtower's big bow on its wooden frame."""
    t = T(.4)
    f = u(78, 92)
    string = np.sin(2 * np.pi * np.cumsum(f * (1 + .6 * np.exp(-t / .03))) / SR) * hit_env(.4, .001, .28) + modes([f * 2.02, f * 3.05, f * 5.1], [.16, .12, .07], [.6, .5, .4], .4)
    bolt = glide_bp(white(.32), np.linspace(2900, 900, n_of(.32)), 1.4) * hit_env(.32, .02, .32)
    return reverb(mix((snap(.4), 0, 1.0), (tilt(any_of("impact_wood_heavy", (0, 3), i), 900, 8), 0, .8), (string, .004, .6), (bolt, .012, .6), (tilt(any_of("impact_plank_medium", (0, 3), i), 900, 6), .05, .3)), "yard", .22)


@sound(3)
def catapult(i):
    """Rope, arm, crossbar."""
    rope = glide_bp(white(.42), curve([(0, 300), (.17, 1500), (.42, 350)], .42), 1.2) * curve([(0, 0), (.16, 1), (.42, 0)], .42) * 1.6
    return reverb(mix((snap(.35, 1500, 8000), .169, 1.0), 
        (tilt(any_of("impact_metal_medium", (-6, -3), i), 900, 5), 0, .35), (creak(.18, 180, 420), .0, .25), (rope, .02, .45),
        (any_of("impact_wood_heavy", (-7, -4), i), .17, 1.0), (tilt(any_of("impact_plank_medium", (-6, -3), i), 700, 7), .17, .7), (drum(62, .4, .3, .4, .1, 500), .17, .35),
        (creak(.3, 70, 40), .26, .12)), "yard", .28)


@sound(3)
def wagon_shot(i):
    """The siege wagon's own sling: shorter, with chains."""
    chain = mix(*[(any_of("impact_metal_light", (-6, -1)), .04 * k + u(0, .02), .14 * .82 ** k) for k in range(6)])
    air = glide_bp(white(.3), curve([(0, 400), (.1, 1900), (.3, 500)], .3), 1.2) * curve([(0, 0), (.09, 1), (.3, 0)], .3) * 1.6
    return reverb(mix((any_of("impact_wood_heavy", (-4, -1), i), 0, 1.0), (tilt(any_of("impact_plate_heavy", (-4, 0), i), 800, 5), .002, .4), (air, .01, .5), (chain, .05, 1.0)), "yard", .24)


@sound(4)
def rock_hit(i):
    """A boulder lands: a blow to the ground, then earth and stones coming down."""
    bits = mix((snap(.35, 900, 7000, .03), 0, 1.0), *[(tilt(any_of("impact_mining", (3, 12)), 900, 5), .06 + .42 * rng.random() ** 1.6, .22 * rng.random() + .05) for _ in range(9)])
    dirt = bp(pink(.7), 300, 3800, 1) * hit_env(.7, .01, .6)
    return reverb(mix(
        (any_of("impact_soft_heavy", (-4, 0), i), 0, 1.0), (tilt(any_of("impact_mining", (-4, -1), i), 700, 6), 0, .9), (any_of("impact_punch_heavy", (-7, -4), i), 0, .8),
        (drum(46, .6, .4, .8, .1, 400), 0, .5), (dirt, .008, .5), (bits, 0, 1.0)), "field", .3)


@sound(3, -20)
def jar_throw(i):
    """An arm goes over, a wick hisses past."""
    hiss = glide_bp(white(.42), curve([(0, 2500), (.15, 5200), (.42, 2400)], .42), .9) * curve([(0, 0), (.1, 1), (.42, 0)], .42)
    return mix((swish(.3, 300, 1500, 1.2, .4), 0, .8), (hiss, .08, .22), (voice(.16, [(0, 150), (.16, 105)], [(0, "uh"), (.16, "o")], [(0, 0), (.03, 1), (.16, 0)], 1.2, .5, .6, .2, .6, .4), .01, .35))


@sound(5)
def jar_break(i):
    """A clay jar of burning pitch: crack, shards, and the whoomph when it catches."""
    whoomph = lp(pink(.8), 900, 2) * curve([(0, 0), (.05, 1), (.2, .55), (.8, 0)], .8) + .5 * lp(pink(.8), 160, 2) * curve([(0, 0), (.06, 1), (.35, 0), (.8, 0)], .8)
    shards = mix((snap(.6), 0, 1.0), *[(tilt(any_of("impact_glass_light", (-9, -2)), 1500, -2), .03 + .2 * rng.random() ** 1.5, .10 + .12 * rng.random()) for _ in range(6)])
    return reverb(mix(
        (tilt(any_of("impact_glass_medium", (-6, -3), i), 1200, 5), 0, .8), (tilt(any_of("impact_plank_medium", (5, 8), i), 1200, 5), 0, .6), (any_of("impact_punch_medium", (-3, 0), i), 0, .4),
        (shards, 0, 1.0), (whoomph, .03, 1.1), (crackle(.75, 34) * curve([(0, .2), (.1, 1), (.75, 0)], .75), .06, .5)), "yard", .2)


@sound(3, -18)
def spear_throw(i):
    """The spike tower lets one go."""
    return reverb(mix((creak(.1, 200, 500), 0, .25), (swish(.34, 380, 2100, 1.6, .35), .03, .8), (tilt(any_of("impact_wood_medium", (-2, 2), i), 1000, 7), .05, .8)), "yard", .2)


@sound(4)
def blast(i):
    """Fire and powder: what items, bombs and falling stars do."""
    boom = pack("explosion_crunch_%03d" % [0, 1, 3, 2][i], u(-3, 0))
    boom = boom[:n_of(1.3)]
    return reverb(mix((fade(tilt(boom, 900, 4), .0005, .3), 0, 1.0), (drum(44, .7, .5, .9, .2, 500), 0, .55), (crackle(.8, 30) * curve([(0, .2), (.1, 1), (.8, 0)], .8), .07, .35)), "field", .28)


@sound(3)
def slam(i):
    """The Stronghold's foot, or something as heavy."""
    bits = mix(*[(tilt(any_of("impact_mining", (-2, 8)), 900, 5), .06 + .7 * rng.random() ** 1.5, .12 + .16 * rng.random()) for _ in range(12)])
    low = fade(pack("low_frequency_explosion_%03d" % (i % 2), u(0, 3))[:n_of(1.2)], .001, .5)
    return reverb(mix((low, 0, .8), (any_of("impact_soft_heavy", (-7, -4), i), 0, 1.0), (tilt(any_of("impact_mining", (-8, -5), i), 600, 5), .004, .9), (drum(38, .9, .7, .9, .05, 300), 0, .6), (bits, 0, .9)), "field", .35)


# ================================================================= feet, wheels, wings
def feet(kind, count, spread, semi, i, high=0):
    return mix(*[(tilt(any_of(kind, semi, i + k), 700, high), spread * (k + u(-.3, .3) + .3) / count, u(.55, 1)) for k in range(count)])


@sound(6, -21)
def steps_men(i):
    """A few men in boots, with something of iron on them."""
    jingle = mix(*[(any_of("impact_metal_light", (4, 10)), u(0, .3), u(.03, .07)) for _ in range(3)])
    return mix((feet("footstep_grass", 3, .34, (-1, 3), i, 5), 0, 1.0), (feet("impact_soft_medium", 3, .34, (3, 7), i, 4), 0, .3), (jingle, 0, 1.0))


@sound(5, -23)
def steps_goblin(i):
    """Many small bare feet."""
    return feet("footstep_carpet", 5, .3, (3, 9), i, 5) + 0


@sound(5, -20)
def steps_orc(i):
    """Heavy, slower, hide and wood knocking together."""
    knock = mix(*[(any_of("impact_wood_light", (-6, -2)), u(0, .3), u(.05, .11)) for _ in range(2)])
    return mix((feet("footstep_grass", 3, .4, (-7, -3), i, 4), 0, .9), (feet("impact_soft_medium", 3, .4, (-2, 2), i, 5), 0, .7), (knock, 0, 1.0))


@sound(5, -18)
def step_beast(i):
    """A tusker's foot."""
    return reverb(mix((any_of("impact_soft_heavy", (-1, 3), i), 0, 1.0), (tilt(any_of("footstep_grass", (-9, -6), i), 500, 6), .005, .6), (any_of("impact_punch_heavy", (-9, -6), i), 0, .4)), "yard", .15)


@sound(4, -15)
def step_giant(i):
    """The Walking Stronghold: the ground first, then all its timber."""
    wood = mix(*[(tilt(any_of("impact_plank_medium", (-6, 1)), 700, 4), .1 + .5 * rng.random(), .10 + .12 * rng.random()) for _ in range(6)])
    return reverb(mix((any_of("impact_soft_heavy", (-9, -6), i), 0, 1.0), (any_of("impact_soft_heavy", (-4, -1), i + 1), .012, .8), (drum(34, .9, .7, .7, .03, 260), 0, .7), (wood, .05, 1.0), (creak(.6, 48, 26), .15, .28)), "field", .35)


def flap(d, lo, hi, soft):
    up = curve([(0, 0), (d * .35, 1), (d * .55, .5), (d, 0)], d, .01)
    a = glide_bp(pink(d, .3), lo + (hi - lo) * up, .8) * up * 2.2
    return a + bp(white(d), 1500, 5200, 1) * up ** 3 * (.05 if soft else .22) + lp(pink(d), 170) * up * .8


@sound(4, -21)
def wings_owl(i):
    """Two soft, wide beats."""
    return mix((flap(.3, 160, 620, True), 0, 1.0), (flap(.26, 140, 520, True), .34 + u(-.02, .02), .7))


@sound(4, -21)
def wings_vulture(i):
    """Leathery and ragged."""
    snap = any_of("footstep_carpet", (-3, 1), i)
    return mix((flap(.2, 260, 1100, False), 0, 1.0), (tilt(snap, 800, 4), .07, .22), (flap(.18, 240, 900, False), .24 + u(-.02, .02), .8), (tilt(snap, 800, 4), .31, .16))


def round_loop(x, over=.6):
    """Folds the end over the beginning, so it can go round for ever."""
    m = n_of(over)
    k = np.linspace(0, 1, m)
    a, b = np.sin(k * np.pi / 2), np.cos(k * np.pi / 2)
    if x.ndim > 1:
        a, b = a[:, None], b[:, None]
    y = x[:-m].copy()
    y[:m] = x[:m] * a + x[-m:] * b
    return y


@sound(1, -20, 96, True)
def wagon_roll(i):
    """Iron tyres on a track, an axle that wants grease."""
    d = 6.6
    rumble = lp(pink(d, .8), 260) * (.7 + .3 * np.interp(T(d), np.arange(0, d + .2, .09), rng.random(len(np.arange(0, d + .2, .09)))))
    grit = bp(white(d), 700, 3800, 1) * (.4 + .6 * np.interp(T(d), np.arange(0, d + .2, .05), rng.random(len(np.arange(0, d + .2, .05))) ** 2)) * .3
    knocks = mix((np.zeros(n_of(d)), 0, 0), *[(tilt(any_of("impact_wood_medium", (-6, 0)), 800, 4), u(0, d - .5), u(.05, .22)) for _ in range(34)])[:n_of(d)]
    chain = mix((np.zeros(n_of(d)), 0, 0), *[(any_of("impact_metal_light", (-8, -2)), u(0, d - .6), u(.01, .04)) for _ in range(16)])[:n_of(d)]
    axle = mix((np.zeros(n_of(d)), 0, 0), *[(creak(.34, 150 * u(.9, 1.1), 210), .25 + k * 1.1 + u(-.04, .04), .10) for k in range(6)])[:n_of(d)]
    return round_loop(rumble * 1.2 + grit + knocks + chain + axle)


@sound(2, -17)
def wagon_plant(i):
    """Struts down, pegs in."""
    peg = [(tilt(any_of("impact_wood_medium", (-3, 1), k), 1000, 8), .42 + .17 * k + u(-.01, .01), .6) for k in range(2 + i)]
    return reverb(mix((creak(.35, 90, 190), 0, .4), (tilt(any_of("impact_plate_heavy", (-5, -2), i), 800, 4), .3, .5), (any_of("impact_wood_heavy", (-4, -1), i), .31, .9), *peg), "yard", .2)


# ================================================================= throats
def orc(d, f, mouth, amp, size=1.32, rough=.55, growl=.75, breath=.18, effort=.85, press=.7, hz=None):
    return voice(d, f, mouth, amp, size, rough, growl, breath, effort, press, hz)


@sound(5, -17)
def die_orc(i):
    d = u(.45, .7)
    f = u(118, 150)
    x = orc(d, [(0, f * .8), (.06, f * 1.25), (d, f * .5)], [(0, "uh"), (.1, ["ae", "a", "aw", "a", "uh"][i]), (d, "o")], [(0, 0), (.03, 1), (d * .55, .7), (d, 0)])
    return reverb(mix((x, 0, 1.0), (any_of("impact_soft_heavy", (2, 5), i), d * .7, .45), (tilt(any_of("footstep_grass", (-6, -3), i), 600, 4), d * .72, .4)), "yard", .22)


@sound(5, -19)
def die_goblin(i):
    d = u(.26, .42)
    f = u(330, 440)
    x = voice(d, [(0, f * .8), (.05, f * 1.35), (d * .5, f * 1.1), (d, f * .6)], [(0, "i"), (.08, ["ae", "e", "a", "i", "e"][i]), (d, "uh")], [(0, 0), (.015, 1), (d * .5, .7), (d, 0)], .74, .45, .35, .14, .9, .35)
    return reverb(mix((x, 0, 1.0), (any_of("impact_punch_medium", (3, 7), i), d * .75, .3)), "yard", .2)


@sound(5, -18)
def die_man(i):
    d = u(.3, .5)
    f = u(150, 190)
    x = voice(d, [(0, f), (.05, f * 1.22), (d, f * .62)], [(0, "uh"), (.08, ["a", "uh", "ae", "uh", "aw"][i]), (d, "uh")], [(0, 0), (.015, 1), (d * .45, .6), (d, 0)], u(.98, 1.06), .22, .12, .14, .75, .15)
    return reverb(mix((x, 0, 1.0), (tilt(any_of("impact_punch_medium", (0, 3), i), 600, 4), d * .7, .5), (tilt(any_of("impact_plate_light", (-5, -2), i), 1000, 0), d * .74, .25)), "yard", .2)


@sound(3, -15)
def die_beast(i):
    d = u(1.0, 1.35)
    f = u(78, 92)
    x = orc(d, [(0, f * .9), (.12, f * 1.45), (d * .5, f), (d, f * .45)], [(0, "o"), (.15, "a"), (d * .6, "aw"), (d, "u")], [(0, 0), (.06, 1), (d * .5, .75), (d, 0)], 1.8, .6, .6, .25, .8, .7)
    return reverb(mix((x, 0, 1.0), (any_of("impact_soft_heavy", (-3, 0), i), d * .75, 1.0), (tilt(any_of("footstep_grass", (-9, -6), i), 500, 5), d * .76, .6)), "field", .3)


def screech(d, f, i):
    return voice(d, [(0, f * .8), (.07, f * 1.2), (d * .6, f), (d, f * .62)], [(0, "e"), (.08, "ae"), (d, "e")], [(0, 0), (.02, 1), (d * .7, .6), (d, 0)], .42, .75, .75, .5, 1.0, .7, u(70, 95))


@sound(3, -18)
def die_bird(i):
    d = u(.4, .6)
    return reverb(mix((screech(d, u(620, 760), i), 0, 1.0), (flap(.2, 260, 1100, False), .12, .4), (flap(.18, 260, 900, False), .3, .4), (any_of("impact_soft_medium", (0, 3), i), d + .08, .6)), "field", .25)


@sound(3, -20)
def screech_vulture(i):
    return reverb(screech(u(.35, .6), u(560, 720), i), "field", .3)


@sound(3, -21)
def hoot(i):
    """The owl knight's mount."""
    f = u(330, 385)

    def one(d, f):
        t = T(d)
        fr = curve([(0, f * .93), (d * .25, f), (d, f * .94)], d, .02)
        a = curve([(0, 0), (d * .25, 1), (d * .7, .8), (d, 0)], d, .03)
        ph = 2 * np.pi * np.cumsum(fr) / SR
        return (np.sin(ph) + .16 * np.sin(2 * ph) + .07 * np.sin(3 * ph) + bp(white(d), 300, 900, 1) * .35) * a
    seq = [[(0, .16, 1), (.24, .42, 1)], [(0, .5, 1)], [(0, .13, 1), (.2, .13, 1), (.4, .4, .97)]][i]
    return reverb(mix(*[(one(d, f * k), at, 1.0) for at, d, k in seq]), "field", .35)


@sound(4, -16)
def charge_beast(i):
    """A tusker snorts and comes on."""
    d = u(.7, .95)
    f = u(66, 82)
    snort = bp(white(.24), 250, 2400, 1) * curve([(0, 0), (.03, 1), (.12, .4), (.24, 0)], .24) * (1 - .6 * np.abs(np.sin(2 * np.pi * 26 * T(.24))))
    x = orc(d, [(0, f), (d * .3, f * 1.5), (d, f * .8)], [(0, "u"), (d * .3, "o"), (d * .7, "a"), (d, "o")], [(0, 0), (.1, .8), (d * .5, 1), (d, 0)], 1.7, .5, .7, .25, .85, .75)
    return reverb(mix((snort, 0, .7), (x, .18, 1.0)), "field", .28)


@sound(4, -19)
def growl_orc(i):
    """Orcs talking to themselves on the way into a fight."""
    d = u(.35, .6)
    f = u(82, 104)
    v = [("uh", "aw"), ("o", "a"), ("er", "uh"), ("a", "er")][i]
    return reverb(orc(d, [(0, f), (d * .35, f * 1.2), (d, f * .75)], [(0, v[0]), (d * .5, v[1]), (d, "u")], [(0, 0), (.04, 1), (d * .6, .8), (d, 0)]), "yard", .2)


@sound(4, -21)
def chatter_goblin(i):
    """Two or three yaps."""
    out = []
    at = 0
    for k in range(2 + i % 2):
        d = u(.07, .13)
        f = u(300, 430)
        out.append((voice(d, [(0, f), (d * .4, f * 1.3), (d, f * .8)], [(0, "i"), (d * .5, ["e", "ae", "i", "a"][(i + k) % 4]), (d, "uh")], [(0, 0), (.012, 1), (d * .7, .6), (d, 0)], .72, .35, .4, .12, .9, .3), at, u(.7, 1)))
        at += d + u(.03, .08)
    return reverb(mix(*out), "yard", .18)


def roar(d, f, size, i):
    """Three throats of one beast, and the wind it moves."""
    parts = []
    for k, (fr, g, sz) in enumerate(((1, 1, 1), (1.49, .45, .8), (.5, .6, 1.25))):
        x = orc(d, [(0, f * fr * .8), (d * .2, f * fr * 1.3), (d * .6, f * fr * 1.1), (d, f * fr * .55)], [(0, "u"), (d * .2, "o"), (d * .4, "a"), (d * .8, "aw"), (d, "u")],
                [(0, 0), (d * .18, .8), (d * .4, 1), (d * .7, .7), (d, 0)], size * sz, .7, .65, .35, .9, .8, [None, 31, 24][k])
        parts.append((x, .01 * k, g))
    air = bp(pink(d), 200, 2600, 1) * curve([(0, 0), (d * .35, 1), (d, 0)], d, .05) * 1.2
    return mix(*parts, (air, 0, .5))


@sound(3, -13)
def roar_boss(i):
    d = [1.9, 2.3, 1.6][i]
    x = roar(d, [58, 52, 64][i], 2.1, i)
    return reverb(mix((x, 0, 1.0), (drum(36, 1.2, 1.0, .3, 0, 200), .15, .5)), "valley", .35, True)


def warband(d, voices, f=98):
    """Many orcs shouting at once, none together."""
    out = []
    for k in range(voices):
        dd = d * u(.6, .95)
        ff = f * u(.8, 1.35)
        x = orc(dd, [(0, ff), (dd * .3, ff * 1.45), (dd, ff * .8)], [(0, "u"), (dd * .3, ["a", "aw", "ae"][k % 3]), (dd, "o")], [(0, 0), (dd * .2, 1), (dd * .7, .8), (dd, 0)], u(1.15, 1.5))
        out.append((pan(x, u(-.8, .8)), u(0, d * .3), u(.5, 1)))
    return mix(*out)


@sound(2, -14)
def war_shout(i):
    return reverb(mix((warband(1.5, 9, [98, 90][i]), 0, 1.0), (drum(52, 1.0, .7, .4, .5), 0, .5), (drum(52, 1.0, .7, .4, .5), .4, .5)), "valley", .35, True)


# what the player's people answer. Grunts, no words.
def man(d, f, mouth, amp, size=1.0, **kw):
    o = dict(rough=.1, growl=.0, breath=.09, effort=.55, press=.08)
    o.update(kw)
    return voice(d, f, mouth, amp, size, **o)


@sound(6, -20)
def yes_villager(i):
    """Hup, mh-hm, hoh: a good-natured answer."""
    f = [142, 150, 128, 156, 135, 146][i]
    if i in (1, 4):       # two notes through the nose
        a = man(.13, [(0, f), (.13, f * .92)], [(0, "m"), (.13, "m")], [(0, 0), (.03, 1), (.10, .7), (.13, 0)], 1.02)
        b = man(.2, [(0, f * 1.05), (.07, f * 1.28), (.2, f * 1.1)], [(0, "m"), (.05, "uh"), (.2, "m")], [(0, 0), (.025, 1), (.12, .7), (.2, 0)], 1.02)
        x = mix((a, 0, .8), (b, .16, 1.0))
    elif i in (0, 3):     # hup
        h = bp(white(.05), 700, 3000, 1) * curve([(0, 0), (.03, 1), (.05, .3)], .05)
        x = mix((h, 0, .25), (man(.15, [(0, f), (.05, f * 1.3), (.15, f * 1.15)], [(0, "uh"), (.12, "uh"), (.15, "u")], [(0, 0), (.02, 1), (.11, .85), (.135, 0), (.15, 0)], 1.0, effort=.75), .035, 1.0))
    else:                 # hoh
        h = bp(white(.06), 500, 2400, 1) * curve([(0, 0), (.03, 1), (.06, .3)], .06)
        x = mix((h, 0, .22), (man(.24, [(0, f * .95), (.06, f * 1.2), (.24, f * .85)], [(0, "o"), (.1, "o"), (.24, "u")], [(0, 0), (.025, 1), (.14, .7), (.24, 0)], 1.04), .04, 1.0))
    return reverb(x, "room", .25)


@sound(5, -19)
def yes_soldier(i):
    """Shorter, from the chest, mail moving."""
    f = [112, 124, 104, 118, 128][i]
    d = [.17, .13, .22, .15, .19][i]
    h = bp(white(.04), 500, 2600, 1) * curve([(0, 0), (.025, 1), (.04, .3)], .04)
    x = man(d, [(0, f), (d * .3, f * 1.25), (d, f * .85)], [(0, "uh"), (d * .5, ["a", "uh", "o", "ae", "aw"][i]), (d, "uh")], [(0, 0), (.015, 1), (d * .6, .8), (d, 0)], 1.1, effort=.85, rough=.18, growl=.12, press=.25)
    return reverb(mix((h, 0, .3), (x, .03, 1.0), (any_of("impact_metal_light", (2, 6), i), .05, .10), (any_of("impact_soft_medium", (3, 6), i), .04, .25)), "room", .22)


@sound(3, -21)
def yes_friar(i):
    """A hummed fifth, as if he had been singing anyway."""
    f = [131, 147, 123][i]
    a = man(.3, [(0, f), (.3, f)], [(0, "m"), (.1, "o"), (.3, "o")], [(0, 0), (.06, .9), (.22, .8), (.3, 0)], 1.05, effort=.25, breath=.05)
    b = man(.5, [(0, f * 1.5), (.5, f * 1.5)], [(0, "o"), (.4, "m"), (.5, "m")], [(0, 0), (.05, 1), (.3, .8), (.5, 0)], 1.05, effort=.25, breath=.05)
    return reverb(mix((a, 0, .8), (b, .26, 1.0)), "hall", .35)


@sound(2, -19)
def yes_wagon(i):
    """The driver clicks his tongue and the whole thing groans."""
    return reverb(mix((man(.14, [(0, 125), (.14, 105)], [(0, "uh"), (.14, "o")], [(0, 0), (.02, 1), (.14, 0)], 1.08, effort=.8), 0, .8), (creak(.4, 80, 150), .12, .35), (any_of("impact_wood_medium", (-4, -1), i), .2, .5)), "room", .2)


# ================================================================= a village at work
@sound(6, -19)
def chop(i):
    return reverb(mix((snap(.45, 1800, 10000), .019, 1.0), (swish(.08, 400, 1600), 0, .1), (tilt(any_of("impact_wood_heavy", (2, 6), i), 1000, 10), .02, 1.0), (tilt(any_of("impact_mining", (6, 10), i), 1200, 5), .02, .35),
        (modes([u(410, 480), u(900, 1050)], [.07, .04], [1, .5], .1), .021, .25), (tilt(any_of("impact_wood_light", (0, 6), i), 1200, 4), .1 + u(0, .05), .12)), "field", .22)


@sound(6, -19)
def mine(i):
    """Iron point on rock, chips fall."""
    chips = mix(*[(tilt(any_of("impact_mining", (10, 17)), 1200, 5), .05 + .16 * rng.random(), .08 + .1 * rng.random()) for _ in range(3)])
    return reverb(mix((tilt(any_of("impact_mining", (3, 7), i), 1200, 9), 0, 1.0), (tilt(any_of("impact_metal_light", (-3, 1), i), 1500, 0), 0, .4), (blade(.3, u(1900, 2300), .2, .7), .001, .10), (chips, 0, 1.0)), "hall", .16)


@sound(6, -19)
def hammer(i):
    return reverb(mix((snap(.45, 2000, 11000), 0, 1.0), (tilt(any_of("impact_wood_medium", (0, 4), i), 1200, 9), 0, 1.0), (tilt(any_of("impact_metal_light", (-7, -3), i), 1500, -2), 0, .5), (any_of("impact_wood_heavy", (3, 6), i), 0, .4)), "yard", .25)


@sound(2, -16)
def tree_fall(i):
    """It cracks, leans, comes down through its own branches."""
    d = 1.15
    cracks = [(tilt(any_of("impact_wood_light", (-4, 4)), 900, 6), t, .3) for t in (0, .13, .21, .5, .74)]
    leaves = bp(white(1.5), 1200, 7500, 1) * curve([(0, 0), (.6, .25), (1.0, 1), (1.12, .8), (1.5, 0)], 1.5) * (.6 + .4 * np.interp(T(1.5), np.arange(0, 1.6, .03), rng.random(len(np.arange(0, 1.6, .03)))))
    return reverb(mix(*cracks, (creak(.9, 60, 150), .02, .5), (leaves, 0, .45), (any_of("impact_soft_heavy", (-2, 1), i), d, 1.0), (any_of("impact_wood_heavy", (-7, -4), i), d + .01, .8), (tilt(any_of("footstep_grass", (-7, -4), i), 600, 6), d + .02, .6)), "field", .3)


@sound(4, -20)
def coins(i):
    """A purse set down."""
    c = [(coin(u(2500, 4100), .4), u(0, .22) ** 1.0, u(.25, .7)) for _ in range(5 + i)]
    return reverb(mix((any_of("impact_soft_medium", (4, 8), i), 0, .5), (any_of("footstep_carpet", (2, 5), i), .0, .3), *c), "room", .2)


@sound(3, -17)
def place(i):
    """Stakes and the first beams dropped on the plot."""
    return reverb(mix((snap(.3, 1500, 9000), .009, 1.0), (snap(.25, 1500, 9000), .12, 1.0), (any_of("impact_soft_heavy", (1, 4), i), 0, .8), (tilt(any_of("impact_plank_medium", (-2, 1), i), 900, 7), .01, .9), (tilt(any_of("impact_plank_medium", (1, 4), i + 1), 900, 6), .12 + u(0, .03), .55), (tilt(any_of("impact_wood_medium", (-2, 2), i), 900, 6), .23 + u(0, .03), .4)), "yard", .25)


@sound(2, -16)
def finished(i):
    """Last nail, and the village bell."""
    b = church_bell(523.3 if i == 0 else 587.3, 1.5, .9)
    return reverb(mix((any_of("impact_wood_medium", (0, 3), i), 0, .8), (any_of("impact_wood_medium", (1, 4), i + 1), .14, .9), (b, .3, .42), (pluck(293.7 if i == 0 else 329.6, 1.0), .3, .25), (pluck(440, 1.0), .38, .25)), "yard", .3, True)


@sound(4, -14)
def collapse(i):
    """A house goes: the roof beams first, walls after, dust last."""
    d = 1.5
    beams = [(tilt(any_of("impact_plank_medium", (-7, 1)), 800, 6), .75 * rng.random() ** .9, u(.25, .75)) for _ in range(9)] + [(tilt(any_of("impact_wood_heavy", (-7, -1)), 800, 6), .85 * rng.random(), u(.3, .8)) for _ in range(6)]
    stones = [(tilt(any_of("impact_mining", (-5, 5)), 800, 5), .15 + .9 * rng.random(), u(.12, .5)) for _ in range(9)]
    dust = bp(pink(d), 250, 3000, 1) * curve([(0, .2), (.4, 1), (d, 0)], d)
    return reverb(mix((creak(.4, 70, 190), 0, .35), *beams, *stones, (any_of("impact_soft_heavy", (-5, -2), i), .5, 1.1), (any_of("impact_punch_heavy", (-8, -5), i), .1, .7), (dust, .05, .7), (lp(pink(d, 1), 90) * curve([(0, 0), (.4, 1), (d, 0)], d), 0, .8)), "field", .3)


# ================================================================= clicking on a building
def church_bell(f, d=2.4, bright=1.0):
    """Hum, prime, minor third, fifth, octave and up, each a close pair: that is what makes a bell a bell."""
    r = np.array([.5, 1, 1.19, 1.5, 2, 2.51, 2.66, 3.01, 4.17, 5.43])
    a = np.array([.55, .5, .55, .3, 1, .35, .3, .3, .22, .12]) * bright ** np.arange(10)
    k = np.array([1.3, 1.0, .8, .6, .75, .4, .35, .3, .2, .12]) * d
    return modes(np.repeat(f * r, 2) * np.tile([1, 1.0018], 10), np.repeat(k, 2), np.repeat(a, 2) * np.tile([1, .6], 10), d, .0008) * .25 + mix((np.zeros(n_of(d)), 0, 0), (tilt(any_of("impact_metal_medium", (0, 3)), 1500, 3), 0, .12))[:n_of(d)]


@sound(1, -21)
def pick_keep(i):
    return reverb(mix((church_bell(392, 1.6), 0, .8), (any_of("impact_wood_heavy", (-4, -3), 0), 0, .3)), "hall", .3)


@sound(1, -21)
def pick_cottage(i):
    latch = tilt(any_of("impact_wood_light", (0, 2), 1), 1200, 5)
    return reverb(mix((latch, 0, .6), (creak(.32, 130, 210), .05, .35), (crackle(.6, 26) * curve([(0, 0), (.2, 1), (.6, 0)], .6), .2, .45)), "room", .3)


@sound(1, -21)
def pick_barracks(i):
    out = glide_bp(white(.34), np.linspace(2600, 6200, n_of(.34)), 3) * curve([(0, 0), (.06, .6), (.28, 1), (.34, 0)], .34)
    return reverb(mix((out, 0, .55), (blade(.8, 1900, .6, .9), .28, .22), (any_of("impact_soft_medium", (3, 4), 0), .0, .4)), "room", .3)


@sound(1, -21)
def pick_siege_yard(i):
    saw = [(bp(white(.13), 900, 5200, 1) * curve([(0, 0), (.05, 1), (.13, 0)], .13) * (1 - .5 * np.abs(np.sin(2 * np.pi * 70 * T(.13)))), .16 * k, .5 if k % 2 else .7) for k in range(3)]
    return reverb(mix(*saw, (any_of("impact_plank_medium", (-2, -1), 1), .52, .8)), "yard", .3)


@sound(1, -21)
def pick_roost(i):
    return reverb(mix((flap(.24, 200, 800, True), 0, .7), (flap(.2, 200, 700, True), .22, .5), (hoot(1), .3, .5)), "room", .2)


@sound(1, -21)
def pick_smithy(i):
    a = lambda f: modes(np.array([1, 2.74, 5.3, 1.7]) * f, [.8, .4, .2, .3], [1, .5, .3, .25], .9)
    return reverb(mix((tilt(any_of("impact_metal_medium", (3, 4), 1), 1200, 4), 0, .7), (a(1180), .001, .22), (tilt(any_of("impact_metal_light", (0, 1), 1), 1200, 0), .17, .3), (a(1240), .33, .16), (any_of("impact_metal_medium", (4, 5), 2), .33, .5)), "room", .25)


@sound(1, -21)
def pick_beacon(i):
    w = lp(pink(.8), 1100) * curve([(0, 0), (.12, 1), (.8, 0)], .8)
    return reverb(mix((w, 0, 1.0), (crackle(.9, 40) * curve([(0, 0), (.1, 1), (.9, 0)], .9), .04, .7)), "yard", .2)


@sound(1, -21)
def pick_watchtower(i):
    return reverb(mix(*[(tilt(any_of("impact_wood_light", (4, 7), k), 1500, 6), .065 * k, .4 + .08 * k) for k in range(4)], (tilt(any_of("impact_wood_medium", (2, 3), 1), 1200, 6), .31, .9), (modes([165, 340], [.2, .12], [1, .5], .25), .31, .25)), "yard", .2)


@sound(1, -21)
def pick_catapult(i):
    return reverb(mix((creak(.5, 70, 170), 0, .5), *[(any_of("impact_metal_medium", (-4, -2), k), .1 * k + .05, .22) for k in range(4)], (any_of("impact_wood_heavy", (0, 1), 1), .5, .7)), "yard", .2)


# ================================================================= friends' magic and abilities
@sound(4, -23)
def heal(i):
    """A friar's blessing: a thin bell and a breath."""
    f = [1174.7, 1318.5, 1568, 1760][i]
    return reverb(mix((modes([f, f * 2.76, f * 1.002], [.8, .3, .7], [1, .25, .6], .7, .006), 0, .5), (glide_bp(white(.5), np.linspace(1500, 4200, n_of(.5)), 2) * curve([(0, 0), (.15, 1), (.5, 0)], .5), 0, .3)), "hall", .35)


@sound(2, -18)
def bless(i):
    """The friars' shield: men's voices on an open fifth over a small bell."""
    f = [146.8, 164.8][i]
    d = 1.1
    c = [(man(d, [(0, f * k * u(.997, 1.003)), (d, f * k)], [(0, "u"), (.3, "o"), (d, "a")], [(0, 0), (.18, 1), (.7, .8), (d, 0)], u(.98, 1.1), effort=.3, breath=.06), u(0, .04), g) for k, g in ((1, .6), (1.5, .6), (2, .45), (1, .5), (1.5, .4))]
    return reverb(mix(*c, (church_bell(f * 4, 1.3, .8), .02, .5)), "hall", .4)


@sound(3, -17)
def rally(i):
    """Soldiers spur themselves on: a shout from several throats and shields struck."""
    f = [120, 132, 126][i]
    d = .36
    c = [(man(d * u(.85, 1.05), [(0, f * k), (.1, f * k * 1.35), (d, f * k)], [(0, "u"), (.08, "a"), (d, "a")], [(0, 0), (.03, 1), (.24, .8), (d * .85, 0)], u(.95, 1.12), effort=1.0, rough=.2, growl=.15, press=.3), u(0, .04), u(.6, 1)) for k in (1, 1.12, .92, 1.26)]
    return reverb(mix(*c, (tilt(any_of("impact_wood_heavy", (0, 2), i), 900, 7), 0, .6), (tilt(any_of("impact_metal_medium", (-2, 1), i), 900, 4), .01, .4)), "yard", .25)


@sound(2, -17)
def stones_volley(i):
    """Owl knights let their load go."""
    return reverb(mix((screech(.3, 520, i), 0, .35), *[(swish(.25, 400, 1900, 1.4, .4), .07 * k, .5) for k in range(5)]), "field", .25)


@sound(3, -20)
def spell(i):
    """Something from an item: a strange low chord that opens."""
    d = .8
    f = [196, 220, 174.6][i]
    x = sum(np.sin(2 * np.pi * f * k * T(d) + 2 * np.sin(2 * np.pi * f * k * 1.5 * T(d)) * np.exp(-T(d) * 5)) for k in (1, 1.5, 2.01)) / 3
    return reverb(mix((x * curve([(0, 0), (.04, 1), (d, 0)], d), 0, .7), (glide_bp(white(d), np.linspace(900, 5000, n_of(d)), 2) * curve([(0, 0), (.2, 1), (d, 0)], d), 0, .5)), "hall", .3)


# ================================================================= wizards, shamans and heroes
@sound(4, -20)
def zap(i):
    """A spark leaves a staff: a short falling whistle with a crackle on it."""
    d = .32
    t = T(d)
    f = [880, 990, 784, 1046][i]
    x = np.sin(2 * np.pi * np.cumsum(f * (1 + 1.6 * np.exp(-t * 22))) / SR) * np.exp(-t * 13)
    return reverb(mix((x, 0, .45), (swish(.26, 900, 5200, 1.6, .3), 0, .8), (crackle(.2, 60, .2), .02, .35)), "yard", .25)


@sound(3, -20)
def zap_orc(i):
    """The same trick by an orc: lower, wetter and with more spit."""
    d = .36
    t = T(d)
    f = [330, 294, 370][i]
    x = np.sin(2 * np.pi * np.cumsum(f * (1 + 1.2 * np.exp(-t * 16))) / SR + 1.6 * np.sin(2 * np.pi * 61 * t)) * np.exp(-t * 10)
    return reverb(mix((x, 0, .55), (swish(.3, 300, 2200, 1.3, .35), 0, .8), (crackle(.22, 45, .3), .03, .4)), "yard", .25)


@sound(4, -21)
def zap_hit(i):
    d = .22
    t = T(d)
    x = bp(white(d), 700, 5200, 1) * np.exp(-t * 26)
    return reverb(mix((x, 0, 1.0), (np.sin(2 * np.pi * [220, 247, 196, 262][i] * t) * np.exp(-t * 24), 0, .6), (crackle(.18, 70, .2), .01, .35)), "yard", .2)


@sound(3, -18)
def frost(i):
    """Water freezing all at once: glass, then a cold breath."""
    g = [2093, 2349, 1865][i]
    c = [(modes([g * k, g * k * 2.71], [.35, .15], [1, .4], .5, .001), u(0, .16), u(.2, .5)) for k in (1, 1.19, 1.5, 1.78, 2.24)]
    return reverb(mix(*c, (glide_bp(white(.8), np.linspace(6500, 1100, n_of(.8)), 2) * curve([(0, 0), (.05, 1), (.8, 0)], .8), 0, .8), (crackle(.3, 90, .3), .02, .5)), "hall", .3)


@sound(3, -18)
def chant(i):
    """An orc sings. It is one note and he means it."""
    f = [82, 92, 74][i]
    d = .95
    x = orc(d, [(0, f), (.12, f * 1.5), (.5, f * 1.5), (d, f)], [(0, "o"), (.3, "a"), (.6, "u"), (d, "o")], [(0, 0), (.06, 1), (.7, .85), (d, 0)], 1.4)
    return reverb(mix((x, 0, 1.0), (drum(70, .5, .35, .4, .4), 0, .6), (drum(78, .5, .35, .4, .4), .42, .5)), "yard", .3)


@sound(2, -16)
def marshal_shout(i):
    """Brannoc puts the mug down and says it, and everybody shouts back."""
    f = [98, 104][i]
    a = man(.5, [(0, f), (.12, f * 1.7), (.5, f * 1.1)], [(0, "u"), (.1, "a"), (.35, "o"), (.5, "o")], [(0, 0), (.04, 1), (.36, .9), (.5, 0)], 1.18, effort=1.0, rough=.25, growl=.2, press=.35)
    c = [(man(.4 * u(.85, 1.05), [(0, 125 * k), (.1, 170 * k), (.4, 120 * k)], [(0, "u"), (.08, "a"), (.4, "a")], [(0, 0), (.03, 1), (.26, .8), (.33, 0)], u(.95, 1.1), effort=1.0, rough=.2, growl=.12, press=.3), .5 + u(0, .05), u(.35, .6)) for k in (1, 1.12, .92, 1.26, 1.05)]
    return reverb(mix((a, 0, 1.0), *c, (tilt(any_of("impact_wood_heavy", (0, 2), i), 900, 7), 0, .5)), "yard", .28)


@sound(3, -21)
def yes_wizard(i):
    """Hm! Interesting."""
    f = [168, 150, 180][i]
    a = man(.16, [(0, f), (.16, f * 1.25)], [(0, "m"), (.16, "m")], [(0, 0), (.03, 1), (.12, .7), (.16, 0)], .98, effort=.35, breath=.1)
    b = man(.34, [(0, f * 1.45), (.1, f * 1.6), (.34, f * .95)], [(0, "ae"), (.1, "a"), (.34, "m")], [(0, 0), (.03, 1), (.2, .7), (.34, 0)], .98, effort=.4, breath=.1)
    return reverb(mix((a, 0, .7), (b, .18, 1.0)), "room", .25)


@sound(3, -18)
def yes_marshal(i):
    """From the bottom of the barrel."""
    f = [88, 96, 82][i]
    d = [.28, .22, .34][i]
    x = man(d, [(0, f), (d * .3, f * 1.35), (d, f * .8)], [(0, "uh"), (d * .4, ["a", "o", "aw"][i]), (d, "uh")], [(0, 0), (.02, 1), (d * .65, .85), (d, 0)], 1.2, effort=.9, rough=.24, growl=.2, press=.3)
    return reverb(mix((x, 0, 1.0), (any_of("impact_metal_light", (0, 3), i), .03, .12)), "room", .22)


@sound(3, -20)
def yes_ranger(i):
    """Short and rather pleased."""
    f = [236, 262, 220][i]
    a = man(.1, [(0, f), (.1, f * 1.2)], [(0, "m"), (.1, "m")], [(0, 0), (.02, 1), (.08, .6), (.1, 0)], .86, effort=.45, breath=.08)
    b = man(.2, [(0, f * 1.35), (.05, f * 1.5), (.2, f * 1.15)], [(0, "ae"), (.12, "a"), (.2, "uh")], [(0, 0), (.02, 1), (.13, .75), (.2, 0)], .86, effort=.55, breath=.08)
    return reverb(mix((a, 0, .7), (b, .11, 1.0)), "room", .22)


@sound(1, -16)
def ping_attack(i):
    """A friend points: two quick notes on a horn."""
    return reverb(mix((horn(293.7, .16, .02, .06), 0, .8), (horn(440, .3, .02, .14), .15, 1.0)), "yard", .25)


@sound(1, -16)
def ping_help(i):
    """A friend is in trouble: a small bell, three times."""
    return reverb(mix(*[(church_bell(784, .7, 1.1), .17 * k, 1.0) for k in range(3)]), "yard", .25)


# ================================================================= big moments (stereo)
@sound(3, -15)
def ready(i):
    """A unit is ready: two notes on a small horn and a stamp."""
    a, b = [(293.7, 440), (329.6, 493.9), (349.2, 440)][i]
    return reverb(mix((horn(a, .15, .02, .06, .8, .3), 0, .5), (horn(b, .42, .025, .2, 1.0, .3), .15, .6), (any_of("impact_soft_medium", (0, 3), i), .15, .5), (any_of("impact_metal_light", (0, 3), i), .16, .10)), "yard", .35, True)


@sound(2, -16)
def research(i):
    """The smithy has worked something out: three blows and a chord."""
    a = lambda f: modes(np.array([1, 2.74, 5.3, 1.7]) * f, [.8, .4, .2, .3], [1, .5, .3, .25], .9)
    hits = [(any_of("impact_metal_medium", (2, 4), k), .16 * k, .45) for k in range(3)] + [(a(1180 * (1 + .03 * k)), .16 * k, .12) for k in range(3)]
    ch = [(pan(pluck(f, 1.6), -.4 + .27 * k), .5 + .035 * k, .4) for k, f in enumerate([(293.7, 440, 587.3, 740), (261.6, 392, 523.3, 659.3)][i])]
    return reverb(mix(*hits, *ch), "hall", .22, True)


def lid(size, i):
    """Latch, hinge, lid against the back."""
    return [(tilt(any_of("impact_metal_medium", (-2, 2) if size < 2 else (-6, -3), i), 1200, 3), 0, .6), (creak(.3 + .12 * size, 150 / size, 330 / size), .06, .5), (any_of("impact_wood_heavy", (3 - 3 * size, 5 - 3 * size), i), .34 + .12 * size, .8)]


@sound(2, -15)
def chest_small(i):
    c = [(pan(coin(u(2400, 4200), .45), u(-.7, .7)), .42 + .35 * rng.random(), u(.12, .3)) for _ in range(9)]
    n = [(pan(pluck(f, 1.2), -.2 + .2 * k), .5 + .09 * k, .42) for k, f in enumerate((293.7, 440, 587.3))]
    return reverb(mix(*lid(1, i), *c, *n), "room", .3, True)


@sound(2, -14)
def chest_large(i):
    c = [(pan(coin(u(2000, 4200), .5), u(-.8, .8)), .52 + .6 * rng.random(), u(.10, .3)) for _ in range(16)]
    n = [(pan(pluck(f, 1.6), -.5 + .25 * k), .62 + .08 * k, .42) for k, f in enumerate((196, 293.7, 392, 493.9, 587.3))]
    h = [(horn(293.7, .7, .06, .3, .7), .95, .3), (horn(440, .7, .06, .3, .7), .95, .28)]
    return reverb(mix(*lid(1.5, i), *c, *n, *h), "hall", .3, True)


@sound(1, -13, 160)
def chest_legend(i):
    """The great chest: it groans, something shines, then horns, bell and choir."""
    c = [(pan(coin(u(1700, 4600), .6), u(-.9, .9)), .75 + 1.2 * rng.random() ** 1.3, u(.08, .26)) for _ in range(34)]
    rise = glide_bp(white(.8), np.linspace(700, 6500, n_of(.8)), 2) * curve([(0, 0), (.75, 1), (.8, 0)], .8)
    n = [(pan(pluck(f, 2.0), -.6 + .2 * k), .85 + .07 * k, .4) for k, f in enumerate((146.8, 220, 293.7, 370, 440, 587.3, 740))]
    h = [(horn(f, 1.7, .08, .7, 1.0), 1.0, .3) for f in (146.8, 220, 293.7, 370)]
    ch = [(pan(man(2.1, [(0, f * u(.997, 1.003)), (2.1, f)], [(0, "u"), (.5, "a"), (2.1, "o")], [(0, 0), (.4, 1), (1.4, .8), (2.1, 0)], u(.95, 1.1), effort=.35), u(-.8, .8)), 1.0, .25) for f in (146.8, 220, 293.7, 370, 293.7)]
    return reverb(mix(*lid(2, i), (rise, .15, .3), *c, *n, *h, *ch, (church_bell(587.3, 2.4), 1.0, .3), (drum(55, 1.2, .9, .4, .2), 1.0, .6)), "hall", .35, True)


@sound(2, -18)
def item_common(i):
    n = [(pan(pluck(f, 1.4), -.3 + .3 * k), .07 * k, .5) for k, f in enumerate([(440, 587.3, 659.3), (392, 587.3, 784)][i])]
    return reverb(mix(*n, (any_of("footstep_carpet", (0, 3), i), 0, .25)), "room", .35, True)


@sound(1, -16)
def item_uncommon(i):
    n = [(pan(pluck(f, 1.8), -.5 + .25 * k), .075 * k, .45) for k, f in enumerate((293.7, 392, 493.9, 587.3, 784))]
    return reverb(mix(*n, (church_bell(784, 1.6, .8), .3, .3), (horn(392, .8, .06, .4, .6), .3, .22), (horn(587.3, .8, .06, .4, .6), .3, .18)), "hall", .35, True)


@sound(1, -14, 160)
def item_legend(i):
    n = [(pan(pluck(f, 2.2), -.6 + .2 * k), .06 * k, .4) for k, f in enumerate((146.8, 220, 293.7, 440, 587.3, 740, 880))]
    h = [(horn(293.7, .22, .03, .08), .42, .4), (horn(293.7, .16, .03, .06), .66, .35), (horn(440, 1.6, .05, .8, 1.1), .84, .45), (horn(293.7, 1.6, .05, .8), .84, .3), (horn(370, 1.6, .05, .8), .84, .28)]
    return reverb(mix(*n, *h, (church_bell(587.3, 2.6), .84, .35), (drum(60, 1.0, .8, .4, .3), .42, .4), (drum(55, 1.2, .9, .4, .3), .84, .6)), "hall", .38, True)


@sound(2, -15)
def enemy_chest(i):
    """The orcs got one: their drum, a crooked horn, a dirty laugh."""
    laugh = [(pan(orc(.13, [(0, 118 - 7 * k), (.13, 92 - 7 * k)], [(0, "a"), (.13, "uh")], [(0, 0), (.015, 1), (.08, .7), (.13, 0)]), .3), .62 + .165 * k, .5 * .9 ** k) for k in range(4)]
    return reverb(mix((drum(62, .9, .6), 0, .8), (drum(62, .9, .6), .2, .6), (horn(155.6, .5, .05, .15, .9, 1.4), .05, .4), (horn(146.8, .8, .05, .3, .9, 1.0), .42, .4), *laugh), "field", .3, True)


@sound(2, -13)
def alarm(i):
    """The village is attacked: the bell, struck fast."""
    f = 698.5
    b = [(church_bell(f * (1 + .001 * k), 1.5, 1.0), .23 * k + (.12 if k >= 4 else 0), .7 + .1 * (k % 2)) for k in range(6)]
    return reverb(mix(*b), "field", .3, True)


@sound(2, -13, 160)
def attack_horn(i):
    """The orcs are coming: a deep horn over the hills, a second one answers, drums under it."""
    d = 1.5
    f = [98, 110][i]
    sw = curve([(0, .6), (.3, 1), (1.0, .95), (1.5, 1.0)], d)
    h1 = horn(f, d, .12, .3, 1.3, 1.2, .08, swell=sw)
    h2 = horn(f * 1.498, 1.7, .12, .5, 1.1, 1.4, .08)
    dr = [(drum(52, 1.0, .7, .4, .5), t, g) for t, g in ((0, .7), (.42, .4), (.84, .55), (1.26, .8), (1.68, .6), (1.89, .4), (2.1, .9))]
    return reverb(mix((pan(h1, -.35), 0, .8), (pan(horn(f * .5, d, .14, .3, 1.0, 1.0), -.2), .02, .35), (pan(h2, .45), 1.3, .55), *dr, (warband(1.3, 6), 1.5, .16)), "valley", .4, True)


@sound(1, -15, 160)
def first_sight(i):
    """The first orcs of a stage come out of the fog: one drum, a growl, strings that lean."""
    d = 2.2
    s = sum(bow_string(f, d, .5, .9, 4, 700) for f in (73.4, 77.8, 110))
    return reverb(mix((drum(46, 1.3, 1.0, .5, .5), 0, .9), (drum(46, 1.3, 1.0, .5, .5), .5, .45), (s, .05, .4), (pan(orc(.9, [(0, 78), (.3, 96), (.9, 60)], [(0, "u"), (.4, "aw"), (.9, "u")], [(0, 0), (.2, 1), (.6, .7), (.9, 0)], 1.5), .3), .35, .45)), "valley", .35, True)


@sound(1, -13, 160)
def boss_wakes(i):
    dr = [(drum(42, 1.4, 1.1, .5, .4), t, g) for t, g in ((0, .9), (.9, .6), (1.8, 1.0))]
    hs = [(pan(horn(f, 2.0, .15, .6, 1.3, 1.5, .08), p), 1.75, .35) for f, p in ((73.4, -.5), (110, .5), (77.8, 0))]
    return reverb(mix(*dr, (roar(2.2, 50, 2.2, 0), .35, .7), *hs), "valley", .4, True)


@sound(2, -15)
def war_drum(i):
    """A war drum on the Stronghold's side."""
    return reverb(mix((drum([56, 50][i], 1.0, .8, .45, .6), 0, 1.0), (any_of("impact_soft_heavy", (2, 5), i), 0, .5), (drum([84, 76][i], .5, .3, .3, .5), .21, .35)), "field", .35)


@sound(1, -13, 160)
def uproot(i):
    """Houses tear loose: roots snap, earth falls, stone groans, and the runes start to sing."""
    d = 3.2
    snaps = [(tilt(any_of("impact_wood_heavy", (-6, 2)), 900, 7), 1.7 * rng.random(), u(.25, .7)) for _ in range(14)]
    earth = bp(pink(d), 120, 2200, 1) * curve([(0, .1), (.5, 1), (1.6, .6), (d, 0)], d) * .8
    clods = [(any_of("impact_soft_heavy", (-2, 5)), .8 + 2.0 * rng.random(), u(.12, .4)) for _ in range(12)]
    low = lp(pink(d, 1), 75) * curve([(0, 0), (.6, 1), (2.0, .7), (d, 0)], d)
    rune = runes(d) * curve([(0, 0), (1.6, .8), (2.8, 1), (d, 0)], d)[:, None]
    return reverb(mix(*[(pan(x, u(-.7, .7)), at, g) for x, at, g in snaps + clods], (earth, 0, .8), (low, 0, 1.0), (creak(1.2, 40, 90), .1, .35), (rune, 0, .5)), "field", .28, True)


@sound(1, -13, 160)
def touchdown(i):
    """The whole village lands."""
    bits = [(pan(tilt(any_of("impact_mining", (-4, 6)), 900, 5), u(-.8, .8)), .06 + .9 * rng.random() ** 1.4, u(.12, .4)) for _ in range(18)]
    beams = [(pan(any_of("impact_plank_medium", (-5, 2)), u(-.8, .8)), .04 + .5 * rng.random(), u(.12, .4)) for _ in range(9)]
    dust = bp(pink(1.8), 200, 2600, 1) * hit_env(1.8, .03, 1.7)
    return reverb(mix((any_of("impact_soft_heavy", (-8, -6), 0), 0, 1.0), (any_of("impact_soft_heavy", (-4, -3), 2), .03, .8), (drum(36, 1.3, 1.0, .8, .05, 300), 0, .8), (fade(pack("low_frequency_explosion_001", 1), .001, .3), 0, .5), *bits, *beams, (dust, .02, .7)), "field", .35, True)


def runes(d):
    """The hum of the runestones: a low open fifth, many partials that come and go."""
    t = T(d)
    out = np.zeros((len(t), 2))
    for k, (f, a) in enumerate(((73.4, 1), (110, .8), (146.8, .8), (220, .5), (293.7, .4), (440.5, .22), (588, .15), (881, .08))):
        for s in (0, 1):
            wob = np.interp(t, np.linspace(0, d, max(4, int(d * 1.3))), .35 + .65 * rng.random(max(4, int(d * 1.3))))
            out[:, s] += a * np.sin(2 * np.pi * f * (1 + (.0011 if s else -.0009) * (k + 1) / 2) * t + rng.uniform(0, 6)) * wob
    shimmer = bp(white(d), 2500, 7000, 1) * (.5 + .5 * np.sin(2 * np.pi * .7 * t)) * .06
    return out / 3 + shimmer[:, None]


@sound(1, -20, 112, True)
def rune_hum(i):
    return round_loop(runes(8.8), .8)


@sound(1, -14, 160)
def title(i):
    """The name of the land appears."""
    s = sum(bow_string(f, 2.8, .7, 1.3, 5, 800) for f in (73.4, 110, 146.8))
    return reverb(mix((drum(50, 1.4, 1.1, .4, .4), 0, .9), (s, 0, .5), (horn(146.8, .5, .08, .15, .8), .5, .35), (horn(220, 1.6, .08, .8, .9), 1.0, .4), *[(pan(pluck(f, 2.0), -.3 + .3 * k), 1.0 + .08 * k, .3) for k, f in enumerate((293.7, 349.2, 440))]), "valley", .32, True)


def fanfare(notes, chord, bell_f):
    """notes: (Hz, start, length)."""
    out = [(pan(horn(f, d, .03, min(.6, d * .4), 1.1), -.25), at, .45) for f, at, d in notes] + [(pan(horn(f * .5, d, .03, min(.6, d * .4), .9), .3), at, .35) for f, at, d in notes]
    end, l = notes[-1][1], notes[-1][2]
    out += [(horn(f, l, .05, .8, .9), end, .22) for f in chord] + [(church_bell(bell_f, 2.8), end, .32), (church_bell(bell_f * .75, 2.6), end + .45, .22), (church_bell(bell_f, 2.6), end + .9, .2)]
    out += [(drum(58, 1.0, .7, .4, .4), at, .5) for _f, at, _d in notes]
    return mix(*out)


@sound(1, -13, 160)
def stage_won(i):
    """A stage is won."""
    x = fanfare([(293.7, 0, .2), (293.7, .24, .16), (392, .42, .34), (440, .8, .34), (587.3, 1.18, 1.5)], (370, 440, 293.7), 587.3)
    return reverb(x, "hall", .36, True)


@sound(1, -13, 192)
def victory(i):
    """The run is won: the whole village, bells and all."""
    x = fanfare([(293.7, 0, .2), (293.7, .24, .16), (392, .42, .5), (440, .96, .3), (493.9, 1.3, .3), (440, 1.64, .5), (392, 2.18, .3), (440, 2.52, .3), (587.3, 2.88, 2.6)], (370, 440, 293.7, 220), 587.3)
    s = [(sum(bow_string(f, d, .15, .5, 5, 1300) for f in ch), at, .3) for ch, at, d in (((146.8, 185, 220), .0, 1.0), ((196, 246.9, 293.7), .9, 1.2), ((220, 277.2, 329.6), 2.1, .9), ((146.8, 220, 370), 2.88, 2.8))]
    l = [(pan(pluck(f, 1.2), u(-.5, .5)), 2.88 + .115 * k, .22) for k, f in enumerate((293.7, 440, 587.3, 740, 587.3, 440, 293.7, 440, 587.3, 880))]
    bells = [(pan(church_bell(f, 2.4), u(-.6, .6)), 3.3 + .37 * k, .2) for k, f in enumerate((880, 740, 587.3, 440, 880, 740))]
    return reverb(mix((x, 0, 1.0), *s, *l, *bells), "hall", .36, True)


@sound(1, -14, 160)
def defeat(i):
    """The keep is gone: low strings step down, one bell, a horn that gives up."""
    s = [(sum(bow_string(f, d, .3, .8, 5, 750) for f in ch), at, .5) for ch, at, d in (((73.4, 146.8, 174.6), 0, 1.5), ((58.3, 116.5, 146.8), 1.2, 1.5), ((49, 98, 116.5), 2.4, 1.6), ((36.7, 73.4, 110, 174.6), 3.7, 3.0))]
    h = [(horn(220, .9, .08, .4, .6), .1, .3), (horn(196, 1.0, .08, .4, .55), 1.3, .28), (horn(146.8, 2.4, .1, 1.4, .5, .8), 2.5, .3)]
    return reverb(mix(*s, *h, (church_bell(220, 3.4, .8), 3.7, .45), (drum(44, 1.4, 1.1, .4, .2), 0, .6), (drum(44, 1.4, 1.1, .4, .2), 3.7, .7)), "valley", .36, True)


# ================================================================= the interface
@sound(4, -23)
def click(i):
    """A wooden button under a finger."""
    return mix((snap(.18, 2500, 9000, .006), 0, 1.0), (tilt(any_of("impact_wood_light", (6, 9), i), 1500, 4), 0, 1.0), (pack("click_00%d" % (1 + i % 3), -5), 0, .12))


@sound(4, -22)
def order(i):
    """A marker stuck in the map."""
    return mix((snap(.15, 2500, 9000, .006), 0, 1.0), (tilt(any_of("impact_wood_light", (1, 4), i), 1200, 4), 0, .8), (any_of("impact_soft_medium", (8, 11), i), 0, .4), (pluck([293.7, 329.6, 349.2, 392][i], .35, .4), .005, .22))


@sound(2, -20)
def deny(i):
    """No: two dull knocks and a muted string."""
    k = lambda s: tilt(any_of("impact_wood_medium", (s, s + 1), i), 900, -3)
    m = lambda f: lp(pluck(f, .3, .1, .3), 700) * hit_env(.3, .001, .22)
    return reverb(mix((k(-3), 0, .8), (m(116.5), 0, .6), (k(-5), .13, .9), (m(110), .13, .6)), "room", .2)


@sound(2, -21)
def quill(i):
    """A line ticked off on the list."""
    s = [(bp(pack("scratch_00%d" % [1, 4][i], -2), 900, 7000, 1), 0, .5)]
    return reverb(mix(*s, (pluck(587.3, .9), .12, .4), (pluck(880, .9), .19, .35)), "room", .3)


# ================================================================= the lands (stereo loops)
def wind(d, lo, hi, gust=.5, whistle=0.0, per=3.5):
    out = np.zeros((n_of(d), 2))
    slow = np.arange(0, d + per, per)
    g = rng.random(len(slow))
    for c in range(2):
        gg = np.interp(T(d), slow + c * .4, g) * gust + (1 - gust)
        out[:, c] = glide_bp(pink(d, .4), lo + (hi - lo) * gg ** 1.5, .5) * gg ** 1.6 * 2.2 + lp(pink(d, .9), 180) * gg * .5
        if whistle:
            out[:, c] += glide_bp(white(d), 700 + 700 * gg, 25) * gg ** 3 * whistle * 5
    return out


def chirp(f0, f1, d, n, gap, wob=0):
    one = np.sin(2 * np.pi * np.cumsum(np.linspace(f0, f1, n_of(d)) + wob * np.sin(2 * np.pi * 38 * T(d))) / SR) * np.hanning(n_of(d))
    return mix(*[(one, k * gap, u(.6, 1)) for k in range(n)])


def bird(kind):
    if kind == 0:
        return chirp(u(3300, 3900), u(2700, 3100), .07, int(rng.integers(3, 7)), u(.1, .14))
    if kind == 1:
        return mix((chirp(2300, 2900, .16, 1, 1), 0, 1.0), (chirp(2900, 2200, .2, 1, 1), .19, .9), (chirp(2500, 2600, .12, 2, .16, 200), .45, .7))
    if kind == 2:
        return mix(*[(chirp(f, f * u(.95, 1.08), .09, 1, 1), .13 * k, u(.5, 1)) for k, f in enumerate(rng.choice([2350, 2650, 2950, 3150, 3550], int(rng.integers(4, 8))))])
    return chirp(4200, 4700, .035, int(rng.integers(6, 13)), .052)


def scatter(base, things, count, loud, far="field"):
    """Small things here and there over a bed. They must be over before the loop turns round."""
    d = len(base) / SR
    out = [(base, 0, 1.0)]
    for _ in range(count):
        x = things()
        x = pan(reverb(x, far, .6), u(-.9, .9))
        out.append((x, u(.2, max(.3, d - len(x) / SR - 1.0)), loud * u(.3, 1)))
    return mix(*out)[:len(base)]


L = 32.0


def caw():
    d = u(.22, .32)
    f = u(430, 520)
    return mix(*[(voice(d, [(0, f), (d, f * .8)], [(0, "ae"), (d, "a")], [(0, 0), (.03, 1), (d * .7, .7), (d, 0)], .62, .6, .6, .3, .9, .5, 62), k * (d + .16), .8) for k in range(int(rng.integers(2, 4)))])


@sound(1, -27, 112, True)
def land_farmland(i):
    """Harrowfield: a light wind, birds in the hedges, a crow, embers somewhere."""
    b = wind(L, 180, 700, .5)
    b = scatter(b, lambda: bird(int(rng.integers(4))), 20, .16)
    b = scatter(b, caw, 3, .16, "valley")
    return round_loop(mix((b, 0, 1.0), (pan(crackle(L, 5, .05), -.5), 0, .10))[:n_of(L)], 1.0)


@sound(1, -26, 112, True)
def land_ice(i):
    """Stillwater: thin cold wind that whistles, the lake's ice sings now and then."""
    def ice():
        d = u(.7, 1.4)
        t = T(d)
        f = u(300, 520)
        return np.sin(2 * np.pi * np.cumsum(f * (.35 + 1.9 * np.exp(-t / .05))) / SR) * hit_env(d, .002, d) + bp(white(d), 900, 4000, 1) * hit_env(d, .001, .06)
    b = scatter(wind(L, 420, 1500, .6, .35), ice, 7, .22, "valley")
    return round_loop(scatter(b, lambda: chirp(3900, 4300, .12, 2, .3), 4, .06), 1.0)


@sound(1, -26, 112, True)
def land_marsh(i):
    """Mirkmoor: frogs, drops, gnats, no wind to speak of."""
    def frog():
        n = int(rng.integers(3, 8))
        f = u(180, 420)
        one = lambda: voice(.09, [(0, f), (.09, f * 1.15)], [(0, "o"), (.09, "a")], [(0, 0), (.02, 1), (.09, 0)], .8, .2, .8, .05, .6, .3, 52)
        return mix(*[(one(), k * .17, .8) for k in range(n)])

    def drop():
        d = .12
        f = u(500, 1100)
        return np.sin(2 * np.pi * np.cumsum(np.linspace(f, f * 1.9, n_of(d))) / SR) * hit_env(d, .003, .1)
    t = T(L)
    gnats = sum(np.sin(2 * np.pi * np.cumsum(f + 40 * np.interp(t, np.arange(0, L + 1, .3), rng.standard_normal(len(np.arange(0, L + 1, .3))))) / SR) for f in (4150, 4390)) * (.5 + .5 * np.interp(t, np.arange(0, L + 2, 1.7), rng.random(len(np.arange(0, L + 2, 1.7))))) * .02
    b = mix((wind(L, 120, 380, .4), 0, .8), (pan(gnats, .4), 0, 1.0))
    b = scatter(b, frog, 18, .22)
    return round_loop(scatter(scatter(b, drop, 22, .10, "hall"), lambda: hoot(1), 2, .12, "valley"), 1.0)


@sound(1, -25, 112, True)
def land_fire(i):
    """Cinder Pass: the mountains rumble, fire near and far."""
    rum = lp(pink(L, 1), 110) * np.interp(T(L), np.arange(0, L + 2, 2.0), .3 + .7 * rng.random(len(np.arange(0, L + 2, 2.0)))) * 1.3
    b = mix((wind(L, 150, 520, .6), 0, .9), (rum, 0, .8), (pan(crackle(L, 13, .1), -.6), 0, .22), (pan(crackle(L, 9, .1), .7), 0, .17))
    return round_loop(scatter(b, lambda: tilt(any_of("impact_mining", (-6, 2)), 800, 3), 9, .22, "valley"), 1.0)


@sound(1, -25, 112, True)
def land_orc(i):
    """Tuskhold: far drums that never quite stop, dogs of some kind, dry wind."""
    def far_drums():
        f = u(55, 75)
        return lp(mix(*[(drum(f, .7, .5), t, g) for t, g in ((0, 1), (.36, .5), (.72, .8), (.9, .4), (1.08, .9))]), 500)

    def howl():
        d = u(.9, 1.4)
        f = u(220, 300)
        return voice(d, [(0, f * .7), (d * .3, f), (d * .7, f * .95), (d, f * .6)], [(0, "u"), (d * .4, "o"), (d, "u")], [(0, 0), (d * .3, 1), (d, 0)], 1.1, .15, .1, .15, .4, .1)
    b = scatter(wind(L, 200, 760, .7), far_drums, 7, .5, "valley")
    return round_loop(scatter(scatter(b, howl, 3, .10, "valley"), caw, 3, .1, "valley"), 1.0)


@sound(1, -24, 112, True)
def land_boss(i):
    """The last field: a storm wind, a horde standing somewhere behind it."""
    d = L
    crowd = np.zeros((n_of(d), 2))
    for _ in range(26):
        x = pan(warband(1.6, 2)[:, 0], u(-.9, .9))
        a = int(u(0, d - 2.2) * SR)
        crowd[a:a + len(x)] += x * u(.04, .10)
    b = mix((wind(L, 170, 900, .7, .12), 0, 1.2), (reverb(lp(crowd, 900), "valley", .8)[:n_of(d)], 0, .8), (lp(pink(L, 1), 90), 0, .4))
    return round_loop(b, 1.0)


# ================================================================= writing
def write_wav(path, x):
    x = np.clip(x, -1, 1)
    dice = np.random.default_rng(3)
    x = np.round(x * 32767 + (dice.random(x.shape) - dice.random(x.shape)) * .5)
    with wave.open(path, "wb") as w:
        w.setnchannels(1 if x.ndim == 1 else 2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(np.clip(x, -32768, 32767).astype("<i2").tobytes())


def write_oggs(jobs, work):
    """jobs: (samples, path, kbit)."""
    lines = []
    for k, (x, path, kbit) in enumerate(jobs):
        tmp = os.path.join(work, "_%d.npy" % k)
        np.save(tmp, x.astype(np.float32))
        lines.append("%s|%s|%d" % (tmp, os.path.abspath(path), kbit))
    lst = os.path.join(work, "_list.txt")
    with open(lst, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    r = subprocess.run([os.environ["BLENDER"], "-b", "--factory-startup", "-P", os.path.join(HERE, "sound_files.py"), "--", "write", lst], capture_output=True, text=True)
    for k in range(len(jobs)):
        os.remove(os.path.join(work, "_%d.npy" % k))
    os.remove(lst)
    if r.stdout.count("wrote") != len(jobs):
        raise SystemExit(r.stdout + r.stderr)


def build(name):
    f, count, lufs, ogg, loop = KINDS[name]
    out = []
    for i in range(count):
        K.seed("%s %d" % (name, i))
        x = f(i)
        x = x - x.mean(axis=0) if loop else tidy(hp(x, 28, 1))
        out.append(level(x, lufs))
    return out


if __name__ == "__main__":
    work = os.environ["SFX_PACKS"]
    names = sys.argv[1:] or list(KINDS)
    os.makedirs(OUT, exist_ok=True)
    jobs = []
    for name in names:
        _f, count, _l, ogg, _loop = KINDS[name]
        made = build(name)
        if max(len(x) for x in made) > .9 * SR or made[0].ndim > 1:
            ogg = ogg or (128 if made[0].ndim > 1 else 96)
        for i, x in enumerate(made):
            path = os.path.join(OUT, name + ("_%d" % (i + 1) if count > 1 else ""))
            if ogg:
                jobs.append((x, path + ".ogg", ogg))
            else:
                write_wav(path + ".wav", x)
        print(name, end=" ", flush=True)
    if jobs:
        write_oggs(jobs, work)
    print("\nok", len(names))
