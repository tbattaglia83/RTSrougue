extends Node
## Takes screenshots of the real game. Usage:
## xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --audio-driver Dummy \
##   res://tests/shot.tscn -- <out_dir> <scenario> [stage]
## Scenarios: menu, start, battle, boss, base (the newer buildings), hive (Hoard and Shroud), items (item effects of both sides).

var out := "/tmp/shots"
var main: Node


func snap(name_: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("saved ", name_)


## Runs the simulation without drawing, so slow software rendering doesn't matter.
func skip(seconds: float) -> void:
	var w: World = main.world
	for i in int(seconds * 30):
		w._physics_process(1.0 / 30)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var what: String = args[1]
	var stage := int(args[2]) if args.size() > 2 else 1
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	if what == "menu":
		await snap("menu")
		get_tree().quit()
		return
	Run.reset(1)
	Run.stage = stage
	await main.load_stage()
	var w: World = main.world
	var c: Controls = main.controls
	skip(6)
	if what == "start":
		c.select(w.mine("worker").slice(0, 3))
		await get_tree().create_timer(0.5).timeout
		await snap("start")
	elif what == "base":
		w.reveal_all()
		var spots := {barracks = Vector2(-9, -3), workshop = Vector2(-6.5, 4.5), airfield = Vector2(-1, -6), uplink = Vector2(5.5, -3), mortar = Vector2(6, 2.5), turret = Vector2(8.5, 4.5)}
		var mid := World.START + Vector2(14, -6)
		for t in spots:
			w.place_building(0, t, w.find_spot(t, mid + spots[t]))
		Run.ore = 900
		Run.flux = 400
		w.mine("workshop")[0].train("trooper_arms_1")
		for i in 3:
			w.spawn_unit(0, "gunship", mid + Vector2(-9 + i * 2.4, 0.5 - i * 0.3))
		skip(1.0)
		c.focus = mid
		c.select(w.mine("workshop"))
		await get_tree().create_timer(0.6).timeout
		await snap("base")
	elif what == "hive":
		w.reveal_all()
		var h: Building = w.ai.buildings("hoard")[0]
		var v := w.place_building(1, "shroud", w.find_spot("shroud", h.pos + Vector2(6, 2), 12, DB.ENEMY))
		skip(1.0)
		w.reveal_all()
		w._update_vision(1.0)
		for e in w.ents:
			e.seen = true
		c.focus = (h.pos + v.pos) / 2
		w.set_physics_process(false)
		await get_tree().create_timer(0.6).timeout
		await snap("hive")
	elif what == "items":
		for id in ["dead_switch", "ghosts", "volatile", "broodcore", "arc_coil", "rocket_pods", "rally_flag", "marked"]:
			for i in 2:
				Run.add_item(id)
				Run.add_item(id, true)
		var at := World.START + Vector2(16, -12)
		for i in 26:
			w.spawn_unit(0, ["trooper", "trooper", "crawler", "trooper", "gunship"][i % 5], w.nearest_free(at + Vector2(-4, 3) + Vector2.from_angle(randf() * TAU) * randf_range(0, 5)))
		for i in 34:
			w.spawn_unit(1, ["skitter", "spitter", "skitter", "brute", "wasp"][i % 5], w.nearest_free(at + Vector2(9, -5) + Vector2.from_angle(randf() * TAU) * 5)).give({k = "amove", p = at})
		w.building_finished(w.place_building(0, "turret", w.find_spot("turret", at + Vector2(-3, 1))))
		skip(1.2)
		c.focus = at + Vector2(3, -1)
		for i in 5:
			await get_tree().create_timer(0.7).timeout
			await snap("items_%d" % i)
	else:
		for t in ["barracks", "foundry", "habitat", "turret", "turret"]:
			w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -6)))
		var at := World.START + Vector2(16, -12)
		for t in {trooper = 14, mender = 3, crawler = 3, gunship = 2}:
			for i in {trooper = 14, mender = 3, crawler = 3, gunship = 2}[t]:
				w.spawn_unit(0, t, w.nearest_free(at + Vector2.from_angle(randf() * TAU) * randf_range(0, 6)))
		for id in ["hollow_rounds", "scope", "arc_coil", "orbital", "hollow_rounds", "capacitor", "servo_boots"]:
			Run.add_item(id)
		Run.add_item("plating", true)
		Run.add_item("dressing", true)
		Run.credits = 80
		if what == "boss":
			w.ai.wake_boss()
			w.boss.pos = at + Vector2(12, -9)
		else:
			for i in 16:
				w.spawn_unit(1, ["skitter", "spitter", "skitter", "brute", "wasp"][i % 5], w.nearest_free(at + Vector2(13, -9) + Vector2.from_angle(randf() * TAU) * 4)).give({k = "amove", p = at})
		skip(1.6)
		c.focus = at + Vector2(3, 0)
		c.select(c.army())
		await get_tree().create_timer(0.6).timeout
		await snap(what)
	get_tree().quit()
