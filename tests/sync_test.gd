extends Node
## Online co-op without a network: maps from seeds, orders from strangers, and a host world and a
## guest world side by side that share nothing but bytes. PASS/FAIL per case, exit code 1 on failure.
## godot --headless --fixed-fps 30 res://tests/sync_test.tscn [-- maps strangers votes damaged fight items boss]
## With a screen, `maps` compares the scenery too.

const DT := 1.0 / 30.0
const EVERY := 4               # steps between updates, 7.5 a second
const C := Vector2(60, 70)

var passed := 0
var failed: Array = []
var errors := ErrorLog.new()

var host: World
var guest: World
var others := {}               # the Run of whoever is not at the table now
var guest_turn := false
var said := [[], []]           # messages, items and endings, as [host, guest]
var sizes: Array = []          # bytes: [entities, update without events, events]
var full_sizes: Array = []
var times := {update = [], apply = []}
var lose := 0.0                # share of updates that never arrive


class ErrorLog extends Logger:
	var list: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			list.append("%s:%d %s: %s %s" % [file, line, function, code, rationale])


func _ready() -> void:
	OS.add_logger(errors)
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(11)
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seed="):
			seed(int(a.trim_prefix("seed=")))
		elif not "=" in a:
			only.append(a)
	for s in ["maps", "strangers", "votes", "choices", "news", "damaged", "fight", "items", "boss", "screen"]:
		if only.is_empty() or s in only:
			print("== ", s)
			var before := errors.list.size()
			await call("_" + s)
			var fresh := errors.list.slice(before)
			ok("%s: no script errors" % s, fresh.is_empty(), "%d errors, first: %s" % [fresh.size(), fresh.slice(0, 3)])
			close()
	print("\n%d passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  FAIL ", f)
	get_tree().quit(1 if failed else 0)


func ok(what: String, good: bool, detail := "") -> void:
	if good:
		passed += 1
	else:
		failed.append(what + ("  (" + detail + ")" if detail else ""))
	print("PASS  " if good else "FAIL  ", what, "  (" + detail + ")" if detail else "")


func close() -> void:
	if guest_turn:
		swap()
	for w in [host, guest]:
		if is_instance_valid(w):
			w.free()
	host = null
	guest = null
	get_tree().paused = false


# ------------------------------------------------------------------------ maps
func describe(w: World) -> Dictionary:
	var solid := PackedByteArray()
	for i in World.SIZE * World.SIZE:
		solid.append(int(w.grid.is_point_solid(Vector2i(i % World.SIZE, i / World.SIZE))))
	var scenery := []
	for m in w.get_children():
		if m is MultiMeshInstance3D and m.multimesh.transform_format == MultiMesh.TRANSFORM_3D and not m.multimesh.use_colors:
			for i in m.multimesh.instance_count:
				scenery.append(m.multimesh.get_instance_transform(i))
	return {
		ents = w.ents.map(func(e): return [e.id, e.type, e.team, e.pos]),
		nodes = w.nodes.map(func(n): return [n.id, n.kind, n.pos, n.amount, n.model.rotation, n.model.scene_file_path]),
		chests = w.chests.map(func(c): return [c.id, c.tier, c.pos, c.cost, c.model.rotation]),
		solid = solid, scenery = scenery}


func _maps() -> void:
	var bad := []
	var looks := {}
	var props := 0
	for stage in range(1, 7):
		for sd in [1, 2, 12345678901]:
			var seen := []
			for turn in 2:
				seed(randi() + turn * 77)          # the global generator is somewhere else every time
				for i in randi() % 50:
					randf()
				Run.reset(1)
				Run.stage = stage
				var w := World.new()
				w.map_seed = sd
				add_child(w)
				seen.append(describe(w))
				w.free()
			for k in seen[0]:
				if seen[0][k] != seen[1][k]:
					bad.append("stage %d seed %d: %s" % [stage, sd, k])
			looks[hash(seen[0].solid)] = true
			props += seen[0].scenery.size()
		await get_tree().process_frame
	ok("Stage + seed give the same map twice", bad.is_empty(), str(bad.slice(0, 4)) if bad else "18 maps, %d pieces of scenery" % props)
	ok("Other seeds give other maps", looks.size() == 18, "%d different" % looks.size())


# ---------------------------------------------------------------- two computers
func names_in_run() -> Array:
	return Run.get_script().get_script_property_list().filter(func(p): return p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE).map(func(p): return p.name)


## Run is one object per program, so the two sides take turns with it.
func swap() -> void:
	guest_turn = not guest_turn
	var mine := {}
	for n in names_in_run():
		mine[n] = Run.get(n)
	for n in others:
		Run.set(n, others[n])
	others = mine
	for w in [host, guest]:
		if is_instance_valid(w) and w.is_node_ready():
			var on: bool = Run.items_changed.is_connected(w.recalc_stats)
			if on != ((w == guest) == guest_turn):
				if on:
					Run.items_changed.disconnect(w.recalc_stats)
				else:
					Run.items_changed.connect(w.recalc_stats)


func listen(w: World, who: int) -> void:
	w.message.connect(func(t, _c): said[who].append(t))
	w.item_found.connect(func(i, e): said[who].append("item %s %s" % [i, e]))
	w.cleared.connect(func(): said[who].append("cleared"))
	w.run_over.connect(func(won): said[who].append("over %s" % won))
	w.stage_done.connect(func(): said[who].append("left"))
	w.boss_spawned.connect(func(_b): said[who].append("boss"))
	w.pause_changed.connect(func(on, p): said[who].append("pause %s %d" % [on, p]))
	w.refused.connect(func(t): said[who].append("refused " + t))


func new_host() -> void:
	if is_instance_valid(host):
		host.free()
	host = World.new()
	add_child(host)
	host.set_physics_process(false)
	host.set_process(false)
	listen(host, 0)


