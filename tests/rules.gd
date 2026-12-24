extends Node
## Proves that the rules do what db.gd says. PASS/FAIL per case, exit code 1 on failure.
## godot --headless --fixed-fps 30 res://tests/rules.tscn [-- items hive abilities economy chests stages maps paths perf fights]
## Numbers come from DB and from the item descriptions, so tuning the game does not break this.

const C := Vector2(64, 64)
const DT := 1.0 / 30.0

var w: World
var passed := 0
var failed: Array = []
var errors := ErrorLog.new()


class ErrorLog extends Logger:
	var list: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			list.append("%s:%d %s: %s %s" % [file, line, function, code, rationale])


## Stands still, never dies, and writes down every hit it takes.
class Dummy extends Unit:
	var hits: Array = []
	var log_hp := 0.0
	func prepare(r := 0.0) -> void:
		st = st.duplicate()
		st.merge({dmg = 0.0, armor = 0, regen = 0.0, speed = 0.0}, true)
		max_hp = 1e7
		hp = max_hp
		log_hp = hp
		if r > 0:
			radius = r
	func refresh_stats() -> void:
		pass
	func alert(_f: Entity) -> void:
		pass
	func tick(_dt: float) -> void:
		prev = pos
	func hit_flash() -> void:
		hits.append(log_hp - hp)
		log_hp = hp


func _ready() -> void:
	OS.add_logger(errors)
	seed(7)
	var only := OS.get_cmdline_user_args()
	for s in ["items", "hive", "abilities", "economy", "chests", "stages", "maps", "paths", "perf", "fights"]:
		if only.is_empty() or s in only:
			print("== ", s)
			var before := errors.list.size()
			await call("_" + s)
			var fresh := errors.list.slice(before)
			ok("%s: no script errors" % s, fresh.is_empty(), "%d errors, first: %s" % [fresh.size(), fresh[0] if fresh else ""])
	print("\n%d passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  FAIL ", f)
	close()
	get_tree().quit(1 if failed else 0)


# ------------------------------------------------------------------- helpers
func ok(what: String, good: bool, detail := "") -> void:
	if good:
		passed += 1
	else:
		failed.append(what + ("  (" + detail + ")" if detail else ""))
	print("PASS  " if good else "FAIL  ", what, "  (" + detail + ")" if detail else "")


func near(what: String, got: float, want: float, tol := 0.01) -> void:
	ok(what, absf(got - want) <= maxf(absf(want) * tol, 0.0001), "got %.3f, want %.3f" % [got, want])


## The i-th number in a description.
func num(text: String, i := 0) -> float:
	var r := RegEx.create_from_string("\\d+(\\.\\d+)?")
	return float(r.search_all(text)[i].get_string())


func inum(id: String, i := 0) -> float:
	return num(DB.item(id).desc, i)


func close() -> void:
	if is_instance_valid(w):
		w.free()
	w = null


func run(sec: float) -> void:
	var until := w.time + sec - 0.001
	while w.time < until:
		await get_tree().physics_frame


func until(cond: Callable, limit: float) -> bool:
	var end := w.time + limit
	while w.time < end:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


## An open map with only the first Core on it, a passive hive, and these items.
func arena(items := {}, hive := {}, stage := 1) -> void:
	close()
	Run.reset(1)
	Run.stage = stage
	Run.items = items.duplicate()
	Run.enemy_items = hive.duplicate()
	w = World.new()
	add_child(w)
	w.phase_t = 0.0
	await until(func(): return w.phase == World.Phase.PLAY, 1.0)
	for e in w.ents.duplicate():
		if e.team == DB.ENEMY or not e.is_building:
			w._forget(e)
			e.queue_free()
	for c in w.chests:
		c.queue_free()
	w.chests.clear()
	for n in w.nodes.duplicate():
		if n.pos.distance_to(World.START) > 14:
			w.nodes.erase(n)
			n.queue_free()
	w.grid.fill_solid_region(Rect2i(4, 4, 120, 120), false)
	w.blocked_build.clear()
	for n in w.nodes:
		w.block_building_near(n)
		w.block_disc(n.pos, 0.95)
	for e in w.ents:
		w.set_cells(e.cell, e.size, true)
	w.reveal_all()
	w.stage = w.stage.duplicate()
	w.stage.merge({rate = 0.0, gatherers = 0}, true)
	w.ai.wave_t = 1e9
	w.ai.courier_t = 1e9
	w.ai.growth = 0.0
	w.ai.money = 0.0
	Run.ore = 5000
	Run.flux = 5000
	Run.credits = 0


func unit(type: String, at := C, team := DB.PLAYER) -> Unit:
	return w.spawn_unit(team, type, at)


func dummy(at: Vector2, team := DB.ENEMY, r := 0.0, type := "gatherer") -> Dummy:
	var u := Dummy.new()
	w.add_child(u)
	u.setup(w, team, type, at)
	w.ents.append(u)
	u.prepare(r)
	return u


func alive(type: String, team := DB.ENEMY) -> Array:
	return w.ents.filter(func(e): return e.type == type and e.team == team)


## Straight-line speed in units per second.
func pace(u: Unit) -> float:
	u.give({k = "move", p = u.pos + Vector2(40, 0)})
	await run(0.5)
	var a := u.pos.x
	var t := w.time
	await run(2.0)
	return (u.pos.x - a) / (w.time - t)


## Hits per second on a dummy placed just inside range.
func fire_rate(a: Entity, sec := 20.0) -> float:
	var t := dummy(a.pos + Vector2(a.radius + 1.0 if a.d.range < 2 else 4.0, 0), 1 - a.team)
	await until(func(): return not t.hits.is_empty(), 5.0)
	t.hits.clear()
	await run(sec)
	return t.hits.size() / sec


