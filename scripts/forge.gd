class_name Forge
## Makes the small meshes for Bits out of turned shapes and planks: chunky, with vertex colours (alpha 0 glows).

static var _st: SurfaceTool


static func make(kind: String) -> ArrayMesh:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var W := Bits.WOOD
	var D := Bits.DARK
	var S := Bits.STEEL
	var G := Bits.GOLD
	var B := Bits.BLUE
	var R := Bits.RED
	match kind:
		"bolt":           # crossbow bolt, larger than life so that it can be seen
			_turned([[0.0, 0.0], [0.075, 0.16], [0.03, 0.2]], 5, S, _z())
			_turned([[0.032, 0.18], [0.032, 0.86]], 5, W.lightened(0.2), _z())
			for a in 3:
				_plank(Vector3(0.015, 0.11, 0.26), Transform3D(Basis(Vector3.BACK, a * TAU / 3.0), Vector3.ZERO).translated_local(Vector3(0, 0.07, 0.74)), Color("dfe3ea"))
		"lance":          # ballista bolts, and spears from the spike tower
			_turned([[0.0, 0.0], [0.15, 0.36], [0.06, 0.46]], 6, S, _z())
			_turned([[0.066, 0.42], [0.066, 1.9]], 6, W, _z())
			_turned([[0.092, 0.5], [0.092, 0.66]], 6, D, _z())
			for a in 4:
				_plank(Vector3(0.03, 0.2, 0.42), Transform3D(Basis(Vector3.BACK, a * TAU / 4.0), Vector3.ZERO).translated_local(Vector3(0, 0.14, 1.66)), Color("d9cda8"))
		"jar":
			var m := Transform3D(Basis(), Vector3(0, -0.45, 0))
			_turned([[0.0, 0.0], [0.24, 0.04], [0.4, 0.3], [0.36, 0.55], [0.18, 0.72], [0.17, 0.8], [0.24, 0.86], [0.2, 0.9], [0.0, 0.9]], 9, Color("b5552c"), m)
			_turned([[0.405, 0.27], [0.415, 0.33], [0.4, 0.41]], 9, Color("f0c068"), m)
			_turned([[0.17, 0.88], [0.12, 1.06], [0.0, 1.22]], 6, Color(1.0, 0.62, 0.16, 0.0), m)
		"boulder":
			_rock(0.5, 7, Color("8f8474"))
		"stone":
			_rock(0.13, 3, Color("8d8272"))
		"rocket":
			_turned([[0.0, 0.0], [0.13, 0.3], [0.1, 0.3]], 7, G, _z())
			_turned([[0.1, 0.28], [0.1, 0.46]], 7, Color("f4efe2"), _z())
			_turned([[0.102, 0.46], [0.102, 0.64]], 7, B, _z())
			_turned([[0.1, 0.64], [0.1, 0.84]], 7, Color("f4efe2"), _z())
			_turned([[0.09, 0.84], [0.05, 1.05], [0.0, 1.2]], 6, Color(1.0, 0.75, 0.3, 0.0), _z())
			_plank(Vector3(0.035, 0.035, 1.1), Transform3D(Basis(), Vector3(0, -0.11, 1.0)), W)
		"dagger":
			_plank(Vector3(0.13, 0.03, 0.5), Transform3D(Basis(), Vector3(0, 0, 0.3)), Color(0.9, 0.95, 1.0, 0.55), 0.25)
			_plank(Vector3(0.34, 0.06, 0.06), Transform3D(Basis(), Vector3(0, 0, 0.58)), G)
			_plank(Vector3(0.06, 0.06, 0.24), Transform3D(Basis(), Vector3(0, 0, 0.72)), D)
		"chip":
			_plank(Vector3(0.07, 0.035, 0.3), Transform3D(), W.lightened(0.15), 0.4)
		"shard":
			_plank(Vector3(0.17, 0.04, 0.2), Transform3D(), Color("b5552c"), 0.35)
		"beam":
			_plank(Vector3(0.22, 0.2, 1.7), Transform3D(), W)
			for z in [-0.55, 0.6]:
				_plank(Vector3(0.25, 0.23, 0.1), Transform3D(Basis(), Vector3(0, 0, z)), Color("3d3a3c"))
			_plank(Vector3(0.2, 0.18, 0.14), Transform3D(Basis(), Vector3(0, 0, -0.9)), Color("2c2320"), 0.5)
		"coin":
			_turned([[0.0, -0.02], [0.13, -0.02], [0.13, 0.02], [0.0, 0.02]], 8, Color(1.0, 0.76, 0.2, 0.75), Transform3D())
		"shield":         # a footman's, lying on its back
			_plate([[-0.36, -0.52], [0.36, -0.52], [0.38, 0.06], [0.24, 0.42], [0.0, 0.62], [-0.24, 0.42], [-0.38, 0.06]], 0.09, S, B)
			_plank(Vector3(0.09, 0.12, 0.9), Transform3D(Basis(), Vector3(0, 0.02, -0.03)), G)
			_plank(Vector3(0.56, 0.12, 0.09), Transform3D(Basis(), Vector3(0, 0.02, -0.12)), G)
		"door":           # an orc's, taken from somebody's house
			for i in 3:
				_plank(Vector3(0.24, 0.09, 1.1), Transform3D(Basis(), Vector3(-0.25 + i * 0.25, 0, 0)), [W, W.darkened(0.15), W.lightened(0.08)][i])
			for z in [-0.33, 0.33]:
				_plank(Vector3(0.8, 0.13, 0.11), Transform3D(Basis(), Vector3(0, 0, z)), Color("4a4648"))
			_turned([[0.1, -0.09], [0.1, 0.09], [0.0, 0.11]], 7, R, Transform3D(Basis(), Vector3(0, 0, 0.02)))
		"helmet":
			_turned([[0.27, -0.12], [0.28, 0.0], [0.22, 0.16], [0.1, 0.25], [0.0, 0.27]], 9, S, Transform3D())
			_turned([[0.33, -0.12], [0.33, -0.07], [0.27, -0.05]], 9, G, Transform3D())
			_plank(Vector3(0.07, 0.2, 0.44), Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.3, 0.05)), B)
		"cap":            # goblins and labourers
			_turned([[0.24, -0.08], [0.23, 0.03], [0.14, 0.14], [0.0, 0.18]], 8, Color("7a4a2a"), Transform3D())
			for x in [-1, 1]:
				_turned([[0.06, 0.0], [0.0, 0.2]], 5, Color("e8dcc0"), Transform3D(Basis(Vector3.BACK, -x * 1.0), Vector3(x * 0.18, 0.05, 0)))
		"sword":
			_plank(Vector3(0.11, 0.035, 0.85), Transform3D(Basis(), Vector3(0, 0, -0.35)), S, 0.35)
			_plank(Vector3(0.36, 0.07, 0.08), Transform3D(Basis(), Vector3(0, 0, 0.1)), G)
			_plank(Vector3(0.07, 0.07, 0.26), Transform3D(Basis(), Vector3(0, 0, 0.25)), B.darkened(0.3))
		"cleaver":
			_plate([[-0.05, -0.75], [0.27, -0.8], [0.3, -0.12], [-0.05, 0.0]], 0.04, Color("8d949c"), Color("9ba2aa"))
			_plank(Vector3(0.09, 0.09, 0.42), Transform3D(Basis(), Vector3(0, 0, 0.18)), D)
		"crossbow":
			_plank(Vector3(0.1, 0.1, 0.8), Transform3D(Basis(), Vector3(0, 0, 0.1)), W)
			for x in [-1, 1]:
				_plank(Vector3(0.42, 0.07, 0.09), Transform3D(Basis(Vector3.UP, x * 0.35), Vector3(x * 0.2, 0, -0.24)), S)
		"wheel":
			_turned([[0.5, -0.07], [0.5, 0.07], [0.38, 0.07], [0.38, -0.07], [0.5, -0.07]], 12, W, Transform3D())
			for a in 3:
				_plank(Vector3(0.1, 0.08, 0.8), Transform3D(Basis(Vector3.UP, a * PI / 3.0), Vector3.ZERO), W.lightened(0.1))
			_turned([[0.12, -0.1], [0.12, 0.1], [0.0, 0.12]], 7, Color("4a4648"), Transform3D())
		"tusk":
			_turned([[0.13, 0.0], [0.11, 0.3], [0.06, 0.62], [0.0, 0.85]], 7, Color("efe3c4"), _z().translated_local(Vector3(0, -0.4, 0)))
			_turned([[0.15, 0.02], [0.15, 0.14]], 7, G, _z().translated_local(Vector3(0, -0.4, 0)))
		"coat":
			_plate([[-0.3, -0.7], [0.3, -0.7], [0.8, -0.3], [0.7, -0.1], [0.36, -0.28], [0.5, 0.75], [-0.5, 0.75], [-0.36, -0.28], [-0.7, -0.1], [-0.8, -0.3]], 0.08, Color("6b4a2e"), Color("8a6340"))
			for z in [-0.4, -0.1, 0.2, 0.5]:
				_turned([[0.06, 0.0], [0.05, 0.07], [0.0, 0.07]], 6, G, Transform3D(Basis(), Vector3(0.05, 0.02, z)))
		"die":
			_plank(Vector3(0.36, 0.36, 0.36), Transform3D(), Color("f6f1e4"))
			for s in [[Vector3(0, 0.18, 0), Vector3(0.09, 0.02, 0.09)], [Vector3(0.1, -0.18, 0.1), Vector3(0.08, 0.02, 0.08)], [Vector3(-0.1, -0.18, -0.1), Vector3(0.08, 0.02, 0.08)], [Vector3(0.18, 0.08, 0.08), Vector3(0.02, 0.08, 0.08)], [Vector3(-0.08, 0.08, 0.18), Vector3(0.08, 0.08, 0.02)], [Vector3(0.08, -0.08, 0.18), Vector3(0.08, 0.08, 0.02)]]:
				_plank(s[1], Transform3D(Basis(), s[0]), R)
	_st.generate_normals()
	return _st.commit()