func new_guest(bytes: PackedByteArray) -> void:
	if is_instance_valid(guest):
		guest.free()
	full_sizes.append(bytes.size())
	swap()
	guest = World.guest(bytes)
	if guest:
		add_child(guest)
		guest.set_physics_process(false)
		guest.set_process(false)
		listen(guest, 1)
		# the guest's orders travel as bytes, as player 1
		guest.ordered.connect(func(cmd):
			var b := Snapshot.pack_command(cmd)
			_orders.append(b))
	swap()


var _orders: Array = []


## A host in this stage with three players, and a guest whose own Run holds nonsense.
func table(stage: int, diff := 1) -> void:
	close()
	said = [[], []]
	sizes = []
	full_sizes = []
	_orders = []
	Run.reset(diff)
	Run.stage = stage
	Run.players = {0: "Tim", 1: "Ann", 2: "Bo"}
	Run.hosting = true
	Run.me = 0
	others = {}
	for n in names_in_run():
		var v: Variant = Run.get(n)
		others[n] = v.duplicate(true) if v is Dictionary or v is Array else v
	others.merge({me = 1, hosting = false, gold = 9999, items = {scope = 7}, stage = 3, difficulty = 0, time = 5000.0, kills = 77}, true)
	new_host()
	new_guest(Snapshot.full(host))


## Both sides live for a while. Returns what differed when they were compared.
func play(sec: float, each := Callable(), compare_every := 30) -> Array:
	var bad := []
	for i in int(sec * 30):
		if each.is_valid():
			each.call(i)
		for b in _orders:
			host.command(1, Snapshot.unpack_command(b))
		_orders.clear()
		host._physics_process(DT)
		var arrived := false
		if host.step % EVERY == 0:
			var t0 := Time.get_ticks_usec()
			var ev := host.events.buf.get_size()
			var bytes := Snapshot.update(host)
			times.update.append(Time.get_ticks_usec() - t0)
			sizes.append([host.ents.size(), bytes.size() - ev, ev])
			if randf() >= lose:
				arrived = true
				swap()
				t0 = Time.get_ticks_usec()
				if not Snapshot.apply(guest, bytes):
					bad.append("update refused at %.1f" % host.time)
				times.apply.append(Time.get_ticks_usec() - t0)
				swap()
		if arrived and (host.step / EVERY) % compare_every == 0:
			bad.append_array(differences())
		swap()
		guest._physics_process(DT)
		for e in guest.ents:
			e.update_visual(DT)
		swap()
		if i % 60 == 0:
			await get_tree().process_frame
		if host.phase == World.Phase.OVER:
			break
	return bad


## Right after an update: every way in which the guest's world is not the host's.
func differences() -> Array:
	var out := []
	var say := func(t: String) -> void: out.append("%.1f s: %s" % [host.time, t])
	var g: Dictionary = others
	for k in ["gold", "wood", "kills", "chests", "enemy_chests", "stage", "difficulty", "items", "enemy_items", "research", "beacons"]:
		if Run.get(k) != g[k]:
			say.call("Run.%s is %s, not %s" % [k, g[k], Run.get(k)])
	if absf(Run.time - g.time) > 0.01:
		say.call("run time")
	if host.phase != guest.phase or absf(host.phase_t - guest.phase_t) > 0.01 or absf(host.ai.wave_t - guest.ai.wave_t) > 0.01:
		say.call("phase %d, not %d" % [guest.phase, host.phase])
	if host.ents.size() != guest.ents.size():
		say.call("%d entities, not %d" % [guest.ents.size(), host.ents.size()])
	for e in host.ents:
		var o: Variant = guest.find(e.id)
		if not o is Entity or o.type != e.type or o.team != e.team:
			say.call("%s %d is missing" % [e.type, e.id])
			continue
		if e.summon != o.summon or (not e.is_building and ((e.burn_t > 0) != (o.burn_t > 0) or (e.slow_t > 0) != (o.slow_t > 0) or e.carried_item != o.carried_item)):
			say.call("%s %d: ghost, fire, slow or carried item" % [e.type, e.id])
		var there: Vector2 = o.pos if e.is_building else o._to
		var near: bool = there.distance_to(e.pos) < 0.01
		var fit: bool = absf(o.max_hp - e.max_hp) < 0.01 * e.max_hp / 100.0 + 0.01 and absf(o.hp - e.hp) < 0.0001 * e.max_hp + 0.01
		if not near or not fit or o.seen != e.seen:
			say.call("%s %d: at %s not %s, health %.1f/%.1f not %.1f/%.1f, seen %s" % [e.type, e.id, there, e.pos, o.hp, o.max_hp, e.hp, e.max_hp, o.seen])
		elif e.is_building:
			if absf(o.progress - e.progress) > 0.001 or o.queue != e.queue or absf(o.train_t - e.train_t) > 0.01 or o.cell != e.cell \
					or (o.rally != e.rally and o.rally.distance_to(e.rally) > 0.01):
				say.call("%s %d: progress, queue or rally" % [e.type, e.id])
		else:
			var idle: bool = e.orders.is_empty() == o.orders.is_empty() or e.team == DB.ENEMY
			if not idle or o.cargo != e.cargo or o.inside != e.inside or (e.type != "boss" and o.sieged != e.sieged) or o.moving != e.moving or absf(angle_difference(o.facing, e.facing)) > 0.03 \
					or (e.team == DB.PLAYER and absf(o.ability_cd - e.ability_cd) > 0.1) or (o.carried_credits != e.carried_credits and (e.type == "runner" or e.champ != "")):
				say.call("%s %d: orders, cargo, facing or ability" % [e.type, e.id])
			if e is Boss and absf(e.shell_t - o.shell_t) > 0.11:
				say.call("boss shell")
	var ores := [host, guest].map(func(w): return w.nodes.map(func(n): return [n.id, n.amount, n.kind]))
	ores[1].sort()
	if ores[0] != ores[1]:
		say.call("resource nodes")
	if host.ents.any(func(e): return not e.is_building and guest.find(e.id) is Unit and (guest.find(e.id).champ != e.champ or guest.find(e.id).title() != e.title())):
		say.call("champions")
	var lying := func(x: World) -> Array:
		var l := x.finds.map(func(f): return [f.id, f.kind, f.known, f.met, f.goods])
		l.sort()
		return l
	if lying.call(host) != lying.call(guest):
		say.call("things to find")
	if [host.offers, host.offer_pick, host.learn, host.twist] != [guest.offers, guest.offer_pick, guest.learn, guest.twist] or Run.horns != g.horns:
		say.call("choices")
	if host.chests.map(func(c): return [c.id, c.tier, c.cost, c.known]) != guest.chests.map(func(c): return [c.id, c.tier, c.cost, c.known]):
		say.call("chests")
	var solid := 0
	for i in World.SIZE * World.SIZE:
		var p := Vector2i(i % World.SIZE, i / World.SIZE)
		if host.grid.is_point_solid(p) != guest.grid.is_point_solid(p):
			solid += 1
	if solid > 0:
		say.call("%d blocked cells" % solid)
	var fog := 0
	for i in host._explored.size():
		if host._explored[i] != guest._explored[i]:
			fog += 1
	if fog > 60:                 # the guest works out its own, a moment later
		say.call("%d cells of fog" % fog)
	if host.supply_used() != guest.supply_used() or host.supply_cap() != guest.supply_cap() or host.objectives_left() != guest.objectives_left():
		say.call("supply or objectives")
	return out


