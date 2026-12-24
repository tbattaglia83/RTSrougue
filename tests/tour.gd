extends "res://tests/autoplay.gd"
## The bot plays stage 1 in the real game, interface and all, and pictures are taken the whole way:
## every 20 s and whenever something important happens. The camera goes where a player would look.
## godot --audio-driver Dummy --fixed-fps 30 --disable-vsync --position 9000,9000 --resolution 1920x1080 \
##   res://tests/tour.tscn -- out=C:/shots [seed=1] [gap=20] [lose=1]
## lose=1: the base falls after 100 s instead, to see the end of a lost run.

const SETTLE := 0.5

var main: Node
var out := "C:/shots"
var gap := 20.0
var lose := false
var n_shot := 0
var due: Array = []            # [seconds left, name]
var look := World.START
var look_t := 0.0              # stay on `look` for this long
var zoom := 34.0
var firsts := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		match kv[0]:
			"out": out = kv[1]
			"gap": gap = float(kv[1])
			"lose": lose = kv[1] == "1"
			_:
				if opt.has(kv[0]):
					opt[kv[0]] = float(kv[1])
	DirAccess.make_dir_recursive_absolute(out)
	get_window().set_flag(Window.FLAG_NO_FOCUS, true)
	seed(int(opt.seed))
	Hud.settings_path = "user://tour.cfg"       # not the player's own settings
	DirAccess.remove_absolute(Hud.settings_path)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(1.5)
	await _snap("menu")
	var s := Settings.open(main.menu.get_child(0))
	await _wait(0.2)
	await _snap("settings")
	s.close()
	main.start_run(int(opt.diff))
	await main.stage_ready
	seed(int(opt.seed))
	await _wait(0.5)
	await _snap("title")
	await _play_stage()
	if result == "next":
		await main.stage_ready
		for i in 9:
			await _wait(0.9)
			await _snap("stage2")
	else:
		for i in 4:
			await _wait(1.3)
			await _snap("end")
	print("TOUR %s, %d pictures" % [result, n_shot])
	get_tree().quit()


## Uploads pile up when nothing is drawn at all, so one frame in ten is.
func _process(_delta: float) -> void:
	if get_viewport().disable_3d:
		RenderingServer.render_loop_enabled = Engine.get_process_frames() % 10 == 0


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## The world isn't drawn between pictures: a busy graphics card would make a stage take ten minutes.
func _snap(what: String) -> void:
	RenderingServer.render_loop_enabled = true
	get_viewport().disable_3d = false
	for i in 3:
		await RenderingServer.frame_post_draw
	n_shot += 1
	var t: float = main.world.time if is_instance_valid(main.world) else 0.0
	get_viewport().get_texture().get_image().save_png("%s/%03d_%03d_%s.png" % [out, n_shot, t, what])
	get_viewport().disable_3d = true


func _soon(what: String, sec := SETTLE) -> void:
	due.append([sec, what])


## The first time something happens it gets a series of pictures, later only one.
func _event(what: String, times := [SETTLE]) -> void:
	if firsts.has(what):
		_soon(what)
		return
	firsts[what] = true
	for t in times:
		_soon("first_" + what, t)


func _go(at: Vector2, sec: float, z := 30.0) -> void:
	look = at
	look_t = sec
	zoom = z


func _play_stage() -> void:
	w = main.world
	result = ""
	w.stage_done.connect(func(): result = "next")
	w.run_over.connect(func(won): result = "won" if won else "lost")
	w.item_found.connect(func(_id, enemy): _event("hive_item" if enemy else "item", [0.1, 0.6, 1.4, 2.5]))
	w.cleared.connect(func(): _event("cleared", [0.3, 1.2, 2.5, 4.0]))
	w.message.connect(func(t, _c):
		print("  [%s] %s" % [_clock(w.time), t])
		if t.begins_with("The hive is attacking"):
			_event("attack", [0.3, 1.5, 3.0])
			for i in 5:
				get_tree().create_timer(1.0 + 3.0 * i).timeout.connect(func():
					print("    on the move: ", w.ents.filter(func(e): return e.team == DB.ENEMY and not e.is_building and e.moving and e.d.get("cost", 0) > 0).map(func(e): return Vector2i(e.pos)), " arrow ", main.hud.incoming()))
		elif t.contains("under attack"):
			_go(w.under_attack_pos, 5.0)
			_event("under_attack", [0.6, 1.8])
		elif t.contains("Courier"):
			_event("courier", [0.6, 2.0])
		elif t.contains("ready"):
			_event("ready", [0.3])
		elif t.contains("destroyed"):
			_event("destroyed", [0.15, 0.8])
	)
	# the bot talks to the world directly, so tell the first steps what a player would have done
	get_tree().create_timer(9.0).timeout.connect(main.hud.step_done.bind("mine"))
	var n := 0
	var next := gap
	var money := 0
	var left := 0
	while result == "":
		await get_tree().physics_frame
		n += 1
		var dt := 1.0 / 30
		if n % int(opt.think) == 0:
			_count_losses()
			if w.phase == World.Phase.PLAY:
				_think()
			elif w.phase == World.Phase.CLEARED:
				left += 1
				if left > 16:
					_leave(left * 0.5)
			_direct()
		if w.phase == World.Phase.LANDING and n % 18 == 5:
			await _snap("landing")
		if w.phase == World.Phase.LIFTOFF and n % 24 == 5:
			await _snap("liftoff")
		if n == 1300:       # what a button says when the pointer rests on it
			main.controls.select(w.mine("worker").slice(0, 1))
			_go(World.START, 3.0)
			await _wait(0.4)
			main.hud._slots[2].mouse_entered.emit()
			await _wait(0.2)
			await _snap("tooltip")
			main.hud._drop_tip()
		if lose and w.time > 100 and w.phase == World.Phase.PLAY:
			w.hit(w.main_core(), 1e6, null)
		if Run.credits > money and is_instance_valid(main.hud):
			main.hud.step_done("sell")
		money = Run.credits
		look_t -= dt
		var c: Controls = main.controls
		if w.phase in [World.Phase.PLAY, World.Phase.CLEARED]:
			c.focus = c.focus.lerp(look, 0.08)
			c.zoom = lerpf(c.zoom, zoom, 0.05)
		if w.time > next:
			next += gap
			_soon("time", 0.0)
		for d in due.duplicate():
			d[0] -= dt
			if d[0] <= 0:
				due.erase(d)
				await _snap(d[1])


## Where a player would look now, and what they would have selected.
func _direct() -> void:
	var c: Controls = main.controls
	for ch in buys:
		if is_instance_valid(ch) and Entity.ok(buys[ch]) and buys[ch].pos.distance_to(ch.pos) < 7.0:
			_go(ch.pos, 4.0, 26.0)
	if look_t > 0 or w.phase != World.Phase.PLAY:
		return
	var men := army()
	if mode in ["push", "defend"] and not men.is_empty():
		_go(_centre(men), 2.0, 32.0)
		if c.sel.is_empty() or c.sel[0].is_building or c.sel[0].is_worker():
			c.select(men)
	else:
		_go(World.START + Vector2(5, -3), 2.0, 34.0)
		var bs := w.mine("barracks") if w.has_ready("barracks") and int(w.time / 12) % 2 else w.mine("worker").slice(0, 1) if int(w.time / 6) % 2 else w.mine("core")
		if c.sel != bs:
			c.select(bs)
