class_name Fx
extends Node3D
## Short-lived effects. All of them are pooled and capped, so big fights stay cheap.
## Glows, sparks, smoke and dust are two MultiMeshes whose particles move in the vertex
## shader: they cost something only at the moment they start.

const MAX_GLOW := 640
const MAX_SMOKE := 384
const MAX_LIGHTS := 14
const MANY := 14             # remains lying around: from here on they go faster and don't smoke
const GUNFIRE := Color("ffd08a")   # tracers in this colour get a muzzle flash

var enabled := DisplayServer.get_name() != "headless"
var live: Array = []          # {n, t, life, kind, ...}
var texts: Array = []         # floating text, drawn by the HUD overlay
var _pool := {}
var _ring_mat := ShaderMaterial.new()
var _box := BoxMesh.new()
var _ball := SphereMesh.new()
var _quad := QuadMesh.new()
var _now := 0.0
var _glow: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _next := [0, 0]
var _lit := 0                 # flashes of light burning now
var _glint_t := 0.0
var _beam_mat := ShaderMaterial.new()
var _quad_up := QuadMesh.new()
var _splat_mat := ShaderMaterial.new()
var _corpses := 0


func _init() -> void:
	_ring_mat.shader = preload("res://shaders/ring.gdshader")
	_ball.radial_segments = 10
	_ball.rings = 5
	_quad.orientation = PlaneMesh.FACE_Y
	_beam_mat.shader = preload("res://shaders/beam.gdshader")
	_splat_mat.shader = preload("res://shaders/splat.gdshader")
	if enabled:
		_glow = _swarm(MAX_GLOW, preload("res://shaders/puff.gdshader"))
		_smoke = _swarm(MAX_SMOKE, preload("res://shaders/puff_smoke.gdshader"))


## A flash that lights up the ground and everyone around. Forward+ only.
func flash(at: Vector3, col: Color, reach: float, power: float, life: float) -> void:
	if not enabled or not Models.fancy() or _lit >= MAX_LIGHTS:
		return
	var pool: Array = _pool.get_or_add("light", [])
	var l: OmniLight3D
	if pool.is_empty():
		l = OmniLight3D.new()
		l.light_specular = 0.3
		add_child(l)
	else:
		l = pool.pop_back()
		l.visible = true
	l.position = at + Vector3(0, 0.8, 0)
	l.light_color = col
	l.omni_range = reach
	l.light_energy = power
	_lit += 1
	live.append({n = l, t = 0.0, life = life, kind = "light", power = power})


func _swarm(count: int, shader: Shader) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3(0.01, -9, 0)), Vector3.ZERO))
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 10
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	add_child(m)
	return m


## Starts one particle. stretch > 0 makes a hard spark or chip, 0 a soft puff that slows down.
func puff(smoke: bool, at: Vector3, vel: Vector3, size0: float, size1: float, life: float, col: Color, gravity := 0.0, stretch := 0.0, delay := 0.0) -> void:
	if not enabled:
		return
	var mm := (_smoke if smoke else _glow).multimesh
	var i: int = _next[int(smoke)]
	_next[int(smoke)] = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(size0, size1, gravity), Vector3(life, _now + delay, stretch)), at))
	mm.set_instance_color(i, col)


func _around(spread: float, up: float) -> Vector3:
	var a := randf() * TAU
	return Vector3(cos(a) * spread, up, sin(a) * spread) * randf_range(0.4, 1.0)


## Dust rolling outwards over the ground, mostly in the colour of this stage's ground.
func dust(p: Vector2, r: float, col := Color("c9ac90"), n := 8) -> void:
	var w := get_parent() as World
	if w:
		col = col.lerp(w.stage.ground[2].lightened(0.3), 0.75)
	for i in n:
		var a := TAU * i / n + randf() * 0.6
		var v := Vector3(cos(a), 0.12, sin(a))
		puff(true, Vector3(p.x, 0.25, p.y) + v * r * 0.6, v * r * randf_range(2.0, 4.0), r * 0.25, r * randf_range(0.5, 0.8),
			randf_range(0.8, 1.4), Color(col, 0.6))


