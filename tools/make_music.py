"""Writes the music in assets/sfx: music.ogg (calm), music_fight.ogg (the same bars, played over it in a battle) and music_boss.ogg.
Needs the same two settings as make_sfx.py. All tunes are our own.

Calm and fight: D dorian, 6/8, one bar = 2 s, 12 phrases of 8 bars = 192 s. The phrases differ in who plays, and three of
them hardly have a tune, so that it can go round for a whole evening. Boss: 4/4, D with a flat second, 40 bars of 2.5 s."""
import os
import sys
import numpy as np
import sfx_kit as K
from sfx_kit import *
from make_sfx import write_oggs, OUT, church_bell

NAMES = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}


def hz(n):
    """"d4", "bb3", "eb3"."""
    semi = NAMES[n[0]] + (-1 if n[1:2] == "b" else (1 if n[1:2] == "#" else 0)) + 12 * (int(n[-1]) + 1)
    return 440 * 2 ** ((semi - 69) / 12)


class Tape:
    """A stereo tape glued into a ring: what rings on past the end comes in at the start."""
    def __init__(self, sec):
        self.n = int(sec * SR)
        self.x = np.zeros((self.n, 2))

    def put(self, x, at, g=1.0, p=0.0):
        if x.ndim == 1:
            x = pan(x, p)
        i = int(at * SR) % self.n
        while len(x):
            k = min(len(x), self.n - i)
            self.x[i:i + k] += x[:k] * g
            x = x[k:]
            i = 0

    def wet(self, place, amount):
        ir = np.zeros((self.n, 2))
        r = K.room(place)
        ir[:len(r)] = r
        src = hp(self.x, 120, 1)
        w = np.fft.irfft(np.fft.rfft(src, axis=0) * np.fft.rfft(ir, axis=0), self.n, axis=0)
        return self.x + w * amount


_made = {}


def keep(key, make, takes=3):
    """Two or three takes of every note are enough; the ear hears no copy."""
    k = (key, int(K.rng.integers(takes)))
    if k not in _made:
        _made[k] = make()
    return _made[k]


def lute(tape, note, at, g=1.0, p=-.2, d=2.4, bright=.45):
    f = hz(note)
    tape.put(keep(("l", note, d, bright), lambda: pluck(f, d, bright, uni(.14, .2), .9955 if f > 200 else .997)), at + uni(-.012, .014), g * uni(.82, 1.0), p)


def strings(tape, note, at, d, g=1.0, dark=800, attack=.35, release=.5):
    tape.put(bow_string(hz(note), d + release * .6, attack, release, 5, dark), at, g)


def short(tape, note, at, g=1.0, dark=1100):
    tape.put(keep(("s", note, dark), lambda: bow_string(hz(note), .2, .012, .1, 4, dark, .12, 0), 4), at + uni(-.006, .006), g * uni(.85, 1))


def blow(tape, note, at, d, g=1.0, p=.25, bright=.5):
    sw = curve([(0, .55), (d * .4, 1), (d * .8, .8), (d, .7)], d) if d > .8 else None
    tape.put(horn(hz(note), d, .07 if d > .5 else .03, min(.35, d * .4), bright, .35, .035, .004, sw), at + uni(0, .015), g, p)


def doum(tape, at, g=1.0, f=78, p=.1):
    tape.put(keep(("d", f), lambda: drum(f, .8, .55, .25, .12, 600), 5), at + uni(-.006, .006), g, p)


def tek(tape, at, g=1.0, p=.15):
    tape.put(keep("t", lambda: mix((bp(white(.09), 900, 6500, 1) * hit_env(.09, .0008, .07), 0, 1.2), (modes([330, 520, 790], [.08, .06, .04], [1, .6, .4], .12), 0, .35)), 6), at + uni(-.006, .006), g, p)


def big(tape, at, g=1.0, f=50, p=0.0):
    tape.put(keep(("b", f), lambda: mix((drum(f, 1.3, .95, .4, .45, 800), 0, 1.0), (any_of("impact_soft_heavy", (0, 2)), 0, .5)), 4), at + uni(-.005, .005), g, p)


