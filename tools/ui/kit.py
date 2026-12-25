"""Shapes, materials and light for the pictures of the interface. Used by skin.py and icons.py inside Blender.
Everything lies in the XY plane and is seen from straight above (+Z); light comes from the top left."""
import bpy, bmesh, math, os, random, sys
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BLUE, RED, GOLD, INK = "#0d3fbe", "#a3140a", "#e0a53c", "#241409"
_mats = {}


def rgb(h, a=1.0):
	if not isinstance(h, str):
		return (*h[:3], a)
	c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
	return (*[x / 12.92 if x < .04045 else ((x + .055) / 1.055) ** 2.4 for x in c], a)


class Nodes:
	def __init__(s, name):
		s.m = bpy.data.materials.new(name)
		s.m.use_nodes = True
		s.t = s.m.node_tree
		s.t.nodes.clear()

	def new(s, kind, **kw):
		n = s.t.nodes.new("ShaderNode" + kind)
		for k, v in kw.items():
			if isinstance(k, str) and hasattr(n, k):
				setattr(n, k, v)
		return n

	def put(s, sock, v):
		if hasattr(v, "is_output") or hasattr(v, "links"):
			s.t.links.new(v, sock)
		else:
			sock.default_value = v

	def math(s, op, a, b=0.0):
		n = s.new("Math", operation=op, use_clamp=False)
		s.put(n.inputs[0], a)
		s.put(n.inputs[1], b)
		return n.outputs[0]

	def ramp(s, v, a, b, lo=0.0, hi=1.0):
		n = s.new("MapRange")
		for i, x in enumerate((v, a, b, lo, hi)):
			s.put(n.inputs[i], x)
		return n.outputs[0]

	def mix(s, f, a, b):
		n = s.new("Mix", data_type="RGBA")
		s.put(n.inputs[0], f)
		s.put(n.inputs[6], a)
		s.put(n.inputs[7], b)
		return n.outputs[2]

	def coords(s, scale=(1, 1, 1)):
		"""Every part gets its own piece of the pattern."""
		c, r = s.new("TexCoord"), s.new("ObjectInfo")
		m = s.new("VectorMath", operation="MULTIPLY")
		s.put(m.inputs[0], c.outputs["Object"])
		m.inputs[1].default_value = scale
		k = s.new("VectorMath", operation="MULTIPLY_ADD")
		s.put(k.inputs[0], r.outputs["Random"])
		k.inputs[1].default_value = (37.0, 91.0, 17.0)
		s.put(k.inputs[2], m.outputs[0])
		return k.outputs[0]

	def noise(s, size, detail=5.0, rough=.6, scale=(1, 1, 1), bend=0.0):
		n = s.new("TexNoise")
		s.put(n.inputs["Vector"], s.coords(scale))
		n.inputs["Scale"].default_value = size
		n.inputs["Detail"].default_value = detail
		n.inputs["Roughness"].default_value = rough
		n.inputs["Distortion"].default_value = bend
		return n.outputs[0]

	def random(s):
		return s.new("ObjectInfo").outputs["Random"]

	def edge(s, a=.51, b=.58):
		return s.ramp(s.new("NewGeometry").outputs["Pointiness"], a, b)

	def ao(s, dist=.25):
		n = s.new("AmbientOcclusion", samples=8)
		n.inputs["Distance"].default_value = dist
		return n.outputs["AO"]

	def done(s, col, rough=.5, metal=0.0, bump=None, strength=.4, glow=None, glow_by=0.0, coat=0.0, dirt=.75, trans=0.0):
		b = s.new("BsdfPrincipled")
		o = s.new("OutputMaterial")
		if dirt > 0:
			col = s.mix(s.math("MULTIPLY", s.ramp(s.ao(), .85, .25), dirt), col, rgb("#120905"))
		s.put(b.inputs["Base Color"], col)
		s.put(b.inputs["Roughness"], rough)
		s.put(b.inputs["Metallic"], metal)
		s.put(b.inputs["Coat Weight"], coat)
		s.put(b.inputs["Transmission Weight"], trans)
		b.inputs["Coat Roughness"].default_value = .12
		if glow:
			b.inputs["Emission Color"].default_value = rgb(glow)
			b.inputs["Emission Strength"].default_value = glow_by
		if bump is not None:
			n = s.new("Bump")
			n.inputs["Strength"].default_value = strength
			n.inputs["Distance"].default_value = .05
			s.put(n.inputs["Height"], bump)
			s.put(b.inputs["Normal"], n.outputs[0])
		s.t.links.new(b.outputs[0], o.inputs[0])
		return s.m