## One moment of engine flame under something that flies, with dust when it is near the ground.
func thrust(at: Vector3, r: float) -> void:
	puff(false, at, Vector3(0, -14, 0), 0.95 * r, 0.25 * r, 0.34, Color(1.0, 0.55, 0.2))
	puff(false, at, Vector3(0, -8, 0), 0.5 * r, 0.15 * r, 0.2, Color(0.8, 0.92, 1.0))
	if at.y < 16.0:
		var near := 1.0 - at.y / 16.0
		puff(false, Vector3(at.x, 0.3, at.z), Vector3.ZERO, 1.2 * r, 1.7 * r, 0.25, Color(1.0, 0.6, 0.3, 0.5 * near))
		if randf() < 0.35 + 0.5 * near:
			dust(Vector2(at.x, at.z), r * (1.0 + near), Color("d8bfa4"), 1)


## Faint pillar of light over an unopened chest. Parent it to the chest's ring.
func chest_beam(parent: Node3D, col: Color, tall: float) -> void:
	if not enabled:
		return
	var m := MeshInstance3D.new()
	m.mesh = _quad_up
	m.material_override = _beam_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.set_instance_shader_parameter(&"color", Color(col, 0.8))
	parent.add_child(m)
	m.scale = Vector3(0.55, tall, 0.55)
	m.position.y = tall * 0.5


## Light and sparks shooting out of a chest that has just been opened.
func fountain(chest: Node3D, col: Color, power: float) -> void:
	if not enabled:
		return
	chest_beam(chest, col, 5.0 * power)
	var ray: Node3D = chest.get_child(-1)
	ray.scale.x = 0.1
	var tw := ray.create_tween()
	tw.tween_property(ray, "scale:x", 2.0 + power, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ray, "scale:x", 0.01, 1.3).set_ease(Tween.EASE_IN)
	tw.tween_callback(ray.queue_free)
	var at := chest.position + Vector3(0, 1.1, 0)
	for i in int(16 * power):
		var c := col.lightened(0.35) if i % 3 else Color("ffd84a")
		puff(false, at, _around(2.6, randf_range(7, 10) * sqrt(power)), 0.17, 0.07, randf_range(0.8, 1.3), c, 15.0, 0.8, 0.12 + i * 0.05 / sqrt(power))
	if power > 2.0:
		ring_burst(Vector2(at.x, at.z), 7.0, col, 0.7)


