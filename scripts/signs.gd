class_name Signs
extends MeshInstance3D
## What the orcs paint on the ground. As a node: the reach of a Hex totem, with green smoke along it.

const SMOKE := Color(0.36, 0.66, 0.2, 0.46)
const LIGHT := Color("9cff4a")

static var _danger: ShaderMaterial

var reach := 11.0
var _t := 0.0


## For the warning of a heavy blow, in place of the plain ring.
static func danger() -> ShaderMaterial:
	if _danger == null:
		_danger = ShaderMaterial.new()
		_danger.shader = preload("res://shaders/danger.gdshader")
	return _danger


func _init(r: float) -> void:
	reach = r
	var q := PlaneMesh.new()
	q.size = Vector2.ONE * r * 2.0
	mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hexsign.gdshader")
	m.set_shader_parameter(&"radius", r)
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position.y = 0.05


func _process(delta: float) -> void:
	_t -= delta
	var b := get_parent() as Building
	if _t > 0.0 or b == null or not b.is_visible_in_tree() or b.w == null:
		return
	_t = 0.11
	var d := Look.dice
	var v := Vector2.from_angle(d.randf() * TAU)
	var p := b.pos + v * (reach - 0.75)
	b.w.fx.puff(true, Vector3(p.x, 0.15, p.y), Vector3(-v.y * 0.9, 0.55, v.x * 0.9), 0.35, 1.25, 2.6, SMOKE)
	if d.randf() < 0.4:
		b.w.fx.puff(false, Vector3(p.x, 0.2, p.y), Vector3(0, 1.3, 0), 0.13, 0.03, 1.5, LIGHT)
	if b.look:
		b.w.fx.puff(true, b.look.spot(b.look.kit.point("hexlight", Vector3(0, 3, 0))), Vector3(0.3, 1.5, 0.1), 0.3, 0.9, 1.8, SMOKE)