def mat(kind, col=None, **kw):
	key = (kind, col, tuple(sorted(kw.items())))
	if key not in _mats:
		_mats[key] = globals()["_" + kind](*([col] if col else []), **kw)
	return _mats[key]


def _wood(col="#7a4a24", along="x", fine=1.0):
	n = Nodes("wood")
	sc = (.55, 7, 7) if along == "x" else (7, .55, 7)
	g = n.noise(1.6 * fine, 7, .62, sc, .9)
	f = n.noise(7 * fine, 4, .7, sc)
	c = n.mix(n.ramp(g, .32, .68), rgb(col), n.mix(.62, rgb(col), rgb("#1d0d05")))
	c = n.mix(n.ramp(g, .5, .72), n.mix(.35, rgb(col), rgb("#d59a55")), c)
	c = n.mix(n.math("MULTIPLY", n.random(), .38), c, rgb("#2a1408"))
	c = n.mix(n.math("MULTIPLY", n.edge(), .75), c, rgb("#d9a566"))
	return n.done(c, n.ramp(g, .3, .7, .42, .66), 0, n.math("ADD", g, n.math("MULTIPLY", f, .5)), .75)


def _iron(col="#4a4d55"):
	n = Nodes("iron")
	v = n.new("TexVoronoi", feature="SMOOTH_F1")
	n.put(v.inputs["Vector"], n.coords())
	v.inputs["Scale"].default_value = 9
	g = n.noise(9, 6, .7)
	c = n.mix(n.ramp(g, .35, .7), rgb(col), n.mix(.55, rgb(col), rgb("#17181c")))
	c = n.mix(n.ramp(n.noise(4, 6, .7), .58, .7, 0, .6), c, rgb("#5b3320"))
	c = n.mix(n.edge(), c, rgb("#c9cdd6"))
	return n.done(c, n.ramp(g, .3, .7, .3, .52), .85, n.math("ADD", v.outputs[0], n.math("MULTIPLY", g, .5)), .45)


def _brass(col="#f0b040"):
	n = Nodes("brass")
	g = n.noise(7, 6, .7)
	c = n.mix(n.ramp(g, .35, .72), rgb(col), n.mix(.5, rgb(col), rgb("#7a3f0c")))
	c = n.mix(n.edge(), c, rgb("#ffedb0"))
	return n.done(c, n.ramp(g, .3, .7, .2, .38), .92, g, .22)


def _steel(col="#b9c2cf"):
	n = Nodes("steel")
	g = n.noise(5, 6, .7, (1, 1, 1))
	c = n.mix(n.ramp(g, .4, .72), rgb(col), n.mix(.4, rgb(col), rgb("#3c4656")))
	c = n.mix(n.edge(), c, rgb("#ffffff"))
	return n.done(c, n.ramp(g, .3, .7, .2, .36), .85, g, .25)


def _paint(col=BLUE, shine=.35, wear=.5):
	"""Painted wood or enamel, rubbed off at the edges."""
	n = Nodes("paint")
	g = n.noise(4, 6, .7)
	c = n.mix(n.ramp(g, .32, .7), rgb(col), n.mix(.42, rgb(col), rgb("#0a0712")))
	c = n.mix(n.math("MULTIPLY", n.edge(), wear), c, n.mix(.55, rgb(col), rgb("#ffffff")))
	return n.done(c, shine, 0, g, .3, coat=.12)


