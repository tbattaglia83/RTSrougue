class_name Coins
extends MultiMeshInstance3D
## Gold that flies about: out of a Loot runner's sack when it is hit, out of chests, and off the Walking
## Stronghold when it falls. Only for the eye. One node a world, made when it is first needed.

const MOST := 500

var _next := 0
var _now := 0.0


static func of(w: Node) -> Coins:
	var c: Coins = w.get_node_or_null(^"Coins")
	if c == null:
		c = Coins.new()
		c.name = "Coins"
		w.add_child(c)
	return c


## `n` coins from here. up, out: metres a second.
static func spill(w: World, at: Vector3, n: int, up := 6.0, out := 2.5, size := 0.16, stay := 1.6) -> void:
	if not w.fx.enabled:
		return
	var c := of(w)
	for i in n:
		var a := Look.dice.randf() * TAU
		var v := Vector3(cos(a), 0, sin(a)) * out * sqrt(Look.dice.randf()) + Vector3(0, up * Look.dice.randf_range(0.6, 1.1), 0)
		c.multimesh.set_instance_transform(c._next, Transform3D(Basis(v, Vector3(size * Look.dice.randf_range(0.85, 1.2), 1.0 + stay * Look.dice.randf_range(0.8, 1.4), Look.dice.randf()), Vector3(c._now, 0, 0)), at))
		c._next = (c._next + 1) % MOST


func _init() -> void:
	var m := CylinderMesh.new()
	m.top_radius = 1.0
	m.bottom_radius = 1.0
	m.height = 0.3
	m.radial_segments = 9
	m.rings = 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = MOST
	for i in MOST:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, Vector3(0, 0.1, 0), Vector3(-99, 0, 0)), Vector3.ZERO))
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/coin.gdshader")
	material_override = mat
	layers = 2
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))


func _process(delta: float) -> void:
	_now += delta
	material_override.set_shader_parameter(&"now", _now)
