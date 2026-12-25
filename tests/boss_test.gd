extends Node
## Headless final-boss simulation with a scripted player. Prints one block per fight.
## godot --headless --fixed-fps 30 res://tests/boss_test.tscn -- [scenario[,scenario...]] [runs] [difficulty 0-2] [first seed]
## Pictures of the shell and the sweep (needs a display, see tests/shot.gd): boss_test.tscn -- shot <out_dir>
## The scripted player notices only part of the telegraphs, `dodge`, and reacts after half a second.

const STEP := 1.0 / 30.0
const LIMIT := 900.0
const FULL := {villager = 20, crossbow = 35, friar = 6, wagon = 8, owl = 5}

# items/hive: item counts. gold/wood: starting stock. fight = false leaves the army standing where it landed.
const SCENARIOS := {
	good = {units = FULL, sentries = 6, makers = 4, items = 35, hive = 15, minutes = 35, gold = 1200, wood = 500, dodge = 0.7},
	fair = {units = {villager = 16, crossbow = 26, friar = 4, wagon = 5, owl = 3}, sentries = 5, makers = 3, items = 25, hive = 15, minutes = 35, gold = 800, wood = 300, dodge = 0.6},
	weak = {units = {villager = 12, crossbow = 16, friar = 2, wagon = 2, owl = 1}, sentries = 3, makers = 2, items = 14, hive = 18, minutes = 35, gold = 400, wood = 100, dodge = 0.5},
	strong = {units = {villager = 24, crossbow = 50, friar = 9, wagon = 12, owl = 9}, sentries = 8, makers = 6, items = 55, hive = 12, minutes = 40, gold = 2500, wood = 1200, dodge = 0.8},
	sentries = {units = {villager = 20}, sentries = 24, makers = 2, items = 35, hive = 15, minutes = 35, gold = 0, wood = 0, dodge = 0.0, fight = false},
	still = {units = FULL, sentries = 6, makers = 4, items = 35, hive = 15, minutes = 35, gold = 1200, wood = 500, dodge = 0.0, fight = false},
}

var w: World
var sc: Dictionary
var rally: Vector2
var known := {}       # instance id -> type, player's entities alive at the last look
var lost := {}
var other_dmg := 0.0
var problems := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "shot":
		await pictures(args[1])
		get_tree().quit()
		return
	var names: Array = Array(args[0].split(",")) if args.size() > 0 and args[0] != "all" else SCENARIOS.keys()
	var runs := int(args[1]) if args.size() > 1 else 3
	var diff := int(args[2]) if args.size() > 2 else 1
	var first := int(args[3]) if args.size() > 3 else 1
	var table := []
	for n in names:
		var wins := 0
		var times := []
		for i in runs:
			var r: Dictionary = await fight(n, first + i, diff)
			wins += int(r.won)
			times.append(roundi(r.time))
		table.append("%-9s %d/%d won, seconds of fighting %s" % [n, wins, runs, times])
	print("\n=== summary, difficulty %s ===" % DB.DIFFICULTY[diff].name)
	for l in table:
		print(l)
	get_tree().quit()


func setup(diff: int) -> void:
	Run.reset(diff)
	Run.stage = 6
	Run.time = sc.minutes * 60.0
	Run.gold = sc.gold
	Run.wood = sc.wood
	for i in sc.items:
		Run.add_item(Run.roll_item(DB.CHESTS[["small", "small", "large"][i % 3] if i % 17 != 16 else "legend"].odds))
	for i in sc.hive:
		Run.add_item(Run.roll_item(DB.CHESTS["small" if i % 3 else "large"].odds), true)
	var front := Vector2(1, -1).normalized()
	var list := [{type = "keep", off = Vector2.ZERO}]
	for i in sc.makers:
		list.append({type = ["siege_yard", "roost"][i / 4 % 2] if i % 4 == 3 else "barracks", off = Vector2.from_angle(-1.6 + i * 0.7) * 10.0})
	for i in 14:
		list.append({type = "cottage", off = Vector2(-9 + (i % 7) * 3, 9 + (i / 7) * 3)})
	for i in sc.sentries:
		list.append({type = "watchtower", off = front * 15.0 + front.orthogonal() * (i - sc.sentries * 0.5) * (2.6 if sc.sentries < 12 else 1.8)})
	for b in list:
		b.hp = 1.0
		b.progress = 1.0
	Run.saved_buildings = list
	for t in sc.units:
		for i in sc.units[t]:
			Run.saved_units.append({type = t, hp = 1.0})
	rally = World.START + front * 20.0


