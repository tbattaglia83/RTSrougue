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
var lid: Node3D
var size := 1.2          # of the model, at rest
var fx: Fx
var _rattle := randf_range(1.0, 5.0)
var _glint_t := 0.0


func setup(w: World, tier_: String, at: Vector2) -> void:
	tier = tier_
	pos = at
	fx = w.fx
	cost = Run.chest_cost(tier)
	position = Vector3(at.x, 0, at.y)
	model = Models.make(DB.CHESTS[tier].model)
	model.rotation.y = PI + fposmod(at.x * 0.37 + at.y * 0.73, 1.0) - 0.5     # looks random, but is the same in every copy
	if model is Look.Soldier:                # the sculpted one has clips instead of a lid
		size = model.kit.scale
	model.scale = Vector3.ONE * size
	add_child(model)
	lid = model.find_child("Lid", true, false)


## Better chests can hardly hold what is in them: now and then the lid jumps, and light gets out.
func _process(delta: float) -> void:
	if opened or not visible:
		return
	_glint_t -= delta
	if _glint_t < 0.0:
		_glint_t = {small = 0.5, large = 0.3, legend = 0.16}[tier]
		var d := Look.dice
		fx.puff(false, position + Vector3(d.randf_range(-0.8, 0.8) * size, d.randf_range(0.5, 1.1) * size, d.randf_range(-0.3, 0.6) * size), Vector3(0, 0.5, 0), 0.05, 0.15, 0.5, Color("ffe09a"))
	if tier == "small" or lid == null:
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


## The lid flies up, light and coins come out, and the empty chest stands there until it fades.
func open() -> void:
	opened = true
	var col: Color = DB.CHESTS[tier].color
	var power: float = {small = 1.0, large = 1.6, legend = 2.6}[tier]
	if not model is Look.Soldier or not model.kit.has("open"):
		_open_old(col, power)
		return
	var man: Look.Soldier = model
	man.play("open", Look.clock)
	var tw := create_tween()
	tw.tween_interval(0.32)
	tw.tween_callback(func():
		if not visible:                      # nobody saw it
			return
		fx.fountain(self, col, power)
		fx.flash(position + Vector3(0, 0.8, 0), Color("ffc060"), 5.0 + 2.0 * power, 2.0 + power, 1.6)
		Coins.spill(get_parent(), position + Vector3(0, 0.9 * size, 0), roundi(16 * power), 6.5, 2.0 + 0.5 * power, 0.12 + 0.02 * power))
	tw.tween_interval(1.3)
	tw.tween_callback(func():
		man.hide_groups(["loot"])
		fx.puff(false, position + Vector3(0, 0.8 * size, 0), Vector3(0, 0.6, 0), 0.9 * size, 0.2, 0.4, Color(col, 0.7)))
	tw.tween_interval(3.0)
	tw.tween_method(func(k: float): man.partial(99.0, k), 0.0, 1.0, 1.2)
	tw.tween_callback(queue_free)


func _open_old(col: Color, power: float) -> void:
	model.rotation.z = 0
	var tw := create_tween()
	tw.tween_property(model, "scale", Vector3(1.17, 0.79, 1.17) * size, 0.09)
	tw.tween_property(model, "scale", Vector3(0.93, 1.12, 0.93) * size, 0.12)
	if lid:
		tw.parallel().tween_property(lid, "rotation:x", 1.9, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(model, "scale", Vector3.ONE * size, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(model, "scale", Vector3.ONE * 0.01, 0.4)
	tw.tween_callback(queue_free)
	fx.fountain(self, col, power)
