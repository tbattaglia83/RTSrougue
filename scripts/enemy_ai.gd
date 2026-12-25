class_name EnemyAI
extends RefCounted
## The hive: mines, grows an army, attacks in waves, and sends Loot runners to buy chests.
## It knows only what it has seen (HiveMemory), sends scouts, breeds against the army it knows and
## goes for the weakest place it knows.

const MONEY_PER_GOLD := 0.26 * Run.CHEST_GOLD     # chest money from each piece its labourers bring home
const GROWTH_PER_WOOD := 0.012
const COURIER_GAP := 70.0
const SCOUT_GAP := 50.0     # between scouts once the player is found
const SEARCH_GAP := 14.0    # and before that
const PATIENT_SEARCH := 90.0 # after waiting this long the whole wave goes looking
const PATIENCE := 600.0    # seconds on one stage before the hive boils over

var w: World
var memory := HiveMemory.new()
var scout_t := 8.0
var held := 0.0           # how long an attack has waited because the hive has not found the player
var growth := 0.0         # saved up unit cost
var money := 0.0          # gold for chests
var wave_t := 100.0
var wave_no := 0
var wave_sizes := []       # unit cost of each wave so far, for the tests
var courier_t := 60.0
var worker_t := 0.0
var probed := false
var boiling := false
var champ_t := Choices.CHAMP_FIRST     # when the next champion joins
var errand_t := Choices.ERRAND_GAP
var errand: Variant = null    # the unit on its way to something it has found
var stood := {}            # Great halls that have called for help already
var runner: Variant = null
var raid: Array = []       # who marches in the attack that was announced last
var told := Vector2.INF    # guests: where the host says it is
var _t := 0.0


func start() -> void:
	memory.w = w
	scout_t *= Run.diff().lull
	wave_t = w.stage.first * Run.diff().lull


## Gold goes towards chests, wood towards the army.
func deposit(amount: int, kind := "gold") -> void:
	if kind == "wood":
		growth += amount * GROWTH_PER_WOOD
		return
	var h: Variant = loot_pile()
	money += amount * MONEY_PER_GOLD * (1.0 + (h.d.income if h != null else 0.0))
	growth += amount * 0.004


## The Loot pile closest to `at`, or null.
func loot_pile(at := World.START) -> Variant:
	var best: Variant = null
	for h in buildings("loot_pile"):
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
	if not Run.is_boss_stage():
		memory.glance(w.step % 12, 12)
	if _t > 0:
		return
	_t = 0.5
	if Run.is_boss_stage():
		if wave_t <= 0 and w.boss == null:
			wake_boss()
		return
	memory.sort_out(1.0)
	scout_t -= 0.5
	if scout_t <= 0:
		_scout()
	if not boiling and rage() > 0.0:
		boiling = true
		w.message.emit("The orcs have run out of patience. They get stronger every minute now, but they leave their base open", Color("ff6a5a"))
		Sfx.play("war_shout")
	_errands()
	growth += (1.0 + 0.25 * rage()) * w.stage.rate * Run.diff().growth * Run.crowd() * 0.5 / pow(0.82, Run.count(DB.ENEMY, "turbine")) * (1.0 + w.time / 60.0 * 0.05)
	_grow()
	_mine()
	_shop()
	if not probed and memory.found() and w.time > w.stage.get("probe", INF) * Run.diff().lull:
		probed = true
		_probe()
	if wave_t <= 0:
		if memory.found() or held >= PATIENT_SEARCH:
			held = 0.0
			_attack_wave()
		else:
			wave_t = 0.0      # nobody to attack yet: the scouts go on looking
			held += 0.5


## Minutes past the hive's patience. Without this, two even sides could hold each other off for ever.
func rage() -> float:
	return clampf((w.time - PATIENCE * Run.diff().lull) / 60.0, 0.0, 12.0)


func army() -> Array:
	return w.ents.filter(func(e): return e.team == DB.ENEMY and not e.is_building and not e.summon and e.d.cost > 0 and not e.bandit)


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
	return "goblin"


func _grow() -> void:
	var pits := buildings("war_tent")
	if pits.is_empty():
		pits = buildings("great_hall")
	if pits.is_empty():
		return
	var size := 0
	for u in army():
		size += u.worth()
	if w.time >= champ_t and size < cap():
		if not _breed_champion(pits):
			return               # saves up for it
		size += 2 * Choices.CHAMP_COST
	while growth >= 1.0 and size < cap():
		var t := pick_type()
		var cost: int = DB.UNITS[t].cost
		if cost > growth:
			if growth < 5.0:
				return
			t = "goblin"
			cost = 1
		growth -= cost
		size += cost
		var pit: Building = pits.pick_random()
		for i in 2 if w.comes_as_pair(DB.ENEMY, t) else 1:
			var u := w.spawn_unit(DB.ENEMY, t, w.nearest_free(pit.pos + Vector2.from_angle(randf() * TAU) * (pit.radius + 1.2)))
			u.home = w.nearest_free(pit.pos + Vector2.from_angle(randf() * TAU) * randf_range(4, 7))
	growth = minf(growth, 12.0)