## Turned shapes stand upright; this lays them along the flight, tip first.
static func _z() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)


static func _tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	for p in [a, b, c]:
		_st.set_color(col)
		_st.add_vertex(p)


static func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(a, b, c, col)
	_tri(a, c, d, col)


## Points are [radius, height].
static func _turned(line: Array, n: int, col: Color, at: Transform3D) -> void:
	_st.set_smooth_group(0)
	for i in line.size() - 1:
		for s in n:
			var a := TAU * s / n
			var b := TAU * (s + 1) / n
			var p := func(q: Array, w: float) -> Vector3: return at * Vector3(cos(w) * q[0], q[1], sin(w) * q[0])
			var lo: Array = line[i]
			var hi: Array = line[i + 1]
			if lo[0] > 0.0:
				_tri(p.call(lo, a), p.call(lo, b), p.call(hi, b), col)
			if hi[0] > 0.0:
				_tri(p.call(lo, a), p.call(hi, b), p.call(hi, a), col)


## A block; `thin` narrows its far end.
static func _plank(s: Vector3, at: Transform3D, col: Color, thin := 1.0) -> void:
	_st.set_smooth_group(-1)
	var h := s * 0.5
	var v := []
	for i in 8:
		var f := thin if not i & 4 else 1.0
		v.append(at * Vector3(h.x * (1 if i & 1 else -1) * f, h.y * (1 if i & 2 else -1) * f, h.z * (1 if i & 4 else -1)))
	for q in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]:
		_quad(v[q[3]], v[q[2]], v[q[1]], v[q[0]], col.lightened(0.05) if q[0] == 2 else col)


