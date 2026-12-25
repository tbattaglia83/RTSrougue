"""Turns the raw renders into game pictures: a dark rim and a soft shadow, then the right size.
python tools/ui/finish.py"""
import glob, os
import numpy as np
from PIL import Image, ImageEnhance
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")


def rim(im, width, dark=(20, 11, 6), shadow=0.0, drop=(0, 0), blur=4.0):
	a = np.asarray(im.convert("RGBA")).astype(float) / 255
	al = a[..., 3]
	far = nd.distance_transform_edt(al < .5)
	edge = np.maximum(np.clip(width + .5 - far, 0, 1), al)
	sh = nd.shift(nd.gaussian_filter(edge, blur), (drop[1], drop[0]), order=1) * shadow if shadow else 0
	base = np.clip(edge + sh * (1 - edge), 0, 1)
	d = np.array(dark) / 255
	under = d[None, None] * (base - al * base)[..., None]
	rgb_ = a[..., :3] * al[..., None] + d[None, None] * np.clip(base - al, 0, 1)[..., None]
	out_a = np.maximum(base, al)
	rgb_ = rgb_ / np.maximum(out_a, 1e-4)[..., None]
	return Image.fromarray((np.clip(np.dstack([rgb_, out_a]), 0, 1) * 255).astype("uint8"), "RGBA")


def pop(im, colour=1.18, contrast=1.08, light=1.06):
	a = im.getchannel("A")
	c = im.convert("RGB")
	for k, f in ((ImageEnhance.Color, colour), (ImageEnhance.Contrast, contrast), (ImageEnhance.Brightness, light)):
		c = k(c).enhance(f)
	# royal blue, not violet
	v = np.asarray(c).astype(float)
	r, g, b = v[..., 0], v[..., 1], v[..., 2]
	m = np.clip((b - np.maximum(r, g)) / np.maximum(b, 1) * 1.6, 0, 1)
	v = np.dstack([r * (1 - .55 * m), g + m * .16 * b, b])
	c = Image.fromarray(np.clip(v, 0, 255).astype("uint8"), "RGB")
	c.putalpha(a)
	return c


def icons():
	n = 0
	for f in glob.glob(os.path.join(HERE, "raw", "*.png")):
		name = os.path.basename(f)
		im = rim(pop(Image.open(f)), 3.2, shadow=.55, drop=(2, 4))
		folder = "icons"
		if name.startswith("cur_"):
			folder = "ui"
			im = im.crop(im.getbbox())
			im.thumbnail((96, 96), Image.LANCZOS)
			sq = Image.new("RGBA", (96, 96))
			sq.paste(im, (0, 0))
			im = sq
		else:
			im = im.resize((192, 192), Image.LANCZOS)
		im.save(os.path.join(ROOT, "assets", folder, name))
		n += 1
	print(n, "icons")


def save(im, name):
	im.save(os.path.join(ROOT, "assets", "ui", name + ".png"))


def shade(im, k, colour=1.0, add=(0, 0, 0)):
	a = np.asarray(im).astype(float)
	grey = a[..., :3].mean(-1, keepdims=True)
	a[..., :3] = np.clip((grey + (a[..., :3] - grey) * colour) * k + np.array(add), 0, 255)
	return Image.fromarray(a.astype("uint8"), "RGBA")


def skin():
	for f in glob.glob(os.path.join(HERE, "raw_skin", "*.png")):
		name = os.path.basename(f)[:-4]
		im = Image.open(f).convert("RGBA")
		flat = name in ("paper", "notice", "scroll")
		im = pop(im, 1.0 if flat else 1.12, 1.04, 1.0 if flat else 1.04)
		if name in ("panel", "bar_right", "bar_mid", "sign", "tab"):
			im = shade(im, .82, 1.0)
		if name in ("panel", "bar_right"):      # what lies inside the frame is dark, so that words stand out
			a = np.asarray(im).astype(float)
			yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
			e = 50 if name == "panel" else 44
			inside = np.clip(np.minimum(np.minimum(xx - e, a.shape[1] - e - xx), np.minimum(yy - e, a.shape[0] - e - yy)) / 6, 0, 1)[..., None]
			a[..., :3] *= 1 - .52 * inside
			im = Image.fromarray(a.astype("uint8"), "RGBA")
		if name == "bar_mid":
			a = np.asarray(im).astype(float)
			cloth = np.zeros(a.shape[:2])
			cloth[108:310] = 1
			gold = np.clip((a[..., 0] - a[..., 2]) / 60, 0, 1)
			k = (cloth * (1 - gold))[..., None]
			grey = a[..., :3].mean(-1, keepdims=True)
			a[..., :3] = a[..., :3] * (1 - k) + k * grey * np.array([.28, .55, 1.35])
			im = Image.fromarray(np.clip(a, 0, 255).astype("uint8"), "RGBA")
			save(im, name)
			continue
		im = rim(im, 2.0, shadow=.6 if not name.startswith("card") else .3, drop=(1, 5) if not name.startswith("card") else (0, 2), blur=4)
		if name.startswith("btn") or name == "card":
			save(shade(im, 1.28, 1.1, (14, 9, 2)), name + "_hover")
			h = im.size[1]
			down = shade(im, .74)
			moved = Image.new("RGBA", im.size)
			moved.paste(down, (0, 3))
			save(moved, name + "_pressed")
			save(shade(im, .62, .25), name + "_disabled")
		save(im, name)


