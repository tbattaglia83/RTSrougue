"""Draws the game's own lettering: every letter is a skeleton, followed by a broad pen held at a slant.
Writes assets/fonts/Broadpen.ttf (text) and Broadpen-Bold.ttf (headings). Letters it doesn't have come from the other font (the fallback in ui.gd)."""
import os, struct
from shapely.geometry import MultiPoint
from shapely.geometry.polygon import orient
from shapely.ops import unary_union
import math

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fonts")
UNIT = 70.0            # font units per skeleton unit; 1000 units per em
STEM = "M-.8 9.3 L0 9.9 L0 .5 "
BOWL_R = "M0 4.6 Q1.2 6 2.6 6 Q4.8 6 4.8 3.3 Q4.8 .5 2.4 .5 Q1 .5 0 1.4 "
BOWL_L = "M4.6 5 Q3.6 6 2.5 6 Q0 6 0 3.1 Q0 .5 2 .5 Q3.6 .5 4.6 1.9 "
SHORT = "M-.8 5.4 L0 6 L0 .5 "
G = {
"A": "M-.9 .5 L.9 .5 M0 .5 L3.5 9.6 L4.1 9.6 L7.4 .5 M6.4 .5 L8.3 .5 M1.5 3.5 L6 3.5",
"B": "M-.9 9.5 L2.8 9.5 Q5.3 9.5 5.3 7.4 Q5.3 5.2 2.8 5.2 L.4 5.2 M2.8 5.2 Q6 5.2 6 2.8 Q6 .5 3 .5 L-.9 .5 M.4 9.5 L.4 .5",
"C": "M6.8 7.4 Q6.2 9.5 3.9 9.5 Q0 9.5 0 5 Q0 .5 3.9 .5 Q5.9 .5 7 2.3",
"D": "M-.9 9.5 L3 9.5 Q7.2 9.5 7.2 5 Q7.2 .5 3 .5 L-.9 .5 M.4 9.5 L.4 .5",
"E": "M5.8 8 L5.6 9.5 L-.9 9.5 M.4 9.5 L.4 .5 M.4 5.2 L4.6 5.2 M-.9 .5 L5.8 .5 L6.1 2",
"F": "M5.8 8 L5.6 9.5 L-.9 9.5 M.4 9.5 L.4 .5 M.4 5.2 L4.6 5.2 M-.7 .5 L1.6 .5",
"G": "M6.8 7.4 Q6.2 9.5 3.9 9.5 Q0 9.5 0 5 Q0 .5 3.9 .5 Q5.6 .5 6.8 1.5 L6.8 4.5 L4.4 4.5",
"H": "M-.8 9.5 L1.4 9.5 M.4 9.5 L.4 .5 M-.8 .5 L1.6 .5 M.4 5.2 L6.6 5.2 M5.6 9.5 L7.8 9.5 M6.6 9.5 L6.6 .5 M5.6 .5 L7.8 .5",
"I": "M-.8 9.5 L1.6 9.5 M.4 9.5 L.4 .5 M-.8 .5 L1.6 .5",
"J": "M1.6 9.5 L4.2 9.5 M3 9.5 L3 2.6 Q3 .5 1.2 .5 Q.2 .5 -.4 1.5",
"K": "M-.8 9.5 L1.4 9.5 M.4 9.5 L.4 .5 M-.8 .5 L1.6 .5 M6.2 9.5 L.6 4.7 M2.4 6 L6.4 .5 L7.4 .5",
"L": "M-.8 9.5 L1.6 9.5 M.4 9.5 L.4 .5 M-.8 .5 L5.6 .5 L6 2.2",
"M": "M-.9 9.5 L.8 9.5 L4.5 2.4 L8.2 9.5 L9.8 9.5 M.5 9.5 L.2 .5 M-.8 .5 L1.2 .5 M8.4 9.5 L8.7 .5 M7.6 .5 L9.8 .5",
"N": "M-.9 9.5 L.7 9.5 L6.9 .9 M.4 9.5 L.4 .5 M-.8 .5 L1.4 .5 M6.9 9.5 L6.9 .7 M5.8 9.5 L8 9.5",
"O": "M3.8 9.5 Q0 9.5 0 5 Q0 .5 3.8 .5 Q7.6 .5 7.6 5 Q7.6 9.5 3.8 9.5",
"P": "M-.9 9.5 L3 9.5 Q5.9 9.5 5.9 7 Q5.9 4.4 3 4.4 L.4 4.4 M.4 9.5 L.4 .5 M-.8 .5 L1.7 .5",
"Q": "M3.8 9.5 Q0 9.5 0 5 Q0 .5 3.8 .5 Q7.6 .5 7.6 5 Q7.6 9.5 3.8 9.5 M3.8 2.6 L7.2 -.8 L8.2 -.8",
"R": "M-.9 9.5 L3 9.5 Q5.7 9.5 5.7 7.2 Q5.7 4.9 3 4.9 L.4 4.9 M.4 9.5 L.4 .5 M-.8 .5 L1.6 .5 M2.8 4.9 L6.2 .5 L7.3 .5",
"S": "M5.2 7.7 Q4.8 9.5 2.8 9.5 Q.2 9.5 .2 7.4 Q.2 5.8 2.8 5.2 Q5.7 4.5 5.7 2.7 Q5.7 .5 2.7 .5 Q.4 .5 0 2.4",
"T": "M-.2 8 L0 9.5 L7 9.5 L7.2 8 M3.5 9.5 L3.5 .5 M2.3 .5 L4.8 .5",
"U": "M-.8 9.5 L1.4 9.5 M.4 9.5 L.4 3.5 Q.4 .5 3.6 .5 Q6.8 .5 6.8 3.5 L6.8 9.5 M5.7 9.5 L7.9 9.5",
"V": "M-.9 9.5 L1 9.5 M0 9.5 L3.7 .6 L7.3 9.5 M6.3 9.5 L8.2 9.5",
"W": "M-.9 9.5 L1 9.5 M0 9.5 L2.8 .6 L5.6 8.4 L8.4 .6 L11.2 9.5 M10.2 9.5 L12.1 9.5",
"X": "M-.5 9.5 L1 9.5 L6.3 .5 L7.6 .5 M6.6 9.5 L.3 .5 M5.6 9.5 L7.5 9.5 M-.8 .5 L1.2 .5",
"Y": "M-.9 9.5 L.9 9.5 M0 9.5 L3.5 4.8 L6.9 9.5 M6 9.5 L7.8 9.5 M3.5 4.8 L3.5 .5 M2.3 .5 L4.8 .5",
"Z": "M.1 8 L.3 9.5 L6.2 9.5 L0 .5 L6.3 .5 L6.6 2.1",
"a": "M.5 5.1 Q1.5 6 2.7 6 Q4.4 6 4.4 4.3 L4.4 1.3 Q4.4 .5 5.4 .7 M4.4 3.6 L2.2 3.4 Q0 3.1 0 1.9 Q0 .5 1.6 .5 Q3.2 .5 4.4 2",
"b": "M-.8 9.3 L0 9.9 L0 .8 " + BOWL_R, "c": "M4.4 4.9 Q3.6 6 2.6 6 Q0 6 0 3.2 Q0 .5 2.6 .5 Q3.9 .5 4.7 1.6",
"d": BOWL_L + "M3.8 9.3 L4.6 9.9 L4.6 1.3 Q4.6 .5 5.6 .7", "e": "M.2 3.2 L4.7 3.5 Q4.7 6 2.6 6 Q0 6 0 3.1 Q0 .5 2.7 .5 Q4 .5 4.8 1.6",
"f": "M4.2 9.1 Q3.6 9.9 2.8 9.9 Q1.2 9.9 1.2 8.2 L1.2 .5 M-.5 6 L3.4 6", "g": BOWL_L + "M4.6 5.9 L4.6 -.6 Q4.6 -2.6 2.2 -2.6 Q.8 -2.6 .1 -1.6",
"h": STEM + "M0 4.5 Q1.4 6 2.8 6 Q4.6 6 4.6 4.2 L4.6 1.3 Q4.6 .5 5.6 .7", "i": "M-.8 5.4 L0 6 L0 1.3 Q0 .5 1 .7 M-.1 8.1 L.1 9",
"j": "M-.7 5.4 L.1 6 L.1 -.9 Q.1 -2.6 -1.6 -2.5 M0 8.1 L.2 9", "k": STEM + "M4.2 6 L.2 3 M1.5 3.9 L4.4 .5 L5.4 .6",
"l": "M-.8 9.3 L0 9.9 L0 1.3 Q0 .5 1 .7", "m": SHORT + "M0 4.5 Q1.2 6 2.4 6 Q3.9 6 3.9 4.3 L3.9 .5 M3.9 4.5 Q5.1 6 6.3 6 Q7.8 6 7.8 4.3 L7.8 1.3 Q7.8 .5 8.8 .7",
"n": SHORT + "M0 4.5 Q1.4 6 2.8 6 Q4.6 6 4.6 4.2 L4.6 1.3 Q4.6 .5 5.6 .7", "o": "M2.5 6 Q0 6 0 3.2 Q0 .5 2.5 .5 Q5 .5 5 3.2 Q5 6 2.5 6",
"p": "M-.8 5.4 L0 6 L0 -2.6 " + BOWL_R, "q": BOWL_L + "M4.6 5.9 L4.6 -2.6", "r": SHORT + "M0 4.3 Q1.1 6 2.5 6 Q3.2 6 3.6 5.3",
"s": "M4 4.9 Q3.3 6 2.1 6 Q.3 6 .3 4.7 Q.3 3.7 2.2 3.3 Q4.2 2.9 4.2 1.9 Q4.2 .5 2 .5 Q.6 .5 0 1.6",
"t": "M1.2 8 L1.2 2 Q1.2 .5 2.6 .5 Q3.4 .5 3.9 1.2 M-.5 6 L3.5 6", "u": "M-.8 5.4 L0 6 L0 2.3 Q0 .5 1.8 .5 Q3.2 .5 4.5 2 M4.5 6 L4.5 1.3 Q4.5 .5 5.5 .7",
"v": "M-.8 6 L.2 6 L2.5 .7 L4.8 6", "w": "M-.8 6 L.2 6 L2.1 .7 L4 5.6 L6.1 .7 L8.2 6", "x": "M-.5 6 L.6 6 L4 .5 L5.2 .5 M4.5 6 L0 .5",
"y": "M-.8 6 L.2 6 L2.6 .9 M4.9 6 L2.1 -1.6 Q1.6 -2.6 .1 -2.4", "z": "M.1 5.2 L.3 6 L4.3 6 L.1 .5 L4.5 .5 L4.7 1.4",
"0": "M2.9 9.3 Q0 9.3 0 4.9 Q0 .5 2.9 .5 Q5.8 .5 5.8 4.9 Q5.8 9.3 2.9 9.3", "1": "M.4 7.6 L2.7 9.3 L2.7 .5 M1 .5 L4.4 .5",
"2": "M.2 7.3 Q.7 9.3 2.8 9.3 Q5.3 9.3 5.3 7 Q5.3 5 .2 .5 L5.6 .5 L5.9 1.9", "3": "M.3 8 Q1 9.3 2.7 9.3 Q5 9.3 5 7.3 Q5 5.2 2.3 5.2 Q5.6 5.2 5.6 2.9 Q5.6 .5 2.6 .5 Q.7 .5 0 2",
"4": "M4.1 .5 L4.1 9.3 L0 3 L6 3", "5": "M5.1 9.3 L.9 9.3 L.6 5.2 Q1.6 5.9 2.8 5.9 Q5.6 5.9 5.6 3.3 Q5.6 .5 2.6 .5 Q.8 .5 0 1.9",
"6": "M5 9 Q0 8.4 0 3.5 Q0 .5 2.9 .5 Q5.7 .5 5.7 3.2 Q5.7 5.8 3.1 5.8 Q1 5.8 .1 3.6", "7": "M0 7.9 L.2 9.3 L5.6 9.3 L2 .5",
"8": "M2.8 9.3 Q.4 9.3 .4 7.3 Q.4 5.8 2.8 5.1 Q5.7 4.4 5.7 2.7 Q5.7 .5 2.8 .5 Q0 .5 0 2.7 Q0 4.4 2.8 5.1 Q5.3 5.8 5.3 7.3 Q5.3 9.3 2.8 9.3",
"9": "M.7 .8 Q5.7 1.4 5.7 6.3 Q5.7 9.3 2.8 9.3 Q0 9.3 0 6.6 Q0 4 2.6 4 Q4.7 4 5.6 6.2",
".": "M0 .5 L.15 1.3", ",": "M.4 1.2 L-.2 -.9", ":": "M0 .5 L.15 1.3 M0 4.6 L.15 5.4", ";": "M.4 1.2 L-.2 -.9 M.2 4.6 L.35 5.4", "!": "M0 9.5 L0 3.3 M-.05 .5 L.1 1.3",
"?": "M0 7.6 Q.6 9.5 2.5 9.5 Q4.8 9.5 4.8 7.4 Q4.8 5.6 2.4 4.6 L2.4 3.2 M2.35 .5 L2.5 1.3", "'": "M.2 9.7 L0 7.4", "\"": "M.2 9.7 L0 7.4 M2.5 9.7 L2.3 7.4",
"-": "M0 3.8 L2.8 3.8", "+": "M0 4.4 L5 4.4 M2.5 6.9 L2.5 1.9", "/": "M0 -.6 L3.8 10", "(": "M2 10.3 Q0 8 0 4.4 Q0 .8 2 -1.5", ")": "M0 10.3 Q2 8 2 4.4 Q2 .8 0 -1.5",
"%": "M6.6 9.4 L.8 .5 M1.4 9.3 Q0 9.3 0 7.7 Q0 6.1 1.4 6.1 Q2.8 6.1 2.8 7.7 Q2.8 9.3 1.4 9.3 M6.2 3.8 Q4.8 3.8 4.8 2.1 Q4.8 .5 6.2 .5 Q7.6 .5 7.6 2.1 Q7.6 3.8 6.2 3.8",
"&": "M7 .5 L1.7 6.2 Q.9 7.1 .9 7.8 Q.9 9.4 2.6 9.4 Q4.2 9.4 4.2 7.9 Q4.2 6.6 2 5.3 Q0 4.2 0 2.6 Q0 .5 2.5 .5 Q5.4 .5 6.4 4.5",
}
NIB_W, NIB_T, NIB_A = 1.9, .42, math.radians(32)


