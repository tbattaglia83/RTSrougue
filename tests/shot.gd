extends Node
## Takes screenshots of the real game. Usage:
## xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --audio-driver Dummy \
##   res://tests/shot.tscn -- <out_dir> <scenario> [stage]
## Scenarios: menu, start, battle, boss.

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
	else:
		for t in ["barracks", "foundry", "habitat", "turret", "turret"]:
			w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -6)))
		var at := World.START + Vector2(16, -12)
		for t in {trooper = 14, mender = 3, crawler = 3, gunship = 2}:
			for i in {trooper = 14, mender = 3, crawler = 3, gunship = 2}[t]:
				w.spawn_unit(0, t, w.nearest_free(at + Vector2.from_angle(randf() * TAU) * randf_range(0, 6)))
		for id in ["hollow_rounds", "scope", "arc_coil", "orbital", "hollow_rounds", "capacitor", "servo_boots"]:
			Run.add_item(id)
		Run.add_item("chitin", true)
		Run.add_item("fury", true)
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