## A champion costs as much as several of its kind. False while there is not enough for one.
func _breed_champion(pits: Array) -> bool:
	var t: String = Choices.CHAMP_TYPES.pick_random()
	var cost: int = DB.UNITS[t].cost * Choices.CHAMP_COST
	if growth < cost:
		return false
	growth -= cost
	champ_t = w.time + Choices.CHAMP_GAP * (0.5 if w.twist == "fair" else 1.0)
	var pit: Building = pits.pick_random()
	var u := w.spawn_unit(DB.ENEMY, t, w.nearest_free(pit.pos + Vector2.from_angle(randf() * TAU) * (pit.radius + 1.5)))
	u.home = w.nearest_free(pit.pos + Vector2.from_angle(randf() * TAU) * randf_range(4, 7))
	u.crown(Choices.TRAITS.keys().pick_random(), randi() % Choices.NAMES.size())
	return true


func at_home(p: Vector2) -> bool:
	return w.near(p, 16.0, DB.ENEMY).any(func(e): return e.type in ["great_hall", "war_tent"])


## Somebody goes for the nearest thing the orcs have seen lying about, if they can pay for it.
func _errands() -> void:
	errand_t -= 0.5
	if errand_t > 0 or Entity.ok(errand) and errand.order_kind() == "buy":
		return
	var best: Find = null
	var list := army().filter(func(u): return u.orders.is_empty() and u.champ == "" and u.type in ["goblin", "raider"])
	if list.is_empty():
		return
	var from: Vector2 = list[0].pos
	for f in w.finds:
		if not memory.finds.has(f.id) or f.kind == "camp" or f.cost > money or (f.kind == "catapult" and growth < 3.0):
			continue
		if best == null or f.pos.distance_to(from) < best.pos.distance_to(from):
			best = f
	if best == null:
		return
	errand_t = Choices.ERRAND_GAP * Run.diff().lull
	list.sort_custom(func(a, b): return a.pos.distance_to(best.pos) < b.pos.distance_to(best.pos))
	for i in mini(3, list.size()):
		var back: Vector2 = list[i].home
		list[i].give({k = "buy", c = best} if i == 0 else {k = "amove", p = w.nearest_free(best.pos + Vector2(2.5, 1.0 + i))})
		list[i].give({k = "amove", p = back}, true)
	errand = list[0]


func _mine() -> void:
	if worker_t > 0:
		return
	worker_t = 14.0
	var hearts := buildings("great_hall")
	if hearts.is_empty() or buildings_count("labourer") >= w.stage.gatherers:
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
	# one in three chops
	var hands := w.ents.filter(func(e): return e.team == DB.ENEMY and e.type == "labourer" and e.order_kind() == "gather")
	var chop: bool = hands.size() >= 2 and hands.filter(func(e): return e.orders[0].kind == "wood").size() * 3 < hands.size()
	var n := w.nearest_node(h.pos, "wood" if chop else "gold", 24.0)
	if n == null:
		n = w.nearest_node(h.pos, "gold", 24.0)
	if n == null:
		return
	var u := w.spawn_unit(DB.ENEMY, "labourer", w.nearest_free(h.pos + Vector2.from_angle(randf() * TAU) * 3.6))
	u.give({k = "gather", n = n, kind = n.kind, at = n.pos})


## Buys the way the player does: walk to a chest with the gold in hand.
func _shop() -> void:
	if Entity.ok(runner) or courier_t > 0:
		return
	var hearts := buildings("great_hall")
	if hearts.is_empty():
		return
	var best: Chest = null
	var bs := INF
	for c in w.chests:
		if c.free_reward or c.cost > money or not memory.chests.has(c.id) or w.wall_between(hearts[0].pos, c.pos) != null:
			continue
		var h: Building = hearts[0]
		# prefers near chests, but will go further for a better one
		var s: float = c.pos.distance_to(h.pos) - (25.0 if c.tier == "large" else (60.0 if c.tier == "legend" else 0.0))
		# and keeps away from the bases it knows of
		for k in memory.known.values():
			if k.type == "keep":
				s += maxf(0.0, 42.0 - c.pos.distance_to(k.pos)) * 2.0
		if s < bs:
			bs = s
			best = c
	if best == null:
		return
	courier_t = COURIER_GAP * (0.5 if w.twist == "market" else 1.0)
	money -= best.cost
	var from: Building = hearts[0]
	for h in hearts:
		if h.pos.distance_to(best.pos) < from.pos.distance_to(best.pos):
			from = h
	var u := w.spawn_unit(DB.ENEMY, "runner", w.nearest_free(from.pos + (best.pos - from.pos).normalized() * 4.0))
	u.carried_credits = best.cost
	u.give({k = "buy", c = best})
	var hoard_: Variant = loot_pile(best.pos)
	var back: Vector2 = hoard_.pos if hoard_ != null else from.pos
	u.give({k = "move", p = back}, true)
	runner = u
	w.message.emit("A Loot runner is off to buy a chest for the orcs", DB.ENEMY_COLOR)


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
	# from the third wave on, a few fast ones slip off to the Villagers it knows of, if those are somewhere else
	var side := goal
	var raiders := 0
	if wave_no >= 3:
		for t in memory.targets(true):
			if t.pos.distance_to(goal) > 12.0:
				side = t.pos
				raiders = n / 5
				break
	wave_sizes.append(0)
	raid = []
	for i in n:
		var to := goal
		if raiders > 0 and list[i].type in ["goblin", "vulture"]:
			raiders -= 1
			to = side
		elif memory.found():
			raid.append(list[i])
		list[i].give({k = "amove", p = to + Vector2(randf_range(-3, 3), randf_range(-3, 3))})
		list[i].home = to
		wave_sizes[-1] += list[i].worth()
	w.message.emit("The orcs are attacking", Color("ff6a5a"))
	Sfx.play("attack_horn")


