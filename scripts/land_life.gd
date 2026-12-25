class_name LandLife
extends Node3D
## What moves in the land: grass that lies down under feet, smoke from the ruins, crows that take
## off, butterflies, leaves or snow in the air, turning sails. Every copy makes its own; nothing
## here touches the rules or is sent to anyone.

## speed, sway, size, two colours, how many, extras
const DRIFTS := {
	leaves = {speed = Vector3(1.5, -0.55, 0.7), sway = 1.3, size = 0.17, col_a = Color("d98a2b"), col_b = Color("8fa03a"), n = 90, flat_ = 1.0},
	snow = {speed = Vector3(1.1, -1.7, 0.5), sway = 0.7, size = 0.085, col_a = Color(1, 1, 1, 0.95), col_b = Color(0.85, 0.93, 1, 0.7), n = 750},
	wisps = {speed = Vector3(0.25, 0.05, 0.15), sway = 2.2, size = 0.42, col_a = Color("8affc0"), col_b = Color("d8ff8a"), n = 46, bright = 2.2, pulse = 0.85, low = 3.0},
	rain = {speed = Vector3(7.0, -26.0, 3.0), sway = 0.05, size = 0.055, col_a = Color(0.75, 0.83, 1, 0.55), col_b = Color(0.6, 0.7, 0.9, 0.35), n = 900, streak = 12.0},
	embers = {speed = Vector3(1.0, 1.5, -0.4), sway = 1.1, size = 0.1, col_a = Color("ff7a28"), col_b = Color("ffc860"), n = 260, bright = 3.0, pulse = 0.5},
	ash = {speed = Vector3(0.9, -0.5, 0.5), sway = 1.2, size = 0.1, col_a = Color("d8c8b0"), col_b = Color("ff8a4a"), n = 170, bright = 1.2},
}

var l: LandLook
var w: World
var _hot := {}                 # cells of the press map that are not 0
var _press_t := 0.0
var _job := 0
var _smoke_t := 0.0
var _drift: ShaderMaterial
var _fires: Array = []         # {p, big}
const LIGHTS := 9

var _lights: Array = []
var _lamps: Array = []         # {p, c, reach, power}
var _share_t := 0.0
var _perches: Array = []
var _found := PackedByteArray()    # squares of 8 by 8 where somebody has been
var _strip := 0
var _news := false
var _flocks: Array = []        # {mm, birds: [{p, v, a}], t}
var _flock_t := 6.0
var _t := 0.0
var _tree_at := {}              # cell -> tree one can chop
var _chopped := {}             # tree -> seconds since an axe was last at it
var _thin := {}                # cells of the veil map that are not 0


func setup(look: LandLook) -> void:
	l = look
	w = look.w
	_found.resize(256)
	for t in l.land.things:
		if t.m.begins_with("ruin"):
			_fires.append({p = Vector3(t.p.x, 1.2, t.p.y), big = 1.0})
			_perches.append(Vector3(t.p.x, 2.6, t.p.y))
		elif t.m in ["haystack", "scarecrow", "menhir_a", "trilithon", "windmill"]:
			_perches.append(Vector3(t.p.x, 2.2, t.p.y))
		elif t.m == "fire_bowl":
			_lamp(Vector3(t.p.x, 2.0, t.p.y), Color("ff9040"), 8.0, 3.0)
		elif t.m == "caps_giant":
			_lamp(Vector3(t.p.x, 1.4, t.p.y), Color("70ffc0"), 7.0, 3.2)
		elif t.m == "lantern_post":
			_lamp(Vector3(t.p.x + 0.6, 2.2, t.p.y), Color("ffcf70"), 10.0, 7.5)
		elif t.m == "old_tree":
			_lamp(Vector3(t.p.x, 3.0, t.p.y), Color("b8ff8a"), 11.0, 4.5)
		elif t.m in ["tower_sunken", "ice_hut"]:
			_lamp(Vector3(t.p.x, 1.6, t.p.y + 2.2), Color("ffe08a"), 6.0, 1.8)
		elif t.m == "fire_cone":
			_fires.append({p = Vector3(t.p.x, 3.4, t.p.y), big = 1.6})
	if Models.fancy():
		for f in _fires.slice(0, 5):
			_lamp(f.p, Color("ff8a3c"), 7.0, 2.6)
		for b in l.land.bridges.slice(0, 3):
			for s in [-1, 1]:
				_lamp(Vector3(b.p.x, 1.9, b.p.y) + Vector3(5.4 * s, 0, 2.9).rotated(Vector3.UP, -b.a), Color("ffc060"), 4.5, 1.6)
	for n in w.nodes:
		if n.kind == "wood":
			_tree_at[Vector2i(n.pos.floor())] = n
	_make_drift()
	_make_butterflies()
	_make_halos()


