extends Node
## Proves that the rules do what db.gd says. PASS/FAIL per case, exit code 1 on failure.
## godot --headless --fixed-fps 30 res://tests/rules.tscn [-- items hive buildings abilities economy chests stages maps paths perf fights]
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
	for s in ["items", "hive", "buildings", "abilities", "economy", "chests", "stages", "maps", "paths", "perf", "fights"]:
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


## As if the hive had seen every chest: Couriers go only to those.
func chests_seen() -> void:
	for c in w.chests:
		w.ai.memory.chests[c.id] = true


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


# --------------------------------------------------------------------- items
const HEAVY := ["crawler", "brute"]
const SUPPORT := ["mender", "spitter"]
const FLYER := ["gunship", "wasp"]
const GUN := ["turret", "spine"]


## An arena in which one side has n of an item.
func own(team: int, id: String, n := 1, stage := 1) -> void:
	if team == DB.PLAYER:
		await arena({id: n}, {}, stage)
	else:
		await arena({}, {id: n}, stage)


func hp_m(team: int) -> float:
	return 1.0 if team == DB.PLAYER else Run.enemy_hp_mult()


func dmg_m(team: int) -> float:
	return 1.0 if team == DB.PLAYER else Run.enemy_dmg_mult()


func total(d: Dummy) -> float:
	return d.hits.reduce(func(s, h): return s + h, 0.0)


## Attacks t from a without the simulation in between, and counts how often cond is true after one.
func share(times: int, act: Callable, cond: Callable) -> float:
	var k := 0
	for i in times:
		act.call()
		if cond.call():
			k += 1
	return k / float(times)