func army(team: int, at: Vector2, n: int, types: Array) -> Array:
	var out := []
	for i in n:
		out.append(host.spawn_unit(team, types[i % types.size()], host.nearest_free(at + Vector2(i % 12 * 1.3, i / 12 * 1.3))))
	return out


func report(what: String) -> void:
	var most := 0
	var worst := [0, 0, 0]
	var sum := 0
	for s in sizes:
		most = maxi(most, s[0])
		sum += s[1] + s[2]
		if s[1] + s[2] > worst[1] + worst[2]:
			worst = s
	var state: int = sizes.map(func(s): return s[1]).max()
	var ev: int = sizes.map(func(s): return s[2]).max()
	times.update.sort()
	times.apply.sort()
	print("  %s: %d updates, up to %d entities. State at most %d bytes, events at most %d, largest message %d, mean %d. Full: %s bytes. Median %.2f ms to pack, %.2f to apply" % [
			what, sizes.size(), most, state, ev, worst[1] + worst[2], sum / sizes.size(), full_sizes, times.update[times.update.size() / 2] / 1000.0, times.apply[times.apply.size() / 2] / 1000.0])
	ok("%s: messages stay far below 64 KB" % what, worst[1] + worst[2] < 20000 and full_sizes.max() < 20000)


# -------------------------------------------------------------------- the fight
func _fight() -> void:
	await table(1)
	ok("The guest accepts the stage", guest != null)
	ok("They agree at the start", differences().is_empty(), str(differences().slice(0, 4)))
	var bad: Array = await play(5.0)
	ok("Landing and first mining", bad.is_empty() and guest.phase == World.Phase.PLAY, str(bad.slice(0, 4)))

	# the guest plays: every order starts in the guest's world, with the guest's numbers
	Run.gold = 2000
	Run.wood = 900
	bad = await play(1.0)
	var rigs := guest.mine("villager").map(func(u): return u.id)
	guest_orders([{k = "train", u = [guest.main_core().id], b = "villager", n = 3},
		{k = "rally", u = [guest.main_core().id], x = 40.0, y = 90.0, t = 0},
		{k = "build", u = rigs, b = "cottage", x = guest_spot("cottage").x, y = guest_spot("cottage").y, q = 0},
		{k = "smart", u = rigs.slice(1, 3), x = 50.0, y = 100.0, t = 0, q = 0}])
	bad.append_array(await play(0.5))
	ok("A guest's orders work", host.main_core().queue.size() == 3 and host.main_core().rally == Vector2(40, 90) and host.mine("cottage").size() == 1
			and host.find(rigs[1]).order_kind() == "move", "%s" % [said[1]])
	bad.append_array(await play(30.0))
	ok("Building and training look the same", bad.is_empty() and guest.has_ready("cottage"), str(bad.slice(0, 4)))

	# a chest, bought by the guest
	var ch: Chest = host.chests[0]
	ch.known = true
	Run.gold = 900
	var men := army(DB.PLAYER, ch.pos + Vector2(3, 0), 1, ["crossbow"])
	await play(0.3)
	guest_orders([{k = "smart", u = [men[0].id], x = ch.pos.x, y = ch.pos.y, t = ch.id, q = 0}])
	bad = await play(4.0)
	ok("A chest bought by a guest", ch.opened and Run.items.size() == 1 and others.items == Run.items and bad.is_empty(), "%s %s" % [Run.items, bad.slice(0, 3)])

	# a real battle: about 250 entities
	Run.items = {twin_barrels = 1, arc_coil = 2, cluster = 1, volatile = 1, second_wind = 1, orbital = 1, plating = 2, leech = 1}
	Run.enemy_items = {plating = 2, glands = 1, dressing = 1}
	Run.items_changed.emit()
	army(DB.PLAYER, C - Vector2(20, 5), 100, ["crossbow", "crossbow", "crossbow", "friar", "wagon", "owl"])
	for u in army(DB.ENEMY, C + Vector2(5, -5), 140, ["goblin", "goblin", "potter", "tusker", "vulture"]):
		u.give({k = "amove", p = C - Vector2(14, 0)})
	bad = await play(45.0, stir)
	ok("45 s of battle, compared once every 4 s", bad.is_empty(), "%d differences %s" % [bad.size(), bad.slice(0, 5)])
	report("Battle")

	# joining in the middle, and a line that loses updates
	new_guest(Snapshot.full(host))
	print("  Full snapshot with %d entities: %d bytes" % [host.ents.size(), full_sizes[-1]])
	ok("Joining in the middle of a fight", guest != null and differences().is_empty(), str(differences().slice(0, 4)) if guest else "")
	lose = 0.3
	bad = await play(15.0, stir)
	lose = 0.0
	ok("Losing 3 updates in 10 leaves no damage", bad.is_empty(), "%d differences %s" % [bad.size(), bad.slice(0, 4)])
	await play(0.3)

	# at rest, both show things in the same places
	var far := 0.0
	swap()
	for i in 30:
		guest._physics_process(DT)
	swap()
	await finish_glide()
	for e in host.ents:
		far = maxf(far, e.pos.distance_to(guest.find(e.id).pos))
	ok("After the glide everything stands where it should", far < 0.01, "furthest off: %.3f" % far)

	# the end of the hive, a vote, and the next stage
	var news: Array = said[1]
	print("  Before the end: phase %d" % host.phase)
	said = [[], []]
	host.events.open()
	for e in host.ents.duplicate():
		if Entity.ok(e) and e.team == DB.ENEMY and e.type in ["great_hall", "war_tent"]:
			host.kill(e, null)
	host.events.close()
	bad = await play(1.0)
	ok("Clearing the stage reaches the guest", guest.phase == World.Phase.CLEARED and "cleared" in news + said[1] and bad.is_empty(), str(bad.slice(0, 3)))
	var base := host.mine().size()
	guest_orders([{k = "lift"}])
	await play(0.5)
	ok("One guest alone can't lift off", host.phase == World.Phase.CLEARED and guest.lift_votes == {1: true}, str(said[1].slice(-1)))
	host.command(2, {k = "lift"})
	bad = await play(7.0)
	ok("Two of three can, and the guest sees it leave", host.phase == World.Phase.OVER and "left" in said[0] and bad.is_empty(), str(bad.slice(0, 3)))
	var late := Snapshot.update(host)
	swap()
	Snapshot.apply(guest, late)
	swap()
	ok("The guest hears that the base has left", "left" in said[1])
	ok("Both read the same news", said[0].filter(func(t): return not t in ["boss"]) == said[1], "\n    host %s\n    guest %s" % [said[0], said[1]] if said[0] != said[1] else "%d lines" % said[1].size())
	Run.stage += 1
	new_host()
	new_guest(Snapshot.full(host))
	ok("The next stage", guest != null and guest.stage_no == 2 and differences().is_empty(), str(differences().slice(0, 4)))
	swap()
	ok("An update from the old stage is ignored", not Snapshot.apply(guest, late))
	swap()
	bad = await play(12.0)
	ok("Landing on it", bad.is_empty() and guest.phase == World.Phase.PLAY and guest.mine().size() >= base * 0.8, "%d of %d arrived, %s" % [guest.mine().size(), base, bad.slice(0, 4)])

	# losing
	said = [[], []]
	host.events.open()
	Run.items.erase("second_wind")       # nobody walks home from this
	for b in host.mine("villager") + host.mine("keep"):
		host.kill(b, null)
	host.events.close()
	var end := Snapshot.update(host)
	swap()
	Snapshot.apply(guest, end)
	swap()
	ok("Losing reaches the guest", "over false" in said[1] and guest.phase == World.Phase.OVER, str(said[1]))


