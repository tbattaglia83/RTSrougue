extends Node3D
## The orc and human look in the real game's camera and light. Run with a window (see HANDOFF.md):
##   tests/look.tscn                                        a battle to look at
##   tests/look.tscn -- shots=C:/folder                     look_game.png (zoom 34) and look_close.png (zoom 18)
##   tests/look.tscn -- crowd=300 way=mesh|multi|skeleton   prints frames per second and quits
##   tests/look.tscn -- sheet=C:/folder                     every clip of both soldiers, frame by frame
##   tests/look.tscn -- orcs=C:/folder                      models_orcs.png (all orcs in rows, game zoom) and models_orcs_close.png
##   tests/look.tscn -- clips=goblin,tusker to=C:/folder    clips_<name>.png: every clip of one orc model, frame by frame
## Also: zoom=34 far=1 (soldiers use the light version)

const MEADOW := {
	ground = [Color("33491f"), Color("405825"), Color("5f5232")], rock = Color.WHITE,
	surface = {accent = 0.2, accent_soft = 0.09, crack = 0.0, grain = 0.3, bump = 0.35},
	sun = Color("fff0d4"), sky = Color("7f93b8")}
const SCALE := {footman = 0.86, raider = 0.92}
const KEEP := Vector3(11.0, 0, -8.0)

var args := {}
var cam := Camera3D.new()
var focus := Vector2(0, 0)
var zoom := 34.0
var now := 100.0
var men: Array = []            # {n, kind, hp, sel, plan}
var bars := Control.new()
var view: Viewport
var dice := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.split("=")
		args[p[0]] = p[1] if p.size() > 1 else "1"
	dice.seed = 4
	Models.light(self, MEADOW)
	view = get_viewport()
	if args.has("shots") or args.has("sheet") or args.has("crowd") or args.has("orcs") or args.has("clips"):
		# Windows trims a window that is larger than the desktop, so pictures and measurements use their own
		# view of exactly this size, with the settings of the game's window.
		var sub := SubViewport.new()
		sub.size = Vector2i(3440, 1440)
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sub.msaa_3d = view.msaa_3d
		sub.screen_space_aa = view.screen_space_aa
		sub.positional_shadow_atlas_size = view.positional_shadow_atlas_size
		add_child(sub)
		view.disable_3d = true
		view = sub
	cam.fov = 40
	cam.near = 1.0
	cam.far = 260.0
	view.add_child(cam)
	cam.make_current()
	zoom = float(args.get("zoom", 34))
	_camera()
	if not args.has("sheet") and not args.has("orcs") and not args.has("clips"):
		_land()
	var layer := CanvasLayer.new()
	view.add_child(layer)
	if view is SubViewport:
		layer.scale = Vector2.ONE * 1.6             # as the game scales its interface on such a screen
	layer.add_child(bars)
	bars.draw.connect(_bars)
	if args.has("orcs"):
		await _orcs()
	elif args.has("clips"):
		await _clips()
	elif args.has("sheet"):
		await _sheet()
	elif args.has("crowd"):
		await _crowd(int(args.crowd), args.get("way", "mesh"))
	else:
		_battle()
		if args.has("shots"):
			await _shots()
		else:
			return
	get_tree().quit()


func _process(delta: float) -> void:
	if not args.has("shots") and not args.has("sheet") and not args.has("orcs") and not args.has("clips"):
		now += delta
	Look.tick(now)
	bars.queue_redraw()


## Exactly Controls._apply_camera.
func _camera() -> void:
	var pitch := deg_to_rad(56.0)
	cam.position = Vector3(focus.x, 0, focus.y) + Vector3(0, sin(pitch), cos(pitch)) * zoom
	cam.rotation = Vector3(-pitch, 0, 0)


