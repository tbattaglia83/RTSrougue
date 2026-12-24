extends Node
## Menu, stage changes, and the end screen.

signal stage_ready(world: World)  # a new stage is loaded, before its first step. Online: send Snapshot.full(world) now

var world: World
var controls: Controls
var hud: Hud
var fade: ColorRect
var fade_label: Label
var menu: CanvasLayer
var menu_3d: Node3D
var help: Control                # the controls list in the menu
var settings: Settings           # open over the menu, or null
var _job := 0                    # goes up on every screen change, so that older waiting code can tell it is stale
var _starting := false
var _fade_tw: Tween


## One of these while a stage loads.
const TIPS := [
	"Couriers carry the hive's money. Kill one and it is yours.",
	"The hive buys from the same chests as you. What you open, it can't.",
	"Destroy a Hoard and the hive loses its newest item.",
	"Each sale lowers the price for a while. Sell little and often.",
	"An Uplink shows you every chest within a wide circle.",
	"A Crawler in Siege Mode reaches further than any Spine.",
	"Shift queues orders: build here, then there, then back to the ore.",
	"The hive grows with every minute. Don't wait for the perfect army.",
	"Everything you built comes with you when you lift off.",
	"Point at any item to read what it does. Two of the same add up.",
]


func _ready() -> void:
	Settings.apply()
	add_child(Portraits.new())
	add_child(Coop.new(self))
	var top := CanvasLayer.new()
	top.layer = 50
	add_child(top)
	fade = ColorRect.new()
	fade.color = Color(0.01, 0.015, 0.03)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fade)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.add_child(cc)
	fade_label = UI.label("", 24, UI.DIM, true)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cc.add_child(fade_label)
	show_menu()


func _fade(to: float, time: float) -> void:
	if _fade_tw:
		_fade_tw.kill()
	_fade_tw = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)     # a guest can join a paused game
	_fade_tw.tween_property(fade, "modulate:a", to, time)
	await _fade_tw.finished


func clear_game() -> void:
	for n in [hud, controls, world, menu, menu_3d]:
		if is_instance_valid(n):
			n.queue_free()
	hud = null
	controls = null
	world = null
	menu = null
	menu_3d = null


func start_run(diff: int) -> void:
	if _starting:
		return
	_starting = true
	_job += 1
	var job := _job
	await _fade(1.0, 0.3)
	if job != _job:
		return
	Run.reset(diff)
	Sfx.music(true)
	await load_stage()


## Online guest: show the stage in these bytes (from Snapshot.full), whatever is on screen now.
## False if they don't fit this version of the game.
func join_stage(full: PackedByteArray) -> bool:
	if Snapshot.stage_of(full) == 0:
		return false
	_starting = true
	_job += 1
	var job := _job
	get_tree().paused = false
	await _fade(1.0, 0.3)
	if job == _job:
		Sfx.music(true)
		await load_stage(full)
	return true


## With `full`, a guest's copy of the host's stage instead of a new one.
func load_stage(full := PackedByteArray()) -> void:
	_job += 1
	var job := _job
	if not full.is_empty():
		Run.stage = Snapshot.stage_of(full)
	fade_label.text = "Tip\n" + TIPS[randi() % TIPS.size()]     # the title comes with the landing, see StageShow
	clear_game()
	await get_tree().process_frame
	await get_tree().process_frame
	if job != _job:
		return
	world = World.new() if full.is_empty() else World.guest(full)
	add_child(world)
	controls = Controls.new()
	add_child(controls)
	controls.setup(world)
	hud = Hud.new()
	add_child(hud)
	hud.setup(world, controls)
	hud.quit_to_menu.connect(show_menu)
	world.stage_done.connect(_next_stage)
	world.run_over.connect(_run_over)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	stage_ready.emit(world)
	await get_tree().create_timer(0.9).timeout
	if job != _job:
		return
	_starting = false
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	controls.process_mode = Node.PROCESS_MODE_PAUSABLE
	await _fade(0.0, 0.5)
	if job == _job:
		fade_label.text = ""