# -------------------------------------------------------------- player items
func _items() -> void:
	var U := DB.UNITS
	for n in [1, 3]:
		var x := " x%d" % n
		await arena({hollow_rounds = n})
		var a: Entity = unit("trooper")
		var t := dummy(C + Vector2(4, 0))
		await until(func(): return t.hits.size() > 2, 6.0)
		near("Hollow Rounds damage" + x, t.hits[0], U.trooper.dmg * (1 + inum("hollow_rounds") / 100 * n))

		await arena({caffeine = n})
		a = unit("trooper")
		a.use_ability()
		near("Caffeine Drip health cost" + x, a.max_hp - a.hp, maxf(0, num(DB.ABILITIES.overdrive.desc) - inum("caffeine", 1) * n))
		near("Caffeine Drip duration" + x, a.drive_t, num(DB.ABILITIES.overdrive.desc, 3) + inum("caffeine") * n)

		await arena({servo_boots = n})
		near("Servo Boots ground speed" + x, await pace(unit("trooper")), U.trooper.speed * (1 + inum("servo_boots") / 100 * n), 0.02)
		near("Servo Boots leave air units alone" + x, await pace(unit("gunship")), U.gunship.speed, 0.02)

		await arena({titan_picks = n})
		a = unit("worker", World.START + Vector2(-4, 4))
		w._send_mining(a)
		await until(func(): return a.cargo > 0, 20.0)
		near("Titanium Picks carry" + x, a.cargo, 5 + inum("titan_picks") * n)

		await arena({dressing = n})
		for type in ["worker", "gunship"]:
			a = unit(type, C + Vector2(0, 8 if type == "worker" else 0))
			a.hp = 5
			var t0 := w.time
			await run(5.0)
			near("Field Dressing on %s" % type + x, (a.hp - 5) / (w.time - t0), inum("dressing") * n, 0.03)

		await arena({plating = n})
		a = unit("crawler")
		near("Reactive Plating health" + x, a.max_hp, U.crawler.hp * (1 + inum("plating") / 100 * n))
		w.hit(a, 40.0, null)
		near("Reactive Plating armour" + x, a.max_hp - a.hp, 40 - U.crawler.armor - inum("plating", 1) * n)

		await arena({lucky_coin = n})
		w.kill(unit("skitter", C, DB.ENEMY), null)
		near("Lucky Coin" + x, Run.credits, inum("lucky_coin") * n)
		w.place_building(DB.ENEMY, "heart", Vector2(90.5, 40.5))
		w.kill(w.place_building(DB.ENEMY, "spine", Vector2(80, 40)), null)
		near("Lucky Coin pays for buildings" + x, Run.credits, inum("lucky_coin") * n * 2)

		await arena({turbine = n})
		var core := w.main_core()
		core.train("worker")
		var t1 := w.time
		await until(func(): return core.queue.is_empty(), 30.0)
		near("Spare Turbine" + x, w.time - t1, U.worker.time * pow(1 - inum("turbine") / 100, n), 0.02)

		await arena({gyro_mount = n})
		a = w.place_building(DB.PLAYER, "turret", C)
		near("Gyro Mount health" + x, a.max_hp, DB.BUILDINGS.turret.hp * (1 + inum("gyro_mount", 1) / 100 * n))
		near("Gyro Mount rate" + x, await fire_rate(a), (1 + inum("gyro_mount") / 100 * n) / DB.BUILDINGS.turret.rate, 0.04)

		await arena({scope = n})
		a = unit("trooper")
		t = dummy(C + Vector2(20, 0))
		for i in 6000:
			w.hit(t, 10.0, a)
		near("Glass Scope chance" + x, t.hits.filter(func(h): return h > 15).size() / 6000.0, inum("scope") / 100 * n, 0.12)
		near("Glass Scope doubles damage" + x, t.hits.max(), 20.0)

		await arena({arc_coil = n})
		a = unit("trooper")
		var others := []
		for i in 5:
			others.append(dummy(C + Vector2(5 + i * 0.7, 2)))
		t = dummy(C + Vector2(5, 0))
		await run(0.3)
		a.set_physics_process(false)
		w.phase = World.Phase.PLAY
		for d in others:
			d.hits.clear()
		t.hits.clear()
		var most := 0
		var chains := 0
		for i in 3000:
			var b: int = others.reduce(func(s, d): return s + d.hits.size(), 0)
			w.attack(a, t)
			var got: int = others.reduce(func(s, d): return s + d.hits.size(), 0) - b
			most = maxi(most, got)
			chains += 1 if got > 0 else 0
		near("Arc Coil chance" + x, chains / 3000.0, inum("arc_coil") / 100 * n, 0.15)
		near("Arc Coil targets" + x, most, inum("arc_coil", 1))
		near("Arc Coil never hits the main target twice" + x, t.hits.size(), 3000)

		await arena({cluster = n})
		a = unit("crawler")
		t = dummy(C + Vector2(7.5, 0), DB.ENEMY, 3.0)
		await until(func(): return not t.hits.is_empty(), 8.0)
		near("Cluster Shells bomblets" + x, t.hits.size() - 1, inum("cluster") * n)

		await arena({afterburner = n})
		a = unit("gunship")
		near("Afterburner speed" + x, await pace(a), U.gunship.speed * (1 + inum("afterburner") / 100 * n), 0.02)
		t = dummy(a.pos + Vector2(10, 0))
		await run(0.3)
		a.use_ability()
		near("Afterburner rockets" + x, w.projectiles.size(), num(DB.ABILITIES.barrage.desc) + inum("afterburner", 1) * n)

		await arena({emitter = n})
		a = unit("mender")
		t = dummy(C + Vector2(2, 0), DB.PLAYER)
		t.hp = 1000
		await until(func(): return t.hp > 1000, 3.0)
		near("Overcharged Emitter heal" + x, t.hp - 1000, U.mender.heal * (1 + inum("emitter") / 100 * n))
		a.use_ability()
		near("Overcharged Emitter shield" + x, t.shield, num(DB.ABILITIES.pulse.desc) + inum("emitter", 1) * n)

		await arena({capacitor = n})
		dummy(C + Vector2(6, 0))
		for type in ["trooper", "mender", "crawler", "gunship"]:
			a = unit(type, C + Vector2(0, randf() * 3))
			await run(0.3)
			a.use_ability()
			near("Field Capacitor on %s" % DB.ABILITIES[a.ability].name + x, a.ability_cd, DB.ABILITIES[a.ability].cd * pow(1 - inum("capacitor") / 100, n))

		await arena({volatile = n})
		t = dummy(C)
		a = unit("skitter", C + Vector2(1.5, 0), DB.ENEMY)
		w.kill(a, null)
		await run(0.4)
		near("Volatile Ichor" + x, t.hits.reduce(func(s, h): return s + h, 0.0), inum("volatile") * n)

		await arena({leech = n})
		a = unit("trooper")
		t = dummy(C + Vector2(4, 0))
		a.hp = 1
		w.hit(t, 100.0, a)
		near("Leech Weave" + x, a.hp - 1, inum("leech") * n)

		await arena({second_wind = n})
		var back := 0
		for i in 1500:
			var type: String = ["trooper", "worker"][i % 2]
			w.kill(unit(type), null)
			for u in alive(type, DB.PLAYER):
				back += 1
				ok("Second Wind returns at the Core" + x, u.pos.distance_to(World.START) < 12) if back == 1 else false
				w._forget(u)
				u.queue_free()
			if i % 100 == 0:
				await get_tree().physics_frame
		near("Second Wind chance" + x, back / 1500.0, 1 - pow(1 - inum("second_wind") / 100, n), 0.12)

		for type in ["trooper", "turret"]:
			await arena({twin_barrels = n})
			if type == "trooper":
				a = unit("trooper")
			else:
				a = w.place_building(DB.PLAYER, "turret", C)
			t = dummy(C + Vector2(4, 0))
			var t2 := dummy(C + Vector2(5, 2))
			await until(func(): return t.hits.size() >= 1, 5.0)
			near("Twin Barrels on %s" % type + x, t2.hits.size(), n * t.hits.size())
			w._forget(t2)
			t.hits.clear()
			await until(func(): return t.hits.size() >= 1, 5.0)
			near("Twin Barrels needs a second target, %s" % type + x, t.hits.size(), 1)

		await arena({orbital = n})
		unit("worker")
		t = dummy(C + Vector2(5, 0))
		var hidden := dummy(C + Vector2(40, 0))
		await until(func(): return not t.hits.is_empty(), 12.0)
		t.hits.clear()
		await run(inum("orbital") * 3 + 0.5)
		near("Orbital Contract strikes" + x, t.hits.size(), 3 * n)
		near("Orbital Contract damage" + x, t.hits[0], inum("orbital", 1))
		ok("Orbital Contract only hits what is in sight" + x, hidden.hits.is_empty())

		await arena({gyro_treads = n})
		a = unit("crawler")
		a.use_ability()
		near("Gyro Treads half speed" + x, await pace(a), U.crawler.speed * 0.5, 0.02)
		ok("Gyro Treads stay in Siege Mode" + x, a.sieged)
		a.give({k = "hold"})
		t = dummy(a.pos + Vector2(9, 0))
		await until(func(): return not t.hits.is_empty(), 8.0)
		near("Gyro Treads siege damage" + x, t.hits[0], U.crawler.dmg * 2.3 * (1 + inum("gyro_treads") / 100 * n))

		await arena({contagion = n})
		a = unit("trooper")
		var close_by := unit("mender", C + Vector2(4, 0))
		var far := unit("trooper", C + Vector2(8, 0))
		await run(0.1)
		a.use_ability()
		ok("Contagious Courage spreads" + x, close_by.drive_t > 5 and close_by.hp == close_by.max_hp)
		ok("Contagious Courage has a limit" + x, far.drive_t == 0)