func fight(name_: String, seed_: int, diff: int) -> Dictionary:
	seed(seed_)
	sc = SCENARIOS[name_]
	setup(diff)
	known = {}
	lost = {}
	other_dmg = 0.0
	problems = {}
	w = World.new()
	add_child(w)
	w.set_physics_process(false)
	w.set_process(false)
	var over := [false, false]
	w.run_over.connect(func(won): over[0] = true; over[1] = won)
	var fight_from := -1.0
	var phases := []
	var stage_no := 0
	var next := 0.0
	var idle_pos := Vector2.ZERO
	var idle_t := 0.0
	var reach := INF
	var top_hp := 0.0
	var brood := {}
	var end_boss := 0.0
	var dealt := {}
	while not over[0] and w.time < LIMIT:
		for i in 6:
			w._physics_process(STEP)
			if over[0]:
				break
		if int(w.time * 5) % 5 == 0:
			await get_tree().process_frame   # lets freed nodes go
		if over[0]:
			break
		if w.time >= next:
			next = w.time + 0.4
			_count()
			if w.phase == World.Phase.PLAY:
				_play()
		var b = w.boss
		if not Entity.ok(b):
			continue
		top_hp = b.max_hp
		end_boss = b.hp / b.max_hp
		dealt = b.dealt if "dealt" in b else {}
		if fight_from < 0 and b.hp < b.max_hp * 0.997:
			fight_from = w.time
		if b.stage_no != stage_no:
			stage_no = b.stage_no
			phases.append("%d at %ds" % [stage_no, roundi(w.time)])
		if b.pos.x < 2 or b.pos.y < 2 or b.pos.x > 126 or b.pos.y > 126:
			problems["boss left the map"] = b.pos
		if w.main_core():
			reach = minf(reach, b.dist_to(w.main_core()))
		if b.pos.distance_to(idle_pos) > 1.0:
			idle_pos = b.pos
			idle_t = w.time
		elif w.time - idle_t > 45.0 and reach > 3.0:
			problems["boss stood still for 45 s"] = b.pos
		for e in w.ents:
			if e.team == DB.ENEMY and e != b and not e.is_building:
				var k: int = e.get_instance_id()
				if not brood.has(k) or brood[k].p.distance_to(e.pos) > 0.6 or e.target != null:
					brood[k] = {p = e.pos, t = w.time}
				elif w.time - brood[k].t > 30.0:
					problems["%s stuck" % e.type] = e.pos
	_count()
	var secs := w.time - fight_from if fight_from >= 0 else 0.0
	print("\n%s seed %d: %s after %d s of fighting (boss %d hp, %d%% left, closest to keep %.0f)" % [name_, seed_,
		"WON" if over[1] else ("LOST" if over[0] else "TIMEOUT"), roundi(secs), top_hp, roundi((0.0 if over[1] else end_boss) * 100), reach])
	print("  phases: ", ", ".join(phases))
	var parts := []
	for k in dealt:
		parts.append("%s %d" % [k, roundi(dealt[k])])
	print("  boss damage: ", ", ".join(parts))
	print("  lost: ", lost, "  left: ", _tally())
	if not problems.is_empty():
		print("  PROBLEMS: ", problems)
	for i in 60:       # the end screen keeps the world running for a while
		w._physics_process(STEP)
	w.queue_free()
	await get_tree().process_frame
	return {won = over[1], time = secs}


func _tally() -> Dictionary:
	var o := {}
	for e in w.mine():
		o[e.type] = o.get(e.type, 0) + 1
	return o


func _count() -> void:
	var now := {}
	for e in w.mine():
		now[e.get_instance_id()] = e.type
	for k in known:
		if not now.has(k):
			lost[known[k]] = lost.get(known[k], 0) + 1
	known = now