func _next_stage() -> void:
	if world.puppet:
		fade_label.text = "Waiting for the host"     # join_stage() comes next
		_fade(1.0, 0.5)
		return
	Run.stage += 1
	fade_label.text = ""
	var job := _job
	await _fade(1.0, 0.5)
	if job == _job:
		load_stage()


func _run_over(won: bool) -> void:
	var job := _job
	await get_tree().create_timer(2.6, false).timeout
	if job != _job or not is_instance_valid(world):
		return
	var layer := CanvasLayer.new()
	layer.layer = 20
	hud.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.015, 0.03, 0.78)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(cc)
	var p := UI.panel(UI.BG, UI.GOOD if won else UI.BAD, 2, 16, 34)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(UI.label("The Worldhive is dead" if won else "Your base has fallen", 44, UI.GOOD if won else UI.BAD, true))
	v.add_child(UI.label("%s, stage %d of 6, on %s" % [Run.stage_data().name, Run.stage, Run.diff().name], 21, UI.TEXT))
	v.add_child(_space(4))
	v.add_child(Summary.make(hud))
	if not won:
		var tip := UI.label("Next time: " + Summary.advice(world), 18, UI.GOLD)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size.x = 640
		v.add_child(tip)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var a := UI.button("New run", 22, UI.ORANGE, true)
	a.pressed.connect(func(): start_run(Run.difficulty))
	if world.puppet:
		a.disabled = true
		a.text = "The host starts the next run"
	h.add_child(a)
	var b := UI.button("Menu", 22)
	b.pressed.connect(show_menu)
	h.add_child(b)


# --------------------------------------------------------------------- menu
func open_lobby(message := "") -> void:
	var l := Lobby.new()
	l.message = message
	menu.add_child(l)


func show_menu() -> void:
	Net.leave()
	_job += 1
	_starting = false
	clear_game()
	fade_label.text = ""
	Sfx.music(true)
	_menu_scene()
	menu = CanvasLayer.new()
	add_child(menu)
	var r := Control.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(r)
	# a dark edge on the left keeps the text readable over the scene
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.width = 512
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(0.02, 0.015, 0.04, 0.85))
	gt.gradient.set_color(1, Color(0.02, 0.015, 0.04, 0.0))
	shade.texture = gt
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 860
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	r.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_left = 90
	v.add_child(UI.label("RTSRougue", 86, UI.TEXT, true))
	v.add_child(UI.label("Build a base. Break the hive. Lift off. Do it again.", 23, UI.GOLD))
	v.add_child(_space(22))
	for i in 3:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		v.add_child(row)
		var b := UI.button("Play: %s" % DB.DIFFICULTY[i].name, 24, UI.ORANGE, i == 1)
		b.custom_minimum_size = Vector2(250, 58)
		b.pressed.connect(start_run.bind(i))
		row.add_child(b)
		row.add_child(UI.label(["A weaker hive that grows slowly", "The way it's meant to be played", "A tougher hive that grows fast"][i], 17, UI.DIM))
	if Net.available():
		var f := UI.button("Play with friends", 24, UI.GOLD)
		f.custom_minimum_size = Vector2(250, 58)
		f.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		f.pressed.connect(open_lobby)
		v.add_child(f)
	v.add_child(_space(14))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	v.add_child(row2)
	var k := UI.button("Controls", 19, UI.LINE)
	k.custom_minimum_size = Vector2(120, 46)
	k.pressed.connect(func(): help.visible = not help.visible)
	row2.add_child(k)
	var m := UI.button("Sound: off" if Sfx.muted else "Sound: on", 19, UI.LINE)
	m.custom_minimum_size = Vector2(120, 46)
	m.pressed.connect(func(): Sfx.toggle_mute(); m.text = "Sound: off" if Sfx.muted else "Sound: on")
	row2.add_child(m)
	var st := UI.button("Settings", 19, UI.LINE)
	st.custom_minimum_size = Vector2(120, 46)
	st.pressed.connect(func(): if not is_instance_valid(settings): settings = Settings.open(r))
	row2.add_child(st)
	var q := UI.button("Quit", 19, UI.LINE)
	q.custom_minimum_size = Vector2(120, 46)
	q.pressed.connect(func(): get_tree().quit())
	row2.add_child(q)
	help = UI.panel(Color(0.04, 0.055, 0.09, 0.95), UI.ORANGE, 1, 14, 24)
	help.visible = false
	r.add_child(help)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 12)
	help.add_child(hv)
	hv.add_child(UI.label("Controls", 28, UI.TEXT, true))
	hv.add_child(Hud.help_text())
	var close := UI.button("Close", 19, UI.ORANGE)
	close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func(): help.visible = false)
	hv.add_child(close)
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help.grow_vertical = Control.GROW_DIRECTION_BOTH
	help.offset_right = -60
	help.offset_left = -60
	_fade(0.0, 0.5)


