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
var earned: Control              # what can be unlocked, in the menu
var settings: Settings           # open over the menu, or null
var _job := 0                    # goes up on every screen change, so that older waiting code can tell it is stale
var _starting := false
var _fade_tw: Tween


## One of these while a stage loads.
const TIPS := [
	"Loot runners carry the orcs' money. Catch one and it is yours.",
	"The orcs buy from the same chests as you. What you open, they can't.",
	"Burn a loot pile and the orcs lose their newest item.",
	"A beacon tower shows you every chest within a wide circle.",
	"A siege wagon that has dug in reaches further than any spike tower.",
	"Shift queues orders: build here, then there, then back to the gold.",
	"The horde grows with every minute. Don't wait for the perfect army.",
	"Everything you built comes with you when you lift off.",
	"Point at any item to read what it does. Two of the same add up.",
	"A name over an orc means a champion. It drops a chest or a purse.",
	"Send anyone to a thing you have found: a cage, a merchant, a cart. The orcs would too.",
	"The horn of command needs a long breath. Save it for the big raid.",
	"Orcs don't knock.",
]


func _ready() -> void:
	Choices.keep = get_tree().current_scene == self
	Settings.apply()
	add_child(Portraits.new())
	add_child(Coop.new(self))
	var top := CanvasLayer.new()
	top.layer = 50
	add_child(top)
	fade = ColorRect.new()
	fade.color = Color(0.06, 0.035, 0.018)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(fade)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.add_child(cc)
	fade_label = UI.label("", 25, UI.TEXT, true)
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


## With `saved`, the run that was written down goes on from its last landing, whatever `diff` says.
func start_run(diff: int, saved := false) -> void:
	if _starting:
		return
	_starting = true
	_job += 1
	var job := _job
	await _fade(1.0, 0.3)
	if job != _job:
		return
	Run.reset(diff)
	Run.pace = 1.0
	if not (saved and SaveGame.resume()):
		if Choices.keep:
			Run.begin_with(Choices.last_start())
		Run.hero = Choices.last_hero() if Choices.keep else "marshal"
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
	Run.map_seed = randi()       # so that the saved run lands on the same map
	if Choices.keep:
		SaveGame.write()
	fade_label.text = ""
	var job := _job
	await _fade(1.0, 0.5)
	if job == _job:
		load_stage()


func _run_over(won: bool) -> void:
	if Choices.keep and not world.puppet:
		SaveGame.forget()
	var job := _job
	await get_tree().create_timer(7.5 if won else 2.6, false).timeout     # first the Stronghold comes down
	if job != _job or not is_instance_valid(world):
		return
	var layer := CanvasLayer.new()
	layer.layer = 20
	hud.add_child(layer)
	var bg := ColorRect.new()
	bg.color = UI.SHADE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(cc)
	var p := UI.board("panel")
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var flag := UI.board("flag_blue" if won else "flag_red")
	flag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	flag.add_child(UI.loose(UI.label("The horde is beaten" if won else "Your base has fallen", 46, Color("fff3d6"), true), 8))
	v.add_child(flag)
	var where := UI.label("%s, land %d of 6, on %s" % [Run.stage_data().name, Run.stage, Run.diff().name], 21, UI.TEXT)
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(where)
	v.add_child(_space(4))
	v.add_child(Summary.make(hud))
	if not won:
		var tip := UI.label("Next time: " + Summary.advice(world), 19, UI.GOLD)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size.x = 640
		v.add_child(tip)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	v.add_child(gap)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var a := UI.button("New run", 23, "blue")
	a.pressed.connect(func(): start_run(Run.difficulty))
	if world.puppet:
		a.disabled = true
		a.text = "The host starts the next run"
	h.add_child(a)
	var b := UI.button("Menu", 23)
	b.pressed.connect(show_menu)
	h.add_child(b)


# --------------------------------------------------------------------- menu
func open_lobby(message := "") -> void:
	var l := Lobby.new()
	l.message = message
	menu.add_child(l)


