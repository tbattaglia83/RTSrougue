"""The workshop behind make_sfx.py and make_music.py: filters, rooms, struck and plucked things, voices.
Everything is mono float at 44100 Hz unless it says stereo (n x 2). Needs numpy and scipy."""
import os
import zlib
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(1)


def seed(name):
    """Every sound has its own dice, so changing one leaves the others as they were."""
    rng.bit_generator.state = np.random.default_rng(zlib.crc32(name.encode())).bit_generator.state     # the same object: others hold it too


def uni(a, b): return float(rng.uniform(a, b))
def n_of(d): return max(1, int(SR * d))
def T(d): return np.arange(n_of(d)) / SR
def white(d): return rng.standard_normal(n_of(d)) * .3


def pink(d, slope=.5):
    n = n_of(d)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1] if n > 1 else 1
    x = np.fft.irfft(spec / np.maximum(f, 20) ** slope, n)
    return x / (x.std() + 1e-9) * .3


# ------------------------------------------------------------- filters
def _sos(kind, f, order): return signal.butter(order, np.clip(f, 10, SR * .49), kind, fs=SR, output="sos")
def lp(x, f, order=2): return signal.sosfilt(_sos("low", f, order), x, axis=0)
def hp(x, f, order=2): return signal.sosfilt(_sos("high", f, order), x, axis=0)
def bp(x, a, b, order=2): return signal.sosfilt(_sos("band", [a, b], order), x, axis=0)


def bell(x, f, db, q=1.0):
    """One band louder or softer."""
    a = 10 ** (db / 40)
    w = 2 * np.pi * f / SR
    al = np.sin(w) / (2 * q)
    b = np.array([1 + al * a, -2 * np.cos(w), 1 - al * a])
    c = np.array([1 + al / a, -2 * np.cos(w), 1 - al / a])
    return signal.lfilter(b / c[0], c / c[0], x, axis=0)


def tilt(x, f, db):
    """Everything above f louder (or softer) by db."""
    lo = lp(x, f, 1)
    return lo + (x - lo) * 10 ** (db / 20)


def glide_bp(x, f, q=2.0, block=64):
    """Band-pass whose middle f moves (an array as long as x)."""
    y = np.zeros(len(x))
    z = np.zeros(2)
    for i in range(0, len(x), block):
        w = 2 * np.pi * min(f[min(i, len(f) - 1)], SR * .45) / SR
        al = np.sin(w) / (2 * q)
        a = np.array([1 + al, -2 * np.cos(w), 1 - al])
        y[i:i + block], z = signal.lfilter(np.array([al, 0, -al]) / a[0], a / a[0], x[i:i + block], zi=z)
    return y


# ------------------------------------------------------------- shapes
def curve(points, d, smooth=0.0):
    """Straight lines through (time, value)."""
    t = T(d)
    y = np.interp(t, [p[0] for p in points], [p[1] for p in points])
    if smooth > 0:
        k = np.hanning(n_of(smooth) | 1)
        y = np.convolve(np.pad(y, len(k) // 2, "edge"), k / k.sum(), "valid")[:len(t)]
    return y


def hit_env(d, attack, decay):
    """Up in `attack`, then falls by 60 dB in `decay`."""
    t = T(d)
    return np.minimum(1, t / max(attack, 1e-5)) * 10 ** (-3 * np.maximum(0, t - attack) / decay)


def fade(x, a=.002, b=.01):
    x = np.array(x, dtype=float)
    na, nb = min(len(x), n_of(a)), min(len(x), n_of(b))
    ea, eb = np.sin(np.linspace(0, np.pi / 2, na)) ** 2, np.cos(np.linspace(0, np.pi / 2, nb)) ** 2
    if x.ndim > 1:
        ea, eb = ea[:, None], eb[:, None]
    x[:na] *= ea
    x[len(x) - nb:] *= eb
    return x


def drive(x, k): return np.tanh(x * k) / np.tanh(k)


def pitch(x, semi):
    """Faster and higher, or slower and lower, like a tape."""
    r = 2 ** (semi / 12)
    if abs(semi) < 1e-6:
        return np.array(x)
    pad = np.concatenate([x, np.zeros(2000)])
    y = signal.resample(pad, int(len(pad) / r))
    return y[:int(len(x) / r) + 1]


def mix(*parts):
    """parts: (sound, start in seconds, gain). Mono and stereo may be mixed."""
    st = any(p[0].ndim > 1 for p in parts)
    n = max(int(p[1] * SR) + len(p[0]) for p in parts)
    out = np.zeros((n, 2)) if st else np.zeros(n)
    for x, at, g in parts:
        i = int(at * SR)
        if st and x.ndim == 1:
            x = np.stack([x, x], 1)
        out[i:i + len(x)] += x * g
    return out


def pan(x, p):
    """p from -1 (left) to 1 (right)."""
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], 1) * 1.2


