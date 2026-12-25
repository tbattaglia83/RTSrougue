extends Node
## Pictures of the orcs' big moments in the running game:
## godot --path . --position 9000,9000 --resolution 3440x1440 res://tests/orc_show.tscn -- <folder> <boss|fight|chest|camp|hunt> [zoom] [share of its health the boss starts the fight with]
## boss: every move of the last fight, set off by hand, with an army that lasts; fight: the last fight as the rules play it; chest: one of each kind opened; camp: a Hex totem's ground;
## hunt: tuskers, vultures and a Loot runner under fire.

var main: Node
var w: World
var c: Controls
var out := ""
var zoom := 0.0


func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("saved ", name_, "  t=%.1f  real %.0f" % [w.time, Time.get_ticks_msec() / 1000.0])


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	zoom = float(args[2]) if args.size() > 2 else 0.0
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	Run.reset(1)
	var last: bool = args[1] in ["boss", "fight"]
	Run.stage = 6 if last else 2
	if last:
		Run.time = 2000.0
		for i in 14:
			Run.add_item(Run.roll_item(DB.CHESTS.small.odds))
		var list := [{type = "keep", off = Vector2.ZERO, hp = 1.0, progress = 1.0}]
		for i in 6:
			list.append({type = "cottage", off = Vector2(-9 + i * 3, 9), hp = 1.0, progress = 1.0})
		for i in 3:
			list.append({type = "watchtower", off = Vector2(11, -11) + Vector2(1, 1) * (i - 1) * 3.5, hp = 1.0, progress = 1.0})
		Run.saved_buildings = list
		for x in [["villager", 6], ["crossbow", 34], ["footman", 18], ["friar", 6], ["wagon", 6], ["owl", 4]]:
			for i in x[1]:
				Run.saved_units.append({type = x[0], hp = 1.0})
	await main.load_stage()
	w = main.world
	c = main.controls
	Run.gold = 5000
	for i in 180:
		w._physics_process(1.0 / 30)
	w.reveal_all()
	if zoom > 0.0:
		c.zoom = zoom
	await call("_" + args[1])
	get_tree().quit()


func _boss() -> void:
	w.ai.wake_boss()
	var b: Boss = w.boss
	var at := World.START + Vector2(24, -22)
	b.pos = at + Vector2(4, -4)
	b.prev = b.pos
	c.focus = at
	var army := w.mine().filter(func(e): return not e.is_building and not e.is_worker())
	for u in army:
		u.pos = w.nearest_free(at + Vector2(-7, 7) + Vector2.from_angle(randf() * TAU) * randf_range(0, 6))
		u.prev = u.pos
		u.give({k = "attack", t = b})
	for u in army:                 # they have to last for a few pictures
		u.max_hp *= 30.0
		u.hp = u.max_hp
	await wait(3.0)
	b.attack_t = 99.0
	for x in [["slam", 2.0], ["spit", 1.35], ["line", 1.85]]:
		b.plant_t = 0.0
		if x[0] == "slam":
			b._mark("slam", b.pos, Boss.SLAM, 2.2, 0.1, false)
			b._show("stomp", 2.2)
			b.plant_t = 3.0
		elif x[0] == "spit":
			for i in 8:
				b._mark("spit", army.pick_random().pos, Boss.SPIT, 1.5 + i * 0.09, 0.1, true)
			b._show("fire", 1.4)
		else:
			b._lines(army, w.main_core())
		await wait(x[1])
		await snap("t_boss_" + x[0])
		await wait(0.35)
		await snap("t_boss_" + x[0] + "2")
		await wait(1.5)
	b.hp = b.max_hp * 0.655
	for i in 5:
		await wait(1.4)
		await snap("t_boss_shut%d" % i)
	for p in b.drums.duplicate():
		w.kill(p, null)
	await wait(1.2)
	await snap("t_boss_roar")
	b.stage_no = 3
	b.hp = b.max_hp * 0.3
	b.attack_t = 99.0
	await wait(3.0)
	await snap("t_boss_limp")
	b._start_charge(army, w.main_core())
	await wait(1.7)
	await snap("t_boss_charge")
	await wait(0.6)
	await snap("t_boss_charge2")
	await wait(1.5)
	c.focus = b.pos
	await wait(0.2)
	w.kill(b, null)
	main.hud.visible = false
	for i in 7:
		await wait(0.8)
		await snap("t_boss_fall%d" % i)