## Every item in the player's hands and in the hive's.
func _items() -> void:
	var tested := {}
	var U := DB.UNITS
	for team in 2:
		for n in [1, 3]:
			var x := ", %s x%d" % [["player", "hive"][team], n]
			var foe := 1 - team
			var a: Entity
			var t: Dummy

			await own(team, "hollow_rounds", n)
			for l in DB.LIGHT:
				near("Hollow Rounds on %s" % l + x, w.stats[team][l].dmg, U[l].dmg * dmg_m(team) * (1 + inum("hollow_rounds") / 100 * n))
			near("Hollow Rounds leave others alone" + x, w.stats[team].spitter.dmg, U.spitter.dmg * dmg_m(team))

			await own(team, "plating", n)
			a = unit(HEAVY[team], C, team)
			near("Reactive Plating health" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("plating") / 100 * n))
			w.hit(a, 40.0, null)
			near("Reactive Plating armour" + x, a.max_hp - a.hp, 40 - a.d.armor - inum("plating", 1) * n)

			await own(team, "servo_boots", n)
			near("Servo Boots" + x, await pace(unit(DB.LIGHT[team], C, team)), U[DB.LIGHT[team]].speed * (1 + inum("servo_boots") / 100 * n), 0.02)
			near("Servo Boots leave flyers alone" + x, w.stats[team][FLYER[team]].speed, U[FLYER[team]].speed)

			await own(team, "scope", n)
			a = unit("trooper", C, team)
			t = dummy(C + Vector2(20, 0), foe)
			for i in 4000:
				w.hit(t, 10.0, a)
			near("Glass Scope chance" + x, t.hits.filter(func(h): return h > 15).size() / 4000.0, inum("scope") / 100 * n, 0.15)

			await own(team, "dressing", n)
			a = unit(FLYER[team], C, team)
			a.hp = 5
			var t0 := w.time
			await run(5.0)
			near("Field Dressing" + x, (a.hp - 5) / (w.time - t0), inum("dressing") * n, 0.03)

			await own(team, "turbine", n)
			if team == DB.PLAYER:
				var core := w.main_core()
				core.train("worker")
				t0 = w.time
				await until(func(): return core.queue.is_empty(), 30.0)
				near("Spare Turbine" + x, w.time - t0, U.worker.time * pow(1 - inum("turbine") / 100, n), 0.02)
			else:
				w.stage.merge({rate = 0.5}, true)
				w.time = 0.0
				w.ai.growth = 0.0
				for i in 10:
					w.ai._t = 0.0
					w.ai.tick(0.0)
				near("Spare Turbine: the hive grows faster" + x, w.ai.growth, 0.5 * 0.5 * 10 / pow(1 - inum("turbine") / 100, n), 0.02)

			await own(team, "gyro_mount", n)
			a = w.place_building(team, GUN[team], C)
			near("Gyro Mount health" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("gyro_mount", 1) / 100 * n))
			near("Gyro Mount rate" + x, 1.0 / a.st.rate, (1 + inum("gyro_mount") / 100 * n) / a.d.rate)

			await own(team, "titan_picks", n)
			a = unit(["worker", "gatherer"][team], World.START + Vector2(-4, 4), team)
			w._send_mining(a)
			await until(func(): return a.cargo > 0, 25.0)
			near("Titanium Picks" + x, a.cargo, 5 + inum("titan_picks") * n)

			await own(team, "lucky_coin", n)
			w.kill(unit("skitter", C, foe), null)
			near("Lucky Coin" + x, Run.credits if team == DB.PLAYER else w.ai.money, inum("lucky_coin") * n)

			await own(team, "salvo", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(20, 0), foe)
			w.hit(t, 10.0, a)
			t.hp = t.max_hp * 0.5
			t.log_hp = t.hp
			w.hit(t, 10.0, a)
			near("Opening Salvo on a fresh target" + x, t.hits[0], 10 * (1 + inum("salvo") / 100 * n))
			near("Opening Salvo ends" + x, t.hits[1], 10)

			await own(team, "sticky", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(1.3, 0), foe)
			var got := share(3000, func(): w._bursts.clear(); w.attack(a, t), func(): return not w._bursts.is_empty())
			near("Sticky Charges chance" + x, got, inum("sticky") / 100 * n, 0.2)
			w.kill(a, null)
			w._bursts = [{t = 1.0, p = t.pos, r = 1.4, dmg = inum("sticky", 2) / 100 * a.st.dmg, team = team, on = t, src = a}]
			t.hits.clear()
			await run(1.2)
			near("Sticky Charges go off after their owner died" + x, total(t), inum("sticky", 2) / 100 * U[DB.LIGHT[team]].dmg * dmg_m(team))

			await own(team, "flash_fuel", n)
			a = unit("brute", C + Vector2(2, 0), foe)
			var far := unit("brute", C + Vector2(7, 0), foe)
			await run(0.1)
			w.kill(unit("skitter", C, foe), null)
			await run(4.0)
			near("Flash Fuel" + x, a.max_hp - a.hp, inum("flash_fuel", 1) * inum("flash_fuel", 2) * n)
			ok("Flash Fuel only burns what is close" + x, far.hp == far.max_hp)

			await own(team, "dig_in", n)
			a = unit(HEAVY[team], C, team)
			a.give({k = "hold"})
			a.hp = a.max_hp * 0.5
			await run(1.8)
			ok("Dig In waits" + x, is_equal_approx(a.hp, a.max_hp * 0.5))
			await run(0.4)
			var h0: float = a.hp
			await run(4.0)
			near("Dig In" + x, (a.hp - h0) / a.max_hp / 4.0, 0.015 * n, 0.03)

			await own(team, "ablative", n)
			a = unit(HEAVY[team], C, team)
			await run(1.5)
			near("Ablative Shield" + x, a.shield, a.max_hp * inum("ablative") / 100 * n)
			w.hit(a, a.shield + a.st.armor, null)
			await run(5.0)
			ok("Ablative Shield stays down for a while" + x, a.shield <= 0.001)
			await run(2.5)
			near("Ablative Shield comes back" + x, a.shield, a.max_hp * inum("ablative") / 100 * n)

			await own(team, "rally_flag", n)
			a = unit(DB.LIGHT[team], C + Vector2(4, 0), team)
			w.place_building(DB.ENEMY, "heart", Vector2(100.5, 30.5))
			w.kill(w.place_building(foe, "habitat", C), null)
			await run(0.6)
			near("Rally Flag" + x, a.haste(), 1 + inum("rally_flag", 2) / 100)
			near("Rally Flag speed" + x, a.speed(), a.st.speed * 1.2)
			await run(21.0)
			near("Rally Flag ends" + x, a.haste(), 1)
			if team == DB.PLAYER:
				w.building_finished(w.place_building(team, "habitat", C + Vector2(0, 6)))
				ok("Rally Flag for a finished building" + x, w._flags.size() == 1)

			await own(team, "two_for_one", n)
			near("Two for One" + x, share(4000, func(): pass, func(): return w.comes_as_pair(team, DB.LIGHT[team])), inum("two_for_one") / 100 * n, 0.15)
			ok("Two for One is only for light units" + x, not range(500).any(func(_i): return w.comes_as_pair(team, HEAVY[team])))

			await own(team, "arc_coil", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(1.3, 0), foe)
			var others := []
			for i in 5:
				others.append(dummy(C + Vector2(1.5 + i * 0.7, 2), foe))
			await run(0.3)
			for d in others:
				d.hits.clear()
			var seen := [0, 0]
			got = share(2500, func():
				seen[0] = others.reduce(func(s, d): return s + d.hits.size(), 0)
				w.attack(a, t), func():
				var k: int = others.reduce(func(s, d): return s + d.hits.size(), 0) - seen[0]
				seen[1] = maxi(seen[1], k)
				return k > 0)
			near("Arc Coil chance" + x, got, inum("arc_coil") / 100 * n, 0.15)
			near("Arc Coil targets" + x, seen[1], inum("arc_coil", 1))

			await own(team, "cluster", n)
			a = unit(HEAVY[team], C, team)
			t = dummy(C + Vector2(5.0 if team == 0 else 4.8, 0), foe, 3.0)
			w.attack(a, t)
			await run(1.0)
			ok("Cluster Shells" + x, t.hits.size() >= 1 + 2 * n, "%d hits" % t.hits.size())

			await own(team, "rocket_pods", n)
			a = unit(FLYER[team], C, team)
			t = dummy(C + Vector2(4, 0), foe)
			got = share(3000, func(): w.projectiles.clear(); w.attack(a, t), func(): return w.projectiles.any(func(p): return p.tag == "missile"))
			near("Rocket Pods chance" + x, got, inum("rocket_pods") / 100 * n, 0.15)

			await own(team, "glands", n)
			a = unit(SUPPORT[team], C, team)
			if team == DB.PLAYER:
				t = dummy(C + Vector2(2, 0), team)
				var t2 := dummy(C + Vector2(2.8, 0), team)
				t.hp = 1000
				t2.hp = 2000
				await until(func(): return t.hp > 1000, 3.0)
				ok("Acid Glands: heals splash" + x, t2.hp > 2000)
			else:
				t = dummy(C + Vector2(4, 0), foe)
				var t2 := dummy(C + Vector2(5.2, 0), foe)
				await until(func(): return not t.hits.is_empty(), 6.0)
				ok("Acid Glands: acid splashes" + x, not t2.hits.is_empty())

			await own(team, "emitter", n)
			a = unit(SUPPORT[team], C, team)
			var friend := unit(HEAVY[team], C + Vector2(3, 0), team)
			await run(1.0)
			near("Overcharged Emitter waits for a fight" + x, friend.shield, 0)
			w.hit(friend, 10.0, null)
			await until(func(): return friend.shield > 0, 7.0)
			near("Overcharged Emitter" + x, friend.shield, inum("emitter", 1) * n)

			await own(team, "capacitor", n)
			near("Field Capacitor without an ability" + x, w.stats[team].wasp.rate, U.wasp.rate / (1 + inum("capacitor", 1) / 100 * n))
			if team == DB.PLAYER:
				a = unit("trooper")
				a.use_ability()
				near("Field Capacitor" + x, a.ability_cd, DB.ABILITIES.overdrive.cd * pow(1 - inum("capacitor") / 100, n))

			await own(team, "volatile", n)
			t = dummy(C, foe)
			w.kill(unit("skitter", C + Vector2(1.5, 0), foe), null)
			await run(0.4)
			near("Volatile Ichor" + x, total(t), inum("volatile") * n)

			await own(team, "leech", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(20, 0), foe)
			a.hp = 1
			w.hit(t, 100.0, a)
			near("Leech Weave" + x, a.hp - 1, inum("leech") * n)

			await own(team, "barbed", n)
			for who in [unit(HEAVY[team], C, team), w.place_building(team, "habitat", C + Vector2(20, 0))]:
				if who is Unit:
					who.cd = 9.0     # its own gun would add hits
				var ring := []
				for i in 7:
					ring.append(dummy(who.pos + Vector2.from_angle(i) * 4, foe))
				await run(0.2)
				w.hit(who, 5.0, ring[0])
				w.hit(who, 5.0, ring[0])
				near("Barbed Hull on %s" % who.type + x, ring.filter(func(d): return d.hits.size() == 1 and is_equal_approx(d.hits[0], inum("barbed", 2) * n)).size(), inum("barbed"))

			await own(team, "stasis", n)
			a = w.place_building(team, GUN[team], C)
			var prey := unit("brute", C + Vector2(20, 0), foe)
			w.hit(prey, 5.0, a)
			near("Stasis Rounds" + x, prey.speed(), prey.st.speed * (1 - inum("stasis") / 100))
			await run(inum("stasis", 1) * n - 0.2)
			ok("Stasis Rounds last" + x, prey.slow_t > 0)
			await run(0.4)
			ok("Stasis Rounds end" + x, prey.slow_t == 0)

			await own(team, "marked", n)
			t = dummy(C + Vector2(20, 0), foe)
			for type in ["trooper", "skitter", "trooper", "wasp", "trooper"]:
				w.hit(t, 10.0, unit(type, C, team))
			near("Marked for Death needs three kinds" + x, t.hits[2], 10)
			near("Marked for Death" + x, t.hits[4], 10 * (1 + inum("marked", 2) / 100 * n))

			await own(team, "veteran", n)
			a = unit(DB.LIGHT[team], C, team)
			for i in 20:
				w.kill(unit("skitter", C + Vector2(20, 0), foe), a)
			await run(0.2)
			near("Veteran Ranks" + x, a.max_hp, a.d.hp * hp_m(team) * 1.02)
			Run.veterans[team][a.type] = 99999
			w.recalc_stats()
			near("Veteran Ranks have a limit" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("veteran", 2) / 100 * n))

			await own(team, "blood_rush", n)
			a = unit(DB.LIGHT[team], C + Vector2(6, 0), team)
			await run(0.1)
			for i in 3:
				w.kill(unit("skitter", C, foe), null)
			near("Blood Rush needs four kills" + x, a.haste(), 1)
			w.kill(unit("skitter", C, foe), null)
			near("Blood Rush" + x, a.haste(), 2)
			near("Blood Rush lasts" + x, a.rush_until - w.time, inum("blood_rush", 3) * n)

			await own(team, "shutters", n)
			var hut := w.place_building(team, "habitat", C)
			w.hit(hut, 1e6, null)
			ok("Panic Shutters save the building" + x, not hut.dead and hut.hp >= 1)
			var left: float = hut.hp
			w.hit(hut, 1e6, null)
			ok("Panic Shutters hold" + x, not hut.dead and hut.hp == left)
			await run(5.0 * n + 0.3)
			w.hit(hut, 1e6, null)
			ok("Panic Shutters need a minute" + x, hut.dead)

			await own(team, "guard_dog", n)
			a = unit(DB.LIGHT[team], C, team)
			a.carried_credits = 1
			Run.credits = 1000
			w.buy_chest(w.add_chest("small", C + Vector2(2, 0)), a)
			ok("Guard Dog" + x, alive(GUN[team], team).size() == 1)
			await run(inum("guard_dog") * Run.count(team, "guard_dog") - 1.0)     # the chest may have held another one
			ok("Guard Dog stays" + x, alive(GUN[team], team).size() == 1)
			await run(1.3)
			ok("Guard Dog leaves and frees the ground" + x, alive(GUN[team], team).is_empty() and not w.solid(C + Vector2(2, 0)))

			await own(team, "broodcore", n)
			w.kill(unit(HEAVY[team], C, team), null)
			near("Broodcore" + x, alive(DB.LIGHT[team], team).size(), 2 * n)

			await own(team, "dead_switch", n)
			t = dummy(C + Vector2(4, 0), foe)
			w.kill(unit(DB.LIGHT[team], C, team), t)
			await run(2.5)
			near("Dead Man's Switch daggers" + x, t.hits.size(), inum("dead_switch") * n)
			near("Dead Man's Switch damage" + x, t.hits[0], inum("dead_switch", 1))

			await own(team, "second_wind", n)
			var h := w.place_building(DB.ENEMY, "heart", Vector2(100.5, 30.5))
			var home: Vector2 = World.START if team == DB.PLAYER else h.pos
			var back := 0
			for i in 1000:
				w.kill(unit(DB.LIGHT[team], C, team), null)
				for u in alive(DB.LIGHT[team], team):
					back += 1
					if back == 1:
						ok("Second Wind returns to the base" + x, u.pos.distance_to(home) < 12)
					w._forget(u)
					u.queue_free()
				if i % 100 == 0:
					await get_tree().physics_frame
			near("Second Wind chance" + x, back / 1000.0, 1 - pow(1 - inum("second_wind") / 100, n), 0.15)

			await own(team, "ghosts", n)
			back = 0
			for i in 2000:
				w.kill(unit("skitter", C, foe), null)
				for u in alive("skitter", team):
					if u.summon:
						back += 1
						w._forget(u)
						u.queue_free()
				if i % 100 == 0:
					await get_tree().physics_frame
			near("Ghost Platoon chance" + x, back / 2000.0, inum("ghosts") / 100 * n, 0.25)
			for i in 600:
				w.kill(unit("skitter", C, foe), null)
			ok("Ghost Platoon has a limit" + x, alive("skitter", team).size() <= World.MAX_GHOSTS and alive("skitter", team).size() > 0)
			var used := w.supply_used()
			ok("Ghosts need no supply" + x, used == 0)
			var ghost: Unit = alive("skitter", team)[0]
			var sum := w.ents.size()
			w.kill(ghost, null)
			ok("A ghost's death sets nothing off" + x, w.ents.size() == sum - 1)
			await run(31.0)
			ok("Ghosts fade" + x, alive("skitter", team).is_empty())

			await own(team, "explodes", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(1.2, 0), foe)
			await run(0.04)
			t.hits.clear()
			w.attack(a, t)
			near("Everything Explodes" + x, total(t), a.st.dmg * (1 + inum("explodes") / 100 * n))

			await own(team, "dice", n)
			near("Loaded Dice" + x, share(5000, func(): pass, func(): return w.chance(team, 0.2)), 1 - pow(0.8, n + 1), 0.1)
			near("Loaded Dice don't help the other side" + x, share(5000, func(): pass, func(): return w.chance(foe, 0.2)), 0.2, 0.15)

			for type in [DB.LIGHT[team], GUN[team]]:
				await own(team, "twin_barrels", n)
				a = unit(type, C, team) if U.has(type) else w.place_building(team, type, C)
				t = dummy(C + Vector2(1.4 if type == "skitter" else 4.0, 0), foe)
				a.st = a.st.duplicate()
				a.st.range = maxf(a.st.range, 2.0)
				w.attack(a, t)
				await run(0.8)
				var t2 := dummy(C + Vector2(0, 1.4 if type == "skitter" else 4.0), foe)
				await run(0.2)
				t2.hits.clear()
				a.set("cd", 99.0)
				a.target = null
				w.projectiles.clear()
				w.attack(a, t)
				near("Twin Barrels on %s" % type + x, w.projectiles.filter(func(p): return p.target == t2).size() if type == "spine" else t2.hits.size(), n)

			await own(team, "gyro_treads", n)
			a = unit(HEAVY[team], C, team)
			near("Gyro Treads speed" + x, a.st.speed, a.d.speed * (1 + inum("gyro_treads") / 100 * n))
			t = dummy(C + Vector2(8, 1.8), foe)
			a.give({k = "move", p = C + Vector2(25, 0)})
			await run(6.0)
			ok("Gyro Treads: attacks on the move" + x, not t.hits.is_empty() and a.pos.x > C.x + 10)
			if team == DB.PLAYER:
				a.ability_cd = 0
				a.use_ability()
				ok("Gyro Treads: moves in Siege Mode" + x, a.sieged and is_equal_approx(a.speed(), a.st.speed * 0.5))

			await own(team, "orbital", n)
			unit("worker" if team == DB.PLAYER else "skitter", C, team).give({k = "hold"})
			t = dummy(C + Vector2(5, 0), foe)
			var hidden := dummy(C + Vector2(40, 0), foe)
			await until(func(): return not t.hits.is_empty(), 15.0)
			t.hits.clear()
			await run(inum("orbital") * 3 + 0.5)
			near("Orbital Contract strikes" + x, t.hits.filter(func(v): return v > 20).size(), 3 * n)
			near("Orbital Contract damage" + x, t.hits.max(), inum("orbital", 1))
			ok("Orbital Contract only hits what is in sight" + x, hidden.hits.is_empty())

			await own(team, "contagion", n)
			a = unit(DB.LIGHT[team], C, team)
			friend = unit(HEAVY[team], C + Vector2(4, 0), team)
			far = unit(HEAVY[team], C + Vector2(9, 0), team)
			await run(0.1)
			w.kill(unit("skitter", C + Vector2(1, 0), foe), a)
			near("Contagious Courage" + x, friend.drive_t, inum("contagion", 3) * n)
			ok("Contagious Courage has a limit" + x, far.drive_t == 0)

	# every item must appear above by name
	var text := FileAccess.get_file_as_string("res://tests/rules.gd")
	for id in DB.ITEMS:
		if not ('own(team, "%s"' % id) in text:
			tested[id] = false
	ok("Every item is tested in both hands", tested.is_empty(), str(tested.keys()))


