"""A sample to judge by ear: a battle mixed from the finished sounds with the levels of sfx.gd over the music, then single sounds one by one.
python tools/make_sample.py <all sounds decoded, .npz> <out.mp3>     Same settings as make_sfx.py. Also writes <out>.txt with the times."""
import os
import re
import sys
import numpy as np
import sfx_kit as K
from sfx_kit import *
from make_sfx import write_oggs, HERE

d = np.load(sys.argv[1])
gd = open(os.path.join(HERE, "..", "scripts", "sfx.gd"), encoding="utf-8").read()
LEVEL = {m[0]: (float(m[1]), int(m[2])) for m in re.findall(r"(\w+) = \[(-?[\d.]+), [\d.]+, \d+, (\d)\]", gd)}
MUSIC, WORLD = (float(re.search(r"const %s_DB := (-?[\d.]+)" % n, gd)[1]) for n in ("MUSIC", "WORLD"))
K.seed("sample")
last = {}


def take(kind):
    names = [k for k in d.files if k == kind or re.fullmatch(kind + r"_\d", k)]
    if len(names) > 1 and last.get(kind) in names:
        names.remove(last[kind])
    last[kind] = names[int(K.rng.integers(len(names)))]
    return d[last[kind]].astype(float)


SEC = 44.0
world, front, room_ = np.zeros((n_of(SEC + 6), 2)), np.zeros((n_of(SEC + 6), 2)), np.zeros(n_of(SEC + 6))


def put(kind, t, p=None, far=0.0, db=0.0):
    x = take(kind)
    lev, weight = LEVEL[kind]
    p = uni(-.6, .6) if p is None else p
    if far > 0:
        x = lp(x, max(2200, 20000 * 10 ** (-far * 18 / 20)), 2)
    if weight < 2:
        x = pitch(x, uni(-.8, .9)) if x.ndim == 1 else x
    if x.ndim == 1:
        x = pan(x, p) / 1.2 * 1.0
    x = x * 10 ** ((lev + db - 20 * far) / 20)
    i = int(t * SR)
    to = front if weight >= 2 else world
    x = x[:len(to) - i]
    to[i:i + len(x)] += x
    if weight >= 3:
        room_[i:i + n_of(min(2.2, len(x) / SR * .55))] = 1


def often(kind, a, b, gap, p=None, far=(0, .4), db=0.0):
    t = a + uni(0, gap)
    while t < b:
        put(kind, t, p, uni(*far), db)
        t += gap * uni(.6, 1.4)


# 0-8: a village at work; 7: something in the fog; 9: the horn; 13-36: the fight; 37: won
often("chop", 0, 9, .62, -.5, (.1, .2)); often("mine", .3, 9, .7, .5, (.15, .25)); often("hammer", 1, 7, .45, .1, (0, .1))
put("yes_villager", 1.0); put("order", .9); put("coins", 2.8, .3); put("tree_fall", 3.6, -.6, .15); put("finished", 5.6, .1)
put("ready", 7.0); put("first_sight", 8.3); put("attack_horn", 10.8); put("yes_soldier", 14.4); put("order", 14.3); put("alarm", 15.6)
often("steps_men", 12, 17, .36, -.3, (0, .1)); often("steps_orc", 12.5, 18, .4, .6, (.2, .4)); often("steps_goblin", 12.5, 18, .3, .7, (.1, .4))
often("growl_orc", 13, 34, 3.0, .5, (.1, .4)); often("chatter_goblin", 13.5, 34, 3.4, .4, (.1, .3))
often("crossbow", 16, 36, .42, -.4, (0, .3)); often("bolt_hit", 16.2, 36, .55, .3, (.1, .4))
often("sword_shield", 17.5, 36, .5); often("sword_armour", 17.5, 36, .62); often("sword_flesh", 17.8, 36, .7); often("stab", 17.5, 35, .55)
often("jar_throw", 18, 34, 2.4, .6); often("jar_break", 18.6, 34.6, 2.4, -.2); often("catapult", 19, 35, 4.2, -.7, (.1, .2)); often("rock_hit", 20.0, 36, 3.6, .4, (0, .2))
often("die_goblin", 19, 36, 1.9); often("die_orc", 20, 36, 2.7); often("die_man", 20, 34, 4.2, -.3)
put("charge_beast", 22.0, .7); often("step_beast", 22, 30, .5, .4, (0, .1)); often("tusk_hit", 24, 30, 1.6, .2); put("die_beast", 30.5, .3)
put("rally", 21.2, -.4); put("bless", 25.4, -.3); often("heal", 20, 34, 2.2, -.4); often("wings_owl", 26, 33, .85, -.2, (0, .2)); put("hoot", 26.2, -.3); put("stones_volley", 28.0, 0)
for k in range(5):
    put("rock_hit", 28.6 + .14 * k, .3)
often("wings_vulture", 23, 29, .6, .5, (.1, .3)); put("screech_vulture", 23.6, .6); put("die_bird", 29.4, .5); put("collapse", 33.6, .4); put("war_shout", 34.8, .5, .2, -3); put("collapse", 36.4, .3)
put("stage_won", 38.0)

