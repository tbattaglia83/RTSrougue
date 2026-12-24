class_name Fx
extends Node3D
## Short-lived effects. All of them are pooled and capped, so big fights stay cheap.

var enabled := DisplayServer.get_name() != "headless"
var live: Array = []          # {n, t, life, kind, ...}
var texts: Array = []         # floating text, drawn by the HUD overlay
var _pool := {}
var _ring_mat := ShaderMaterial.new()
var _box := BoxMesh.new()
var _ball := SphereMesh.new()
var _quad := QuadMesh.new()
var _spark := BoxMesh.new()


func _init() -> void:
	_ring_mat.shader = preload("res://shaders/ring.gdshader")
	_ball.radial_segments = 10
	_ball.rings = 5
	_quad.orientation = PlaneMesh.FACE_Y
	_spark.size = Vector3.ONE * 0.16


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
	live.append({n = m, t = 0.0, life = 0.09, kind = "tracer", col = col})


func burst(at: Vector3, col: Color, size := 1.0, sparks := 8) -> void:
	if not enabled or live.size() > 260:
		return
	var m := _mesh("ball", _ball)
	m.position = at
	m.scale = Vector3.ONE * size * 0.3
	live.append({n = m, t = 0.0, life = 0.26, kind = "ball", col = col, size = size})
	if sparks <= 0:
		return
	var pool: Array = _pool.get_or_add("sparks", [])
	var p: CPUParticles3D
	if pool.is_empty():
		p = CPUParticles3D.new()
		p.mesh = _spark
		p.one_shot = true
		p.explosiveness = 1.0
		p.direction = Vector3.UP
		p.spread = 80.0
		p.gravity = Vector3(0, -14, 0)
		p.lifetime = 0.6
		p.scale_amount_min = 0.5
		var c := Curve.new()
		c.add_point(Vector2(0, 1))
		c.add_point(Vector2(1, 0))
		p.scale_amount_curve = c
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		p.material_override = mat
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
	else:
		p = pool.pop_back()
	p.position = at
	p.amount = sparks
	p.initial_velocity_min = 2.5 * sqrt(size)
	p.initial_velocity_max = 6.5 * sqrt(size)
	p.scale_amount_max = 1.0 + size * 0.4
	p.material_override.albedo_color = col
	p.restart()
	p.emitting = true
	live.append({n = p, t = 0.0, life = 0.7, kind = "sparks"})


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


func beam(p: Vector2, col: Color) -> void:
	if not enabled:
		return
	tracer(Vector3(p.x, 0, p.y), Vector3(p.x + 4, 34, p.y - 8), col, 0.7)
	live[-1].life = 0.3
	burst(Vector3(p.x, 0.5, p.y), col, 3.0, 16)
	ring_burst(p, 3.0, col)


func text(at: Vector3, s: String, col: Color) -> void:
	if enabled and texts.size() < 60:
		texts.append({p = at, s = s, col = col, t = 0.0})


func _process(delta: float) -> void:
	for i in range(live.size() - 1, -1, -1):
		var e: Dictionary = live[i]
		e.t += delta
		var k: float = e.t / e.life
		if k >= 1.0:
			live.remove_at(i)
			if e.kind == "tele":
				e.n.queue_free()
			else:
				if e.kind != "sparks":
					e.n.visible = false
				_pool.get_or_add(e.kind, []).append(e.n)
			continue
		match e.kind:
			"tracer":
				e.n.material_override.albedo_color = Color(e.col, 1.0 - k)
			"ball":
				e.n.scale = Vector3.ONE * e.size * (0.4 + 0.9 * sqrt(k))
				e.n.material_override.albedo_color = Color(e.col, (1.0 - k) * 0.9)
			"ring":
				var s: float = e.size * (0.25 + 0.75 * sqrt(k))
				e.n.scale = Vector3(s, 1, s)
				e.n.set_instance_shader_parameter(&"color", Color(e.col, 1.0 - k))
			"tele":
				e.n.set_instance_shader_parameter(&"fill", 0.12 + 0.4 * k)
	for i in range(texts.size() - 1, -1, -1):
		texts[i].t += delta
		if texts[i].t > 1.1:
			texts.remove_at(i)