# ---------------------------------------------------------------- hive rules
func _hive() -> void:
	# the hive knows only what it has seen
	await arena()
	var mem := w.ai.memory
	var far := w.place_building(DB.PLAYER, "barracks", Vector2(60, 60))
	mem.look()
	ok("Unseen, the hive knows nothing", mem.known.is_empty() and mem.shares().is_empty())
	w.ai.wave_t = 0.0
	w.ai.tick(1.0)
	ok("so it holds its attack", w.ai.wave_no == 0 and w.ai.wave_t == 0.0)
	w.add_chest("small", Vector2(62, 66))
	w.add_chest("small", Vector2(20, 20))
	mem.look()
	ok("It doesn't know the chests either", mem.chests.is_empty())
	var eye := unit("skitter", Vector2(66, 60), DB.ENEMY)
	await run(0.1)
	mem.look()
	ok("What a Skitter sees, the hive knows", mem.known.size() == 1 and mem.known.has(far.id) and mem.chests.size() == 1)
	ok("and it goes there", w.ai.pick_goal() == far.pos)
	w._forget(eye)
	eye.queue_free()
	await run(0.1)
	var gone := far.id
	w.kill(far, null)
	await run(0.1)
	mem.look()
	ok("A building lost out of sight is still believed in", mem.known.has(gone))
	eye = unit("skitter", Vector2(66, 60), DB.ENEMY)
	await run(0.1)
	mem.look()
	ok("until the hive looks again", not mem.known.has(gone))
	# breeding against what it saw
	mem.known.clear()
	var mix := {skitter = 4, spitter = 3, brute = 2, wasp = 2}
	ok("It breeds the usual mix at first", mem.counter(mix) == mix)
	for i in 4:
		mem.known[-10 - i] = {type = "gunship", pos = Vector2(70, 70), t = w.time, building = false}
	var lean := mem.counter(mix)
	ok("Gunships call for Spitters, not Brutes", lean.spitter > 2.5 * mix.spitter and lean.brute < 0.5 * mix.brute)
	mem.known.clear()
	for i in 4:
		mem.known[-10 - i] = {type = "crawler", pos = Vector2(70, 70), t = w.time, building = false}
	ok("Crawlers call for Wasps", mem.counter(mix).wasp > 3.0 * mix.wasp)
	# weak spots
	mem.known.clear()
	mem.known[-1] = {type = "barracks", pos = Vector2(40, 60), t = w.time, building = true}
	mem.known[-2] = {type = "barracks", pos = Vector2(80, 60), t = w.time, building = true}
	for i in 3:
		mem.known[-3 - i] = {type = "turret", pos = Vector2(41, 60), t = w.time, building = true}
	ok("Of two alike it picks the unguarded one", mem.targets()[0].pos == Vector2(80, 60))
	mem.known.clear()
	w.ai._scout()
	ok("A scout sets out and comes back", eye.orders.size() == 6 and eye.orders[0].k == "move")
	await until(func(): return mem.found(), 200.0)
	ok("and finds the base", mem.found())
	# a stage that drags on comes to a head
	await arena()
	var calm_cap := 0.0
	w.time = EnemyAI.PATIENCE - 10.0
	ok("The hive is patient for 12 minutes", w.ai.rage() == 0.0)
	calm_cap = w.ai.cap()
	w.time = EnemyAI.PATIENCE + 300.0
	ok("Then its army grows every minute", w.ai.rage() == 5.0 and w.ai.cap() > calm_cap * 1.5)
	var pack: Array = range(10).map(func(i): return unit("skitter", Vector2(100 + i, 30), DB.ENEMY))
	w.ai._attack_wave()
	ok("and all of it attacks", pack.all(func(u): return not u.orders.is_empty()))
	# items reach units and buildings that come later, and stack over the stages
	await arena()
	var old := w.place_building(DB.PLAYER, "turret", C)
	var trooper := unit("trooper")
	for i in 2:
		Run.add_item("gyro_mount")
		Run.add_item("hollow_rounds")
	var fresh := w.place_building(DB.PLAYER, "turret", C + Vector2(6, 0))
	near("An item reaches the buildings that stand", old.st.rate, DB.BUILDINGS.turret.rate / 1.4)
	near("And those built afterwards", fresh.st.rate, DB.BUILDINGS.turret.rate / 1.4)
	near("And units, old and new", trooper.st.dmg + unit("trooper").st.dmg, 2 * DB.UNITS.trooper.dmg * 1.3)
	w.kill(w.place_building(DB.ENEMY, "heart", Vector2(90.5, 40.5)), null)
	await next_stage()
	await run(3.5)
	Run.add_item("gyro_mount")
	near("Stacks carry on over the stages", alive("turret", DB.PLAYER)[0].st.rate, DB.BUILDINGS.turret.rate / 1.6)

	# both sides draw from one pool
	var ids := {}
	for i in 4000:
		ids[Run.roll_item([0.4, 0.4, 0.2])] = true
	ok("One pool for everything", ids.size() == DB.ITEMS.size(), "%d of %d" % [ids.size(), DB.ITEMS.size()])

	# item damage doesn't set items off
	var all := {}
	for id in DB.ITEMS:
		all[id] = 2
	await arena(all, all)
	var d := dummy(C + Vector2(20, 0))
	var a := unit("trooper")
	w.hit(d, 10.0, a, true)
	ok("Item damage gets no bonus from items", d.hits.size() == 1 and is_equal_approx(d.hits[0], 10.0) and d.marks.is_empty())

	await arena()
	var br := unit("brute", C, DB.ENEMY)
	var hp0 := br.max_hp
	Run.time += 3600
	await run(11.0)
	near("Hive health grows with time without a new item", br.max_hp, DB.UNITS.brute.hp * Run.enemy_hp_mult(), 0.01)
	ok("Growth keeps the health share", br.max_hp > hp0 and is_equal_approx(br.hp, br.max_hp))


