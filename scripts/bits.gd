class_name Bits
extends Node3D
## The solid things of a fight: bolts, jars, boulders and rockets in flight, and helmets, shields, beams and
## splinters that are thrown about. One MultiMesh for each kind, drawn only while something of it is there.
## What is thrown moves in shaders/bits.gdshader and costs nothing after its first moment.
## Whatever flies points along -Z with its tip at the origin; whatever is thrown lies flat.

# how many at once, casts a shadow, rest height
const KINDS := {
	bolt = [200, false, 0.05], lance = [90, true, 0.1], jar = [60, true, 0.2], boulder = [70, true, 0.42], rocket = [70, false, 0.1], dagger = [60, false, 0.05],
	chip = [360, false, 0.04], stone = [260, false, 0.1], beam = [140, true, 0.12], shard = [160, false, 0.04], coin = [140, false, 0.03],
	shield = [40, true, 0.07], door = [40, true, 0.07], helmet = [40, true, 0.14], sword = [40, false, 0.05], cleaver = [40, false, 0.05],
	crossbow = [30, false, 0.08], wheel = [16, true, 0.1], cap = [30, false, 0.1], hat = [16, false, 0.1], tusk = [16, true, 0.1], coat = [10, true, 0.06], die = [16, true, 0.18],
}
const WOOD := Color("9a6638")
const DARK := Color("5d3b22")
const STEEL := Color("c3cbd6")
const GOLD := Color("f2b632")
const BLUE := Color("2f62d8")
const RED := Color("b8301f")

var now := 0.0
var _mat := ShaderMaterial.new()
var _painted: ShaderMaterial       # for the sculpted ones of tools/loose.py
var _rest := {}
static var _baked := {}            # kind -> mesh
var _of := {}                 # kind -> {mm, node, next, until}
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	_mat.shader = preload("res://shaders/bits.gdshader")
	_painted = _mat.duplicate()
	_painted.set_shader_parameter(&"col_tex", load("res://assets/look/loose_col.webp"))
	if _baked.is_empty():
		var root: Node = load("res://assets/look/loose.glb").instantiate()
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_baked[String(m.name)] = m.mesh
		root.free()


func tick(t: float) -> void:
	now = t
	_mat.set_shader_parameter(&"now", t)
	_painted.set_shader_parameter(&"now", t)
	for k in _of:
		_of[k].node.visible = t < _of[k].until


func _slot(kind: String, life: float) -> Array:
	if not _of.has(kind):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = _baked[kind] if _baked.has(kind) else Forge.make(kind)
		_rest[kind] = mm.mesh.get_aabb().size.y * 0.45 if _baked.has(kind) else KINDS[kind][2]
		mm.instance_count = KINDS[kind][0]
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = _painted if _baked.has(kind) else _mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if KINDS[kind][1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
		n.layers = 2
		add_child(n)
		_of[kind] = {mm = mm, node = n, next = 0, until = 0.0}
	var o: Dictionary = _of[kind]
	var i: int = o.next
	o.next = (i + 1) % KINDS[kind][0]
	o.until = maxf(o.until, now + life)
	return [o.mm, i]


## Puts something down that the game moves itself, with `place`. Returns its number.
func put(kind: String, life := 30.0, tint := Color.WHITE) -> int:
	var s := _slot(kind, life)
	s[0].set_instance_transform(s[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -9, 0)))
	s[0].set_instance_color(s[1], tint)
	s[0].set_instance_custom_data(s[1], Color(now, life, 0, 0))
	return s[1]


func place(kind: String, i: int, at: Transform3D) -> void:
	_of[kind].mm.set_instance_transform(i, at)


## Stops and stays for `life` seconds, quivering at first.
func settle(kind: String, i: int, life: float, quiver := 0.25) -> void:
	_of[kind].until = maxf(_of[kind].until, now + life)
	_of[kind].mm.set_instance_custom_data(i, Color(now, life, quiver, 0))


func drop(kind: String, i: int) -> void:
	_of[kind].mm.set_instance_custom_data(i, Color(now, 0, 0, 0))


## Throws something. spin: radians a second. bounce: how much of its speed is left after touching the ground.
func toss(kind: String, at: Vector3, vel: Vector3, size := 1.0, life := 5.0, spin := 9.0, bounce := 0.38, tint := Color.WHITE, delay := 0.0) -> void:
	var s := _slot(kind, life + delay)
	var rest: float = _rest[kind]
	at.y = maxf(at.y, rest * size + 0.02)
	s[0].set_instance_transform(s[1], Transform3D(Basis(vel, Vector3(17.0, spin, rest), Vector3(_dice.randf() * TAU, size, bounce)), at))
	s[0].set_instance_color(s[1], tint)
	s[0].set_instance_custom_data(s[1], Color(now + delay, life, _dice.randf() * TAU, 1))


## Several at once, outwards from a place. `way` leans the throw.
func spray(kind: String, at: Vector3, n: int, wide: float, up: float, size := 1.0, life := 4.0, way := Vector3.ZERO, tint := Color.WHITE, delay := 0.0) -> void:
	for i in n:
		var a := _dice.randf() * TAU
		var v := Vector3(cos(a) * wide, up * _dice.randf_range(0.6, 1.2), sin(a) * wide) * _dice.randf_range(0.5, 1.1) + way
		toss(kind, at + Vector3(cos(a), 0, sin(a)) * 0.15, v, size * _dice.randf_range(0.7, 1.25), life * _dice.randf_range(0.8, 1.2), _dice.randf_range(6, 14), 0.38, tint, delay)