def _cloth(col=BLUE):
	n = Nodes("cloth")
	a = n.noise(1, 1, .5, (110, 9, 9))
	b = n.noise(1, 1, .5, (9, 110, 9))
	g = n.noise(2.4, 6, .65)
	c = n.mix(n.ramp(g, .3, .72), rgb(col), n.mix(.5, rgb(col), rgb("#080611")))
	c = n.mix(n.math("MULTIPLY", n.edge(), .4), c, n.mix(.5, rgb(col), rgb("#ffffff")))
	return n.done(c, .85, 0, n.math("ADD", n.math("ADD", a, b), n.math("MULTIPLY", g, 2)), .5)


def _paper(col="#e6cf9c"):
	n = Nodes("paper")
	g = n.noise(1.3, 8, .68)
	f = n.noise(22, 4, .7)
	c = n.mix(n.ramp(g, .35, .7), rgb(col), n.mix(.4, rgb(col), rgb("#a8793f")))
	c = n.mix(n.ramp(f, .58, .75, 0, .35), c, rgb("#8c6232"))
	return n.done(c, .9, 0, n.math("ADD", g, n.math("MULTIPLY", f, .4)), .35, dirt=.55)


def _wax(col="#a81c16"):
	n = Nodes("wax")
	g = n.noise(3, 4, .6)
	return n.done(n.mix(n.ramp(g, .3, .7), rgb(col), n.mix(.4, rgb(col), rgb("#300404"))), .28, 0, g, .35, coat=.5)


def _skin(col="#e0a078"):
	n = Nodes("skin")
	g = n.noise(3, 5, .6)
	return n.done(n.mix(n.ramp(g, .35, .7), rgb(col), n.mix(.3, rgb(col), rgb("#9a3a20"))), .5, 0, g, .25)


def _stone(col="#8b8d92"):
	n = Nodes("stone")
	g = n.noise(4, 8, .72)
	c = n.mix(n.ramp(g, .35, .68), rgb(col), n.mix(.55, rgb(col), rgb("#22242c")))
	return n.done(n.mix(n.math("MULTIPLY", n.edge(), .6), c, rgb("#e6e4dc")), .8, 0, g, .9)


def _bone(col="#ead9b4"):
	n = Nodes("bone")
	g = n.noise(5, 6, .7)
	return n.done(n.mix(n.ramp(g, .4, .72), rgb(col), n.mix(.45, rgb(col), rgb("#7a4f28"))), .5, 0, g, .5)


def _fur(col="#8a5a34"):
	n = Nodes("fur")
	g = n.noise(9, 6, .7, (1, .25, 1))
	return n.done(n.mix(n.ramp(g, .35, .65), rgb(col), n.mix(.6, rgb(col), rgb("#1c0e06"))), .9, 0, g, 1.0)


def _dark(col="#1a100a"):
	n = Nodes("dark")
	g = n.noise(3, 6, .7)
	return n.done(n.mix(n.ramp(g, .3, .7), rgb(col), n.mix(.5, rgb(col), rgb("#000000"))), .8, 0, g, .4)


def _glass(col="#6ad0ff", glow=.35):
	n = Nodes("glass")
	g = n.noise(2, 3, .5)
	return n.done(n.mix(n.ramp(g, .3, .7), rgb(col), n.mix(.35, rgb(col), rgb("#ffffff"))), .08, 0, None, 0, glow=col, glow_by=glow, coat=1.0, dirt=.4)


def _glow(col="#ffb347", by=3.0):
	n = Nodes("glow")
	return n.done(rgb("#000000"), 1.0, 0, None, 0, glow=col, glow_by=min(1.5, .55 + by * .3), dirt=0)


# ------------------------------------------------------------------ shapes
def add(me, m, name="part"):
	if m:
		me.materials.append(m)
	o = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(o)
	return o


