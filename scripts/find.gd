class_name Find
extends Node3D
## Something on the map that is neither side's: a merchant, a shrine, a cage and so on. See Choices.FINDS.
## Known to the player once scouted, and to the orcs once they have seen it. `opened`: gone or used up.
## Units go there with the same order as to a chest.

## How high the name hangs over it.
const TALL := {merchant = 3.4, shrine = 4.4, cage = 4.5, catapult = 2.9, camp = 4.4, cart = 3.0}

var id := 0              # see Entity.id
var kind := ""
var pos := Vector2.ZERO
var known := false
var opened := false
var met := false         # someone of the player's has been here: the merchant and the shrine can be used
var goods: Array = []    # merchant: three item ids
var cost := 0            # what the orcs need to pay here, and the shrine's price in gold


var w: World
var model: Node3D
var captive: Node3D      # who sits in the cage
var ring: MeshInstance3D
var _look_t := 0.0


func setup(world: World, kind_: String, at: Vector2) -> void:
	w = world
	kind = kind_
	pos = at
	position = Vector3(at.x, 0, at.y)
	cost = price_of("large") if kind in ["merchant", "shrine"] else 0


## Who is in the cage: a knight or an ogre. The same in every copy of the game.
func prisoner() -> String:
	return ["footman", "tusker"][id % 2]


## Puts the model up the first time that somebody sees it.
func _dress() -> void:
	var cage: String = {footman = "find_cage_knight", tusker = "find_cage_ogre"}[prisoner()]
	model = Models.make(cage if kind == "cage" else "find_" + kind)
	add_child(model)
	if kind == "cage":
		model.rotation.y = PI
		captive = Models.make(prisoner())
		add_child(captive)
		captive.position = model.basis * model.kit.point("inside")
		captive.face(PI, 0.52 if prisoner() == "tusker" else 0.66, 0.0)
	var col: Color = Choices.FINDS[kind].color
	ring = w.fx.make_ring(6.6, Color(col.darkened(0.1), 0.85), 0.035)
	ring.set_instance_shader_parameter(&"paint", 1.0)
	ring.position.y = 0.05
	add_child(ring)
	w.fx.chest_beam(ring, col, 7.0)


func _process(delta: float) -> void:
	if not visible or not is_instance_valid(w) or not w.fx.enabled:
		return
	if model == null:
		_dress()
	if met and not opened and model.kit.has("work") and model.playing != "work":
		model.play("work", Look.clock)       # the shrine wakes, the merchant shows his goods
	if opened:
		_look_t -= delta
		if _look_t <= 0:
			_look_t = 0.5
			if w.solid(pos):                 # somebody builds here
				_vanish()


static func price_of(tier: String) -> int:
	return Run.chest_cost(tier)


func price(i: int) -> int:
	var t: int = DB.item(goods[i]).tier
	return roundi(price_of(["small", "large", "legend"][t]) * Choices.SHOP_PRICE[t])


## It has given what it had. The merchant drives off and a mended catapult makes room; the rest stays, visibly used.
func use_up() -> void:
	opened = true
	if model == null or kind in ["merchant", "catapult"]:
		_vanish()
		return
	ring.queue_free()
	if captive:
		captive.queue_free()
		captive = null
	if kind == "cart":                       # only the broken cart is left
		model.queue_free()
		model = Models.make("cart_broken")
		model.rotation.y = 0.5
		add_child(model)
		return
	if model.kit.has("idle"):
		model.play("idle", Look.clock)       # fed and asleep again
	Models.set_param([model.body, model.shade], &"tint", Color(0.62, 0.6, 0.6))


func _vanish() -> void:
	set_process(false)
	create_tween().tween_property(self, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	get_tree().create_timer(0.7, false).timeout.connect(queue_free)