## A flat piece with this outline (x, z), a rim and a coloured face on both sides.
static func _plate(line: Array, thick: float, rim: Color, face: Color) -> void:
	_st.set_smooth_group(-1)
	var n := line.size()
	var mid := Vector2.ZERO
	for p in line:
		mid += Vector2(p[0], p[1]) / n
	for i in n:
		var a := Vector2(line[i][0], line[i][1])
		var b := Vector2(line[(i + 1) % n][0], line[(i + 1) % n][1])
		var a2 := a.lerp(mid, 0.16)
		var b2 := b.lerp(mid, 0.16)
		for y in [1.0, -1.0]:
			var h: float = thick * 0.5 * y
			var q := [Vector3(a.x, h * 0.6, a.y), Vector3(b.x, h * 0.6, b.y), Vector3(b2.x, h, b2.y), Vector3(a2.x, h, a2.y), Vector3(mid.x, h * 1.5, mid.y)]
			if y < 0:
				_quad(q[3], q[2], q[1], q[0], rim)
				_tri(q[4], q[2], q[3], face)
			else:
				_quad(q[0], q[1], q[2], q[3], rim)
				_tri(q[3], q[2], q[4], face)
		_quad(Vector3(a.x, -thick * 0.3, a.y), Vector3(b.x, -thick * 0.3, b.y), Vector3(b.x, thick * 0.3, b.y), Vector3(a.x, thick * 0.3, a.y), rim)


static func _rock(r: float, rings: int, col: Color) -> void:
	_st.set_smooth_group(-1)
	var f := FastNoiseLite.new()
	f.frequency = 0.9
	var n := rings * 2
	var p := func(i: int, j: int) -> Vector3:
		var v := Vector3(sin(PI * i / rings) * cos(TAU * j / n), cos(PI * i / rings), sin(PI * i / rings) * sin(TAU * j / n))
		return v * r * (1.0 + 0.55 * f.get_noise_3dv(v * 1.3))
	for i in rings:
		for j in n:
			var c := col.lightened(0.12 * f.get_noise_2d(i * 9.0, j * 7.0) + 0.05) if (i + j) % 3 else col.darkened(0.12)
			if i < rings - 1:
				_tri(p.call(i, j), p.call(i + 1, j), p.call(i + 1, (j + 1) % n), c)
			if i > 0:
				_tri(p.call(i, j), p.call(i + 1, (j + 1) % n), p.call(i, (j + 1) % n), c)
