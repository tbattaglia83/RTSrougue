class_name EnemyAI
extends RefCounted
## The hive: mines, grows an army, attacks in waves, and sends Couriers to buy chests.
## It knows only what it has seen (HiveMemory), sends scouts, breeds against the army it knows and
## goes for the weakest place it knows.

const MONEY_PER_ORE := 0.22
const COURIER_GAP := 70.0
const SCOUT_GAP := 50.0
const PATIENCE := 720.0    # seconds on one stage before the hive boils over

var w: World
var memory := HiveMemory.new()
var scout_t := 40.0
var growth := 0.0         # saved up unit cost
var money := 0.0          # credits for chests
var wave_t := 100.0
var wave_no := 0
var wave_sizes := []       # unit cost of each wave so far, for the tests
var courier_t := 60.0
var worker_t := 0.0
var probed := false
var boiling := false
var stood := {}            # Hearts that have called for help already
var courier: Variant = null
var _t := 0.0


func start() -> void:
	memory.w = w
	scout_t *= Run.diff().lull
	wave_t = w.stage.first * Run.diff().lull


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
	memory.look()
	scout_t -= 0.5
	if scout_t <= 0:
		_scout()
	if not boiling and rage() > 0.0:
		boiling = true
		w.message.emit("The hive is boiling over. It gets stronger every minute now, but it leaves its base open", Color("ff6a5a"))
		Sfx.play("roar")
	growth += (1.0 + 0.25 * rage()) * w.stage.rate * Run.diff().growth * Run.crowd() * 0.5 / pow(0.88, Run.count(DB.ENEMY, "turbine")) * (1.0 + w.time / 60.0 * 0.05)
	_grow()
	_mine()
	_shop()
	if not probed and w.time > w.stage.get("probe", INF) * Run.diff().lull:
		probed = true
		_probe()
	if wave_t <= 0:
		_attack_wave()


## Minutes past the hive's patience. Without this, two even sides could hold each other off for ever.
func rage() -> float:
	return clampf((w.time - PATIENCE * Run.diff().lull) / 60.0, 0.0, 12.0)


func army() -> Array:
	return w.ents.filter(func(e): return e.team == DB.ENEMY and not e.is_building and not e.summon and e.d.cost > 0)


## Size of the standing army. Some stages let it swell with time.
func cap() -> float:
	return (w.stage.cap + w.stage.get("swell", 0.0) * w.time / 60.0) * (1.0 + 0.12 * rage())


func pick_type() -> String:
	var mix: Dictionary = w.stage.mix
	var late: Dictionary = w.stage.get("late", {})     # units that join after some seconds
	if not late.is_empty():
		mix = mix.duplicate()
		for k in late:
			if w.time < late[k]:
				mix.erase(k)
	mix = memory.counter(mix)
	var total := 0.0
	for k in mix:
		total += mix[k]
	var r := randf() * total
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
	while growth >= 1.0 and size < cap():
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
		for i in 2 if w.comes_as_pair(DB.ENEMY, t) else 1:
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
	w.message.emit("A Courier is off to buy a chest for the hive", DB.ENEMY_COLOR)


func _attack_wave() -> void:
	wave_t = w.stage.wave * Run.diff().lull
	wave_no += 1
	var list := army().filter(func(u): return u.orders.is_empty())
	list.shuffle()
	var frac := minf(w.stage.get("commit", 0.85), w.stage.get("opening", 0.32) + 0.12 * (wave_no - 1))
	if rage() > 0.0:
		frac = 1.0
	var n := clampi(int(ceil(list.size() * frac)), 0, list.size())
	if n == 0:
		return
	var goal := pick_goal()
	# from the third wave on, a few fast ones slip off to the Rigs it knows of, if those are somewhere else
	var raid := goal
	var raiders := 0
	if wave_no >= 3:
		for t in memory.targets(true):
			if t.pos.distance_to(goal) > 12.0:
				raid = t.pos
				raiders = n / 5
				break
	wave_sizes.append(0)
	for i in n:
		var to := goal
		if raiders > 0 and list[i].type in ["skitter", "wasp"]:
			raiders -= 1
			to = raid
		list[i].give({k = "amove", p = to + Vector2(randf_range(-3, 3), randf_range(-3, 3))})
		list[i].home = to
		wave_sizes[-1] += list[i].d.cost
	w.message.emit("The hive is attacking", Color("ff6a5a"))
	Sfx.play("roar")


func pick_goal() -> Vector2:
	var spots := memory.targets()
	if spots.is_empty():
		return World.START      # nothing seen yet: try where the ship came down
	return spots[0].pos if randf() < 0.7 else spots[randi() % mini(spots.size(), 5)].pos


## One fast unit goes to look at the place the hive knows least about, and comes back. It doesn't fight.
func _scout() -> void:
	scout_t = SCOUT_GAP * Run.diff().lull
	var list := army().filter(func(u): return u.orders.is_empty() and u.type in ["wasp", "skitter"])
	if list.is_empty():
		return
	var to := memory.blind_spot()
	list.sort_custom(func(a, b): return a.pos.distance_to(to) < b.pos.distance_to(to))
	var u: Unit = list[0]
	var back := u.pos
	u.give({k = "move", p = to})
	u.give({k = "move", p = back}, true)


## A few Skitters go for the Rigs long before the first wave: 1 on Calm, 2 on Standard, 3 on Brutal.
func _probe() -> void:
	var list := army().filter(func(u): return u.type == "skitter" and u.orders.is_empty())
	list.sort_custom(func(a, b): return a.pos.distance_to(World.START) < b.pos.distance_to(World.START))
	for u in list.slice(0, 1 + Run.difficulty):
		u.give({k = "amove", p = World.START})
		u.home = World.START
	w.message.emit("Skitters are sniffing out your base", Color("ff6a5a"))


## A Heart below 85% health hatches a last guard, once.
func _last_stand(h: Entity) -> void:
	stood[h.get_instance_id()] = true
	var left: float = w.stage.get("stand", 0) * Run.diff().growth
	var first := "brute"
	while left >= 1.0:
		var t := first if first != "" and left >= DB.UNITS[first].cost else pick_type()
		first = ""
		if DB.UNITS[t].cost > left:
			t = "skitter"
		left -= DB.UNITS[t].cost
		var u := w.spawn_unit(DB.ENEMY, t, w.nearest_free(h.pos + Vector2.from_angle(randf() * TAU) * (h.radius + 1.5)))
		u.home = h.pos
	w.message.emit("The Heart cries out: a last guard hatches", Color("ff6a5a"))
	Sfx.play("roar")


## Defenders help each other when something near them is hit.
func on_hit(t: Entity, src: Entity) -> void:
	if t.type == "heart" and t.hp < t.max_hp * 0.85 and w.stage.has("stand") and not stood.has(t.get_instance_id()):
		_last_stand(t)
	if src.is_building:
		return
	for e in w.near(t.pos, 12.0):
		if e.team == DB.ENEMY and not e.is_building:
			e.alert(src)


func wake_boss() -> void:
	var b := w.spawn_unit(DB.ENEMY, "boss", Vector2(98, 30))
	w.boss = b
	b.seen = true
	w.message.emit("The Worldhive has awoken", Color("ff3b4e"))
	Sfx.play("roar")
	w.boss_spawned.emit(b)
