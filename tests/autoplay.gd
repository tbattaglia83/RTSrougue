extends Node
## Headless bot that plays whole runs through the same calls the interface makes.
## It only knows what a player can see, and thinks twice a second.
## godot --headless --fixed-fps 30 res://tests/autoplay.tscn -- seed=1 diff=1 runs=1
## Options: greed=0.3 (share of mined ore sold for chests), hunt=0/1 (chase Couriers),
## mix=4 (army: 0 fixed, 1 Troopers, 2 Crawlers, 3 Gunships, 4 whatever the items favour),
## passive=1 (economy only: no army and no defences, to see what ignoring the hive costs),
## think=15 (physics steps between decisions: 90 is a slow beginner, 5 about three players),
## brave=1 (below 1 it attacks with a smaller army than it thinks it needs),
## players=1 (how many the hive thinks are playing), no=workshop,uplink (buildings the bot leaves out),
## stop=6 (last stage to play), v=1 (log every event), look=1 (also run the visuals).

const STALL := 1500.0         # a stage longer than this counts as a stall

var opt := {seed = 1, diff = 1, runs = 1, greed = 0.3, hunt = 1, stop = 6, v = 0, look = 0, mix = 4, passive = 0, think = 15, brave = 1.0, players = 1}
var w: World
var result := ""              # "", "next", "won", "lost"
var mode := "home"
var goal := Vector2.INF
var push_power := 0.0
var trained := {}             # units ordered this run, by type
var push_lost := 0            # buildings and Rigs lost when the push began
var rest_t := 0.0             # no pushing before this time, after a failed push
var last_ore := 0
var fund := 0.0               # mined ore set aside for chests
var buys := {}                # Chest -> Unit on its way
var alive := {}               # own entities, to count losses
var lost_units := 0
var lost_buildings := 0
var lost_workers := 0
var peak := 0.0
var pushes := 0
var watch := {}               # Unit -> [position, time] for the stuck check
var stuck_seen := {}
var stuck := 0
var scout_goal := Vector2.INF
var hive_shut := 0.0          # credits recovered from Couriers


var gifts := {}
var skip := []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2 and kv[0] in ["mine", "hive"]:
			gifts[kv[0]] = kv[1].split(",")        # item ids that a side starts the run with
		elif kv.size() == 2 and kv[0] == "no":
			skip = kv[1].split(",")
		elif kv.size() == 2 and opt.has(kv[0]):
			opt[kv[0]] = float(kv[1])
	for i in range(1, int(opt.players)):
		Run.players[i] = "Friend %d" % i
	var wins := 0
	for i in int(opt.runs):
		if await _play(int(opt.seed) + i):
			wins += 1
	print("TOTAL %d of %d runs won (difficulty %d, greed %.2f, hunt %d)" % [wins, opt.runs, opt.diff, opt.greed, opt.hunt])
	get_tree().quit()


func _play(s: int) -> bool:
	seed(s)
	Run.reset(int(opt.diff))
	for side in gifts:
		for id in gifts[side]:
			Run.add_item(id, side == "hive")
	trained = {}
	while true:
		await _stage(s)
		if result == "next" and Run.stage < int(opt.stop):
			Run.stage += 1
			continue
		print("RUN seed %d diff %d: %s at stage %d, %s, kills %d, items %s, hive %s" % [s, opt.diff, "WON" if result == "won" else result.to_upper(),
				Run.stage, _clock(Run.time), Run.kills, _bag(Run.items), str(_bag(Run.enemy_items)) + " " + str(Run.enemy_items) if opt.v else _bag(Run.enemy_items)])
		print("BUILD seed %d mix %d research %d shares %s trained %s items %s hive %s" % [s, opt.mix, Run.research.size(), str(_shares()), str(trained), str(Run.items), str(Run.enemy_items)])
		w.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		return result == "won"
	return false