func _lamp(p: Vector3, c: Color, reach: float, power: float) -> void:
	if Models.fancy():
		_lamps.append({p = p, c = c, reach = reach, power = power})


## A soft glow round every lamp of a dark land.
func _make_halos() -> void:
	if l.look.power > 2.0 or _lamps.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/land_halo.gdshader")
	mat.render_priority = 6      # above the mist
	var n := _swarm(_lamps.size(), QuadMesh.new(), mat, func(i): return Transform3D(Basis(), _lamps[i].p))
	for i in _lamps.size():
		var c: Color = _lamps[i].c * 0.75
		n.multimesh.set_instance_custom_data(i, Color(c.r, c.g, c.b, 0.42))
	add_child(n)
	_halos = n


var _halos: MultiMeshInstance3D
var _flash_t := 4.0
var _flash := 0.0


## Lightning: two quick flashes of cold light over the whole land.
func _storm(delta: float) -> void:
	_flash_t -= delta
	if _flash_t <= 0.0:
		_flash_t = randf_range(0.12, 0.22) if _flash_t > -1.0 and randf() < 0.45 else randf_range(5.0, 12.0)
		_flash = 1.0
	if _bolt == null:
		_bolt = DirectionalLight3D.new()
		_bolt.light_color = Color("c8d8ff")
		_bolt.light_specular = 0.3
		_bolt.rotation_degrees = Vector3(-50, 130, 0)
		add_child(_bolt)
	_flash = maxf(0.0, _flash - delta * 4.5)
	_bolt.light_energy = _flash * _flash * 1.6
	_bolt.visible = _flash > 0.01


var _bolt: DirectionalLight3D


## The lamps nearest to the camera get a real light; the others only glow.
func _share_lights(focus: Vector2) -> void:
	for a in _lamps:
		a.d = Vector2(a.p.x, a.p.z).distance_squared_to(focus) if w.explored(Vector2(a.p.x, a.p.z)) else INF
	_lamps.sort_custom(func(a, b): return a.d < b.d)
	for i in LIGHTS:
		if i >= _lights.size():
			_new_light()
		var o: OmniLight3D = _lights[i]
		o.visible = i < _lamps.size() and _lamps[i].d < 45.0 * 45.0
		if o.visible:
			o.position = _lamps[i].p
			o.light_color = _lamps[i].c
			o.omni_range = _lamps[i].reach
			o.set_meta(&"power", _lamps[i].power)


func _new_light() -> void:
	var o := OmniLight3D.new()
	o.light_specular = 0.2
	o.set_meta(&"power", 1.0)
	add_child(o)
	_lights.append(o)


func _make_drift() -> void:
	var d: Dictionary = DRIFTS.get(l.look.drift, {})
	if d.is_empty():
		return
	_drift = ShaderMaterial.new()
	_drift.shader = preload("res://shaders/land_drift.gdshader")
	for k in d:
		if k not in ["n", "low"]:
			_drift.set_shader_parameter(k, d[k])
	if d.has("low"):
		_drift.set_shader_parameter(&"box", Vector3(60, d.low, 44))
	_drift.render_priority = 5
	add_child(_swarm(d.n, QuadMesh.new(), _drift, func(_i): return Transform3D()))