## A dead hive creature doesn't vanish: it drops, rolls onto its back and sinks into the
## ground, on a stain of its own blood. Buildings cave in.
func corpse(e: Entity) -> void:
	if not enabled or not e.seen or _corpses >= 48:
		return
	_corpses += 1
	var m: Node3D = e.model
	m.reparent(self)
	var skins: Array = e.mesh_list
	Models.set_param(skins, &"flash", 0.0)
	for part in ["Spin", "Cargo"]:
		var p := m.find_child(part, true, false)
		if p:
			p.visible = false
	var tw := m.create_tween()
	var wide := e.radius
	if e.is_building or e.type in ["boss", "pod"]:
		tw.tween_property(m, "scale", m.scale * Vector3(1.12, 0.3, 1.12), 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		wide *= 1.5
		for i in 5:
			burst(m.position + _around(e.radius * 0.8, e.height * 0.5), Color("d64a9a"), 1.6, 5)
	else:
		var flat := e.type == "brute"       # too heavy to roll right over
		var roll := (1.45 if flat else PI * 0.94) * (1.0 if randf() < 0.5 else -1.0)
		var rest := e.radius * (0.75 if flat else 1.9) * m.scale.x
		var fall := 0.55 if e.air else 0.34
		if not e.air:
			tw.tween_property(m, "position:y", rest * 1.5, 0.14).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(m, "rotation:z", roll * 0.5, 0.14)
		tw.tween_property(m, "position:y", rest, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(m, "rotation:z", roll, fall)
		tw.parallel().tween_property(m, "rotation:x", randf_range(-0.2, 0.2), fall)
		wide *= 1.7
	tw.parallel().tween_method(func(k: float): Models.set_param(skins, &"tint", Color.WHITE.lerp(Color(0.64, 0.55, 0.6), k)), 0.0, 1.0, 0.4)
	_splat(e.pos, wide)
	tw.tween_interval(1.1 if e.is_building else (randf_range(1.6, 2.6) if _corpses < MANY else 0.5))
	tw.tween_property(m, "position:y", -maxf(1.6, e.height), 1.4).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_corpses -= 1
		m.queue_free())


## What is left of the player's machines: soldiers fall over, gunships crash, vehicles and
## buildings slump, burn for a while and sink into the ground.
func wreck(e: Entity) -> void:
	if not enabled or not e.seen or _corpses >= 48:
		return
	_corpses += 1
	var m: Node3D = e.model
	m.reparent(self)
	var skins: Array = e.mesh_list
	Models.set_param(skins, &"flash", 0.0)
	for part in ["Lit", "Cargo"]:
		var p := m.find_child(part, true, false)
		if p:
			p.visible = false
	var soldier: bool = e.type in ["trooper", "mender"]
	var side := 1.0 if randf() < 0.5 else -1.0
	var tw := m.create_tween()
	if soldier:
		tw.tween_property(m, "rotation:x", 1.5, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(m, "position:y", 0.3, 0.3)
	elif e.is_building:
		tw.tween_property(m, "position:y", -e.height * 0.32, 0.9).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(m, "rotation:z", 0.09 * side, 0.9)
	else:
		tw.tween_property(m, "position:y", 0.0 if e.air else -0.15, 0.6 if e.air else 0.25).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(m, "rotation:z", (0.5 if e.air else 0.14) * side, 0.5)
		if e.air:
			tw.parallel().tween_property(m, "rotation:y", m.rotation.y + 2.4 * side, 0.6)
	tw.parallel().tween_method(func(k: float): Models.set_param(skins, &"tint", Color.WHITE.lerp(Color(0.55, 0.51, 0.49), k)), 0.0, 1.0, 0.35)
	if not soldier:
		_splat(e.pos, e.radius * 1.3, Color("1c1614"))
		if e.air:
			tw.tween_callback(burst.bind(Vector3(e.pos.x, 0.5, e.pos.y), Color("ff9a4a"), 1.6, 8))
		var wide := e.radius * 0.5
		var top := maxf(1.0, e.height * (0.5 if e.is_building else 0.9))
		var smoky := 0.6 if e.is_building else 0.38
		var spread := 1.8 if e.is_building else 1.2      # `e` is gone by the time it smokes
		for i in (16 if e.is_building else (7 if _corpses < MANY else 2)):
			tw.tween_callback(func():
				puff(true, m.position + _around(wide, 0.0) + Vector3(0, top, 0), Vector3(0.3, 1.9, 0.2), 0.45, spread, 1.3, Color(0.27, 0.25, 0.25, smoky))
				puff(false, m.position + _around(wide, 0.0) + Vector3(0, top, 0), Vector3(0, 1.8, 0), 0.6, 0.12, 0.5, Color("ff8a3c")))
			tw.tween_interval(0.2)
	else:
		tw.tween_interval(randf_range(1.6, 2.6))
	tw.tween_property(m, "position:y", -maxf(1.6, e.height), 1.6).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_corpses -= 1
		m.queue_free())


func _splat(p: Vector2, r: float, stain := Color.TRANSPARENT, life := 9.0) -> void:
	var pool: Array = _pool.get_or_add("splat", [])
	var m: MeshInstance3D
	if pool.is_empty():
		m = MeshInstance3D.new()
		m.mesh = _quad
		m.material_override = _splat_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	else:
		m = pool.pop_back()
		m.visible = true
	m.position = Vector3(p.x, 0.03 + 0.03 * randf(), p.y)
	m.rotation.y = randf() * TAU
	m.set_instance_shader_parameter(&"kind", randf() * 9.0)
	live.append({n = m, t = 0.0, life = life, kind = "splat", col = stain if stain.a > 0.0 else Color("3d1030").lerp(Color("541529"), randf()), size = r * 2.6})


func _glints() -> void:
	var w := get_parent() as World
	if w == null:
		return
	for n: ResourceNode in w.nodes:     # flux vents smoke
		if n.kind == "flux" and randf() < 0.5:
			puff(true, Vector3(n.pos.x, 1.0, n.pos.y) + _around(0.2, 0.0), Vector3(randf_range(-0.3, 0.3), 1.6, -0.3), 0.25, 0.75, 1.9, Color(0.5, 0.85, 0.6, 0.3))
	for c in w.chests:
		if is_instance_valid(c) and c.visible and not c.opened and randf() < 0.55:
			puff(false, Vector3(c.pos.x, 0.4, c.pos.y) + _around(1.0, 0.0), Vector3(0, 3.2, 0), 0.24, 0.05, 1.1, DB.CHESTS[c.tier].color)


func make_ring(size: float, col: Color, width: float, fill := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _quad
	m.material_override = _ring_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.scale = Vector3(size, 1, size)
	m.set_instance_shader_parameter(&"color", col)
	m.set_instance_shader_parameter(&"width", width)
	m.set_instance_shader_parameter(&"fill", fill)
	return m


func _mesh(kind: String, mesh: Mesh) -> MeshInstance3D:
	var p: Array = _pool.get_or_add(kind, [])
	if not p.is_empty():
		var n: MeshInstance3D = p.pop_back()
		n.visible = true
		return n
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material_override = mat
	add_child(m)
	return m


func tracer(a: Vector3, b: Vector3, col: Color, thick := 0.07) -> void:
	if not enabled or live.size() > 260 or a.distance_to(b) < 0.1:
		return
	var m := _mesh("tracer", _box)
	m.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	m.scale = Vector3(thick, thick, a.distance_to(b))
	m.material_override.albedo_color = col
	if col == GUNFIRE:
		var big := 5.0 * thick + 0.12
		puff(false, a, Vector3.ZERO, big, big * 1.9, 0.09, Color("ffc070"))
		puff(false, b, _around(3.0, 3.0), 0.09, 0.03, 0.25, Color("ffe0a0"), 12.0, 1.5)
	live.append({n = m, t = 0.0, life = 0.09, kind = "tracer", col = col})


## How each kind of shot looks: how long and thick it is, and whether it glows or is a solid blob.
const SHOTS := {
	cluster = {long = 3.4, thick = 0.62, glow = true}, mortar = {long = 1.5, thick = 1.0, glow = true}, rocket = {long = 3.6, thick = 0.75, glow = true},
	missile = {long = 3.6, thick = 0.75, glow = true}, dagger = {long = 4.5, thick = 0.5, glow = true}, acid = {long = 1.7, thick = 1.15, glow = false},
}


func shot(look: String) -> MeshInstance3D:
	var glow: bool = SHOTS[look].glow
	var m := _mesh("shot" if glow else "blob", _ball)
	if not glow:
		m.material_override.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.set_meta(&"pool", "shot" if glow else "blob")
	return m


func aim_shot(m: MeshInstance3D, look: String, at: Vector3, way: Vector3, col: Color, size: float) -> void:
	var s: Dictionary = SHOTS[look]
	m.look_at_from_position(at, at + way, Vector3.UP if absf(way.normalized().y) < 0.99 else Vector3.RIGHT)
	m.scale = Vector3(size * s.thick, size * s.thick, size * s.long)
	m.material_override.albedo_color = col.lightened(0.25)


func drop_shot(m: Variant) -> void:
	if m:
		m.visible = false
		_pool[m.get_meta(&"pool")].append(m)


## What a shot leaves in the air behind it, one step's worth.
func trail(look: String, at: Vector3, col: Color, size: float) -> void:
	match look:
		"acid":
			puff(false, at, Vector3.ZERO, size * 2.4, size * 1.2, 0.12, Color(col, 0.3))
			if randf() < 0.5:
				puff(true, at, _around(0.8, 0.0), size * 0.5, size * 0.2, 0.45, Color(col.darkened(0.15), 0.9), 14.0)
		"mortar", "rocket", "missile":
			puff(false, at, Vector3.ZERO, size * 1.7, size * 0.5, 0.2, Color(col, 0.8))
			puff(true, at, _around(0.4, 0.4), size * 0.6, size * 1.7, 0.6, Color(0.62, 0.58, 0.56, 0.3))
		_:
			puff(false, at, Vector3.ZERO, size * 1.8, size * 0.4, 0.16, Color(col, 0.7))


## A shot lands. Acid splashes and leaves a puddle; what explodes throws up dust and scorches the ground.
func impact(look: String, at: Vector3, splash: float, col: Color) -> void:
	if not enabled:
		return            # and no dice rolled: tests with a seed count on that
	var ground := Vector2(at.x, at.z)
	if look == "acid":
		burst(at, col, 0.55 + splash * 0.5, 2)
		for i in 5:
			puff(true, at, _around(3.2, randf_range(2.0, 4.5)), 0.2, 0.1, 0.55, Color(col.darkened(0.12), 0.95), 13.0)
		if live.size() < 180:
			_splat(ground, 0.45 + splash * 0.4, Color("7fae2a"), 3.0)
	elif splash > 0.0:
		burst(at, col, 0.8 + splash * 0.7, 7)
		dust(ground, 0.5 + splash * 0.45, Color("c9ac90"), 5)
		if live.size() < 180:
			ring_burst(ground, splash * 1.1, Color(1.0, 0.82, 0.6), 0.22)
			_splat(ground, splash * 0.6, Color("241b17"), 4.0)
	else:
		burst(at, col, 0.6, 3)


## Teeth and tusks: three quick streaks where they bite.
func slash(at: Vector3, col: Color, size: float) -> void:
	if not enabled:
		return
	for i in 3:
		puff(false, at, _around(5.0, 3.0), 0.1 + size * 0.09, 0.03, 0.16, col, 0.0, 2.2)


func burst(at: Vector3, col: Color, size := 1.0, sparks := 8) -> void:
	if not enabled:
		return
	puff(false, at, Vector3.ZERO, size * 0.8, size * 1.75, 0.28, Color(col, 0.85))
	puff(false, at, Vector3.ZERO, size * 0.6, size * 1.1, 0.2, Color(1, 0.95, 0.85))
	for i in sparks:
		puff(false, at, _around(4.5, randf_range(2, 7)) * sqrt(size), 0.13, 0.05, randf_range(0.4, 0.8), col.lightened(0.2), 14.0, 1.6)
	if size >= 0.9:
		flash(at, col.lerp(Color("ffb060"), 0.4), 3.0 + size * 2.4, 0.5 + size * 0.6, 0.16 + size * 0.06)
	if size < 1.4:
		return
	var grey := col.lerp(Color("4a4244"), 0.72)
	for i in 2 + int(size * 1.5):
		puff(true, at + _around(size * 0.35, 0.0), _around(size * 1.6, size * 1.3), size * 0.3, size * randf_range(0.7, 1.05),
			randf_range(0.7, 1.3), Color(grey, 0.8 if size > 2.8 else 0.45))
	if size < 2.8:
		return
	# something big: chunks fly off and it keeps blowing up for a moment
	for i in 10:
		puff(true, at, _around(7.0, randf_range(5, 10)), 0.22, 0.16, 1.1, grey.darkened(0.25), 15.0, 0.5)
	for i in 4:
		var q := at + _around(size * 0.7, randf_range(-0.3, 0.5))
		puff(false, q, Vector3.ZERO, size * 0.4, size * 1.3, 0.36, Color("ffb35a"), 0.0, 0.0, 0.08 + 0.1 * i)
		puff(true, q, Vector3(0, 4, 0), size * 0.3, size * 0.8, 1.3, Color(grey, 0.8), 0.0, 0.0, 0.12 + 0.1 * i)


func ring_burst(p: Vector2, r: float, col: Color, life := 0.45) -> void:
	if not enabled or live.size() > 260:
		return
	var pool: Array = _pool.get_or_add("ring", [])
	var m: MeshInstance3D
	if pool.is_empty():
		m = make_ring(1, col, 0.15)
		add_child(m)
	else:
		m = pool.pop_back()
		m.visible = true
	m.position = Vector3(p.x, 0.12, p.y)
	live.append({n = m, t = 0.0, life = life, kind = "ring", col = col, size = r * 2.0})


## Warning circle that fills until an attack lands.
func telegraph(p: Vector2, r: float, life: float, col := Color("ff3b4e")) -> void:
	if not enabled:
		return
	var m := make_ring(r * 2.0, col, 0.06, 0.1)
	m.position = Vector3(p.x, 0.1, p.y)
	add_child(m)
	live.append({n = m, t = 0.0, life = life, kind = "tele", col = col})


## A flag on a pole with its circle. The caller frees it. Null without a screen.
func flag(at: Vector2, r: float, col: Color) -> Node3D:
	if not enabled:
		return null
	var root := make_ring(r * 2.0, Color(col, 0.3), 0.006, 0.05)     # faint: several of them often overlap
	add_child(root)
	root.position = Vector3(at.x, 0.09, at.y)
	for x in [[Vector3(0, 1.9, 0), Vector3(0.09, 3.8, 0.09), Color("c2c9d4")], [Vector3(0.7, 3.2, 0), Vector3(1.4, 0.8, 0.06), col]]:
		var m := MeshInstance3D.new()
		m.mesh = _box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = x[2]
		mat.emission_enabled = true
		mat.emission = x[2] * 0.5
		m.material_override = mat
		m.top_level = true
		root.add_child(m)
		m.global_transform = Transform3D(Basis.from_scale(x[1]), Vector3(at.x, 0, at.y) + x[0])
	return root


func beam(p: Vector2, col: Color) -> void:
	if not enabled:
		return
	tracer(Vector3(p.x, 0, p.y), Vector3(p.x + 4, 34, p.y - 8), col, 0.7)
	if not live.is_empty():
		live[-1].life = 0.3
	burst(Vector3(p.x, 0.5, p.y), col, 3.0, 16)
	ring_burst(p, 3.0, col)


func text(at: Vector3, s: String, col: Color) -> void:
	if enabled and texts.size() < 60:
		texts.append({p = at, s = s, col = col, t = 0.0})


func _process(delta: float) -> void:
	if enabled:
		_now += delta
		_glow.material_override.set_shader_parameter(&"now", _now)
		_smoke.material_override.set_shader_parameter(&"now", _now)
		_glint_t -= delta
		if _glint_t <= 0:
			_glint_t = 0.3
			_glints()
	for i in range(live.size() - 1, -1, -1):
		var e: Dictionary = live[i]
		e.t += delta
		var k: float = e.t / e.life
		if k >= 1.0:
			live.remove_at(i)
			if e.kind == "light":
				_lit -= 1
			if e.kind == "tele":
				e.n.queue_free()
			else:
				e.n.visible = false
				_pool.get_or_add(e.kind, []).append(e.n)
			continue
		match e.kind:
			"tracer":
				e.n.material_override.albedo_color = Color(e.col, 1.0 - k)
			"light":
				e.n.light_energy = e.power * (1.0 - k) * (1.0 - k)
			"ring":
				var s: float = e.size * (0.25 + 0.75 * sqrt(k))
				e.n.scale = Vector3(s, 1, s)
				e.n.set_instance_shader_parameter(&"color", Color(e.col, 1.0 - k))
			"splat":
				var s: float = e.size * minf(1.0, 0.4 + e.t * 2.5)
				if e.t < 0.5:
					e.n.scale = Vector3(s, 1, s)
				if e.t < 0.5 or k > 0.6:
					e.n.set_instance_shader_parameter(&"color", Color(e.col, 0.75 * minf(1.0, (1.0 - k) * 2.5)))
			"tele":
				e.n.set_instance_shader_parameter(&"fill", 0.12 + 0.4 * k)
	for i in range(texts.size() - 1, -1, -1):
		texts[i].t += delta
		if texts[i].t > 1.1:
			texts.remove_at(i)
