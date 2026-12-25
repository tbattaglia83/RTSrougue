class_name Settings
extends PanelContainer
## The player's own settings: the panel (menu and pause), and the file they are kept in.
## Nothing here changes the game for anyone else.

signal closed

const DEFAULTS := {quality = 2, master = 0.8, effects = 0.9, music = 0.7, fullscreen = true, edge = true, hints = true, map = 1}
const QUALITY := ["Low", "Medium", "High"]
const MAP := ["Small", "Medium", "Large"]

static var values := DEFAULTS.duplicate()
static var _seen := ""             # the file `values` came from


static func value(key: String) -> Variant:
	if _seen != Hud.settings_path:
		_seen = Hud.settings_path
		var f := ConfigFile.new()
		f.load(_seen)
		for k in DEFAULTS:
			var v: Variant = f.get_value("settings", k, DEFAULTS[k])
			values[k] = v if typeof(v) == typeof(DEFAULTS[k]) else DEFAULTS[k]
	return values[key]


static func change(key: String, v: Variant) -> void:
	value(key)
	values[key] = v
	var f := ConfigFile.new()
	f.load(Hud.settings_path)
	f.set_value("settings", key, v)
	f.save(Hud.settings_path)
	apply(key)


## Is this someone playing? Tests, and a game started with "-- windowed", must not take over the screen or the mouse.
static func owns_screen() -> bool:
	var scene := (Engine.get_main_loop() as SceneTree).current_scene
	return DisplayServer.get_name() != "headless" and scene != null and scene.scene_file_path == "res://scenes/main.tscn" and not "windowed" in OS.get_cmdline_user_args()


## Puts one setting to work, or all of them.
static func apply(key := "") -> void:
	if key in ["", "master", "effects", "music"]:
		for bus in [["Master", "master"], ["Effects", "effects"], ["Music", "music"]]:
			AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus[0]), value(bus[1]))
	if key == "fullscreen" or (key == "" and value("fullscreen")):
		if owns_screen():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if value("fullscreen") else DisplayServer.WINDOW_MODE_MAXIMIZED)
	if key in ["", "quality"]:
		var tree := Engine.get_main_loop() as SceneTree
		tree.call_group("stage_light", "set_quality", value("quality"))
		Look.outline(value("quality") > 0)
	if key == "map":
		(Engine.get_main_loop() as SceneTree).call_group("hud", "fit_map")


func _init() -> void:
	add_theme_stylebox_override("panel", UI.box("panel"))
	process_mode = Node.PROCESS_MODE_ALWAYS
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)
	v.add_child(UI.label("Settings", 36, UI.GOLD, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	for s in [["quality", QUALITY, "Graphics", "Lower it if the game stutters in big fights"], ["map", MAP, "Map", "How big the map at the bottom left is"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var picks := []
		for i in 3:
			var b := UI.button(s[1][i], 18)
			b.custom_minimum_size.x = 96
			picks.append(b)
			row.add_child(b)
			b.pressed.connect(func(): change(s[0], i); _mark(picks, s[0]))
		_mark(picks, s[0])
		_line(grid, s[2], s[3], row)
	for s in [["master", "Volume", ""], ["effects", "Effects", ""], ["music", "Music", ""]]:
		var bar := HSlider.new()
		bar.custom_minimum_size = Vector2(304, 28)
		bar.max_value = 1.0
		bar.step = 0.05
		bar.value = value(s[0])
		bar.focus_mode = Control.FOCUS_NONE
		var line := UI.box("bar", 0)
		line.content_margin_top = 8
		line.content_margin_bottom = 8
		var full := UI.box("fill", 0)
		full.tint = Color("e8a020")
		full.inset = Vector4(4, 4, 0, 4)
		bar.add_theme_stylebox_override("slider", line)
		bar.add_theme_stylebox_override("grabber_area", full)
		bar.add_theme_stylebox_override("grabber_area_highlight", full)
		for g in ["grabber", "grabber_highlight", "grabber_disabled"]:
			bar.add_theme_icon_override(g, UI.art("knob"))
		bar.value_changed.connect(func(x): change(s[0], x); if s[0] != "music": Sfx.play("click"))
		_line(grid, s[1], s[2], bar)
	for s in [["fullscreen", "Full screen", "F11"], ["edge", "Scroll at the screen edge", "The arrow keys always work"], ["hints", "Hints while playing", "Idle Villagers, no supply left, chests you can pay for"]]:
		var b := UI.button("", 18)
		b.custom_minimum_size.x = 96
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.text = "On" if value(s[0]) else "Off"
		b.pressed.connect(func(): change(s[0], not value(s[0])); b.text = "On" if value(s[0]) else "Off"; Sfx.play("click"))
		_line(grid, s[1], s[2], b)
	var done := UI.button("Done", 21, "blue")
	done.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	done.pressed.connect(close)
	v.add_child(done)


func close() -> void:
	closed.emit()
	get_parent().queue_free()


## In the middle of `over`, above everything there.
static func open(over: Control) -> Settings:
	var dim := ColorRect.new()
	dim.color = UI.SHADE
	over.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var s := Settings.new()
	dim.add_child(s)
	s.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	s.grow_horizontal = Control.GROW_DIRECTION_BOTH
	s.grow_vertical = Control.GROW_DIRECTION_BOTH
	return s


func _mark(picks: Array, key: String) -> void:
	for i in picks.size():
		var on: bool = i == value(key)
		UI.dress(picks[i], "blue" if on else "wood")


func _line(grid: Control, title: String, note: String, what: Control) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.custom_minimum_size.x = 330
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_child(UI.label(title, 20))
	if note != "":
		v.add_child(UI.label(note, 16, UI.DIM))
	grid.add_child(v)
	what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(what)