func _swarm(n: int, mesh: Mesh, mat: Material, where: Callable) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, where.call(i))
		mm.set_instance_custom_data(i, Color(randf(), randf(), randf(), randf()))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-500, -50, -500), Vector3(1000, 100, 1000))
	return m


## A body and two wings, looking along -Z.
static func _winged(body: Color, wing: Color, tip: Color, span: float, long: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Array, b: Array, c: Array) -> void:
		for q in [a, b, c]:
			st.set_color(q[1])
			st.set_uv(Vector2(q[2], 0))
			st.set_normal(Vector3.UP)
			st.add_vertex(q[0])
	var t := long * 0.16
	for s in [-1.0, 1.0]:
		tri.call([Vector3(0, 0, -long * 0.6), body, 0.0], [Vector3(s * t, 0, 0), body, 0.0], [Vector3(0, t, 0), body, 0.0])
		tri.call([Vector3(0, t, 0), body, 0.0], [Vector3(s * t, 0, 0), body, 0.0], [Vector3(s * t * 0.9, 0, long * 0.55), body, 0.0])
		tri.call([Vector3(s * t * 0.5, t * 0.5, -long * 0.25), wing, 0.0], [Vector3(s * span, 0, -long * 0.05), tip, 1.0], [Vector3(s * t * 0.5, t * 0.5, long * 0.25), wing, 0.0])
		tri.call([Vector3(s * span * 0.5, 0, long * 0.05), wing, 0.5], [Vector3(s * span, 0, -long * 0.05), tip, 1.0], [Vector3(s * span * 0.6, 0, long * 0.42), tip, 0.6])
	return st.commit()


func _make_butterflies() -> void:
	if not l.look.get("butterflies", l.look.name == "Harrowfield"):
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/land_wing.gdshader")
	mat.set_shader_parameter(&"beat", 19.0)
	mat.set_shader_parameter(&"flutter", 1.0)
	mat.set_meta(&"fog", true)
	for c in [[Color("f7d23e"), Color("ff9a2e")], [Color("f4f0ff"), Color("9ab8ff")]]:
		add_child(_swarm(70, _winged(Color("2a2018"), c[0], c[1], 0.17, 0.24), mat, func(_i):
			for k in 20:
				var p := Vector2(randf_range(8, 120), randf_range(8, 120))
				if l.land.at(p) == Land.OPEN:
					return Transform3D(Basis(Vector3.UP, randf() * TAU), Vector3(p.x, 0, p.y))
			return Transform3D(Basis(), Vector3(0, -50, 0))))
	_fog_users.append(mat)


var _fog_users: Array = []


func _process(delta: float) -> void:
	_t += delta
	var cam := get_viewport().get_camera_3d()
	var focus := Vector2.ZERO
	if cam:
		var dir := -cam.global_basis.z
		var at := cam.global_position + dir * (cam.global_position.y / maxf(0.1, -dir.y))
		focus = Vector2(at.x, at.z)
	if _drift:
		var box: Vector3 = Vector3(60, DRIFTS[l.look.drift].get("low", 12.0), 44)
		_drift.set_shader_parameter(&"middle", Vector3(focus.x, box.y * 0.5, focus.y + 3.0))
		_drift.set_shader_parameter(&"fog_tex", w.fog_texture())
	for m in _fog_users:
		m.set_shader_parameter(&"fog_tex", w.fog_texture())
	_fog_users.clear()
	if l._tex.has("mill"):
		l._tex.mill.get_meta(&"sails").rotate_object_local(Vector3.BACK, delta * (0.35 + 0.15 * sin(_t * 0.4)))
	for i in _lights.size():
		var o: OmniLight3D = _lights[i]
		o.light_energy = o.get_meta(&"power") * (1.0 + 0.18 * sin(_t * 9.0 + i * 2.0) + 0.1 * sin(_t * 23.0 + i))
	_share_t -= delta
	if _share_t <= 0.0 and not _lamps.is_empty():
		_share_t = 0.4
		_share_lights(focus)
	_press_t -= delta
	if _press_t <= 0.0:
		_press_t = 0.04        # one job at a time, so that no single frame gets all of them
		_job = (_job + 1) % 4
		match _job:
			0: _press()
			1: _thin_out()
			2: _find_axes()
			3: _uncover()
	if l.look.get("storm", false):
		_storm(delta)
	_smoke_t -= delta
	if _smoke_t <= 0.0:
		_smoke_t = 0.22
		_smoke(focus)
	_birds(delta, focus)
	_axes(delta)


