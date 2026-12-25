extends Node
## Proves that the rules do what db.gd says. PASS/FAIL per case, exit code 1 on failure.
## godot --headless --fixed-fps 30 res://tests/rules.tscn [-- items hive buildings abilities economy chests stages maps paths choices changes features perf fights]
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
	for s in ["items", "hive", "buildings", "abilities", "economy", "chests", "stages", "maps", "paths", "choices", "changes", "features", "perf", "fights"]:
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


## An open map with only the first Keep on it, a passive hive, and these items.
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
	for f in w.finds:
		f.queue_free()
	w.finds.clear()
	for n in w.nodes.duplicate():
		if n.pos.distance_to(World.START) > 24:
			w.nodes.erase(n)
			w.by_id.erase(n.id)
			n.queue_free()
	for g in [w.grid, w.ways, w.rough]:
		g.fill_solid_region(Rect2i(4, 4, 120, 120), false)
	w.blocked_build.clear()
	w.pockets.clear()
	for n in w.nodes:
		w.block_building_near(n)
		w.block_disc(n.pos, ResourceNode.MINE_R if n.kind == "gold" else 0.6)
	w.seal_pockets(World.START + Vector2(0, 5))
	for e in w.ents:
		w.set_cells(e.cell, e.size, true)
	w.reveal_all()
	w.stage = w.stage.duplicate()
	w.stage.merge({rate = 0.0, gatherers = 0}, true)
	w.ai.wave_t = 1e9
	w.ai.courier_t = 1e9
	w.ai.growth = 0.0
	w.ai.money = 0.0
	Run.gold = 5000
	Run.wood = 5000


## As if the hive had seen every chest: Loot runners go only to those.
func chests_seen() -> void:
	for c in w.chests:
		w.ai.memory.chests[c.id] = true


func unit(type: String, at := C, team := DB.PLAYER) -> Unit:
	return w.spawn_unit(team, type, at)


func dummy(at: Vector2, team := DB.ENEMY, r := 0.0, type := "labourer") -> Dummy:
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
const HEAVY := ["wagon", "tusker"]
const SUPPORT := ["friar", "potter"]
const FLYER := ["owl", "vulture"]
const GUN := ["watchtower", "spike_tower"]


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
				near("Barbed Bolts on %s" % l + x, w.stats[team][l].dmg, U[l].dmg * dmg_m(team) * (1 + inum("hollow_rounds") / 100 * n))
			near("Barbed Bolts leave others alone" + x, w.stats[team].potter.dmg, U.potter.dmg * dmg_m(team))

			await own(team, "plating", n)
			a = unit(HEAVY[team], C, team)
			near("Cauldron Lids health" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("plating") / 100 * n))
			w.hit(a, 40.0, null)
			near("Cauldron Lids armour" + x, a.max_hp - a.hp, 40 - a.d.armor - inum("plating", 1) * n)

			await own(team, "servo_boots", n)
			near("Stolen Boots" + x, await pace(unit(DB.LIGHT[team], C, team)), U[DB.LIGHT[team]].speed * (1 + inum("servo_boots") / 100 * n), 0.02)
			near("Stolen Boots leave flyers alone" + x, w.stats[team][FLYER[team]].speed, U[FLYER[team]].speed)

			await own(team, "scope", n)
			a = unit("crossbow", C, team)
			t = dummy(C + Vector2(20, 0), foe)
			for i in 4000:
				w.hit(t, 10.0, a)
			near("Glass Eye chance" + x, t.hits.filter(func(h): return h > 15).size() / 4000.0, inum("scope") / 100 * n, 0.15)

			await own(team, "dressing", n)
			a = unit(FLYER[team], C, team)
			a.hp = 5
			var t0 := w.time
			await run(5.0)
			near("Herbal Paste" + x, (a.hp - 5) / (w.time - t0), inum("dressing") * n, 0.03)

			await own(team, "turbine", n)
			if team == DB.PLAYER:
				var keep := w.main_core()
				keep.train("villager")
				t0 = w.time
				await until(func(): return keep.queue.is_empty(), 30.0)
				near("Louder Bell" + x, w.time - t0, U.villager.time * pow(1 - inum("turbine") / 100, n), 0.02)
			else:
				w.stage.merge({rate = 0.5}, true)
				w.time = 0.0
				w.ai.growth = 0.0
				for i in 10:
					w.ai._t = 0.0
					w.ai.tick(0.0)
				near("Louder Bell: the hive grows faster" + x, w.ai.growth, 0.5 * 0.5 * 10 / pow(1 - inum("turbine") / 100, n), 0.02)

			await own(team, "gyro_mount", n)
			a = w.place_building(team, GUN[team], C)
			near("Greased Winch health" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("gyro_mount", 1) / 100 * n))
			near("Greased Winch rate" + x, 1.0 / a.st.rate, (1 + inum("gyro_mount") / 100 * n) / a.d.rate)

			await own(team, "titan_picks", n)
			a = unit(["villager", "labourer"][team], World.START + Vector2(-4, 4), team)
			w._send_mining(a)
			await until(func(): return a.cargo > 0, 25.0)
			near("Bigger Buckets" + x, a.cargo, 5 + inum("titan_picks") * n)

			await own(team, "lucky_coin", n)
			w.kill(unit("goblin", C, foe), null)
			near("Loose Purses" + x, (Run.gold - 5000) if team == DB.PLAYER else w.ai.money, inum("lucky_coin") * n)

			await own(team, "salvo", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(20, 0), foe)
			w.hit(t, 10.0, a)
			t.hp = t.max_hp * 0.5
			t.log_hp = t.hp
			w.hit(t, 10.0, a)
			near("Rude Greeting on a fresh target" + x, t.hits[0], 10 * (1 + inum("salvo") / 100 * n))
			near("Rude Greeting ends" + x, t.hits[1], 10)

			await own(team, "sticky", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(1.3, 0), foe)
			var got := share(3000, func(): w._bursts.clear(); w.attack(a, t), func(): return not w._bursts.is_empty())
			near("Tar and Powder chance" + x, got, inum("sticky") / 100 * n, 0.2)
			w.bolts.clear()
			w.kill(a, null)
			w._bursts = [{t = 1.0, p = t.pos, r = 1.4, dmg = inum("sticky", 2) / 100 * a.st.dmg, team = team, on = t, src = a}]
			t.hits.clear()
			await run(1.2)
			near("Tar and Powder go off after their owner died" + x, total(t), inum("sticky", 2) / 100 * U[DB.LIGHT[team]].dmg * dmg_m(team))

			await own(team, "flash_fuel", n)
			a = unit("tusker", C + Vector2(2, 0), foe)
			var far := unit("tusker", C + Vector2(7, 0), foe)
			await run(0.1)
			w.kill(unit("goblin", C, foe), null)
			await run(4.0)
			near("Lamp Oil" + x, a.max_hp - a.hp, inum("flash_fuel", 1) * inum("flash_fuel", 2) * n)
			ok("Lamp Oil only burns what is close" + x, far.hp == far.max_hp)

			await own(team, "dig_in", n)
			a = unit(HEAVY[team], C, team)
			a.give({k = "hold"})
			a.hp = a.max_hp * 0.5
			await run(1.8)
			ok("Packed Lunch waits" + x, is_equal_approx(a.hp, a.max_hp * 0.5))
			await run(0.4)
			var h0: float = a.hp
			await run(4.0)
			near("Packed Lunch" + x, (a.hp - h0) / a.max_hp / 4.0, inum("dig_in", 1) / 100 * n, 0.03)

			await own(team, "ablative", n)
			a = unit(HEAVY[team], C, team)
			await run(1.5)
			near("Straw Padding" + x, a.shield, a.max_hp * inum("ablative") / 100 * n)
			w.hit(a, a.shield + a.st.armor, null)
			await run(5.0)
			ok("Straw Padding stays down for a while" + x, a.shield <= 0.001)
			await run(2.5)
			near("Straw Padding comes back" + x, a.shield, a.max_hp * inum("ablative") / 100 * n)

			await own(team, "rally_flag", n)
			a = unit(DB.LIGHT[team], C + Vector2(4, 0), team)
			w.place_building(DB.ENEMY, "great_hall", Vector2(100.5, 30.5))
			w.kill(w.place_building(foe, "cottage", C), null)
			await run(0.6)
			near("Victory Banner" + x, a.haste(), 1 + (inum("rally_flag", 2) + inum("rally_flag", 3) * (n - 1)) / 100)
			near("Victory Banner speed" + x, a.speed(), a.st.speed * (1 + (inum("rally_flag", 2) + inum("rally_flag", 3) * (n - 1)) / 100))
			await run(21.0)
			near("Victory Banner ends" + x, a.haste(), 1)
			if team == DB.PLAYER:
				w.building_finished(w.place_building(team, "cottage", C + Vector2(0, 6)))
				ok("Victory Banner for a finished building" + x, w._flags.size() == 1)

			await own(team, "two_for_one", n)
			near("Twins" + x, share(4000, func(): pass, func(): return w.comes_as_pair(team, DB.LIGHT[team])), inum("two_for_one") / 100 * n, 0.15)
			ok("Twins is only for light units" + x, not range(500).any(func(_i): return w.comes_as_pair(team, HEAVY[team])))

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
			near("Bottled Storm chance" + x, got, inum("arc_coil") / 100 * n, 0.15)
			near("Bottled Storm targets" + x, seen[1], inum("arc_coil", 1))

			await own(team, "cluster", n)
			a = unit(HEAVY[team], C, team)
			t = dummy(C + Vector2(5.0 if team == 0 else 4.8, 0), foe, 3.0)
			w.attack(a, t)
			await run(1.0)
			ok("Splitting Stones" + x, t.hits.size() >= 1 + 2 * n, "%d hits" % t.hits.size())

			await own(team, "rocket_pods", n)
			a = unit(FLYER[team], C, team)
			t = dummy(C + Vector2(4, 0), foe)
			got = share(3000, func(): w.projectiles.clear(); w.attack(a, t), func(): return w.projectiles.any(func(p): return p.tag == "missile"))
			near("Spare Fireworks chance" + x, got, inum("rocket_pods") / 100 * n, 0.15)

			await own(team, "glands", n)
			a = unit(SUPPORT[team], C, team)
			if team == DB.PLAYER:
				t = dummy(C + Vector2(2, 0), team)
				var t2 := dummy(C + Vector2(2.8, 0), team)
				t.hp = 1000
				t2.hp = 2000
				await until(func(): return t.hp > 1000, 3.0)
				ok("Wide Ladles: heals splash" + x, t2.hp > 2000)
			else:
				t = dummy(C + Vector2(4, 0), foe)
				var t2 := dummy(C + Vector2(5.2, 0), foe)
				await until(func(): return not t.hits.is_empty(), 6.0)
				ok("Wide Ladles: acid splashes" + x, not t2.hits.is_empty())

			await own(team, "emitter", n)
			a = unit(SUPPORT[team], C, team)
			var friend := unit(HEAVY[team], C + Vector2(3, 0), team)
			await run(1.0)
			near("Lucky Charms waits for a fight" + x, friend.shield, 0)
			w.hit(friend, 10.0, null)
			await until(func(): return friend.shield > 0, 7.0)
			near("Lucky Charms" + x, friend.shield, inum("emitter", 1) * n)

			await own(team, "capacitor", n)
			near("Quick Hands without an ability" + x, w.stats[team].vulture.rate, U.vulture.rate / (1 + inum("capacitor", 1) / 100 * n))
			if team == DB.PLAYER:
				a = unit("crossbow")
				a.use_ability()
				near("Quick Hands" + x, a.ability_cd, DB.ABILITIES.overdrive.cd * pow(1 - inum("capacitor") / 100, n))

			await own(team, "volatile", n)
			t = dummy(C, foe)
			w.kill(unit("goblin", C + Vector2(1.5, 0), foe), null)
			await run(0.4)
			near("Explosive Porridge" + x, total(t), inum("volatile") * n)

			await own(team, "leech", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(20, 0), foe)
			a.hp = 1
			w.hit(t, 100.0, a)
			near("Thirsty Blades" + x, a.hp - 1, inum("leech") * n)

			await own(team, "barbed", n)
			for who in [unit(HEAVY[team], C, team), w.place_building(team, "cottage", C + Vector2(20, 0))]:
				if who is Unit:
					who.cd = 9.0     # its own gun would add hits
				var ring := []
				for i in 7:
					ring.append(dummy(who.pos + Vector2.from_angle(i) * 4, foe))
				await run(0.2)
				w.hit(who, 5.0, ring[0])
				w.hit(who, 5.0, ring[0])
				near("Hedgehog Armour on %s" % who.type + x, ring.filter(func(d): return d.hits.size() == 1 and is_equal_approx(d.hits[0], inum("barbed", 2) * n)).size(), inum("barbed"))

			await own(team, "stasis", n)
			a = w.place_building(team, GUN[team], C)
			var prey := unit("tusker", C + Vector2(20, 0), foe)
			w.hit(prey, 5.0, a)
			near("Sticky Mud" + x, prey.speed(), prey.st.speed * (1 - inum("stasis") / 100))
			await run(inum("stasis", 1) * n - 0.2)
			ok("Sticky Mud last" + x, prey.slow_t > 0)
			await run(0.4)
			ok("Sticky Mud end" + x, prey.slow_t == 0)

			await own(team, "marked", n)
			t = dummy(C + Vector2(20, 0), foe)
			for type in ["crossbow", "goblin", "crossbow", "vulture", "crossbow"]:
				w.hit(t, 10.0, unit(type, C, team))
			near("Wanted Poster needs three kinds" + x, t.hits[2], 10)
			near("Wanted Poster" + x, t.hits[4], 10 * (1 + inum("marked", 2) / 100 * n))

			await own(team, "veteran", n)
			a = unit(DB.LIGHT[team], C, team)
			for i in 20:
				w.kill(unit("goblin", C + Vector2(20, 0), foe), a)
			await run(0.2)
			near("War Stories" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + 2 * inum("veteran", 1) / 100))
			Run.veterans[team][a.type] = 99999
			w.recalc_stats()
			near("War Stories have a limit" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("veteran", 2) / 100 * n))

			await own(team, "blood_rush", n)
			a = unit(DB.LIGHT[team], C + Vector2(6, 0), team)
			await run(0.1)
			for i in 3:
				w.kill(unit("goblin", C, foe), null)
			near("Red Mist needs four kills" + x, a.haste(), 1)
			w.kill(unit("goblin", C, foe), null)
			near("Red Mist" + x, a.haste(), 2)
			near("Red Mist lasts" + x, a.rush_until - w.time, inum("blood_rush", 3) * n)

			await own(team, "shutters", n)
			var hut := w.place_building(team, "cottage", C)
			w.hit(hut, 1e6, null)
			ok("Bolted Doors save the building" + x, not hut.dead and hut.hp >= 1)
			var left: float = hut.hp
			w.hit(hut, 1e6, null)
			ok("Bolted Doors hold" + x, not hut.dead and hut.hp == left)
			await run(inum("shutters", 1) * n + 0.3)
			w.hit(hut, 1e6, null)
			ok("Bolted Doors need a minute" + x, hut.dead)

			await own(team, "guard_dog", n)
			a = unit(DB.LIGHT[team], C, team)
			a.carried_credits = 1
			w.buy_chest(w.add_chest("small", C + Vector2(2, 0)), a)
			ok("Flat-Packed Tower" + x, alive(GUN[team], team).size() == 1)
			await run(inum("guard_dog") * Run.count(team, "guard_dog") - 1.0)     # the chest may have held another one
			ok("Flat-Packed Tower stays" + x, alive(GUN[team], team).size() == 1)
			await run(1.3)
			ok("Flat-Packed Tower leaves and frees the ground" + x, alive(GUN[team], team).is_empty() and not w.solid(C + Vector2(2, 0)))

			await own(team, "broodcore", n)
			w.kill(unit(HEAVY[team], C, team), null)
			near("Two in a Coat" + x, alive(DB.LIGHT[team], team).size(), inum("broodcore") * n)

			await own(team, "dead_switch", n)
			t = dummy(C + Vector2(4, 0), foe)
			w.kill(unit(DB.LIGHT[team], C, team), t)
			await run(2.5)
			near("Parting Gifts daggers" + x, t.hits.size(), inum("dead_switch") * n)
			near("Parting Gifts damage" + x, t.hits[0], inum("dead_switch", 1))

			await own(team, "second_wind", n)
			var h := w.place_building(DB.ENEMY, "great_hall", Vector2(100.5, 30.5))
			var home: Vector2 = World.START if team == DB.PLAYER else h.pos
			var back := 0
			for i in 1000:
				w.kill(unit(DB.LIGHT[team], C, team), null)
				for u in alive(DB.LIGHT[team], team):
					back += 1
					if back == 1:
						ok("Long Walk Home returns to the base" + x, u.pos.distance_to(home) < 12)
					w._forget(u)
					u.queue_free()
				if i % 100 == 0:
					await get_tree().physics_frame
			near("Long Walk Home chance" + x, back / 1000.0, 1 - pow(1 - inum("second_wind") / 100, n), 0.15)

			await own(team, "ghosts", n)
			back = 0
			for i in 2000:
				w.kill(unit("goblin", C, foe), null)
				for u in alive("goblin", team):
					if u.summon:
						back += 1
						w._forget(u)
						u.queue_free()
				if i % 100 == 0:
					await get_tree().physics_frame
			near("Restless Ancestors chance" + x, back / 2000.0, inum("ghosts") / 100 * n, 0.25)
			for i in 600:
				w.kill(unit("goblin", C, foe), null)
			ok("Restless Ancestors has a limit" + x, alive("goblin", team).size() <= World.MAX_GHOSTS and alive("goblin", team).size() > 0)
			var used := w.supply_used()
			ok("Ghosts need no supply" + x, used == 0)
			var ghost: Unit = alive("goblin", team)[0]
			var sum := w.ents.size()
			w.kill(ghost, null)
			ok("A ghost's death sets nothing off" + x, w.ents.size() == sum - 1)
			await run(31.0)
			ok("Ghosts fade" + x, alive("goblin", team).is_empty())

			await own(team, "explodes", n)
			a = unit(DB.LIGHT[team], C, team)
			t = dummy(C + Vector2(1.2, 0), foe)
			await run(0.04)
			t.hits.clear()
			w.bolts.clear()
			w.attack(a, t)
			w._tick_bolts(9.0)
			near("Too Much Gunpowder" + x, total(t), a.st.dmg * (1 + inum("explodes") / 100 * n))

			await own(team, "dice", n)
			near("Loaded Dice" + x, share(5000, func(): pass, func(): return w.chance(team, 0.2)), 1 - pow(0.8, n + 1), 0.1)
			near("Loaded Dice don't help the other side" + x, share(5000, func(): pass, func(): return w.chance(foe, 0.2)), 0.2, 0.15)

			for type in [DB.LIGHT[team], GUN[team]]:
				await own(team, "twin_barrels", n)
				a = unit(type, C, team) if U.has(type) else w.place_building(team, type, C)
				t = dummy(C + Vector2(1.4 if type == "goblin" else 4.0, 0), foe)
				a.st = a.st.duplicate()
				a.st.range = maxf(a.st.range, 2.0)
				w.attack(a, t)
				await run(0.8)
				var t2 := dummy(C + Vector2(0, 1.4 if type == "goblin" else 4.0), foe)
				await run(0.2)
				t2.hits.clear()
				a.set("cd", 99.0)
				a.target = null
				w.projectiles.clear()
				w.bolts.clear()
				w.attack(a, t)
				w._tick_bolts(9.0)
				near("Two Strings on %s" % type + x, w.projectiles.filter(func(p): return p.target == t2).size() if type == "spike_tower" else t2.hits.size(), n)

			await own(team, "gyro_treads", n)
			a = unit(HEAVY[team], C, team)
			near("Runaway Wheels speed" + x, a.st.speed, a.d.speed * (1 + inum("gyro_treads") / 100 * n))
			t = dummy(C + Vector2(8, 1.8), foe)
			a.give({k = "move", p = C + Vector2(25, 0)})
			await run(6.0)
			ok("Runaway Wheels: attacks on the move" + x, not t.hits.is_empty() and a.pos.x > C.x + 10)
			if team == DB.PLAYER:
				a.ability_cd = 0
				a.use_ability()
				ok("Runaway Wheels: moves in Dig In the Wheels" + x, a.sieged and is_equal_approx(a.speed(), a.st.speed * 0.5))

			await own(team, "good_mortar", n)
			a = w.place_building(team, GUN[team], C)
			near("Good Mortar health" + x, a.max_hp, a.d.hp * hp_m(team) * (1 + inum("good_mortar") / 100 * n))
			a.hp = 50.0
			t0 = w.time
			await run(4.0)
			near("Good Mortar mends" + x, (a.hp - 50.0) / (w.time - t0), inum("good_mortar", 1) * n, 0.04)

			await own(team, "old_medal", n)
			a = unit(DB.LIGHT[team], C, team)
			near("Old Medal is only for the best" + x, a.max_hp, a.d.hp * hp_m(team))
			a.crown("frosty", 1)
			var plain: float = a.max_hp
			var bite: float = a.st.dmg
			(Run.items if team == DB.PLAYER else Run.enemy_items).clear()
			w.recalc_stats()
			near("Old Medal" + x, plain / a.max_hp + bite / a.st.dmg, 2 * (1 + inum("old_medal") / 100 * n))

			await own(team, "cold_coffee", n)
			a = unit("potter", C, team)
			var b := unit("tusker", C + Vector2(20, 0), foe)
			w.hit(b, 1.0, a)
			near("Cold Coffee" + x, b.slow_t, inum("cold_coffee", 1) + n - 1)
			b.slow_t = 0.0
			w.hit(b, 1.0, unit(DB.LIGHT[team], C, team))
			near("Cold Coffee is only for support" + x, b.slow_t, 0.0)

			await own(team, "orbital", n)
			unit("villager" if team == DB.PLAYER else "goblin", C, team).give({k = "hold"})
			t = dummy(C + Vector2(5, 0), foe)
			var hidden := dummy(C + Vector2(40, 0), foe)
			await until(func(): return not t.hits.is_empty(), 15.0)
			t.hits.clear()
			await run(inum("orbital") * 3 + 0.5)
			near("Angry Weather strikes" + x, t.hits.filter(func(v): return v > 20).size(), 3 * n)
			near("Angry Weather damage" + x, t.hits.max(), inum("orbital", 1))
			ok("Angry Weather only hits what is in sight" + x, hidden.hits.is_empty())

			await own(team, "contagion", n)
			a = unit(DB.LIGHT[team], C, team)
			friend = unit(HEAVY[team], C + Vector2(4, 0), team)
			far = unit(HEAVY[team], C + Vector2(9, 0), team)
			await run(0.1)
			w.kill(unit("goblin", C + Vector2(1, 0), foe), a)
			near("Showing Off" + x, friend.drive_t, inum("contagion", 3) * n)
			ok("Showing Off has a limit" + x, far.drive_t == 0)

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
	var eye := unit("goblin", Vector2(66, 60), DB.ENEMY)
	await run(0.1)
	mem.look()
	ok("What a Goblin sees, the hive knows", mem.known.size() == 1 and mem.known.has(far.id) and mem.chests.size() == 1)
	ok("and it goes there", w.ai.pick_goal() == far.pos)
	w._forget(eye)
	eye.queue_free()
	await run(0.1)
	var gone := far.id
	w.kill(far, null)
	await run(0.1)
	mem.look()
	ok("A building lost out of sight is still believed in", mem.known.has(gone))
	eye = unit("goblin", Vector2(66, 60), DB.ENEMY)
	await run(0.1)
	mem.look()
	ok("until the hive looks again", not mem.known.has(gone))
	# breeding against what it saw
	mem.known.clear()
	var mix := {goblin = 4, potter = 3, tusker = 2, vulture = 2}
	ok("It breeds the usual mix at first", mem.counter(mix) == mix)
	for i in 4:
		mem.known[-10 - i] = {type = "owl", pos = Vector2(70, 70), t = w.time, building = false}
	var lean := mem.counter(mix)
	ok("Owl knights call for Pot throwers, not Tuskers", lean.potter > 2.5 * mix.potter and lean.tusker < 0.5 * mix.tusker)
	mem.known.clear()
	for i in 4:
		mem.known[-10 - i] = {type = "wagon", pos = Vector2(70, 70), t = w.time, building = false}
	ok("Siege wagons call for Vulture riders", mem.counter(mix).vulture > 3.0 * mix.vulture)
	# weak spots
	mem.known.clear()
	mem.known[-1] = {type = "barracks", pos = Vector2(40, 60), t = w.time, building = true}
	mem.known[-2] = {type = "barracks", pos = Vector2(80, 60), t = w.time, building = true}
	for i in 3:
		mem.known[-3 - i] = {type = "watchtower", pos = Vector2(41, 60), t = w.time, building = true}
	ok("Of two alike it picks the unguarded one", mem.targets()[0].pos == Vector2(80, 60))
	mem.known.clear()
	w.ai._scout()
	ok("A scout sets out and comes back", eye.orders.size() == 6 and eye.orders[0].k == "move")
	await until(func(): return mem.found(), 500.0)      # one scout alone, so it may look everywhere else first
	ok("and finds the base", mem.found())
	# a stage that drags on comes to a head
	await arena()
	var calm_cap := 0.0
	w.time = EnemyAI.PATIENCE - 10.0
	ok("The hive is patient for 12 minutes", w.ai.rage() == 0.0)
	calm_cap = w.ai.cap()
	w.time = EnemyAI.PATIENCE + 300.0
	ok("Then its army grows every minute", w.ai.rage() == 5.0 and w.ai.cap() > calm_cap * 1.5)
	var pack: Array = range(10).map(func(i): return unit("goblin", Vector2(100 + i, 30), DB.ENEMY))
	w.ai._attack_wave()
	ok("and all of it attacks", pack.all(func(u): return not u.orders.is_empty()))
	var post := dummy(C, DB.PLAYER, 0.0, "villager")
	w.hit(post, 100.0, pack[0], true)
	near("and its blows get harder", post.hits[0], 100.0 * (1.0 + 0.08 * w.ai.rage()))
	# items reach units and buildings that come later, and stack over the stages
	await arena()
	var old := w.place_building(DB.PLAYER, "watchtower", C)
	var crossbow := unit("crossbow")
	for i in 2:
		Run.add_item("gyro_mount")
		Run.add_item("hollow_rounds")
	var fresh := w.place_building(DB.PLAYER, "watchtower", C + Vector2(6, 0))
	near("An item reaches the buildings that stand", old.st.rate, DB.BUILDINGS.watchtower.rate / (1 + inum("gyro_mount") / 50))
	near("And those built afterwards", fresh.st.rate, DB.BUILDINGS.watchtower.rate / (1 + inum("gyro_mount") / 50))
	near("And units, old and new", crossbow.st.dmg + unit("crossbow").st.dmg, 2 * DB.UNITS.crossbow.dmg * (1 + inum("hollow_rounds") / 50))
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	await next_stage()
	await run(3.5)
	Run.add_item("gyro_mount")
	near("Stacks carry on over the stages", alive("watchtower", DB.PLAYER)[0].st.rate, DB.BUILDINGS.watchtower.rate / (1 + inum("gyro_mount") * 3 / 100))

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
	var a := unit("crossbow")
	w.hit(d, 10.0, a, true)
	ok("Item damage gets no bonus from items", d.hits.size() == 1 and is_equal_approx(d.hits[0], 10.0) and d.marks.is_empty())

	await arena()
	var br := unit("tusker", C, DB.ENEMY)
	var hp0 := br.max_hp
	Run.time += 3600
	await run(11.0)
	near("Hive health grows with time without a new item", br.max_hp, DB.UNITS.tusker.hp * Run.enemy_hp_mult(), 0.01)
	ok("Growth keeps the health share", br.max_hp > hp0 and is_equal_approx(br.hp, br.max_hp))