# ---------------------------------------------------------------- hive items
func _hive() -> void:
	var U := DB.UNITS
	for n in [1, 3]:
		var x := " x%d" % n
		var hp_m := func() -> float: return Run.enemy_hp_mult()
		var dm := func() -> float: return Run.enemy_dmg_mult()
		await arena({}, {chitin = n})
		near("Chitin Graft" + x, unit("brute", C, DB.ENEMY).max_hp, U.brute.hp * hp_m.call() * (1 + inum("chitin") / 100 * n))

		await arena({}, {adrenal = n})
		near("Adrenal Sac" + x, await fire_rate(unit("skitter", C, DB.ENEMY)), (1 + inum("adrenal") / 100 * n) / U.skitter.rate, 0.05)

		await arena({}, {mandibles = n})
		unit("skitter", C, DB.ENEMY)
		var t := dummy(C + Vector2(1, 0), DB.PLAYER)
		await until(func(): return not t.hits.is_empty(), 5.0)
		near("Razor Mandibles" + x, t.hits[0], U.skitter.dmg * dm.call() * (1 + inum("mandibles") / 100 * n), 0.02)

		await arena({}, {hide = n})
		var b := unit("brute", C, DB.ENEMY)
		w.hit(b, 50.0, null)
		near("Thick Hide" + x, b.max_hp - b.hp, 50 - U.brute.armor - inum("hide") * n)

		var sizes := []
		for stacks in [0, n]:
			await arena({}, {swarm = stacks})
			for i in 100:
				unit("skitter", Vector2(100 + i % 10, 20 + i / 10), DB.ENEMY)
			w.ai._attack_wave()
			sizes.append(alive("skitter").filter(func(e): return e.order_kind() == "amove").size())
		near("Swarm Instinct" + x, sizes[1], sizes[0] * (1 + inum("swarm") / 100 * n), 0.04)

		for type in ["spitter", "spine"]:
			await arena({}, {glands = n})
			if type == "spitter":
				unit("spitter", C, DB.ENEMY)
			else:
				w.place_building(DB.ENEMY, "spine", C)
			t = dummy(C + Vector2(4, 0), DB.PLAYER)
			var t2 := dummy(C + Vector2(5.5, 0), DB.PLAYER)
			await until(func(): return not t.hits.is_empty(), 6.0)
			ok("Acid Glands on %s" % type + x, not t2.hits.is_empty())

		await arena({}, {regrowth = n})
		for e in [unit("brute", C, DB.ENEMY), w.place_building(DB.ENEMY, "spawner", C + Vector2(20.5, 0.5))]:
			e.hp = e.max_hp * 0.3
			var t0 := w.time
			await run(5.0)
			near("Regrowth on %s" % e.type + x, (e.hp / e.max_hp - 0.3) / (w.time - t0), inum("regrowth") / 100 * n, 0.03)
		var big := unit("boss", C + Vector2(30, -30), DB.ENEMY)
		big.hp = big.max_hp * 0.8
		var t1 := w.time
		await run(5.0)
		near("Regrowth on the Worldhive" + x, (big.hp / big.max_hp - 0.8) / (w.time - t1), inum("regrowth", 1) / 100 * n, 0.03)

		await arena({}, {fury = n})
		near("Hive Fury speed" + x, await pace(unit("skitter", C, DB.ENEMY)), U.skitter.speed * (1 + inum("fury") / 100 * n), 0.02)
		near("Hive Fury damage" + x, unit("brute", C, DB.ENEMY).st.dmg, U.brute.dmg * dm.call() * (1 + inum("fury", 1) / 100 * n), 0.01)

		for type in ["brute", "spitter"]:
			await arena({}, {broodcore = n})
			w.kill(unit(type, C, DB.ENEMY), null)
			ok("Broodcore on %s" % type + x, alive("skitter").size() >= n, "%d Skitters" % alive("skitter").size())

	await arena()
	var br := unit("brute", C, DB.ENEMY)
	var hp0 := br.max_hp
	Run.time += 3600
	await run(11.0)
	near("Hive health grows with time without a new item", br.max_hp, DB.UNITS.brute.hp * Run.enemy_hp_mult(), 0.01)
	ok("Growth keeps the health share", br.max_hp > hp0 and is_equal_approx(br.hp, br.max_hp))