# ---------------------------------------------------------------- the player
func _play() -> void:
	for b in w.mine():
		if b.is_building and b.ready_to_use() and b.queue.size() < 2 and b.d.has("trains") and b.type != "keep":
			b.rally = rally - Vector2(4, -4)
			b.train(["crossbow", "crossbow", "friar"].pick_random() if b.type == "barracks" else b.d.trains.pick_random())
	if not sc.get("fight", true):
		return
	var army := w.mine().filter(func(e): return not e.is_building and not e.is_worker())
	var boss = w.boss
	var up: bool = Entity.ok(boss)
	var hot: bool = up and boss.pos.distance_to(rally) < 26.0 or up and w.main_core() and boss.dist_to(w.main_core()) < 24.0
	var drums := w.ents.filter(func(e): return e.type == "drum" and not e.dead)
	if up:
		for m in boss.pending:
			if not m.has("born"):
				m.born = w.time
				m.noticed = {}
	# four Villagers repair, the rest mine
	var hurt := w.mine().filter(func(e): return e.is_building and e.hp < e.max_hp * 0.7)
	if not hurt.is_empty():
		for r in w.mine("villager").slice(0, 4):
			if r.order_kind() != "build":
				r.give({k = "build", b = hurt.pick_random()})
	for u in army:
		if up and _dodge(u, boss):
			continue
		if not hot:
			if u.pos.distance_to(rally) > 9.0 and u.order_kind() != "amove":
				u.give({k = "amove", p = rally + Vector2.from_angle(randf() * TAU) * randf_range(0, 6)})
			continue
		_fight(u, boss, drums)


func _dodge(u: Unit, boss: Unit) -> bool:
	var danger := []
	for m in boss.pending:
		if (u.air and not m.air) or w.time - m.born < 0.5 or u.pos.distance_to(m.p) > m.r + u.radius + 0.5:
			continue
		var id := u.get_instance_id()
		if not m.noticed.has(id):
			m.noticed[id] = randf() < sc.dodge
		if m.noticed[id]:
			danger.append(m)
	if danger.is_empty():
		return false
	if u.sieged:
		if danger[0].t < 0.6:
			return false
		u.toggle_siege()
	# the nearest spot that no circle covers
	for r in [1.5, 3.0, 4.5, 6.0, 8.0, 10.0]:
		for i in 10:
			var q: Vector2 = u.pos + Vector2.from_angle(TAU * i / 10.0 + u.facing) * r
			if (u.air or not w.solid(q)) and not boss.pending.any(func(m): return q.distance_to(m.p) < m.r + u.radius + 0.4):
				u.give({k = "move", p = q})
				return true
	return false


func _fight(u: Unit, boss: Unit, drums: Array) -> void:
	var gap := u.dist_to(boss)
	match u.type:
		"crossbow":
			if gap < 7.0 and u.hp > u.max_hp * 0.7:
				u.use_ability()
		"owl":
			if gap < 9.0:
				u.use_ability()
		"friar":
			if w.near(u.pos, 6.0).filter(func(e): return e.team == DB.PLAYER and e.hp < e.max_hp * 0.8).size() > 2:
				u.use_ability()
			if u.order_kind() != "amove" or u.orders[0].p.distance_to(boss.pos) > 14.0:
				u.give({k = "amove", p = boss.pos + (rally - boss.pos).normalized() * 9.0})
			return
		"wagon":
			if not u.sieged and gap < 10.0 and u.ability_cd <= 0 and boss.pending.is_empty():
				u.use_ability()
			elif u.sieged and gap > 13.0:
				u.toggle_siege()
	var t: Entity = boss
	for p in drums:
		if t == boss or u.pos.distance_to(p.pos) < u.pos.distance_to(t.pos):
			t = p
	if w.near(u.pos, 5.0).any(func(e): return e.team == DB.ENEMY and e != boss and e.type != "drum"):
		if u.order_kind() != "amove":
			u.give({k = "amove", p = boss.pos})
	elif u.order_kind() != "attack" or u.orders[0].t != t:
		u.give({k = "attack", t = t})


# ------------------------------------------------------------------ pictures
func pictures(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	sc = SCENARIOS.fair
	setup(1)
	await main.load_stage()
	w = main.world
	w.set_physics_process(false)
	_steps(4.0)
	w.ai.wake_boss()
	var b: Boss = w.boss
	b.pos = rally + Vector2(9, -9)
	main.controls.focus = rally + Vector2(5, -3)
	b.hp = b.max_hp * 0.6
	_steps(1.4)
	await _snap(out + "/shell.png")
	for p in b.drums.duplicate():
		w.kill(p, null)
	_steps(0.2)
	b.stage_no = 3
	b.pending.clear()
	b._lines(w.foes_in(b.pos, 22.0, DB.ENEMY), w.main_core())
	_steps(1.0)
	await _snap(out + "/sweep.png")
	_steps(4.0)
	b.pending.clear()
	b._start_charge(w.foes_in(b.pos, 22.0, DB.ENEMY), w.main_core())
	_steps(1.0)
	await _snap(out + "/charge.png")


func _steps(seconds: float) -> void:
	for i in int(seconds / STEP):
		w._physics_process(STEP)


func _snap(path: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
