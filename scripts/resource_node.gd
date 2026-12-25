class_name ResourceNode
extends Node3D
## Where gold and wood come from. A gold mine is one big store that workers walk into, a few at a
## time; when it runs dry it still gives crumbs, so that nobody is ever stuck without gold.
## A tree holds little, falls when it is used up, and leaves open ground.

const ROOM := 5             # how many fit into a mine at once
const DIG_TIME := 1.6       # seconds inside
const CRUMBS := 1           # what a trip into a dry mine brings
const MINE_R := 2.4         # blocked circle around a mine
const TREE_WOOD := 30

var w: World
var id := 0              # see Entity.id
var kind := "gold"
var pos := Vector2.ZERO
var amount := 900
var full := 900
var radius := 0.9
var way := Vector2.DOWN  # mines: the side with the way in
var line: Array = []     # mines: workers in front of it, first come first in
var inside: Array = []
var model: Node3D


## `way_`: which way the entrance of a mine looks.
func setup(world: World, kind_: String, at: Vector2, amount_: int, way_ := Vector2.DOWN) -> void:
	w = world
	kind = kind_
	pos = at
	amount = amount_
	full = amount_
	way = way_
	radius = MINE_R if kind == "gold" else 0.5
	position = Vector3(at.x, 0, at.y)
	model = _make_model()
	add_child(model)


## Everything here comes from the place, so that it is the same in every copy of the game.
func _make_model() -> Node3D:
	if kind == "gold":
		var m := Models.make("gold_mine")
		m.rotation.y = atan2(way.x, way.y)      # the front of the model is +Z
		return m
	var roll := fposmod(pos.x * 0.37 + pos.y * 0.73, 1.0)
	# neighbours are mostly of one kind, so that a forest looks like one
	var t := Models.make(LandLook.tree(w.stage_no, int(pos.x / 7.0) + int(pos.y / 7.0) + (1 if roll > 0.75 else 0)))
	t.rotation.y = roll * TAU
	t.scale = Vector3.ONE * (0.64 + 0.2 * fposmod(pos.x * 0.61 + pos.y * 0.17, 1.0))     # lower than the woods on high ground: units fight beside these
	return t


func set_amount(n: int) -> void:
	amount = n


func take(want: int) -> int:
	if kind == "gold" and amount <= 0:
		return CRUMBS
	var got := mini(want, amount)
	set_amount(amount - got)
	if amount <= 0 and kind == "wood":
		w.remove_node3(self, true)
	return got


## Where workers go in and come out.
func door() -> Vector2:
	return pos + way * (MINE_R + 0.9)


## A worker stands at the door. True when it is its turn and there is room.
func enter(u: Unit) -> bool:
	if not line.has(u):
		line.append(u)
	line = line.filter(func(x): return is_instance_valid(x) and not x.dead)
	inside = inside.filter(func(x): return is_instance_valid(x) and not x.dead)
	if line.find(u) >= ROOM - inside.size():
		return false
	line.erase(u)
	inside.append(u)
	return true


func leave(u: Unit) -> void:
	line.erase(u)
	inside.erase(u)


## The last bit is cut: the tree tips over, sinks and is gone.
func fall() -> void:
	var a := fposmod(pos.x * 0.37 + pos.y * 0.73, 1.0) * TAU
	var axis := Vector3(cos(a), 0, sin(a))
	var from := model.basis
	shake(-1.0)
	var stump := Models.make("tree_stump")
	stump.scale = Vector3.ONE * 0.9
	stump.rotation.y = a
	add_child(stump)
	for i in 14:       # leaves and chips fly
		w.fx.puff(false, position + Vector3(randf_range(-0.9, 0.9), randf_range(1.2, 3.2), randf_range(-0.9, 0.9)), Vector3(randf_range(-1.5, 1.5), randf_range(0, 1.5), randf_range(-1.5, 1.5)), 0.13, 0.05, 1.1, LandLook.style(w.stage_no).tip, 3.0)
	var tw := create_tween()
	tw.tween_method(func(k: float): model.basis = Basis(axis, k * 1.5) * from, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		w.fx.dust(pos, 1.6))
	tw.tween_interval(1.2)
	tw.tween_property(model, "position:y", -1.6, 1.4)
	tw.tween_callback(func(): model.visible = false)
	tw.tween_interval(40.0)            # the stump rots away in the end
	tw.tween_property(stump, "position:y", -0.8, 5.0)
	tw.tween_callback(queue_free)


## Called while an axe is at work: hard > 0 shakes the tree, 0 is the end of it.
func shake(hard: float) -> void:
	for m: MeshInstance3D in Models.meshes(model):
		if m.name != "Shadow":
			m.set_instance_shader_parameter(&"shake", hard)