## Loads and plays one stage. Same steps as load_stage() in main.gd.
func _stage(s: int) -> void:
	if is_instance_valid(w):
		w.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	w = World.new()
	add_child(w)
	if not opt.look:
		w.set_process(false)
	result = ""
	mode = "home"
	goal = Vector2.INF
	rest_t = 0.0
	fund = 0.0
	buys = {}
	alive = {}
	watch = {}
	lost_units = 0
	lost_workers = 0
	lost_buildings = 0
	peak = 0.0
	pushes = 0
	stuck = 0
	hive_shut = 0.0
	scout_goal = Vector2.INF
	last_ore = Run.ore
	w.stage_done.connect(func(): result = "next")
	w.run_over.connect(func(won): result = "won" if won else "lost")
	w.message.connect(func(t, _c):
		if t.begins_with("Courier down"):
			hive_shut += 1
		if opt.v:
			print("  [%s] %s" % [_clock(w.time), t]))
	var own0 := Run.chests
	var foe0 := Run.enemy_chests
	var kills0 := Run.kills
	var cleared_at := 0.0
	var before := _army_text() if Run.stage > 1 else ""
	var n := 0
	while result == "":
		await get_tree().physics_frame
		n += 1
		if n % int(opt.think) == 0 and result == "":
			_count_losses()
			if w.phase == World.Phase.PLAY:
				_think()
			elif w.phase == World.Phase.CLEARED:
				if cleared_at == 0.0:
					cleared_at = w.time
					before = _army_text()
				_leave(w.time - cleared_at)
			if opt.v and n % 900 == 0:
				_debug()
			if w.time > STALL:
				result = "stall"
	if cleared_at == 0.0:
		cleared_at = w.time
	print("s%d stage %d %-6s fight %s total %s | army %s peak %d | lost %d units %d rigs %d bld | chests me %d hive %d couriers killed %d | waves %d %s pushes %d kills %d | ore %d flux %d $%d stuck %d%s" % [
			s, Run.stage, result, _clock(cleared_at), _clock(w.time), before if before != "" else "none", peak, lost_units, lost_workers, lost_buildings,
			Run.chests - own0, Run.enemy_chests - foe0, hive_shut, w.ai.wave_no, str(w.ai.wave_sizes), pushes, Run.kills - kills0, Run.ore, Run.flux, Run.credits, stuck,
			(" | boss %d%%" % (100.0 * w.boss.hp / w.boss.max_hp)) if Entity.ok(w.boss) else ""])