# ------------------------------------------------- buildings that came later
func _buildings() -> void:
	var B := DB.BUILDINGS
	ok("The Siege yard makes Siege wagons, the Owl roost Owl knights", B.siege_yard.trains == ["wagon"] and B.roost.trains == ["owl"])
	ok("The Smithy offers all research", B.smithy.trains == DB.RESEARCH.keys())
	var keys := Hud.BUILD_LIST.map(func(x): return x[1])
	var all: Array = B.keys().filter(func(t): return B[t].has("gold"))
	ok("Every building is on the card, each with its own key", all.all(func(t): return Hud.BUILD_LIST.any(func(x): return x[0] == t))
		and keys.all(func(k): return keys.count(k) == 1 and k in Hud.CARD_KEYS and not k in [KEY_A, KEY_S]))

	# Owl roost
	await arena()
	var a := w.place_building(DB.PLAYER, "roost", C)
	var up := unit("owl", C + Vector2(5, 0))
	var ground := unit("wagon", C + Vector2(5, 3))
	up.hp = 50
	ground.hp = 50
	await run(5.0)
	near("An Owl roost repairs Owl knights", up.hp - 50, B.roost.repair * 5, 0.12)
	near("But nothing on the ground", ground.hp, 50)
	for i in 3:
		w.place_building(DB.PLAYER, "cottage", C + Vector2(-20, i * 4))
	ok("It trains Owl knights only", a.train("owl") == "" and a.train("wagon") != "" and a.queue == ["owl"])

	# Smithy
	await arena()
	var shop := w.place_building(DB.PLAYER, "smithy", C + Vector2(0.5, 0.5))
	var two := w.place_building(DB.PLAYER, "smithy", C + Vector2(8.5, 0.5))
	var t := unit("crossbow")
	var d1: Dictionary = DB.RESEARCH.crossbow_arms_1
	var supply := w.supply_used()
	ok("Levels come in order", shop.train("crossbow_arms_2") != "" and shop.queue.is_empty() and Run.gold == 5000)
	ok("Research goes into the queue and costs its price", shop.train("crossbow_arms_1") == "" and Run.gold == 5000 - d1.gold and Run.wood == 5000 - d1.wood)
	ok("It takes no supply", w.supply_used() == supply)
	ok("Nobody researches it twice", two.train("crossbow_arms_1") != "" and two.train("crossbow_arms_2") == "")
	two.cancel_last()
	shop.cancel_last()
	ok("Cancelling refunds it all", Run.gold == 5000 and Run.wood == 5000 and w.next_research("crossbow_arms") == "crossbow_arms_1")
	shop.train("crossbow_arms_1")
	await run(d1.time + 0.2)
	near("Sharper Points 1", t.st.dmg, DB.UNITS.crossbow.dmg * (1 + num(d1.desc) / 100))
	ok("The next level is up", w.next_research("crossbow_arms") == "crossbow_arms_2")
	var gun := w.place_building(DB.PLAYER, "watchtower", C + Vector2(0, 8))
	for id in DB.RESEARCH:
		Run.research[id] = true
	w.recalc_stats()
	near("All levels: Friar armour", unit("friar").st.armor, 3)
	near("All levels: Siege wagon health", unit("wagon").max_hp, DB.UNITS.wagon.hp * 1.24)
	near("All levels: Owl knight damage", w.stats[0].owl.dmg, DB.UNITS.owl.dmg * 1.45)
	near("All levels: Watchtower", gun.st.dmg, B.watchtower.dmg * 1.45)
	near("All levels: Watchtower range", gun.st.range, B.watchtower.range + 1.5)
	near("The hive gets nothing from it", w.stats[1].crossbow.dmg, DB.UNITS.crossbow.dmg * Run.enemy_dmg_mult())
	ok("Then there is nothing left", w.next_research("crossbow_arms") == "")

	# Beacon tower
	await arena()
	Run.gold = 1000
	var rig := unit("villager", C)
	var home_with := func(loads: int, kind := "gold") -> int:
		var had: int = Run.get(kind)
		for i in loads:
			rig.cargo = 5
			rig.cargo_kind = kind
			w.deposit(rig)
		return Run.get(kind) - had
	near("Without a Beacon tower a load is a load", home_with.call(40), 200)
	var c1 := w.add_chest("small", C + Vector2(B.beacon.scan - 2, 0))
	var c2 := w.add_chest("small", C + Vector2(0, B.beacon.scan + 4))
	var pit := w.place_building(DB.ENEMY, "war_tent", C + Vector2(20.5, 20.5))
	var runner := unit("runner", C + Vector2(20, 0), DB.ENEMY)
	runner.give({k = "hold"})
	var half := w.place_building(DB.PLAYER, "beacon", C + Vector2(0.5, 0.5), 0.5)
	await run(0.7)
	ok("Half a Beacon tower does nothing", not c1.known and Run.beacons == 0 and runner.slow_t == 0)
	half.work(100)
	await run(0.7)
	ok("A Beacon tower shows chests in range", c1.known and not c2.known)
	ok("And hive buildings", pit.seen)
	near("It slows Loot runners", runner.speed(), runner.st.speed * (1 - num(B.beacon.desc, 1) / 100))
	near("Villagers bring home more gold", home_with.call(40), 200 * (1 + num(B.beacon.desc, 2) / 100))
	near("But no more wood", home_with.call(40, "wood"), 200)
	for i in 4:
		w.place_building(DB.PLAYER, "beacon", C + Vector2(0.5 + 5 * i, -9.5))
	near("Up to three count", home_with.call(40), 200 * (1 + num(B.beacon.desc, 2) / 100 * num(B.beacon.desc, 3)))
	for u in alive("beacon", DB.PLAYER):
		w.kill(u, null)
	near("And none when they are gone", home_with.call(40), 200)

	# Catapult post
	await arena()
	var m := w.place_building(DB.PLAYER, "catapult", C)
	unit("villager", C + Vector2(9, 3)).give({k = "hold"})
	var close_by := dummy(C + Vector2(3, 0))
	var far := dummy(C + Vector2(12, 0))
	var beside := dummy(C + Vector2(12, 1.8))
	var flyer := dummy(C + Vector2(8, 0), DB.ENEMY, 0.0, "vulture")
	await run(12.0)
	ok("A Catapult post hits far away, with splash", far.hits.size() >= 3 and beside.hits.size() >= 3, "%d hits" % far.hits.size())
	ok("But not what is close, and nothing in the air", close_by.hits.is_empty() and m.target != close_by and m.target != flyer)
	near("Catapult post damage", far.hits[0], B.catapult.dmg)
	ok("It outranges Pot throwers and Spike towers", B.catapult.range > DB.UNITS.potter.range + 4 and B.catapult.range > B.spike_tower.range + 4)

	# lift-off
	await arena()
	for x in [["roost", 10], ["smithy", 15], ["beacon", 20], ["catapult", 25]]:
		w.place_building(DB.PLAYER, x[0], w.snap(x[0], World.START + Vector2(x[1], 0)))
	w.place_building(DB.PLAYER, "smithy", World.START + Vector2(12, -10), 0.4)
	Run.research = {crossbow_arms_1 = true}
	alive("smithy", DB.PLAYER)[0].train("crossbow_arms_2")
	Run.items = {guard_dog = 1}
	w._guard_dog(DB.PLAYER, World.START + Vector2(0, -14))
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	await next_stage()
	await run(4.0)
	ok("The new buildings travel, finished or not", ["roost", "beacon", "catapult"].all(func(ty): return alive(ty, DB.PLAYER).size() == 1) and alive("smithy", DB.PLAYER).size() == 2)
	ok("Research stays, and a level in the queue is refunded", Run.research.size() == 1 and Run.gold == 5000 and w.next_research("crossbow_arms") == "crossbow_arms_2")
	ok("The Beacon tower still works, the Flat-Packed Tower stayed behind", Run.beacons == 1 and alive("watchtower", DB.PLAYER).is_empty())

	# Loot pile
	await arena()
	var great_hall := w.place_building(DB.ENEMY, "great_hall", C + Vector2(0.5, 0.5))
	w.ai.money = 0
	w.ai.deposit(100)
	var plain := w.ai.money
	var loot_pile := w.place_building(DB.ENEMY, "loot_pile", C + Vector2(0.5, 14.5))
	w.ai.money = 0
	w.ai.deposit(100)
	near("A Loot pile earns the hive more", w.ai.money / plain, 1 + num(B.loot_pile.desc) / 100)
	for round_ in 2:
		w.ai.money = 1000
		w.ai.courier_t = 0
		var ch := w.add_chest("small", C + Vector2(14, 6))
		chests_seen()
		await until(func(): return Entity.ok(w.ai.runner), 2.0)
		runner = w.ai.runner
		await until(func(): return ch.opened, 15.0)
		ok("With a Loot pile, the item comes when the Loot runner is home", Run.enemy_items.size() == 0 and runner.carried_item != "")
		if round_ == 0:
			var where := runner.pos
			w.kill(runner, null)
			ok("Killed on the way back, it drops its chest", Run.enemy_items.is_empty() and w.chests.size() == 1 and w.chests[0].cost == 0 and w.chests[0].known and w.chests[0].pos.distance_to(where) < 2)
			w.chests[0].queue_free()
			w.chests.clear()
		else:
			await until(func(): return alive("runner").is_empty(), 25.0)
			ok("Home, it hands the item in", Run.enemy_items.size() == 1 and Run.enemy_chests == 2)
	Run.add_item("leech", true)
	Run.add_item("leech", true)
	w.kill(loot_pile, null)
	ok("Without its Loot pile the hive loses its last item", Run.count(DB.ENEMY, "leech") == 1 and w.chests.is_empty(), "%d leeches, %d chests, %s" % [Run.count(DB.ENEMY, "leech"), w.chests.size(), Run.enemy_items])
	Run.enemy_items = {}
	Run.enemy_log = []
	w.kill(w.place_building(DB.ENEMY, "loot_pile", C + Vector2(0.5, 14.5)), null)
	ok("Or leaves a free chest if there is none", w.chests.size() == 1 and w.chests[0].cost == 0 and w.phase == World.Phase.PLAY)

	# Hex totem
	Run.items_changed.emit()
	var veil := w.place_building(DB.ENEMY, "hex_totem", C + Vector2(8, 0))
	var bug := unit("tusker", C + Vector2(8, 5), DB.ENEMY)
	var off := unit("tusker", C + Vector2(8, 25), DB.ENEMY)
	for e in [bug, off]:
		e.give({k = "hold"})
	await run(0.8)
	for e in [bug, off, great_hall, veil]:
		e.hp = e.max_hp
		w.hit(e, 100.0, null)
	near("A Hex totem covers the hive's units", bug.max_hp - bug.hp, 100 * (1 - num(B.hex_totem.desc, 1) / 100) - bug.st.armor)
	near("And its buildings", great_hall.max_hp - great_hall.hp, 100 * (1 - num(B.hex_totem.desc, 1) / 100) - great_hall.st.armor)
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
			var h := alive("loot_pile").size()
			var s := alive("hex_totem").size()
			kinds["%d/%d" % [h, s]] = true
			if stage == 1:
				if h != 1 or s != 0:
					ok("Stage 1 has a Loot pile", false, "%d %d" % [h, s])
			elif s < 1 or h + s != w.stage.extras.size():
				ok("Stage %d has its special buildings" % stage, false, "%d %d" % [h, s])
	ok("Bases differ from run to run", kinds.size() >= 5, str(kinds.keys()))