# ------------------------------------------------- buildings that came later
func _buildings() -> void:
	var B := DB.BUILDINGS
	ok("The Foundry makes Crawlers, the Airfield Gunships", B.foundry.trains == ["crawler"] and B.airfield.trains == ["gunship"])
	ok("The Workshop offers all research", B.workshop.trains == DB.RESEARCH.keys())
	var keys := Hud.BUILD_LIST.map(func(x): return x[1])
	var all: Array = B.keys().filter(func(t): return B[t].has("ore"))
	ok("Every building is on the card, each with its own key", all.all(func(t): return Hud.BUILD_LIST.any(func(x): return x[0] == t))
		and keys.all(func(k): return keys.count(k) == 1 and k in Hud.CARD_KEYS and not k in [KEY_A, KEY_S, KEY_D]))

	# Airfield
	await arena()
	var a := w.place_building(DB.PLAYER, "airfield", C)
	var up := unit("gunship", C + Vector2(5, 0))
	var ground := unit("crawler", C + Vector2(5, 3))
	up.hp = 50
	ground.hp = 50
	await run(5.0)
	near("An Airfield repairs Gunships", up.hp - 50, B.airfield.repair * 5, 0.12)
	near("But nothing on the ground", ground.hp, 50)
	for i in 3:
		w.place_building(DB.PLAYER, "habitat", C + Vector2(-20, i * 4))
	ok("It trains Gunships only", a.train("gunship") == "" and a.train("crawler") != "" and a.queue == ["gunship"])

	# Workshop
	await arena()
	var shop := w.place_building(DB.PLAYER, "workshop", C + Vector2(0.5, 0.5))
	var two := w.place_building(DB.PLAYER, "workshop", C + Vector2(8.5, 0.5))
	var t := unit("trooper")
	var d1: Dictionary = DB.RESEARCH.trooper_arms_1
	var supply := w.supply_used()
	ok("Levels come in order", shop.train("trooper_arms_2") != "" and shop.queue.is_empty() and Run.ore == 5000)
	ok("Research goes into the queue and costs its price", shop.train("trooper_arms_1") == "" and Run.ore == 5000 - d1.ore and Run.flux == 5000 - d1.flux)
	ok("It takes no supply", w.supply_used() == supply)
	ok("Nobody researches it twice", two.train("trooper_arms_1") != "" and two.train("trooper_arms_2") == "")
	two.cancel_last()
	shop.cancel_last()
	ok("Cancelling refunds it all", Run.ore == 5000 and Run.flux == 5000 and w.next_research("trooper_arms") == "trooper_arms_1")
	shop.train("trooper_arms_1")
	await run(d1.time + 0.2)
	near("Trooper Weapons 1", t.st.dmg, DB.UNITS.trooper.dmg * (1 + num(d1.desc) / 100))
	ok("The next level is up", w.next_research("trooper_arms") == "trooper_arms_2")
	var gun := w.place_building(DB.PLAYER, "turret", C + Vector2(0, 8))
	for id in DB.RESEARCH:
		Run.research[id] = true
	w.recalc_stats()
	near("All levels: Mender armour", unit("mender").st.armor, 3)
	near("All levels: Crawler health", unit("crawler").max_hp, DB.UNITS.crawler.hp * 1.24)
	near("All levels: Gunship damage", w.stats[0].gunship.dmg, DB.UNITS.gunship.dmg * 1.45)
	near("All levels: Sentry", gun.st.dmg, B.turret.dmg * 1.45)
	near("All levels: Sentry range", gun.st.range, B.turret.range + 1.5)
	near("The hive gets nothing from it", w.stats[1].trooper.dmg, DB.UNITS.trooper.dmg * Run.enemy_dmg_mult())
	ok("Then there is nothing left", w.next_research("trooper_arms") == "")

	# Uplink
	await arena()
	Run.ore = 1000
	near("Selling without an Uplink", Run.sell("ore", 10), 5)
	Run.market.ore = 1.0
	var c1 := w.add_chest("small", C + Vector2(B.uplink.scan - 2, 0))
	var c2 := w.add_chest("small", C + Vector2(0, B.uplink.scan + 4))
	var pit := w.place_building(DB.ENEMY, "spawner", C + Vector2(20.5, 20.5))
	var courier := unit("courier", C + Vector2(20, 0), DB.ENEMY)
	courier.give({k = "hold"})
	var half := w.place_building(DB.PLAYER, "uplink", C + Vector2(0.5, 0.5), 0.5)
	await run(0.7)
	ok("Half an Uplink does nothing", not c1.known and Run.uplinks == 0 and courier.slow_t == 0)
	half.work(100)
	await run(0.7)
	ok("An Uplink shows chests in range", c1.known and not c2.known)
	ok("And hive buildings", pit.seen)
	near("It slows Couriers", courier.speed(), courier.st.speed * (1 - num(B.uplink.desc, 1) / 100))
	near("Sales pay more", Run.price("ore"), Run.ORE_PRICE * (1 + num(B.uplink.desc, 2) / 100))
	for i in 4:
		w.place_building(DB.PLAYER, "uplink", C + Vector2(0.5 + 5 * i, -9.5))
	near("Up to three count", Run.price("ore"), Run.ORE_PRICE * 1.3)
	for u in alive("uplink", DB.PLAYER):
		w.kill(u, null)
	near("And none when they are gone", Run.price("ore"), Run.ORE_PRICE)

	# Mortar
	await arena()
	var m := w.place_building(DB.PLAYER, "mortar", C)
	unit("worker", C + Vector2(9, 3)).give({k = "hold"})
	var close_by := dummy(C + Vector2(3, 0))
	var far := dummy(C + Vector2(12, 0))
	var beside := dummy(C + Vector2(12, 1.8))
	var flyer := dummy(C + Vector2(8, 0), DB.ENEMY, 0.0, "wasp")
	await run(12.0)
	ok("A Mortar hits far away, with splash", far.hits.size() >= 3 and beside.hits.size() >= 3, "%d hits" % far.hits.size())
	ok("But not what is close, and nothing in the air", close_by.hits.is_empty() and m.target != close_by and m.target != flyer)
	near("Mortar damage", far.hits[0], B.mortar.dmg)
	ok("It outranges Spitters and Spines", B.mortar.range > DB.UNITS.spitter.range + 4 and B.mortar.range > B.spine.range + 4)

	# lift-off
	await arena()
	for x in [["airfield", 10], ["workshop", 15], ["uplink", 20], ["mortar", 25]]:
		w.place_building(DB.PLAYER, x[0], w.snap(x[0], World.START + Vector2(x[1], 0)))
	w.place_building(DB.PLAYER, "workshop", World.START + Vector2(12, -10), 0.4)
	Run.research = {trooper_arms_1 = true}
	alive("workshop", DB.PLAYER)[0].train("trooper_arms_2")
	Run.items = {guard_dog = 1}
	w._guard_dog(DB.PLAYER, World.START + Vector2(0, -14))
	w.kill(w.place_building(DB.ENEMY, "heart", Vector2(90.5, 40.5)), null)
	await next_stage()
	await run(4.0)
	ok("The new buildings travel, finished or not", ["airfield", "uplink", "mortar"].all(func(ty): return alive(ty, DB.PLAYER).size() == 1) and alive("workshop", DB.PLAYER).size() == 2)
	ok("Research stays, and a level in the queue is refunded", Run.research.size() == 1 and Run.ore == 5000 and w.next_research("trooper_arms") == "trooper_arms_2")
	ok("The Uplink still works, the Guard Dog stayed behind", Run.uplinks == 1 and alive("turret", DB.PLAYER).is_empty())

	# Hoard
	await arena()
	var heart := w.place_building(DB.ENEMY, "heart", C + Vector2(0.5, 0.5))
	w.ai.money = 0
	w.ai.deposit(100)
	var plain := w.ai.money
	var hoard := w.place_building(DB.ENEMY, "hoard", C + Vector2(0.5, 14.5))
	w.ai.money = 0
	w.ai.deposit(100)
	near("A Hoard earns the hive more", w.ai.money / plain, 1 + num(B.hoard.desc) / 100)
	for round_ in 2:
		w.ai.money = 1000
		w.ai.courier_t = 0
		var ch := w.add_chest("small", C + Vector2(14, 6))
		chests_seen()
		await until(func(): return Entity.ok(w.ai.courier), 2.0)
		courier = w.ai.courier
		await until(func(): return ch.opened, 15.0)
		ok("With a Hoard, the item comes when the Courier is home", Run.enemy_items.size() == 0 and courier.carried_item != "")
		if round_ == 0:
			var where := courier.pos
			w.kill(courier, null)
			ok("Killed on the way back, it drops its chest", Run.enemy_items.is_empty() and w.chests.size() == 1 and w.chests[0].cost == 0 and w.chests[0].known and w.chests[0].pos.distance_to(where) < 2)
			w.chests[0].queue_free()
			w.chests.clear()
		else:
			await until(func(): return alive("courier").is_empty(), 25.0)
			ok("Home, it hands the item in", Run.enemy_items.size() == 1 and Run.enemy_chests == 2)
	Run.add_item("leech", true)
	Run.add_item("leech", true)
	w.kill(hoard, null)
	ok("Without its Hoard the hive loses its last item", Run.count(DB.ENEMY, "leech") == 1 and w.chests.is_empty())
	Run.enemy_items = {}
	Run.enemy_log = []
	w.kill(w.place_building(DB.ENEMY, "hoard", C + Vector2(0.5, 14.5)), null)
	ok("Or leaves a free chest if there is none", w.chests.size() == 1 and w.chests[0].cost == 0 and w.phase == World.Phase.PLAY)

	# Shroud
	Run.items_changed.emit()
	var veil := w.place_building(DB.ENEMY, "shroud", C + Vector2(8, 0))
	var bug := unit("brute", C + Vector2(8, 5), DB.ENEMY)
	var off := unit("brute", C + Vector2(8, 25), DB.ENEMY)
	for e in [bug, off]:
		e.give({k = "hold"})
	await run(0.8)
	for e in [bug, off, heart, veil]:
		e.hp = e.max_hp
		w.hit(e, 100.0, null)
	near("A Shroud covers the hive's units", bug.max_hp - bug.hp, 100 * (1 - num(B.shroud.desc, 1) / 100) - bug.st.armor)
	near("And its buildings", heart.max_hp - heart.hp, 100 * (1 - num(B.shroud.desc, 1) / 100) - heart.st.armor)
	near("Not itself", veil.max_hp - veil.hp, 100)
	near("Nor what is far away", off.max_hp - off.hp, 100 - off.st.armor)
	w.kill(veil, null)
	await run(0.8)
	bug.hp = bug.max_hp
	w.hit(bug, 100.0, null)
	near("Dead, it covers nothing", bug.max_hp - bug.hp, 100 - bug.st.armor)

	# hive bases differ
	var kinds := {}
	for stage in range(1, 6):
		for i in 6:
			close()
			Run.reset(1)
			Run.stage = stage
			w = World.new()
			add_child(w)
			var h := alive("hoard").size()
			var s := alive("shroud").size()
			kinds["%d/%d" % [h, s]] = true
			if stage == 1:
				if h != 1 or s != 0:
					ok("Stage 1 has a Hoard", false, "%d %d" % [h, s])
			elif s < 1 or h + s != w.stage.extras.size():
				ok("Stage %d has its special buildings" % stage, false, "%d %d" % [h, s])
	ok("Bases differ from run to run", kinds.size() >= 5, str(kinds.keys()))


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
	Run.ore = 0
	Run.credits = 80
	ok("Buying ore costs one credit each", Run.buy_ore(50) == 50 and Run.ore == 50 and Run.credits == 30)
	ok("Can't buy more than the credits allow", Run.buy_ore(50) == 30 and Run.credits == 0 and Run.buy_ore(50) == 0 and Run.ore == 80)
	Run.uplinks = 3
	Run.market.ore = 1.0
	ok("Buying and selling again always loses", Run.price("ore") < 0.9)
	Run.uplinks = 0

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
	chests_seen()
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
	chests_seen()
	await until(func(): return Entity.ok(w.ai.courier), 2.0)
	ok("Then the next one can go", Entity.ok(w.ai.courier))
	w.kill(w.ai.courier, null)
	near("A dead Courier pays its credits", Run.credits, c.cost)
	ok("And the chest stays", not c.opened)
	await run(0.2)
	w.ai.money = c.cost
	w.ai.courier_t = 0
	chests_seen()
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
		var crew: Array = w.mine().filter(func(e): return not e.is_building)
		var piled := 0
		for i in crew.size():
			for k in i:
				piled += int(crew[i].air == crew[k].air and crew[i].pos.distance_to(crew[k].pos) < (crew[i].radius + crew[k].radius) * 0.9)
		ok("Units come down side by side" + x, piled == 0, "%d pairs overlap" % piled)
		ok("and stay where they came down" + x, crew.all(func(u): return u.home.distance_to(u.pos) < 0.1))
		ok("and clear of ore" + x, crew.all(func(u): return w.nodes.all(func(n): return n.pos.distance_to(u.pos) > u.radius + 1.0)))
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
	var all := {}
	for id in DB.ITEMS:
		all[id] = 1
	best = INF
	for i in 2:
		best = minf(best, await _measure(all, all))
	ok("With every item on both sides", best < 4.0, "best median %.2f ms, limit 4" % best)


func _measure(items := {twin_barrels = 1, volatile = 1, cluster = 1, arc_coil = 1}, hive := {glands = 1}) -> float:
	await arena(items, hive, 5)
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
