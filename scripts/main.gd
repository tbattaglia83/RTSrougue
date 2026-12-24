extends Node
## Menu, stage changes, and the end screen.

var world: World
var controls: Controls
var hud: Hud
var fade: ColorRect
var fade_label: Label
var menu: CanvasLayer
var menu_3d: Node3D


func _ready() -> void:
	add_child(Portraits.new())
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
	fade_label = UI.label("", 44, UI.TEXT, true)
	fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cc.add_child(fade_label)
	show_menu()


func _fade(to: float, time: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", to, time)
	await tw.finished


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
	await _fade(1.0, 0.3)
	Run.reset(diff)
	Sfx.music(true)
	await load_stage()


func load_stage() -> void:
	fade_label.text = "STAGE %d\n%s" % [Run.stage, Run.stage_data().name] if not Run.is_boss_stage() else "FINAL STAGE\n%s" % Run.stage_data().name
	clear_game()
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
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
	await get_tree().create_timer(0.9).timeout
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	controls.process_mode = Node.PROCESS_MODE_PAUSABLE
	await _fade(0.0, 0.5)
	fade_label.text = ""


func _next_stage() -> void:
	Run.stage += 1
	fade_label.text = ""
	await _fade(1.0, 0.5)
	load_stage()


func _run_over(won: bool) -> void:
	await get_tree().create_timer(2.6).timeout
	if not is_instance_valid(world):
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
	v.add_child(UI.label("THE HIVE IS DEAD" if won else "YOUR BASE HAS FALLEN", 44, UI.GOOD if won else UI.BAD, true))
	var t := int(Run.time)
	for line in ["Reached stage %d of 6: %s" % [Run.stage, Run.stage_data().name], "Time: %d:%02d" % [t / 60, t % 60], "Kills: %d" % Run.kills,
			"Chests you opened: %d" % Run.chests, "Chests the hive opened: %d" % Run.enemy_chests]:
		v.add_child(UI.label(line, 21, UI.TEXT))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var a := UI.button("New run", 22, UI.ORANGE, true)
	a.pressed.connect(func(): start_run(Run.difficulty))
	h.add_child(a)
	var b := UI.button("Menu", 22)
	b.pressed.connect(show_menu)
	h.add_child(b)


# --------------------------------------------------------------------- menu
func show_menu() -> void:
	clear_game()
	Sfx.music(true)
	_menu_scene()
	menu = CanvasLayer.new()
	add_child(menu)
	var r := Control.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(r)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	r.add_child(v)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.offset_left = 90
	v.add_child(UI.label("RTSROUGUE", 86, UI.TEXT, true))
	var sub := UI.label("Build a base. Break the hive. Lift off. Do it again.", 23, UI.GOLD)
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 18
	v.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	for i in 3:
		var b := UI.button("Play: %s" % DB.DIFFICULTY[i].name, 24, UI.ORANGE, i == 1)
		b.custom_minimum_size = Vector2(200, 58)
		b.pressed.connect(start_run.bind(i))
		row.add_child(b)
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 12
	v.add_child(gap2)
	var p := UI.panel(Color(0.04, 0.055, 0.09, 0.82))
	v.add_child(p)
	p.add_child(Hud.help_text())
	_fade(0.0, 0.5)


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
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, 50, 0)
	sun.light_color = Color("ffc9a0")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	menu_3d.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	g.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ground.gdshader")
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var img := noise.get_seamless_image(256, 256)
	img.generate_mipmaps()
	mat.set_shader_parameter("noise_tex", ImageTexture.create_from_image(img))
	for i in 3:
		mat.set_shader_parameter(["col_a", "col_b", "col_c"][i], DB.STAGES[0].ground[i])
	g.material_override = mat
	menu_3d.add_child(g)
	for m in [["core", 7, -3, 200], ["barracks", 14, -7, 190], ["turret", 3, 0.5, 170], ["trooper", 3.4, 3.6, 215], ["trooper", 5.2, 4.2, 200], ["trooper", 7, 4.4, 190],
			["mender", 6, 2.6, 200], ["crawler", 9.6, 3.6, 215], ["gunship", 11, 0, 210, 6.5], ["worker", 1, 2, 120], ["chest_legend", 0.4, 5.2, 200],
			["rock_a", -9, -14, 0], ["spire", 20, -16, 60], ["spire", -2, -18, 10], ["arch", 24, -8, 40], ["rock_b", 0, -9, 0]]:
		var n := Models.make(m[0])
		n.position = Vector3(m[1], m[4] if m.size() > 4 else 0.0, m[2])
		n.rotation_degrees.y = m[3]
		if m[0] in ["rock_a", "spire", "arch", "rock_b"]:
			n.scale = Vector3.ONE * 2.4
			Models.set_param(Models.meshes(n), &"tint", DB.STAGES[0].rock)
		menu_3d.add_child(n)
		var st := n.find_child("Struts", true, false)
		if st:
			st.visible = false
	var cam := Camera3D.new()
	cam.fov = 42
	menu_3d.add_child(cam)
	cam.look_at_from_position(Vector3(0.5, 5.0, 17.5), Vector3(3.4, 1.8, 0))
