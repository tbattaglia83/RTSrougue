"""Models and renders the frames, boards, buttons and cloth of the interface.
blender --background --python tools/ui/skin.py -- [names...]     then: python tools/ui/finish.py
One unit is 100 pixels of the 1600 x 900 screen, rendered at double size. The margins that must not
stretch are in scripts/ui_frame.gd (CUTS)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import icons as I

DARK, MIDW, LIGHT = "#2e180a", "#4c2811", "#653818"


def bracket(x, y, sx, sy, s=1.0, m=None):
	"""An iron corner; sx, sy point out of the frame."""
	m = m or mat("iron")
	p = [(0, 0), (-.62, 0), (-.7, -.09), (-.62, -.18), (-.24, -.2), (-.2, -.24), (-.18, -.62), (-.09, -.7), (0, -.62)]
	p = [(a * sx * s, b * sy * s) for a, b in p]
	if sx * sy < 0:
		p = p[::-1]
	poly(p, m, .3, .07, .025, at=(x + .03 * sx, y + .03 * sy))
	for a, b in ((-.1, -.1), (-.55, -.09), (-.09, -.55)):
		stud(x + .03 * sx + a * sx * s, y + .03 * sy + b * sy * s, .045 * s, mat("brass"), .36)


def beams(w, h, t, col=MIDW, seed=1, z=.0, th=.32, lines=True):
	"""Four beams around a w x h box, t thick."""
	mx, my = mat("wood", col), mat("wood", col, along="y")
	for s in (-1, 1):
		plank(s * (w - t) / 2, 0, t, h - t * 1.2, my, z, th, seed + s, .01, "y")
	for s in (-1, 1):
		plank(0, s * (h - t) / 2, w, t, mx, z + .02, th, seed + 5 + s, .01)
	if lines:           # a groove cut along the beams, with a brass wire in it
		i = t * .36
		for s in (-1, 1):
			tube([(s * (w / 2 - t + i * .35), -h / 2 + t), (s * (w / 2 - t + i * .35), h / 2 - t)], .016, mat("brass"), z + th, False)
			tube([(-w / 2 + t, s * (h / 2 - t + i * .35)), (w / 2 - t, s * (h / 2 - t + i * .35))], .016, mat("brass"), z + th + .01, False)


def boards(w, h, n, col=DARK, seed=3, z=0.0, along="x"):
	for i in range(n):
		if along == "x":
			plank(0, -h / 2 + h / n * (i + .5), w, h / n - .012, mat("wood", col), z, .06, seed + i, .004)
		else:
			plank(-w / 2 + w / n * (i + .5), 0, w / n - .012, h, mat("wood", col, along="y"), z, .06, seed + i, .004, "y")


def crest(x, y, s, z=.3):
	n = count()
	poly(I.SHIELD, mat("brass"), 0, .14, .05)
	poly(I.SHIELD, mat("paint", BLUE), .1, .1, .04, scale=.84)
	I.bell(0, .02, .8, None, .19, .1)
	group(since(n), (x, y, z), scale=s)


# ---------------------------------------------------------------------------- the command bar
def bar_left():
	w, h = 2.62, 2.62
	n = count()
	beams(2.5, 2.5, .2, MIDW, 11)
	for sx in (-1, 1):
		for sy in (-1, 1):
			bracket(sx * 1.25, sy * 1.25, sx, sy, .74)
	return w, h

def bar_right():
	w, h = 3.34, 2.62
	n = count()
	boards(2.95, 2.25, 5, "#150a04", 21, -.05)
	beams(3.22, 2.5, .2, MIDW, 31)
	for sx in (-1, 1):
		for sy in (-1, 1):
			bracket(sx * 1.61, sy * 1.25, sx, sy, .74)
	return w, h

def bar_mid():
	"""The shelf for the items on top, the blue cloth for the selection under it."""
	w, h = 10.0, 1.74
	poly(rect(10.4, 1.2), mat("cloth", "#04154e"), -.05, .05, .01, at=(0, -.2))
	box(0, .4, 10.4, .16, mat("dark"), -.04, .2, .01)
	plank(0, -.8, 10.4, .15, mat("wood", MIDW), .0, .3, 41)
	plank(0, .64, 10.4, .44, mat("wood", LIGHT), .0, .34, 43)
	poly(rect(10.4, .3), mat("dark", "#1c0e06"), .3, .045, .01, at=(0, .64))
	for y in (.845, .435):
		plank(0, y, 10.4, .07, mat("wood", MIDW), .3, .1, 47 + int(y * 10))
	for y in (.37, -.7):
		tube([(-5.2, y), (5.2, y)], .02, mat("brass"), .2 if y > 0 else .3, False)
	for x in (-4.72, 4.72):
		box(x, .64, .16, .56, mat("iron"), .33, .12, .03)
		stud(x, .82, .05, mat("brass"), .45)
		stud(x, .46, .05, mat("brass"), .45)
	return w, h


# ---------------------------------------------------------------------------- boards and paper
def panel():
	w, h = 3.6, 3.0
	boards(3.3, 2.7, 7, "#180c05", 51, -.05)
	beams(3.48, 2.88, .24, MIDW, 61)
	for sx in (-1, 1):
		for sy in (-1, 1):
			bracket(sx * 1.74, sy * 1.44, sx, sy, .8)
	return w, h

def inset():
	"""A dark hollow in a board, for lists and fields."""
	w, h = 1.6, 1.0
	poly(rect(1.56, .96, .1, 4), mat("wood", MIDW), 0, .12, .04, holes=[rect(1.44, .84, .07, 4)])
	poly(rect(1.5, .9, .08, 4), mat("dark", "#150b05"), -.06, .06, .01)
	return w, h

def _sheet(w, h, seed, rough=.022, z=0.0, col="#e9d3a2"):
	r = random.Random(seed)
	p = []
	for (x0, y0), (x1, y1) in zip(rect(w, h), rect(w, h)[1:] + rect(w, h)[:1]):
		n = int(math.hypot(x1 - x0, y1 - y0) / .06)
		for i in range(n):
			k = i / n
			j = r.uniform(-rough, rough * .3) * (2.2 if r.random() < .07 else 1)
			nx, ny = (y1 - y0), -(x1 - x0)
			l = math.hypot(nx, ny)
			p.append((x0 + (x1 - x0) * k + nx / l * j, y0 + (y1 - y0) * k + ny / l * j))
	return poly(p, mat("paper", col), z, .035, .012)

def paper():
	_sheet(2.5, 1.9, 5)
	return 2.6, 2.0

def notice():
	"""Two sheets with nails."""
	o = _sheet(2.66, 2.06, 6, .02, -.03, "#c9a873")
	o.rotation_euler.z = math.radians(-1.1)
	_sheet(2.62, 2.02, 7, .022, .02)
	for x in (-1.2, 1.2):
		lathe([(0, .09), (.05, .07), (.075, .02), (.075, 0)], mat("iron"), (x, .9, .05))
	return 2.8, 2.2

def scroll():
	w, h = 3.4, 2.2
	_sheet(2.9, 1.8, 9, .016)
	for s in (-1, 1):
		tube([(-1.45, s * .92), (1.45, s * .92)], .115, mat("paper", "#dcc08a"), .06, False)
		tube([(-1.58, s * .92), (1.58, s * .92)], .05, mat("wood", MIDW), .06, False)
		for x in (-1.6, 1.6):
			ball(x, s * .92, .08, mat("brass"), .08)
			lathe([(.11, 0), (.11, .05), (0, .05)], mat("wood", MIDW), (x * .955, s * .92, .06), (0, 90 if x > 0 else -90, 0))
	return w, h

def sign():
	"""Hangs from the top of the screen on two chains."""
	w, h = 5.6, 1.0
	plank(0, -.16, 5.4, .62, mat("wood", LIGHT), 0, .16, 71, .012)
	for y in (.09, -.41):
		tube([(-2.6, y), (2.6, y)], .013, mat("dark"), .155, False)
	for s in (-1, 1):
		box(s * 2.3, -.16, .16, .68, mat("iron"), .1, .11, .03)
		for y in (.05, -.37):
			stud(s * 2.3, y, .05, mat("brass"), .21)
		for i in range(4):
			o = ring(s * 2.3, .2 + i * .115, .055, .017, mat("iron"), .17)
			o.scale = (.75, 1.25, 1) if i % 2 else (.3, 1.25, 1)
	return w, h

def tab():
	"""A small plank for a label or a count."""
	plank(0, 0, 1.5, .44, mat("wood", MIDW), 0, .12, 77, .012)
	for x in (-.64, .64):
		stud(x, 0, .045, mat("iron"), .12)
	return 1.6, .54


# ---------------------------------------------------------------------------- buttons
def _button(face, rim):
	w, h = 1.6, .56
	poly(rect(1.54, .5, .09, 3), rim, 0, .16, .05)
	poly(rect(1.42, .38, .06, 3), face, .1, .11, .04)
	for x in (-.735, .735):
		stud(x, 0, .028, mat("brass"), .15)
	return w, h

def btn_wood():
	return _button(mat("wood", "#5c3215"), mat("iron"))

def btn_blue():
	return _button(mat("paint", BLUE, shine=.4, wear=.25), mat("brass"))

def btn_red():
	return _button(mat("paint", RED, shine=.4, wear=.25), mat("brass"))

def card():
	poly(rect(.66, .66, .1, 4), mat("iron"), 0, .14, .045, holes=[rect(.54, .54, .05, 4)])
	poly(rect(.58, .58, .05, 4), mat("paint", "#5b3c22", shine=.8, wear=.1), 0, .05, .01)
	return .7, .7

def card_off():
	poly(rect(.64, .64, .09, 4), mat("wood", DARK), 0, .06, .025, holes=[rect(.55, .55, .06, 4)])
	poly(rect(.6, .6, .06, 4), mat("dark", "#170c05"), -.04, .04, .01)
	return .7, .7

def frame():
	"""Around a portrait: the middle stays open."""
	poly(rect(1.14, 1.14, .1, 1), mat("brass"), 0, .13, .05, holes=[rect(1.0, 1.0, .06, 1)])
	for x in (-.5, .5):
		for y in (-.5, .5):
			poly(rect(.18, .18), mat("iron"), .06, .1, .03, at=(x, y), rot=45)
			stud(x, y, .04, mat("brass"), .16)
	return 1.24, 1.24

def bar():
	poly(rect(1.24, .2, .05, 2), mat("iron"), 0, .1, .03, holes=[rect(1.17, .13, .03, 2)])
	poly(rect(1.2, .16, .03, 2), mat("dark", "#0c0705"), -.04, .04, .01)
	return 1.28, .24

def knob():
	disc(0, 0, .13, mat("iron"), 0, .1, .03)
	lathe([(0, .16), (.06, .14), (.1, .06), (.1, 0)], mat("brass"), (0, 0, .06))
	return .3, .3


# ---------------------------------------------------------------------------- cloth
def _banner(col, w=5.0, h=1.0, trim="#e0a53c", tail=.36):
	"""A ribbon with folds and two tails."""
	nx, ny = 220, 26
	bm = bmesh.new()
	rows = []
	for j in range(ny + 1):
		v = j / ny - .5
		row = []
		for i in range(nx + 1):
			u = i / nx - .5
			end = tail * (1 - abs(v) * 2)
			x = u * (w - 2 * end)
			fold = math.exp(-((abs(x) - w * .39) / .13) ** 2)
			z = .05 * math.sin(x * 5.2 + v * 1.4) * (.35 + abs(u)) + .16 * fold
			row.append(bm.verts.new((x, v * h * (1 - .05 * math.cos(u * 7)) - .05 * math.cos(u * math.pi) * .0, z)))
		rows.append(row)
	for j in range(ny):
		for i in range(nx):
			f = bm.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
			f.material_index = 1 if j in (2, ny - 3) else 0
			f.smooth = True
	me = bpy.data.meshes.new("banner")
	bm.to_mesh(me)
	o = add(me, mat("cloth", col))
	me.materials.append(mat("cloth", trim))
	return w + .1, h + .1

def flag_red():
	return _banner("#9c150c")

def flag_blue():
	return _banner(BLUE)

def flag_gold():
	return _banner("#c98a1c", trim="#fff0c0")


# ---------------------------------------------------------------------------- medals and seals
def _medal(rim, enamel, dots, back):
	disc(0, 0, .34, rim, 0, .12, .05)
	ring(0, 0, .3, .035, rim, .11)
	if enamel:
		ring(0, 0, .3, .022, enamel, .135)
	disc(0, 0, .265, back, .06, .07, .01)
	for i in range(dots):
		a = math.tau * i / dots + math.pi / dots
		stud(.315 * math.cos(a), .315 * math.sin(a), .026, mat("brass"), .13)
	return .74, .74

def medal_0():
	return _medal(mat("iron", "#6a6e78"), None, 4, mat("paint", "#3a2c22", shine=.8, wear=.1))

def medal_1():
	return _medal(mat("steel"), mat("paint", "#1f9a3a"), 6, mat("paint", "#0f4020", shine=.6, wear=.1))

def medal_2():
	n = count()
	poly(star(12, .37, .3), mat("brass"), -.05, .1, .03)
	r = _medal(mat("brass"), mat("paint", "#c4140a"), 12, mat("paint", "#6a0c08", shine=.6, wear=.1))
	return r

def seal():
	r = random.Random(4)
	p = [((.36 + r.uniform(-.035, .03)) * math.cos(math.tau * i / 22), (.35 + r.uniform(-.035, .03)) * math.sin(math.tau * i / 22)) for i in range(22)]
	fine = []
	for i in range(22):
		a, b, c, d = p[i - 1], p[i], p[(i + 1) % 22], p[(i + 2) % 22]
		for k in range(6):
			t = k / 6
			fine.append(tuple(.5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + d[q]) * t ** 3) for q in (0, 1)))
	poly(fine, mat("wax"), 0, .14, .06)
	ring(0, 0, .27, .025, mat("wax"), .13)
	return .8, .8


# ---------------------------------------------------------------------------- the name of the game
def title():
	w, h = 12.4, 4.2
	for s in (-1, 1):
		n = count()
		if s < 0:
			I.sword((0, -.9), 0, 1.45)
		else:                       # a cleaver, chipped
			tube([(0, -1.6), (0, -.2)], .12, mat("fur", "#7a4a26"), .1, False)
			poly([(-.16, -.3), (.2, -.3), (.62, .1), (.7, 1.3), (.5, 1.24), (.4, 1.34), (.18, 1.3), (-.16, 1.36), (-.12, .8), (-.2, .7), (-.14, .4)], mat("iron", "#777b84"), .06, .14, .05)
			for y in (-1.5, -1.2, -.9, -.6):
				ring(0, y, .06, .06, mat("cloth", RED), .1)
		group(since(n), (s * 4.7, .1, -.4), (0, 0, s * 34), 1.2)
	plank(0, -.02, 9.8, .86, mat("wood", MIDW), -.2, .22, 91, .03)
	plank(.1, .72, 9.2, .6, mat("wood", LIGHT), -.22, .22, 92, .03)
	plank(-.1, -.74, 9.4, .56, mat("wood", DARK), -.22, .22, 93, .03)
	for s in (-1, 1):
		box(s * 4.62, 0, .26, 2.2, mat("iron"), 0, .1, .03, 2 * s)
		for y in (-.8, 0, .8):
			stud(s * 4.62, y, .085, mat("brass"), .1)
	words("RTSRougue", 1.95, mat("dark", "#0c0503"), .05, -.08, .0, .16, .1, .93)
	words("RTSRougue", 1.95, mat("paint", BLUE, shine=.3), 0, -.02, .1, .2, .07, .93)
	words("RTSRougue", 1.95, mat("brass", "#ffc04a"), 0, .02, .3, .16, .04, .93)
	return w, h


# what is rendered: name -> function
ALL = [bar_left, bar_right, bar_mid, panel, inset, paper, notice, scroll, sign, tab, btn_wood, btn_blue, btn_red, card, card_off, frame, bar, knob,
	flag_red, flag_blue, flag_gold, medal_0, medal_1, medal_2, seal, title]
if __name__ == "__main__":
	want = args()
	keep = setup(64)
	for f in ALL:
		if want and f.__name__ not in want:
			continue
		clear(keep)
		w, h = f()
		shoot(os.path.join(ROOT, "tools", "ui", "raw_skin", f.__name__ + ".png"), w, h, 100 if f is title else 200)
	print("DONE")