func show_menu() -> void:
	Net.leave()
	UI.pointer("point")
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
	# a darker edge on the left lifts the board off the bright sky
	var shade := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.width = 512
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(0.07, 0.05, 0.12, 0.62))
	gt.gradient.set_color(1, Color(0.07, 0.05, 0.12, 0.0))
	shade.texture = gt
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 900
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", -8)
	r.add_child(all)
	all.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	all.grow_vertical = Control.GROW_DIRECTION_BOTH
	all.offset_left = 54
	var logo := UI.image(UI.art("title"), 0)
	logo.custom_minimum_size = Vector2(660, 224)
	all.add_child(logo)
	var board := UI.board("panel")
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	all.add_child(board)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	board.add_child(v)
	var motto := UI.label("Build a base. Beat the orcs. Lift off. Do it again.", 21, UI.GOLD, true)
	motto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(motto)
	v.add_child(_space(4))
	var saved := SaveGame.read()
	if not saved.is_empty():
		var on := UI.button("Continue: " + SaveGame.title(saved), 25, "blue")
		on.custom_minimum_size = Vector2(0, 60)
		on.tooltip_text = "A new run takes the place of this one when it reaches its second land."
		on.pressed.connect(start_run.bind(saved.difficulty, true))
		v.add_child(on)
	v.add_child(_starts())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var how := UI.label("", 17, UI.TEXT)
	for i in 3:
		var b := UI.button("Play: %s" % DB.DIFFICULTY[i].name, 22, "blue" if i == 1 else "wood")
		b.custom_minimum_size = Vector2(172, 60)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(start_run.bind(i))
		var about: String = ["Calm: the orcs are few and sleepy.", "Standard: the way it's meant to be played.", "Brutal: the orcs are many and cross."][i]
		b.mouse_entered.connect(func(): how.text = about)
		if i == 1:
			how.text = about
		row.add_child(b)
	v.add_child(how)
	if Net.available():
		var f := UI.button("Play with friends", 22)
		f.custom_minimum_size = Vector2(0, 54)
		f.pressed.connect(open_lobby)
		v.add_child(f)
	v.add_child(_space(4))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 7)
	v.add_child(row2)
	var k := UI.button("Controls", 19)
	k.pressed.connect(func(): help.visible = not help.visible; earned.visible = false)
	row2.add_child(k)
	var un := UI.button("Unlocks", 19)
	un.pressed.connect(func(): earned.visible = not earned.visible; help.visible = false)
	row2.add_child(un)
	var m := UI.button("Sound: off" if Sfx.muted else "Sound: on", 19)
	m.pressed.connect(func(): Sfx.toggle_mute(); m.text = "Sound: off" if Sfx.muted else "Sound: on")
	row2.add_child(m)
	var st := UI.button("Settings", 19)
	st.pressed.connect(func(): if not is_instance_valid(settings): settings = Settings.open(r))
	row2.add_child(st)
	var q := UI.button("Quit", 19, "red")
	for x in [k, un, m, st, q]:
		x.custom_minimum_size = Vector2(100, 46)
	q.pressed.connect(func(): get_tree().quit())
	row2.add_child(q)
	help = UI.board("panel")
	help.visible = false
	r.add_child(help)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 12)
	help.add_child(hv)
	hv.add_child(UI.label("Controls", 34, UI.GOLD, true))
	hv.add_child(Hud.help_text())
	var close := UI.button("Close", 19, "blue")
	close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(func(): help.visible = false)
	hv.add_child(close)
	earned = _unlocks()
	earned.visible = false
	r.add_child(earned)
	for p in [help, earned]:
		p.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		p.grow_vertical = Control.GROW_DIRECTION_BOTH
		p.offset_right = -60
		p.offset_left = -60
	_fade(0.0, 0.5)


