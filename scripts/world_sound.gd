class_name WorldSound
extends Node
## What a place sounds like while nobody gives orders: steps, wheels, wings, axes and hammers, mutters, wind and birds.
## It only watches the world, so guests hear the same without being sent anything.

const LOOK := 0.1             # seconds to look at everything once
const HEAR := 36.0

var w: World
var c: Controls
var _dice := RandomNumberGenerator.new()
var _i := 0                   # how far round it is
var _walk := {}               # sound -> [how many, sum of their places]
var _work := {}
var _mutter := []
var _busy := []
var _wheels := Vector2.INF    # the nearest rolling wagon
var _next := {}               # sound -> when it may come again
var _now := 0.0
var _met := false             # orcs have been seen on this stage
var _trees := {}              # id -> place
var _cargo := {}              # id -> what a worker carries
var _picked := 0              # the thing selected last


func setup(world: World, controls: Controls) -> void:
	w = world
	c = controls
	c.selection_changed.connect(_on_select)
	Sfx.land(Run.stage - 1)


func _exit_tree() -> void:
	Sfx.land(-1)
	Sfx.giant(false)
	_hush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_hush()


func _hush() -> void:
	for l in Sfx.LOOPS:
		Sfx.loop(l, 0.0)


func _on_select() -> void:
	var one: Variant = c.sel[0] if not c.sel.is_empty() else null
	var id: int = one.id if Entity.ok(one) else 0
	if id != 0 and id != _picked and one.team == DB.PLAYER:
		if one.is_building:
			Sfx.picked(one)
		else:
			Sfx.answer(c.sel)
	elif id != 0 and id != _picked:
		Sfx.play("click")
	_picked = id


## May `what` sound again? If so it waits `gap` until the next time.
func _due(what: String, gap: float) -> bool:
	if _now < _next.get(what, 0.0):
		return false
	_next[what] = _now + gap * _dice.randf_range(0.85, 1.15)
	return true


## Goes round everything on the map, a part of it each frame, so that no single frame has to wait for it.
func _process(delta: float) -> void:
	if not is_instance_valid(w):
		return
	_now += delta
	if w.phase in [World.Phase.LANDING, World.Phase.LIFTOFF]:
		Sfx.loop("rune_hum", 1.0)
		return
	var end := mini(w.ents.size(), _i + 4 + int(w.ents.size() * delta / LOOK))
	for k in range(_i, end):
		_look(w.ents[k])
	_i = end
	if _i >= w.ents.size():
		_speak()
		_i = 0
		_walk = {}
		_work = {}
		_mutter = []
		_busy = []
		_wheels = Vector2.INF


func _look(e: Entity) -> void:
	if e.dead or not e.seen:
		return
	if not _met and e.team == DB.ENEMY and not e.is_building and w.phase == World.Phase.PLAY and e.type != "boss":
		_met = true
		Sfx.play("first_sight")
	var far := e.pos.distance_to(Sfx.listener)
	if far > HEAR:
		return
	if e.is_building:
		if e.team == DB.PLAYER and e.progress >= 1.0 and not e.queue.is_empty():
			_busy.append(e)
		return
	if e is Boss and e.look or e.type == "drum":        # heard when a foot or a stick comes down
		return
	if e.moving or e.air or e.type == "pod":
		var who := Sfx.who(e.type)
		if who.has("step"):
			_count(_walk, who.step, e.pos)
		elif _wheels == Vector2.INF or far < _wheels.distance_to(Sfx.listener):
			_wheels = e.pos
		if who.has("mutter"):
			_mutter.append([who.mutter, e.pos])
	if e.is_worker():
		var does := _work_of(e)
		if does != "":
			_count(_work, does, e.pos)
		if e.team == DB.PLAYER:
			if _cargo.get(e.id, 0) > 0 and e.cargo == 0:
				Sfx.at("coins" if e.cargo_kind in ["ore", "gold"] else "bolt_hit", e.pos)
			_cargo[e.id] = e.cargo


func _speak() -> void:
	Sfx.loop("rune_hum", 0.0)
	Sfx.giant(Entity.ok(w.boss) and w.phase == World.Phase.PLAY)
	for s in _walk:
		var n: int = _walk[s][0]
		var beat: float = {step_beast = 0.5, step_giant = 0.95, wings_owl = 0.85, wings_vulture = 0.6, war_drum = 1.6, steps_goblin = 0.34}.get(s, 0.42)
		if _due(s, beat / (1.0 + 0.12 * minf(n, 8))):
			Sfx.at(s, _walk[s][1] / n, minf(7.0, 3.0 * log(n)))
	for s in _work:
		var n: int = _work[s][0]
		if _due(s, 0.62 / (1.0 + 0.3 * minf(n - 1, 5))):
			Sfx.at(s, _work[s][1] / n + Vector2(_dice.randf_range(-2, 2), 0))
	Sfx.loop("wagon_roll", 0.0 if _wheels == Vector2.INF else 1.0, _wheels)
	if not _mutter.is_empty() and _due("mutter", 3.2):
		var m: Array = _mutter[_dice.randi() % _mutter.size()]
		Sfx.at(m[0], m[1])
	if not _busy.is_empty() and _due("busy", 4.5):       # behind the doors somebody is at it
		var b: Variant = _busy[_dice.randi() % _busy.size()]
		if Entity.ok(b):
			Sfx.at(Sfx.who(b.type).get("pick", "hammer"), b.pos, -9.0)
	_watch_trees()


func _count(into: Dictionary, s: String, p: Vector2) -> void:
	if into.has(s):
		into[s][0] += 1
		into[s][1] += p
	else:
		into[s] = [1, p]


## "chop", "mine", "hammer", or "" when it isn't swinging anything.
func _work_of(e: Unit) -> String:
	var at_work: bool = e.working if w.puppet else (not e.moving and e.recoil > 0.1 and e.order_kind() in ["gather", "build"])
	if not at_work:
		return ""
	for b in w.near(e.pos, 6.0, e.team):
		if b.is_building and (b.progress < 1.0 or b.hp < b.max_hp) and e.dist_to(b) < 1.2:
			return "hammer"
	var kind := ""
	var best := 3.5
	for n in w.nodes:
		var far: float = n.pos.distance_to(e.pos)
		if far < best:
			best = far
			kind = n.kind
	return "" if kind == "" else ("chop" if kind in ["wood", "flux"] else "mine")


## A tree that is there no more has fallen.
func _watch_trees() -> void:
	if not _due("trees", 0.4):
		return
	var now := {}
	for n in w.nodes:
		if n.kind == "wood" and n.pos.distance_to(Sfx.listener) < HEAR:
			now[n.id] = n.pos
	for id in _trees:
		if not now.has(id) and _trees[id].distance_to(Sfx.listener) < HEAR - 4.0 and w.find(id) == null:
			Sfx.at("tree_fall", _trees[id])
	_trees = now
