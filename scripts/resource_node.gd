class_name ResourceNode
extends Node3D

var w: World
var id := 0              # see Entity.id
var kind := "ore"
var pos := Vector2.ZERO
var amount := 900
var full := 900
var radius := 0.9
var model: Node3D


func setup(world: World, kind_: String, at: Vector2, amount_: int) -> void:
	w = world
	kind = kind_
	pos = at
	amount = amount_
	full = amount_
	position = Vector3(at.x, 0, at.y)
	model = Models.make("vent" if kind == "flux" else ["ore_a", "ore_b"][int(at.x * 3.0 + at.y * 5.0) % 2])
	model.rotation.y = fposmod(at.x * 0.37 + at.y * 0.73, 1.0) * TAU     # looks random, but is the same in every copy
	model.scale = Vector3.ONE * 1.15
	add_child(model)


func set_amount(n: int) -> void:
	amount = n
	if kind == "ore":
		model.scale = Vector3.ONE * (0.6 + 0.55 * amount / full)


func take(want: int) -> int:
	var got := mini(want, amount)
	set_amount(amount - got)
	if amount <= 0:
		w.remove_node3(self)
	return got
