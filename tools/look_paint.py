"""What a painter would do for a model seen from far away: clear colours, shade and light in the paint.

    python tools/look_paint.py footman raider keep ...      (numpy and Pillow; needs the bake of convert.py)

Works on the raw bake in tools/sculpt/bake, so the look can be tuned in seconds without baking again.
"""
import os
import subprocess
import sys

import numpy as np

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "..", "assets", "look")
# gain: brightness, sat: fullness of colour, shade: how dark the painted shade is, metal: how much is left of real metal
LOOK = dict(
    footman=dict(gain=.92, sat=.95, shade=1.0),
    raider=dict(gain=.95, sat=.92, shade=1.0),
    keep=dict(gain=.72, sat=.86, shade=1.0),
    cottage=dict(gain=.56, sat=.88), barracks=dict(gain=.7, sat=.88), siege_yard=dict(gain=.7, sat=.88), roost=dict(gain=.7, sat=.88), smithy=dict(gain=.7, sat=.86), beacon=dict(gain=.72, sat=.88),
    watchtower=dict(gain=.64, sat=.92), catapult=dict(gain=.74, sat=.88), scaffold=dict(gain=.72, sat=.88), clod=dict(gain=.62, sat=.85), ruin_big=dict(gain=.44, sat=.7), ruin_small=dict(gain=.44, sat=.7),
    pine=dict(gain=.62, sat=.8, shade=1.0),
    loose=dict(gain=.9, sat=.95),
    rock=dict(gain=.62, sat=.9, shade=.9),
    villager=dict(gain=.88, sat=.95), crossbow=dict(gain=.92, sat=.95), friar=dict(gain=.88, sat=.95), wizard=dict(gain=.95, sat=1.0), archmage=dict(gain=.98, sat=1.0), marshal=dict(gain=.95, sat=.98), ranger=dict(gain=.95, sat=1.0),
    wagon=dict(gain=.85, sat=.92), owl=dict(gain=.85, sat=.95),
    gold_mine=dict(gain=.72, sat=.9), find_merchant=dict(gain=.78, sat=.9), find_shrine=dict(gain=.76, sat=.95), find_cage_ogre=dict(gain=.76, sat=.9), find_cage_knight=dict(gain=.85, sat=.92),
    find_catapult=dict(gain=.74, sat=.88), find_camp=dict(gain=.76, sat=.9), find_cart=dict(gain=.78, sat=.92))
SMALL = {n for n in LOOK if n.startswith("find_")} | {"gold_mine"}     # saved as WebP: a quarter of the size of a PNG


def paint(name):
    from PIL import Image
    R = {k: v.astype(np.float32) for k, v in np.load(f"{ROOT}/sculpt/bake/{name}.npz").items()}; o = dict(gain=1., sat=1., shade=1., metal=.4) | LOOK.get(name, {})
    lum = lambda x: (x * np.array([.3, .59, .11])).sum(-1, keepdims=True)
    col = np.clip(R["col"], 0, 1); cl = lum(R["clay"]); on = cl > .02; cl = np.clip(cl / np.percentile(cl[on], 90), 0, 1.2)
    glow, rough, metal = (np.clip(R["orm"][..., i:i + 1], 0, 1) for i in range(3)); glow = np.where(glow > .3, glow, 0)
    L = lum(col); c = np.maximum(L + (col - L) * o["sat"], 0) * o["gain"] * (1 + .15 * metal)
    k = np.clip((cl - .12) / .95, 0, 1); k = k * k * (3 - 2 * k)                  # deep creases, bright tops
    dark = 1 - o["shade"] * (1 - np.array([.24, .21, .34])); c = c * (dark + (1.1 - dark) * k)
    c = c * (1 - glow) + col * glow
    peak = c.max(-1, keepdims=True); c = c * np.where(peak > .6, (.6 + .32 * np.tanh((peak - .6) / .32)) / np.maximum(peak, 1e-4), 1)     # nothing burns out in the sun
    s = np.where(c < .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - .055)
    def save(a, what):
        im = Image.fromarray((np.clip(a, 0, 1)[::-1] * 255 + .5).astype(np.uint8))
        if name in SMALL: im.save(f"{OUT}/{name}_{what}.webp", quality=dict(col=88, orm=78, nrm=86)[what], alpha_quality=90, exact=True, method=6)      # exact: clear means glowing here, not empty
        else: im.save(f"{OUT}/{name}_{what}.png")
    save(np.dstack([s, 1 - glow]), "col"); save(np.dstack([np.clip(cl, 0, 1) ** .7, np.clip(rough * .95, .25, 1), metal * o["metal"]]), "orm"); save(R["normal"], "nrm")


def run_outside(name):
    """Blender's own Python has no Pillow"""
    subprocess.run(["python", os.path.abspath(__file__), name], check=True, env={k: v for k, v in os.environ.items() if not k.startswith("PYTHON")})


if __name__ == "__main__":
    for n in sys.argv[1:]: paint(n)