def stick(tape, at, g=1.0, p=-.3):
    tape.put(keep("k", lambda: tilt(any_of("impact_wood_light", (3, 5)), 1200, 6), 5), at + uni(-.005, .005), g, p)


# the tunes: (note or None, eighths)
A1 = [("d4", 2), ("e4", 1), ("f4", 3), ("a4", 3), ("g4", 2), ("f4", 1), ("e4", 3), ("c4", 2), ("d4", 1), ("e4", 3), ("g4", 3),
      ("f4", 2), ("g4", 1), ("a4", 3), ("g4", 2), ("f4", 1), ("e4", 2), ("c4", 1), ("d4", 2), ("c4", 1), ("d4", 3), ("d4", 6)]
A2 = [("d4", 2), ("e4", 1), ("f4", 2), ("g4", 1), ("a4", 3), ("d5", 3), ("c5", 2), ("g4", 1), ("e4", 3), ("g4", 2), ("a4", 1), ("g4", 3),
      ("a4", 2), ("c5", 1), ("a4", 2), ("g4", 1), ("g4", 2), ("e4", 1), ("f4", 2), ("e4", 1), ("d4", 3), ("a3", 3), ("d4", 6)]
B1 = [("a4", 3), ("c5", 3), ("g4", 2), ("a4", 1), ("g4", 2), ("e4", 1), ("b4", 3), ("d5", 2), ("b4", 1), ("a4", 6),
      ("a4", 2), ("c5", 1), ("d5", 2), ("c5", 1), ("g4", 3), ("e4", 3), ("e4", 2), ("f4", 1), ("e4", 2), ("c4", 1), ("d4", 6)]
C1 = [("a3", 3), ("d4", 3), ("f4", 2), ("e4", 1), ("d4", 3), ("c4", 3), ("a3", 3), ("g3", 2), ("a3", 1), ("c4", 3),
      ("d4", 3), ("f4", 3), ("f4", 2), ("d4", 1), ("bb3", 3), ("c4", 2), ("d4", 1), ("e4", 3), ("d4", 6)]
# the chord of each bar: root for the bass, and the tones for lute and strings
CH = {"Dm": ("d", ("d3", "a3", "d4", "f4")), "C": ("c", ("c3", "g3", "c4", "e4")), "F": ("f", ("f3", "c4", "f4", "a4")), "G": ("g", ("g2", "d3", "g3", "b3")),
      "Am": ("a", ("a2", "e3", "a3", "c4")), "Bb": ("bb", ("bb2", "f3", "bb3", "d4"))}
HA = ["Dm", "Dm", "C", "C", "F", "C", "Dm", "Dm"]
HB = ["F", "C", "G", "Dm", "F", "C", "Am", "Dm"]
HC = ["Dm", "Bb", "F", "C", "Dm", "Bb", "C", "Dm"]
E = 1 / 3                 # an eighth
PHRASES = [HA, HA, HA, HB, HB, HA, HC, HC, HA, HA, HB, HA]


def tune(tape, what, start, who, up=0, thin=0.0):
    at = start
    for note, l in what:
        if K.rng.random() >= thin:
            who(note[:-1] + str(int(note[-1]) + up), at, l * E)
        at += l * E


def bass(root, low=2):
    return root + str(low if root in ("c", "d", "e", "f") else low - 1)