def nib(x, y, w):
	t = NIB_T
	c, s = math.cos(NIB_A), math.sin(NIB_A)
	return [(x + a * w / 2 * c - b * t / 2 * s, y + a * w / 2 * s + b * t / 2 * c) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]


def path(d):
	"""M, L and Q (one bend) into lists of points."""
	t, i, out = d.replace("M", " M ").replace("L", " L ").replace("Q", " Q ").split(), 0, []
	while i < len(t):
		k = t[i]
		n = {"M": 2, "L": 2, "Q": 4}[k]
		v = [float(x) for x in t[i + 1:i + 1 + n]]
		i += 1 + n
		if k == "M":
			out.append([(v[0], v[1])])
		elif k == "L":
			out[-1].append((v[0], v[1]))
		else:
			x0, y0 = out[-1][-1]
			for j in range(1, 13):
				u = j / 12
				out[-1].append(((1 - u) ** 2 * x0 + 2 * u * (1 - u) * v[0] + u * u * v[2], (1 - u) ** 2 * y0 + 2 * u * (1 - u) * v[1] + u * u * v[3]))
	return out


def shape(ch):
	small = ch in "%"
	bits = []
	for line in path(G[ch]):
		w = NIB_W * (.62 if small else 1)
		for a, b in zip(line, line[1:]):
			bits.append(MultiPoint(nib(*a, w) + nib(*b, w)).convex_hull)
	g = unary_union(bits)
	return g.buffer(-.09).buffer(.2).buffer(-.09)      # ink softens the corners