# ---------------------------------------------------------------- the place
func _land() -> void:
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(200, 200)
	g.material_override = Models.ground_material(MEADOW)
	add_child(g)
	_dirt(KEEP + Vector3(0, 0, 1.0), Vector2(13, 11), 0.95)
	_dirt(Vector3(6.0, 0, -2.5), Vector2(9, 8), 0.8)
	_dirt(Vector3(-0.5, 0, 1.8), Vector2(19, 11), 0.9)
	_dirt(Vector3(-13, 0, 2), Vector2(13, 6), 0.7)
	var keep := _solid("keep", KEEP, 0.0, 0.92)
	keep.rotation_degrees.y = 180 - 16
	var ring := MeshInstance3D.new()
	ring.mesh = PlaneMesh.new()
	ring.mesh.size = Vector2.ONE * 12.4
	ring.material_override = ShaderMaterial.new()
	ring.material_override.shader = preload("res://shaders/runes.gdshader")
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_instance_shader_parameter(&"radius", 6.2)
	ring.position = KEEP + Vector3(-0.4, 0.07, 0.1)
	ring.layers = 2
	add_child(ring)
	for p in [[-21, -11, 1.0], [-18.5, -12.5, 1.25], [-23.5, -8.5, 1.15], [-15.5, -14, 0.95], [23, -10, 1.1], [25.5, -7, 0.9], [20.5, -13.5, 1.3], [27, -11.5, 1.2],
			[-26.5, 5, 1.05], [-28, 8, 1.25], [26, 9, 1.0], [2.5, -15, 1.0], [-1, -16, 1.2], [-6, -15.5, 0.9]]:
		_solid("pine", Vector3(p[0], -0.05, p[1]), dice.randf() * TAU, p[2] * 1.12)
	for p in [[-15, -6.5, 1.3], [-13.6, -5.9, 0.7], [17.5, 1.5, 1.1], [18.7, 2.3, 0.6], [-22, 9.5, 1.2], [12, 10.5, 1.2], [13.4, 11.0, 0.6], [-6, -9.5, 0.9], [-4, 11.5, 0.7]]:
		_solid("rock", Vector3(p[0], -0.05, p[1]), dice.randf() * TAU, p[2])
	_plants(60000, 1500)


func _solid(model: String, at: Vector3, turn: float, size: float) -> MeshInstance3D:
	var k := Look.kit(model)
	var m := MeshInstance3D.new()
	m.mesh = k.near
	m.material_override = k.solid
	m.layers = 2
	m.position = at
	m.rotation.y = turn
	m.scale = Vector3.ONE * size
	add_child(m)
	return m


var _bare: Array = []          # trodden places: centre, half size

func _dirt(at: Vector3, size: Vector2, strength: float) -> void:
	_bare.append([Vector2(at.x, at.z), size * 0.5])
	var n := FastNoiseLite.new()
	n.seed = _bare.size()
	n.frequency = 0.02
	n.fractal_octaves = 5
	var im := Image.create(256, 256, true, Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var d := Vector2(x - 128, y - 128).length() / 128.0
			var v := n.get_noise_2d(x, y)
			var f := n.get_noise_2d(x * 7.0, y * 7.0)
			var a := clampf((0.86 - d + v * 0.65 + f * 0.12) / 0.2, 0, 1)
			var c := Color("4a3823").lerp(Color("7d6442"), clampf(0.5 + v * 0.9 + f * 0.8, 0, 1))
			im.set_pixel(x, y, Color(c, a * strength))
	im.generate_mipmaps()
	var d := Decal.new()
	d.texture_albedo = ImageTexture.create_from_image(im)
	d.size = Vector3(size.x * 1.15, 1.0, size.y * 1.15)
	d.position = at
	d.cull_mask = 1                                         # the ground only: everything else is on layer 2
	add_child(d)


func _is_bare(p: Vector2) -> float:
	var k := 0.0
	for b in _bare:
		k = maxf(k, 1.0 - ((p - b[0]) / b[1]).length())
	return k


func _plants(grass: int, heather: int) -> void:
	var clump := FastNoiseLite.new()
	clump.frequency = 0.09
	var made := {g = [], h = []}
	for i in grass:
		var p := Vector2(dice.randf_range(-36, 36), dice.randf_range(-24, 17))
		if _is_bare(p) > 0.12 + dice.randf() * 0.25 or dice.randf() > 0.8 + clump.get_noise_2d(p.x, p.y) * 1.2:
			continue
		made.g.append([p, dice.randf_range(0.6, 1.2), Color.from_hsv(dice.randf_range(0.2, 0.27), dice.randf_range(0.6, 0.72), dice.randf_range(0.34, 0.5) + clump.get_noise_2d(p.y * 2.0, p.x * 2.0) * 0.12)])
	while made.h.size() < heather:
		var p := Vector2(dice.randf_range(-36, 36), dice.randf_range(-24, 17))
		if clump.get_noise_2d(p.x * 1.6 + 90, p.y * 1.6) > 0.24 and _is_bare(p) < 0.02:
			made.h.append([p, dice.randf_range(0.9, 1.5), Color.from_hsv(dice.randf_range(0.78, 0.86), dice.randf_range(0.3, 0.42), dice.randf_range(0.28, 0.42))])
		elif dice.randf() < 0.00002:
			break
	for kind in made:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _tuft(kind == "h")
		mm.instance_count = made[kind].size()
		for i in mm.instance_count:
			var t: Array = made[kind][i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * t[1]), Vector3(t[0].x, 0, t[0].y)))
			mm.set_instance_color(i, t[2])
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.material_override = ShaderMaterial.new()
		m.material_override.shader = preload("res://shaders/tuft.gdshader")
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


