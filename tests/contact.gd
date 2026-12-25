extends Node3D
## Contact sheets of the Blender models in game light. Usage, as for tests/shot.gd:
##   res://tests/contact.tscn -- <out_dir> <stage 1-6> <sheet>
## Sheets: army, base, units, hive, buildings, scenery, fx (moments in the real game), or a list of model names such as tusker,vulture

const SHEETS := {
	"army": ["villager", "crossbow", "friar", "wagon", "owl"],
	"base": ["keep", "barracks", "siege_yard", "cottage", "watchtower"],
	"units": ["villager", "crossbow", "friar", "wagon", "owl", "watchtower", "chest_small", "chest_large", "chest_legend"],
	"hive": ["goblin", "potter", "tusker", "vulture", "labourer", "runner", "spike_tower", "war_tent"],
	"buildings": ["keep", "barracks", "siege_yard", "cottage", "great_hall", "ore_a", "ore_b", "vent"],
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var stage: Dictionary = DB.STAGES[int(args[1]) - 1]
	var sheet: String = args[2]
	if sheet == "fx":
		await _game(args[0], int(args[1]))
		get_tree().quit()
		return
	var names: Array = SHEETS.get(sheet, Array(sheet.split(",")))
	if sheet == "scenery":
		names = []
		for x in ["rubble"] + stage.rocks + stage.props:
			if x not in names:
				names.append(x)
	Models.light(self, stage)
	var g := MeshInstance3D.new()
	g.mesh = PlaneMesh.new()
	g.mesh.size = Vector2(200, 200)
	g.material_override = Models.ground_material(stage)
	add_child(g)
	var at := Vector3.ZERO
	var tall := 0.0
	for i in names.size():
		var m := Models.make(names[i])
		add_child(m)
		var bb := AABB()
		for x: MeshInstance3D in Models.meshes(m):
			bb = bb.merge(m.global_transform.affine_inverse() * x.global_transform * x.get_aabb())
			if sheet == "scenery" and names[i] not in stage.props:
				Models.set_param([x], &"tint", stage.rock)
		var r := maxf(0.7, maxf(bb.size.x, bb.size.z) * 0.6)
		at.x += r
		m.position = at
		m.rotation.y = PI + 0.6
		at.x += r
		tall = maxf(tall, bb.size.y)
	var cam := Camera3D.new()
	cam.fov = 30
	add_child(cam)
	for shot in [["close", 0.5], ["top", 0.98]]:
		var dist: float = at.x * 0.95 + tall
		var mid := Vector3(at.x * 0.5, tall * 0.3, 0)
		cam.look_at_from_position(mid + Vector3(0, sin(shot[1]), cos(shot[1])) * dist, mid)
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], sheet.left(20), shot[0]])
	get_tree().quit()


## Real time runs at the pace of the drawing here, so slow software rendering is fine.
func _frames(w: World, seconds: float) -> void:
	for i in int(seconds * 30):
		w._physics_process(1.0 / 30)
		w._process(1.0 / 30)
		w.fx._process(1.0 / 30)


func _snap(path: String) -> void:
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path + ".png")


func _game(out: String, stage: int) -> void:
	seed(5)
	Run.reset(1)
	Run.stage = stage
	var w := World.new()
	add_child(w)
	w.process_mode = PROCESS_MODE_DISABLED
	var c := Controls.new()
	add_child(c)
	c.setup(w)
	c.process_mode = PROCESS_MODE_DISABLED
	c.focus = World.START
	c._apply_camera()
	_frames(w, 2.4)
	await _snap(out + "/fx_landing")
	_frames(w, 0.95)
	await _snap(out + "/fx_touchdown")
	_frames(w, 2.0)
	var at := World.START + Vector2(12, -9)
	var tank := w.spawn_unit(DB.PLAYER, "wagon", at)
	w.spawn_unit(DB.PLAYER, "wagon", at + Vector2(-4, 0))
	tank.facing = 0.6
	tank.toggle_siege()
	var runner := w.spawn_unit(DB.ENEMY, "runner", at + Vector2(6, 2))
	runner.facing = 2.5
	runner.hp = 1e6
	runner.give({k = "hold"})
	w.add_chest("small", at + Vector2(5, 6))
	w.add_chest("large", at + Vector2(9, 6))
	w.add_chest("legend", at + Vector2(13, 6))
	w.spawn_unit(DB.PLAYER, "crossbow", at + Vector2(8, 8))
	c.focus = at + Vector2(4, 1)
	c.zoom = 24.0
	c._apply_camera()
	_frames(w, 1.2)
	await _snap(out + "/fx_siege")
	w.fx.burst(Vector3(at.x - 7, 1, at.y + 6), Color("d64a9a"), 1.0, 7)
	w.fx.burst(Vector3(at.x - 2, 1, at.y + 7), Color("ffd27a"), 2.5, 6)
	w.fx.burst(Vector3(at.x + 5, 1, at.y - 3), Color("ff9a4a"), 3.2, 14)
	w.fx.dust(at + Vector2(0, 6), 2.0)
	_frames(w, 0.14)
	await _snap(out + "/fx_blast1")
	_frames(w, 0.3)
	await _snap(out + "/fx_blast2")
	for e in w.ents:
		if e.type == "great_hall":
			c.focus = e.pos + Vector2(0, 2)
			w.spawn_unit(DB.PLAYER, "owl", e.pos + Vector2(0, 10)).hp = 1e6
			w.spawn_unit(DB.PLAYER, "owl", e.pos + Vector2(-9, 0)).hp = 1e6
			break
	c.zoom = 34.0
	c._apply_camera()
	_frames(w, 0.5)
	await _snap(out + "/fx_hive")
	print("hive: draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		", triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	w.phase = World.Phase.CLEARED
	w.lift_off()
	c.focus = World.START
	c.zoom = 40.0
	c._apply_camera()
	_frames(w, 2.7)
	await _snap(out + "/fx_liftoff")