# ----------------------------------------------------------------- abilities
func _abilities() -> void:
	var A := DB.ABILITIES
	var U := DB.UNITS
	await arena()
	var a: Entity = unit("crossbow")
	var base := await fire_rate(a)
	near("Crossbowman base fire rate", base, 1.0 / U.crossbow.rate, 0.03)
	a.ability_cd = 0
	w.ents.filter(func(e): return e is Dummy)[0].hits.clear()
	ok("Down in One starts", a.use_ability())
	near("Down in One costs health", a.max_hp - a.hp, num(A.overdrive.desc))
	ok("Down in One is refused while recharging", not a.use_ability())
	var t0 := w.time
	var d: Dummy = w.ents.filter(func(e): return e is Dummy)[0]
	await run(num(A.overdrive.desc, 3) - 0.1)
	near("Down in One fire rate", d.hits.size() / (w.time - t0), (1 + num(A.overdrive.desc, 1) / 100) / U.crossbow.rate, 0.08)
	await run(0.3)
	near("Down in One ends", a.drive_t, 0)
	await run(A.overdrive.cd - (w.time - t0) + 0.1)
	ok("Down in One recharges in %.1f s" % A.overdrive.cd, a.ability_cd == 0)
	a.hp = num(A.overdrive.desc)
	ok("Down in One can't kill its user", not a.use_ability() and not a.dead)
	await arena()
	a = unit("crossbow")
	a.drive_t = 99
	near("Down in One speed", await pace(a), U.crossbow.speed * (1 + num(A.overdrive.desc, 2) / 100), 0.02)

	await arena()
	a = unit("friar")
	var friend := dummy(C + Vector2(3, 0), DB.PLAYER)
	var foe := dummy(C + Vector2(-3, 0))
	await run(0.1)
	a.use_ability()
	near("Blessing amount", friend.shield, num(A.pulse.desc))
	near("Blessing ignores enemies", foe.shield, 0)
	w.hit(friend, 20, null)
	near("Shield takes the damage", friend.max_hp - friend.hp, 0)
	w.hit(friend, 40, null)
	near("Damage beyond the shield goes through", friend.max_hp - friend.hp, 60 - num(A.pulse.desc))
	near("Blessing cooldown", a.ability_cd, A.pulse.cd)
	near("Friar is shielded too", a.shield, num(A.pulse.desc))
	await run(num(A.pulse.desc, 1) - 0.3)
	ok("Blessing still up just before its end", a.shield > 0)
	await run(0.5)
	near("Blessing ends", a.shield, 0)

	await arena()
	a = unit("wagon")
	var plain: float = a.attack_range()
	a.use_ability()
	ok("Dig In the Wheels reaches further", a.attack_range() > plain * 1.5)
	near("Dig In the Wheels can't move", a.speed(), 0)
	var tgt := dummy(C + Vector2(plain + 3, 0))
	var beside := dummy(C + Vector2(plain + 3, 2.2))
	await until(func(): return not tgt.hits.is_empty(), 6.0)
	ok("Dig In the Wheels splash is bigger", not beside.hits.is_empty() and 2.2 - beside.radius > U.wagon.splash)
	a.give({k = "move", p = C + Vector2(-5, 0)})
	await run(5.0)
	ok("A move order packs the Siege wagon up", not a.sieged and a.pos.distance_to(C + Vector2(-5, 0)) < 1)
	a.ability_cd = 0
	a.use_ability()
	a.give({k = "hold"})
	a.give({k = "move", p = C}, true)
	a.done()
	ok("So does a queued one", not a.sieged)
	a.ability_cd = 0
	a.use_ability()
	Run.gold = 1000
	var ch := w.add_chest("small", C + Vector2(6, 0))
	a.give({k = "buy", c = ch})
	await until(func(): return ch.opened, 8.0)
	ok("A planted Siege wagon can go and buy a chest", ch.opened)

	await arena()
	a = unit("owl")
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
	var sk := unit("goblin", World.START + Vector2(6, 6), DB.ENEMY)
	sk.give({k = "attack", t = w.main_core()})
	await run(6.0)
	ok("Melee units reach a building's corner", w.main_core().hp < w.main_core().max_hp)
	for i in 12:
		var s := unit("goblin", World.START + Vector2.from_angle(TAU * i / 12) * 7, DB.ENEMY)
		s.give({k = "attack", t = w.main_core()})
	await run(5.0)
	ok("From every side", alive("goblin").all(func(e): return e.dist_to(w.main_core()) <= e.attack_range() + 0.01))

	await arena()
	a = unit("crossbow")
	var up := dummy(C + Vector2(3, 0), DB.ENEMY, 0.0, "vulture")
	var cr := unit("wagon", C + Vector2(0, 2))
	await run(3.0)
	ok("Crossbowmen hit air, Siege wagons don't", not up.hits.is_empty() and up.hits.all(func(h): return h == U.crossbow.dmg) and cr.target == null)
	# splash against a neighbour with a big footprint
	var hs := w.place_building(DB.ENEMY, "great_hall", C + Vector2(20.5, 0.5))
	await run(0.1)
	w.splash_hit(hs.pos + Vector2(-3.4, 0), 1.2, 50, null, true, DB.PLAYER)
	ok("Small splashes reach big buildings", hs.hp < hs.max_hp)


## Shields, closing in from all sides, and who walks in front.
func _front() -> void:
	var U := DB.UNITS
	for x in [["footman", DB.PLAYER, "potter"], ["raider", DB.ENEMY, "crossbow"]]:
		await arena()
		var a := unit(x[0], C, x[1])
		var foe := unit(x[2], C + Vector2(5, 0), 1 - x[1])
		for u in [a, foe]:
			u.give({k = "hold"})
			u.st = u.st.duplicate()
			u.st.dmg = 0.0
			u.st.armor = 0.0
		var hurt := func(src: Entity, look_at: Vector2) -> float:
			a.face(look_at)
			var was: float = a.hp
			w.hit(a, 20.0, src)
			var lost: float = was - a.hp
			a.hp = was
			return lost
		var part := num(U[x[0]].desc) / 100.0
		near("%s: the shield stops part of a shot from the front" % x[0], hurt.call(foe, foe.pos), 20.0 * (1.0 - part))
		near("%s: but nothing from behind" % x[0], hurt.call(foe, C - Vector2(5, 0)), 20.0)
		var blade := unit("goblin" if x[1] == DB.PLAYER else "footman", C + Vector2(0, 1.2), 1 - x[1])
		near("%s: and nothing against blades" % x[0], hurt.call(blade, blade.pos), 20.0)

	# eight go for one
	for x in [["footman", DB.PLAYER, "tusker"], ["raider", DB.ENEMY, "wagon"]]:
		await arena()
		var big := unit(x[2], C + Vector2(9, 0), 1 - x[1])
		big.give({k = "hold"})
		big.st = big.st.duplicate()
		big.st.dmg = 0.0
		big.st.hp = 1e6
		big.max_hp = 1e6
		big.hp = 1e6
		var gang := []
		for i in 7:
			gang.append(unit(x[0], C + Vector2(-0.8 * (i / 4), (i % 4) * 1.1 - 1.6), x[1]))
		await run(0.1)
		for u in gang:
			u.give({k = "attack", t = big})
		await run(7.0)
		var at := gang.filter(func(u): return u.dist_to(big) <= u.attack_range() + 0.05).size()
		ok("Seven of %s all get at a lone %s" % [x[0], x[2]], at == 7, "%d do" % at)
		var turns := gang.map(func(u): return (u.pos - big.pos).angle())
		turns.sort()
		var gap := 0.0
		for i in 7:
			gap = maxf(gap, fposmod(turns[(i + 1) % 7] - turns[i], TAU))
		ok("They stand around it on every side", gap < 2.1, "biggest gap %.1f" % gap)

	await _help()
	# marching: the shields arrive first although they start at the back
	await arena()
	var bows := []
	var swords := []
	for i in 6:
		bows.append(unit("crossbow", C + Vector2(0, i * 1.1)))
		swords.append(unit("footman", C + Vector2(-3, i * 1.1)))
	var all := bows + swords
	w.command(0, {k = "attack", u = all.map(func(u): return u.id), x = C.x + 32, y = C.y + 3, t = 0, q = 0})
	await run(6.0)
	var mid := func(list: Array) -> float: return list.reduce(func(s, u): return s + u.pos.x, 0.0) / list.size()
	ok("On attack-move the shields walk in front", mid.call(swords) > mid.call(bows) + 1.0, "%.1f ahead" % (mid.call(swords) - mid.call(bows)))
	await until(func(): return all.all(func(u): return u.orders.is_empty()), 20.0)
	ok("and stand in front when they get there", mid.call(swords) > mid.call(bows) + 1.0 and all.all(func(u): return u.orders.is_empty()), "%.1f ahead" % (mid.call(swords) - mid.call(bows)))
	# breeding
	var mem := w.ai.memory
	var mix := {goblin = 4, raider = 3, potter = 3, tusker = 2, vulture = 2}
	for i in 6:
		mem.known[-10 - i] = {type = "crossbow", pos = C, t = w.time, building = false}
	var lean := mem.counter(mix)
	ok("Crossbowmen call for Orc raiders", lean.raider > 1.8 * mix.raider)
	mem.known.clear()
	for i in 6:
		mem.known[-10 - i] = {type = "footman", pos = C, t = w.time, building = false}
	lean = mem.counter(mix)
	ok("Footmen call for Tuskers and Vulture riders, not Pot throwers", lean.tusker > 1.5 * mix.tusker and lean.vulture > 2.0 * mix.vulture and lean.potter < mix.potter)