# ----------------------------------------------------------------- abilities
func _abilities() -> void:
	var A := DB.ABILITIES
	var U := DB.UNITS
	await arena()
	var a: Entity = unit("trooper")
	var base := await fire_rate(a)
	near("Trooper base fire rate", base, 1.0 / U.trooper.rate, 0.03)
	a.ability_cd = 0
	w.ents.filter(func(e): return e is Dummy)[0].hits.clear()
	ok("Overdrive starts", a.use_ability())
	near("Overdrive costs health", a.max_hp - a.hp, num(A.overdrive.desc))
	ok("Overdrive is refused while recharging", not a.use_ability())
	var t0 := w.time
	var d: Dummy = w.ents.filter(func(e): return e is Dummy)[0]
	await run(num(A.overdrive.desc, 3) - 0.1)
	near("Overdrive fire rate", d.hits.size() / (w.time - t0), (1 + num(A.overdrive.desc, 1) / 100) / U.trooper.rate, 0.08)
	await run(0.3)
	near("Overdrive ends", a.drive_t, 0)
	await run(A.overdrive.cd - (w.time - t0) + 0.1)
	ok("Overdrive recharges in %.1f s" % A.overdrive.cd, a.ability_cd == 0)
	a.hp = num(A.overdrive.desc)
	ok("Overdrive can't kill its user", not a.use_ability() and not a.dead)
	await arena()
	a = unit("trooper")
	a.drive_t = 99
	near("Overdrive speed", await pace(a), U.trooper.speed * (1 + num(A.overdrive.desc, 2) / 100), 0.02)

	await arena()
	a = unit("mender")
	var friend := dummy(C + Vector2(3, 0), DB.PLAYER)
	var foe := dummy(C + Vector2(-3, 0))
	await run(0.1)
	a.use_ability()
	near("Shield Pulse amount", friend.shield, num(A.pulse.desc))
	near("Shield Pulse ignores enemies", foe.shield, 0)
	w.hit(friend, 20, null)
	near("Shield takes the damage", friend.max_hp - friend.hp, 0)
	w.hit(friend, 40, null)
	near("Damage beyond the shield goes through", friend.max_hp - friend.hp, 60 - num(A.pulse.desc))
	near("Shield Pulse cooldown", a.ability_cd, A.pulse.cd)
	near("Mender is shielded too", a.shield, num(A.pulse.desc))
	await run(num(A.pulse.desc, 1) - 0.3)
	ok("Shield Pulse still up just before its end", a.shield > 0)
	await run(0.5)
	near("Shield Pulse ends", a.shield, 0)

	await arena()
	a = unit("crawler")
	var plain: float = a.attack_range()
	a.use_ability()
	ok("Siege Mode reaches further", a.attack_range() > plain * 1.5)
	near("Siege Mode can't move", a.speed(), 0)
	var tgt := dummy(C + Vector2(plain + 3, 0))
	var beside := dummy(C + Vector2(plain + 3, 2.2))
	await until(func(): return not tgt.hits.is_empty(), 6.0)
	ok("Siege Mode splash is bigger", not beside.hits.is_empty() and 2.2 - beside.radius > U.crawler.splash)
	a.give({k = "move", p = C + Vector2(-5, 0)})
	await run(5.0)
	ok("A move order packs the Crawler up", not a.sieged and a.pos.distance_to(C + Vector2(-5, 0)) < 1)
	a.ability_cd = 0
	a.use_ability()
	a.give({k = "hold"})
	a.give({k = "move", p = C}, true)
	a.done()
	ok("So does a queued one", not a.sieged)
	a.ability_cd = 0
	a.use_ability()
	Run.credits = 1000
	var ch := w.add_chest("small", C + Vector2(6, 0))
	a.give({k = "buy", c = ch})
	await until(func(): return ch.opened, 8.0)
	ok("A planted Crawler can go and buy a chest", ch.opened)

	await arena()
	a = unit("gunship")
	ok("Barrage is refused with nothing to hit", not a.use_ability() and a.ability_cd == 0)
	tgt = dummy(C + Vector2(num(A.barrage.desc, 1) - 0.5, 0))
	await run(0.3)
	a.st = a.st.duplicate()
	a.st.dmg = 0.0
	ok("Barrage fires", a.use_ability())
	await run(3.0)
	near("Barrage rockets", tgt.hits.size(), num(A.barrage.desc))
	near("Barrage cooldown", a.ability_cd, A.barrage.cd - 3, 0.03)
	w._forget(tgt)
	a.ability_cd = 0
	a.give({k = "hold"})
	dummy(a.pos + Vector2(num(A.barrage.desc, 1) + 1.5, 0))
	await run(0.3)
	ok("Barrage range ends", not a.use_ability())

	await arena()
	var sk := unit("skitter", World.START + Vector2(6, 6), DB.ENEMY)
	sk.give({k = "attack", t = w.main_core()})
	await run(6.0)
	ok("Melee units reach a building's corner", w.main_core().hp < w.main_core().max_hp)
	for i in 12:
		var s := unit("skitter", World.START + Vector2.from_angle(TAU * i / 12) * 7, DB.ENEMY)
		s.give({k = "attack", t = w.main_core()})
	await run(5.0)
	ok("From every side", alive("skitter").all(func(e): return e.dist_to(w.main_core()) <= e.attack_range() + 0.01))

	await arena()
	a = unit("trooper")
	var up := dummy(C + Vector2(3, 0), DB.ENEMY, 0.0, "wasp")
	var cr := unit("crawler", C + Vector2(0, 2))
	await run(3.0)
	ok("Troopers hit air, Crawlers don't", not up.hits.is_empty() and up.hits.all(func(h): return h == U.trooper.dmg) and cr.target == null)
	# splash against a neighbour with a big footprint
	var hs := w.place_building(DB.ENEMY, "heart", C + Vector2(20.5, 0.5))
	await run(0.1)
	w.splash_hit(hs.pos + Vector2(-3.4, 0), 1.2, 50, null, true, DB.PLAYER)
	ok("Small splashes reach big buildings", hs.hp < hs.max_hp)