# ------------------------------------------- all items, the newer buildings, research
func _items() -> void:
	ok("The item list travels whole", Snapshot.item_ids() == DB.ITEMS.keys(), "%d ids" % Snapshot.item_ids().size())
	await table(2)
	await play(4.0)
	var keep := host.main_core().pos
	var shop := host.place_building(DB.PLAYER, "smithy", host.find_spot("smithy", keep + Vector2(8, -6)))
	for t in ["barracks", "roost", "beacon", "catapult", "catapult", "watchtower", "watchtower"]:
		host.place_building(DB.PLAYER, t, host.find_spot(t, keep + Vector2(6, 6)))
	Run.gold = 3000
	Run.wood = 3000
	var bad: Array = await play(1.0)
	ok("New buildings arrive", bad.is_empty() and others.beacons == 1 and guest.mine("catapult").size() == 2, str(bad.slice(0, 4)))
	guest_orders([{k = "train", u = [shop.id], b = "crossbow_arms_1", n = 1}])
	bad = await play(1.0)
	ok("A guest orders research", shop.queue == ["crossbow_arms_1"] and guest.find(shop.id).queue == ["crossbow_arms_1"] and bad.is_empty(), "%s %s" % [shop.queue, bad.slice(0, 3)])
	guest_orders([{k = "train", u = [shop.id], b = "crossbow_arms_3", n = 1}])
	await play(0.5)
	ok("But not a level whose turn it isn't", shop.queue.size() == 1 and said[1].any(func(t): return t.begins_with("refused Already")), str(said[1].slice(-2)))
	bad = await play(DB.RESEARCH.crossbow_arms_1.time)
	ok("Finished research counts for both", Run.research.has("crossbow_arms_1") and others.research == Run.research
			and is_equal_approx(guest.stats[0].crossbow.dmg, host.stats[0].crossbow.dmg) and guest.stats[0].crossbow.dmg > DB.UNITS.crossbow.dmg and bad.is_empty(), str(bad.slice(0, 3)))

	# effects that guests have to draw by themselves
	host.events.open()
	var foe := host.spawn_unit(DB.ENEMY, "tusker", C)
	host.homing("missile", Vector3(C.x - 9, 1, C.y), DB.PLAYER, foe, 1.0)
	host.homing("dagger", Vector3(C.x - 9, 1, C.y), DB.PLAYER, foe, 1.0, null, 1.0)
	host._plant_flag(DB.ENEMY, C)
	host._bubble(shop, 5.0)
	host.events.close()
	guest.projectiles.clear()
	var tags := {}
	await play(0.4, func(_i): for p in guest.projectiles: tags[p.tag] = p.team)
	ok("Guests see missiles and daggers", tags.get("missile") == 0 and tags.get("dagger") == 0, str(tags))
	ok("Guests see Victory Banners", guest._flags.size() == 1 and guest._flags[0].team == DB.ENEMY and guest._flags[0].p.distance_to(C) < 0.02)
	ok("Guests hear of Bolted Doors", said[1].any(func(t): return "Bolted Doors" in t))

	# everything at once, on both sides
	for id in DB.ITEMS:
		Run.items[id] = 1
		Run.enemy_items[id] = 1
	Run.items_changed.emit()
	army(DB.PLAYER, C - Vector2(20, 5), 70, ["crossbow", "crossbow", "crossbow", "friar", "wagon", "owl"])
	for u in army(DB.ENEMY, C + Vector2(5, -5), 90, ["goblin", "goblin", "potter", "tusker", "vulture"]):
		u.give({k = "amove", p = C - Vector2(14, 0)})
	sizes = []
	var ghosts := [0, 0]
	bad = await play(40.0, func(i):
		stir(i)
		for w in 2:
			ghosts[w] = maxi(ghosts[w], [host, guest][w].ents.filter(func(e): return e.summon).size()), 15)
	ok("40 s of battle with every item on both sides", bad.is_empty(), "%d differences %s" % [bad.size(), bad.slice(0, 5)])
	ok("Ghosts and Flat-Packed Towers show on both", ghosts[0] > 0 and ghosts[1] > 0, str(ghosts))
	ok("Veteran ranks travel", host.stats_vets[0].size() > 0 and others.veterans == host.stats_vets, str(others.veterans))
	report("All items")
	new_guest(Snapshot.full(host))
	ok("Joining in the middle of that", guest != null and differences().is_empty(), str(differences().slice(0, 4)))