n = len(world)
heat = curve([(0, 0), (14, 0), (15.5, 1), (37, 1), (41, 0), (SEC + 6, 0)], SEC + 6)[:n, None]
away = np.convolve(np.pad(room_, 2000, "edge"), np.ones(4001) / 4001, "valid")[:n, None]
env = np.sqrt(signal.sosfilt(signal.butter(1, 12, fs=SR, output="sos"), (world ** 2).sum(axis=1)).clip(1e-12))
over = np.maximum(0, 20 * np.log10(env) + 15)
world *= 10 ** (-over * (1 - 1 / 3) / 20)[:, None]
bed = d["land_farmland"].astype(float)
bed = np.concatenate([bed, bed])[:n]
a = n_of(32)                               # the tune with strings and drum
mus = d["music"][a:a + n].astype(float) * 10 ** (-3 * heat / 20) + d["music_fight"][a:a + n].astype(float) * heat
scene = world * 10 ** ((WORLD - 7 * away) / 20) + front + bed * 10 ** ((WORLD - 7) / 20) + mus * 10 ** ((MUSIC - 3 * away) / 20)
scene = fade(limit(scene * 10 ** (4 / 20), .89)[:n_of(SEC)], .3, 1.5)

notes = ["%5.1f  A battle in Harrowfield: 0:00 a village at work, 0:08 orcs come out of the fog, 0:11 their horn, 0:16 the bell and the fight, 0:38 won" % 0]
out = [scene, np.zeros((n_of(1.2), 2))]
t = SEC + 1.2
SINGLE = [("sword on shield, three of five", ["sword_shield"] * 3), ("sword on armour", ["sword_armour"] * 2), ("sword on flesh", ["sword_flesh"] * 2), ("goblin knife", ["stab"] * 2), ("crossbow", ["crossbow"] * 2),
    ("watchtower", ["ballista"]), ("catapult, and its rock", ["catapult", "rock_hit"]), ("burning jar breaks", ["jar_break"]), ("tusker charges", ["charge_beast"]), ("tusker hits", ["tusk_hit"]),
    ("orc dies", ["die_orc"] * 2), ("goblins chatter, one dies", ["chatter_goblin", "die_goblin"]), ("soldier dies", ["die_man"]), ("villagers answer", ["yes_villager"] * 3), ("soldiers answer", ["yes_soldier"] * 3), ("friar answers", ["yes_friar"]),
    ("owl, and its wings", ["hoot", "wings_owl"]), ("vulture", ["screech_vulture"]), ("chopping", ["chop"] * 2), ("gold mine", ["mine"] * 2), ("hammering", ["hammer"] * 2), ("coins", ["coins"]), ("tree falls", ["tree_fall"]),
    ("click on keep", ["pick_keep"]), ("click on smithy", ["pick_smithy"]), ("click on barracks", ["pick_barracks"]), ("building finished", ["finished"]), ("building collapses", ["collapse"]), ("unit ready", ["ready"]),
    ("small chest", ["chest_small"]), ("great chest", ["chest_legend"]), ("button, order, refused", ["click", "order", "deny"]), ("lift-off", ["uproot"]), ("boss roars", ["roar_boss"]), ("music of the last fight", ["music_boss"])]
for text, kinds in SINGLE:
    notes.append("%5.1f  %s (%s)" % (t, text, ", ".join(dict.fromkeys(kinds))))
    for k in kinds:
        x = take(k)
        if k == "music_boss":
            x = fade(x[n_of(20):n_of(30)], .1, 1.5)
        x = x if x.ndim > 1 else np.stack([x, x], 1)
        p = np.abs(x).max(axis=1)
        x = fade(x[:np.nonzero(p > p.max() * .012)[0][-1] + 1], .001, .05)
        x = level(x, -17)
        gap = .16 if len(kinds) > 1 else .0
        out += [x, np.zeros((n_of(gap), 2))]
        t += len(x) / SR + n_of(gap) / SR
    out.append(np.zeros((n_of(.45), 2)))
    t += .45
x = np.concatenate(out)
dst = os.path.abspath(sys.argv[2])
write_oggs([(x, dst, 192)], os.environ["SFX_PACKS"])
with open(os.path.splitext(dst)[0] + ".txt", "w", encoding="utf-8") as f:
    f.write("sound_samples: seconds from the start\n\n" + "\n".join(re.sub(r"^ *([\d.]+)", lambda m: "%d:%04.1f" % divmod(float(m[1]), 60), l) for l in notes) + "\n")
print("%.1f s, scene %.1f dB loud, peak %.2f" % (len(x) / SR, loudness(scene, 3), np.abs(x).max()))
from make_music import mean_loud
for name, y in (("music", mus * 10 ** (MUSIC / 20)), ("near things", world * 10 ** (WORLD / 20)), ("big moments", front), ("land", bed)):
    print("%-12s" % name, " ".join("%6.1f" % mean_loud(y[n_of(t):n_of(t + 4)] + 1e-9 * K.rng.standard_normal((n_of(t + 4) - n_of(t), 2))) for t in range(0, 44, 4)))
np.save(os.path.join(os.environ["SFX_PACKS"], "sample.npy"), x.astype(np.float32))