# ------------------------------------------------------------------- economy
func _economy() -> void:
	await arena()
	var core := w.main_core()
	Run.ore = 0
	Run.flux = 0
	var a := unit("worker", World.START + Vector2(-4, 4))
	w._send_mining(a)
	var n: ResourceNode = a.orders[0].n
	var full := n.amount
	await until(func(): return a.cargo > 0, 20.0)
	ok("Mining takes from the node", n.amount == full - a.cargo and Run.ore == 0)
	var load_ := a.cargo
	await until(func(): return a.cargo == 0, 20.0)
	near("Ore arrives at the Core", Run.ore, load_)
	await until(func(): return a.cargo > 0, 20.0)
	ok("The Rig goes back for more", a.cargo > 0 and a.order_kind() == "gather")
	n.amount = 1
	a.cargo = 0
	var left := w.nodes.size()
	await until(func(): return w.nodes.size() < left, 20.0)
	ok("A node with 1 left gives 1 and disappears", a.cargo == 1 and w.nodes.size() == left - 1)
	await run(0.2)
	ok("Its ground is free to walk and build on", not w.solid(Vector2(n.pos) if is_instance_valid(n) else a.pos))
	await until(func(): return a.cargo == 0, 20.0)
	await until(func(): return a.cargo > 0, 20.0)
	ok("The Rig finds another node", a.cargo > 1)
	var vent: Array = w.nodes.filter(func(x): return x.kind == "flux")
	a.cargo = 0
	a.give({k = "gather", n = vent[0], kind = "flux", at = vent[0].pos})
	await until(func(): return Run.flux > 0, 40.0)
	ok("Flux is mined and stored as flux", Run.flux > 0)
	for x in w.nodes.duplicate():
		x.take(99999)
	await run(0.2)
	a.cargo = 0
	await run(0.3)
	ok("With nothing left to mine the Rig idles", a.orders.is_empty())

	await arena()
	Run.ore = 100
	near("Selling pays the price", Run.sell("ore", 50), 50 * Run.ORE_PRICE)
	ok("Selling uses up the ore and lowers the price", Run.ore == 50 and Run.market.ore < 1 and Run.market.flux == 1)
	near("Can't sell more than you have", Run.sell("ore", 500), 0.95 * 50 * Run.ORE_PRICE, 0.05)
	near("Selling nothing pays nothing", Run.sell("ore", 50), 0)
	var low: float = Run.market.ore
	await run(5.0)
	ok("The price recovers", Run.market.ore > low)
	await until(func(): return Run.market.ore >= 1, 200.0)
	await run(1.0)
	near("The price recovers fully, not further", Run.market.ore, 1.0)
	Run.ore = 1000
	var bulk := Run.sell("ore", 1000)
	Run.market.ore = 1.0
	Run.ore = 1000
	var bits := 0
	for i in 20:
		bits += Run.sell("ore", 50)
	near("Selling in bulk pays no more than in lots", bulk, bits, 0.02)

	await arena()
	core = w.main_core()
	Run.ore = 10
	Run.flux = 10
	ok("Training needs ore", core.train("worker") != "" and Run.ore == 10)
	Run.ore = 1000
	ok("Training costs ore", core.train("worker") == "" and Run.ore == 1000 - DB.UNITS.worker.ore)
	near("A queued unit takes supply", w.supply_used(), DB.UNITS.worker.supply)
	core.cancel_last()
	ok("Cancelling a unit refunds all of it", Run.ore == 1000 and w.supply_used() == 0)
	for i in 5:
		core.train("worker")
	ok("Five in a queue at most", core.train("worker") != "" and core.queue.size() == 5)
	while core.queue:
		core.cancel_last()
	near("Core supply", w.supply_cap(), DB.BUILDINGS.core.supply)
	var fill := []
	while w.supply_used() + DB.UNITS.worker.supply <= w.supply_cap():
		fill.append(unit("worker", C + Vector2(fill.size(), 0)))
	ok("No training beyond the supply cap", core.train("worker") != "")
	w.place_building(DB.PLAYER, "habitat", C + Vector2(0, 10))
	near("Habitat supply", w.supply_cap(), DB.BUILDINGS.core.supply + DB.BUILDINGS.habitat.supply)
	ok("Then training works", core.train("worker") == "")
	core.cancel_last()
	# building
	var times := []
	for count in [1, 3]:
		await arena()
		var ws := []
		for i in count:
			ws.append(unit("worker", C + Vector2(-3.5, i)))
		var ore := Run.ore
		var at := w.snap("barracks", C)
		ok("Placing works, %d Rigs" % count, w.order_building("barracks", at, ws))
		near("It costs what it says", ore - Run.ore, DB.BUILDINGS.barracks.ore)
		var b: Building = alive("barracks", DB.PLAYER)[0]
		ok("Nothing can be trained yet", b.train("trooper") != "" and not w.has_ready("barracks"))
		await until(func(): return b.progress > 0.001, 5.0)
		var t0 := w.time
		await until(func(): return b.progress >= 1, 60.0)
		times.append(w.time - t0)
		near("Finished at full health", b.hp, b.max_hp)
		await run(0.2)
		ok("The Rigs stop", ws.all(func(x): return x.orders.is_empty()))
	near("One Rig builds in the listed time", times[0], DB.BUILDINGS.barracks.time, 0.02)
	near("Three build three times as fast", times[1], DB.BUILDINGS.barracks.time / 3, 0.06)
	var bar: Building = alive("barracks", DB.PLAYER)[0]
	ok("Can't build on a building", not w.can_place("habitat", bar.pos))
	var before_ := Run.ore
	w.cancel_building(bar)
	ok("A finished building can't be cancelled", not bar.dead and Run.ore == before_)
	var rig: Unit = alive("worker", DB.PLAYER)[0]
	bar.hp = bar.max_hp - 120
	Run.ore = 1000
	rig.give({k = "build", b = bar})
	await until(func(): return bar.hp >= bar.max_hp, 20.0)
	ok("Repair costs 1 ore per 12 health", absi(1000 - Run.ore - 10) <= 1, "%d ore" % (1000 - Run.ore))
	bar.hp = 100
	Run.ore = 0
	rig.give({k = "build", b = bar})
	await run(4.0)
	ok("Repair stops without ore", rig.orders.is_empty() and Run.ore == 0)
	Run.ore = 1000
	w.order_building("habitat", w.snap("habitat", C + Vector2(8, 0)), [rig])
	var hab: Building = alive("habitat", DB.PLAYER)[0]
	var paid := Run.ore
	await until(func(): return hab.progress > 0.2, 20.0)
	var cell := hab.pos
	w.cancel_building(hab)
	near("Cancelling a building refunds 75%", Run.ore - paid, int(DB.BUILDINGS.habitat.ore * 0.75))
	await run(0.2)
	ok("Its ground is free again and the Rig stops", not w.solid(cell) and rig.orders.is_empty())
	Run.ore = 5
	ok("No building without ore", not w.order_building("habitat", w.snap("habitat", C + Vector2(8, 0)), [rig]))
	# rally
	await arena()
	core = w.main_core()
	core.rally_node = w.nodes[0]
	core.rally = w.nodes[0].pos
	w.nodes[0].take(99999)
	await run(0.1)
	core.train("worker")
	await until(func(): return not alive("worker", DB.PLAYER).is_empty(), 30.0)
	await run(0.1)
	ok("Rallying to a mined-out node still mines", alive("worker", DB.PLAYER)[0].order_kind() == "gather")