def soft(o, bevel=.02, seg=3, angle=35):
	if bevel > 0:
		b = o.modifiers.new("b", "BEVEL")
		b.width, b.segments, b.limit_method, b.angle_limit = bevel, seg, "ANGLE", math.radians(angle)
		b.harden_normals = False
	o.data.shade_smooth()
	w = o.modifiers.new("w", "WEIGHTED_NORMAL")
	w.keep_sharp = True
	return o


def poly(pts, m, z=0.0, h=.12, bevel=.03, holes=(), rot=0.0, at=(0, 0), scale=1.0):
	"""A flat shape with thickness. pts run around the outline."""
	cu = bpy.data.curves.new("poly", "CURVE")
	cu.dimensions, cu.fill_mode = "2D", "BOTH"
	bevel = min(bevel, h * .45)
	cu.extrude = max(0.0, h / 2 - bevel)
	cu.bevel_depth, cu.bevel_resolution = bevel, 3
	cu.offset = -bevel
	for ring in [pts, *holes]:
		s = cu.splines.new("POLY")
		s.points.add(len(ring) - 1)
		for p, q in zip(s.points, ring):
			p.co = (q[0] * scale, q[1] * scale, 0, 1)
		s.use_cyclic_u = True
	cu.materials.append(m)
	tmp = bpy.data.objects.new("poly", cu)
	bpy.context.scene.collection.objects.link(tmp)
	bpy.context.view_layer.update()
	me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
	bpy.data.objects.remove(tmp)
	o = add(me, None, "poly")
	if not me.materials:
		me.materials.append(m)
	me.shade_smooth()
	e = o.modifiers.new("e", "EDGE_SPLIT")
	e.split_angle = math.radians(50)
	o.location = (*at, z + h / 2)
	o.rotation_euler.z = math.radians(rot)
	return o


def box(x, y, w, d, m, z=0.0, h=.12, bevel=.03, rot=0.0):
	"""x, y = the middle."""
	bm = bmesh.new()
	bmesh.ops.create_cube(bm, size=1)
	bmesh.ops.scale(bm, vec=(w, d, h), verts=bm.verts)
	me = bpy.data.meshes.new("box")
	bm.to_mesh(me)
	o = add(me, m, "box")
	o.location = (x, y, z + h / 2)
	o.rotation_euler.z = math.radians(rot)
	return soft(o, min(bevel, w * .45, d * .45, h * .45))


def plank(x, y, w, d, m, z=0.0, h=.12, seed=0, rough=.012, along="x"):
	"""A hand-cut board: the edges wander a little."""
	r = random.Random(seed)
	n = max(6, int((w if along == "x" else d) / .12))
	a, b = [], []
	for i in range(n + 1):
		k = i / n - .5
		j, l = r.uniform(-rough, rough), r.uniform(-rough, rough)
		if along == "x":
			a.append((k * w, -d / 2 + j))
			b.append((k * w, d / 2 + l))
		else:
			a.append((-w / 2 + j, k * d))
			b.append((w / 2 + l, k * d))
	return poly((a + b[::-1]) if along == "x" else (b + a[::-1])[::1], m, z, h, min(.025, h * .3), at=(x, y))


def ball(x, y, r, m, z=0.0, squash=(1, 1, 1), rot=0.0):
	bm = bmesh.new()
	bmesh.ops.create_uvsphere(bm, u_segments=36, v_segments=20, radius=r)
	me = bpy.data.meshes.new("ball")
	bm.to_mesh(me)
	me.shade_smooth()
	o = add(me, m, "ball")
	o.location, o.scale = (x, y, z), squash
	o.rotation_euler.z = math.radians(rot)
	return o


def lathe(profile, m, at=(0, 0, 0), tilt=(0, 0, 0), seg=48):
	"""profile = [(radius, height)], turned around the local Z axis; tilt in degrees."""
	bm = bmesh.new()
	rings = [[bm.verts.new((r * math.cos(math.tau * i / seg), r * math.sin(math.tau * i / seg), h)) for i in range(seg)] for r, h in profile]
	for a, b in zip(rings, rings[1:]):
		for i in range(seg):
			j = (i + 1) % seg
			bm.faces.new((a[i], a[j], b[j], b[i]))
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	me = bpy.data.meshes.new("lathe")
	bm.to_mesh(me)
	me.shade_smooth()
	o = add(me, m, "lathe")
	e = o.modifiers.new("e", "EDGE_SPLIT")
	e.split_angle = math.radians(40)
	o.location = at
	o.rotation_euler = [math.radians(a) for a in tilt]
	return o