## What lies wholly under the cloud over unknown land is not drawn. A quarter of the map is looked at
## each time; what has been found stays.
func _uncover() -> void:
	if l.under_cloud.is_empty():
		return
	_strip = (_strip + 1) % 4
	for y in range(_strip * 4, _strip * 4 + 4):
		for x in 16:
			var i := y * 16 + x
			if _found[i]:
				continue
			for k in 16:
				if w.explored(Vector2(x * 8 + 1 + (k % 4) * 2, y * 8 + 1 + (k / 4) * 2)):
					_found[i] = 1
					_news = true
					break
	if _strip != 3 or not _news:
		return
	_news = false
	for u in l.under_cloud.duplicate():
		var a := Vector2i((u[1].position / 8.0).floor()).clampi(0, 15)
		var b := Vector2i((u[1].end / 8.0).floor()).clampi(0, 15)
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				if _found[y * 16 + x]:
					u[0].visible = true
		if u[0].visible:
			l.under_cloud.erase(u)


## Grass lies down where something stands and gets up again slowly: armies leave a trail.
func _press() -> void:
	for i in _hot.keys():
		var v: int = l.press[i] - 9
		if v <= 0:
			_hot.erase(i)
		l.press[i] = maxi(v, 0)
	for e in w.ents:
		if e.air or not e.seen:
			continue
		var r: float = e.radius + (0.9 if e.is_building else 0.25)
		var x0 := maxi(0, int(e.pos.x - r))
		var x1 := mini(World.SIZE - 1, int(e.pos.x + r))
		for y in range(maxi(0, int(e.pos.y - r)), mini(World.SIZE - 1, int(e.pos.y + r)) + 1):
			for x in range(x0, x1 + 1):
				var i := y * World.SIZE + x
				l.press[i] = 255
				_hot[i] = true
	l._tex.press.update(Image.create_from_data(World.SIZE, World.SIZE, false, Image.FORMAT_R8, l.press))


## Trees with somebody behind them, seen from the camera, lose most of their leaves for a while.
func _thin_out() -> void:
	var want := {}
	for list: Array in [w.ents, w.chests]:
		for e in list:
			if not (e.seen if e is Entity else e.visible) or (e is Entity and (e.air or e.inside)):
				continue
			var x := int(e.pos.x)
			var y := int(e.pos.y)
			for dy in range(0, 5):
				for dx in range(-2, 3):
					var i := (y + dy) * World.SIZE + x + dx
					if i >= 0 and i < l.trees_at.size() and l.trees_at[i] == 1:
						want[i] = true
	for i in want:
		_thin[i] = mini(255, _thin.get(i, 0) + 64)
	for i in _thin.keys():
		if not want.has(i):
			_thin[i] -= 32
		l.veil[i] = clampi(_thin[i], 0, 255)
		if _thin[i] <= 0:
			_thin.erase(i)
	if not _thin.is_empty() or _veil_on:
		l._tex.veil.update(Image.create_from_data(World.SIZE, World.SIZE, false, Image.FORMAT_R8, l.veil))
	_veil_on = not _thin.is_empty()


var _veil_on := false


## Trees shudder at every blow, and chips fly.
func _axes(delta: float) -> void:
	for n in _chopped.keys():
		if not is_instance_valid(n) or _chopped[n] > 0.3 or n.amount <= 0:
			if is_instance_valid(n) and n.amount > 0:
				n.shake(0.0)
			_chopped.erase(n)
			continue
		_chopped[n] += delta
		var beat := fposmod(_t * 1.9 + n.pos.x * 0.37, 1.0)
		n.shake(exp(-7.0 * beat))
		if beat < delta * 1.9:
			for i in 3:
				w.fx.puff(false, n.position + Vector3(randf_range(-0.3, 0.3), 0.7, 0.35), Vector3(randf_range(-2, 2), randf_range(1.5, 3.0), randf_range(0, 2)), 0.08, 0.03, 0.5, Color("e0b070"), 12.0)


