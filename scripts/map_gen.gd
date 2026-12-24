class_name MapGen
extends RefCounted
## Builds a random stage. The landing zone is laid out the same way every time,
## so the player's base always fits when it comes back down.

const SLOTS := [Vector2(101, 27), Vector2(100, 78), Vector2(50, 26)]

var w: World
var hearts: Array = []
var spots: Array = []        # expansions with resources


func build(world: World) -> void:
	w = world
	for i in World.SIZE:
		for e in 4:
			for c in [Vector2i(i, e), Vector2i(i, World.SIZE - 1 - e), Vector2i(e, i), Vector2i(World.SIZE - 1 - e, i)]:
				w.grid.set_point_solid(c, true)
	_scenery_base()
	_resources(World.START, Vector2(-1, 0.55).angle(), 8, 2, 1100)
	var slots := SLOTS.duplicate()
	slots.shuffle()
	var data := w.stage
	for i in data.hearts:
		hearts.append(slots[i] + Vector2(randi_range(-3, 3), randi_range(-3, 3)) + Vector2(0.5, 0.5))
	for p in [Vector2(28, 58), Vector2(68, 100), Vector2(66, 62)]:
		var q: Vector2 = p + Vector2(randf_range(-5, 5), randf_range(-5, 5))
		spots.append(q)
	for h in hearts:
		_resources(h, (h - Vector2(64, 64)).angle(), 7, 1, 900)
	for s in spots:
		_resources(s, randf() * TAU, 5, 1, 700)
	_obstacles()
	for h in hearts:
		w.place_building(DB.ENEMY, "heart", h)
	_hive()
	_chests()
	w.ai.start()


## Ore in an arc around `at`, with flux vents at the ends.
func _resources(at: Vector2, dir: float, ore: int, flux: int, amount: int) -> void:
	for i in ore + flux:
		var k := (float(i) / (ore + flux - 1)) - 0.5
		var kind := "flux" if (flux >= 1 and i == 0) or (flux >= 2 and i == ore + flux - 1) else "ore"
		var p := at + Vector2.from_angle(dir + k * 2.7) * (9.0 + (i % 2) * 1.1)
		p = p.floor() + Vector2(0.5, 0.5)
		if w.solid(p):
			continue
		var n := ResourceNode.new()
		w.add_child(n)
		n.setup(w, kind, p, amount * (2 if kind == "flux" else 1))
		w.nodes.append(n)
		w.block_disc(p, 0.95)
		for c in w._disc(p, 3.0):
			w.blocked_build[c] = true


func _far_from_important(p: Vector2, r: float) -> bool:
	if p.distance_to(World.START) < 21.0 + r:
		return false
	for h in hearts:
		if p.distance_to(h) < 14.0 + r:
			return false
	for s in spots:
		if p.distance_to(s) < 11.5 + r:
			return false
	return true


func _obstacles() -> void:
	var placed: Array = []
	for tries in 600:
		if placed.size() >= 34:
			break
		var p := Vector2(randf_range(8, 120), randf_range(8, 120))
		var r := randf_range(2.2, 4.6)
		if not _far_from_important(p, r):
			continue
		if placed.any(func(o): return o.p.distance_to(p) < o.r + r + 3.2):
			continue
		placed.append({p = p, r = r})
		w.block_disc(p, r)
	# every important place must be reachable; open up anything that is not
	for goal in hearts + spots:
		while w.grid.get_point_path(Vector2i(World.START + Vector2(0, 5)), Vector2i(goal)).is_empty() and not placed.is_empty():
			var o: Dictionary = placed.pop_back()
			for c in w._disc(o.p, o.r):
				w.grid.set_point_solid(c, false)
	for o in placed:
		_rock_cluster(o.p, o.r)
	# seal pockets nobody can walk to
	var seen := {}
	var open: Array = [Vector2i(World.START + Vector2(0, 5))]
	seen[open[0]] = true
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for dv in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var q: Vector2i = c + dv
			if w.grid.is_in_boundsv(q) and not seen.has(q) and not w.grid.is_point_solid(q):
				seen[q] = true
				open.append(q)
	for x in World.SIZE:
		for y in World.SIZE:
			var c := Vector2i(x, y)
			if not seen.has(c) and not w.grid.is_point_solid(c):
				w.grid.set_point_solid(c, true)


