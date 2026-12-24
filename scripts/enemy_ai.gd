class_name EnemyAI
extends RefCounted
## The hive: mines, grows an army, attacks in waves, and sends Couriers to buy chests.

const MONEY_PER_ORE := 0.22
const COURIER_GAP := 45.0

var w: World
var growth := 0.0         # saved up unit cost
var money := 0.0          # credits for chests
var wave_t := 100.0
var wave_no := 0
var courier_t := 60.0
var worker_t := 0.0
var courier: Variant = null
var _t := 0.0


func start() -> void:
	wave_t = w.stage.first


func deposit(amount: int) -> void:
	var h: Variant = hoard()
	money += amount * MONEY_PER_ORE * (1.0 + (h.d.income if h != null else 0.0))
	growth += amount * 0.004


## The Hoard closest to `at`, or null.
func hoard(at := World.START) -> Variant:
	var best: Variant = null
	for h in buildings("hoard"):
		if best == null or h.pos.distance_to(at) < best.pos.distance_to(at):
			best = h
	return best


func buildings(type: String) -> Array:
	return w.ents.filter(func(e): return e.team == DB.ENEMY and e.type == type and not e.dead)


func tick(dt: float) -> void:
	wave_t -= dt
	courier_t -= dt
	worker_t -= dt
	_t -= dt
	if _t > 0:
		return
	_t = 0.5
	if Run.is_boss_stage():
		if wave_t <= 0 and w.boss == null:
			wake_boss()
		return
	growth += w.stage.rate * Run.diff().growth * 0.5 * (1.0 + w.time / 60.0 * 0.05)
	_grow()
	_mine()
	_shop()
	if wave_t <= 0:
		_attack_wave()


func army() -> Array:
	return w.ents.filter(func(e): return e.team == DB.ENEMY and not e.is_building and e.d.cost > 0)


func pick_type() -> String:
	var mix: Dictionary = w.stage.mix
	var total := 0
	for k in mix:
		total += mix[k]
	var r := randi() % total
	for k in mix:
		r -= mix[k]
		if r < 0:
			return k
	return "skitter"


func _grow() -> void:
	var pits := buildings("spawner")
	if pits.is_empty():
		pits = buildings("heart")
	if pits.is_empty():
		return
	var size := 0
	for u in army():
		size += u.d.cost
	while growth >= 1.0 and size < w.stage.cap:
		var t := pick_type()
		var cost: int = DB.UNITS[t].cost
		if cost > growth:
			if growth < 5.0:
				return
			t = "skitter"
			cost = 1
		growth -= cost
		size += cost
		var pit: Building = pits.pick_random()
		var u := w.spawn_unit(DB.ENEMY, t, w.nearest_free(pit.pos + Vector2.from_angle(randf() * TAU) * (pit.radius + 1.2)))
		u.home = w.nearest_free(pit.pos + Vector2.from_angle(randf() * TAU) * randf_range(4, 7))
	growth = minf(growth, 12.0)


func _mine() -> void:
	if worker_t > 0:
		return
	worker_t = 14.0
	var hearts := buildings("heart")
	if hearts.is_empty() or buildings_count("gatherer") >= w.stage.gatherers:
		return
	var h: Building = hearts.pick_random()
	spawn_gatherer(h)


func buildings_count(type: String) -> int:
	var n := 0
	for e in w.ents:
		if e.team == DB.ENEMY and e.type == type:
			n += 1
	return n


func spawn_gatherer(h: Building) -> void:
	var n := w.nearest_node(h.pos, "ore", 18.0)
	if n == null:
		return
	var u := w.spawn_unit(DB.ENEMY, "gatherer", w.nearest_free(h.pos + Vector2.from_angle(randf() * TAU) * 3.6))
	u.give({k = "gather", n = n, kind = "ore", at = n.pos})