## Who leads the run and what the village begins with: a button each, the locked ones say how to get them.
func _starts() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	var words := UI.label("", 17, UI.TEXT)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size = Vector2(540, 46)
	words.add_theme_constant_override("line_spacing", -3)
	var first := func() -> void: words.text = Choices.STARTS[Choices.last_start()].desc
	var heroes := HBoxContainer.new()
	heroes.add_theme_constant_override("separation", 8)
	box.add_child(heroes)
	var lead := ButtonGroup.new()
	for h in Choices.HEROES:
		var open := Choices.hero_open(h)
		var d: Dictionary = DB.UNITS[h]
		var b := _pick(d.name.trim_prefix("Marshal ").get_slice(" ", 0), Portraits.of(h) if open else UI.icon("cancel"), lead, open, h == Choices.last_hero())
		b.custom_minimum_size.y = 62
		b.add_theme_constant_override("icon_max_width", 50)
		b.pressed.connect(Choices.remember_hero.bind(h))
		b.mouse_entered.connect(func(): words.text = d.desc if open else "%s: %s." % [d.name, Choices.HEROES[h].how.to_lower()])
		b.mouse_exited.connect(first)
		heroes.add_child(b)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 5)
	box.add_child(grid)
	var group := ButtonGroup.new()
	for s in Choices.STARTS:
		var d: Dictionary = Choices.STARTS[s]
		var open := Choices.unlocked(s)
		var b := _pick(d.name, UI.icon(d.icon if open else "cancel"), group, open, s == Choices.last_start())
		b.pressed.connect(func(): Choices.remember(s); first.call())
		b.mouse_entered.connect(func(): words.text = d.desc if open else "%s: %s." % [d.name, d.how.to_lower()])
		b.mouse_exited.connect(first)
		grid.add_child(b)
	box.add_child(words)
	first.call()
	return box


func _pick(text: String, pic: Texture2D, group: ButtonGroup, open: bool, on: bool) -> Button:
	var b := UI.button(text, 19)
	b.icon = pic
	b.expand_icon = true
	b.add_theme_constant_override("icon_max_width", 28)
	b.custom_minimum_size = Vector2(172, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.toggle_mode = true
	b.button_group = group
	b.add_theme_stylebox_override("pressed", UI.box("btn_blue"))
	b.add_theme_stylebox_override("hover_pressed", UI.box("btn_blue"))
	b.disabled = not open
	b.set_pressed_no_signal(on)
	return b


## Everything there is to earn, with how.
func _unlocks() -> Control:
	var p := UI.board("panel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	var goals := Choices.goals()
	v.add_child(UI.label("Unlocks: %d of %d" % [goals.filter(func(g): return Choices.open(g[0], g[1])).size(), goals.size()], 34, UI.GOLD, true))
	for part in [["heroes", "Heroes"], ["starts", "Ways to start"], ["items", "Items that turn up in chests"]]:
		v.add_child(UI.label(part[1], 20, UI.GOLD, true))
		for g in goals:
			if g[0] != part[0]:
				continue
			var got := Choices.open(g[0], g[1])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			v.add_child(row)
			var pic: Control = UI.picture(Portraits.of(g[1]), 48, "blue") if g[0] == "heroes" else UI.image(UI.icon(Choices.STARTS[g[1]].icon if g[0] == "starts" else g[1]), 48)
			pic.modulate = Color.WHITE if got else Color(0.4, 0.38, 0.38)
			row.add_child(pic)
			var words := VBoxContainer.new()
			words.add_theme_constant_override("separation", -4)
			row.add_child(words)
			words.add_child(UI.label(g[2], 20, UI.TEXT if got else UI.DIM, true))
			var how := UI.label((DB.UNITS[g[1]].desc if g[0] == "heroes" else Choices.STARTS[g[1]].desc if g[0] == "starts" else DB.ITEMS[g[1]].desc) if got else g[3] + ".", 16, UI.TEXT if got else UI.DIM)
			how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			how.custom_minimum_size.x = 520
			how.add_theme_constant_override("line_spacing", -3)
			words.add_child(how)
	return p


func _space(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.pressed and not ev.echo and ev.keycode == KEY_F11 and is_instance_valid(menu):     # in the game, Hud does it
		Settings.change("fullscreen", not Settings.value("fullscreen"))
	if ev.pressed and ev.keycode == KEY_ESCAPE and is_instance_valid(settings) and is_instance_valid(menu):
		settings.close()
	elif ev.pressed and ev.keycode == KEY_ESCAPE and is_instance_valid(menu):
		help.visible = false
		earned.visible = false


func _menu_scene() -> void:
	if DisplayServer.get_name() == "headless":
		return
	menu_3d = MenuScene.new()
	add_child(menu_3d)