def calm():
    K.seed("calm")
    lt, st, dr, hn = [Tape(192) for _ in range(4)]

    def picked(ph, g=.5, busy=1.0):       # the lute under a tune: bass, then up and down the chord
        for b, c in enumerate(PHRASES[ph]):
            t = ph * 16 + b * 2
            root, tones = CH[c]
            lute(lt, bass(root), t, g * 1.05, -.1, 2.4, .3)
            for e, k in ((1, 1), (2, 2), (3, 3), (4, 2), (5, 1)):
                if K.rng.random() < busy * (1.0 if e in (3,) else .8):
                    lute(lt, tones[k], t + e * E, g * (.62 if e != 3 else .75), .15 + .1 * k, 2.0, .35)

    def bed(ph, g=.5, dark=650, high=False):
        h = PHRASES[ph]
        b = 0
        while b < 8:                       # equal chords are one long bow
            l = 1
            while b + l < 8 and h[b + l] == h[b]:
                l += 1
            root, tones = CH[h[b]]
            t = ph * 16 + b * 2
            strings(st, bass(root), t, l * 2, g, dark)
            strings(st, tones[1], t, l * 2, g * .55, dark)
            if high:
                strings(st, tones[3], t, l * 2, g * .4, dark * 1.3)
            b += l

    def skin(ph, g=.5, full=True):
        for b in range(8):
            t = ph * 16 + b * 2
            doum(dr, t, g)
            if full:
                tek(dr, t + 3 * E, g * .42)
                if b % 2:
                    tek(dr, t + 2 * E, g * .2)
                    tek(dr, t + 5 * E, g * .3)
                if b % 4 == 3:
                    doum(dr, t + 4 * E, g * .5)
            elif b % 2:
                tek(dr, t + 3 * E, g * .25)

    pl = lambda g, p=-.25: (lambda n, at, d: lute(lt, n, at, g, p, 2.6, .55))
    hb = lambda g, br=.4: (lambda n, at, d: blow(hn, n, at, d * .96, g, .3, br))
    cb = lambda g: (lambda n, at, d: strings(st, n, at, d, g, 1000, .14, .25))
    s = lambda ph: ph * 16
    picked(0, .5, .7); strings(st, "d2", 0, 16, .4, 420, 2.0, 2.5)                                         # opening: chords only
    picked(1, .38, .6); tune(lt, A1, s(1), pl(.85))                                                          # the tune
    picked(2, .36, .6); tune(lt, A2, s(2), pl(.85)); bed(2, .38); skin(2, .3, False)
    picked(3, .42, .8); tune(lt, B1, s(3), pl(.8)); bed(3, .42); skin(3, .42)
    picked(4, .5, .9); tune(hn, B1, s(4), hb(.42), -1); bed(4, .45); skin(4, .5)                            # a horn has it
    strings(st, "d2", s(5), 15, .42, 420, 2.5, 3); strings(st, "a2", s(5) + 4, 10, .25, 480, 2.5, 3)       # breath: a drone and a few drops
    for t, n in ((1, "a4"), (1.33, "d5"), (4.7, "e4"), (7, "a4"), (7.33, "c5"), (10.3, "g4"), (13, "f4"), (13.67, "e4")):
        lute(lt, n, s(5) + t, .55, uni(-.5, .5), 3.2, .5)
    skin(5, .25, False)
    picked(6, .45, .75); tune(st, C1, s(6), cb(.75)); bed(6, .3, 520)                                        # low strings sing
    picked(7, .4, .9); tune(st, C1, s(7), cb(.7)); bed(7, .3, 520); skin(7, .4)
    for b, n in enumerate(("a4", "d5", "c5", "g4", "a4", "f4", "g4", "a4")):                                # and the lute answers
        lute(lt, n, s(7) + b * 2 + 4 * E, .55, .35, 2.4, .55)
        lute(lt, {"a4": "f4", "d5": "bb4", "c5": "a4", "g4": "e4", "f4": "d4"}[n], s(7) + b * 2 + 5 * E, .42, .4, 2.4, .5)
    strings(st, "d2", s(8), 15, .36, 420, 2.5, 3); picked(8, .42, .45)                                       # breath
    for t, n in ((3, "d5"), (6.33, "e5"), (7, "c5"), (11, "a4"), (14, "d5")):
        lute(lt, n, s(8) + t, .42, uni(-.5, .5), 3.2, .6)
    picked(9, .42, .8); tune(lt, A2, s(9), pl(.8)); tune(st, A2, s(9), cb(.42), -1); bed(9, .34); skin(9, .45)
    picked(10, .5, .9); tune(hn, B1, s(10), hb(.34, .45), -1); tune(lt, B1, s(10), pl(.6), 0, .15); bed(10, .42, 700, True); skin(10, .5)
    picked(11, .42, .5); bed(11, .3, 480); tune(lt, A1, s(11), pl(.6), 0, .3); skin(11, .24, False)
    return combine([(lt, "hall", .3, -20.5), (st, "hall", .35, -25), (dr, "hall", .25, -27), (hn, "valley", .4, -25)], -23)


