extends Node
## Pictures of fights. Usage: godot --audio-driver Dummy --position 9000,9000 --resolution 3440x1440 --fixed-fps 60 \
##   --path . res://tests/fight_shot.tscn -- <folder> <battle|items|mass|hall|strip> [zoom] [hud]
## strip: six moments of a catapult's shot side by side. Time runs by frames, so a busy graphics card changes nothing.

var main: Node
var w: World
var out := ""


func snap(name_: String, part := Rect2i()) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	RenderingServer.render_loop_enabled = true      # nothing is drawn between pictures, so a busy card holds nobody up
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	var im := get_viewport().get_texture().get_image()
	if part.size.x > 0:
		im = im.get_region(Rect2i((im.get_size() - part.size) / 2, part.size))
	if name_ != "":
		im.save_png("%s/%s.png" % [out, name_])
		print("saved ", name_, "  draw calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "  units ", w.ents.size())
	return im


func wait(sec: float) -> void:
	for i in int(sec * 60.0):
		await get_tree().process_frame


func army(team: int, at: Vector2, what: Dictionary, goal: Vector2) -> void:
	for t in what:
		for i in what[t]:
			var side := Vector2(0.55, 0.85) * randf_range(-9, 9)       # every man has his own way across, as after a real march
			w.spawn_unit(team, t, w.nearest_free(at + side + Vector2.from_angle(randf() * TAU) * randf_range(0, 2.5))).give({k = "amove", p = goal + side})


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var what: String = args[1]
	DirAccess.make_dir_recursive_absolute(out)
	RenderingServer.render_loop_enabled = false
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait(0.5)
	Run.reset(1)
	await main.load_stage()
	w = main.world
	var c: Controls = main.controls
	c.zoom = float(args[2]) if args.size() > 2 else 30.0
	if not "hud" in args:
		var over: Overlay = main.hud.overlay
		for x in over.get_parent().get_children():
			if x is CanvasItem and x != over:
				x.visible = false
		main.hud.show.modulate.a = 0.0
		c.ghost_ok = false
	for i in 190:
		w._physics_process(1.0 / 30)
	w.reveal_all()
	var at := World.START + Vector2(9, -12)
	c.focus = at
	match what:
		"battle", "items", "mass":
			if what == "items":
				for id in ["dead_switch", "arc_coil", "rocket_pods", "marked", "explodes", "orbital", "second_wind", "flash_fuel", "ghosts"]:
					Run.add_item(id)
				for id in ["volatile", "broodcore", "blood_rush"]:
					Run.add_item(id, true)
			w.building_finished(w.place_building(0, "watchtower", w.find_spot("watchtower", at + Vector2(-5, 2))))
			w.building_finished(w.place_building(0, "catapult", w.find_spot("catapult", at + Vector2(-9, 5))))
			army(0, at + Vector2(-8, 4), {footman = 16, crossbow = 14, friar = 3, wagon = 3, owl = 2}, at + Vector2(4, -2))
			army(1, at + Vector2(9, -6), {raider = 16, goblin = 16, potter = 6, tusker = 4, vulture = 0 if what == "battle" else 2}, at + Vector2(-4, 2))
			if what == "mass":     # some 200 of them
				army(0, at + Vector2(-9, 7), {footman = 26, crossbow = 24, friar = 4, wagon = 4, owl = 3}, at + Vector2(3, 1))
				army(1, at + Vector2(9, -10), {raider = 26, goblin = 30, potter = 8, tusker = 4}, at + Vector2(-3, -2))
			await wait(2.2)
			for i in 8:
				await wait(0.55)
				if i == 1:
					for u in w.mine("owl") + w.mine("friar") + w.mine("crossbow"):
						u.use_ability()
				await snap("%s_%d" % [what, i])
		"hall":
			for x in [["great_hall", Vector2(1, -2)], ["war_tent", Vector2(9, 1)], ["spike_tower", Vector2(-6, 0)]]:
				w.place_building(1, x[0], w.find_spot(x[0], at + x[1], 12, DB.ENEMY))
			army(0, at + Vector2(-3, 8), {footman = 12, crossbow = 12, wagon = 3, owl = 2}, at + Vector2(1, -2))
			army(1, at + Vector2(3, 5), {raider = 6, goblin = 8, tusker = 1}, at + Vector2(0, 4))
			await wait(3.0)
			var h: Building
			for b in w.ents:
				if b.type == "great_hall" and b.pos.distance_to(at) < 14.0:
					h = b
			c.focus = h.pos + Vector2(0, 2)
			h.hp = h.max_hp * 0.6
			await wait(0.7)
			h.hp = h.max_hp * 0.2
			await wait(0.8)
			await snap("hall_0")
			w.kill(h, null)
			for i in 9:
				await wait(0.42)
				await snap("hall_%d" % (i + 1))
		"strip":
			var b := w.place_building(0, "catapult", w.find_spot("catapult", at + Vector2(-6, 3)))
			w.building_finished(b)
			var mid := b.pos + Vector2(9, -2)
			for i in 9:
				var u := w.spawn_unit(1, ["goblin", "raider", "goblin"][i % 3], w.nearest_free(mid + Vector2.from_angle(i * 2.4) * 0.55 * sqrt(i)))
				u.give({k = "hold"})
				u.st = u.st.duplicate()
				u.st.dmg = 0
				u.hp = 40.0 if i % 2 else 200.0
				u.facing = PI + 0.6
				u.aim = u.facing
			c.focus = (b.pos + mid) / 2.0
			while w.projectiles.is_empty():
				await get_tree().process_frame
			var p: Dictionary = w.projectiles[0]
			var all: Array = []
			var s := Vector2i(1146, 960)
			var area := Rect2i(Vector2i.ZERO, s)
			for k in [0.1, 0.55, 0.93, 1.04, 1.3, 2.3]:
				while p.t < k * p.dur and w.projectiles.has(p):
					await get_tree().process_frame
				if k > 1.0:
					await wait((k - 1.0) * p.dur - (0.0 if all.size() == 3 else ([1.04, 1.3][all.size() - 4] - 1.0) * p.dur))
				all.append(await snap("", area))
			var sheet := Image.create(s.x * 3, s.y * 2, false, all[0].get_format())
			for i in 6:
				sheet.blit_rect(all[i], Rect2i(Vector2i.ZERO, s), Vector2i(i % 3, i / 3) * s)
			sheet.save_png(out + "/strip.png")
	get_tree().quit()