## Friends of whoever is hit come and fight, then go back.
func _help() -> void:
	for x in [[DB.PLAYER, "crossbow", "footman", "potter", "villager"], [DB.ENEMY, "potter", "raider", "crossbow", "labourer"]]:
		var who: String = ["soldiers", "orcs"][x[0]]
		await arena()
		w.ai.wave_t = 1e6
		var hurt := unit(x[1], C, x[0])
		var friend := unit(x[2], C + Vector2(-9.8, -2), x[0])
		var stays := unit(x[2], C + Vector2(-9, 3), x[0])
		stays.give({k = "hold"})
		var far := unit(x[2], C + Vector2(-World.HELP_R - 4, 0), x[0])
		var worker := unit(x[4], C + Vector2(-6, 3), x[0])
		var spots := [friend.pos, stays.pos, far.pos, worker.pos]
		for u in [hurt, friend, stays, far]:
			u.st = u.st.duplicate()
			u.st.hp = 1e6
			u.max_hp = 1e6
			u.hp = 1e6
		var foe := unit(x[3], C + Vector2(5.5, 0), 1 - x[0])
		foe.st = foe.st.duplicate()
		foe.max_hp = 1e6
		foe.hp = 1e6
		foe.give({k = "attack", t = hurt})
		await run(1.5)
		ok("%s set off at once when a friend is hit" % who.capitalize(), friend.pos.distance_to(spots[0]) > 1.0)
		await run(6.0)
		ok("Idle %s 10 away come to help" % who, friend.target == foe and friend.dist_to(foe) <= friend.attack_range() + 0.3, "%.1f away" % friend.dist_to(foe))
		ok("On hold, out of earshot or at work they don't", stays.pos.distance_to(spots[1]) < 1.0 and far.pos.distance_to(spots[2]) < 1.0 and worker.pos.distance_to(spots[3]) < 1.0)
		w._forget(foe)
		foe.queue_free()
		await run(12.0)
		ok("and afterwards they go back to their place", friend.orders.is_empty() and friend.pos.distance_to(spots[0]) < 2.5, "%.1f off" % friend.pos.distance_to(spots[0]))
	# out of sight: the orcs run to the one who was hit, not to the one who shot
	await arena()
	w.ai.wave_t = 1e6
	var post := unit("goblin", C, DB.ENEMY)
	var pal := unit("raider", C + Vector2(-10, 0), DB.ENEMY)
	var sniper := unit("wagon", C + Vector2(13, 0))
	sniper.give({k = "hold"})
	post.st = post.st.duplicate()
	post.st.dmg = 0.0
	post.max_hp = 1e6
	post.hp = 1e6
	post.give({k = "hold"})
	await run(0.2)
	w.hit(post, 1.0, sniper)
	ok("Orcs don't know who shot from out of their sight", pal.help_at.distance_to(post.pos) < 0.5)


# ------------------------------------------------------------------- economy
func _economy() -> void:
	await arena()
	var keep := w.main_core()
	Run.gold = 0
	Run.wood = 0
	var a := unit("villager", World.START + Vector2(-4, 4))
	w._send_mining(a)
	var n: ResourceNode = a.orders[0].n
	var full := n.amount
	await until(func(): return a.cargo > 0, 20.0)
	ok("Mining takes from the node", n.amount == full - a.cargo and Run.gold == 0)
	var load_ := a.cargo
	await until(func(): return a.cargo == 0, 20.0)
	near("Gold arrives at the Keep", Run.gold, load_)
	await until(func(): return a.cargo > 0, 20.0)
	ok("The Villager goes back for more", a.cargo > 0 and a.order_kind() == "gather")
	await _gold_mine(a, n)
	await _forest(a)

	await arena()
	keep = w.main_core()
	Run.gold = 10
	Run.wood = 10
	ok("Training needs gold", keep.train("villager") != "" and Run.gold == 10)
	Run.gold = 1000
	ok("Training costs gold", keep.train("villager") == "" and Run.gold == 1000 - DB.UNITS.villager.gold)
	near("A queued unit takes supply", w.supply_used(), DB.UNITS.villager.supply)
	keep.cancel_last()
	ok("Cancelling a unit refunds all of it", Run.gold == 1000 and w.supply_used() == 0)
	for i in 5:
		keep.train("villager")
	ok("Five in a queue at most", keep.train("villager") != "" and keep.queue.size() == 5)
	while keep.queue:
		keep.cancel_last()
	near("Keep supply", w.supply_cap(), DB.BUILDINGS.keep.supply)
	var fill := []
	while w.supply_used() + DB.UNITS.villager.supply <= w.supply_cap():
		fill.append(unit("villager", C + Vector2(fill.size(), 0)))
	ok("No training beyond the supply cap", keep.train("villager") != "")
	w.place_building(DB.PLAYER, "cottage", C + Vector2(0, 10))
	near("Cottage supply", w.supply_cap(), DB.BUILDINGS.keep.supply + DB.BUILDINGS.cottage.supply)
	ok("Then training works", keep.train("villager") == "")
	keep.cancel_last()
	# building
	var times := []
	for count in [1, 3]:
		await arena()
		var ws := []
		for i in count:
			ws.append(unit("villager", C + Vector2(-3.5, i)))
		var gold := Run.gold
		var at := w.snap("barracks", C)
		ok("Placing works, %d Villagers" % count, w.order_building("barracks", at, ws))
		near("It costs what it says", gold - Run.gold, DB.BUILDINGS.barracks.gold)
		var b: Building = alive("barracks", DB.PLAYER)[0]
		ok("Nothing can be trained yet", b.train("crossbow") != "" and not w.has_ready("barracks"))
		await until(func(): return b.progress > 0.001, 5.0)
		var t0 := w.time
		await until(func(): return b.progress >= 1, 60.0)
		times.append(w.time - t0)
		near("Finished at full health", b.hp, b.max_hp)
		await run(0.2)
		ok("The Villagers stop", ws.all(func(x): return x.orders.is_empty()))
	near("One Villager builds in the listed time", times[0], DB.BUILDINGS.barracks.time, 0.02)
	near("Three build three times as fast", times[1], DB.BUILDINGS.barracks.time / 3, 0.06)
	var bar: Building = alive("barracks", DB.PLAYER)[0]
	ok("Can't build on a building", not w.can_place("cottage", bar.pos))
	var before_ := Run.gold
	w.cancel_building(bar)
	ok("A finished building can't be cancelled", not bar.dead and Run.gold == before_)
	var rig: Unit = alive("villager", DB.PLAYER)[0]
	bar.hp = bar.max_hp - 120
	Run.gold = 1000
	rig.give({k = "build", b = bar})
	await until(func(): return bar.hp >= bar.max_hp, 20.0)
	ok("Repair costs 1 gold per 12 health", absi(1000 - Run.gold - 10) <= 1, "%d gold" % (1000 - Run.gold))
	bar.hp = 100
	Run.gold = 0
	rig.give({k = "build", b = bar})
	await run(4.0)
	ok("Repair stops without gold", rig.orders.is_empty() and Run.gold == 0)
	Run.gold = 1000
	w.order_building("cottage", w.snap("cottage", C + Vector2(8, 0)), [rig])
	var hab: Building = alive("cottage", DB.PLAYER)[0]
	var paid := Run.gold
	await until(func(): return hab.progress > 0.2, 20.0)
	var cell := hab.pos
	w.cancel_building(hab)
	near("Cancelling a building refunds 75%", Run.gold - paid, int(DB.BUILDINGS.cottage.gold * 0.75))
	await run(0.2)
	ok("Its ground is free again and the Villager stops", not w.solid(cell) and rig.orders.is_empty())
	Run.wood = 0
	ok("No building without wood", not w.order_building("cottage", w.snap("cottage", C + Vector2(8, 0)), [rig]) and w.cannot_afford("cottage") == "Not enough wood")
	Run.wood = 1000
	Run.gold = 5
	ok("No building without gold", not w.order_building("cottage", w.snap("cottage", C + Vector2(8, 0)), [rig]))
	# rally
	await arena()
	keep = w.main_core()
	var felled := w.nearest_node(World.START, "wood", 24.0)
	keep.rally_node = felled
	keep.rally = felled.pos
	felled.take(99999)
	await run(0.1)
	keep.train("villager")
	await until(func(): return not alive("villager", DB.PLAYER).is_empty(), 30.0)
	await run(0.1)
	ok("Rallying to a tree that is gone: the next one", alive("villager", DB.PLAYER)[0].order_kind() == "gather" and alive("villager", DB.PLAYER)[0].orders[0].kind == "wood")


## One mine for a whole base: a few go in at a time, nobody can touch them there, and it never quite runs dry.
func _gold_mine(a: Unit, n: ResourceNode) -> void:
	ok("One gold mine at home", w.nodes.filter(func(x): return x.kind == "gold").size() == 1)
	await until(func(): return a.inside, 20.0)
	ok("A Villager in the mine is out of sight and out of reach", a.inside and a.cargo == 0)
	var foe := unit("potter", a.pos + Vector2(3, 0), DB.ENEMY)
	await run(0.1)
	w.hit(a, 30, foe)
	w.splash_hit(a.pos, 3.0, 30, foe, true, DB.ENEMY)
	ok("Nothing hurts it there, nothing aims at it", a.inside and a.hp == a.max_hp and w.find_target(foe, 9.0) != a and not foe.can_hit(a))
	w._forget(foe)
	foe.queue_free()
	await until(func(): return not a.inside, 5.0)
	await run(0.1)
	ok("It comes out loaded, at the door", a.cargo == 5 and a.pos.distance_to(n.door()) < 1.5)
	await until(func(): return a.inside, 20.0)
	a.give({k = "move", p = World.START + Vector2(6, 0)})
	await run(0.3)
	ok("An order calls it out at once, with empty hands", not a.inside and a.cargo == 0 and not n.inside.has(a) and a.moving)
	# a crowd
	Run.gold = 0
	var crew := [a]
	for i in 11:
		crew.append(unit("villager", n.door() + Vector2(i % 4, i / 4 + 1.0)))
	for u in crew:
		u.give({k = "gather", n = n, kind = "gold", at = n.pos})
	var most := 0
	var left := n.amount
	var end := w.time + 30.0
	while w.time < end:
		most = maxi(most, crew.filter(func(u): return u.inside).size())
		await get_tree().physics_frame
	ok("%d fit in at once, the others wait" % ResourceNode.ROOM, most == ResourceNode.ROOM, str(most))
	var brought: int = Run.gold + crew.reduce(func(s, u): return s + u.cargo, 0)
	ok("What leaves the mine arrives, no more and no less", left - n.amount == brought, "%d, %d" % [left - n.amount, brought])
	ok("Everybody gets a turn", crew.all(func(u): return u.gather_node == n) and brought >= 5 * 24, str(brought))
	for u in crew.slice(1):
		w.kill(u, null)
	# dry
	n.amount = 3
	await until(func(): return n.amount == 0, 20.0)
	await until(func(): return a.cargo == 0, 20.0)
	Run.gold = 0
	await until(func(): return Run.gold >= 2, 40.0)
	ok("A dry mine still gives crumbs", Run.gold == 2 * ResourceNode.CRUMBS and n.amount == 0 and w.nodes.has(n), str(Run.gold))
	var rich := w.add_node("gold", World.START + Vector2(1, 14.5), 500, Vector2.UP)
	ok("One with gold in it is preferred", w.nearest_node(n.pos, "gold", 60.0) == rich)
	w.remove_node3(rich)


## Trees: a little wood each, and open ground when they fall.
func _forest(a: Unit) -> void:
	var trees := w.nodes.filter(func(x): return x.kind == "wood")
	ok("A real forest at home", trees.size() > 60, str(trees.size()))
	var deep: Array = trees.filter(func(x): return not w.can_reach_tree(x))
	ok("Trees in the middle can't be reached yet", deep.size() > 10, str(deep.size()))
	Run.wood = 0
	a.cargo = 0
	var tree := w.nearest_node(World.START, "wood", 24.0)
	var spot := tree.pos
	var tree_id := tree.id
	tree.amount = 6
	ok("Nobody walks through a tree", w.solid(spot))
	a.give({k = "gather", n = tree, kind = "wood", at = tree.pos})
	await until(func(): return Run.wood >= 5, 40.0)
	ok("Wood is brought home as wood", Run.wood == 5 and tree.amount == 1)
	await until(func(): return not w.by_id.has(tree_id), 30.0)
	ok("A used-up tree falls and opens the ground", a.cargo == 1 and not w.solid(spot))
	await until(func(): return a.cargo == 0, 20.0)
	await until(func(): return a.cargo > 1, 30.0)
	ok("The Villager takes the next tree by itself", a.cargo == 5 and a.cargo_kind == "wood")
	# cut a way in: each tree that falls opens the ones behind it
	var steps := 0
	while steps < 400:
		var t := w.nearest_node(World.START, "wood", 60.0)
		if t == null:
			break
		t.take(99)
		steps += 1
	ok("Tree by tree the whole forest can be cut", w.nodes.all(func(x): return x.kind == "gold"), "%d left" % (w.nodes.size() - 1))
	ok("And no closed pocket is left behind", w.pockets.keys().all(func(c): return w.grid.is_point_solid(c)) and not w.solid(deep[0].pos if is_instance_valid(deep[0]) else spot))
	a.cargo = 0
	a.give({k = "gather", n = null, kind = "wood", at = spot})
	await run(0.3)
	ok("With no tree left the woodcutter idles", a.orders.is_empty())
	# several sent to one tree
	await arena()
	var crew := []
	for i in 5:
		crew.append(unit("villager", World.START + Vector2(-5 - i, 5)))
	var goal := w.nearest_node(World.START, "wood", 24.0)
	w.command(0, {k = "smart", u = crew.map(func(u): return u.id), x = goal.pos.x, y = goal.pos.y, t = goal.id, q = 0})
	var own := {}
	for u in crew:
		own[u.orders[0].n] = true
	ok("Five sent to one tree spread over the trees around it", own.has(goal) and own.size() >= 4, str(own.size()))
	await until(func(): return crew.all(func(u): return u.cargo > 0), 25.0)
	ok("And all of them chop", crew.all(func(u): return u.cargo > 0))


