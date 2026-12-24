"""Synthesises every sound effect and the music loop. Needs numpy."""
import os
import wave
import numpy as np

OUT = os.environ.get("SFX_OUT", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sfx"))
SR = 22050
rng = np.random.default_rng(7)


def T(d): return np.arange(int(SR * d)) / SR
def env(t, a, k): return np.minimum(1, t / max(a, 1e-4)) * np.exp(-t * k)
def noise(t): return rng.uniform(-1, 1, len(t))


def lp(x, fc):
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(spec / (1 + (f / fc) ** 4), len(x))


def sweep(t, f0, f1, k=8.0):
    f = f1 + (f0 - f1) * np.exp(-t * k)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def bell(t, f, k=5): return (np.sin(2 * np.pi * f * t) + .4 * np.sin(4.01 * np.pi * f * t) + .2 * np.sin(6 * np.pi * f * t)) * env(t, .003, k)


def save(name, x, vol=.8):
    x = x / (np.abs(x).max() + 1e-9) * vol
    if name != "music":
        n = min(len(x), 200)
        x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def seq(notes, gap, d, k):
    out = np.zeros(int(SR * (gap * len(notes) + d)))
    for i, f in enumerate(notes):
        s = bell(T(d), f, k); a = int(SR * gap * i); out[a:a + len(s)] += s
    return out


os.makedirs(OUT, exist_ok=True)
t = T(.13); save("shot", lp(noise(t), 3800) * env(t, .001, 38) + .6 * sweep(t, 620, 120, 40) * env(t, .001, 30), .5)
t = T(.18); save("turret", lp(noise(t), 2600) * env(t, .001, 26) + .9 * sweep(t, 420, 80, 30) * env(t, .001, 20), .6)
t = T(.6); save("cannon", lp(noise(t), 1200) * env(t, .001, 9) + 1.2 * sweep(t, 190, 38, 14) * env(t, .001, 8), .85)
t = T(.9); save("boom", lp(noise(t), 900) * env(t, .002, 6) + 1.1 * sweep(t, 130, 28, 9) * env(t, .002, 5), .85)
t = T(.22); save("spit", lp(noise(t), 1700) * env(t, .02, 18) * (1 + np.sin(2 * np.pi * 38 * t)) + .5 * sweep(t, 300, 700, 12) * env(t, .02, 16), .45)
t = T(.12); save("bite", lp(noise(t), 2400) * env(t, .002, 34) + .5 * sweep(t, 260, 90, 30) * env(t, .002, 30), .4)
t = T(.3); save("die", sweep(t, 420, 70, 9) * env(t, .005, 10) + .6 * lp(noise(t), 1500) * env(t, .005, 14), .5)
t = T(.06); save("click", sweep(t, 1300, 800, 40) * env(t, .001, 60), .35)
t = T(.12); save("order", sweep(t, 640, 880, 20) * env(t, .003, 28), .3)
t = T(.3); save("place", lp(noise(t), 900) * env(t, .002, 16) + sweep(t, 160, 60, 14) * env(t, .002, 12), .6)
save("ready", seq([660, 880], .09, .4, 8), .4)
save("cash", seq([1320, 1760, 2093], .05, .3, 13), .4)
save("deny", np.concatenate([np.sign(np.sin(2 * np.pi * 170 * T(.09))) * .5, np.zeros(700), np.sign(np.sin(2 * np.pi * 130 * T(.14))) * .5]), .3)
save("chest", seq([523, 659, 784, 1047, 1319], .075, .9, 4.5), .6)
save("enemy_chest", seq([392, 370, 311, 233], .1, .8, 5), .55)
save("alert", np.tile(np.concatenate([sweep(T(.16), 740, 740) * .8, sweep(T(.16), 554, 554) * .8]), 2), .4)
t = T(.6); save("ability", sweep(t, 220, 900, 5) * env(t, .03, 6) + .3 * lp(noise(t), 3000) * env(t, .05, 8), .4)
t = T(1.9); save("roar", lp(noise(t), 500) * env(t, .15, 1.8) * (1 + .8 * np.sin(2 * np.pi * 27 * t)) + np.sign(sweep(t, 120, 48, 1.6)) * .35 * env(t, .15, 1.8), .8)
t = T(3.6); save("engines", lp(noise(t), 420) * np.minimum(1, t / .8) * np.minimum(1, (3.6 - t) / 1.0) + .3 * np.sin(2 * np.pi * 52 * t) * np.minimum(1, (3.6 - t)), .7)
t = T(.8); save("thud", lp(noise(t), 300) * env(t, .002, 7) + sweep(t, 90, 26, 8) * env(t, .002, 6), .9)
save("win", seq([523, 659, 784, 1047, 784, 1047, 1319], .13, 1.2, 3), .6)
save("lose", seq([392, 349, 311, 262, 196], .24, 1.4, 2.4), .6)

# music: a slow 32-second loop in D minor. Everything is written circularly so it loops cleanly.
D = 32.0
N = int(SR * D)
mix = np.zeros(N)


def put(x, at, v):
    idx = (np.arange(len(x)) + int(at * SR)) % N
    np.add.at(mix, idx, x * v)


chords = [(146.8, 174.6, 220.0), (116.5, 146.8, 174.6), (130.8, 164.8, 196.0), (110.0, 138.6, 164.8)]
for bar in range(8):
    ch = chords[(bar // 2) % 4]
    t = T(5.0)
    for f in ch:
        pad = sum(np.sin(2 * np.pi * f * m * t + p) for m, p in ((1, 0), (1.004, 1), (.5, 2)))
        put(lp(pad, 900) * np.minimum(1, t / 1.2) * np.minimum(1, (5 - t) / 1.2), bar * 4, .10)
    for b in range(8):
        tt = T(.45)
        put(lp(np.sign(np.sin(2 * np.pi * ch[0] / 2 * tt)), 420) * env(tt, .005, 7), bar * 4 + b * .5, .30 if b % 4 == 0 else .19)
        tt = T(.7)
        f = ch[[0, 2, 1, 2, 0, 1, 2, 1][b]] * (4 if b % 3 == 0 else 2)
        put(bell(tt, f, 6), bar * 4 + b * .5 + .25, .055 if bar % 2 else .035)
    for b in range(4):
        tt = T(.3)
        put(sweep(tt, 130, 42, 24) * env(tt, .002, 12), bar * 4 + b, .38)
        tt = T(.07)
        put(noise(tt) * env(tt, .001, 60), bar * 4 + b + .5, .07)
save("music", np.tanh(mix * 1.2), .5)

# the same 32 seconds again, only drums and a low pulse: sfx.gd plays both together and turns this one up in fights
mix = np.zeros(N)
for bar in range(8):
    ch = chords[(bar // 2) % 4]
    for b in range(16):                                  # quarter-second pulse on the root, louder on the beat
        tt = T(.24)
        put(lp(np.sign(np.sin(2 * np.pi * ch[0] / 2 * tt)), 700) * env(tt, .004, 13), bar * 4 + b * .25, .34 if b % 4 == 0 else .2)
    for b in (0, .75, 1.5, 2, 2.75, 3.5):                # low drum
        tt = T(.4)
        put(sweep(tt, 150, 44, 20) * env(tt, .002, 9), bar * 4 + b, .5)
    for b in (1, 3):                                     # snare
        tt = T(.25)
        put(lp(noise(tt), 4200) * env(tt, .001, 17) + .5 * sweep(tt, 240, 150, 20) * env(tt, .001, 20), bar * 4 + b, .27)
    for b in range(16):
        tt = T(.05)
        put(noise(tt) * env(tt, .001, 90), bar * 4 + b * .25, .06 if b % 2 else .1)
    if bar % 2:                                          # toms lead into the next chord
        for i, f in enumerate((180, 150, 120, 95)):
            tt = T(.3)
            put(sweep(tt, f * 1.5, f, 14) * env(tt, .002, 11), bar * 4 + 3 + i * .25, .32)
save("music_fight", np.tanh(mix * 1.2), .5)


# interface sounds of the big moments
def horn(f, d):
    t = T(d)
    x = sum(np.sin(2 * np.pi * f * h * t + .3 * np.sin(2 * np.pi * 5 * t)) / h for h in range(1, 9))
    return lp(x, 1500) * np.minimum(1, t / .05) * np.minimum(1, (d - t) / .3)


save("horn", np.concatenate([horn(147, .42), horn(196, 1.1)]) , .6)
legend = np.concatenate([seq([392, 523, 659, 784, 1047, 1319, 1568], .09, 1.8, 2.2), np.zeros(1)])
pad = sum(np.sin(2 * np.pi * f * T(1.9)) for f in (261.6, 329.6, 392.0)) * env(T(1.9), .5, 1.2)
legend[int(.5 * SR):int(.5 * SR) + len(pad)] += .5 * pad
save("legend", legend, .6)
t = T(1.1); save("title", lp(noise(t), 260) * env(t, .01, 4) + sweep(t, 70, 36, 5) * env(t, .005, 3.4) + .25 * bell(t, 293.7, 3), .7)
print("ok")