## The middle of the announced attack while it is on its way, INF when there is none.
func front() -> Vector2:
	if w.puppet:
		return told
	raid = raid.filter(func(u): return Entity.ok(u) and u.order_kind() == "amove")
	if raid.is_empty():
		return Vector2.INF
	var sum := Vector2.ZERO
	for u in raid:
		sum += u.pos
	return sum / raid.size()


func pick_goal() -> Vector2:
	var spots := memory.targets()
	if spots.is_empty():
		return memory.blind_spot(Vector2(World.SIZE, World.SIZE) / 2)      # nothing found yet: go and look
	return spots[0].pos if randf() < 0.7 else spots[randi() % mini(spots.size(), 5)].pos


## Fast units go and look at the places the hive knows least about, and come back. They don't fight.
## Until the player is found up to three search at a time, each going round several places.
func _scout() -> void:
	var lost := not memory.found()
	scout_t = (SEARCH_GAP if lost else SCOUT_GAP) * Run.diff().lull
	var out := army().filter(func(u): return u.scouting and not u.orders.is_empty()).size()
	var list := army().filter(func(u): return u.orders.is_empty() and u.type in ["vulture", "goblin"])
	list.shuffle()
	for u in list.slice(0, maxi(0, (3 if lost else 1) - out)):
		var back: Vector2 = u.pos
		var at := back
		u.scouting = true
		for i in 5 if lost else 2:
			at = memory.blind_spot(at)
			u.give({k = "move", p = at}, i > 0)
		u.give({k = "move", p = back}, true)


## A few Goblins go for the Villagers long before the first wave: 1 on Calm, 2 on Standard, 3 on Brutal.
func _probe() -> void:
	var list := army().filter(func(u): return u.type == "goblin" and u.orders.is_empty())
	var rigs := memory.targets(true)
	var to: Vector2 = rigs[0].pos if not rigs.is_empty() else pick_goal()
	list.sort_custom(func(a, b): return a.pos.distance_to(to) < b.pos.distance_to(to))
	for u in list.slice(0, 1 + Run.difficulty):
		u.give({k = "amove", p = to})
		u.home = to
	w.message.emit("Goblins are poking around your base", Color("ff6a5a"))


## A Great hall below 85% health hatches a last guard, once.
func _last_stand(h: Entity) -> void:
	stood[h.get_instance_id()] = true
	var left: float = w.stage.get("stand", 0) * Run.diff().growth
	var first := "tusker"
	while left >= 1.0:
		var t := first if first != "" and left >= DB.UNITS[first].cost else pick_type()
		first = ""
		if DB.UNITS[t].cost > left:
			t = "goblin"
		left -= DB.UNITS[t].cost
		var u := w.spawn_unit(DB.ENEMY, t, w.nearest_free(h.pos + Vector2.from_angle(randf() * TAU) * (h.radius + 1.5)))
		u.home = h.pos
	w.message.emit("The Great hall sounds the alarm: the last guard drops its dinner", Color("ff6a5a"))
	Sfx.play("war_shout")


func on_hit(t: Entity) -> void:
	if t.type == "great_hall" and t.hp < t.max_hp * 0.85 and w.stage.has("stand") and not stood.has(t.get_instance_id()):
		_last_stand(t)


func wake_boss() -> void:
	var b := w.spawn_unit(DB.ENEMY, "boss", Vector2(98, 30))
	w.boss = b
	b.seen = true
	w.message.emit("The Walking Stronghold is on its feet", Color("ff3b4e"))
	Sfx.play("boss_wakes")
	w.boss_spawned.emit(b)