def extras():
	"""Small things that need no model."""
	y = np.linspace(0, 1, 24)[:, None]
	g = .72 + .28 * np.clip(1 - np.abs(y - .3) / .22, 0, 1) - .34 * np.clip((y - .5) / .5, 0, 1)
	g = np.repeat(g, 48, 1) * 255
	save(Image.fromarray(np.dstack([g, g, g, np.full_like(g, 255)]).astype("uint8"), "RGBA"), "fill")
	n = 160
	yy, xx = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
	r, a = np.hypot(xx, yy + .1), np.arctan2(yy + .1, xx)
	rng = np.random.default_rng(3)
	paint = nd.gaussian_filter(rng.standard_normal((n, n)), 5)
	paint = paint / np.abs(paint).max()
	ray = np.clip(np.sin(a * 9) * 3, -1, 1) * np.clip(r * 1.4 - .2, 0, 1)
	for name, inner, outer in (("back_blue", (92, 150, 235), (10, 26, 84)), ("back_red", (226, 110, 62), (62, 10, 14)), ("back_gold", (250, 206, 104), (110, 58, 14))):
		k = np.clip(1.05 - r * .78 + ray * .07 + paint * .12, 0, 1)[..., None]
		c = np.array(outer) * (1 - k) + np.array(inner) * k
		save(Image.fromarray(np.dstack([c, np.full((n, n), 255)]).astype("uint8"), "RGBA"), name)
	knob = Image.open(os.path.join(ROOT, "assets", "ui", "knob.png"))
	knob.resize((34, 34), Image.LANCZOS).save(os.path.join(ROOT, "assets", "ui", "knob.png"))
	clouds(rng)
	k = np.clip(1 - np.hypot(xx, yy), 0, 1) ** 2
	save(Image.fromarray(np.dstack([np.full((n, n, 3), 255), k * 255]).astype("uint8"), "RGBA"), "glow")
	k = np.clip(np.sin(np.arctan2(yy, xx) * 8) * 2.2, 0, 1) * np.clip(1 - np.hypot(xx, yy), 0, 1)
	save(Image.fromarray(np.dstack([np.full((n, n, 3), 255), k * 255]).astype("uint8"), "RGBA"), "rays")


def clouds(rng):
	"""Heaps of billows, lit from the top left, for the sky behind the menu. Each billow carries smaller ones."""
	w, h = 960, 480
	yy, xx = np.mgrid[0:h, 0:w].astype(float)
	for i in range(3):
		# noise that bends every edge, coarse to fine
		def bend():
			return sum(nd.gaussian_filter(rng.standard_normal((h, w)), g) * g * k for g, k in [(28, 26), (12, 20), (5, 13), (2, 6)])
		bx, by = xx + bend(), yy + bend()
		al, top = np.zeros((h, w)), np.full((h, w), -1e9)
		li = np.zeros((h, w))
		for _ in range(150):
			x = np.clip(rng.normal(w / 2, w * .19), w * .1, w * .9)
			hill = max(.1, 1 - ((x - w / 2) / (w * .42)) ** 2) * (.75 + .25 * np.sin(x * .02 + i * 2))
			r = (18 + 58 * rng.random() ** 1.6) * (.5 + .6 * hill)
			y = h * .78 - rng.random() * h * .56 * hill
			d2 = ((bx - x) ** 2 + ((by - y) * 1.08) ** 2) / r ** 2
			z = np.sqrt(np.clip(1 - d2, 0, 1)) * r + rng.random() * 40
			a = d2 < 1
			hit = a & (z > top)
			l = .5 - .34 * (bx - x) / r - .5 * (by - y) / r
			li[hit] = l[hit]
			top[hit] = z[hit]
			al[a] = 1
		li = nd.gaussian_filter(li, 3.2) * .6 + nd.gaussian_filter(li, 11) * .4
		li = np.clip(li * .75 + .42 * (1 - yy / h) + .05, 0, 1)
		al = nd.gaussian_filter(al, 5)
		al = np.clip(al * 1.25 - .12, 0, 1) * np.clip((h * .97 - yy) / (h * .34), 0, 1)
		li = li[..., None]
		c = np.array([128, 152, 208]) * (1 - li) + np.array([255, 247, 230]) * li
		save(Image.fromarray(np.dstack([np.clip(c, 0, 255), al * 255]).astype("uint8"), "RGBA"), "cloud_%d" % i)


if __name__ == "__main__":
	icons()
	skin()
	extras()