func finish_glide() -> void:
	var bytes := Snapshot.update(host)
	swap()
	Snapshot.apply(guest, bytes)
	for i in 30:
		guest._physics_process(DT)
	swap()


func guest_orders(list: Array) -> void:
	swap()
	for c in list:
		guest.command(Run.me, c)
	swap()


func guest_spot(type: String) -> Vector2:
	return guest.find_spot(type, World.START + Vector2(8, 2))


## Both sides give all kinds of orders all the time.
func stir(i: int) -> void:
	if i % 20 != 0:
		return
	var keep := host.main_core()
	keep.hp = keep.max_hp
	Run.gold += 200
	Run.wood += 80
	var mine := guest.mine().filter(func(e): return not e.is_building and not e.is_worker())
	mine.shuffle()
	var some := mine.slice(0, 25).map(func(e): return e.id)
	var foes := guest.ents.filter(func(e): return e.team == DB.ENEMY and e.seen)
	var at := C + Vector2(randf_range(-15, 5), randf_range(-8, 8))
	var t: int = foes.pick_random().id if foes else 0
	guest_orders([
		[{k = "attack", u = some, x = at.x, y = at.y, t = 0, q = randi() % 2}],
		[{k = "smart", u = some, x = at.x, y = at.y, t = t, q = 0}],
		[{k = "ability", u = some, a = ["overdrive", "pulse", "siege", "barrage"].pick_random()}],
		[{k = "hold", u = some}],
		[{k = "stop", u = some}],
		[{k = "train", u = guest.mine().filter(func(e): return e.is_building).map(func(e): return e.id), b = ["villager", "crossbow", "wagon"].pick_random(), n = 2}],
		[{k = "build", u = guest.mine("villager").map(func(e): return e.id), b = "cottage", x = at.x, y = World.START.y + randf_range(-9, 9), q = 1}],
	].pick_random())
	if randf() < 0.3:
		for u in host.ai.army():
			if u.orders.is_empty():
				u.give({k = "amove", p = C - Vector2(14, 0)})


# --------------------------------------------------------------------- the boss
func _boss() -> void:
	await table(6)
	await play(4.0)
	said = [[], []]
	Run.time = 1500.0
	Run.add_item("scope")
	army(DB.PLAYER, Vector2(76, 50), 90, ["crossbow", "crossbow", "wagon", "friar", "owl"])
	host.events.open()
	host.ai.wake_boss()
	host.events.close()
	host.boss.max_hp *= 1.0
	var bad: Array = await play(30.0, func(i): if i % 60 == 0: _charge_boss())
	ok("The boss arrives", Entity.ok(guest.boss) and "boss" in said[1] and guest.boss.id == host.boss.id)
	host.boss.hp = host.boss.max_hp * 0.6
	bad.append_array(await play(6.0, func(i): if i % 60 == 0: _charge_boss()))
	ok("Its shell closes for the guest too", host.boss.shell_t > 0 and guest.boss.shell_t > 0 and guest.ents.any(func(e): return e.type == "drum"))
	bad.append_array(await play(25.0, func(i): if i % 60 == 0: _charge_boss()))
	ok("A minute with the boss", bad.is_empty(), "%d differences %s" % [bad.size(), bad.slice(0, 4)])
	report("Boss")
	host.events.open()
	host.kill(host.boss, null)
	host.events.close()
	var end := Snapshot.update(host)
	swap()
	Snapshot.apply(guest, end)
	swap()
	ok("Winning reaches the guest", "over true" in said[1], str(said[1].slice(-3)))


func _charge_boss() -> void:
	host.main_core().hp = host.main_core().max_hp
	for u in host.mine():
		if not u.is_building and not u.is_worker():
			u.hp = u.max_hp
			u.give({k = "amove", p = host.boss.pos})


# --------------------------------------------------------------------- strangers
func junk() -> Variant:
	return [null, true, -1, 0, 1, 3, 999999999, 1 << 62, NAN, INF, -INF, 1.5, 2.0, "", "keep", "great_hall", "villager", "gold", "smart", [], [1, 2], [[1], {}, null, "x", NAN], {}, {k = 1},
		Vector2(3, 3), host.main_core().id, [host.main_core().id], host.mine().map(func(e): return e.id), host.ents.map(func(e): return e.id), host, range(5000)].pick_random()