# ------------------------------------------------------------- loudness
_K = None


def k_weight(x):
    """What the ear makes of it: BS.1770 for 44.1 kHz."""
    global _K
    if _K is None:
        def shelf():
            f0, g, q = 1681.974450955533, 3.999843853973347, .7071752369554196
            k, vh = np.tan(np.pi * f0 / SR), 10 ** (g / 20)
            vb = vh ** .4996667741545416
            a0 = 1 + k / q + k * k
            return [(vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0, 1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]

        def high():
            f0, q = 38.13547087602444, .5003270373238773
            k = np.tan(np.pi * f0 / SR)
            a0 = 1 + k / q + k * k
            return [1, -2, 1, 1, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0]
        _K = np.array([shelf(), high()])
    return signal.sosfilt(_K, x, axis=0)


def loudness(x, window=.2):
    """Loudest `window` seconds, in LUFS-like dB. A short hit is judged as the ear does: by its energy."""
    y = k_weight(x) ** 2
    if y.ndim > 1:
        y = y.sum(axis=1)
    n = n_of(window)
    if len(y) < n:
        y = np.pad(y, (0, n - len(y)))
    c = np.cumsum(np.concatenate([[0], y]))
    m = (c[n:] - c[:-n]).max() / n
    return -.691 + 10 * np.log10(m + 1e-12)


def limit(x, ceil=.89, ms=1.5):
    """Holds peaks under `ceil` without cutting them off square."""
    p = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    if p.max() <= ceil:
        return x
    n = n_of(ms / 1000) | 1
    from scipy.ndimage import maximum_filter1d
    need = np.minimum(1, ceil / np.maximum(maximum_filter1d(p, n * 2 + 1), 1e-9))
    k = np.hanning(n + 2)[1:-1]
    g = np.convolve(np.pad(need, n // 2, "edge"), k / k.sum(), "valid")[:len(p)]
    y = x * (g if x.ndim == 1 else g[:, None])
    return np.clip(y, -ceil - .02, ceil + .02)


def level(x, lufs):
    """To this loudness, peaks kept under -1 dB."""
    for _ in range(3):
        x = limit(x * 10 ** ((lufs - loudness(x)) / 20))
    return x


def tidy(x, quiet=-58, head=.002):
    """Cuts silence before and after, and starts and ends at nothing."""
    p = np.abs(x) if x.ndim == 1 else np.abs(x).max(axis=1)
    loud = np.nonzero(p > p.max() * 10 ** (quiet / 20))[0]
    a, b = max(0, loud[0] - n_of(head)), min(len(x), loud[-1] + n_of(.02))
    x = x[a:b]
    x = x - x.mean(axis=0) * 0
    return fade(x, .0012, min(.06, len(x) / SR * .3))


# ------------------------------------------------------------- places
_rooms = {}
# seconds until 60 dB down, colour (low-pass at the end), first echoes (ms), time before the tail (ms)
ROOMS = {
    "yard": (.55, 3200, [11, 19, 31, 43], 14),       # between houses
    "room": (.32, 4200, [5, 9, 14, 21], 6),
    "hall": (1.7, 3600, [17, 29, 41, 59, 73], 25),
    "field": (.9, 1900, [38, 71], 45),               # open ground with a wood at the far side
    "valley": (2.8, 1700, [95, 190, 330], 80),       # horns and roars
}


def room(name, stereo=True):
    if name not in _rooms:
        dice = np.random.default_rng(zlib.crc32(name.encode()))
        rt, tone, early, pre = ROOMS[name]
        n = n_of(rt * 1.15)
        t = np.arange(n) / SR
        ir = np.zeros((n + n_of(pre / 1000), 2))
        for c in range(2):
            x = dice.standard_normal(n)
            # high tones die sooner: three bands with their own length
            tail = 0
            for lo, hi, k in ((60, 500, 1.0), (500, 2200, .8), (2200, 9000, .45)):
                tail = tail + bp(x, lo, hi, 1) * 10 ** (-3 * t / (rt * k)) * np.minimum(1, t / .012)
            ir[n_of(pre / 1000):, c] += lp(tail, tone * 1.8, 1)
        ir /= np.sqrt((ir ** 2).sum(axis=0)).max()
        for i, ms in enumerate(early):
            for c in range(2):
                j = n_of((ms + dice.uniform(-1.5, 1.5)) / 1000)
                ir[j:j + 24, c] += np.hanning(24) * .12 * (.8 ** i)
        _rooms[name] = ir
    return _rooms[name]


def reverb(x, name="yard", wet=.25, stereo=None):
    """Sound in a place. Stays mono unless asked: the game gives every sound its own side."""
    st = x.ndim > 1 if stereo is None else stereo
    ir = room(name)
    src = x if x.ndim > 1 else np.stack([x, x], 1)
    out = np.zeros((len(x) + len(ir) - 1, 2))
    for c in range(2):
        out[:, c] = signal.fftconvolve(hp(src[:, c], 110, 1), ir[:, c]) * wet
        out[:len(x), c] += src[:, c]
    return out if st else out[:, 0]


# ------------------------------------------------------------- things that ring
def modes(freqs, decays, amps, d, attack=.0004, spread=0.0):
    """Struck solid: a handful of tones that die away, each at its own pace."""
    t = T(d)
    y = np.zeros(len(t))
    for f, k, a in zip(freqs, decays, amps):
        f = f * (1 + rng.uniform(-spread, spread))
        if f < SR * .45:
            y += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * 10 ** (-3 * t / k)
    return y * np.minimum(1, t / attack)


def blade(d=1.0, base=1450, ring=.7, bright=1.0):
    """A sword's ring: stiff bar, so the tones lie far apart and slightly out of tune with each other, in close pairs that beat."""
    r = np.array([1, 1.51, 2.32, 2.76, 3.61, 4.35, 5.4, 6.7, 8.1])
    f = np.repeat(base * r * rng.uniform(.985, 1.015, len(r)), 2)
    f[1::2] *= rng.uniform(1.002, 1.007, len(r))
    i = np.arange(len(r))
    k = np.repeat(ring * rng.uniform(.6, 1.1, len(r)) / (1 + .28 * i), 2)
    a = np.repeat(rng.uniform(.5, 1, len(r)) * bright ** i / (1 + .22 * i), 2) * np.tile([1, .7], len(r))
    return modes(f, k, a, d)


def drum(f=70, d=.9, decay=.6, bend=.35, slap=.3, tone=900):
    """A skin: the tones of a round membrane, a little sharp while it swings wide, and the stick."""
    t = T(d)
    ratio = [1, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.5]
    sharp = 1 + bend * np.exp(-t / .028)
    y = np.zeros(len(t))
    for i, r in enumerate(ratio):
        ph = 2 * np.pi * np.cumsum(f * r * (1 + rng.uniform(-.01, .01)) * sharp) / SR
        y += np.sin(ph) * 10 ** (-3 * t / (decay / (1 + .75 * i))) * [1, .55, .4, .25, .22, .15, .12, .1][i]
    y *= np.minimum(1, t / .0012)
    s = bp(white(d), 250, 2600, 1) * 10 ** (-3 * t / .06) * slap * 2
    return lp(y + s, tone * 3, 1)


def pluck(f, d=2.0, bright=.55, pos=.17, damp=.996, course=1.6):
    """A lute course: two strings a hair apart, plucked near the bridge, on a small wooden body."""
    out = np.zeros(n_of(d))
    for det in (0, course):
        ff = f * 2 ** ((det + uni(-.4, .4)) / 1200)
        per = SR / ff - .5
        n = int(per)
        fr = per - n
        burst = lp(rng.uniform(-1, 1, n + 40), 900 + 5200 * bright, 2)[39:]         # gut under a fingertip, not wire
        m = max(1, int(n * pos))
        burst = burst - np.roll(burst, m)            # where the finger is
        x = np.zeros(n_of(d))
        x[:n + 1] = burst * np.hanning(n + 1) ** .15
        g = damp ** (110 / ff) if ff < 110 else damp
        # loop: half-half average (makes high tones die first) times a fraction for the tuning
        a = np.zeros(n + 3)
        a[0] = 1
        s = .5 - .18 * bright
        for k, c in ((0, (1 - fr) * (1 - s)), (1, fr * (1 - s) + (1 - fr) * s), (2, fr * s)):
            a[n + k] -= g * c
        out += signal.lfilter([1], a, x)
    body = np.array(out)
    for bf, q, g in ((118, 6, 5), (205, 7, 5), (290, 6, 3), (430, 8, 3), (640, 7, 2)):
        body = bell(body, bf, g, q)
    body = hp(body, 70, 1)
    return fade(body / (np.abs(body).max() + 1e-9), .0006, d * .45)      # let go gently, or the end would be heard


def bow_string(f, d, attack=.25, release=.4, players=5, dark=900, grit=.05, vib=.004):
    """Low strings, several players: saw waves that wander, bow noise, the body's own tones. Stereo."""
    t = T(d)
    out = np.zeros((len(t), 2))
    for p in range(players):
        drift = np.interp(t, np.linspace(0, d, 8), rng.uniform(-.0022, .0022, 8))
        v = vib * np.sin(2 * np.pi * uni(4.6, 5.6) * t + uni(0, 6)) * np.minimum(1, t / .7)
        ph = np.cumsum(f * 2 ** (uni(-6, 6) / 1200) * (1 + drift + v)) / SR + uni(0, 1)
        saw = 2 * (ph % 1) - 1
        dt = f / SR                                   # rounds the corner of the saw, or it would whistle
        q = ph % 1
        saw = saw - np.where(q < dt, 2 * q / dt - (q / dt) ** 2 - 1, 0) - np.where(q > 1 - dt, ((q - 1) / dt) ** 2 + 2 * (q - 1) / dt + 1, 0)
        n = bp(rng.standard_normal(len(t)), 700, 4200, 1) * grit * (.6 + .4 * saw)
        env = np.minimum(1, t / (attack * uni(.85, 1.2))) ** 1.3 * np.minimum(1, np.maximum(0, d - t) / release)
        s = lp(saw + n, dark * (1 + .3 * uni(-1, 1)), 1) * env
        out += pan(s, uni(-.6, .6))
    for bf, q, g in ((98, 3, 3), (180, 4, 4), (235, 5, 3), (400, 4, 3), (700, 3, -3), (2200, 1.2, -5)):
        out = bell(out, bf, g, q)
    return out / players


def horn(f, d, attack=.07, release=.18, bright=1.0, scoop=.6, breath=.05, vib=.003, swell=None):
    """An ox horn: the louder it is blown the more upper tones it has; it slides into the note."""
    t = T(d)
    env = np.minimum(1, t / attack) ** 1.4 * np.minimum(1, np.maximum(0, d - t) / release) ** 1.2
    env = env * (swell if swell is not None else (1 - .12 * np.exp(-((t - attack * 2) / .1) ** 2)))
    semi = -scoop * np.exp(-t / (attack * .7)) - .5 * np.maximum(0, 1 - np.maximum(0, d - t) / release)
    wob = vib * np.sin(2 * np.pi * 5.1 * t) * np.clip((t - .35) / .5, 0, 1) + np.interp(t, np.linspace(0, d, 12), rng.uniform(-.0015, .0015, 12))
    ph = 2 * np.pi * np.cumsum(f * 2 ** (semi / 12) * (1 + wob)) / SR
    y = np.zeros(len(t))
    for h in range(1, 26):
        if f * h > 9000:
            break
        cut = 260 + 1700 * bright * env ** 1.5       # tones above this are weak until it is blown hard
        fh = f * h
        a = (1 / h ** .35) / (1 + (fh / cut) ** 2.6) * (1.0 if h > 1 else .8)
        y += a * np.sin(ph * h + .7 * h)
    n = bp(rng.standard_normal(len(t)), 500, 3500, 1) * breath * env
    y = (y + n) * env
    y = bell(bell(y, 480, 4, 1.4), 1150, 3, 1.6)
    return drive(y / (np.abs(y).max() + 1e-9), 1.3)


# ------------------------------------------------------------- voices
VOWEL = {   # the first five resonances of a grown man's throat
    "a": (730, 1090, 2440, 3300, 4200), "o": (520, 850, 2410, 3300, 4100), "u": (330, 800, 2240, 3200, 4000), "e": (530, 1840, 2480, 3400, 4300),
    "i": (290, 2200, 2950, 3500, 4300), "uh": (620, 1190, 2390, 3300, 4200), "er": (490, 1350, 1690, 3200, 4100), "ae": (660, 1720, 2410, 3400, 4300),
    "m": (250, 1050, 2200, 3100, 4000), "aw": (590, 880, 2540, 3300, 4100),
}


def voice(d, f0, mouth, amp, size=1.0, rough=0.0, growl=0.0, breath=.05, effort=.5, press=0.0, growl_hz=None):
    """A throat.
    f0: [(time, Hz)], mouth: [(time, vowel)], amp: [(time, 0..1)], size: >1 bigger beast (deeper resonances),
    rough: how uneven every beat of the cords is, growl: the false cords rattling along at half speed or growl_hz,
    effort: soft..shouted, press: overdrive."""
    n = n_of(d)
    t = T(d)
    f = curve(f0, d, .02)
    wander = np.interp(t, np.arange(0, d + .03, .011), rng.standard_normal(len(np.arange(0, d + .03, .011))))
    f = f * (1 + .012 * wander * (1 + 3 * rough))
    ph = np.cumsum(f) / SR
    k = ph.astype(int)
    q = ph % 1
    # one beat of the cords: opens slowly, shuts fast. The faster it shuts, the more edge.
    shut = .66 - .22 * effort
    fall = .085 - .065 * effort
    flow = np.where(q < shut, .5 - .5 * np.cos(np.pi * q / shut), np.where(q < shut + fall, np.cos(np.pi / 2 * (q - shut) / fall), 0))
    beats = 1 + rough * .55 * rng.standard_normal(k.max() + 2)
    src = np.diff(flow, prepend=0) * SR / 1500 * np.clip(beats[k], .1, 2.2)
    if growl > 0:
        if growl_hz:
            g = 2 * np.pi * np.cumsum(growl_hz * (1 + .12 * wander)) / SR
        else:
            g = np.pi * ph
        src = src * (1 - growl * (.5 + .5 * np.sin(g + .6 * np.sin(g * .5)))) * (1 + growl * .6)
    air = hp(rng.standard_normal(n), 300, 1) * breath * (.35 + .65 * flow)
    src = src + air
    a = curve(amp, d, .008)
    src = src * a
    # the mouth: five resonances in a row that move from vowel to vowel
    times = [m[0] for m in mouth]
    res = [np.interp(t, times, [VOWEL[m[1]][i] / size for m in mouth]) for i in range(5)]
    wid = [np.array([70, 90, 130, 190, 260][i]) * (1 + .5 * growl) / size ** .5 for i in range(5)]
    x = src
    for i in range(5):
        y = np.zeros(n)
        z = np.zeros(2)
        for s in range(0, n, 96):
            r = np.exp(-np.pi * wid[i] / SR)
            c = 2 * r * np.cos(2 * np.pi * min(res[i][s], 19000) / SR)
            y[s:s + 96], z = signal.lfilter([1 - c + r * r], [1, -c, r * r], x[s:s + 96], zi=z)
        x = y
    x = x / (np.abs(x).max() + 1e-9)
    if press > 0:
        x = drive(x + .12 * press * x ** 2, 1 + 3 * press)
    # what a microphone close by would add: the bite above 1500 Hz, and breath that never went through the cords
    x = tilt(x, 1500 / size ** .5, 5 + 5 * effort)
    x = x + bp(rng.standard_normal(n), 1800, 9000, 1) * a * (.3 + .7 * flow) * breath * .9
    x = hp(x, 55, 1)
    return fade(x / (np.abs(x).max() + 1e-9), .003, .02)


# ------------------------------------------------------------- air, fire, wood
def swish(d=.28, f0=500, f1=2600, q=1.3, peak=.55):
    """Something thin through the air."""
    k = np.linspace(0, 1, n_of(d))
    up = np.exp(-((k - peak) / .2) ** 2)
    return glide_bp(white(d), f0 + (f1 - f0) * up, q) * up * 3


def crackle(d, per_s=22, big=.12):
    """Fire: many tiny snaps, now and then a big one, over a soft roar that breathes."""
    y = np.zeros(n_of(d))
    for _ in range(int(per_s * d)):
        i = int(rng.uniform(0, len(y) - 900))
        l = int(rng.uniform(20, 160))
        a = rng.pareto(2.2) * .16 + .03
        if rng.random() < big:
            a, l = a * 2.5 + .15, l * 4
        s = rng.standard_normal(l) * np.exp(-np.arange(l) / (l * .22))
        y[i:i + l] += s * min(a, .9)
    y = bp(y, 900, 11000, 1)
    breath = np.interp(np.arange(len(y)) / SR, np.arange(0, d + .2, .13), .6 + .4 * rng.random(len(np.arange(0, d + .2, .13))))
    return y + bp(pink(d), 60, 520, 1) * .5 * breath


def creak(d, f=95, end=60, grit=.5):
    """Wood giving way: it sticks and slips, faster and slower, through the wood's own tones."""
    n = n_of(d)
    y = np.zeros(n)
    i = 0.0
    while i < n - 1:
        k = i / n
        y[int(i)] = rng.uniform(.5, 1) * (.4 + .6 * np.sin(np.pi * min(1, k * 1.15)))
        i += SR / (f + (end - f) * k) * (1 + rng.normal(0, .12 + .3 * grit * rng.random()))
    out = np.zeros(n)
    for m, q, g in ((330, 14, 1), (560, 18, .9), (890, 20, .7), (1420, 22, .45), (2300, 24, .25)):
        b, a = signal.iirpeak(m * uni(.9, 1.1), q, fs=SR)
        out += signal.lfilter(b, a, y) * g
    return out / (np.abs(out).max() + 1e-9)


def snap(g=1.0, lo=2500, hi=13000, d=.012):
    """The very first instant when two hard things meet. The recordings are a little soft there."""
    return bp(white(d), lo, hi, 1) * hit_env(d, .0003, d * .8) * g * 2.5


def coin(f=3100, d=.5):
    return modes(np.array([1, 1.0045, 2.31, 2.33, 3.87, 5.6]) * f, np.array([.42, .38, .25, .22, .14, .08]) * uni(.8, 1.2), [1, .8, .7, .5, .4, .25], d)


# ------------------------------------------------------------- the borrowed recordings
_packs = {}


def pack(name, semi=0.0):
    """A sound from Kenney's packs (CC0), decoded by sound_files.py into $SFX_PACKS/*.npz."""
    if not _packs:
        base = os.environ["SFX_PACKS"]
        for p in ("impact", "interface", "scifi"):
            d = np.load(os.path.join(base, p + ".npz"))
            for k in d.files:
                _packs[k] = d[k].astype(float)
            d.close()
    x = np.array(_packs[name])
    return pitch(x, semi) if semi else x


def any_of(kind, semi=(0, 0), k=None):
    """One of the five recordings of a kind, a little higher or lower. k picks one, so variants differ."""
    i = int(rng.integers(5)) if k is None else k % 5
    return pack("%s_%03d" % (kind, i), uni(*semi))