# -------------------------------------------------------------------- chests
func _chests() -> void:
	for tier in DB.CHESTS:
		await arena()
		Run.credits = Run.chest_cost(tier)
		var a := unit("trooper")
		var c := w.add_chest(tier, C + Vector2(10, 0))
		a.give({k = "buy", c = c})
		await run(0.5)
		ok("%s: you have to walk there" % tier, not c.opened and a.pos.x > C.x)
		await until(func(): return c.opened, 10.0)
		var id: String = Run.items.keys()[0] if Run.items else ""
		ok("%s: bought, paid, one item of a possible tier" % tier, c.opened and Run.credits == 0 and Run.items.size() == 1 and DB.CHESTS[tier].odds[DB.ITEMS[id].tier] > 0 and Run.chests == 1)
		ok("%s: gone from the map" % tier, not w.chests.has(c))
	for tier in DB.CHESTS:
		var count := [0, 0, 0]
		for i in 6000:
			count[DB.ITEMS[Run.roll_item(DB.CHESTS[tier].odds)].tier] += 1
		var good := true
		for i in 3:
			good = good and absf(count[i] / 6000.0 - DB.CHESTS[tier].odds[i]) < 0.025
		ok("%s: odds as listed" % tier, good, str(count))
	await arena()
	Run.credits = 1
	var u := unit("trooper")
	var c := w.add_chest("small", C + Vector2(3, 0))
	u.give({k = "buy", c = c})
	await run(3.0)
	ok("Too few credits: nothing happens", not c.opened and Run.credits == 1 and Run.items.is_empty() and w.chests.has(c) and u.orders.is_empty())
	# race
	Run.credits = 1000
	var u2 := unit("trooper", C + Vector2(6, 0))
	var cour := unit("courier", C + Vector2(3, 3), DB.ENEMY)
	cour.carried_credits = c.cost
	for b in [u, u2, cour]:
		b.give({k = "buy", c = c})
	await until(func(): return c.opened, 5.0)
	await run(0.2)
	var got: int = Run.items.values().reduce(func(s, v): return s + v, 0) + Run.enemy_items.values().reduce(func(s, v): return s + v, 0)
	ok("Buyers racing for one chest: exactly one gets it", got == 1 and Run.chests + Run.enemy_chests == 1 and Run.credits >= 1000 - c.cost)
	ok("The others stop", u.orders.is_empty() and u2.orders.is_empty())
	# free chest
	await arena()
	w.place_building(DB.ENEMY, "spawner", Vector2(100.5, 100.5))
	var h := w.place_building(DB.ENEMY, "heart", C + Vector2(0.5, 0.5))
	var at := h.pos
	w.kill(h, null)
	ok("A Hive Heart leaves a free chest", w.chests.size() == 1 and w.chests[0].cost == 0 and w.phase == World.Phase.PLAY)
	u = unit("trooper", at + Vector2(6, 0))
	u.give({k = "buy", c = w.chests[0]})
	await until(func(): return w.chests.is_empty(), 6.0)
	ok("Which opens without credits", Run.credits == 0 and Run.items.size() == 1)
	# hive economy
	await arena()
	h = w.place_building(DB.ENEMY, "heart", C + Vector2(0.5, 0.5))
	var node := ResourceNode.new()
	w.add_child(node)
	node.setup(w, "ore", C + Vector2(9.5, 0.5), 500)
	w.nodes.append(node)
	w.block_disc(node.pos, 0.95)
	w.ai.spawn_gatherer(h)
	await until(func(): return w.ai.money > 0, 40.0)
	ok("Gatherers earn chest money", w.ai.money > 0 and node.amount < 500)
	c = w.add_chest("small", C + Vector2(16, 0))
	w.ai.money = c.cost + 7.0
	w.ai.courier_t = 0
	await until(func(): return w.ai.courier != null, 2.0)
	cour = w.ai.courier
	ok("A Courier sets out with the price", cour.carried_credits == c.cost and w.ai.money < c.cost)
	await run(0.5)
	ok("It walks", not c.opened and cour.order_kind() == "buy")
	await until(func(): return c.opened, 15.0)
	ok("It buys an item for the hive", Run.enemy_items.size() == 1 and Run.enemy_chests == 1 and cour.carried_credits == 0)
	await until(func(): return alive("courier").is_empty(), 20.0)
	ok("It goes home and leaves the map", alive("courier").is_empty() and Run.kills == 0)
	c = w.add_chest("small", C + Vector2(16, 0))
	w.ai.money = c.cost
	w.ai.courier_t = 0
	await until(func(): return Entity.ok(w.ai.courier), 2.0)
	ok("Then the next one can go", Entity.ok(w.ai.courier))
	w.kill(w.ai.courier, null)
	near("A dead Courier pays its credits", Run.credits, c.cost)
	ok("And the chest stays", not c.opened)
	await run(0.2)
	w.ai.money = c.cost
	w.ai.courier_t = 0
	await until(func(): return Entity.ok(w.ai.courier), 2.0)
	u = unit("trooper", c.pos + Vector2(3, 0))
	u.st = u.st.duplicate()
	u.st.dmg = 0.0
	u.give({k = "buy", c = c})
	await until(func(): return w.chests.is_empty(), 5.0)
	var purse := w.ai.money
	var price: int = w.ai.courier.carried_credits
	await until(func(): return alive("courier").is_empty(), 25.0)
	ok("Beaten to the chest, the Courier brings the credits back", price > 0 and w.ai.money >= purse + price)


# --------------------------------------------------------------- stage change
func next_stage() -> void:
	w.lift_off()
	var left := [false]
	w.stage_done.connect(func(): left[0] = true)
	await until(func(): return left[0], 7.0)
	w.free()
	Run.stage += 1
	w = World.new()
	add_child(w)


func placed_well() -> String:
	var used := {}
	for e in w.ents:
		if not e.is_building:
			if not e.air and w.solid(e.pos):
				return "%s inside something" % e.type
			continue
		for x in e.size:
			for y in e.size:
				var cl: Vector2i = e.cell + Vector2i(x, y)
				if used.has(cl):
					return "%s overlaps" % e.type
				used[cl] = true
				if cl.x < 4 or cl.y < 4 or cl.x > 123 or cl.y > 123:
					return "%s off the map" % e.type
	for n in w.nodes:
		if used.has(Vector2i(n.pos)):
			return "building on a resource"
	for c in w.chests:
		if used.has(Vector2i(c.pos)):
			return "building on a chest"
	return ""