func _strangers() -> void:
	await table(1)
	await play(4.0)
	Run.gold = 1000
	Run.wood = 500
	# nothing but rubbish
	var before := [Run.gold, Run.wood, host.ents.size(), host.phase]
	var rich := 0
	for i in 20000:
		var cmd := {k = ["smart", "attack", "stop", "hold", "ability", "build", "rally", "train", "untrain", "cancel", "sell", "lift", "fly", "learn", "horn", "trade", "nonsense", junk()].pick_random()}
		for key in ["u", "x", "y", "t", "q", "b", "a", "n", "r", "on", "i", "p"]:
			if randf() < 0.6 and cmd.size() < 8:
				cmd[key] = junk()
		host.command([1, 2, 0, 7, -1].pick_random(), cmd if randf() < 0.95 else junk())
		if Run.gold < 0 or Run.wood < 0:
			rich += 1
		if i % 500 == 0:
			host._physics_process(DT)
			for e in host.ents:
				if not e.pos.is_finite():
					rich += 1
	ok("20000 nonsense orders do no harm", rich == 0 and host.phase == World.Phase.PLAY, str([before, Run.gold, host.ents.size()]))
	Snapshot.unpack_command(PackedByteArray([1, 2, 3]))
	ok("Damaged order bytes are refused", not host.command(1, Snapshot.unpack_command(PackedByteArray([1, 2, 3]))))

	await table(1)
	await play(4.0)
	var keep := host.main_core()
	var rig: Unit = host.mine("villager")[0]
	var foe: Entity = host.ents.filter(func(e): return e.team == DB.ENEMY and not e.is_building)[0]
	var great_hall: Entity = host.ents.filter(func(e): return e.type == "great_hall")[0]
	var spot := host.find_spot("barracks", World.START + Vector2(9, -5))
	var no := func(what: String, cmd: Variant, player := 1) -> void:
		var was := [Run.gold, Run.wood, host.ents.size(), rig.orders.duplicate(), foe.orders.duplicate(), keep.queue.duplicate(), keep.rally]
		var got := host.command(player, cmd)
		ok("Refused: " + what, not got and was == [Run.gold, Run.wood, host.ents.size(), rig.orders, foe.orders, keep.queue, keep.rally])
	Run.gold = 1000
	Run.wood = 500
	no.call("a player who isn't here", {k = "train", u = [keep.id], b = "villager", n = 1}, 5)
	no.call("orders to the hive's units", {k = "smart", u = [foe.id], x = 50, y = 50, t = 0, q = 0})
	no.call("a target nobody has seen", {k = "smart", u = [rig.id], x = 50, y = 50, t = great_hall.id, q = 0})
	no.call("a target that doesn't exist", {k = "smart", u = [rig.id], x = 50, y = 50, t = 60000, q = 0})
	no.call("a place that is no number", {k = "smart", u = [rig.id], x = NAN, y = 50, t = 0, q = 0})
	no.call("a place far away", {k = "smart", u = [rig.id], x = 1e30, y = 50, t = 0, q = 0})
	no.call("training a Crossbowman in a Keep", {k = "train", u = [keep.id], b = "crossbow", n = 1})
	no.call("training minus one Villager", {k = "train", u = [keep.id], b = "villager", n = -1})
	no.call("building a Great hall", {k = "build", u = [rig.id], b = "great_hall", x = spot.x, y = spot.y, q = 0})
	no.call("a Siege yard without a Barracks", {k = "build", u = [rig.id], b = "siege_yard", x = spot.x, y = spot.y, q = 0})
	no.call("building on the Keep", {k = "build", u = [rig.id], b = "barracks", x = keep.pos.x, y = keep.pos.y, q = 0})
	no.call("a building as builder", {k = "build", u = [keep.id], b = "barracks", x = spot.x, y = spot.y, q = 0})
	no.call("selling, which nobody does any more", {k = "sell", r = "gold", n = 50})
	no.call("an ability the unit lacks", {k = "ability", u = [rig.id], a = "siege"})
	no.call("cancelling a finished building", {k = "cancel", u = [keep.id]})
	no.call("lifting off too early", {k = "lift"}, 0)
	Run.gold = 10
	no.call("building without gold", {k = "build", u = [rig.id], b = "barracks", x = spot.x, y = spot.y, q = 0})
	no.call("training without gold", {k = "train", u = [keep.id], b = "villager", n = 1})
	ok("The reason is given", host.why == "Not enough gold", host.why)
	Run.gold = 1000
	ok("The same with gold, sent as JSON", host.command(1, JSON.parse_string(JSON.stringify({k = "build", u = [rig.id], b = "barracks", x = spot.x, y = spot.y, q = 0})))
			and host.mine("barracks").size() == 1 and rig.order_kind() == "build")
	for i in 100:
		host.command(1, {k = "smart", u = [rig.id], x = 50, y = 90, t = 0, q = 1})
	ok("A unit remembers only so many orders", rig.orders.size() <= Commands.MAX_QUEUE, str(rig.orders.size()))
	var half: Building = host.mine("barracks")[0]
	ok("Cancelling a foundation", host.command(2, {k = "cancel", u = [half.id]}) and not Entity.ok(half) and host.find(half.id if is_instance_valid(half) else 0) == null)
	ok("Anyone trains, anyone takes it back", host.command(1, {k = "train", u = [keep.id], b = "villager", n = 2}) and keep.queue.size() == 2 and host.command(2, {k = "untrain", u = [keep.id]}) and keep.queue.size() == 1)
	# a refusal finds its way back to the player who asked, and only to him
	said = [[], []]
	guest_orders([{k = "train", u = [keep.id], b = "villager", n = 1}])
	Run.gold = 0
	await play(0.5)
	ok("The guest is told why", "refused Not enough gold" in said[1], str(said[1]))
	said = [[], []]
	host.command(2, {k = "train", u = [keep.id], b = "villager", n = 1})
	await play(0.5)
	ok("But not about other people's orders", not said[1].any(func(t): return t.begins_with("refused")), str(said[1]))