func _find_axes() -> void:
	for e in w.ents:
		if e.is_building or not e.seen or not e.is_worker() or e.moving or not (e.working if w.puppet else e.mine_t > 0.0 and e.order_kind() == "gather"):
			continue
		for d in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var n: Variant = _tree_at.get(Vector2i((e.pos + d).floor()))
			if is_instance_valid(n) and n.amount > 0:
				_chopped[n] = 0.0
				break


func _smoke(focus: Vector2) -> void:
	for f in _fires:
		var p := Vector2(f.p.x, f.p.z)
		if p.distance_to(focus) > 42.0 or not w.explored(p):
			continue
		w.fx.puff(true, f.p + Vector3(randf_range(-0.5, 0.9), 0, randf_range(-0.5, 0.5)), Vector3(1.3, 3.4, 0.5), 0.35, 1.7, 4.2, Color(0.24, 0.22, 0.23, 0.34))
		if randf() < 0.5:
			w.fx.puff(false, f.p + Vector3(randf_range(-1, 1), -0.6, randf_range(-0.6, 0.6)), Vector3(0.6, 3.0, 0.2), 0.09, 0.03, 1.4, Color("ffa040"))


## Crows sit on ruins and tree tops out of sight; a flock takes off when somebody comes near.
func _birds(delta: float, focus: Vector2) -> void:
	_flock_t -= delta
	if _flock_t <= 0.0:
		_flock_t = randf_range(3.0, 5.0)
		if _flocks.size() < 3:
			var from := Vector3.INF
			for p in _perches:
				var q := Vector2(p.x, p.z)
				if q.distance_to(focus) < 26.0 and w.near(q, 7.0, DB.PLAYER).size() > 0:
					from = p
			if from == Vector3.INF and randf() < 0.3:      # from a wood nearby
				var q := focus + Vector2.from_angle(randf() * TAU) * randf_range(8, 20)
				if l.land.at(q.clamp(Vector2.ONE, Vector2(127, 127))) == Land.WOOD and w.explored(q):
					from = Vector3(q.x, 4.0, q.y)
			if from != Vector3.INF:
				_take_off(from)
	for f in _flocks.duplicate():
		f.t += delta
		if f.t > 12.0:
			f.n.queue_free()
			_flocks.erase(f)
			continue
		for i in f.birds.size():
			var b: Dictionary = f.birds[i]
			if f.t < b.wait:
				continue
			b.v = b.v.lerp(f.dir * 6.5 + Vector3(sin(f.t * 1.4 + b.r) * 2.0, 1.9 if b.p.y < 13.0 else 0.0, cos(f.t * 1.1 + b.r * 2.0) * 2.0), delta * 1.2)
			b.p += b.v * delta
			f.n.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(b.v.normalized(), Vector3.UP).scaled(Vector3.ONE * b.s), b.p))


func _take_off(from: Vector3) -> void:
	var a := randf() * TAU
	var birds := []
	for i in randi_range(6, 11):
		birds.append({p = from + Vector3(randf_range(-1.5, 1.5), randf_range(-0.6, 0.4), randf_range(-1.5, 1.5)), v = Vector3(randf_range(-1, 1), 3.0, randf_range(-1, 1)), r = randf() * TAU, s = randf_range(0.85, 1.2), wait = randf() * 0.7})
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/land_wing.gdshader")
	var c: Array = l.look.get("birds", [Color("26262c"), Color("30303a"), Color("15151a")])
	var n := _swarm(birds.size(), _winged(c[0], c[1], c[2], 0.62, 0.62), mat, func(i): return Transform3D(Basis(), birds[i].p))
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(n)
	_flocks.append({n = n, birds = birds, t = 0.0, dir = Vector3(cos(a), 0, sin(a))})