func _stages() -> void:
	await arena()
	var won := [0]
	w.cleared.connect(func(): won[0] += 1)
	var h := w.place_building(DB.ENEMY, "heart", Vector2(90.5, 40.5))
	var p := w.place_building(DB.ENEMY, "spawner", Vector2(80.5, 40.5))
	unit("brute", Vector2(100, 40), DB.ENEMY)
	ok("Can't leave before the hive is dead", not w.can_lift_off())
	w.kill(h, null)
	ok("One nest left: not cleared", w.phase == World.Phase.PLAY)
	w.kill(p, null)
	ok("Stage clear when hearts and pits are gone", w.phase == World.Phase.CLEARED and won[0] == 1 and w.ents.all(func(e): return e.team == DB.PLAYER))
	near("90 seconds to leave", w.phase_t, 90)
	await run(89.0)
	ok("Still there after 89 s", w.phase == World.Phase.CLEARED)
	await run(1.5)
	ok("Lifts off by itself at 90 s", w.phase == World.Phase.LIFTOFF and Run.saved_buildings.size() == 1)

	for trial in 6:
		await arena({hollow_rounds = 2}, {chitin = 1})
		Run.ore = 321
		Run.flux = 123
		Run.credits = 77
		var offs := {}
		for b in [["barracks", Vector2(10, 0)], ["habitat", Vector2(0, -8)], ["turret", Vector2(8, 8)], ["turret", Vector2(70, -60)], ["foundry", Vector2(45, 0)], ["habitat", Vector2(90, 20)]]:
			var at := w.snap(b[0], World.START + b[1])
			w.place_building(DB.PLAYER, b[0], at)
			offs[b[1]] = at
		var half := w.place_building(DB.PLAYER, "barracks", World.START + Vector2(9.5, -9.5), 0.4)
		half.hp = half.max_hp * 0.46
		for t in ["trooper", "mender", "crawler", "gunship", "worker"]:
			for i in 12:
				unit(t, C + Vector2(i, 0))
		var tr := w.main_core()
		tr.queue.append("worker")
		alive("worker", DB.PLAYER)[0].cargo = 5
		h = w.place_building(DB.ENEMY, "heart", Vector2(90.5, 50.5))
		w.kill(h, null)
		var ore := Run.ore
		w.lift_off()
		near("Lift-off refunds the queue and banks cargo", Run.ore, ore + DB.UNITS.worker.ore + 5)
		w.phase = World.Phase.CLEARED
		Run.stage = trial
		await next_stage()
		var x := ", stage %d" % Run.stage
		ok("All buildings carried" + x, w.mine().filter(func(e): return e.is_building).size() == 8)
		var hb := alive("barracks", DB.PLAYER).filter(func(e): return e.progress < 1)
		ok("Half-built stays half-built" + x, hb.size() == 1 and is_equal_approx(hb[0].progress, 0.4))
		ok("All units carried" + x, w.mine().filter(func(e): return not e.is_building).size() == 60)
		ok("Resources, credits and items carried" + x, Run.ore == ore + DB.UNITS.worker.ore + 5 and Run.flux == 123 and Run.credits == 77 and Run.items == {hollow_rounds = 2} and Run.enemy_items == {chitin = 1}, "%d %d %d" % [Run.ore, Run.flux, Run.credits])
		ok("The Core lands where it started" + x, w.main_core().pos == World.START)
		ok("Close buildings keep their place" + x, w.mine().any(func(e): return e.pos == w.snap("habitat", World.START + Vector2(0, -8))))
		var bad := placed_well()
		ok("Everything lands on free ground" + x, bad == "", bad)
		var foes := w.ents.filter(func(e): return e.team == DB.ENEMY)
		ok("Nothing lands in the hive" + x, w.mine().all(func(e): return foes.all(func(f): return f.pos.distance_to(e.pos) > 9)))
		await run(3.4)
		ok("The game goes on" + x, w.phase == World.Phase.PLAY)

	await arena()
	var over := [0]
	w.run_over.connect(func(_v): over[0] += 1)
	var c2 := w.place_building(DB.PLAYER, "core", Vector2(68.5, 100.5))
	w.place_building(DB.PLAYER, "habitat", World.START + Vector2(-0.5, -8.5))
	w.kill(w.main_core(), null)
	await run(0.2)
	ok("Losing the first Core with a second one: play on", w.phase == World.Phase.PLAY and over[0] == 0 and w.main_core() == c2)
	w.kill(w.place_building(DB.ENEMY, "heart", Vector2(90.5, 40.5)), null)
	await next_stage()
	var landed := w.mine().filter(func(e): return e.is_building).size()
	var rigs := alive("worker", DB.PLAYER).size()
	ok("The second Core lands at the start", w.main_core().pos == World.START and landed == 2 and placed_well() == "", "%d buildings %s" % [landed, placed_well()])
	ok("A base that lost all its Rigs lands with three", rigs == 3 and w.mine().size() == landed + rigs, "%d Rigs" % rigs)
	w.run_over.connect(func(v): over[0] += 1 if not v else 10)
	await run(3.5)
	w.hit(w.main_core(), 1e6, null)
	ok("Losing the last Core ends the run once", w.phase == World.Phase.OVER and over[0] == 1)
	await run(1.0)
	# a foundation is not a Core: it can't hold off defeat
	await arena()
	over[0] = 0
	w.run_over.connect(func(v): over[0] += 1 if not v else 10)
	var first := w.main_core()
	var base2 := w.place_building(DB.PLAYER, "core", Vector2(68.5, 100.5), 0.5)
	ok("A foundation is not the main Core", w.main_core() == first)
	w.kill(base2, null)
	ok("Losing a foundation doesn't end the run", w.phase == World.Phase.PLAY and over[0] == 0)
	w.place_building(DB.PLAYER, "core", Vector2(68.5, 100.5), 0.5)
	w.kill(first, null)
	ok("Losing the last finished Core ends the run, foundation or not", w.phase == World.Phase.OVER and over[0] == 1 and w.main_core() == null)
	await run(1.0)
	ok("And only once", over[0] == 1)
	# two cores through several stages: the base must not drift
	await arena()
	w.place_building(DB.PLAYER, "core", Vector2(68.5, 100.5))
	for i in 3:
		w.phase = World.Phase.CLEARED
		await next_stage()
		ok("Main Core stays put, landing %d" % (i + 1), w.main_core().pos == World.START and alive("core", DB.PLAYER).size() == 2)
		await run(3.4)


# ---------------------------------------------------------------------- maps
func _maps() -> void:
	var bad := {}
	var note := func(kind: String, text: String) -> void: bad.get_or_add(kind, []).append(text)
	for stage in range(1, 7):
		for sd in 40:
			close()
			seed(1000 * stage + sd)
			Run.reset(1)
			Run.stage = stage
			w = World.new()
			add_child(w)
			var tag := "stage %d seed %d" % [stage, sd]
			var data: Dictionary = DB.STAGES[stage - 1]
			for t in 3:
				var tier: String = ["small", "large", "legend"][t]
				if w.chests.filter(func(c): return c.tier == tier).size() != data.chests[t]:
					note.call("chests", tag)
			if w.objectives_left() != {heart = data.hearts, spawner = data.pits} or alive("spine").size() != data.spines:
				note.call("hive", "%s %s" % [tag, w.objectives_left()])
			var o := placed_well()
			if o != "":
				note.call("overlap", "%s %s" % [tag, o])
			var nodes_at := {}
			for n in w.nodes:
				if nodes_at.has(Vector2i(n.pos)):
					note.call("overlap", tag + " nodes")
				nodes_at[Vector2i(n.pos)] = true
			# flood from the first Core
			var seen := {}
			var open: Array = [Vector2i(World.START + Vector2(0, 5))]
			seen[open[0]] = true
			while open:
				var c: Vector2i = open.pop_back()
				for dv in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var q: Vector2i = c + dv
					if w.grid.is_in_boundsv(q) and not seen.has(q) and not w.grid.is_point_solid(q):
						seen[q] = true
						open.append(q)
			var touch := func(p: Vector2, r: float) -> bool: return w._disc(p, r).any(func(c): return seen.has(c))
			for e in w.ents:
				if not touch.call(e.pos, e.radius + 1.5 if e.is_building else 0.8):
					note.call("reach", "%s %s at %s" % [tag, e.type, e.pos])
			for c in w.chests:
				if not touch.call(c.pos, 1.2):
					note.call("reach", tag + " chest")
			for n in w.nodes:
				if not touch.call(n.pos, 1.6):
					note.call("reach", tag + " node")
			var home := w.nodes.filter(func(n): return n.pos.distance_to(World.START) < 14)
			if home.filter(func(n): return n.kind == "ore").size() != 8 or home.size() != 10:
				note.call("home resources", "%s %d" % [tag, home.size()])
			if w.nodes.size() < 10 + 3 * 5:
				note.call("expansions", "%s %d nodes" % [tag, w.nodes.size()])
			var clear := true
			for c in w._disc(World.START, 20.0):
				if w.grid.is_point_solid(c) and not nodes_at.has(c) and Vector2(c).distance_to(World.START) > 5 and c.x > 3 and c.y < 124:
					clear = false
			if not clear or w.ents.any(func(e): return e.team == DB.ENEMY and e.pos.distance_to(World.START) < 26):
				note.call("landing zone", tag)
		await get_tree().process_frame
	for k in ["chests", "hive", "overlap", "reach", "home resources", "expansions", "landing zone"]:
		var l: Array = bad.get(k, [])
		ok("240 maps: %s" % k, l.is_empty(), "%d bad, e.g. %s" % [l.size(), l.slice(0, 3)] if l else "")