# ------------------------------------------------------------- votes and pausing
func _choices() -> void:
	await table(2)
	var bad: Array = await play(4.0)
	ok("The choice of a horn arrives", bad.is_empty() and guest.learn == Choices.FIRST_HORNS, str(bad.slice(0, 4)))
	guest_orders([{k = "learn", p = "arms"}])
	bad = await play(0.6)
	ok("One guest alone doesn't choose it", Run.horns.is_empty() and bad.is_empty(), str(bad.slice(0, 4)))
	host.command(2, {k = "learn", p = "rocks"})
	ok("Two who disagree don't either", Run.horns.is_empty())
	host.command(2, {k = "learn", p = "arms"})
	ok("Two of three do", Run.horns == ["arms"])
	host.command(0, {k = "horn", i = 0, x = World.START.x + 6, y = World.START.y - 6})
	var f := host.add_find("merchant", host.nearest_free(World.START + Vector2(8, -8)))
	f.goods = ["scope", "leech", "dice"]
	f.met = true
	host.add_find("cage", host.nearest_free(World.START + Vector2(-2, -12)))
	for t in Choices.TRAITS:
		host.spawn_unit(DB.ENEMY, "raider", host.nearest_free(World.START + Vector2(14, -14))).crown(t, 3)
	bad = await play(3.0)
	ok("Champions, finds and the horn look the same everywhere", bad.is_empty() and guest.finds.size() == host.finds.size(), str(bad.slice(0, 4)))
	Run.gold = 4000
	guest_orders([{k = "trade", t = f.id, i = 2}])
	bad = await play(0.6)
	ok("A guest can buy from the merchant", Run.items.get("dice", 0) == 1 and bad.is_empty(), str(bad.slice(0, 4)))
	Run.horns = ["rocks"]
	host.command(1, {k = "horn", i = 0, x = World.START.x + 12, y = World.START.y - 12})
	bad = await play(5.0)
	ok("Rocks fall for everyone", bad.is_empty(), str(bad.slice(0, 4)))
	for e in host.ents.duplicate():
		if e.team == DB.ENEMY and e.type in ["great_hall", "war_tent"]:
			host.kill(e, null)
	bad = await play(0.6)
	ok("Everyone sees the two flights", bad.is_empty() and guest.offers.size() == 2, str(bad.slice(0, 4)))
	ok("and the three things to take", guest.gifts == host.gifts and guest.gifts.size() == 3, str(guest.gifts))
	var thing: String = host.gifts[2]
	host.command(1, {k = "gift", p = thing})
	host.command(2, {k = "gift", p = thing})
	bad = await play(0.6)
	ok("Two guests take one of them", Run.items.has(thing) and guest.gifts.is_empty() and bad.is_empty(), str(bad.slice(0, 4)))
	host.command(1, {k = "fly", i = 1})
	host.command(2, {k = "fly", i = 1})
	bad = await play(0.6)
	ok("Two guests can choose one", host.offer_pick == 1 and guest.offer_pick == 1 and bad.is_empty())


## Hero, walls and pings as a guest sees them.
func _news() -> void:
	await table(2)
	Run.hero = "marshal"
	Run.hero_xp = Choices.HERO_XP[1] + 1.0
	host.spawn_unit(DB.PLAYER, "marshal", host.nearest_free(World.START + Vector2(5, 4)))
	host.spawn_unit(DB.PLAYER, "wizard", host.nearest_free(World.START + Vector2(7, 4)))
	host.spawn_unit(DB.ENEMY, "shaman", host.nearest_free(World.START + Vector2(12, 4)))
	Run.gold = 3000
	Run.wood = 3000
	var bad: Array = await play(5.0)
	ok("A hero, a Wizard and a shaman fight the same everywhere", bad.is_empty() and guest.hero() != null and guest.hero().title().contains("level 3"), str(bad.slice(0, 4)))
	host._first_walls()
	bad = await play(0.6)
	ok("Walls and gates stand everywhere", bad.is_empty() and guest.walls == host.walls and guest.walls > 5, "%d %d %s" % [host.walls, guest.walls, bad.slice(0, 4)])
	var g: Building = host.mine("gate")[0]
	ok("Gates are open for a guest's side too", guest.solid(g.pos) and not guest.solid(g.pos, DB.PLAYER))
	guest_orders([{k = "gate", u = [host.mine("wall")[0].id]}, {k = "tear", u = [host.mine("wall")[1].id]}])
	bad = await play(0.6)
	ok("A guest makes a gate and tears a piece down", bad.is_empty() and guest.walls == host.walls and guest.mine("gate").size() == host.mine("gate").size(), str(bad.slice(0, 4)))
	host.kill(host.hero(), null)
	bad = await play(1.0)
	ok("A fallen hero is missed by everyone", bad.is_empty() and guest.hero() == null and guest.hero_t > 30.0, "%.1f" % guest.hero_t)
	said = [[], []]
	guest_orders([{k = "ping", x = 40, y = 50, i = 1}])
	await play(0.6)
	ok("A ping reaches everyone", guest.pings.size() == 1 and guest.pings[0].p.distance_to(Vector2(40, 50)) < 0.1 and said[1].any(func(t): return "Help!" in t), str(said[1]))


