extends Node
## Measures real frame rate in a window, with vsync off. Takes about a minute. Usage:
##   godot --audio-driver Dummy --path . res://tests/perf.tscn -- [fight|boss|all] [1600x900,3440x1440]
## fight: stage 5 with 120 units a side, kept at that number. boss: the Worldhive against 90 units.
## Prints for each scene and size: average fps, frame times in ms (average, and the slowest
## 5% and 1%), then where the time goes. "cpu" is the engine preparing the picture, "gpu" the
## graphics card drawing it. Other programs using the card make every number worse.

const WARM := 1.5
const MEASURE := 8.0
const SIDE := 120

var main: Node
var mix := {}
var at := Vector2.ZERO
var _refill_t := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if args.size() > 0 else "all"
	var sizes: PackedStringArray = (args[1] if args.size() > 1 else "1600x900,3440x1440").split(",")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	get_window().borderless = true
	get_window().set_flag(Window.FLAG_NO_FOCUS, true)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	Hud.settings_path = "user://perf.cfg"      # not the player's own graphics settings
	print(RenderingServer.get_video_adapter_name())
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	# sizes from small to large: Windows may keep the size of a window that covered the whole screen
	for s in sizes:
		for scene in ["fight", "boss"] if what == "all" else [what]:
			await _setup(scene)
			get_window().size = Vector2i(int(s.get_slice("x", 0)), int(s.get_slice("x", 1)))
			# PERF_AWAY=1 keeps the window off the screen, out of the way of whoever is using the PC
			get_window().position = Vector2i(9000, 9000) if OS.has_environment("PERF_AWAY") else DisplayServer.screen_get_position()
			await get_tree().create_timer(WARM).timeout
			await _measure(scene)
	get_tree().quit()


func _setup(scene: String) -> void:
	seed(5)
	Run.reset(1)
	Run.stage = 5 if scene == "fight" else 6
	await main.load_stage()
	var w: World = main.world
	for i in 6 * 30:
		w._physics_process(1.0 / 30)
	for t in ["barracks", "foundry", "habitat", "habitat", "turret", "turret", "turret"]:
		w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -6)))
	for id in ["hollow_rounds", "scope", "arc_coil", "cluster", "twin_barrels", "volatile"]:
		Run.add_item(id)
	at = World.START + Vector2(17, -13)
	if scene == "boss":
		w.ai.wake_boss()
		w.boss.pos = at + Vector2(7, -5)
		mix = {0: {trooper = 40, mender = 6, crawler = 8, gunship = 6}, 1: {skitter = 20, spitter = 10}}
	else:
		mix = {0: {trooper = 76, mender = 12, crawler = 18, gunship = 14}, 1: {skitter = 55, spitter = 30, brute = 20, wasp = 15}}
	_refill(w)
	main.controls.focus = at + Vector2(1, 1)
	main.controls.zoom = 44.0
	main.controls.select(main.controls.army())


## Replaces the dead, so that a slow and a fast computer measure the same crowd.
func _refill(w: World) -> void:
	var out := Vector2(1, -0.7).normalized()
	for team in 2:
		for t in mix[team]:
			for i in mix[team][t] - _near_count(w, team, t):
				var p := at + out * (9.0 if team == 1 else -5.0) + Vector2.from_angle(randf() * TAU) * randf_range(0, 8)
				w.spawn_unit(team, t, w.nearest_free(p)).give({k = "amove", p = at + out * 3.0})


func _near_count(w: World, team: int, type: String) -> int:
	return w.ents.filter(func(e): return e.team == team and e.type == type and e.pos.distance_to(at) < 26.0).size()


func _process(delta: float) -> void:
	var w: Variant = main.world if main else null
	_refill_t -= delta
	if mix.is_empty() or not is_instance_valid(w) or w.phase != World.Phase.PLAY or _refill_t > 0:
		return
	_refill_t = 0.5
	_refill(w)
	var core: Variant = w.main_core()
	if core:
		core.hp = core.max_hp


func _measure(scene: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	var ms: Array[float] = []
	var sum := {script = 0.0, step = 0.0, cpu = 0.0, gpu = 0.0, calls = 0.0, tris = 0.0, units = 0.0}
	var from := Time.get_ticks_usec()
	var last := from
	while last - from < MEASURE * 1e6:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
		sum.script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000
		sum.step += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000
		sum.cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		sum.gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		sum.calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum.tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		sum.units += main.world.ents.filter(func(e): return not e.is_building).size()
	var n := ms.size()
	var total := (last - from) / 1000.0
	ms.sort()
	print("%s %dx%d: %.0f fps | frame %.1f ms, slowest 5%% %.1f, slowest 1%% %.1f | process %.1f, 30 Hz step %.1f, cpu %.1f, gpu %.1f | %d units, %d draw calls, %dk triangles" % [
		scene, DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, n * 1000.0 / total, total / n, ms[int(n * 0.95)], ms[int(n * 0.99)],
		sum.script / n, sum.step / n, sum.cpu / n, sum.gpu / n, sum.units / n, sum.calls / n, sum.tris / n / 1000])
	if OS.has_environment("PERF_SHOT"):
		get_viewport().get_texture().get_image().save_png("%s/perf_%s_%d.png" % [OS.get_environment("PERF_SHOT"), scene, get_window().size.x])
