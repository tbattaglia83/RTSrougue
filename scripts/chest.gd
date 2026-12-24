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


func setup(w: World, tier_: String, at: Vector2) -> void:
	tier = tier_
	pos = at
	cost = Run.chest_cost(tier)
	position = Vector3(at.x, 0, at.y)
	model = Models.make(DB.CHESTS[tier].model)
	model.rotation.y = PI + fposmod(at.x * 0.37 + at.y * 0.73, 1.0) - 0.5     # looks random, but is the same in every copy
	model.scale = Vector3.ONE * 1.2
	add_child(model)
	ring = w.fx.make_ring(3.6, DB.CHESTS[tier].color, 0.05)
	ring.position.y = 0.05
	w.fx.chest_beam(ring, DB.CHESTS[tier].color, {small = 4.0, large = 6.0, legend = 9.0}[tier])
	add_child(ring)


func open() -> void:
	opened = true
	ring.visible = false
	var lid := model.find_child("Lid", true, false) as Node3D
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", 1.9, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.5)
	tw.tween_property(model, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)