func _votes() -> void:
	await table(1)
	await play(4.0)
	said = [[], []]
	ok("A guest can pause", host.command(1, {k = "pause", on = 1}) and get_tree().paused and host.paused_by == 1)
	var bytes := Snapshot.update(host)
	get_tree().paused = false            # one program, two games: this one is the guest's
	swap()
	Snapshot.apply(guest, bytes)
	swap()
	ok("Everyone hears who it was", get_tree().paused and guest.paused_by == 1 and "pause true 1" in said[1] and "Ann paused the game" in said[1], str(said[1]))
	ok("Pausing twice changes nothing", not host.command(2, {k = "pause", on = 1}) and host.paused_by == 1)
	ok("Someone else can go on", host.command(2, {k = "pause", on = 0}) and not get_tree().paused)
	bytes = Snapshot.update(host)
	get_tree().paused = true
	swap()
	Snapshot.apply(guest, bytes)
	swap()
	ok("The guest goes on too", not get_tree().paused and guest.paused_by == -1)
	for n in [1, 2, 3]:
		host.phase = World.Phase.CLEARED
		host.phase_t = 60.0
		host.lift_votes = {}
		Run.players = {0: "a", 1: "b", 2: "c"} if n == 3 else ({0: "a", 1: "b"} if n == 2 else {0: "a"})
		if n > 1:
			host.command(1, {k = "lift"})
			host.command(1, {k = "lift"})
			ok("%d players: one guest, pressing twice, is not enough" % n, host.phase == World.Phase.CLEARED)
		host.command(0, {k = "lift"})
		ok("%d players: the host is" % n, host.phase == World.Phase.LIFTOFF)


# --------------------------------------------------------------------- bad bytes
func _damaged() -> void:
	await table(2)
	await play(4.0)
	var bytes := Snapshot.update(host)
	var full := Snapshot.full(host)
	ok("A full snapshot from another version is refused", World.guest(PackedByteArray([0x46, 99]) + full.slice(2)) == null)
	ok("Nonsense is refused", World.guest(PackedByteArray([1, 2, 3])) == null and World.guest(PackedByteArray()) == null)
	swap()
	ok("An empty update is refused", not Snapshot.apply(guest, PackedByteArray()))
	ok("The good one still fits", Snapshot.apply(guest, bytes))
	swap()
	ok("And they still agree", differences().is_empty(), str(differences().slice(0, 3)))
	host._physics_process(DT)
	var newer := Snapshot.update(host)
	swap()
	Snapshot.apply(guest, newer)
	ok("An update that comes late is ignored", not Snapshot.apply(guest, bytes))
	swap()
	ok("A guest's world can't be used as a host's", not Snapshot.apply(host, bytes))
	# a guest whose map came out differently, as if its PC rounded differently
	var now := Snapshot.full(host)
	swap()
	var n: ResourceNode = guest.nodes[3]
	n.pos += Vector2(1, 0)
	guest.drop(guest.ents[2], false)
	guest._next_id = 5000
	guest.spawn_unit(DB.ENEMY, "tusker", Vector2(60, 60))
	guest.remove_node3(guest.nodes[5])
	guest.block_disc(Vector2(64, 64), 3)
	guest.host_time = -1.0
	Snapshot.finish(guest, now)
	swap()
	ok("A guest whose map came out differently is put right", differences().is_empty(), str(differences().slice(0, 3)))


# ------------------------------------------------- the real interface for a guest
## A recorded battle, played back into the real main scene. With a screen and `out=folder` it saves a picture.
func _screen() -> void:
	await table(3)
	await play(4.0)
	Run.gold = 700
	Run.add_item("scope")
	army(DB.PLAYER, World.START + Vector2(8, -12), 40, ["crossbow", "crossbow", "wagon", "friar", "owl"])
	for u in army(DB.ENEMY, World.START + Vector2(16, -24), 40, ["goblin", "potter", "tusker", "vulture"]):
		u.give({k = "amove", p = World.START + Vector2(10, -10)})
	host._update_vision(1.0)
	var full := Snapshot.full(host)
	var tape := []
	for i in 300:
		host._physics_process(DT)
		if i % EVERY == 0:
			tape.append(Snapshot.update(host))
	host.command(2, {k = "pause", on = 1})
	tape.append(Snapshot.update(host))
	var paused := Snapshot.full(host)
	close()
	Run.reset(0)
	Run.me = 1
	Run.hosting = false
	Hud.settings_path = "user://sync_test.cfg"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	ok("Bytes from elsewhere don't start a stage", not await main.join_stage(PackedByteArray([1, 2])))
	ok("The game opens on the host's stage", await main.join_stage(full) and main.world.puppet and Run.stage == 3 and Run.gold == 700, "stage %d, gold %d" % [Run.stage, Run.gold])
	var w: World = main.world
	var c: Controls = main.controls
	var sent := []
	w.ordered.connect(func(cmd): sent.append(cmd))
	c.focus = World.START + Vector2(10, -14)
	c.select(c.army())
	for i in tape.size() - 1:
		ok("Update %d" % i, false) if not Snapshot.apply(w, tape[i]) else null
		for k in EVERY:
			await get_tree().physics_frame
		if i == 25:
			await get_tree().process_frame
			for a in OS.get_cmdline_user_args():
				if a.begins_with("out="):
					await RenderingServer.frame_post_draw
					get_viewport().get_texture().get_image().save_png(a.trim_prefix("out=") + "/guest.png")
	for i in 40:                   # the numbers on the sign run towards the truth
		await get_tree().process_frame
	ok("The interface shows the host's numbers", main.hud._res.gold.text == str(Run.gold) and Run.gold >= 700 and main.hud._items_row.get_child_count() == 1)
	var where := w.main_core().pos + Vector2(9, 0)
	c.select(c.army())
	c.smart_order(where, null)
	c.select([w.main_core()])
	main.hud.run_action(KEY_Q)
	ok("Clicks become orders for the host", sent.map(func(x): return x.k) == ["smart", "train"] and not sent[0].u.is_empty(), str(sent.map(func(x): return x.k)))
	ok("A guest's world keeps the numbers apart from the clicks", Run.gold >= 700 and w.main_core().queue.is_empty())
	Snapshot.apply(w, tape[-1])
	await get_tree().process_frame
	ok("The host's pause shows here, with the name", get_tree().paused and main.hud._pause.visible and main.hud._pause_title.text.contains("paused the game"), main.hud._pause_title.text)
	ok("Joining a paused game", await main.join_stage(paused) and get_tree().paused and main.hud._pause.visible and main.fade.modulate.a < 0.1)
	get_tree().paused = false
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