def fight():
    K.seed("fight")
    st, dr, hn = [Tape(192) for _ in range(3)]
    gallop = ((0, 1), (2, .6), (3, .5), (4, .7), (6, .95), (8, .6), (9, .5), (10, .75))       # sixteenths
    broken = ((0, 1), (3, .7), (4, .6), (6, .9), (7, .5), (8, .6), (9, .8), (11, .6))
    for ph, h in enumerate(PHRASES):
        kind = ph % 4                      # 0 drums and bows, 1 with horns, 2 mostly drums, 3 everything
        for b, c in enumerate(h):
            t = ph * 16 + b * 2
            root, tones = CH[c]
            low = bass(root)
            big(dr, t, 1.0)
            big(dr, t + 3 * E, .55, 50)
            if b % 2:
                big(dr, t + 4 * E, .4, 62, .2); big(dr, t + 5 * E, .5, 62, -.2)
            if b == 7:
                for k in range(6):
                    big(dr, t + 1 + k / 6, .35 + .07 * k, 62 if k % 2 else 74, -.4 + .16 * k)
            for k, v in (gallop if kind != 2 else broken):
                doum(dr, t + k / 6, .36 * v, 96, .25)
                if kind != 2 or b % 2:
                    note = low if (b * 12 + k) % 12 != 10 else low[:-1] + str(int(low[-1]) + 1)
                    short(st, note, t + k / 6, .8 * v)
                    if kind in (1, 3):
                        short(st, tones[1], t + k / 6, .4 * v, 1500)
            for k in (2, 5, 8, 11) if kind == 2 else (3, 9):
                tek(dr, t + k / 6, .45 * uni(.7, 1), -.25)
            stick(dr, t + 6 / 6, .32, .3)
            if kind in (1, 3):
                if b % 4 == 0:             # a call, and its answer
                    blow(hn, tones[2], t, .3, .75, -.3, 1.0); blow(hn, tones[2], t + 2 * E, .3, .6, -.3, .9); blow(hn, tones[1] if kind == 1 else tones[3], t + 3 * E, 1.5, .8, -.3, 1.0)
                if b % 4 == 2:
                    blow(hn, tones[1], t, .3, .55, .4, .8); blow(hn, tones[1], t + 2 * E, .3, .45, .4, .8); blow(hn, tones[2], t + 3 * E, 1.6, .6, .4, .85)
            elif kind == 0 and b in (0, 4):
                blow(hn, bass(root, 3), t, 3.4, .5, 0, .7)
    return combine([(st, "hall", .22, -20), (dr, "hall", .22, -18), (hn, "valley", .35, -22.5)], -19)


