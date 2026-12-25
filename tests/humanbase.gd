extends "res://tests/look.gd"
## The human buildings of tools/town.py as a village, in the game's camera and light (window needed):
##   tests/humanbase.tscn                       to look at, everything moving
##   tests/humanbase.tscn -- shots=C:/folder    models_humanbase.png (zoom 34), close_1..3.png (zoom 18),
##                                              shared.png (site, flying, ruins), moves.png (clips in steps)
## Also: far=1 shows the light versions, only=close_1 takes one picture

const TOWN := {      # place, turn in degrees, clip, seconds into it
	keep = [Vector2(0.4, -6.6), -8, "work", 0.35],
	barracks = [Vector2(-7.4, -5.6), 9, "work", 0.2],
	siege_yard = [Vector2(8.0, -6.0), -9, "work", 1.0],
	roost = [Vector2(-13.6, -6.6), 13, "idle", 0.9],
	smithy = [Vector2(-7.8, 1.2), 12, "work", 0.6],
	beacon = [Vector2(14.0, -6.6), -11, "idle", 1.4],
	cottage = [Vector2(7.6, 1.2), -10, "idle", 0.3],
	watchtower = [Vector2(-13.2, 1.8), 10, "idle", 0.2],
	catapult = [Vector2(12.8, 1.6), -12, "idle", 0.4],
}
var infos := {}
var stood: Array = []


func info(model: String) -> Dictionary:
	if not infos.has(model):
		infos[model] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/look/%s.json" % model))
	return infos[model]


func _there(model: String) -> bool:
	return FileAccess.file_exists("res://assets/look/%s.json" % model)


func place(model: String, at: Vector3, deg: float, clip := "idle", since := 0.0, size := 1.0) -> Node3D:
	if not _there(model):
		return null
	var k := Look.kit(model)
	var n: Node3D
	if k.clips.is_empty():
		n = _solid(model, at, 0, 1)
		if args.has("far"):
			n.mesh = k.far
	else:
		var s := Look.Soldier.new(k)
		add_child(s)
		for m: MeshInstance3D in [s.body, s.shade]:
			m.custom_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 18, 16))
		if clip == "work" and k.clips.has("work"):
			k.clips.work.y = absf(k.clips.work.y)              # look.gd does not read the clip table here
		s.play(clip if k.clips.has(clip) else "idle", now, 1.0, since)
		for m: MeshInstance3D in [s.body, s.shade]:
			m.set_instance_shader_parameter(&"swap_t", -9.0)
		s.set_detail(not args.has("far"))
		n = s
	n.position = at
	n.basis = Basis(Vector3.UP, deg_to_rad(180.0 + deg)).scaled(Vector3.ONE * info(model).scale * size)
	return n


func _rune_ring(at: Vector3, r: float) -> void:
	var ring := MeshInstance3D.new()
	ring.mesh = PlaneMesh.new()
	ring.mesh.size = Vector2.ONE * r * 2.0
	ring.material_override = ShaderMaterial.new()
	ring.material_override.shader = preload("res://shaders/runes.gdshader")
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.set_instance_shader_parameter(&"radius", r)
	ring.position = at + Vector3(0, 0.07, 0)
	ring.layers = 2
	add_child(ring)


func _land() -> void:
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(200, 200)
	g.material_override = Models.ground_material(MEADOW)
	add_child(g)
	for m in TOWN:
		var s: float = DB.BUILDINGS[m].size
		var p: Vector2 = TOWN[m][0]
		_dirt(Vector3(p.x, 0, p.y + 0.5), Vector2(s + 5.0, s + 3.5), 0.85)
	_dirt(Vector3(0, 0, 1.0), Vector2(38, 7), 0.7)
	for p in [[-19, -10, 1.0], [-20.5, -5.5, 1.25], [-22.5, -1.5, 1.05], [-12.5, -14, 0.95], [20, -9, 1.1], [22.5, -5, 0.95], [18.5, -13, 1.3], [5.5, -15.5, 1.1], [-5, -15.5, 1.2]]:
		_solid("pine", Vector3(p[0], -0.05, p[1]), dice.randf() * TAU, p[2] * 1.12)
	for p in [[-20.5, 5.5, 1.2], [21, 3.5, 1.1], [22.2, 4.3, 0.6], [5.0, 7.0, 0.9]]:
		_solid("rock", Vector3(p[0], -0.05, p[1]), dice.randf() * TAU, p[2])
	_plants(60000, 1500)


func _battle() -> void:
	for m in TOWN:
		var t: Array = TOWN[m]
		place(m, Vector3(t[0].x, 0, t[0].y), t[1], t[2], t[3])
	_rune_ring(Vector3(0.4, 0, -6.9), 4.3)
	for p in [[Vector2(-3.4, 0.6), Vector2(-3, 9)], [Vector2(-1.2, 1.4), Vector2(-1, 9)], [Vector2(1.0, 0.7), Vector2(1, 9)], [Vector2(3.2, 1.5), Vector2(3, 9)], [Vector2(-4.4, -2.8), Vector2(3, 0)]]:
		_man("footman", p[0], p[1], "walk" if p[0].y < 0 else "idle", dice.randf())


func _shots() -> void:
	focus = Vector2(0, -4.2)
	zoom = 34
	await _one(args.shots + "/models_humanbase.png")
	zoom = 18
	var i := 0
	for f in [Vector2(-10.6, -4.4), Vector2(0.4, -5.6), Vector2(10.6, -4.4)]:
		i += 1
		focus = f
		await _one(args.shots + "/close_%d.png" % i)
	# the shared pieces, out on the bare field
	var z := 60.0
	place("scaffold", Vector3(-10, 0, z), 8, "idle", 0.0, 0.9)
	place("scaffold", Vector3(-3.6, 0, z), -6, "idle", 0.8, 0.9)
	place("barracks", Vector3(-3.6, -1.3, z), -6)
	var up := place("clod", Vector3(4.0, 2.2, z), 0)
	if up:
		place("barracks", Vector3(4.0, 2.2, z), 0, "idle", 0.5)
	place("ruin_big", Vector3(10.2, 0, z), 5)
	place("ruin_small", Vector3(14.6, 0, z), 0)
	focus = Vector2(1.5, z - 0.5)
	await _one(args.shots + "/shared.png")
	# clips in six steps
	var row := 0
	for m in [["watchtower", "attack"], ["catapult", "attack"], ["roost", "idle"], ["beacon", "idle"], ["siege_yard", "work"], ["barracks", "work"], ["keep", "work"], ["smithy", "work"], ["cottage", "idle"]]:
		if not _there(m[0]):
			continue
		for s in 6:
			var k := Look.kit(m[0])
			var c: Vector2 = k.clips[m[1]]
			place(m[0], Vector3(-17.5 + (row % 2) * 19.5 + s * 3.1, 0, -60 + int(row / 2.0) * 6), 0, m[1], absf(c.y) / 30.0 * (s / 6.0 if m[1] != "attack" else [0.0, 0.06, 0.2, 0.3, 0.6, 0.9][s]), 0.62)
		row += 1
	focus = Vector2(0, -48)
	zoom = 34
	await _one(args.shots + "/moves.png")


func _one(path: String) -> void:
	if args.has("only") and not path.contains(args.only):
		return
	_camera()
	await _snap(path)