# --------------------------------------------------------------- pathfinding
func _paths() -> void:
	for gap in [2, 4]:
		await arena()
		for y in range(4, 124):
			if y < 64 or y >= 64 + gap:
				w.grid.set_point_solid(Vector2i(74, y), true)
		var us := []
		for i in 30:
			us.append(unit("crawler" if i % 5 == 0 else "trooper", Vector2(56 + i % 6 * 2, 55 + i / 6 * 2)))
			us[-1].give({k = "move", p = Vector2(90 + i % 6 * 2, 60 + i / 6 * 2)})
		await until(func(): return us.all(func(u): return u.orders.is_empty()), 45.0)
		var through := us.filter(func(u): return u.pos.x > 75).size()
		ok("30 units through a gap %d wide" % gap, through == 30, "%d through" % through)
	await arena()
	w.block_disc(C, 5)
	var a := unit("trooper", C + Vector2(-12, 3))
	a.give({k = "move", p = C})
	await run(8.0)
	ok("A target inside rock: walk up to it and stop", a.orders.is_empty() and a.pos.distance_to(C) < 7 and not w.solid(a.pos))
	a.give({k = "move", p = Vector2(-20, 300)})
	await run(45.0)
	ok("A target off the map: stop at the edge", a.orders.is_empty() and not w.solid(a.pos))
	# walled in
	await arena()
	a = unit("trooper", C)
	for x in range(-4, 5):
		for y in range(-4, 5):
			if maxi(absi(x), absi(y)) == 4:
				w.grid.set_point_solid(Vector2i(C) + Vector2i(x, y), true)
	a.give({k = "move", p = C + Vector2(20, 0)})
	await run(6.0)
	ok("Walled in: gives up at the wall", a.orders.is_empty() and a.pos.distance_to(C) < 4)
	await arena()
	a = unit("worker", C)
	var b := unit("trooper", C + Vector2(0.5, 0.5))
	w.order_building("barracks", C, [a])
	await until(func(): return alive("barracks", DB.PLAYER)[0].progress > 0.05, 8.0)
	ok("Units under a new building get out", not w.solid(a.pos) and not w.solid(b.pos))
	ok("And the builder builds", alive("barracks", DB.PLAYER)[0].progress > 0.05)
	# melee through a crowd at each building size
	for type in DB.BUILDINGS:
		await arena()
		var t := w.place_building(DB.ENEMY, type, w.snap(type, C))
		w.place_building(DB.ENEMY, "heart", Vector2(100.5, 30.5))
		t.max_hp = 1e6
		t.hp = 1e6
		var wk := unit("worker", C + Vector2(-9, -9))
		wk.give({k = "attack", t = t})
		await until(func(): return t.hp < 1e6, 8.0)
		ok("Rig can hit a %s diagonally" % type, t.hp < 1e6)


# --------------------------------------------------------------- performance
func _perf() -> void:
	# best of three, because other programs share the machine
	var best := INF
	for i in 3:
		best = minf(best, await _measure())
	ok("Physics step with 180+ units", best < 4.0, "best median %.2f ms, limit 4" % best)


func _measure() -> float:
	await arena({twin_barrels = 1, volatile = 1, cluster = 1, arc_coil = 1}, {glands = 1}, 5)
	for i in 90:
		var u := unit(["trooper", "trooper", "trooper", "mender", "crawler", "gunship"][i % 6], C + Vector2(-12 - i / 12 * 1.3, i % 12 * 1.4 - 8))
		u.give({k = "amove", p = C + Vector2(30, 0)})
	for i in 110:
		var u := unit(["skitter", "skitter", "spitter", "brute", "wasp"][i % 5], C + Vector2(14 + i / 12 * 1.3, i % 12 * 1.4 - 8), DB.ENEMY)
		u.give({k = "amove", p = C + Vector2(-30, 0)})
	w.set_physics_process(false)
	var ms := []
	var most := 0
	for i in 600:
		# keep the numbers up
		while w.ents.size() < 180:
			var foe := alive("skitter").size() < 60
			var u := unit("skitter" if foe else "trooper", C + Vector2(25 if foe else -25, randf_range(-12, 12)), DB.ENEMY if foe else DB.PLAYER)
			u.give({k = "amove", p = C})
		var t := Time.get_ticks_usec()
		w._physics_process(DT)
		ms.append((Time.get_ticks_usec() - t) / 1000.0)
		most = maxi(most, w.ents.size())
		await get_tree().process_frame
	var mean: float = ms.reduce(func(sum, v): return sum + v, 0.0) / ms.size()
	ms.sort()
	print("  %d-%d entities: mean %.2f ms, median %.2f, 95%% %.2f, worst %.2f" % [180, most, mean, ms[300], ms[570], ms[-1]])
	return ms[300]


# ------------------------------------------------------------- long fights
func _fights() -> void:
	for stage in range(1, 7):
		var before := errors.list.size()
		close()
		seed(50 + stage)
		Run.reset(1)
		Run.stage = stage
		var total := 0.0
		var cleared := 0
		while total < 300.0:
			if w == null:
				w = World.new()
				add_child(w)
			await run(4.0)
			total += 4.0
			if w.phase == World.Phase.CLEARED or w.phase == World.Phase.OVER:
				cleared += 1
				Run.saved_buildings = []
				close()
				continue
			if w.phase != World.Phase.PLAY:
				continue
			_stir()
		ok("5 minutes of fighting on stage %d" % stage, errors.list.size() == before, "%d wins, %d kills, %d/%d chests, %d errors %s" % [cleared, Run.kills, Run.chests, Run.enemy_chests, errors.list.size() - before, errors.list.slice(before, before + 2)])
	close()


func _stir() -> void:
	var core := w.main_core()
	core.hp = core.max_hp
	Run.ore += 300
	Run.flux += 100
	Run.credits += 40
	w.ai.money += 15
	var mine := w.mine().filter(func(e): return not e.is_building)
	if mine.size() < 70:
		for i in 10:
			mine.append(unit(["trooper", "trooper", "mender", "crawler", "gunship"].pick_random(), w.nearest_free(core.pos + Vector2(randf_range(-9, 9), 7))))
	var foes := w.ents.filter(func(e): return e.team == DB.ENEMY)
	for u in mine:
		var r := randf()
		if u.is_worker():
			if r < 0.05 and w.chests:
				u.give({k = "buy", c = w.chests.pick_random()})
			elif r < 0.1:
				var type: String = ["habitat", "turret", "barracks"].pick_random()
				var at := w.find_spot(type, core.pos + Vector2(randf_range(-14, 14), randf_range(-14, 14)))
				if at != Vector2.INF:
					w.order_building(type, at, [u], r < 0.07)
			elif u.orders.is_empty():
				w._send_mining(u)
		elif r < 0.25 and foes:
			var t: Entity = foes.pick_random()
			u.give({k = "attack", t = t} if u.can_hit(t) else {k = "amove", p = t.pos})
			u.give({k = "attack", t = foes.pick_random()}, true)
		elif r < 0.4 and foes:
			u.give({k = "amove", p = foes.pick_random().pos})
		elif r < 0.43 and w.chests:
			u.give({k = "buy", c = w.chests.pick_random()})
			u.give({k = "move", p = core.pos}, true)
		elif r < 0.6:
			u.use_ability()
	for b in w.mine().filter(func(e): return e.is_building):
		if b.progress < 1 and randf() < 0.05:
			w.cancel_building(b)
		elif b.d.has("trains"):
			b.train(b.d.trains.pick_random())