def disc(x, y, r, m, z=0.0, h=.1, bevel=.03):
	return lathe([(0, 0), (r, 0), (r, h - bevel), (r - bevel * .3, h - bevel * .3), (r - bevel, h), (0, h)], m, (x, y, z))


def ring(x, y, r, t, m, z=0.0, squash=1.0):
	return lathe([(r + t * math.cos(a), t * squash * math.sin(a)) for a in [math.tau * i / 14 for i in range(15)]], m, (x, y, z), seg=64)


def tube(pts, r, m, z=0.0, smooth=True, closed=False):
	"""A round bar along points (x, y) or (x, y, z); r is a number or one per point."""
	cu = bpy.data.curves.new("tube", "CURVE")
	cu.dimensions, cu.bevel_depth, cu.bevel_resolution, cu.use_fill_caps = "3D", 1.0, 5, True
	s = cu.splines.new("NURBS" if smooth else "POLY")
	s.points.add(len(pts) - 1)
	for i, p in enumerate(pts):
		s.points[i].co = (p[0], p[1], z + (p[2] if len(p) > 2 else 0), 1)
		s.points[i].radius = r if not isinstance(r, (list, tuple)) else r[i]
	if smooth:
		s.order_u, s.use_endpoint_u, s.resolution_u = min(4, len(pts)), True, 8
	s.use_cyclic_u = closed
	cu.materials.append(m)
	o = bpy.data.objects.new("tube", cu)
	bpy.context.scene.collection.objects.link(o)
	return o


def stud(x, y, r=.05, m=None, z=0.0):
	return lathe([(r * math.cos(a), r * .75 * math.sin(a)) for a in [math.pi / 2 * i / 6 for i in range(7)]], m or mat("iron"), (x, y, z), seg=20)


def rect(w, d, cut=0.0, n=1):
	"""Outline of a box around 0, 0 with cut or (n > 1) round corners."""
	if cut <= 0:
		return [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)]
	out = []
	for sx, sy, a in ((1, -1, -90), (1, 1, 0), (-1, 1, 90), (-1, -1, 180)):
		cx, cy = sx * (w / 2 - cut), sy * (d / 2 - cut)
		for i in range(n + 1):
			t = math.radians(a + 90 * i / n)
			out.append((cx + cut * math.cos(t), cy + cut * math.sin(t)))
	return out


def circle(r, n=32, x=0.0, y=0.0, sq=1.0):
	return [(x + r * math.cos(math.tau * i / n), y + r * sq * math.sin(math.tau * i / n)) for i in range(n)]


def star(n, r1, r2, turn=90.0):
	return [((r1 if i % 2 == 0 else r2) * math.cos(math.radians(turn) + math.pi * i / n), (r1 if i % 2 == 0 else r2) * math.sin(math.radians(turn) + math.pi * i / n)) for i in range(2 * n)]


def words(text, size, m, x=0.0, y=0.0, z=0.0, h=.1, bevel=.03, gap=1.0):
	cu = bpy.data.curves.new("words", "FONT")
	cu.font = bpy.data.fonts.load(os.path.join(ROOT, "assets", "fonts", "Broadpen-Bold.ttf"), check_existing=True)
	cu.body, cu.size, cu.align_x, cu.align_y, cu.space_character = text, size, "CENTER", "CENTER", gap
	cu.extrude, cu.bevel_depth, cu.bevel_resolution, cu.offset = max(0, h / 2 - bevel), bevel, 3, 0
	cu.materials.append(m)
	o = bpy.data.objects.new("words", cu)
	bpy.context.scene.collection.objects.link(o)
	o.location = (x, y, z + h / 2)
	return o