func _space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.pressed and not ev.echo and ev.keycode == KEY_F11 and is_instance_valid(menu):     # in the game, Hud does it
		Settings.change("fullscreen", not Settings.value("fullscreen"))
	if ev.pressed and ev.keycode == KEY_ESCAPE and is_instance_valid(settings) and is_instance_valid(menu):
		settings.close()
	elif ev.pressed and ev.keycode == KEY_ESCAPE and is_instance_valid(menu) and help.visible:
		help.visible = false


func _menu_scene() -> void:
	if DisplayServer.get_name() == "headless":
		return
	menu_3d = Node3D.new()
	add_child(menu_3d)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1a1420")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8d86a8")
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color("2a1c2c")
	env.fog_density = 0.018
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	menu_3d.add_child(we)
	Models.smooth_edges(get_viewport())
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 290, 0)
	sun.light_color = Color("ffc9a0")
	sun.light_energy = 2.6 if Models.fancy() else 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	menu_3d.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	g.mesh = pm
	g.material_override = Models.ground_material(DB.STAGES[0])
	menu_3d.add_child(g)
	for m in [["core", 7, -3, 200], ["barracks", 14, -7, 190], ["turret", 3, 0.5, 170], ["trooper", 3.4, 3.6, 215], ["trooper", 5.2, 4.2, 200], ["trooper", 7, 4.4, 190],
			["mender", 6, 2.6, 200], ["crawler", 9.6, 3.6, 215], ["gunship", 11, 0, 210, 6.5], ["worker", 7.6, 7.0, 235], ["chest_legend", 1.3, 6.2, 195],
			["rock_a", -9, -14, 0], ["spire", 20, -16, 60], ["spire", -2, -18, 10], ["arch", 24, -8, 40], ["rock_b", 0, -9, 0]]:
		var n := Models.make(m[0])
		n.position = Vector3(m[1], m[4] if m.size() > 4 else 0.0, m[2])
		n.rotation_degrees.y = m[3]
		if m[0] in ["rock_a", "spire", "arch", "rock_b"]:
			n.scale = Vector3.ONE * 2.4
			Models.set_param(Models.meshes(n), &"tint", DB.STAGES[0].rock)
			for mesh in Models.meshes(n):     # rocks have no armour plates
				mesh.material_override = mesh.material_override.duplicate()
				mesh.material_override.set_shader_parameter(&"seams", 0.0)
		menu_3d.add_child(n)
		var st := n.find_child("Struts", true, false)
		if st:
			st.visible = false
	var cam := Camera3D.new()
	cam.fov = 42
	menu_3d.add_child(cam)
	cam.look_at_from_position(Vector3(0.5, 5.0, 17.5), Vector3(3.4, 1.8, 0))