# -------------------------------------------------------------------- chests
func _chests() -> void:
	for tier in DB.CHESTS:
		await arena()
		Run.gold = Run.chest_cost(tier)
		var a := unit("crossbow")
		var c := w.add_chest(tier, C + Vector2(10, 0))
		a.give({k = "buy", c = c})
		await run(0.5)
		ok("%s: you have to walk there" % tier, not c.opened and a.pos.x > C.x)
		await until(func(): return c.opened, 10.0)
		var id: String = Run.items.keys()[0] if Run.items else ""
		ok("%s: bought, paid, one item of a possible tier" % tier, c.opened and Run.gold == 0 and Run.items.size() == 1 and DB.CHESTS[tier].odds[DB.ITEMS[id].tier] > 0 and Run.chests == 1)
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
	Run.gold = 1
	var u := unit("crossbow")
	var c := w.add_chest("small", C + Vector2(3, 0))
	u.give({k = "buy", c = c})
	await run(3.0)
	ok("Too little gold: it stays shut", not c.opened and Run.gold == 1 and Run.items.is_empty() and w.chests.has(c))
	# race
	Run.gold = 1000
	var u2 := unit("crossbow", C + Vector2(6, 0))
	var cour := unit("runner", C + Vector2(3, 3), DB.ENEMY)
	cour.carried_credits = c.cost
	for b in [u, u2, cour]:
		b.give({k = "buy", c = c})
	await until(func(): return c.opened, 5.0)
	await run(0.2)
	var got: int = Run.items.values().reduce(func(s, v): return s + v, 0) + Run.enemy_items.values().reduce(func(s, v): return s + v, 0)
	ok("Buyers racing for one chest: exactly one gets it", got == 1 and Run.chests + Run.enemy_chests == 1 and Run.gold >= 1000 - c.cost)
	ok("The others stop", u.orders.is_empty() and u2.orders.is_empty())
	# free chest
	await arena()
	w.place_building(DB.ENEMY, "war_tent", Vector2(100.5, 100.5))
	var h := w.place_building(DB.ENEMY, "great_hall", C + Vector2(0.5, 0.5))
	var at := h.pos
	w.kill(h, null)
	ok("A Great hall leaves a free chest", w.chests.size() == 1 and w.chests[0].cost == 0 and w.phase == World.Phase.PLAY)
	u = unit("crossbow", at + Vector2(6, 0))
	u.give({k = "buy", c = w.chests[0]})
	await until(func(): return w.chests.is_empty(), 6.0)
	ok("Which opens without gold", Run.gold == 5000 and Run.items.size() == 1)
	# hive economy
	await arena()
	h = w.place_building(DB.ENEMY, "great_hall", C + Vector2(0.5, 0.5))
	var node := w.add_node("gold", C + Vector2(10.5, 0.5), 500, Vector2.LEFT)
	for i in 8:
		w.add_node("wood", C + Vector2(-9.5, i * 2 - 7.5), 30)
	w.ai.spawn_gatherer(h)
	await until(func(): return w.ai.money > 0, 40.0)
	ok("Orc labourers earn chest money", w.ai.money > 0 and node.amount < 500)
	var hands := alive("labourer")
	await until(func(): return hands[0].inside, 20.0)
	var spy := unit("crossbow", hands[0].pos + Vector2(3, 0))
	await run(0.2)
	ok("They hide in their mine like Villagers do", hands[0].inside and not spy.can_hit(hands[0]) and w.find_target(spy, 9.0) != hands[0])
	w._forget(spy)
	spy.queue_free()
	for i in 2:
		w.ai.spawn_gatherer(h)
	ok("The third one chops", alive("labourer").map(func(u): return u.orders[0].kind) == ["gold", "gold", "wood"], str(alive("labourer").map(func(u): return u.orders[0].kind)))
	var grown := w.ai.growth
	w.ai.deposit(5, "wood")
	ok("Wood makes the orc army grow", w.ai.growth > grown)
	for u_ in alive("labourer"):
		w._forget(u_)
		u_.queue_free()
	c = w.add_chest("small", C + Vector2(16, 0))
	w.ai.money = c.cost + 7.0
	w.ai.courier_t = 0
	chests_seen()
	await until(func(): return w.ai.runner != null, 2.0)
	cour = w.ai.runner
	ok("A Loot runner sets out with the price", cour.carried_credits == c.cost and w.ai.money < c.cost)
	await run(0.5)
	ok("It walks", not c.opened and cour.order_kind() == "buy")
	await until(func(): return c.opened, 15.0)
	ok("It buys an item for the hive", Run.enemy_items.size() == 1 and Run.enemy_chests == 1 and cour.carried_credits == 0)
	await until(func(): return alive("runner").is_empty(), 20.0)
	ok("It goes home and leaves the map", alive("runner").is_empty() and Run.kills == 0)
	c = w.add_chest("small", C + Vector2(16, 0))
	w.ai.money = c.cost
	w.ai.courier_t = 0
	chests_seen()
	await until(func(): return Entity.ok(w.ai.runner), 2.0)
	ok("Then the next one can go", Entity.ok(w.ai.runner))
	w.kill(w.ai.runner, null)
	near("A dead Loot runner pays its gold", Run.gold - 5000, c.cost)
	ok("And the chest stays", not c.opened)
	await run(0.2)
	w.ai.money = c.cost
	w.ai.courier_t = 0
	chests_seen()
	await until(func(): return Entity.ok(w.ai.runner), 2.0)
	u = unit("crossbow", c.pos + Vector2(3, 0))
	u.st = u.st.duplicate()
	u.st.dmg = 0.0
	u.give({k = "buy", c = c})
	await until(func(): return w.chests.is_empty(), 5.0)
	var purse := w.ai.money
	var price: int = w.ai.runner.carried_credits
	await until(func(): return alive("runner").is_empty(), 25.0)
	ok("Beaten to the chest, the Loot runner brings the gold back", price > 0 and w.ai.money >= purse + price)


# --------------------------------------------------------------- stage change
func next_stage() -> void:
	w.gifts = []                   # or an item comes along that no test expects, or a land with towers of its own
	w.offers = []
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
		if w._disc(n.pos, n.radius).any(func(cl): return used.has(cl)):
			return "building on a resource"
	for c in w.chests:
		if used.has(Vector2i(c.pos)):
			return "building on a chest"
	return ""


func _stages() -> void:
	await arena()
	var won := [0]
	w.cleared.connect(func(): won[0] += 1)
	var h := w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5))
	var p := w.place_building(DB.ENEMY, "war_tent", Vector2(80.5, 40.5))
	unit("tusker", Vector2(100, 40), DB.ENEMY)
	ok("Can't leave before the horde is broken", not w.can_lift_off())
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
		Run.gold = 321
		Run.wood = 123
		var offs := {}
		for b in [["barracks", Vector2(10, 0)], ["cottage", Vector2(0, -8)], ["watchtower", Vector2(8, 8)], ["watchtower", Vector2(70, -60)], ["siege_yard", Vector2(45, 0)], ["cottage", Vector2(90, 20)]]:
			var at := w.snap(b[0], World.START + b[1])
			w.place_building(DB.PLAYER, b[0], at)
			offs[b[1]] = at
		var half := w.place_building(DB.PLAYER, "barracks", World.START + Vector2(9.5, -9.5), 0.4)
		half.hp = half.max_hp * 0.46
		for t in ["crossbow", "friar", "wagon", "owl", "villager"]:
			for i in 12:
				unit(t, C + Vector2(i, 0))
		var tr := w.main_core()
		tr.queue.append("villager")
		alive("villager", DB.PLAYER)[0].cargo = 5
		h = w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 50.5))
		w.kill(h, null)
		var gold := Run.gold
		w.gifts = []
		w.lift_off()
		near("Lift-off refunds the queue and banks cargo", Run.gold, gold + DB.UNITS.villager.gold + 5)
		w.phase = World.Phase.CLEARED
		Run.stage = trial
		w.offers = []        # plain lands here; the twists are in _choices
		await next_stage()
		var x := ", stage %d" % Run.stage
		var crew: Array = w.mine().filter(func(e): return not e.is_building)
		var piled := 0
		for i in crew.size():
			for k in i:
				piled += int(crew[i].air == crew[k].air and crew[i].pos.distance_to(crew[k].pos) < (crew[i].radius + crew[k].radius) * 0.9)
		ok("Units come down side by side" + x, piled == 0, "%d pairs overlap" % piled)
		ok("and stay where they came down" + x, crew.all(func(u): return u.home.distance_to(u.pos) < 0.1))
		ok("and clear of gold" + x, crew.all(func(u): return w.nodes.all(func(n): return n.pos.distance_to(u.pos) > u.radius + n.radius)))
		ok("All buildings carried" + x, w.mine().filter(func(e): return e.is_building).size() == 8)
		var hb := alive("barracks", DB.PLAYER).filter(func(e): return e.progress < 1)
		ok("Half-built stays half-built" + x, hb.size() == 1 and is_equal_approx(hb[0].progress, 0.4))
		ok("All units carried" + x, w.mine().filter(func(e): return not e.is_building).size() == 60)
		ok("Resources and items carried" + x, Run.gold == gold + DB.UNITS.villager.gold + 5 and Run.wood == 123 and Run.items == {hollow_rounds = 2} and Run.enemy_items == {chitin = 1}, "%d %d" % [Run.gold, Run.wood])
		ok("The Keep lands where it started" + x, w.main_core().pos == World.START)
		ok("Close buildings keep their place" + x, w.mine().any(func(e): return e.pos == w.snap("cottage", World.START + Vector2(0, -8))))
		var bad := placed_well()
		ok("Everything lands on free ground" + x, bad == "", bad)
		var foes := w.ents.filter(func(e): return e.team == DB.ENEMY)
		ok("Nothing lands in the hive" + x, w.mine().all(func(e): return foes.all(func(f): return f.pos.distance_to(e.pos) > 9)))
		await run(3.4)
		ok("The game goes on" + x, w.phase == World.Phase.PLAY)

	await arena()
	var over := [0]
	w.run_over.connect(func(_v): over[0] += 1)
	var c2 := w.place_building(DB.PLAYER, "keep", Vector2(68.5, 100.5))
	w.place_building(DB.PLAYER, "cottage", World.START + Vector2(-0.5, -8.5))
	w.kill(w.main_core(), null)
	await run(0.2)
	ok("Losing the first Keep with a second one: play on", w.phase == World.Phase.PLAY and over[0] == 0 and w.main_core() == c2)
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	w.offers = []        # nobody hired, nothing extra
	await next_stage()
	var landed := w.mine().filter(func(e): return e.is_building).size()
	var rigs := alive("villager", DB.PLAYER).size()
	ok("The second Keep lands at the start", w.main_core().pos == World.START and landed == 2 and placed_well() == "", "%d buildings %s" % [landed, placed_well()])
	ok("A base that lost all its Villagers lands with three", rigs == 3 and w.mine().size() == landed + rigs, "%d Villagers" % rigs)
	w.run_over.connect(func(v): over[0] += 1 if not v else 10)
	await run(3.5)
	w.hit(w.main_core(), 1e6, null)
	ok("With Villagers left there is a minute to finish another Keep", w.phase == World.Phase.PLAY and over[0] == 0 and w.keep_t == DB.KEEP_GRACE)
	for u in alive("villager", DB.PLAYER):
		w.kill(u, null)
	await run(0.2)
	ok("Losing the last Keep ends the run once", w.phase == World.Phase.OVER and over[0] == 1)
	await run(1.0)
	# a foundation is not a Keep: it can't hold off defeat
	await arena()
	over[0] = 0
	w.run_over.connect(func(v): over[0] += 1 if not v else 10)
	var first := w.main_core()
	var base2 := w.place_building(DB.PLAYER, "keep", Vector2(68.5, 100.5), 0.5)
	ok("A foundation is not the main Keep", w.main_core() == first)
	w.kill(base2, null)
	ok("Losing a foundation doesn't end the run", w.phase == World.Phase.PLAY and over[0] == 0)
	w.place_building(DB.PLAYER, "keep", Vector2(68.5, 100.5), 0.5)
	w.kill(first, null)
	ok("Losing the last finished Keep ends the run, foundation or not", w.phase == World.Phase.OVER and over[0] == 1 and w.main_core() == null)
	await run(1.0)
	ok("And only once", over[0] == 1)
	# two keeps through several stages: the base must not drift
	await arena()
	w.place_building(DB.PLAYER, "keep", Vector2(68.5, 100.5))
	for i in 3:
		w.phase = World.Phase.CLEARED
		await next_stage()
		ok("Main Keep stays put, landing %d" % (i + 1), w.main_core().pos == World.START and alive("keep", DB.PLAYER).size() == 2)
		await run(3.4)


# ------------------------------------------------------------ what 0.3.0 changed
func order(k: String, us: Array, more := {}) -> bool:
	var c := {k = k, u = us.map(func(u): return u.id)}
	c.merge(more)
	return w.command(0, c)


