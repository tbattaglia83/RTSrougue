"""The painter of tools/look_paint.py for the orc models:  python tools/orc_paint.py goblin tusker ...   (or: all)"""
import os
import sys

import look_paint as lp

ROOT = os.path.dirname(os.path.abspath(__file__))
# gain: brightness, sat: fullness of colour, shade: how dark the painted shade is, metal: how much real metal is left
LOOK = dict(
    raider=dict(gain=1.0, sat=.98), goblin=dict(gain=1.05, sat=1.05), runner=dict(gain=.95, sat=1.05), potter=dict(gain=1.0, sat=.98), shaman=dict(gain=1.0, sat=1.05), labourer=dict(gain=1.0, sat=.98),
    tusker=dict(gain=1.15, sat=1.05), great_hall=dict(gain=1.05, sat=1.0), war_tent=dict(gain=.74, sat=1.0), spike_tower=dict(gain=.9, sat=1.0),
    vulture=dict(gain=.95, sat=1.0), drum=dict(gain=.85, sat=1.0), loot_pile=dict(gain=.95, sat=1.0), hex_totem=dict(gain=.95, sat=1.0), boss=dict(gain=1.1, sat=1.05), chest_small=dict(gain=.95, sat=1.0), chest_large=dict(gain=1.05, sat=1.0), chest_legend=dict(gain=.62, sat=1.0))

if __name__ == "__main__":
    real = lp.ROOT; names = sys.argv[1:]
    if names == ["all"]: names = [f[:-4] for f in os.listdir(ROOT + "/orcs/bake") if f.endswith(".npz")]
    lp.ROOT = ROOT + "/orcs";
    lp.LOOK.update(LOOK); load = lp.np.load; lp.np.load = lambda p: load(p.replace("/sculpt/bake/", "/bake/"))
    from PIL import Image; np = lp.np; raw = lp.np.load; masks = []

    def shaded(p):
        """fire and gold get their own light and dark: creases go deep orange and brown instead of one flat yellow"""
        R = {k: v.astype(np.float32) for k, v in raw(p).items()}; c, o = R["col"], R["orm"]; k = R["clay"].mean(-1, keepdims=True); on = k > .02; k = np.clip(k / np.percentile(k[on], 88), 0, 1); k = k * k * (3 - 2 * k)
        fire = o[..., :1] > .3; warm = (c[..., :1] > .12) & (c[..., 2:] < .4 * c[..., :1]) & (c[..., 1:2] > .3 * c[..., :1]); gold = warm & (o[..., 2:] > .45) & ~fire
        c = np.where(fire, c * (np.array([.55, .3, .2]) * (1 - k) + np.array([1.05, 1., .9]) * k), c); c = np.where(gold, np.array([.085, .024, .003]) * (1 - k) + c * np.array([.74, .57, .5]) * k, c); masks.append(gold[::-1, :, 0])
        o = np.dstack([o[..., :1] * np.where(fire, .75, 1), o[..., 1:]]); R["col"], R["orm"] = c, o; return R
    lp.np.load = shaded
    for n in names:
        lp.paint(n); p = f"{lp.OUT}/{n}_orm.png"; a = lp.np.array(Image.open(p)); a[..., 1] = lp.np.maximum(a[..., 1], 150); a[..., 2] = a[..., 2] // 2; g = masks[-1]; a[g, 2] = 30; a[g, 1] = 165; Image.fromarray(a).save(p)     # no mirror flashes from blades