def contours(g):
	out = []
	for p in (g.geoms if g.geom_type == "MultiPolygon" else [g]):
		p = orient(p, -1)
		for r in [p.exterior] + list(p.interiors):
			out.append([(round(x * UNIT), round(y * UNIT)) for x, y in list(r.coords)[:-1]])
	return out


def build(name, wide, thick, side_gap):
	global NIB_W, NIB_T
	NIB_W, NIB_T = wide, thick
	glyphs = [(".notdef", 0, [], 400), (" ", 32, [], 270)]
	for ch in sorted(G, key=ord):
		g = shape(ch).simplify(.012)
		x0, _, x1, _ = g.bounds
		side = side_gap if ch.isalnum() else side_gap + .1
		moved = [[(x - round((x0 - side) * UNIT), y) for x, y in c] for c in contours(g)]
		glyphs.append((ch, ord(ch), moved, round((x1 - x0 + 2 * side) * UNIT)))
	glyf, loca, hmtx, most_p, most_c = b"", [0], b"", 0, 0
	boxes = []
	for _, _, cs, adv in glyphs:
		pts = [p for c in cs for p in c]
		if not pts:
			hmtx += struct.pack(">Hh", adv, 0)
			loca.append(len(glyf))
			continue
		xs, ys = [p[0] for p in pts], [p[1] for p in pts]
		box = (min(xs), min(ys), max(xs), max(ys))
		boxes.append(box)
		b = struct.pack(">hhhhh", len(cs), *box)
		n = -1
		for c in cs:
			n += len(c)
			b += struct.pack(">H", n)
		b += struct.pack(">H", 0) + b"\x01" * len(pts)
		for k in (0, 1):
			last = 0
			for p in pts:
				b += struct.pack(">h", p[k] - last)
				last = p[k]
		b += b"\0" * (-len(b) % 4)
		glyf += b
		loca.append(len(glyf))
		hmtx += struct.pack(">Hh", adv, box[0])
		most_p, most_c = max(most_p, len(pts)), max(most_c, len(cs))
	n = len(glyphs)
	bb = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))
	up, down = 800, -250
	widest = max(g[3] for g in glyphs)
	codes = [(g[1], i) for i, g in enumerate(glyphs) if g[1]]
	seg = codes + [(0xFFFF, 0)]
	m = len(seg)
	e = int(math.log2(m))
	sub = struct.pack(">HHHHHHH", 4, 16 + 8 * m, 0, 2 * m, 2 * 2 ** e, e, 2 * m - 2 * 2 ** e)
	sub += b"".join(struct.pack(">H", c) for c, _ in seg) + b"\0\0" + b"".join(struct.pack(">H", c) for c, _ in seg)
	sub += b"".join(struct.pack(">H", (i - c) & 0xFFFF if c != 0xFFFF else 1) for c, i in seg) + b"\0\0" * m
	names = {1: name, 2: "Regular", 3: name + " 1", 4: name, 5: "Version 1.0", 6: name}
	rec, text = b"", b""
	for k, v in names.items():
		s = v.encode("utf-16-be")
		rec += struct.pack(">HHHHHH", 3, 1, 0x409, k, len(s), len(text))
		text += s
	now = 3800000000
	T = {
		b"head": struct.pack(">IIIIHHqqhhhhHHhhh", 0x10000, 0x10000, 0, 0x5F0F3CF5, 3, 1000, now, now, *bb, 0, 8, 2, 1, 0),
		b"hhea": struct.pack(">IhhhHhhhhhhhhhhhH", 0x10000, up, down, 0, widest, 0, 0, bb[2], 1, 0, 0, 0, 0, 0, 0, 0, n),
		b"maxp": struct.pack(">IHHHHHHHHHHHHHH", 0x10000, n, most_p, most_c, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0),
		b"OS/2": struct.pack(">HhHHHhhhhhhhhhhh10sIIII4sHHHhhhHHIIhhHHH", 4, 500, 700, 5, 0, 650, 600, 0, 75, 650, 600, 0, 350, 50, 260, 0, b"\0" * 10, 1, 0, 0, 0, b"RTSR", 0x40, 32, 126, up, down, 0, 900, 300, 1, 0, 455, 700, 0, 32, 1),
		b"hmtx": hmtx, b"cmap": struct.pack(">HHHHI", 0, 1, 3, 1, 12) + sub,
		b"loca": b"".join(struct.pack(">I", x) for x in loca), b"glyf": glyf,
		b"name": struct.pack(">HHH", 0, len(names), 6 + 12 * len(names)) + rec + text, b"post": struct.pack(">IIhhIIIII", 0x30000, 0, -100, 50, 0, 0, 0, 0, 0),
	}
	def total(b):
		b += b"\0" * (-len(b) % 4)
		return sum(struct.unpack(">%dI" % (len(b) // 4), b)) & 0xFFFFFFFF
	e = int(math.log2(len(T)))
	head = struct.pack(">IHHHH", 0x10000, len(T), 16 * 2 ** e, e, 16 * len(T) - 16 * 2 ** e)
	at, body = 12 + 16 * len(T), b""
	for tag in sorted(T):
		head += struct.pack(">4sIII", tag, total(T[tag]), at + len(body), len(T[tag]))
		body += T[tag] + b"\0" * (-len(T[tag]) % 4)
	f = bytearray(head + body)
	k = f.index(struct.pack(">II", 0x10000, 0x10000) + b"\0\0\0\0\x5f\x0f\x3c\xf5")
	struct.pack_into(">I", f, k + 8, (0xB1B0AFBA - total(bytes(f))) & 0xFFFFFFFF)
	open(os.path.join(OUT, name + ".ttf"), "wb").write(f)
	print(n, "letters,", len(f) // 1024, "KB")


if __name__ == "__main__":
	build("Broadpen", 1.5, .5, .36)
	build("Broadpen-Bold", 1.95, .45, .32)