func _tuft(flower: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in (18 if flower else 8):
		var a := dice.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * (0.02 if flower else 0.02)
		var root := out * dice.randf_range(0.0, 0.14)
		var h := dice.randf_range(0.28, 0.42) if flower else dice.randf_range(0.14, 0.3)
		var pts := [root, root + out * h * 0.25 + Vector3.UP * h * 0.6, root + out * h * 0.75 + Vector3.UP * h]
		var low := Color(0.5, 0.62, 0.5)
		var mid := Color(1, 1, 1)
		for q in [[pts[0] - side, 0.0, low], [pts[0] + side, 0.0, low], [pts[1] - side, 0.6, mid], [pts[0] + side, 0.0, low], [pts[1] + side, 0.6, mid], [pts[1] - side, 0.6, mid], [pts[1] - side, 0.6, mid], [pts[1] + side, 0.6, mid], [pts[2], 1.0, Color(1.2, 1.2, 1.1) if not flower else mid]]:
			st.set_color(q[2])
			st.set_uv(Vector2(0, q[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(q[0])
	return st.commit()


# -------------------------------------------------------------- the soldiers
func _man(kind: String, at: Vector2, look_at_: Vector2, clip: String, since: float, hp := 1.0, sel := false, speed := 1.0) -> Look.Soldier:
	var s := Look.Soldier.new(Look.kit(kind))
	add_child(s)
	s.position = Vector3(at.x, 0, at.y)
	var d := look_at_ - at
	s.face(atan2(-d.x, -d.y), SCALE[kind] * dice.randf_range(0.96, 1.05))
	s.play(clip, now, speed, since)
	for m: MeshInstance3D in [s.body, s.shade]:
		m.set_instance_shader_parameter(&"swap_t", -9.0)      # already in it
	var v := dice.randf_range(0.93, 1.05)
	Models.set_param([s.body], &"tint", Color(v, v, v * dice.randf_range(0.97, 1.02)))
	if args.has("far"):
		s.set_detail(false)
	men.append({n = s, kind = kind, hp = hp, sel = sel, clip = clip})
	if sel:
		_ring(s, Color("7dffa0") if kind == "footman" else Color("ff5a5a"))
	return s


func _ring(s: Node3D, col: Color) -> void:
	var m := MeshInstance3D.new()
	m.mesh = PlaneMesh.new()
	m.mesh.size = Vector2.ONE
	m.material_override = ShaderMaterial.new()
	m.material_override.shader = preload("res://shaders/ring.gdshader")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.scale = Vector3(2.0, 1, 2.0)
	m.set_instance_shader_parameter(&"color", col)
	m.set_instance_shader_parameter(&"width", 0.1)
	add_child(m)
	m.layers = 2
	m.position = s.position + Vector3(0, 0.07, 0)


## The same bars as scripts/overlay.gd.
func _bars() -> void:
	for m in men:
		if m.hp >= 1.0 and not m.sel or m.hp <= 0.0:
			continue
		var p := cam.unproject_position(m.n.position + Vector3(0, 2.1 + 0.6, 0))
		if view is SubViewport:
			p /= 1.6
		var wd := 30.0
		var r := Rect2(p.x - wd / 2, p.y - 5, wd, 5)
		bars.draw_rect(r.grow(1.5), Color(0, 0, 0, 0.75))
		bars.draw_rect(Rect2(r.position, Vector2(wd * m.hp, 5)), Color("ff4f6a") if m.kind == "raider" else Color("6be58a") if m.hp > 0.6 else Color("ffc04d"))


func _battle() -> void:
	# seven pairs at each other's throats, two who fall, and the rest running in
	var pairs := [Vector2(-3.2, -3.2), Vector2(0.4, -1.6), Vector2(-4.6, 0.6), Vector2(-0.8, 1.6), Vector2(3.4, 1.2), Vector2(-3.4, 4.2), Vector2(1.6, 4.9), Vector2(5.4, 4.6)]
	for i in pairs.size():
		var a: Vector2 = pairs[i]
		var turn: float = [0.75, -0.5, 0.5, 0.95, -0.7, 0.6, 0.9, -0.3][i]
		var d := Vector2(1.05, 0).rotated(turn)
		var h := a + d
		var o := a - d
		var strike := i % 2 == 0
		_man("footman", h, o, "attack" if strike else ["idle", "hit"][int(i % 4 == 1)], [0.42, 0.12, 0.3, 0.7][i % 4], [0.8, 0.45, 1.0, 0.7][i % 4], i in [1, 3, 4, 6])
		_man("raider", o, h, "attack" if not strike or i == 4 else "hit", [0.14, 0.4, 0.12, 0.54][i % 4], [0.35, 0.8, 0.6, 1.0][i % 4])
	_man("raider", Vector2(-2.6, -1.0), Vector2(-1, 3), "death", 3.0, 0.0)
	_man("footman", Vector2(1.2, 3.1), Vector2(-1, 6), "death", 3.0, 0.0)
	for p in [Vector2(-8.6, -2.4), Vector2(-9.8, 0.4), Vector2(-8.2, 2.6), Vector2(-11.6, 2.2), Vector2(-10.4, 4.6), Vector2(-13.4, -0.4)]:
		_man("raider", p, Vector2(0, 1.5), "walk", dice.randf())
	for p in [Vector2(6.2, -0.8), Vector2(7.6, 1.4), Vector2(8.0, 3.6), Vector2(9.4, -0.6), Vector2(10.2, 2.4), Vector2(11.4, 0.6)]:
		_man("footman", p, Vector2(-1, 1.5), "walk", dice.randf(), 1.0, p.x < 9)
	Models.set_param([men[4].n.body], &"flash", 1.0)


func _shots() -> void:
	focus = Vector2(1.0, -2.0)
	zoom = 34
	_camera()
	await _snap(args.shots + "/look_game.png")
	focus = Vector2(0.4, 0.8)
	zoom = 18
	_camera()
	await _snap(args.shots + "/look_close.png")


func _snap(path: String) -> void:
	for i in 8:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(path)
	print("SHOT ", path, " ", view.get_texture().get_image().get_size())


## Rows of one soldier, each a few frames further.
func _sheet() -> void:
	bars.visible = false
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(200, 200)
	g.material_override = Models.ground_material(MEADOW)
	add_child(g)
	focus = Vector2(0, 40)
	zoom = 30
	_camera()
	var row := 0
	for kind in ["footman", "raider"]:
		for clip in ["idle", "walk", "attack", "hit", "death"]:
			if clip == "idle" and kind == "raider": pass
			for i in 14:
				var s := _man(kind, Vector2(-23 + i * 3.5, 40 - 11.5 + row * 2.75), Vector2(-23 + i * 3.5 - 3, 43 - 11.5 + row * 2.75), clip, 0)
				s.play(clip, now, 1.0, i / 14.0 * s.length(clip))
				s.body.set_instance_shader_parameter(&"swap_t", -9.0)
			row += 1
	await _snap(args.sheet + "/sheet.png")


func _crowd(n: int, way: String) -> void:
	bars.visible = false
	var spots := []
	for i in n:
		var c := i % 25
		spots.append(Vector2(-21 + c * 1.72 + dice.randf_range(-0.3, 0.3), -9 + int(i / 25.0) * 1.75 + dice.randf_range(-0.3, 0.3)))
	var multi := {footman = [], raider = []}
	for i in n:
		var kind := "footman" if i % 2 else "raider"
		var clip: String = ["walk", "attack", "idle", "walk"][i % 4]
		if way == "mesh":
			var s := _man(kind, spots[i], spots[i] + Vector2(1 if kind == "raider" else -1, 0), "walk" if clip != "idle" else "idle", dice.randf() * 2)
			s.get_node(".")
		elif way == "skeleton":
			var k := Look.kit(kind)
			var r: Node3D = k.scene.instantiate()
			add_child(r)
			r.position = Vector3(spots[i].x, 0, spots[i].y)
			r.rotation.y = PI * 0.5 * (-1 if kind == "raider" else 1)
			r.scale = Vector3.ONE * SCALE[kind]
			for m: MeshInstance3D in Models.meshes(r):
				m.material_override = k.solid
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if m.name == "far" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ap: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false)[0]
			clip = "walk" if clip != "idle" else "idle"
			ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			ap.play(clip)
			ap.seek(dice.randf())
		else:
			multi[kind].append([spots[i], Look.kit(kind).clips["walk" if clip != "idle" else "idle"]])
	if way == "multi":
		for kind in multi:
			for light in 2:
				var k := Look.kit(kind)
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.use_custom_data = true
				mm.mesh = k.far if light else k.near
				mm.instance_count = multi[kind].size()
				for i in mm.instance_count:
					var s: Array = multi[kind][i]
					mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI * 0.5 * (-1 if kind == "raider" else 1)).scaled(Vector3.ONE * SCALE[kind]), Vector3(s[0].x, 0, s[0].y)))
					mm.set_instance_color(i, Color(1, 1, 1, 0))
					mm.set_instance_custom_data(i, Color(s[1].x, s[1].y, now - i * 0.13, 30.0))
				var m := MultiMeshInstance3D.new()
				m.multimesh = mm
				m.material_override = k.multi
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if light else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(m)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await get_tree().create_timer(3.0).timeout
	var t := Time.get_ticks_usec()
	var frames := 0
	var gpu := 0.0
	var cpu := 0.0
	var script := 0.0
	while Time.get_ticks_usec() - t < 6000000:
		await get_tree().process_frame
		frames += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var sec := (Time.get_ticks_usec() - t) / 1e6
	print("FPS way=%s soldiers=%d zoom=%d size=%s: %.1f fps, %.2f ms a frame (gpu %.2f, render cpu %.2f, process %.2f), %d draw calls, %.2f M triangles" % [
		way, n, zoom, view.get_texture().get_image().get_size(), frames / sec, 1000.0 * sec / frames, gpu / frames, cpu / frames, script / frames,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
	if args.has("out"):
		view.get_texture().get_image().save_png(args.out)


# ---------------------------------------------------------------- the orc side
const EARTH := {
	ground = [Color("4a3a28"), Color("5a4630"), Color("3a2c20")], rock = Color.WHITE,
	surface = {accent = 0.2, accent_soft = 0.09, crack = 0.0, grain = 0.3, bump = 0.35},
	sun = Color("fff0d4"), sky = Color("7f93b8")}


const STAND := ["great_hall", "war_tent", "spike_tower", "loot_pile", "hex_totem", "drum", "chest_small", "chest_large", "chest_legend"]


## Any model of tools/convert_orcs.py, in one moment (0..1) of one of its clips.
func _orc(kind: String, at: Vector3, deg: float, clip: String, moment: float) -> Look.Soldier:
	var k := Look.kit(kind)
	var s := Look.Soldier.new(k)
	add_child(s)
	s.position = at
	if k.clips.is_empty():
		s.rotation.y = deg_to_rad(deg)
		s.scale = Vector3.ONE * Look.kit(kind.trim_prefix("runes_")).scale
		return s
	s.face(deg_to_rad(deg), k.scale)
	if kind in STAND:
		s.basis = Basis(Vector3.UP, deg_to_rad(deg)).scaled(Vector3.ONE * k.scale)      # buildings stand straight
	s.play(clip, now, 1.0, moment * s.length(clip))
	for m: MeshInstance3D in [s.body, s.shade]:
		m.set_instance_shader_parameter(&"swap_t", -9.0)
	if kind == "labourer":
		s.hide_groups(["gold", "wood", "pick"] if clip == "chop" else ["wood", "axe"] if clip == "carry" else ["gold", "wood", "axe"])
	s.set_detail(not args.has("far"))
	return s


func _earth() -> void:
	bars.visible = false
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(200, 200)
	g.material_override = Models.ground_material(EARTH)
	add_child(g)


func _have(kind: String) -> bool:
	return ResourceLoader.exists("res://assets/look/%s.glb" % kind)


func _orcs() -> void:
	_earth()
	var row := func(z: float, step: float, list: Array) -> void:
		for i in list.size():
			if _have(list[i][0]):
				_orc(list[i][0], Vector3((i - (list.size() - 1) * 0.5) * step, 0, z), list[i][3] if list[i].size() > 3 else 180.0, list[i][1], list[i][2])
	var line: Array = [["great_hall", -17.0], ["war_tent", -8.5], ["loot_pile", 0.0], ["spike_tower", 7.0], ["hex_totem", 12.5], ["drum", 17.5]]
	for b in line:
		if _have(b[0]):
			_orc(b[0], Vector3(b[1], 0, -9.5), 180.0, "idle", 0.3)
		if _have("runes_" + b[0]):
			_orc("runes_" + b[0], Vector3(b[1], 0, -9.5), 180.0, "", 0)
	row.call(-1.8, 3.1, [["tusker", "idle", 0.05, 150], ["raider", "idle", 0.2], ["goblin", "idle", 0.3], ["potter", "idle", 0.0], ["labourer", "carry", 0.1], ["runner", "walk", 0.2], ["vulture", "idle", 0.93, 205], ["tusker", "charge", 0.3, 215]])
	row.call(2.7, 2.6, [["goblin", "walk", 0.2, 120], ["goblin", "hop", 0.5, 120], ["goblin", "attack", 0.55, 120], ["raider", "walk", 0.1, 120], ["raider", "attack", 0.42, 120], ["raider", "attack", 0.54, 120], ["potter", "attack", 0.22, 120], ["potter", "attack", 0.72, 120],
		["labourer", "work", 0.57, 240], ["labourer", "chop", 0.55, 240], ["runner", "attack", 0.54, 240], ["vulture", "dive", 0.3, 215]])
	row.call(6.6, 3.0, [["chest_small", "idle", 0.0], ["chest_small", "open", 1.0], ["chest_large", "idle", 0.0], ["chest_large", "open", 1.0], ["chest_legend", "idle", 0.0], ["chest_legend", "open", 1.0]])
	if _have("boss"):
		_orc("boss", Vector3(-27, 0, -1), 160, "idle", 0.1)
		_orc("boss", Vector3(27, 0, -1), 200, "stomp", 0.42)
	focus = Vector2(0, -3.0)
	zoom = float(args.get("zoom", 40 if _have("boss") else 34))
	_camera()
	await _snap(args.orcs + "/models_orcs.png")
	focus = Vector2(float(args.get("x", 0)), float(args.get("z", 1.4)))
	zoom = 16
	_camera()
	await _snap(args.orcs + "/models_orcs_close.png")


func _clips() -> void:
	_earth()
	for kind in String(args.clips).split(","):
		var made := []
		var k := Look.kit(kind)
		var names: Array = k.clips.keys()
		var big: float = {tusker = 5.5, vulture = 4.2, drum = 4.5, chest_large = 3.6, chest_legend = 3.8, great_hall = 9.0, war_tent = 6.5, loot_pile = 6.0, hex_totem = 6.0, spike_tower = 6.0, boss = 12.0}.get(kind, 3.3)
		var cols := int(args.get("cols", 12 if big < 4 else 7))
		if args.has("only"):
			names = String(args.only).split(",")
		for r in names.size():
			for i in cols:
				var u := i / float(cols) if names[r] in k.info.get("loops", []) else i / float(cols - 1)
				made.append(_orc(kind, Vector3((i - (cols - 1) * 0.5) * big, 0, r * big * 1.0), float(args.get("turn", 235)), names[r], u))
		focus = Vector2(0, (names.size() - 1) * big * 0.5 - big * 0.2)
		cam.fov = 14                                        # a long lens: the same view of every column
		cam.far = 900
		zoom = maxf(cols * big * 1.8, names.size() * big * 3.9)
		_camera()
		await _snap("%s/clips_%s.png" % [args.to, kind])
		for s in made:
			s.queue_free()