func _changes() -> void:
	# --- what flies along
	await arena()
	Run.items = {}
	var a := unit("footman", World.START + Vector2(5, 5))
	var b := unit("crossbow", World.START + Vector2(6, 5))
	var bk := w.place_building(DB.PLAYER, "barracks", World.START + Vector2(9.5, 0.5))
	bk.rally = bk.pos + Vector2(3, 6)
	var keep := w.main_core()
	var node := w.nearest_node(keep.pos, "gold", 26.0)
	keep.rally = node.pos
	keep.rally_node = node
	var old := [a.id, b.id, bk.id]
	a.crown("quick" if Choices.TRAITS.has("quick") else Choices.TRAITS.keys()[0], 1)
	w.phase = World.Phase.CLEARED
	w.offers = []
	await next_stage()
	await run(3.4)
	var here := old.map(func(id): return w.find(w.came.get(id, 0)))
	ok("Everyone who flies along can be told apart afterwards", here.all(func(e): return Entity.ok(e)) and here[0].type == "footman" and here[0].champ != "" and here[1].type == "crossbow" and here[2].type == "barracks", str(w.came))
	ok("A rally point comes along with its building", here[2].rally.distance_to(here[2].pos + Vector2(3, 6)) < 3.0, "%s from %s" % [here[2].rally, here[2].pos])
	ok("A rally point on a mine finds the new mine", Entity.ok(w.main_core()) and is_instance_valid(w.main_core().rally_node) and w.main_core().rally_node.kind == "gold")

	# --- own choices are nobody's kill
	await arena({}, {scrap_magnet = 3, volatile = 3, ghosts = 3, cluster = 3})
	for id in DB.ITEMS:
		Run.enemy_items[id] = 3
	unit("raider", C + Vector2(4, 0), DB.ENEMY)
	var man := unit("footman", C + Vector2(1, 0))
	man.give({k = "hold"})
	var hut := w.place_building(DB.PLAYER, "cottage", C + Vector2(0, 4), 0.5)
	var hp := man.hp
	var money := w.ai.money
	w.cancel_building(hut)
	ok("Calling off a building sets off no item", w._bursts.is_empty() and w.ai.money == money and man.hp == hp and w._flags.is_empty() and alive("raider").size() == 1)

	# --- wagons
	await arena()
	var ws := [unit("wagon"), unit("wagon", C + Vector2(3, 0)), unit("wagon", C + Vector2(6, 0))]
	ws[1].use_ability()
	ok("Dig In with a mixed group digs all in", order("ability", ws, {a = "siege"}) and ws.all(func(u): return u.sieged))
	await run(DB.ABILITIES.siege.cd + 0.1)
	ok("and once more packs all up", order("ability", ws, {a = "siege"}) and ws.all(func(u): return not u.sieged))
	await run(DB.ABILITIES.siege.cd + 0.1)
	order("ability", ws, {a = "siege"})
	var x0: float = ws[0].pos.x
	order("attack", ws, {x = C.x + 20, y = C.y, t = 0, q = 0})
	await run(6.0)
	ok("Attack-move packs dug-in wagons up", ws[0].pos.x > x0 + 4.0, "%.1f" % (ws[0].pos.x - x0))

	# --- the horn and a half-built house
	await arena()
	var v := unit("villager", World.START + Vector2(6, 6))
	var at := w.snap("cottage", World.START + Vector2(9, 8))
	w.order_building("cottage", at, [v])
	var hut2: Building = alive("cottage", DB.PLAYER)[0]
	await until(func(): return hut2.progress > 0.05, 8.0)
	v.leave_mine()
	v.take_arms(3.0)
	v.give({k = "amove", p = World.START + Vector2(12, 12)})
	await run(3.5)
	ok("After the horn a Villager goes back to its building", v.order_kind() == "build" and v.orders[0].b == hut2, v.order_kind())
	ok("and finishes it", await until(func(): return hut2.progress >= 1.0, 60.0))

	# --- champions walk home as themselves
	await arena({second_wind = 200})
	var ch := champion("footman", Choices.TRAITS.keys()[0], C, DB.PLAYER)
	var name_ := ch.title()
	var trait_ := ch.champ
	w.kill(ch, unit("goblin", C + Vector2(1, 0), DB.ENEMY))
	await run(4.0)
	var back := alive("footman", DB.PLAYER)
	ok("A champion comes back a champion", back.size() == 1 and back[0].title() == name_ and back[0].champ == trait_ if back else false)

	# --- into the fog
	await arena()
	var hunter := unit("footman", C)
	var prey := dummy(C + Vector2(6, 0))
	await run(0.3)
	hunter.give({k = "attack", t = prey, last = prey.pos})
	await run(0.1)
	prey.pos = C + Vector2(40, 40)
	prey.seen = false
	await run(0.5)
	ok("Out of sight means out of sight", not prey.seen)
	await run(6.0)
	ok("A chase ends where the target was last seen", hunter.orders.is_empty() and hunter.pos.distance_to(C + Vector2(6, 0)) < 3.0, "%s" % hunter.pos)

	# --- the arrow
	await arena()
	for i in 6:
		unit("goblin", Vector2(100 + i, 30), DB.ENEMY)
	unit("goblin", Vector2(30, 30), DB.ENEMY).give({k = "move", p = Vector2(60, 20)})
	ok("No raid, no arrow", w.ai.front() == Vector2.INF)
	w.ai.memory.known[w.main_core().id] = {type = "keep", pos = w.main_core().pos, t = w.time, building = true}
	w.ai.wave_no = 5
	w.ai._attack_wave()
	ok("The arrow points at the raid alone", w.ai.front().distance_to(Vector2(102, 30)) < 6.0, str(w.ai.front()))
	for u in w.ai.raid.duplicate():
		w.kill(u, null)
	ok("and goes when the raid is beaten", w.ai.front() == Vector2.INF)

	# --- Villagers run
	await arena()
	Run.items = {}
	v = unit("villager", World.START + Vector2(-13, 6))
	w._send_mining(v)
	v.pos = World.START + Vector2(-13, 6)
	var was: String = v.order_kind()
	var gob := unit("goblin", v.pos + Vector2(-1.5, 0), DB.ENEMY)
	gob.give({k = "attack", t = v})
	ok("A Villager under attack runs", await until(func(): return v.order_kind() == "flee", 4.0))
	var far := v.pos.distance_to(w.main_core().pos)
	await run(1.5)
	ok("towards the Keep", v.pos.distance_to(w.main_core().pos) < far - 2.0, "%.1f then %.1f" % [far, v.pos.distance_to(w.main_core().pos)])
	w.kill(gob, null)
	ok("and goes back to work when it is over", was == "gather" and await until(func(): return v.order_kind() == "gather", 25.0), v.order_kind())
	v.leave_mine()
	order("smart", [v], {x = C.x, y = C.y, t = 0, q = 0})
	gob = unit("goblin", v.pos + Vector2(1, 0), DB.ENEMY)
	w.hit(v, 1.0, gob)
	ok("One that was just sent somewhere does as told", v.order_kind() == "move")

	# --- one Friar a press
	await arena()
	var friars := []
	for i in 4:
		friars.append(unit("friar", C + Vector2(i, 0)))
	order("ability", friars, {a = "pulse"})
	ok("One Friar casts per press", friars.filter(func(u): return u.ability_cd > 0).size() == 1)
	order("ability", friars, {a = "pulse"})
	ok("The next press takes the next", friars.filter(func(u): return u.ability_cd > 0).size() == 2)

	# --- a chest that is too dear
	await arena()
	Run.items = {}
	var box := w.add_chest("small", C + Vector2(5, 0))
	Run.gold = box.cost - 10
	man = unit("footman", C)
	await run(0.3)
	order("smart", [man], {x = box.pos.x, y = box.pos.y, t = box.id, q = 0})
	await run(6.0)
	ok("Without the gold they wait at the chest", not box.opened and man.order_kind() == "buy" and man.pos.distance_to(box.pos) < 3.0)
	Run.gold += 10
	await run(1.0)
	ok("and open it when the gold is there", box.opened and Run.gold == 0)

	# --- queues
	await arena()
	Run.gold = 5000
	keep = w.main_core()
	bk = w.place_building(DB.PLAYER, "barracks", C)
	for t in ["crossbow", "footman", "crossbow"]:
		bk.train(t)
	var gold := Run.gold
	ok("One in the middle of a queue can be called off", order("untrain", [bk], {i = 1, b = "footman"}) and bk.queue == ["crossbow", "crossbow"] and Run.gold == gold + DB.UNITS.footman.gold)
	ok("A click on one that has moved on does nothing", not order("untrain", [bk], {i = 1, b = "footman"}) and not order("untrain", [bk], {i = 7, b = "crossbow"}))
	var lines := DB.RESEARCH.keys().filter(func(id): return DB.RESEARCH[id].level == 1)
	var up: String = "%s_2" % DB.RESEARCH[lines[0]].line
	var s1 := w.place_building(DB.PLAYER, "smithy", C + Vector2(8, 0))
	var s2 := w.place_building(DB.PLAYER, "smithy", C + Vector2(16, 0))
	s1.train(lines[0])
	s2.train(up)
	ok("Two Smithies share a line", s1.queue.size() == 1 and s2.queue.size() == 1)
	s1.cancel_last()
	ok("Without level 1 there is no level 2", s2.queue.is_empty())

	# --- the last Keep
	await arena()
	var over := []
	w.run_over.connect(func(won): over.append(won))
	v = unit("villager", C)
	var half := w.place_building(DB.PLAYER, "keep", C + Vector2(4.5, 4.5), 0.9)
	w.kill(w.main_core(), null)
	v.give({k = "build", b = half})
	ok("A Keep finished within the minute saves the run", await until(func(): return half.progress >= 1.0, 40.0) and over.is_empty())
	await run(0.2)
	ok("and the clock is gone", w.keep_t == 0.0 and w.phase == World.Phase.PLAY)
	w.kill(half, null)
	await run(DB.KEEP_GRACE + 1.0)
	ok("Without one the run is over after a minute", over == [false] and w.phase == World.Phase.OVER)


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
				if w.chests.filter(func(c): return c.tier == tier and not c.free_reward).size() != data.chests[t]:
					note.call("chests", tag)
			if w.objectives_left() != {great_hall = data.hearts, war_tent = data.pits} or alive("spike_tower").size() != data.spines:
				note.call("hive", "%s %s" % [tag, w.objectives_left()])
			var o := placed_well()
			if o != "":
				note.call("overlap", "%s %s" % [tag, o])
			var nodes_at := {}
			for n in w.nodes:
				if nodes_at.has(Vector2i(n.pos)):
					note.call("overlap", tag + " nodes")
				nodes_at[Vector2i(n.pos)] = true
			# flood from the first Keep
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
			for f in w.finds:
				if not seen.has(Vector2i(f.pos)):
					note.call("reach", "%s %s" % [tag, f.kind])
				if w._disc(f.pos, 3.0).any(func(c): return w.grid.is_point_solid(c)):
					note.call("finds on open ground, not in the river", "%s %s" % [tag, f.kind])
			var mines := w.nodes.filter(func(n): return n.kind == "gold")
			var home := w.nodes.filter(func(n): return n.pos.distance_to(World.START) < 26)
			if home.filter(func(n): return n.kind == "gold").size() != 1 or home.size() < 80:
				note.call("home resources", "%s %d" % [tag, home.size()])
			if mines.size() != 1 + data.hearts + 3:
				note.call("expansions", "%s %d mines" % [tag, mines.size()])
			for m in mines:
				var wood := w.nodes.filter(func(n): return n.kind == "wood" and n.pos.distance_to(m.pos) < 24.0 and w.can_reach_tree(n)).size()
				if wood < 6:
					note.call("wood near every mine", "%s mine at %s, %d trees" % [tag, m.pos, wood])
				if not touch.call(m.door(), 0.6):
					note.call("reach", tag + " the door of a mine")
			var clear := true
			for c in w._disc(World.START, 20.0):
				if w.grid.is_point_solid(c) and not nodes_at.has(c) and not w.pockets.has(c) and w.main_core().pos.distance_to(Vector2(c)) < 20 and mines.all(func(m): return m.pos.distance_to(Vector2(c)) > 4.0) and Vector2(c).distance_to(World.START) > 5 and c.x > 3 and c.y < 124:
					clear = false
			if not clear or w.ents.any(func(e): return e.team == DB.ENEMY and e.pos.distance_to(World.START) < 26):
				note.call("landing zone", tag)
			# the land: its two landmarks stand, bridges can be walked, the same seed gives the same land
			var marks: Array = [["ruin_", "windmill"], ["ship_ice", "ice_hut"], ["tower_sunken", "old_tree"],
				["ribs_giant", "fire_cone"], ["totem", "drum_big"], ["ribs_giant", "spire"]][stage - 1]
			for m in marks:
				if not w.land.things.any(func(t): return t.m.begins_with(m)):
					note.call("landmarks", "%s no %s" % [tag, m])
			for b in w.land.bridges:
				for k in range(-4, 5):
					var step: Vector2 = b.p + Vector2.from_angle(b.a) * k
					if Rect2(4, 4, 120, 120).has_point(step) and w.grid.is_point_solid(Vector2i(step)):      # the rim is always shut
						note.call("bridges", tag)
						break
			if sd < 3:
				seed(1000 * stage + sd)
				Run.reset(1)
				Run.stage = stage
				var twin := World.new()
				add_child(twin)
				if twin.land.kind != w.land.kind or str(twin.land.things) != str(w.land.things):
					note.call("same land", tag)
				twin.free()
		await get_tree().process_frame
	for k in ["chests", "hive", "overlap", "reach", "home resources", "expansions", "wood near every mine", "landing zone", "landmarks", "bridges", "same land", "finds on open ground, not in the river"]:
		var l: Array = bad.get(k, [])
		ok("240 maps: %s" % k, l.is_empty(), "%d bad, e.g. %s" % [l.size(), l.slice(0, 3)] if l else "")


# --------------------------------------------------------------- pathfinding
func _paths() -> void:
	for gap in [2, 4]:
		await arena()
		for y in range(4, 124):
			if y < 64 or y >= 64 + gap:
				w.block(Vector2i(74, y), true)
		var us := []
		for i in 30:
			us.append(unit("wagon" if i % 5 == 0 else "crossbow", Vector2(56 + i % 6 * 2, 55 + i / 6 * 2)))
			us[-1].give({k = "move", p = Vector2(90 + i % 6 * 2, 60 + i / 6 * 2)})
		await until(func(): return us.all(func(u): return u.orders.is_empty()), 45.0)
		var through := us.filter(func(u): return u.pos.x > 75).size()
		ok("30 units through a gap %d wide" % gap, through == 30, "%d through" % through)
	await arena()
	w.block_disc(C, 5)
	var a := unit("crossbow", C + Vector2(-12, 3))
	a.give({k = "move", p = C})
	await run(8.0)
	ok("A target inside rock: walk up to it and stop", a.orders.is_empty() and a.pos.distance_to(C) < 7 and not w.solid(a.pos))
	a.give({k = "move", p = Vector2(-20, 300)})
	await run(45.0)
	ok("A target off the map: stop at the edge", a.orders.is_empty() and not w.solid(a.pos))
	# walled in
	await arena()
	a = unit("crossbow", C)
	for x in range(-4, 5):
		for y in range(-4, 5):
			if maxi(absi(x), absi(y)) == 4:
				w.block(Vector2i(C) + Vector2i(x, y), true)
	a.give({k = "move", p = C + Vector2(20, 0)})
	await run(6.0)
	ok("Walled in: gives up at the wall", a.orders.is_empty() and a.pos.distance_to(C) < 4)
	await arena()
	a = unit("villager", C)
	var b := unit("crossbow", C + Vector2(0.5, 0.5))
	w.order_building("barracks", C, [a])
	await until(func(): return alive("barracks", DB.PLAYER)[0].progress > 0.05, 8.0)
	ok("Units under a new building get out", not w.solid(a.pos) and not w.solid(b.pos))
	ok("And the builder builds", alive("barracks", DB.PLAYER)[0].progress > 0.05)
	# melee through a crowd at each building size
	for type in DB.BUILDINGS:
		await arena()
		var t := w.place_building(DB.ENEMY, type, w.snap(type, C))
		w.place_building(DB.ENEMY, "great_hall", Vector2(100.5, 30.5))
		t.max_hp = 1e6
		t.hp = 1e6
		var wk := unit("villager", C + Vector2(-9, -9))
		wk.give({k = "attack", t = t})
		await until(func(): return t.hp < 1e6, 8.0)
		ok("Villager can hit a %s diagonally" % type, t.hp < 1e6)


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
		var u := unit(["crossbow", "crossbow", "crossbow", "friar", "wagon", "owl"][i % 6], C + Vector2(-12 - i / 12 * 1.3, i % 12 * 1.4 - 8))
		u.give({k = "amove", p = C + Vector2(30, 0)})
	for i in 110:
		var u := unit(["goblin", "goblin", "potter", "tusker", "vulture"][i % 5], C + Vector2(14 + i / 12 * 1.3, i % 12 * 1.4 - 8), DB.ENEMY)
		u.give({k = "amove", p = C + Vector2(-30, 0)})
	w.set_physics_process(false)
	var ms := []
	var most := 0
	for i in 600:
		# keep the numbers up
		while w.ents.size() < 180:
			var foe := alive("goblin").size() < 60
			var u := unit("goblin" if foe else "crossbow", C + Vector2(25 if foe else -25, randf_range(-12, 12)), DB.ENEMY if foe else DB.PLAYER)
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
## Bolts deal their damage when they arrive, not when they are shot.
func _bolts() -> void:
	await own(0, "salvo", 0)
	var a := unit("crossbow", C, 0)
	var t := dummy(C + Vector2(5, 0), 1)
	await run(0.1)
	a.set("cd", 99.0)
	t.hits.clear()
	w.bolts.clear()
	w.attack(a, t)
	ok("A bolt in the air has not hurt anybody yet", t.hits.is_empty() and w.bolts.size() == 1)
	w._tick_bolts(9.0)
	near("Then it deals its damage once", total(t), a.st.dmg)
	w.attack(a, t)
	w.kill(a, null)
	w._tick_bolts(9.0)
	ok("Also when the archer has died meanwhile", t.hits.size() == 2 and w.bolts.is_empty())
	var b := unit("crossbow", C, 0)
	var by := dummy(t.pos + Vector2(0.9, 0), 1)
	var off := dummy(t.pos + Vector2(6, 0), 1)
	b.set("cd", 99.0)
	await run(0.1)
	by.hits.clear()
	off.hits.clear()
	w.bolts.clear()
	w.attack(b, t)
	w.kill(t, null)
	w._tick_bolts(9.0)
	ok("When the target has died, it strikes whoever stands right there", by.hits.size() == 1 and off.hits.is_empty())


