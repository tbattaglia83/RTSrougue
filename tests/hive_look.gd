extends Node3D
## Pictures of the hive in the real game: at rest, walking, dying, and a chest being opened.
##   res://tests/hive_look.tscn -- <out_dir> [stage]

var w: World
var c: Controls
var out := ""


func _frames(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _snap(name_: String, at: Vector2, zoom: float) -> void:
	c.focus = at
	c.zoom = zoom
	c._apply_camera()
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	Run.reset(1)
	Run.stage = int(args[1]) if args.size() > 1 else 1
	w = World.new()
	add_child(w)
	c = Controls.new()
	add_child(c)
	c.setup(w)
	c.process_mode = PROCESS_MODE_DISABLED
	await _frames(5.6)
	var great_hall: Entity
	for e in w.ents:
		if e.type == "great_hall":
			great_hall = e
	var nest := great_hall.pos
	for i in 4:
		w.spawn_unit(DB.PLAYER, "owl", great_hall.pos + Vector2.from_angle(i * TAU / 4 + 0.6) * 9).hp = 1e6
		w.ents[-1].give({k = "hold"})
	for e in w.ents:
		if e.type == "owl":
			e.st = e.st.duplicate()
			e.st.dmg = 0
	await _frames(1.0)
	await _snap("hive_base", great_hall.pos + Vector2(0, 2), 34.0)
	await _snap("hive_heart", great_hall.pos, 18.0)
	for i in 9:         # scouts light up the middle of the map
		w.spawn_unit(DB.PLAYER, "owl", Vector2(50 + i % 3 * 14, 50 + i / 3 * 14))
	await _frames(1.0)
	await _snap("land_a", Vector2(64, 66), 40.0)
	await _snap("land_b", Vector2(58, 60), 22.0)
	var at := World.START + Vector2(13, -9)
	var pack: Array = []
	var types := ["goblin", "potter", "tusker", "vulture", "labourer", "runner", "goblin", "goblin"]
	for i in types.size():
		var u := w.spawn_unit(DB.ENEMY, types[i], at + Vector2(-7 + i * 2.2, -2 + (i % 2) * 2.4))
		u.hp = 1e6
		u.facing = 2.6
		u.give({k = "move", p = u.pos + Vector2(-3, 9)})
		pack.append(u)
	w.spawn_unit(DB.PLAYER, "crossbow", at + Vector2(0, 7))
	await _frames(0.9)
	await _snap("walk_a", at, 20.0)
	await _frames(0.17)
	await _snap("walk_b", at, 20.0)
	for u in pack:
		w.kill(u, null)
	await _frames(0.25)
	await _snap("die_a", at + Vector2(-1, 2), 20.0)
	await _frames(0.9)
	await _snap("die_b", at + Vector2(-1, 2), 20.0)
	await _frames(2.6)
	await _snap("die_c", at + Vector2(-1, 2), 20.0)
	var chests := []
	var x := 0
	for t in ["small", "large", "legend"]:
		chests.append(w.add_chest(t, at + Vector2(-5 + x * 5, 0)))
		x += 1
	await _frames(1.0)
	await _snap("chest_a", at, 18.0)
	Run.gold = 9999
	for ch in chests:
		w.buy_chest(ch, w.mine("crossbow")[0])
	await _frames(0.45)
	await _snap("chest_b", at, 18.0)
	await _frames(0.9)
	await _snap("chest_c", at, 18.0)
	w.kill(great_hall, null)
	await _frames(0.35)
	await _snap("heart_dies", nest, 26.0)
	await _frames(1.0)
	await _snap("heart_dead", nest, 26.0)
	get_tree().quit()