def boss():
    K.seed("boss")
    B = 2.5
    st, dr, hn, ch = [Tape(40 * B) for _ in range(4)]
    S = B / 16
    roots = ["d", "d", "eb", "d", "d", "c", "eb", "d"]
    theme = [("d3", 6), ("eb3", 2), ("d3", 8), ("a2", 6), ("c3", 2), ("eb3", 8), ("d3", 6), ("f3", 2), ("eb3", 4), ("c3", 4), ("eb3", 6), ("c3", 2), ("d3", 8)]
    for part in range(5):
        for b in range(8):
            t = (part * 8 + b) * B
            r = roots[b]
            low = r + "2" if r != "c" else "c2"
            slow = part == 2
            for k, v in (((0, 1), (6, .7), (12, .8)) if not slow else ((0, 1), (3, .5))):        # three, three, two
                big(dr, t + k * S, v, 42)
            if not slow:
                for k in (2, 4, 8, 10, 14, 15):
                    doum(dr, t + k * S, .38 * uni(.7, 1), 84, .3)
                tek(dr, t + 4 * S, .5, -.3); tek(dr, t + 12 * S, .55, -.3)
                for k in range(16):
                    if k % 4 != 1 or part >= 3:
                        n = low if k not in (6, 14) else {"d2": "eb2", "eb2": "f2", "c2": "d2"}[low]
                        short(st, n, t + k * S, .8 if k in (0, 6, 12) else .5)
                        if part in (3, 4):
                            short(st, n[:-1] + "3", t + k * S, .3, 1500)
            if b % 4 == 3:
                for k in range(4):
                    big(dr, t + (12 + k) * S, .4 + .12 * k, 58 if k % 2 else 70, .5 - .3 * k)
            if slow or part == 4:                                                              # men sing
                tones = {"d": ("d3", "a3", "d4"), "eb": ("eb3", "bb3", "eb4"), "c": ("c3", "g3", "c4")}[r]
                for k, n in enumerate(tones + tones[:2]):
                    f = hz(n)
                    x = voice(B + .5, [(0, f * uni(.99, 1)), (.2, f * uni(.997, 1.003)), (B + .5, f)], [(0, "o"), (.4, "a"), (2.2, "o"), (B + .5, "u")], [(0, 0), (.25, 1), (2.3, .85), (B + .5, 0)], uni(1.0, 1.15), .04, 0, .06, .4)
                    ch.put(x, t + uni(0, .05), [.8, .7, .5, .6, .5][k], uni(-.8, .8))
            if slow:
                strings(st, low[:-1] + "1" if low[0] in "de" else "c2", t, B, .9, 500, .3, .4)
        if part in (1, 3, 4):                                                                  # the horns' tune, twice; the second time with a fifth above
            at = part * 8 * B
            for rep in range(2):
                for n, l in theme:
                    blow(hn, n, at, l * S * .95, .9, -.3, 1.1)
                    blow(hn, n[:-1] + str(int(n[-1]) - 1), at, l * S * .95, .6, .35, .9)
                    if rep and l >= 4:
                        hn.put(horn(hz(n) * 1.5, l * S * .95, .07, .3, .9, .4), at, .4, .1)
                    at += l * S
        if part in (0, 2):
            for b in (0, 4):
                blow(hn, "d2", (part * 8 + b) * B, 4.2, .9, 0, .9)
                blow(hn, "eb2" if part else "a2", (part * 8 + b + 2) * B, 3.6, .7, .2, .9)
    return combine([(st, "hall", .25, -20.5), (dr, "hall", .28, -17.5), (hn, "valley", .35, -21), (ch, "hall", .5, -22)], -18)


def mean_loud(x):
    """Loudness of a whole piece, silence left out (as in BS.1770)."""
    y = (k_weight(x) ** 2).sum(axis=1)
    n = n_of(.4)
    m = y[:len(y) // n * n].reshape(-1, n).mean(axis=1)
    l = -.691 + 10 * np.log10(m + 1e-12)
    keep_ = m[l > -70]
    gate = -.691 + 10 * np.log10(keep_.mean()) - 10
    return -.691 + 10 * np.log10(m[l > gate].mean())


def combine(parts, lufs):
    out = 0
    for tape, place, wet, l in parts:
        x = tape.wet(place, wet)
        out = out + x * 10 ** ((l - mean_loud(x)) / 20)
    # filters start at rest: run the ring twice and keep the second round
    out = np.concatenate([out, out])
    out = bell(hp(out, 32, 2), 260, -1.5, .8)
    out = out[len(out) // 2:]
    for _ in range(2):
        out = limit(out * 10 ** ((lufs - mean_loud(out)) / 20), .8, 4)
    return out


if __name__ == "__main__":
    jobs = []
    for name, make, kbit in (("music", calm, 128), ("music_fight", fight, 128), ("music_boss", boss, 128)):
        if not sys.argv[1:] or name in sys.argv[1:]:
            x = make()
            print(name, "%.1f s, %.1f LUFS, peak %.2f, step at the seam %.4f" % (len(x) / SR, mean_loud(x), np.abs(x).max(), np.abs(x[0] - x[-1]).max()), flush=True)
            jobs.append((x, os.path.join(OUT, name + ".ogg"), kbit))
    write_oggs(jobs, os.environ["SFX_PACKS"])