func _fights() -> void:
	await _bolts()
	await _front()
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
	var keep := w.main_core()
	keep.hp = keep.max_hp
	Run.gold += 300
	Run.wood += 100
	w.ai.money += 15
	var mine := w.mine().filter(func(e): return not e.is_building)
	if mine.size() < 70:
		for i in 10:
			mine.append(unit(["crossbow", "footman", "friar", "wagon", "owl"].pick_random(), w.nearest_free(keep.pos + Vector2(randf_range(-9, 9), 7))))
	var foes := w.ents.filter(func(e): return e.team == DB.ENEMY)
	for u in mine:
		var r := randf()
		if u.is_worker():
			if r < 0.05 and w.chests:
				u.give({k = "buy", c = w.chests.pick_random()})
			elif r < 0.1:
				var type: String = ["cottage", "watchtower", "barracks"].pick_random()
				var at := w.find_spot(type, keep.pos + Vector2(randf_range(-14, 14), randf_range(-14, 14)))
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
			u.give({k = "move", p = keep.pos}, true)
		elif r < 0.6:
			u.use_ability()
	for b in w.mine().filter(func(e): return e.is_building):
		if b.progress < 1 and randf() < 0.05:
			w.cancel_building(b)
		elif b.d.has("trains"):
			b.train(b.d.trains.pick_random())


# -------------------------------------------------------------------- choices
## A fresh map of this land with this twist, up to the landing.
func land(stage: int, twist: String, sd := 5) -> void:
	close()
	seed(sd)
	Run.reset(1)
	Run.stage = stage
	Run.land = twist
	w = World.new()
	w.map_seed = sd
	add_child(w)


func champion(type: String, trait_: String, at := C, team := DB.ENEMY) -> Unit:
	var u := unit(type, at, team)
	u.crown(trait_, 0)
	return u


func _choices() -> void:
	# --- where to fly
	var bad := []
	var kinds := {}
	for sd in 60:
		for st in range(2, 7):
			Run.land = "rich"
			var o := Choices.offers(st, sd)
			kinds[o[0]] = true
			if o.size() != 2 or o[0] == o[1] or "rich" in o or (st == 6 and not (Choices.LANDS[o[0]].has("boss") and Choices.LANDS[o[1]].has("boss"))):
				bad.append(o)
	ok("Two different lands, never the present one", bad.is_empty() and kinds.size() == Choices.LANDS.size() - 1, "%s" % [bad.slice(0, 3)])
	await land(3, "")
	# every chosen land has ORCS times more orcs: compare with that
	var plain := {chests = w.chests.size(), trees = w.nodes.filter(func(n): return n.kind == "wood").size(), army = 0, spikes = alive("spike_tower").size(), tents = alive("war_tent").size(),
		mine = w.nearest_node(World.START, "gold", 30).amount, first = w.ai.wave_t, champs = _champs().size(), cost = Run.chest_cost("small"), free = w.chests.filter(func(c): return c.free_reward).size()}
	for u in w.ai.army():
		plain.army += u.worth()
	plain.army = int(plain.army * Choices.ORCS)
	var men := w.mine().filter(func(e): return not e.is_building and not e.is_worker()).size()
	for k in Choices.LANDS:
		await land(3, k)
		var d: String = Choices.LANDS[k].plus + " | " + Choices.LANDS[k].minus
		ok("Everything on free ground: " + k, placed_well() == "", placed_well())
		match k:
			"rich":
				near("%s: raids sooner" % k, w.ai.wave_t, plain.first * 0.6)
				w.phase_t = 0.0
				var v := w.mine("villager")[0] as Unit
				await until(func(): return v.cargo > 0, 40.0)
				near("%s: a load of gold" % k, v.cargo, 7)
			"attic": ok(d, w.chests.size() - w.chests.filter(func(c): return c.free_reward).size() == plain.chests - plain.free + 6 and alive("war_tent").size() == plain.tents + 1)
			"soup":
				near("%s: first raid" % k, w.ai.wave_t, plain.first + 60)
				var u := unit("crossbow", Vector2(64, 64))
				w._vis_t = 0
				w._update_vision(0.1)
				ok("%s: nobody sees far" % k, w.sees(u.pos + Vector2(5, 0)) and not w.sees(u.pos + Vector2(9, 0)))
				var g := unit("goblin", Vector2(40, 64), DB.ENEMY)
				w._index_entities()
				ok("%s: neither do the orcs" % k, w.ai.memory.sees(g.pos + Vector2(6, 0), 0) and not w.ai.memory.sees(g.pos + Vector2(0, 8), 0))
			"village":
				var trees := w.nodes.filter(func(n): return n.kind == "wood").size()
				ok(d, w.chests.filter(func(c): return c.free_reward and c.tier == "small").size() == 3 and trees < plain.trees * 0.65, "%d of %d trees" % [trees, plain.trees])
			"fair": ok(d, _champs().filter(func(u): return not u.bandit).size() == 3)
			"market": near(d, Run.chest_cost("small"), plain.cost * 0.7, 0.02)
			"fort": ok(d, w.mine("watchtower").size() == 2 and w.mine("catapult").size() == 1 and alive("spike_tower").size() >= plain.spikes * 1.5 - 1)
			"feast":
				var size := 0
				for u in w.ai.army():
					size += u.worth()
				ok(d, size < plain.army * 0.75 and is_equal_approx(w.stage.rate, DB.STAGES[2].rate * 1.35 * Choices.ORCS), "%d of %d" % [size, plain.army])
			"swords": ok(d, w.mine("footman").size() == 4 and w.mine("crossbow").size() == 3 and w.nearest_node(World.START, "gold", 30).amount * 2 == plain.mine)
	await arena()
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 50.5)), null)
	ok("A won land offers two flights", w.offers.size() == 2)
	ok("The host picks", w.command(0, {k = "fly", i = 1}) and w.offer_pick == 1)
	ok("Nonsense is refused", not w.command(0, {k = "fly", i = 2}) and not w.command(0, {k = "fly"}) and not w.command(0, {k = "learn", p = "gold"}))
	var want: String = w.offers[1]
	w.lift_off()
	ok("That is where the base goes", Run.land == want)
	close()

	# --- champions
	await arena()
	var plain_u := unit("raider", Vector2(20, 20), DB.ENEMY)
	var ch := champion("raider", "shielded", Vector2(30, 20))
	near("A champion's health", ch.max_hp, plain_u.max_hp * Choices.CHAMP_HP)
	near("A champion's blow", ch.st.dmg, plain_u.st.dmg * Choices.CHAMP_DMG)
	near("Shielded", ch.shield, ch.max_hp * Choices.CHAMP_SHIELD)
	ok("It counts for several", ch.worth() == 3 * plain_u.worth())
	w.recalc_stats()
	near("It stays one when the numbers are worked out again", ch.max_hp, plain_u.max_hp * Choices.CHAMP_HP)
	var t := unit("footman", Vector2(80, 80))
	w.hit(t, 5.0, champion("raider", "burning", Vector2(81, 80)))
	ok("Burning", t.burn_t > 2.9 and t.burn >= 5.0)
	w.hit(t, 5.0, champion("raider", "frosty", Vector2(81, 80)))
	ok("Frosty", t.slow_t > 1.9)
	var thief := champion("raider", "thieving", Vector2(100, 100))
	var gold := Run.gold
	for i in 3:
		w.hit(t, 1.0, thief)
	ok("Thieving", Run.gold == gold - thief.carried_credits and thief.carried_credits == 3 * Run.bounty(Choices.CHAMP_THEFT))
	Run.gold = 0
	w.hit(t, 1.0, thief)
	ok("It can't steal from an empty purse", Run.gold == 0)
	var stolen := thief.carried_credits
	var chests := w.chests.size()
	w.kill(thief, null)
	ok("Dead, it gives everything back and a chest or a purse", Run.gold >= stolen and (Run.gold == stolen + Run.bounty(Choices.CHAMP_GOLD) or w.chests.size() == chests + 1))
	await arena()
	var loud := champion("raider", "summoning", Vector2(64, 64))
	dummy(Vector2(66, 64), DB.PLAYER)
	w.ai.growth = 1.0
	w.stage.cap = 0
	await run(3.0)
	ok("A loud one calls only as many as the budget pays", alive("goblin").size() == 1 and w.ai.growth < 1.0, "%d" % alive("goblin").size())
	w.kill(loud, null)
	await arena()
	w.place_building(DB.ENEMY, "war_tent", Vector2(90.5, 40.5))
	w.ai.champ_t = 0.0
	w.ai.growth = Choices.CHAMP_COST * 2 - 0.5
	w.ai._grow()
	ok("The orcs save up for a champion", w.ai.army().is_empty() and w.ai.growth > 5.0)
	w.ai.growth = Choices.CHAMP_COST * 2
	w.ai._grow()
	ok("And pay for it", _champs().size() == 1 and w.ai.growth < 0.01 and w.ai.champ_t > 0.0)

	# --- things to find
	var sets := {}
	bad = []
	for st in range(1, 7):
		for sd in 12:
			await land(st, "", 100 + sd)
			var set_ := w.finds.map(func(f): return f.kind)
			set_.sort()
			sets[str(set_)] = true
			if set_.size() < 1 or set_.size() > 4 or w.finds.any(func(f): return f.known or w.solid(f.pos) or f.pos.distance_to(World.START) < 28 or w.find_path(World.START + Vector2(0, 5), f.pos).is_empty()):
				bad.append("%d/%d %s" % [st, sd, set_])
	ok("Two to four things, hidden, on open ground", bad.is_empty() and sets.size() > 15, "%d sets, bad %s" % [sets.size(), bad.slice(0, 4)])
	var again := 0
	for i in 20:
		var last := Run.last_finds.duplicate()
		seed(i)
		w.free()
		w = World.new()
		add_child(w)
		again += int(Run.last_finds == last)
	ok("Never the same set twice running", again == 0)

	await arena()
	var f := w.add_find("merchant", C)
	f.goods = ["scope", "leech", "dice"]
	f.known = true
	ok("No trade before someone is there", not w.command(0, {k = "trade", t = f.id, i = 0}))
	var m := unit("crossbow", C + Vector2(4, 0))
	ok("A unit goes there", w.command(0, {k = "smart", u = [m.id], x = C.x, y = C.y, t = f.id}) and m.order_kind() == "buy")
	await until(func(): return f.met, 5.0)
	gold = Run.gold
	var price := f.price(1)
	ok("One of three for its price", w.command(0, {k = "trade", t = f.id, i = 1}) and Run.gold == gold - price and Run.items == {leech = 1} and w.finds.is_empty())
	f = w.add_find("shrine", C)
	f.known = true
	f.met = true
	ok("The shrine wants three soldiers", not w.command(0, {k = "trade", t = f.id, i = 1}))
	for i in 3:
		unit("crossbow", C + Vector2(i, 3))
	unit("wagon", C + Vector2(0, -4))
	w._index_entities()
	ok("And takes the cheapest", w.command(0, {k = "trade", t = f.id, i = 1}) and alive("crossbow", DB.PLAYER).size() == 1 and alive("wagon", DB.PLAYER).size() == 1 and Run.items.size() == 2 or Run.items.get("leech", 0) == 2)
	f = w.add_find("cage", C)
	m = alive("crossbow", DB.PLAYER)[0]
	var guard := unit("goblin", C + Vector2(5, 0), DB.ENEMY)
	w._index_entities()
	w.visit(f, m)
	ok("Not under the eyes of the guards", not f.opened)
	w.kill(guard, null)
	w._index_entities()
	w.visit(f, m)
	var friend: Array = w.mine().filter(func(e): return not e.is_building and e.champ != "")
	ok("Someone big joins", f.opened and friend.size() == 1 and friend[0].title() in Choices.FRIENDS)
	f = w.add_find("catapult", C + Vector2(10, 0))
	var wood := Run.wood
	w.visit(f, m)
	ok("A mended catapult", w.mine("catapult").size() == 1 and Run.wood == wood - Choices.MEND.wood)
	f = w.add_find("cart", C + Vector2(20, 0))
	gold = Run.gold
	w.visit(f, m)
	ok("The cart pays", Run.gold == gold + Run.bounty(Choices.CART_GOLD))
	# the orcs: only what they saw
	await arena()
	w.place_building(DB.ENEMY, "great_hall", Vector2(100.5, 30.5))
	f = w.add_find("cart", Vector2(64, 64))
	var g := unit("goblin", Vector2(100, 40), DB.ENEMY)
	w.ai.errand_t = 0.0
	w._index_entities()
	w.ai.memory.look()
	w.ai._errands()
	ok("The orcs don't go for what they haven't seen", g.orders.is_empty())
	g.pos = Vector2(66, 64)
	w._index_entities()
	w.ai.memory.look()
	w.ai._errands()
	ok("But for what they have", g.order_kind() == "buy")
	await until(func(): return f.opened, 6.0)
	ok("They carry it off", f.opened and g.carried_credits == Run.bounty(Choices.CART_GOLD))
	gold = Run.gold
	w.kill(g, null)
	ok("Stop the thief and it is yours", Run.gold >= gold + Run.bounty(Choices.CART_GOLD))
	f = w.add_find("merchant", C)
	f.goods = ["scope", "leech", "dice"]
	g = unit("goblin", C, DB.ENEMY)
	w.ai.money = f.cost - 1
	w.visit(f, g)
	ok("The orcs pay too", not f.opened and Run.enemy_items.is_empty())
	w.ai.money = f.cost
	w.visit(f, g)
	ok("And get one item", f.opened and Run.enemy_items.size() == 1 and w.ai.money < 1)
	var out := unit("goblin", Vector2(20, 20), DB.ENEMY)
	out.bandit = true
	var spy := w.add_find("cart", Vector2(22, 20))
	w._index_entities()
	w.ai.memory.look()
	ok("Bandits march with nobody and tell nobody", not out in w.ai.army() and not w.ai.memory.finds.has(spy.id))

	# --- the horn
	await arena()
	ok("Three powers to begin with", w.learn == Choices.FIRST_HORNS)
	ok("Learn one", w.command(0, {k = "learn", p = "rocks"}) and Run.horns == ["rocks"] and w.learn.is_empty())
	var d2 := dummy(C, DB.ENEMY, 0.6)
	ok("Rocks", w.command(0, {k = "horn", i = 0, x = C.x, y = C.y}))
	await run(5.0)
	ok("They hurt", total(d2) >= 20.0, "%.0f" % total(d2))
	ok("Then the horn needs breath", not w.command(0, {k = "horn", i = 0, x = C.x, y = C.y}) and w.horn_left("rocks") > 100)
	ok("There is no second power yet", not w.command(0, {k = "horn", i = 1, x = C.x, y = C.y}))
	Run.horns = ["arms", "barricade"]
	var v := unit("villager", World.START + Vector2(8, 0))
	ok("Everybody out", w.command(0, {k = "horn", i = 0, x = C.x, y = C.y}) and not v.is_worker() and is_equal_approx(v.st.dmg, DB.UNITS.villager.dmg * 4) and v.order_kind() == "amove")
	await run(Choices.ARMS_TIME + 0.5)
	ok("And back to work", v.is_worker() and v.st.dmg == DB.UNITS.villager.dmg and v.order_kind() in ["gather", "idle"])
	ok("A barricade", w.command(0, {k = "horn", i = 1, x = C.x, y = C.y}) and w.mine("barricade").size() >= 4, "%d" % w.mine("barricade").size())
	await run(Choices.WALL_TIME + 0.5)
	ok("It falls over by itself", w.mine("barricade").is_empty())
	Run.horns = ["feast", "fright"]
	var sick := unit("wagon", C)
	sick.hp = 20.0
	g = unit("goblin", C + Vector2(2, 0), DB.ENEMY)
	g.give({k = "amove", p = C})
	w._index_entities()
	w.command(0, {k = "horn", i = 0, x = C.x, y = C.y})
	near("Second breakfast", sick.hp, 20 + sick.max_hp * 0.6)
	w.command(0, {k = "horn", i = 1, x = C.x, y = C.y})
	ok("One wrong note", g.order_kind() == "move" and g.orders.size() == 2)
	Run.horns = ["rocks"]
	Run.stage = 3
	ok("No second power before land 4", Choices.horns_offered(1).is_empty())
	Run.stage = 4
	ok("Then three others", Choices.horns_offered(1).size() == 3 and not "rocks" in Choices.horns_offered(1))

	# --- ways to start
	for s in Choices.STARTS:
		close()
		Run.reset(1)
		Run.begin_with(s)
		w = World.new()
		add_child(w)
		var b: Dictionary = Choices.STARTS[s]
		ok("Start: %s" % b.name, b.units.keys().all(func(x): return w.mine(x).size() == b.units[x]) and Run.gold == b.gold and Run.items.size() == int(b.has("item"))
			and w.mine().filter(func(e): return e.is_building and not e.d.has("wall")).size() == 1 + b.get("buildings", []).size())
	var was := Choices.progress_path
	Choices.progress_path = "user://progress_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Choices.progress_path))
	Run.reset(1)
	ok("Locked at first", Choices.check_goals().is_empty() and not Choices.unlocked("guard") and Choices.unlocked("farm"))
	Run.stage = 3
	ok("Land 3 unlocks one", Choices.check_goals() == ["Unlocked for your next run: start as Garrison"] and Choices.unlocked("guard") and Choices.check_goals().is_empty())
	ok("Heroes and items too", not Choices.hero_open("ranger") and Choices.hero_open("marshal") and Choices.last_hero() == "marshal")
	Choices.keep = true
	ok("A locked item is in no chest", range(3000).all(func(_i): return not Choices.LOCKED_ITEMS.has(Run.roll_item([0.5, 0.5, 0.0]))))
	Choices.keep = false
	Run.stage = 5
	Run.hero_xp = Choices.HERO_XP[4]
	for i in 25:
		Run.note("wall")
		Run.note("wizard")
		Run.note("champion")
	Run.saved_buildings = range(12).map(func(_i): return {type = "cottage"}) + [{type = "wall"}]
	ok("Everything can be earned", Choices.check_goals().size() == Choices.goals().size() - 1 - int(not Choices.open("starts", "traders")), str(Choices.goals().filter(func(g): return not Choices.open(g[0], g[1]))))
	Choices.remember_hero("ranger")
	ok("The choice is remembered", Choices.last_hero() == "ranger")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Choices.progress_path))
	Choices.progress_path = was