func _hive() -> void:
	var data := w.stage
	if data.hearts == 0:
		return
	for i in data.pits:
		var h: Vector2 = hearts[i % hearts.size()]
		var p := w.find_spot("spawner", h + Vector2.from_angle((World.START - h).angle() + randf_range(-1.5, 1.5)) * randf_range(7, 9), 14, DB.ENEMY)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, "spawner", p)
	for i in data.spines:
		var h: Vector2 = hearts[i % hearts.size()]
		var a := (World.START - h).angle() + randf_range(-1.1, 1.1)
		var p := w.find_spot("spine", h + Vector2.from_angle(a) * randf_range(10, 13), 12, DB.ENEMY)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, "spine", p)
	for h in w.ai.buildings("heart"):
		for i in maxi(1, data.gatherers / data.hearts):
			w.ai.spawn_gatherer(h)
	var left: int = data.start
	while left > 0:
		var t := w.ai.pick_type()
		left -= DB.UNITS[t].cost
		var h: Vector2 = hearts.pick_random()
		w.spawn_unit(DB.ENEMY, t, w.nearest_free(h + Vector2.from_angle(randf() * TAU) * randf_range(5, 11)))


func _chests() -> void:
	var data := w.stage
	var taken: Array = []
	var tiers := ["small", "large", "legend"]
	for ti in 3:
		for i in data.chests[ti]:
			for tries in 80:
				var p := Vector2(randf_range(9, 119), randf_range(9, 119))
				var ds := p.distance_to(World.START)
				# two small chests are always close to home
				if ti == 0 and i < 2:
					p = World.START + Vector2.from_angle(randf_range(-1.7, 0.4)) * randf_range(13, 22)
				elif ds < 24.0 + ti * 10.0:
					continue
				if w.solid(p) or taken.any(func(q): return q.distance_to(p) < 9.0):
					continue
				if w._disc(p, 1.8).any(func(c): return w.grid.is_point_solid(c)):
					continue
				taken.append(p)
				w.add_chest(tiers[ti], p)
				if ti > 0 and data.hearts > 0:
					# better chests are guarded
					for g in ti + 1 + int(Run.stage / 2.0):
						w.spawn_unit(DB.ENEMY, "spitter" if g % 3 == 2 else "skitter", w.nearest_free(p + Vector2.from_angle(randf() * TAU) * 2.5))
				break


# -------------------------------------------------------------------- scenery
func _scenery_base() -> void:
	if not w.fx.enabled:
		return
	var data := w.stage
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.light_color = data.sun
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 95.0
	sun.shadow_bias = 0.06
	w.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = data.sky.darkened(0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = data.sky.lerp(Color.WHITE, 0.45)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)

	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(230, 230)
	g.mesh = pm
	g.position = Vector3(64, 0, 64)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ground.gdshader")
	var noise := FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var img := noise.get_seamless_image(256, 256)
	img.generate_mipmaps()
	mat.set_shader_parameter("noise_tex", ImageTexture.create_from_image(img))
	for i in 3:
		mat.set_shader_parameter(["col_a", "col_b", "col_c"][i], data.ground[i])
	g.material_override = mat
	w.ground_mat = mat
	w.add_child(g)

	# border wall
	for i in 60:
		var k := i / 60.0 * 4.0
		var side := int(k)
		var t := (k - side) * 128.0
		var p: Vector2 = [Vector2(t, 0), Vector2(128, t), Vector2(128 - t, 128), Vector2(0, 128 - t)][side]
		_prop(["rock_a", "rock_b", "spire", "rock_a"].pick_random(), p + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)), randf_range(1.9, 3.0), data.rock)
	for i in 150:
		var p := Vector2(randf_range(5, 123), randf_range(5, 123))
		if p.distance_to(World.START) > 12:
			_prop("plant", p, randf_range(0.6, 1.3), data.plant)


func _prop(model: String, p: Vector2, scale: float, tint: Color) -> void:
	if not w.fx.enabled:
		return
	var m := Models.make(model)
	m.position = Vector3(p.x, -0.1, p.y)
	m.rotation.y = randf() * TAU
	m.scale = Vector3(scale, scale * randf_range(0.85, 1.25), scale)
	Models.set_param(Models.meshes(m), &"tint", tint)
	if model == "plant":
		for x in Models.meshes(m):
			x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.add_child(m)


func _rock_cluster(p: Vector2, r: float) -> void:
	var main: String = ["rock_a", "rock_b", "spire", "arch", "rock_a"].pick_random()
	_prop(main, p, r * (0.62 if main != "arch" else 0.55), w.stage.rock)
	var n := int(r * 1.8)
	for i in n:
		var q := p + Vector2.from_angle(TAU * i / n + randf() * 0.4) * r * randf_range(0.6, 0.8)
		_prop(["rock_a", "rock_b", "rock_a", "spire"].pick_random(), q, r * randf_range(0.2, 0.36), w.stage.rock)
