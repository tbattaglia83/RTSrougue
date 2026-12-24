class_name Chest
extends Node3D

var id := 0              # see Entity.id
var tier := "small"
var pos := Vector2.ZERO
var cost := 25
var opened := false
var known := false       # the player has seen it
var free_reward := false
var model: Node3D
var ring: MeshInstance3D
var lid: Node3D
var fx: Fx
var _rattle := randf_range(1.0, 5.0)


func setup(w: World, tier_: String, at: Vector2) -> void:
	tier = tier_
	pos = at
	fx = w.fx
	cost = Run.chest_cost(tier)
	position = Vector3(at.x, 0, at.y)
	model = Models.make(DB.CHESTS[tier].model)
	model.rotation.y = PI + fposmod(at.x * 0.37 + at.y * 0.73, 1.0) - 0.5     # looks random, but is the same in every copy
	model.scale = Vector3.ONE * 1.2
	add_child(model)
	lid = model.find_child("Lid", true, false)
	ring = w.fx.make_ring(3.6, DB.CHESTS[tier].color, 0.05)
	ring.position.y = 0.05
	w.fx.chest_beam(ring, DB.CHESTS[tier].color, {small = 4.0, large = 6.0, legend = 9.0}[tier])
	add_child(ring)


## Better chests can hardly hold what is in them: now and then the lid jumps.
func _process(delta: float) -> void:
	if opened or tier == "small" or not visible:
		return
	_rattle -= delta
	if _rattle > 0.6:
		return
	var k := sin(_rattle / 0.6 * PI)
	lid.rotation.x = absf(sin(_rattle * 38.0)) * 0.13 * k
	model.rotation.z = sin(_rattle * 31.0) * 0.035 * k
	if _rattle <= 0:
		_rattle = randf_range(2.5, 5.0) if tier == "legend" else randf_range(4.0, 8.0)
		lid.rotation.x = 0
		model.rotation.z = 0


func open() -> void:
	opened = true
	ring.visible = false
	model.rotation.z = 0
	var tw := create_tween()
	tw.tween_property(model, "scale", Vector3(1.4, 0.95, 1.4), 0.09)
	tw.tween_property(model, "scale", Vector3(1.12, 1.34, 1.12), 0.12)
	tw.parallel().tween_property(lid, "rotation:x", 1.9, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(model, "scale", Vector3.ONE * 1.2, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(model, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)
	fx.fountain(self, DB.CHESTS[tier].color, {small = 1.0, large = 1.6, legend = 2.6}[tier])