def group(parts, at=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
	"""Moves parts together."""
	bpy.context.view_layer.update()
	m = Matrix.Translation(at) @ Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X") @ Matrix.Scale(scale, 4)
	for o in parts:
		o.matrix_world = m @ o.matrix_world
	return parts


def since(n):
	"""Everything made after there were n objects."""
	return list(bpy.context.scene.collection.objects)[n:]


def count():
	return len(bpy.context.scene.collection.objects)


# ------------------------------------------------------------------- render
def setup(samples=48):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	_mats.clear()
	sc = bpy.context.scene
	sc.render.engine = "CYCLES"
	p = bpy.context.preferences.addons["cycles"].preferences
	for kind in ("OPTIX", "CUDA") if os.environ.get("UI_GPU") else ():       # small pictures: the processor is quick enough
		try:
			p.compute_device_type = kind
			p.get_devices()
			for d in p.devices:
				d.use = d.type == kind
			sc.cycles.device = "GPU"
			break
		except Exception:
			continue
	sc.cycles.samples = samples
	sc.cycles.use_denoising = True
	sc.cycles.max_bounces = 5
	sc.render.film_transparent = True
	sc.render.image_settings.file_format = "PNG"
	sc.render.image_settings.color_mode = "RGBA"
	sc.view_settings.view_transform = "Standard"
	sc.view_settings.look = "Medium High Contrast"
	w = bpy.data.worlds.new("w")
	sc.world = w
	w.use_nodes = True
	t = w.node_tree
	bg = t.nodes["Background"]
	# a soft sky with a bright window at the top left, for metal to mirror
	c = t.nodes.new("ShaderNodeTexCoord")
	dot = t.nodes.new("ShaderNodeVectorMath")
	dot.operation = "DOT_PRODUCT"
	dot.inputs[1].default_value = Vector((-.5, .72, .48)).normalized()
	r = t.nodes.new("ShaderNodeValToRGB")
	r.color_ramp.elements[0].position, r.color_ramp.elements[0].color = .0, rgb("#1d2030")
	r.color_ramp.elements[1].position, r.color_ramp.elements[1].color = .95, rgb("#fff3dc")
	e = r.color_ramp.elements.new(.44)
	e.color = rgb("#c4ae8c")
	e = r.color_ramp.elements.new(.2)
	e.color = rgb("#4c5a7c")
	t.links.new(c.outputs["Generated"], dot.inputs[0])
	t.links.new(dot.outputs["Value"], r.inputs[0])
	t.links.new(r.outputs[0], bg.inputs[0])
	bg.inputs[1].default_value = .75
	for d, col, e, size in ((( -.62, .62, .62), "#ffe9c8", 3.2, 6), ((.8, -.35, .55), "#8fb0ff", .55, 20)):
		l = bpy.data.lights.new("sun", "SUN")
		l.energy, l.color, l.angle = e, rgb(col)[:3], math.radians(size)
		o = bpy.data.objects.new("sun", l)
		bpy.context.scene.collection.objects.link(o)
		o.rotation_euler = Vector(d).to_track_quat("Z", "Y").to_euler()
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	cam.data.type = "ORTHO"
	cam.location = (0, 0, 20)
	cam.data.clip_end = 60
	bpy.context.scene.collection.objects.link(cam)
	sc.camera = cam
	return count()


def clear(keep):
	for o in list(bpy.context.scene.collection.objects)[keep:]:
		bpy.data.objects.remove(o)


def shoot(path, w, h, px, samples=None):
	"""w, h = the size seen, in units; px = pixels per unit."""
	sc = bpy.context.scene
	sc.camera.data.ortho_scale = max(w, h)
	sc.render.resolution_x, sc.render.resolution_y = round(w * px), round(h * px)
	if samples:
		sc.cycles.samples = samples
	sc.render.filepath = path
	os.makedirs(os.path.dirname(path), exist_ok=True)
	bpy.ops.render.render(write_still=True)


def args():
	return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