## Buys the way the player does: walk to a chest with the credits in hand.
func _shop() -> void:
	if Entity.ok(courier) or courier_t > 0:
		return
	var hearts := buildings("heart")
	if hearts.is_empty():
		return
	var best: Chest = null
	var bs := INF
	for c in w.chests:
		if c.free_reward or c.cost > money:
			continue
		var h: Building = hearts[0]
		# prefers near chests, but will go further for a better one
		var s: float = c.pos.distance_to(h.pos) - (25.0 if c.tier == "large" else (60.0 if c.tier == "legend" else 0.0))
		s += maxf(0.0, 42.0 - c.pos.distance_to(World.START)) * 2.0
		if s < bs:
			bs = s
			best = c
	if best == null:
		return
	courier_t = COURIER_GAP
	money -= best.cost
	var from: Building = hearts[0]
	for h in hearts:
		if h.pos.distance_to(best.pos) < from.pos.distance_to(best.pos):
			from = h
	var u := w.spawn_unit(DB.ENEMY, "courier", w.nearest_free(from.pos + (best.pos - from.pos).normalized() * 4.0))
	u.carried_credits = best.cost
	u.give({k = "buy", c = best})
	var hoard_: Variant = hoard(best.pos)
	var back: Vector2 = hoard_.pos if hoard_ != null else from.pos
	u.give({k = "move", p = back}, true)
	courier = u
	for i in 2 * Run.en("escort"):
		var g := w.spawn_unit(DB.ENEMY, "spitter", w.nearest_free(u.pos + Vector2.from_angle(randf() * TAU) * 1.6))
		g.give({k = "amove", p = best.pos})
		g.give({k = "amove", p = from.pos}, true)
	w.message.emit("A Courier is off to buy a chest for the hive", DB.ENEMY_COLOR)


func _attack_wave() -> void:
	wave_t = w.stage.wave
	wave_no += 1
	var list := army().filter(func(u): return u.orders.is_empty())
	list.shuffle()
	var frac := minf(0.85, 0.45 + 0.08 * wave_no) * (1.0 + 0.12 * Run.en("swarm"))
	var n := clampi(int(ceil(list.size() * frac)), 0, list.size())
	if n == 0:
		return
	var goal := pick_goal()
	for i in n:
		list[i].give({k = "amove", p = goal + Vector2(randf_range(-3, 3), randf_range(-3, 3))})
		list[i].home = goal
	_burrow(list.slice(0, n), goal)
	w.message.emit("The hive is attacking", Color("ff6a5a"))
	Sfx.play("roar")


## Burrowing Claws: part of the wave comes up on one side of the base, past the front door.
func _burrow(wave: Array, goal: Vector2) -> void:
	var some := wave.filter(func(u): return not u.air)
	some = some.slice(0, ceili(wave.size() * minf(0.25 * Run.en("burrow"), 1.0)))
	if some.is_empty():
		return
	var at := Vector2.INF
	for i in 24:
		var p := (goal + Vector2.from_angle(randf() * TAU) * 13.0).clamp(Vector2(8, 8), Vector2(World.SIZE - 8, World.SIZE - 8))
		if not w.solid(p) and not w.find_path(p, goal).is_empty():
			at = p
			break
	if at == Vector2.INF:
		return
	for u in some:
		u.pos = w.nearest_free(at + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 2.5))
		u.prev = u.pos
		w.fx.dust(u.pos, 1.5, Color("9a7a78"), 5)
	w.message.emit("They are tunnelling into your base", Color("ff6a5a"))


func pick_goal() -> Vector2:
	var mine := w.ents.filter(func(e): return e.team == DB.PLAYER and e.is_building)
	if mine.is_empty():
		return World.START
	return mine.pick_random().pos if randf() < 0.4 else w.main_core().pos


## Defenders help each other when something near them is hit.
func on_hit(t: Entity, src: Entity) -> void:
	if src.is_building:
		return
	for e in w.near(t.pos, 12.0):
		if e.team == DB.ENEMY and not e.is_building:
			e.alert(src)


func wake_boss() -> void:
	var b := w.spawn_unit(DB.ENEMY, "boss", Vector2(98, 30))
	w.boss = b
	b.seen = true
	w.message.emit("THE WORLDHIVE HAS AWOKEN", Color("ff3b4e"))
	Sfx.play("roar")
	w.boss_spawned.emit(b)