## What came with 0.4.0: heroes, spells, walls, gifts, pings, a saved run.
func _features() -> void:
	# --- a hero
	await arena()
	ok("Without a hero nothing changes", w.hero() == null and Run.hero_level() == 1)
	Run.hero = "marshal"
	var h := unit("marshal")
	ok("The hero is found", w.hero() == h and h.is_hero() and h.d.supply == 0)
	var hp := h.max_hp
	w.kill(unit("tusker", C + Vector2(3, 0), DB.ENEMY), h)
	near("It learns from what dies nearby", Run.hero_xp, DB.UNITS.tusker.cost)
	w.kill(unit("tusker", C + Vector2(40, 0), DB.ENEMY), null)
	near("and half from what dies far away", Run.hero_xp, DB.UNITS.tusker.cost * 1.5)
	Run.hero_xp = Choices.HERO_XP[0] - 0.1
	w.kill(unit("goblin", C + Vector2(3, 0), DB.ENEMY), h)
	ok("Level 2", Run.hero_level() == 2)
	near("makes it stronger", h.max_hp, hp * (1 + Choices.HERO_GROWS))
	w.kill(h, null)
	ok("A fallen hero is gone for a while", w.hero() == null and w.hero_t > 30.0, "%.0f" % w.hero_t)
	await run(w.hero_t + 0.2)
	ok("and comes back at the Keep", w.hero() != null and w.hero().pos.distance_to(World.START) < 8.0)
	h = w.hero()
	h.pos = C
	var f := unit("footman", C + Vector2(2, 0))
	w._index_entities()
	h.ability_cd = 0.0
	ok("One for the Road", w.command(0, {k = "ability", u = [h.id], a = "rousing"}) and f.drive_t > 5.0, "%.1f" % f.drive_t)
	for who in ["ranger", "archmage"]:
		await arena()
		Run.hero = who
		h = unit(who)
		var ds: Array = range(4).map(func(i): return dummy(C + Vector2(6, i * 4 - 6)))
		w._index_entities()
		h.ability_cd = 0.0
		ok("%s casts" % DB.UNITS[who].name, w.command(0, {k = "ability", u = [h.id], a = h.ability}))
		await run(2.5)
		ok("and hits several", ds.filter(func(d): return d.hits.any(func(v): return v > DB.UNITS[who].dmg * 2.5)).size() >= 3, str(ds.map(func(d): return d.hits.size())))
	# the hero flies along, also when it is dead at lift-off
	await arena()
	Run.hero = "marshal"
	Run.hero_xp = Choices.HERO_XP[1] + 1.0
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	await next_stage()
	ok("The hero comes along to the next land", w.hero() != null and Run.hero_level() == 3)

	# --- spellcasters
	await arena()
	var yard := w.place_building(DB.PLAYER, "barracks", C + Vector2(0.5, 0.5))
	ok("A Wizard needs a Smithy", yard.train("wizard") != "")
	w.place_building(DB.PLAYER, "smithy", C + Vector2(8.5, 0.5))
	w.place_building(DB.PLAYER, "cottage", C + Vector2(14, 0))
	ok("and then comes", yard.train("wizard") == "")
	await until(func(): return not w.mine("wizard").is_empty(), 60.0)
	ok("out of the Barracks", w.mine("wizard").size() == 1 and Run.made.get("wizard", 0) == 1)
	await arena()
	var a := unit("wizard")
	var b := unit("wizard", C + Vector2(1.5, 0))
	var orc := unit("tusker", C + Vector2(6, 0), DB.ENEMY)
	for e in [a, b, orc]:
		e.give({k = "hold"})
	await run(0.2)
	var life := orc.hp
	a.ability_cd = 0.0
	b.ability_cd = 0.0
	w.command(0, {k = "ability", u = [a.id, b.id], a = "cold"})
	ok("One Cold Snap at a time", int(a.ability_cd > 0) + int(b.ability_cd > 0) == 1)
	ok("It hurts and slows", orc.slow_t > 3.0 and orc.hp < life)
	await arena()
	var singer := unit("shaman", C, DB.ENEMY)
	var pal := unit("tusker", C + Vector2(2, 0), DB.ENEMY)
	dummy(C + Vector2(4, 0), DB.PLAYER, 0.6, "footman")
	await until(func(): return pal.drive_t > 0.0, 10.0)
	ok("A shaman's song drives the others", pal.drive_t > 0.0 and singer.casts > 0)

	# --- one of three
	await arena()
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	await run(0.2)
	var g: Array = w.gifts.duplicate()
	ok("Three different things to choose from", w.phase == World.Phase.CLEARED and g.size() == 3 and g[0] != g[1] and g[1] != g[2] and g[0] != g[2])
	var other: String = DB.ITEMS.keys().filter(func(i): return not i in g)[0]
	ok("Nothing else", not w.command(0, {k = "gift", p = other}) and not w.command(0, {k = "gift"}) and not w.command(0, {k = "gift", p = 3}))
	ok("Take one", w.command(0, {k = "gift", p = g[1]}) and Run.items == {g[1]: 1} and w.gifts.is_empty())
	ok("and only one", not w.command(0, {k = "gift", p = g[0]}))
	await arena()
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	await run(0.2)
	g = w.gifts.duplicate()
	w.lift_off()
	ok("Who doesn't choose gets the first", Run.items == {g[0]: 1})

	# --- pings
	await arena()
	ok("A ping", w.command(0, {k = "ping", x = 50, y = 60, i = 1}) and w.pings.size() == 1 and w.pings[0].p == Vector2(50, 60))
	ok("Not too many", not w.command(0, {k = "ping", x = 50, y = 60, i = 1}))
	ok("Nor nonsense", not w.command(1, {k = "ping", x = 50, y = 60, i = 7}) and not w.command(1, {k = "ping", i = 0}))

	# --- walls and gates
	ok("A line of wall turns one corner", World.wall_line(Vector2(10, 10), Vector2(16, 14)) == [Vector2(10, 10), Vector2(12, 10), Vector2(14, 10), Vector2(16, 10), Vector2(16, 12), Vector2(16, 14)])
	ok("One click is one piece", World.wall_line(Vector2(10, 10), Vector2(10.6, 9.5)).size() == 1)
	await arena()
	var v := unit("villager", C + Vector2(0, 2))
	var v2 := unit("villager", C + Vector2(10, 2))
	var gold := Run.gold
	ok("Draw a wall", w.command(0, {k = "walls", u = [v.id, v2.id], x = C.x, y = C.y, x2 = C.x + 10, y2 = C.y}) and w.mine("wall").size() == 6 and w.walls == 6)
	near("Every piece is paid", gold - Run.gold, 6 * DB.BUILDINGS.wall.gold)
	ok("Both Villagers build", v.orders.size() == 3 and v2.orders.size() == 3)
	await until(func(): return w.mine("wall").all(func(x): return x.progress >= 1.0), 60.0)
	ok("It gets finished", w.mine("wall").all(func(x): return x.progress >= 1.0) and Run.made.wall == 6)
	await ring_of_walls()
	var inside := unit("footman", C)
	var out_ := C + Vector2(20, 0)
	inside.give({k = "move", p = out_})
	await run(14.0)
	ok("Nobody walks through a wall", inside.pos.distance_to(C) < 9.0, str(inside.pos))
	var piece: Building = w.mine("wall").filter(func(x): return x.pos == C + Vector2(8, 0))[0]
	gold = Run.gold
	ok("Make a gate", w.command(0, {k = "gate", u = [piece.id]}) and w.mine("gate").size() == 1 and gold - Run.gold == DB.GATE.gold and w.walls == 32, str(w.walls))
	inside.give({k = "move", p = out_})
	await run(14.0)
	ok("The own side walks out through the gate", inside.pos.distance_to(out_) < 1.0, str(inside.pos))
	inside.give({k = "move", p = C})
	await run(14.0)
	ok("and back in", inside.pos.distance_to(C) < 1.0, str(inside.pos))
	inside.give({k = "hold"})
	var gate: Building = w.mine("gate")[0]
	ok("For orcs a gate is a wall", w.solid(gate.pos) and not w.solid(gate.pos, DB.PLAYER))
	var foe := unit("raider", C + Vector2(20, 0), DB.ENEMY)
	foe.give({k = "amove", p = C})
	await until(func(): return w.walls < 32, 90.0)
	ok("An orc breaks through", w.walls < 32 and w.wall_between(C + Vector2(20, 0), C) == null)
	await until(func(): return foe.dead or foe.pos.distance_to(C) < 5.0, 30.0)
	ok("and comes in", not is_instance_valid(foe) or foe.dead or foe.pos.distance_to(C) < 5.0)
	await ring_of_walls()
	w.fade(w.mine("wall").filter(func(x): return x.pos == C + Vector2(0, -8))[0])
	ok("If there is a way round, orcs take it", w.wall_between(C + Vector2(20, 0), C) == null)
	foe = unit("goblin", C + Vector2(20, 0), DB.ENEMY)
	foe.give({k = "amove", p = C})
	await until(func(): return foe.pos.distance_to(C) < 3.0, 20.0)
	ok("without touching the wall", w.mine("wall").all(func(x): return x.hp == x.max_hp) and foe.pos.distance_to(C) < 3.0, str(foe.pos))
	piece = w.mine("wall")[0]
	gold = Run.gold
	ok("Tear one down for half the price", w.command(0, {k = "tear", u = [piece.id]}) and Run.gold - gold == int(DB.BUILDINGS.wall.gold * 0.5) and w.walls == 30, "%d" % w.walls)
	ok("But no other building", not w.command(0, {k = "tear", u = [w.main_core().id]}))
	ok("Walls are no target for an attack", w.ai.memory.targets().is_empty() or w.ai.memory.targets().all(func(t): return t.pos.distance_to(C) > 12.0))

	# --- a saved run
	var was := SaveGame.path
	SaveGame.path = "user://run_test.sav"
	await arena()
	Run.hero = "marshal"
	Run.hero_xp = Choices.HERO_XP[1] + 1.0
	Run.items = {scope = 2}
	w.place_building(DB.PLAYER, "wall", World.START + Vector2(8.5, 0.5))
	w.place_building(DB.PLAYER, "cottage", World.START + Vector2(-7.5, 5.5))
	w.kill(w.place_building(DB.ENEMY, "great_hall", Vector2(90.5, 40.5)), null)
	await run(0.2)
	w.lift_off()
	Run.stage += 1
	Run.map_seed = 4711
	SaveGame.write()
	var before := {}
	for k in SaveGame.FIELDS:
		before[k] = Run.get(k)
	Run.reset(0)
	ok("Another run doesn't touch the save", not SaveGame.has_this() and SaveGame.read().stage == 2)
	SaveGame.forget()
	ok("not even when it ends", not SaveGame.read().is_empty())
	ok("Go on with the saved run", SaveGame.resume() and SaveGame.FIELDS.all(func(k): return Run.get(k) == before[k]))
	close()
	w = World.new()
	add_child(w)
	ok("on the same land", w.map_seed == 4711 and w.mine("cottage").size() == 1 and w.hero() != null and Run.hero_level() == 3)
	ok("with the wall where it was, or its price back", w.mine("wall").size() == 1 or Run.gold > before.gold)
	SaveGame.forget()
	ok("When it ends its save is gone", SaveGame.read().is_empty())
	var junk := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	junk.store_var({version = SaveGame.VERSION, stage = 3})
	junk.close()
	ok("A broken save is no save", SaveGame.read().is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path))
	SaveGame.path = was


## 32 pieces of wall in a square around C.
func ring_of_walls() -> void:
	await arena()
	for i in range(-4, 5):
		for j in range(-4, 5):
			if maxi(absi(i), absi(j)) == 4:
				w.place_building(DB.PLAYER, "wall", C + Vector2(i, j) * 2.0)


func _champs() -> Array:
	return w.ents.filter(func(e): return not e.is_building and e.champ != "")