func _fight() -> void:
	w.ai.wake_boss()
	var b: Boss = w.boss
	var args := OS.get_cmdline_user_args()
	if args.size() > 3:
		b.hp = b.max_hp * float(args[3])
		b.stage_no = 3 if float(args[3]) < 0.33 else 2 if float(args[3]) < 0.66 else 1     # it has been shut already
	var army := w.mine().filter(func(e): return not e.is_building and not e.is_worker())
	for i in 40:
		if not Entity.ok(b):
			break
		for u in army:
			if Entity.ok(u) and u.order_kind() == "idle" and u.dist_to(b) < 40.0:
				u.give({k = "attack", t = b})
		c.focus = b.pos + Vector2(-2, 1)
		await wait(2.0)
		if Entity.ok(b):
			c.focus = b.pos + Vector2(-2, 1)
			print("%d%% shell %.1f act %s army %d" % [b.hp / b.max_hp * 100, b.shell_t, b.act, army.filter(func(u): return Entity.ok(u)).size()])
		await snap("t_fight%02d" % i)


func _chest() -> void:
	var at: Vector2 = w.nearest_free(World.START + Vector2(12, -8))
	c.focus = at
	var u := w.spawn_unit(0, "footman", w.nearest_free(at + Vector2(0, 3)))
	var list := []
	var i := 0
	for t in ["small", "large", "legend"]:
		for k in 2:
			var ch := w.add_chest(t, w.nearest_free(at + Vector2(-7.5 + 3.0 * i, -1.0)))
			ch.known = true
			list.append(ch)
			i += 1
	await wait(1.5)
	await snap("t_chest_shut")
	for k in [0, 2, 4]:
		w.buy_chest(list[k], u)
	await wait(0.65)
	await snap("t_chest_open")
	await wait(0.4)
	await snap("t_chest_open2")
	await wait(1.6)
	await snap("t_chest_empty")
	await wait(3.4)
	await snap("t_chest_fade")


func _camp() -> void:
	var t := w.place_building(1, "hex_totem", w.find_spot("hex_totem", World.START + Vector2(16, -10)))
	for a in 4:
		w.spawn_unit(0, "villager", w.nearest_free(t.pos + Vector2.from_angle(a * TAU / 4) * 5.0)).give({k = "hold"})
	c.focus = t.pos
	await wait(3.5)
	await snap("t_camp")


func _hunt() -> void:
	var at: Vector2 = w.nearest_free(World.START + Vector2(16, -10))
	c.focus = at
	var wall := w.place_building(0, "cottage", w.find_spot("cottage", at + Vector2(-5, 4)))
	for k in 6:
		w.spawn_unit(0, "crossbow", w.nearest_free(at + Vector2(k - 3, 6))).give({k = "hold"})
	for k in 3:
		w.spawn_unit(1, "tusker", w.nearest_free(at + Vector2(-9 + k * 2.6, -8))).give({k = "attack", t = wall})
	for k in 3:
		w.spawn_unit(1, "vulture", at + Vector2(4 + k * 2, -9)).give({k = "amove", p = at + Vector2(0, 6)})
	var r := w.spawn_unit(1, "runner", w.nearest_free(at + Vector2(5, 1)))
	r.carried_credits = 60
	r.give({k = "hold"})
	r.hp = 9999.0
	r.max_hp = 9999.0
	for i in 9:
		await wait(0.45)
		var s := []
		for e in w.ents:
			if e is Unit and e.look and e.type in ["tusker", "vulture"]:
				s.append(e.type[0] + ":" + e.look.man.playing)
		print(" ".join(s))
		await snap("t_hunt%d" % i)
