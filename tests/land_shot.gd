extends Node
## Pictures of the land. Usage (window needed, except for plans):
##   godot --audio-driver Dummy --position 9000,9000 --resolution 3440x1440 --path . res://tests/land_shot.tscn -- <out_dir> <stage> [seed] [what]
## what: views (default: base, every kind of landmark, a ridge, the edge of the fog), high (the whole map
## from above, no fog), plans (small maps of 12 seeds, works with --headless).

var out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var stage := int(args[1])
	var sd := int(args[2]) if args.size() > 2 else 1
	var what: String = args[3] if args.size() > 3 else "views"
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	if what == "plans":
		await _plans(stage)
		get_tree().quit()
		return
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.8).timeout
	Run.reset(1)
	Run.stage = stage
	seed(sd)
	await main.load_stage()
	var w: World = main.world
	var c: Controls = main.controls
	for i in 6 * 30:
		w._physics_process(1.0 / 30)
	main.hud.visible = false
	var l := w.land
	print("sites ", l.sites.map(func(s): return s.k), " bridges ", l.bridges.size(), " river ", l.river.size())
	var stops := [["base", World.START, 34.0], ["edge", World.START + Vector2(12, -14), 44.0]]
	if what == "high":
		w.set_physics_process(false)
		for m in w.find_children("*", "MeshInstance3D", false, false):
			if m.material_override is ShaderMaterial and m.material_override.shader.resource_path.ends_with("fog.gdshader"):
				m.visible = false
		c.set_process(false)
		c.cam.position = Vector3(64, 230, 66)
		c.cam.rotation = Vector3(-PI / 2, 0, 0)
		c.cam.far = 400
		c.cam.fov = 34
		await _snap("high_%d_%d" % [stage, sd])
		get_tree().quit()
		return
	if what == "cost":
		await _cost(w, c)
		get_tree().quit()
		return
	if what == "final":      # a small town with both sides, a chest, and men behind the trees
		for t in ["barracks", "siege_yard", "cottage", "cottage", "watchtower"]:
			w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -5)))
		w.add_chest("small", w.nearest_free(World.START + Vector2(7, 5)))
		var trees := w.nodes.filter(func(e): return e.kind == "wood" and e.pos.distance_to(World.START) < 22)
		for i in 8:
			w.spawn_unit(0, "footman", w.nearest_free(World.START + Vector2(4 + i % 4 * 1.3, 4 + i / 4 * 1.4)))
			w.spawn_unit(1, "raider", w.nearest_free(World.START + Vector2(17 + i % 4 * 1.4, 2 + i / 4 * 1.4)))
			if trees.size() > 0:
				w.spawn_unit(0, "crossbow", w.nearest_free(trees[i * trees.size() / 8].pos + Vector2(0, -1.2)))
		c.focus = World.START + Vector2(4, 1)
		c.zoom = 38.0
		await get_tree().create_timer(2.5).timeout
		await _snap("final_%d" % stage)
		get_tree().quit()
		return
	if what == "mine":      # the models the rules place: gold mine, trees to chop, stump
		var x := 0.0
		for m in ["gold_mine", "tree_a", "tree_b", "tree_c", "tree_d", "tree_stump"]:
			var n := Models.make(m)
			w.add_child(n)
			n.position = Vector3(World.START.x - 8 + x, 0, World.START.y - 9)
			x += 6.0 if m == "gold_mine" else 3.4
		c.focus = World.START + Vector2(0, -8)
		c.zoom = 24.0
		await get_tree().create_timer(1.6).timeout
		await _snap("mine_%d_%d" % [stage, sd])
		get_tree().quit()
		return
	var names := {}
	for s in l.sites:
		if s.k != "base" and not names.has(s.k):
			names[s.k] = true
			stops.append([s.k, s.p, 32.0])
	if l.bridges.size() > 0:
		stops.append(["bridge", l.bridges[0].p, 28.0])
	if l.lakes.size() > 0:
		stops.append(["lake", l.lakes[0].p, 30.0])
	for i in l.sites.size():
		if i > 0 and l.sites[i].k == "base":
			stops.append(["place%d" % i, l.sites[i].p + Vector2(0, 2), 38.0])
	for s in stops:
		if s[0] not in ["base", "edge"]:
			w._explored.fill(1)
			w._vision.fill(1)
			w._fog.fill(255)
			w._vis_t = 99.0
			w._fog_tex.update(w._fog_image())
			for e in w.ents:
				e.seen = true
		c.focus = s[1]
		c.zoom = s[2]
		await get_tree().create_timer(1.6).timeout
		await _snap("%s_%d_%d" % [s[0], stage, sd])
	get_tree().quit()


func _snap(name_: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("saved ", name_, "  ", Performance.get_monitor(Performance.TIME_FPS), " fps, ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, "k tris")


func _plans(stage: int) -> void:
	var cols := [Color("7fa040"), Color("6d675e"), Color("3080b0"), Color("24501c"), Color("d05028")]
	var sheet := Image.create(World.SIZE * 6 + 30, World.SIZE * 2 + 6, false, Image.FORMAT_RGB8)
	var took := 0
	for i in 12:
		Run.reset(1)
		Run.stage = stage
		var w := World.new()
		w.map_seed = i + 1
		var t := Time.get_ticks_msec()
		add_child(w)
		took += Time.get_ticks_msec() - t
		var at := Vector2i(i % 6 * (World.SIZE + 6), i / 6 * (World.SIZE + 6))
		for y in World.SIZE:
			for x in World.SIZE:
				var k := w.land.kind[y * World.SIZE + x]
				var c: Color = cols[k]
				if k == Land.OPEN and w.land.road_d[y * World.SIZE + x] < 1.5:
					c = Color("b08850")
				if k == Land.OPEN and w.grid.is_point_solid(Vector2i(x, y)):
					c = Color("ffe040")
				sheet.set_pixel(at.x + x, at.y + y, c)
		w.free()
		await get_tree().process_frame
	sheet.resize(sheet.get_width() * 2, sheet.get_height() * 2, Image.INTERPOLATE_NEAREST)
	sheet.save_png("%s/plans_%d.png" % [out, stage])
	print("built a map in %d ms" % (took / 12))


## Which part of the picture costs what: draws a busy view with one thing switched off at a time.
func _cost(w: World, c: Controls) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	w._vision.fill(1)
	w._explored.fill(1)
	w._fog.fill(255)
	w._vis_t = 1e9
	w._fog_tex.update(w._fog_image())
	c.focus = w.land.sites[-1].p
	c.zoom = 40.0
	var groups := {all = []}
	for n in w.find_children("*", "GeometryInstance3D", true, false):
		var m: Material = n.material_override
		if m is ShaderMaterial:
			groups.get_or_add(m.shader.resource_path.get_file().get_basename() + (" shadow" if n.cast_shadow == 3 else ""), []).append(n)
	for round_ in 2:
		for g in groups:
			for n in groups[g]:
				n.visible = false
			await get_tree().create_timer(0.3).timeout
			var sum := 0.0
			for i in 40:
				await RenderingServer.frame_post_draw
				sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			print("%-24s off: gpu %.2f ms, %dk tris" % [g, sum / 40, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
			for n in groups[g]:
				n.visible = true