func _clock(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _bag(b: Dictionary) -> String:
	var n := 0
	for k in b:
		n += b[k]
	return str(n)


func _army_text() -> String:
	var c := {}
	for u in w.mine():
		if not u.is_building:
			c[u.type] = c.get(u.type, 0) + 1
	var out := []
	for k in ["worker", "trooper", "mender", "crawler", "gunship"]:
		out.append(str(c.get(k, 0)))
	return "/".join(out)


func _debug() -> void:
	var o := w.objectives_left()
	print("  [%s] %s power %.0f need %.0f army %s sup %d/%d ore %d flux %d $%d price %.2f | hive army %d money %.0f growth %.1f hearts %d pits %d" % [_clock(w.time), mode,
			_power(army()), _need(), _army_text(), w.supply_used(), w.supply_cap(), Run.ore, Run.flux, Run.credits, Run.market.ore,
			w.ai.army().size(), w.ai.money, w.ai.growth, o.heart, o.spawner])


func _count_losses() -> void:
	var now := {}
	for e in w.mine():
		now[e.get_instance_id()] = "b" if e.is_building else ("w" if e.is_worker() else "u")
	for id in alive:
		if not now.has(id):
			match alive[id]:
				"b": lost_buildings += 1
				"w": lost_workers += 1
				"u": lost_units += 1
	alive = now
	# anything that has been walking for 20 s without getting anywhere
	for e in w.ents:
		if e.is_building or not (e.order_kind() in ["move", "amove", "buy"]) or e.sieged:
			watch.erase(e)
			continue
		if not watch.has(e) or watch[e][0].distance_to(e.pos) > 1.2 or e.target != null or e.type == "boss":
			watch[e] = [e.pos, w.time]
		elif w.time - watch[e][1] > 20.0 and not stuck_seen.has(e.get_instance_id()):
			stuck_seen[e.get_instance_id()] = true
			stuck += 1
			if opt.v:
				print("  STUCK stage %d [%s] %s team %d at %s order %s solid %s" % [Run.stage, _clock(w.time), e.type, e.team, e.pos, e.orders[0], w.solid(e.pos)])
	for e in watch.keys():
		if not is_instance_valid(e) or e.dead:
			watch.erase(e)


# ------------------------------------------------------------------- helpers
func army() -> Array:
	return w.mine().filter(func(e): return not e.is_building and not e.is_worker())


func _items() -> int:
	var n := 0
	for k in Run.items:
		n += Run.items[k] * (1 + DB.ITEMS[k].tier)
	return n


func _power(list: Array) -> float:
	var p := 0.0
	for u in list:
		p += u.d.get("supply", 1) * (0.4 + 0.6 * u.hp / u.max_hp)
	return p * (1.0 + 0.04 * _items())


## What this bot thinks it takes to beat the hive of this stage.
func _need() -> float:
	return (w.ai.cap() * 0.95 + w.stage.spines * 2.5) * 0.8 * opt.brave * pow(Run.enemy_hp_mult() * Run.enemy_dmg_mult(), 0.4)


func _foe_power(p: Vector2, r: float) -> float:
	var s := 0.0
	for e in w.foes_in(p, r, DB.PLAYER):
		s += (e.d.get("cost", 0) if not e.is_building else (3.0 if e.type == "spine" else 0.0))
	return s


func _send(list: Array, at: Vector2, kind := "amove") -> void:
	for u in list:
		if u.order_kind() == "buy":
			continue
		if u.sieged:
			if kind == "move" or w.foes_in(u.pos, 15.0, DB.PLAYER).is_empty():
				u.use_ability()
			else:
				continue
		if not u.orders.is_empty() and u.orders[0].k == kind and u.orders[0].p.distance_to(at) < 7.0:
			continue
		if u.orders.is_empty() and u.pos.distance_to(at) < 7.0:
			continue
		if u.target != null and kind == "amove":
			continue
		u.give({k = kind, p = at + Vector2(randf_range(-3, 3), randf_range(-3, 3))})


# ------------------------------------------------------------------ thinking
func _think() -> void:
	fund += maxf(0.0, Run.ore - last_ore) * opt.greed
	_workers()
	_build()
	_train()
	_market()
	_chests(false)
	_fight()
	_abilities()
	last_ore = Run.ore


func _workers() -> void:
	var rigs := w.mine("worker")
	var want_flux := 0
	if w.has_ready("barracks"):
		want_flux = clampi(int(rigs.size() * (0.27 if _heavy() < 0.5 else 0.42)), 0, 6 if _heavy() < 0.5 else 9)
	var on_flux := 0
	for r in rigs:
		if r.order_kind() == "gather" and r.orders[0].kind == "flux":
			on_flux += 1
	for r in rigs:
		if r.orders.is_empty():
			var core := w.main_core()
			var n := w.nearest_node(core.pos, "ore", 24.0)
			if n == null:
				n = w.nearest_node(core.pos, "ore", 60.0)
			if n:
				r.give({k = "gather", n = n, kind = "ore", at = n.pos})
		elif on_flux < want_flux and r.order_kind() == "gather" and r.orders[0].kind == "ore" and r.cargo == 0:
			var f := w.nearest_node(w.main_core().pos, "flux", 24.0)
			if f:
				r.give({k = "gather", n = f, kind = "flux", at = f.pos})
				on_flux += 1
	# repairs, one or two Rigs at a time, only when it is quiet
	if w.time - w.under_attack_t > 6.0:
		for b in w.mine():
			if b.is_building and b.hp < b.max_hp * 0.7 and b.progress >= 1.0 and rigs.filter(func(r): return r.order_kind() == "build").size() < 2:
				var r: Variant = _free_rig(b.pos)
				if r:
					r.give({k = "build", b = b})
	# half-built things whose builder died
	for b in w.mine():
		if b.is_building and b.progress < 1.0 and not rigs.any(func(r): return r.orders.any(func(o): return o.k == "build" and o.b == b)):
			var r: Variant = _free_rig(b.pos)
			if r:
				r.give({k = "build", b = b})


func _free_rig(at: Vector2) -> Variant:
	var best: Variant = null
	for r in w.mine("worker"):
		if r.order_kind() == "gather" and r.orders[0].kind == "ore" and (best == null or r.pos.distance_to(at) < best.pos.distance_to(at)):
			best = r
	return best


## Leaves a one-cell lane around everything, like a person would.
func _spot(type: String, around: Vector2) -> Vector2:
	var s: int = DB.BUILDINGS[type].size
	for i in 60:
		var p := w.snap(type, around + Vector2.from_angle(randf() * TAU) * randf_range(0, 5.0 + i * 0.2))
		if not w.can_place(type, p):
			continue
		var c := Vector2i((p - Vector2.ONE * s * 0.5).round())
		var ok := true
		for x in range(-1, s + 1):
			for y in range(-1, s + 1):
				if w.grid.is_point_solid(c + Vector2i(x, y)):
					ok = false
		if ok:
			return p
	return Vector2.INF


func _build() -> void:
	if opt.passive and w.supply_used() + 3 < w.supply_cap():
		return
	var have := {}
	var pending := 0
	for b in w.mine():
		if b.is_building:
			have[b.type] = have.get(b.type, 0) + 1
			if b.progress < 1.0:
				pending += 1
				if b.type == "habitat":
					have["new_habitat"] = have.get("new_habitat", 0) + 1
	var rigs := w.mine("worker").size()
	var used := w.supply_used()
	var cap := w.supply_cap()
	var makers: int = have.get("barracks", 0) + have.get("foundry", 0) + have.get("airfield", 0)
	var type := ""
	var t := Run.time
	var heavy := _heavy()
	if used + 3 + makers * 2 >= cap + 8 * int(have.get("new_habitat", 0)) and cap < 150:
		type = "habitat"
	elif pending >= 2:
		return
	elif not have.has("barracks") and rigs >= 8:
		type = "barracks"
	elif have.get("barracks", 0) < 2 and rigs >= 11 and t > 110 and (heavy < 0.6 or have.has("foundry")):
		type = "barracks"
	elif have.get("turret", 0) < 1 and t > 100:
		type = "turret"
	elif not have.has("foundry") and w.has_ready("barracks") and rigs >= 13 and t > 170:
		type = "foundry"
	elif heavy > 0.5 and have.get("foundry", 0) < 2 + int(Run.stage >= 2) + int(Run.stage >= 3) and t > 240:
		type = "foundry"
	elif have.get("barracks", 0) < 3 and heavy < 0.6 and rigs >= 15 and t > 330:
		type = "barracks"
	elif have.get("turret", 0) < 1 + int(Run.stage * 1.5) and t > 240:
		type = "turret"
	elif have.get("foundry", 0) < 2 and Run.stage >= 2 and t > 480:
		type = "foundry"
	elif have.get("foundry", 0) < 3 and Run.stage >= 4:
		type = "foundry"
	elif Run.ore > 900:     # a full bank wins nothing: more production, more Sentries
		if have.get("barracks", 0) < 6 and have.get("barracks", 0) <= 2 * have.get("foundry", 0):
			type = "barracks"
		elif have.get("foundry", 0) < 4 and Run.flux > 150:
			type = "foundry"
		elif have.get("turret", 0) < 4 + 2 * Run.stage:
			type = "turret"
	if type == "":
		type = _extra_building(have, t)
	if type == "" or Run.ore < DB.BUILDINGS[type].ore or Run.flux < DB.BUILDINGS[type].flux:
		return
	var front := World.START + Vector2(11, -10)
	var at := _spot(type, front if type in ["turret", "mortar"] else World.START + [Vector2(9, 5), Vector2(3, -12), Vector2(12, -4), Vector2(1, 13)].pick_random())
	if at == Vector2.INF:
		return
	var r: Variant = _free_rig(at)
	if r:
		w.order_building(type, at, [r])


## The newer buildings, once the basics stand: one of each, and more Mortars later on.
func _extra_building(have: Dictionary, t: float) -> String:
	if not w.has_ready("barracks"):
		return ""
	for x in [["uplink", 1, 140], ["workshop", 1, 200], ["airfield", 2 if opt.mix > 0 and Run.stage > 1 and _shares().gunship > 0.3 else 1, 280], ["mortar", int(Run.stage / 2.0), 300]]:
		if not x[0] in skip and have.get(x[0], 0) < x[1] and t > x[2]:
			return x[0]
	return ""


func _research(b: Building) -> void:
	if Run.ore < 300 or Run.flux < 120 or not b.queue.is_empty():
		return
	# what the army is made of comes first
	var s := _shares()
	var worth := {trooper_arms = s.trooper, infantry_armour = s.trooper * 0.8, crawler_arms = s.crawler, gunship_arms = s.gunship,
			vehicle_armour = (s.crawler + s.gunship) * 0.7, defence_arms = 0.15}
	var lines := worth.keys()
	lines.sort_custom(func(a, b): return worth[a] / (1 + Run.level(a)) > worth[b] / (1 + Run.level(b)))
	for line in lines:
		var id := w.next_research(line)
		if id != "" and DB.info(id).level <= Run.stage and Run.can_afford(DB.info(id)):
			b.train(id)
			return


func _train() -> void:
	var rigs := w.mine("worker").size()
	var types := {}
	for u in army():
		types[u.type] = types.get(u.type, 0) + 1
	var want_rigs: int = [16, 20, 22, 22, 22, 22][Run.stage - 1]
	var saving := (not w.has_ready("barracks") and w.mine("barracks").is_empty() and rigs >= 8)
	for b in w.mine():
		if not b.is_building or not b.ready_to_use() or not b.d.has("trains"):
			continue
		if b.type == "core":
			if rigs + b.queue.size() < want_rigs and b.queue.size() < 2 and not (saving and Run.ore < 190):
				b.train("worker")
			continue
		if b.type == "workshop":
			_research(b)
			continue
		if opt.passive:
			continue
		if b.rally == Vector2.INF:
			b.rally = _home()
		if saving or b.queue.size() >= 2:
			continue
		var pick := ""
		if b.type == "barracks":
			var menders: int = types.get("mender", 0)
			var line: int = types.get("trooper", 0) + (2 * (types.get("crawler", 0) + types.get("gunship", 0)) if opt.mix > 0 else 0)
			pick = "mender" if menders < 8 and menders * 6 < line and Run.flux >= 25 else "trooper"
			# leave ore for the machines when those are the plan
			if pick == "trooper" and opt.mix > 0 and Run.ore < 400 and types.get("trooper", 0) >= 6 and _behind(types) != "trooper" and w.has_ready("foundry") and Run.flux >= 75:
				continue
		elif opt.mix > 0:
			pick = "crawler" if b.type == "foundry" else "gunship"
			# the other kind of machine first, unless there is plenty
			if _behind(types, true) != pick and w.has_ready("airfield" if b.type == "foundry" else "foundry") and Run.ore < 500:
				continue
		else:
			pick = "crawler" if b.type == "foundry" else "gunship"
		if b.train(pick) == "":
			trained[pick] = trained.get(pick, 0) + 1


## Which unit an item speaks for, by the kind it names.
const KIND_UNITS := {light = "trooper", heavy = "crawler", flyer = "gunship"}


## How much of the army's supply each fighting unit should be.
func _shares() -> Dictionary:
	match int(opt.mix):
		1: return {trooper = 0.9, crawler = 0.05, gunship = 0.05}
		2: return {trooper = 0.25, crawler = 0.7, gunship = 0.05}
		3: return {trooper = 0.25, crawler = 0.05, gunship = 0.7}
	var s := {trooper = 3.0, crawler = 1.5, gunship = 1.0}
	for id in Run.items:
		for r in DB.ITEMS[id].get("roles", []):
			if KIND_UNITS.has(r):
				s[KIND_UNITS[r]] += Run.items[id] * [1.0, 1.6, 2.5][DB.ITEMS[id].tier]
	var sum: float = s.trooper + s.crawler + s.gunship
	for k in s:
		s[k] = snappedf(s[k] / sum, 0.01)
	return s


func _heavy() -> float:
	return 0.35 if opt.mix == 0 else 1.0 - _shares().trooper


## The unit furthest below its share.
func _behind(types: Dictionary, machines := false) -> String:
	var s := _shares()
	var best := ""
	for k in s:
		if machines and k == "trooper":
			continue
		if best == "" or types.get(k, 0) * DB.UNITS[k].supply / s[k] < types.get(best, 0) * DB.UNITS[best].supply / s[best]:
			best = k
	return best


func _home() -> Vector2:
	return World.START + Vector2(10, -8)


func _market() -> void:
	if Run.ore < 100 and Run.credits > 60 and w.nearest_node(World.START, "ore", 26.0) == null:
		Run.buy_ore(100)
	# the share meant for chests first, then whatever is lying around
	# no point in more credits than the chests seen so far cost
	var dear := 120
	for c in w.chests:
		if c.known:
			dear = maxi(dear, c.cost + 40)
	if Run.credits > dear:
		fund = 0.0
	while fund >= 50.0 and Run.ore >= 90 and Run.market.ore > 0.72 and not w.chests.is_empty():
		Run.sell("ore", 50)
		fund -= 50.0
	if Run.ore > 550 and Run.market.ore > 0.6:
		Run.sell("ore", 100)
	if Run.flux > 260 and Run.market.flux > 0.6:
		Run.sell("flux", 50)


func _chests(rush: bool) -> void:
	for c in buys.keys():
		if not is_instance_valid(c) or c.opened or not Entity.ok(buys[c]) or buys[c].order_kind() != "buy":
			buys.erase(c)
	var spend := Run.credits
	for c in buys:
		spend -= c.cost
	if buys.size() >= (6 if rush else 2):
		return
	var men := army().filter(func(u): return u.type != "crawler" and u.order_kind() != "buy" and u.hp > u.max_hp * 0.5)
	if men.is_empty():
		return
	var list := w.chests.filter(func(c): return c.known and not buys.has(c))
	list.sort_custom(func(a, b): return a.pos.distance_to(World.START) < b.pos.distance_to(World.START))
	for c in list:
		if c.cost > spend or men.is_empty():
			continue
		if not rush and (mode in ["defend", "retreat"] or _foe_power(c.pos, 11.0) > 0 or _near_hive(c.pos, 16.0)):
			continue
		var best: Unit = men[0]
		for u in men:
			if u.pos.distance_to(c.pos) < best.pos.distance_to(c.pos):
				best = u
		if not rush and mode == "push" and best.pos.distance_to(c.pos) > 30.0:
			continue
		best.give({k = "buy", c = c})
		men.erase(best)
		buys[c] = best
		spend -= c.cost
		if buys.size() >= (6 if rush else 2):
			return


func _near_hive(p: Vector2, r: float) -> bool:
	return w.ents.any(func(e): return e.team == DB.ENEMY and e.is_building and e.seen and e.pos.distance_to(p) < r)


func _centre(list: Array) -> Vector2:
	var c := Vector2.ZERO
	for u in list:
		c += u.pos
	return c / maxi(1, list.size())


func _fight() -> void:
	var men := army().filter(func(u): return u.order_kind() != "buy")
	var p := _power(men)
	peak = maxf(peak, p)
	# is something hitting the base?
	var threat: Variant = null
	var td := INF
	for e in w.ents:
		if e.team == DB.ENEMY and not e.is_building and e.seen and (e.d.get("cost", 1) > 0 or e.type == "boss"):
			for b in [w.main_core(), e]:
				if b and b.team == DB.PLAYER and e.pos.distance_to(b.pos) < (26.0 if e.type != "boss" else 40.0) and e.pos.distance_to(b.pos) < td:
					td = e.pos.distance_to(b.pos)
					threat = e
	if Run.is_boss_stage():
		_send(men, threat.pos if threat else _home())
		return
	var hurt := w.time - w.under_attack_t < 3.0
	if threat and (mode != "push" or _foe_power(threat.pos, 14.0) > 0.25 * _need() or _centre(men).distance_to(World.START) < 45.0
			or lost_buildings + lost_workers >= push_lost + 3):
		if mode != "defend" and opt.v:
			print("  [%s] defending" % _clock(w.time))
		mode = "defend"
		_send(men, threat.pos)
		return
	if threat:     # pushing: whoever is still near home deals with it
		var near := men.filter(func(u): return u.pos.distance_to(World.START) < 40.0)
		_send(near, threat.pos)
		men = men.filter(func(u): return not near.has(u))
	if mode == "defend":
		mode = "home"
	if hurt and mode != "push":
		_send(men, w.under_attack_pos)
		return
	var ready := p >= _need() or (w.time > 420.0 and p >= _need() * 0.7) or (w.supply_used() > 138 and w.time > 300.0)
	match mode:
		"home":
			if ready and w.time > rest_t and w.ai.wave_t > 35.0:
				mode = "push"
				push_power = p
				push_lost = lost_buildings + lost_workers
				pushes += 1
				if opt.v:
					print("  [%s] push with %.0f" % [_clock(w.time), p])
			elif opt.hunt and _hunt(men):
				pass
			elif not _loot(men, p):
				_send(men, _home())
				_scout(men)
		"push":
			var c := _centre(men)
			if p < push_power * 0.4 and _foe_power(c, 16.0) > p * 0.7:
				mode = "retreat"
				rest_t = w.time + 70.0
				_send(men, _home(), "move")
				return
			_advance(men, _objective())
		"retreat":
			_send(men, _home(), "move")
			if _centre(men).distance_to(_home()) < 12.0 or men.is_empty():
				mode = "home"


func _advance(men: Array, to: Vector2) -> void:
	if men.is_empty():
		mode = "home"
		return
	var c := _centre(men)
	var close := men.filter(func(u): return u.pos.distance_to(c) < 13.0).size()
	# wait for the slow ones, unless already fighting
	if close < men.size() * 0.65 and w.foes_in(c, 13.0, DB.PLAYER).is_empty():
		_send(men, w.nearest_free(c))
	else:
		_send(men, to)


## Nearest hive building seen so far, or a place that has not been looked at yet.
func _objective() -> Vector2:
	var c := _centre(army())
	var best := Vector2.INF
	for e in w.ents:
		if e.team == DB.ENEMY and e.is_building and e.seen:
			var s: float = e.pos.distance_to(c)
			if best == Vector2.INF or s < best.distance_to(c):
				best = e.pos
	if best != Vector2.INF:
		return best
	return _unexplored(c, false)


func _unexplored(from: Vector2, near_home: bool) -> Vector2:
	var best := Vector2.INF
	var bs := INF
	for x in range(10, 122, 9):
		for y in range(10, 122, 9):
			var p := Vector2(x, y)
			if w.explored(p) or w.solid(p):
				continue
			var s := from.distance_to(p) + (p.distance_to(World.START) * 0.6 if near_home else 0.0)
			if near_home and _near_hive(p, 20.0):
				continue
			if s < bs:
				bs = s
				best = p
	return best if best != Vector2.INF else Vector2(64, 64)


## One Trooper walks the map looking for chests while the rest stay home.
func _scout(men: Array) -> void:
	if men.size() < 4 or w.time < 80.0:
		return
	var s: Unit = null
	for u in men:
		if u.type == "gunship" or (u.type == "trooper" and s == null):
			s = u
	if s == null:
		return
	if scout_goal == Vector2.INF or w.explored(scout_goal):
		scout_goal = _unexplored(s.pos, true)
	if _foe_power(s.pos, 11.0) > 2.0:
		s.give({k = "move", p = _home()})
	elif s.order_kind() != "move":
		s.give({k = "move", p = scout_goal})


## Takes the army to a guarded chest it can pay for.
func _loot(men: Array, p: float) -> bool:
	if p < 9.0 + 3.0 * Run.stage or w.ai.wave_t < 25.0:
		return false
	for c in w.chests:
		if c.known and c.cost <= Run.credits and not buys.has(c) and not _near_hive(c.pos, 15.0) and _foe_power(c.pos, 11.0) > 0 and _foe_power(c.pos, 11.0) < p * 0.7:
			_advance(men, c.pos)
			return true
	return false


func _hunt(men: Array) -> bool:
	for e in w.ents:
		if e.type == "courier" and e.team == DB.ENEMY and e.seen and not _near_hive(e.pos, 12.0):
			var near := men.filter(func(u): return u.pos.distance_to(e.pos) < 45.0 and u.type != "mender" and u.type != "crawler")
			near.sort_custom(func(a, b): return a.pos.distance_to(e.pos) < b.pos.distance_to(e.pos))
			near = near.slice(0, 7)
			if near.size() < 3:
				return false
			for u in near:
				if u.order_kind() != "attack":
					u.give({k = "attack", t = e})
			return true
	return false


func _abilities() -> void:
	for u in army():
		if u.ability_cd > 0 or randf() < 0.45:      # people don't hit every button
			continue
		match u.type:
			"trooper":
				if u.target != null and Entity.ok(u.target) and u.hp > u.max_hp * 0.65 and u.dist_to(u.target) < 7.0 and _foe_power(u.pos, 9.0) >= 3.0:
					u.use_ability()
			"mender":
				if w.near(u.pos, 6.0).filter(func(e): return e.team == DB.PLAYER and not e.is_building and e.hp < e.max_hp * 0.8 and w.time - e.last_hit < 2.0).size() >= 2:
					u.use_ability()
			"gunship":
				if w.foes_in(u.pos, 10.0, DB.PLAYER).size() >= 2:
					u.use_ability()
			"crawler":
				var foes: Array = w.foes_in(u.pos, 12.0, DB.PLAYER).filter(func(e): return not e.air)
				if u.sieged:
					if w.foes_in(u.pos, 14.0, DB.PLAYER).is_empty() and mode in ["push", "home", "retreat"]:
						u.use_ability()
				elif not foes.is_empty() and mode != "retreat" and (_foe_power(u.pos, 13.0) >= 4.0 or foes.any(func(e): return e.is_building)):
					u.use_ability()


## The hive is dead: sell up, grab what can be afforded, and go.
func _leave(since: float) -> void:
	if since < 60.0 and not w.chests.is_empty():
		while Run.ore > 450 and Run.market.ore > 0.45:
			Run.sell("ore", 50)
		while Run.flux > 250 and Run.market.flux > 0.45:
			Run.sell("flux", 50)
		_chests(true)
		if not buys.is_empty() or since < 3.0:
			return
	w.lift_off()
