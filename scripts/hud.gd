class_name Hud
extends CanvasLayer

signal quit_to_menu

const CARD_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_A, KEY_S, KEY_D, KEY_F, KEY_Z, KEY_X, KEY_C, KEY_V]
const BUILD_LIST := [["habitat", KEY_Q], ["barracks", KEY_W], ["foundry", KEY_E], ["turret", KEY_R], ["core", KEY_F],
	["airfield", KEY_Z], ["workshop", KEY_X], ["uplink", KEY_C], ["mortar", KEY_V]]

var w: World
var c: Controls
var root: Control
var overlay: Overlay
var minimap: Minimap

var _res := {}
var _sell_ore: Button
var _sell_flux: Button
var _buy_ore: Button
var _obj: VBoxContainer
var _hints: PanelContainer        # first steps, stage 1 only
var _hint_rows := {}               # step id -> its row
var _steps_done := {}
var _hints_count: Label
var _items_row: HFlowContainer
var _enemy_box: PanelContainer   # the hive icon with its count
var _enemy_count: Label
var _enemy_new: Label            # name of the item it just got
var _enemy_list: PanelContainer  # everything the hive has: open while hovered or pinned
var _enemy_rows: GridContainer
var _enemy_hint: Label
var _enemy_tw: Tween
var hive_pinned := false
var _sel_panel: PanelContainer
var _sel_box: HBoxContainer
var _card: GridContainer
var _slots: Array = []         # 12 command buttons
var _actions := {}             # key -> action dictionary
var _tip: PanelContainer
var _tip_text: RichTextLabel
var _tip_owner: Control
var _tip_call: Callable
var _alert: Label
var _alert_tw: Tween
var _log: VBoxContainer
var _toast_box: CenterContainer
var _toasts: Array = []
var _lift: Button
var _boss_box: Control
var _boss_bar: ProgressBar
var _boss_name: Label
var _idle: Button
var _pause: Control
var _pause_title: Label
var _sound: Button
var _t := 0.0
var _sel_dirty := true
var over := false              # the run has ended
var _live: Array = []          # callables that refresh the selection panel
var show: StageShow
var at_start := {}            # Summary.mark() of the moment this stage began here
var joined_late := false
var _banner: PanelContainer    # red strip at the top: the hive attacks
var _banner_text: Label
var _banner_note: Label
var _banner_tw: Tween
var _hive_card: PanelContainer # the item the hive has just got, under its icon
var _hive_tw: Tween
var _summary: PanelContainer   # after a stage is cleared
var _advice: Label             # a hint in gold above the selection
var _advice_tw: Tween
var _advised := {}             # hint -> world time it may come again
var _advice_t := 0.0
var _idle_since := -1.0
var _hot := 0                  # things that were hit in the last seconds
var _wave_until := -1.0        # an attack is on its way
var _wave_from := Vector2.INF
var _settings: Settings


func setup(world: World, controls: Controls) -> void:
	w = world
	c = controls
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	at_start = Summary.mark()
	joined_late = w.puppet and w.phase != World.Phase.LANDING
	overlay = Overlay.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.w = w
	overlay.c = c
	overlay.hud = self
	root.add_child(overlay)
	_build_top()
	_build_bottom()
	_build_center()
	_build_pause()
	c.selection_changed.connect(func(): _sel_dirty = true)
	w.message.connect(_on_message)
	w.refused.connect(_on_refused)
	w.pause_changed.connect(_on_pause)
	w.run_over.connect(_on_run_over)
	w.item_found.connect(_on_item)
	w.cleared.connect(_on_cleared)
	c.mining_ordered.connect(step_done.bind("mine"))
	w.boss_spawned.connect(func(_b): _boss_box.visible = true)
	_boss_box.visible = Entity.ok(w.boss)
	_lift.visible = w.phase == World.Phase.CLEARED     # a guest can join this late
	if w.paused_by >= 0:
		_on_pause(true, w.paused_by)
	Run.items_changed.connect(_refresh_items)
	_refresh_items()
	show = StageShow.new()
	add_child(show)
	show.visible = w.paused_by < 0
	show.setup(self)
	root.modulate.a = 1.0 - show.film


func _place(n: Control, preset: int, offset: Vector2) -> void:
	root.add_child(n)
	n.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	n.grow_horizontal = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BOTH][0 if n.anchor_left == 0 else (1 if n.anchor_left == 1 else 2)]
	n.grow_vertical = Control.GROW_DIRECTION_END if n.anchor_top == 0 else Control.GROW_DIRECTION_BEGIN
	n.offset_left += offset.x
	n.offset_right += offset.x
	n.offset_top += offset.y
	n.offset_bottom += offset.y


# ------------------------------------------------------------------- layout
func _build_top() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := UI.panel(UI.BG, UI.LINE, 1, 9, 9)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	bar.add_child(row)
	for r in [["ore", "ore", UI.ORE, "[b]Ore[/b]\nPays for everything you build and train."],
			["flux", "flux", UI.FLUX, "[b]Flux[/b]\nNeeded for advanced units. Mine it from the green vents."],
			["credits", "credits", UI.GOLD, "[b]Credits[/b]\nBuy chests with them. Sell ore or flux, or stop Couriers, to get more."],
			["supply", "supply", UI.TEXT, "[b]Supply[/b]\nUsed / available. Build Habitats for more."]]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 7)
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_child(UI.image(UI.icon(r[1]), 26, r[2]))
		var l := UI.label("0", 21, UI.TEXT, true)
		l.custom_minimum_size.x = 64
		cell.add_child(l)
		row.add_child(cell)
		_tooltip(cell, func(): return r[3])
		_res[r[0]] = l
	col.add_child(bar)
	var sell := HBoxContainer.new()
	sell.add_theme_constant_override("separation", 6)
	sell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sell_ore = UI.button("", 15, UI.ORE)
	_sell_flux = UI.button("", 15, UI.FLUX)
	for b in [_sell_ore, _sell_flux]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 206
		sell.add_child(b)
	_sell_ore.pressed.connect(func(): sell_now("ore", Input.is_key_pressed(KEY_SHIFT)))
	_sell_flux.pressed.connect(func(): sell_now("flux", Input.is_key_pressed(KEY_SHIFT)))
	_tooltip(_sell_ore, func(): return "[b]Sell ore[/b]  [color=#ffc04d][G][/color]\nTurn ore into credits for chests. Each sale lowers the price for a while, so sell little and often.\nPrice now: %d%%\n[color=#93a1b5]Shift: sell everything[/color]" % roundi(Run.price("ore") / Run.ORE_PRICE * 100))
	_tooltip(_sell_flux, func(): return "[b]Sell flux[/b]  [color=#ffc04d][T][/color]\nFlux is worth twice as much as ore, but you need it for Menders, Crawlers and Gunships.\nPrice now: %d%%\n[color=#93a1b5]Shift: sell everything[/color]" % roundi(Run.price("flux") / Run.FLUX_PRICE * 100))
	col.add_child(sell)
	_buy_ore = UI.button("", 15, UI.GOLD)
	_buy_ore.pressed.connect(func(): buy_now(Input.is_key_pressed(KEY_SHIFT)))
	_tooltip(_buy_ore, func(): return "[b]Buy ore[/b]  [color=#ffc04d][B][/color]\nTurn credits back into ore, for when the crystals run out. It costs about twice what selling pays.\n[color=#93a1b5]Shift: buy 250[/color]")
	col.add_child(_buy_ore)
	if Run.stage == 1 and not tips_off():
		col.add_child(_build_hints())
	_place(col, Control.PRESET_TOP_RIGHT, Vector2(-14, 12))

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 6)
	var p := UI.panel()
	p.custom_minimum_size.x = 290
	_obj = VBoxContainer.new()
	_obj.add_theme_constant_override("separation", 2)
	p.add_child(_obj)
	left.add_child(p)
	left.add_child(Roster.new())
	_build_hive_list(left)
	_place(left, Control.PRESET_TOP_LEFT, Vector2(14, 12))


## A small icon with a count. The full list opens beside it.
func _build_hive_list(left: Control) -> void:
	var bg := Color(0.12, 0.035, 0.09, 0.95)
	_enemy_box = UI.panel(bg, Color("8a3568"), 1, 9, 7)
	_enemy_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_enemy_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_enemy_box.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: pin_hive_list())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_enemy_box.add_child(row)
	row.add_child(UI.image(UI.icon("hive"), 30, DB.ENEMY_COLOR))
	_enemy_count = UI.label("0", 21, UI.TEXT, true)
	row.add_child(_enemy_count)
	_enemy_new = UI.label("", 16, Color("ffb0dc"), true)
	_enemy_new.visible = false
	row.add_child(_enemy_new)
	left.add_child(_enemy_box)
	_hive_card = UI.panel(bg, DB.ENEMY_COLOR, 2, 9, 11)
	_hive_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hive_card.visible = false
	left.add_child(_hive_card)

	_enemy_list = UI.panel(bg, DB.ENEMY_COLOR, 1, 9, 12)
	_enemy_list.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_enemy_list.add_child(v)
	v.add_child(UI.label("What the hive has bought", 18, DB.ENEMY_COLOR, true))
	_enemy_rows = GridContainer.new()
	_enemy_rows.add_theme_constant_override("h_separation", 20)
	_enemy_rows.add_theme_constant_override("v_separation", 7)
	v.add_child(_enemy_rows)
	_enemy_hint = UI.label("", 14, UI.DIM)
	v.add_child(_enemy_hint)


func pin_hive_list() -> void:
	hive_pinned = not hive_pinned
	Sfx.play("click")


func _refresh_hive_list() -> void:
	for n in _enemy_rows.get_children():
		_enemy_rows.remove_child(n)
		n.queue_free()
	var total := 0
	var kinds := Run.enemy_items.size()
	_enemy_rows.columns = 1 if kinds <= 7 else (2 if kinds <= 20 else 4)
	for id in Run.enemy_items:
		var count: int = Run.enemy_items[id]
		total += count
		var d := DB.item(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var chip := _item_chip(id, count, 28)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(chip)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -2)
		v.add_child(UI.label(d.name, 16, DB.TIER_COLORS[d.tier], true))
		if kinds <= 20:
			var t := UI.label(d.desc, 14, UI.TEXT)
			t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			t.custom_minimum_size.x = 330
			v.add_child(t)
		row.add_child(v)
		_enemy_rows.add_child(row)
	if total == 0:
		_enemy_rows.add_child(UI.label("Nothing yet. Its Couriers buy chests: stop them.", 16, UI.TEXT))
	_enemy_count.text = str(total)
	_enemy_list.reset_size()


func _tick_hive_list() -> void:
	var m := root.get_global_mouse_position()
	var box := _enemy_box.get_global_rect()
	var open := hive_pinned or box.grow(4).has_point(m) or (_enemy_list.visible and _enemy_list.get_global_rect().grow(10).has_point(m))
	if open != _enemy_list.visible:
		_enemy_list.visible = open
		_enemy_list.reset_size()
	if open:
		_enemy_hint.text = "Pinned. Click the hive icon to close." if hive_pinned else "Click the hive icon to keep this open."
		_enemy_list.position = Vector2(box.end.x + 8, box.position.y).clamp(Vector2.ZERO, (root.size - _enemy_list.size - Vector2(6, 6)).max(Vector2.ZERO))


## The icon blinks and names the new item for a few seconds, and a card says what the hive can do now.
func _flash_hive(id: String) -> void:
	for n in _hive_card.get_children():
		_hive_card.remove_child(n)
		n.queue_free()
	var d := DB.item(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_hive_card.add_child(row)
	var pic := UI.image(UI.icon(id), 42, DB.TIER_COLORS[d.tier])
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -1)
	row.add_child(v)
	v.add_child(UI.label("The hive opened a chest", 14, DB.ENEMY_COLOR, true))
	v.add_child(UI.label(d.name + ("  x%d" % Run.count(DB.ENEMY, id) if Run.count(DB.ENEMY, id) > 1 else ""), 20, UI.TEXT, true))
	var t := UI.label(d.desc, 15, UI.TEXT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 250
	v.add_child(t)
	_hive_card.visible = true
	_hive_card.modulate.a = 0.0
	if _hive_tw:
		_hive_tw.kill()
	_hive_tw = _hive_card.create_tween()
	_hive_tw.tween_property(_hive_card, "modulate:a", 1.0, 0.2)
	_hive_tw.tween_interval(6.0)
	_hive_tw.tween_property(_hive_card, "modulate:a", 0.0, 0.5)
	_hive_tw.tween_callback(func(): _hive_card.visible = false)
	_enemy_new.text = "New: " + DB.item(id).name
	_enemy_new.visible = true
	if _enemy_tw:
		_enemy_tw.kill()
	_enemy_box.self_modulate = Color.WHITE
	_enemy_tw = _enemy_box.create_tween()
	for i in 4:
		_enemy_tw.tween_property(_enemy_box, "self_modulate", Color(4.0, 2.2, 3.2), 0.16)
		_enemy_tw.tween_property(_enemy_box, "self_modulate", Color.WHITE, 0.3)
	_enemy_tw.tween_interval(2.6)
	_enemy_tw.tween_callback(func(): _enemy_new.visible = false)


# --------------------------------------------------------------- first steps
## [id, what, how]. Shown on stage 1 until every step is done once, or the player hides them.
## Only the next one is explained, with the one after it in grey.
const STEPS := [
	["mine", "Mine ore", "Select a Rig and right-click the blue crystals."],
	["habitat", "Build a Habitat", "Rig, then Q. It gives supply, and every unit needs some."],
	["barracks", "Build a Barracks", "Rig, then W. Your army comes from here."],
	["trooper", "Train 4 Troopers", "Barracks, then Q. They have to stop the first attack."],
	["sell", "Sell ore for credits", "Press G. Credits buy chests, and chests hold items."],
	["chest", "Open a chest", "Select a unit and right-click a chest you can pay for."],
	["tech", "Add a Workshop, Uplink or Mortar", "Rig, then X, C or V. Point at a button to see what it does."],
	["courier", "Kill a Courier", "The hive buys chests too. Stop its Courier and take the money."],
]
const STEPS_SHOWN := 2
const CHEST_HINT := "You can pay for a chest. Right-click it with any unit."

static var settings_path := "user://settings.cfg"


static func tips_off() -> bool:
	var f := ConfigFile.new()
	f.load(settings_path)
	return f.get_value("tips", "off", false)


static func set_tips_off(off: bool) -> void:
	var f := ConfigFile.new()
	f.load(settings_path)
	f.set_value("tips", "off", off)
	f.save(settings_path)


func _build_hints() -> Control:
	_hints = UI.panel(Color(UI.BG, 0.8))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_hints.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := UI.label("First steps", 17, UI.ORANGE, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var b := UI.button("Hide", 13, UI.LINE)
	b.pressed.connect(func(): set_tips_off(true); _hints.queue_free(); _hints = null)
	top.add_child(b)
	_hints_count = UI.label("", 15, UI.DIM)
	top.add_child(_hints_count)
	top.move_child(_hints_count, 1)
	top.add_theme_constant_override("separation", 10)
	for s in STEPS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var pic := UI.image(UI.icon("todo"), 18, UI.DIM)
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.custom_minimum_size.y = 24
		row.add_child(pic)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -2)
		row.add_child(words)
		words.add_child(UI.label(s[1], 17, UI.TEXT, true))
		var how := UI.label(s[2], 15, UI.DIM)
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		how.custom_minimum_size.x = 376
		words.add_child(how)
		v.add_child(row)
		_hint_rows[s[0]] = row
	_show_steps()
	return _hints


## The first steps that are not done yet; `just_done` stays a moment longer, with its tick.
func _show_steps(just_done := "") -> void:
	if _hints == null:
		return
	_hints_count.text = "%d of %d" % [_steps_done.size(), STEPS.size()]
	var n := 0
	for s in STEPS:
		var row: Control = _hint_rows[s[0]]
		var open := not _steps_done.has(s[0])
		row.visible = s[0] == just_done or (open and n < STEPS_SHOWN)
		if not open:
			row.get_child(1).get_child(1).visible = false
			continue
		row.get_child(1).get_child(1).visible = n == 0
		row.modulate.a = 1.0 if n == 0 else 0.6
		n += 1


func step_done(id: String) -> void:
	if _hints == null or _steps_done.has(id):
		return
	_steps_done[id] = true
	var row: Node = _hint_rows[id]
	row.get_child(0).texture = UI.icon("done")
	row.get_child(0).modulate = UI.GOOD
	row.get_child(1).get_child(0).add_theme_color_override("font_color", UI.GOOD)
	row.modulate.a = 1.0
	Sfx.play("click")
	_show_steps(id)
	_hints.create_tween().tween_callback(_show_steps).set_delay(2.2)
	if _steps_done.size() == STEPS.size():
		set_tips_off(true)
		var tw := _hints.create_tween()
		tw.tween_interval(3.0)
		tw.tween_property(_hints, "modulate:a", 0.0, 0.6)
		tw.tween_callback(func(): _hints.queue_free(); _hints = null)


func _check_steps() -> void:
	if _hints == null:
		return
	for t in ["habitat", "barracks"]:
		if w.has_ready(t):
			step_done(t)
	var n := w.mine("trooper").size()
	if n >= 4:
		step_done("trooper")
	if Run.chests > 0:
		step_done("chest")
	if ["workshop", "uplink", "mortar", "airfield"].any(func(t): return w.has_ready(t)):
		step_done("tech")


func _build_bottom() -> void:
	var mp := UI.panel(UI.BG, UI.LINE, 1, 9, 7)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(216, 216)
	minimap.clip_contents = true
	minimap.setup(w, c)
	minimap.hud = self
	mp.add_child(minimap)
	_place(mp, Control.PRESET_BOTTOM_LEFT, Vector2(14, -12))

	# news on the left, above the map, so the middle of the screen stays clear
	var news := VBoxContainer.new()
	news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	news.add_theme_constant_override("separation", 8)
	_log = VBoxContainer.new()
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_constant_override("separation", 1)
	news.add_child(_log)
	_idle = UI.button("", 15, UI.GOLD)
	_idle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_idle.pressed.connect(c.next_idle)
	news.add_child(_idle)
	_place(news, Control.PRESET_BOTTOM_LEFT, Vector2(14, -252))
	_tooltip(_idle, func(): return "[b]Idle Rigs[/b]  [color=#ffc04d][Tab][/color]\nJump to a Rig with nothing to do.")

	var mid := VBoxContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_theme_constant_override("separation", 6)
	_advice = UI.label("", 18, UI.GOLD, true)
	_advice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_advice.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_advice.add_theme_constant_override("outline_size", 8)
	_advice.visible = false
	mid.add_child(_advice)
	_alert = UI.label("", 19, UI.BAD, true)
	_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_alert.add_theme_constant_override("outline_size", 8)
	mid.add_child(_alert)
	_sel_panel = UI.panel(UI.BG, UI.LINE, 1, 9, 10)
	_sel_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sel_box = HBoxContainer.new()
	_sel_box.add_theme_constant_override("separation", 14)
	_sel_panel.add_child(_sel_box)
	mid.add_child(_sel_panel)
	_place(mid, Control.PRESET_CENTER_BOTTOM, Vector2(-20, -12))

	var cp := UI.panel(UI.BG, UI.LINE, 1, 9, 9)
	_card = GridContainer.new()
	_card.columns = 4
	_card.add_theme_constant_override("h_separation", 6)
	_card.add_theme_constant_override("v_separation", 6)
	for i in 12:
		var b := CardButton.new()
		b.key = CARD_KEYS[i]
		b.pressed.connect(func(): run_action(b.key))
		_card.add_child(b)
		_slots.append(b)
		_tooltip(b, func(): return b.action.get("tip", ""))
	cp.add_child(_card)
	_place(cp, Control.PRESET_BOTTOM_RIGHT, Vector2(-14, -12))

	_tip = UI.panel(Color(0.03, 0.04, 0.07, 0.97), UI.ORANGE, 1, 7, 11)
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_text = RichTextLabel.new()
	_tip_text.bbcode_enabled = true
	_tip_text.fit_content = true
	_tip_text.custom_minimum_size.x = 290
	_tip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_text.add_theme_font_override("bold_font", UI.bold)
	_tip.add_child(_tip_text)


## One column at the top: items, boss bar, LIFT OFF, toasts. Being one column, they can't overlap.
func _build_center() -> void:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)

	_items_row = HFlowContainer.new()
	_items_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_items_row.custom_minimum_size.x = 680
	_items_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_items_row)

	_banner = UI.panel(Color(0.2, 0.025, 0.03, 0.94), UI.BAD, 2, 11, 10)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner.visible = false
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 14)
	_banner.add_child(strip)
	strip.add_child(UI.image(UI.icon("hive"), 38, UI.BAD))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -3)
	strip.add_child(words)
	_banner_text = UI.label("", 25, Color("ffd9d2"), true)
	words.add_child(_banner_text)
	_banner_note = UI.label("", 16, Color("ff9d90"))
	words.add_child(_banner_note)
	col.add_child(_banner)

	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.add_theme_constant_override("separation", 2)
	_boss_name = UI.label("", 20, Color("ff8a9a"), true)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_boss_name.add_theme_constant_override("outline_size", 7)
	_boss_box.add_child(_boss_name)
	_boss_bar = _bar(Color("ff3b5e"), Vector2(620, 18))
	_boss_box.add_child(_boss_bar)
	col.add_child(_boss_box)

	_lift = UI.button("LIFT OFF", 30, UI.ORANGE, true)
	_lift.custom_minimum_size = Vector2(380, 74)
	_lift.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lift.visible = false
	_lift.pressed.connect(lift_off)
	col.add_child(_lift)
	_tooltip(_lift, func(): return "[b]Lift off[/b]  [color=#ffc04d][L][/color]\nYour whole base and every unit flies to the next stage. Ore, flux, credits and items come too.")

	_summary = UI.panel(Color(0.04, 0.055, 0.09, 0.95), UI.GOOD, 2, 14, 18)
	_summary.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_summary.visible = false
	_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_summary)

	_toast_box = CenterContainer.new()
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_toast_box)
	_place(col, Control.PRESET_CENTER_TOP, Vector2(-20, 12))
	root.add_child(_enemy_list)
	root.add_child(_tip)


func _bar(col: Color, size_: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = size_
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.0
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cut := 5 if size_.y > 10 else 1
	b.add_theme_stylebox_override("background", UI.box(Color(0.03, 0.04, 0.06, 0.95), col.darkened(0.5), 1, cut, 0))
	b.add_theme_stylebox_override("fill", UI.box(col, col, 0, cut, 0))
	return b


func _build_pause() -> void:
	_pause = ColorRect.new()
	_pause.color = Color(0.01, 0.015, 0.03, 0.72)
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false
	root.add_child(_pause)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(cc)
	var p := UI.panel(UI.BG, UI.ORANGE, 1, 14, 26)
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_pause_title = UI.label("Paused", 34, UI.TEXT, true)
	v.add_child(_pause_title)
	v.add_child(help_text())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var a := UI.button("Resume", 20, UI.ORANGE, true)
	a.pressed.connect(toggle_pause)
	h.add_child(a)
	_sound = UI.button("", 20)
	var m := _sound
	m.pressed.connect(_toggle_sound)
	h.add_child(m)
	var set_ := UI.button("Settings", 20)
	set_.pressed.connect(open_settings)
	h.add_child(set_)
	var q := UI.button("Quit to menu", 20)
	q.pressed.connect(func(): get_tree().paused = false; quit_to_menu.emit())
	h.add_child(q)


static func help_text() -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.custom_minimum_size.x = 640
	t.add_theme_font_override("bold_font", UI.bold)
	t.add_theme_constant_override("line_separation", 4)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := [
		["Left click / drag", "Select. Double-click picks all of that type"],
		["Right click", "Move, attack, mine, repair, or open a chest"],
		["A then click", "Move, but fight everything on the way"],
		["Q W E R ...", "The buttons at the bottom right"],
		["G / T / B", "Sell ore / sell flux (Shift sells all) / buy ore"],
		["Arrows, screen edge", "Move the camera. Wheel zooms"],
		["Tab / F2 / Space", "Idle Rig / whole army / base or latest attack"],
		["Ctrl+1..9, 1..9", "Save and recall a group"],
		["Hold Shift", "Queue orders, add to the selection, train 5"],
		["Esc or P / M / F11", "Pause / sound on or off / full screen"],
	]
	var s := "[table=2]"
	for r in rows:
		s += "[cell padding=0,2,24,2][color=#ffc04d]%s[/color][/cell][cell padding=0,2,0,2]%s[/cell]" % r
	t.text = s + "[/table]"
	return t


# ------------------------------------------------------------------- actions
func buy_now(much: bool) -> void:
	if Run.credits > 0 and c.order({k = "buy_ore", n = 250 if much else 50}):
		Sfx.play("cash")
	else:
		alert("No credits to buy ore with")
		Sfx.play("deny")


func sell_now(kind: String, all: bool) -> void:
	if Run.get(kind) > 0 and c.order({k = "sell", r = kind, n = 999999 if all else (50 if kind == "ore" else 25)}):
		Sfx.play("cash")
		if kind == "ore":
			step_done("sell")
	else:
		alert("No %s to sell" % kind)
		Sfx.play("deny")


func lift_off() -> void:
	c.order({k = "lift"})


func run_action(key: int) -> void:
	# collected fresh, because the buttons may still show the last selection
	var acts := _collect_actions()
	if not acts.has(key):
		return
	Sfx.play("click")
	acts[key].run.call()
	_t = 0.0


func toggle_pause() -> void:
	if over:
		return
	c.order({k = "pause", on = 0 if w.paused_by >= 0 else 1})


func open_settings() -> void:
	if not is_instance_valid(_settings):
		_settings = Settings.open(_pause)


func _on_pause(on: bool, player: int) -> void:
	if is_instance_valid(_settings):
		_settings.close()
	_pause.visible = on
	if show:
		show.visible = not on       # its big words would lie over the panel
	_pause_title.text = "Paused" if player == Run.me else "%s paused the game" % Run.player_name(player)
	_sound.text = "Sound: off" if Sfx.muted else "Sound: on"


func _toggle_sound() -> void:
	Sfx.toggle_mute()
	_sound.text = "Sound: off" if Sfx.muted else "Sound: on"


func _unhandled_key_input(ev: InputEvent) -> void:
	if not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE, KEY_P:
			if is_instance_valid(_settings):
				_settings.close()
			elif ev.keycode == KEY_ESCAPE and c.mode != "" and not get_tree().paused:
				c.cancel_mode()
				_t = 0.0
			else:
				toggle_pause()
			return
		KEY_M:
			_toggle_sound()
			return
		KEY_F11:
			Settings.change("fullscreen", not Settings.value("fullscreen"))
			return
	if over or get_tree().paused or ev.ctrl_pressed or ev.meta_pressed:
		return
	match ev.keycode:
		KEY_G: sell_now("ore", ev.shift_pressed)
		KEY_T: sell_now("flux", ev.shift_pressed)
		KEY_B: buy_now(ev.shift_pressed)
		KEY_L: lift_off()
		_: run_action(ev.keycode)


func _collect_actions() -> Dictionary:
	var out := {}
	if not c.can_command():
		return out
	var us := c.units()
	var bs := c.buildings()
	if not us.is_empty():
		out[KEY_A] = {icon = "attack", tint = UI.BAD, tip = "[b]Attack-move[/b]\nThen click a place. Units fight everything on the way.", run = c.start_attack}
		out[KEY_S] = {icon = "stop", tint = UI.TEXT, tip = "[b]Stop[/b]", run = c.stop}
		out[KEY_D] = {icon = "hold", tint = UI.TEXT, tip = "[b]Hold position[/b]\nFight, but don't chase.", run = c.hold}
		if us.all(func(u): return u.is_worker()):
			for e in BUILD_LIST:
				var t: String = e[0]
				out[e[1]] = {type = t, tip = _unit_tip(t), cost = DB.info(t), needs = DB.info(t).get("needs", ""), run = c.start_place.bind(t)}
		else:
			var keys := [KEY_Q, KEY_W, KEY_E, KEY_R]
			var seen := []
			for u in us:
				if u.ability != "" and not seen.has(u.ability):
					seen.append(u.ability)
			for i in seen.size():
				var id: String = seen[i]
				var ab: Dictionary = DB.ABILITIES[id]
				out[keys[i]] = {icon = id, tint = UI.GOLD, tip = "[b]%s[/b]\n%s\n[color=#93a1b5]Recharge: %.1fs[/color]" % [ab.name, ab.desc, ab.cd * pow(0.86, Run.count(DB.PLAYER, "capacitor"))], ability = id, run = c.use_ability.bind(id)}
	elif not bs.is_empty():
		var ready := bs.filter(func(b): return b.progress >= 1.0)
		var trains := []
		for b in ready:
			if not b.d.has("research"):
				for t in b.d.get("trains", []):
					if not trains.has(t):
						trains.append(t)
		# research after the units, one fixed button a line: the next level of it
		if ready.any(func(b): return b.d.has("research")):
			for line in DB.RESEARCH_LINES:
				trains.append(w.next_research(line))
		if ready.is_empty():
			var b: Building = bs[0]
			out[KEY_V] = {icon = "cancel", tint = UI.BAD, tip = "[b]Cancel building[/b]\nRefunds 75%.", run = func(): c.order({k = "cancel", u = [b.id]})}
		elif not trains.is_empty():
			for i in mini(trains.size(), 11):
				var t: String = trains[i]
				if t == "":
					continue
				if DB.RESEARCH.has(t):
					out[CARD_KEYS[i]] = {icon = DB.RESEARCH[t].line, tint = UI.ORE, badge = "I".repeat(DB.RESEARCH[t].level), tip = _unit_tip(t), cost = DB.info(t), run = _train.bind(t)}
					continue
				out[CARD_KEYS[i]] = {type = t, tip = _unit_tip(t), cost = DB.info(t), run = _train.bind(t)}
			out[KEY_V] = {icon = "cancel", tint = UI.BAD, tip = "[b]Cancel the last one[/b]\nFull refund.", run = func(): c.order({k = "untrain", u = c.ids(c.buildings())})}
	if c.mode != "":
		out[KEY_V] = {icon = "cancel", tint = UI.BAD, tip = "[b]Cancel[/b]", run = c.cancel_mode}
	return out


func _train(t: String) -> void:
	if not c.order({k = "train", u = c.ids(c.buildings()), b = t, n = 5 if Input.is_key_pressed(KEY_SHIFT) else 1}) and w.why != "":
		alert(w.why)
		Sfx.play("deny")


func _unit_tip(t: String) -> String:
	var d := DB.info(t)
	var s := "[b]%s[/b]\n%s\n" % [d.name, d.desc]
	s += "[color=#6ff2ff]%d ore[/color]" % d.ore
	if d.flux > 0:
		s += "   [color=#7dffa0]%d flux[/color]" % d.flux
	if DB.UNITS.has(t):
		s += "   %d supply" % d.supply
	elif DB.RESEARCH.has(t):
		s = s.replace("\n[color=#6ff2ff]", "\nLevel %d of 3. Lasts the whole run.\n[color=#6ff2ff]" % d.level)
	s += "   [color=#93a1b5]%ds[/color]" % d.time
	var facts := _unit_facts(t, d)
	if facts != "":
		s += "\n[color=#93a1b5]%s[/color]" % facts
	var missing := []
	if d.has("needs") and not w.has_ready(d.needs):
		missing.append("Build a %s first." % DB.info(d.needs).name)
	if not Run.can_afford(d):
		missing.append("You need %s more." % " and ".join([["ore", d.ore - Run.ore], ["flux", d.flux - Run.flux]].filter(func(x): return x[1] > 0).map(func(x): return "%d %s" % [x[1], x[0]])))
	if DB.UNITS.has(t) and w.supply_used() + d.supply > w.supply_cap():
		missing.append("No supply left: build a Habitat.")
	return s + ("\n[color=#ff6a5a]%s[/color]" % " ".join(missing) if missing else "")


## The numbers behind a button, items and research included.
func _unit_facts(t: String, d: Dictionary) -> String:
	if DB.RESEARCH.has(t):
		return "Research finished: %d of 3 levels" % Run.level(d.line)
	var st: Dictionary = w.stats[DB.PLAYER][t]
	var out := ["Health %d" % roundi(st.hp)]
	if st.dmg > 0:
		out.append("Damage %s every %s s" % [_num(st.dmg), _num(st.rate)])
		out.append("Range %s" % _num(st.range))
	if d.has("heal"):
		out.append("Heals %s every %s s" % [_num(d.heal), _num(st.rate)])
	if st.armor > 0:
		out.append("Armour %d" % st.armor)
	return "   ".join(out)


func _tooltip(n: Control, text: Callable) -> void:
	n.mouse_entered.connect(func(): _tip_owner = n; _tip_call = text; _refresh_tip())
	n.mouse_exited.connect(func(): if _tip_owner == n: _drop_tip())
	n.tree_exiting.connect(func(): if _tip_owner == n: _drop_tip())


func _drop_tip() -> void:
	_tip_owner = null
	_tip.visible = false


func _refresh_tip() -> void:
	if _tip_owner == null:
		return
	if not _tip_owner.is_visible_in_tree():
		_drop_tip()
		return
	var s: String = _tip_call.call()
	_tip.visible = s != ""
	if _tip_text.text != s:
		_tip_text.text = s


# ------------------------------------------------------------------ refresh
func _process(delta: float) -> void:
	if not is_instance_valid(w):
		return
	_t -= delta
	if _sel_dirty:
		_sel_dirty = false
		_t = 0.0
		_refresh_selection()
	_res.ore.text = str(Run.ore)
	_res.flux.text = str(Run.flux)
	_res.credits.text = "$%d" % Run.credits
	if _tip.visible and _tip_owner:
		_tip.reset_size()
		var r := _tip_owner.get_global_rect()
		var vs := root.size
		var pos := Vector2(r.get_center().x - _tip.size.x / 2, r.position.y - _tip.size.y - 10)
		if pos.y < 6:
			pos.y = r.end.y + 10
		_tip.position = pos.clamp(Vector2(6, 6), vs - _tip.size - Vector2(6, 6))
	_tick_hive_list()
	if _t <= 0:
		_t = 0.15
		_slow_refresh()
	for f in _live:
		f.call()
	for b in _slots:
		b.tick(self)
	if _lift.visible:
		_lift.text = "LIFT OFF [L]   %d s" % ceili(w.phase_t)
		if w.phase != World.Phase.CLEARED:
			_lift.visible = false
	if Entity.ok(w.boss):
		_boss_bar.value = w.boss.hp / w.boss.max_hp
		_boss_name.text = "%s   %d%%" % [w.boss.d.name, ceili(100.0 * w.boss.hp / w.boss.max_hp)]
	elif _boss_box.visible:
		_boss_box.visible = false


func _slow_refresh() -> void:
	var used := w.supply_used()
	var cap := w.supply_cap()
	_res.supply.text = "%d/%d" % [used, cap]
	_res.supply.add_theme_color_override("font_color", UI.BAD if used >= cap else UI.TEXT)
	_sell_ore.text = _sell_text("ore", 50)
	_sell_flux.text = _sell_text("flux", 25)
	_sell_ore.disabled = Run.ore <= 0
	_sell_flux.disabled = Run.flux <= 0
	var lot := mini(50, Run.credits)
	_buy_ore.text = "Buy %d ore: $%d" % [lot, lot] if lot > 0 else "No credits to buy ore with"
	_buy_ore.disabled = lot <= 0
	var idle := c.idle_workers().size()
	_idle.visible = idle > 0 and w.phase != World.Phase.LANDING
	_idle.text = "%d idle Rig%s [Tab]" % [idle, "" if idle == 1 else "s"]
	_refresh_objectives()
	var acts := _collect_actions()
	_actions = acts
	_card.get_parent().visible = not acts.is_empty()
	for b in _slots:
		b.set_action(acts.get(b.key, {}))
	_refresh_tip()
	_check_steps()
	_watch_attack()
	_give_advice()


func _sell_text(kind: String, lot: int) -> String:
	var n := mini(lot, Run.get(kind))
	return "Sell %d %s: $%d" % [n, kind, maxi(1, roundi(n * Run.price(kind)))] if n > 0 else "No %s to sell" % kind


func _refresh_objectives() -> void:
	var rows := [["Stage %d of 6" % Run.stage, 15, UI.ORANGE, true], [w.stage.name, 23, UI.TEXT, true]]
	match w.phase:
		World.Phase.CLEARED:
			rows.append(["Spend what you can, then lift off", 16, UI.GOOD])
		World.Phase.PLAY:
			if Run.is_boss_stage():
				if w.boss == null:
					rows.append(["It wakes in %d s" % maxi(0, ceili(w.ai.wave_t)), 16, UI.BAD])
				else:
					rows.append(["Kill the Worldhive", 16, UI.TEXT])
			else:
				var o := w.objectives_left()
				rows.append(["Hive Hearts to destroy: %d" % o.heart, 16, UI.TEXT if o.heart > 0 else UI.GOOD])
				rows.append(["Brood Pits to destroy: %d" % o.spawner, 16, UI.TEXT if o.spawner > 0 else UI.GOOD])
				var t := maxi(0, ceili(w.ai.wave_t))
				if t > 0:
					rows.append(["Next attack in %d:%02d" % [t / 60, t % 60], 16, UI.BAD if t < 15 else UI.DIM])
				else:
					rows.append(["The hive is searching for you", 16, UI.GOLD])
	var s := int(Run.time)
	rows.append(["Run time %d:%02d" % [s / 60, s % 60], 15, UI.DIM])
	while _obj.get_child_count() < rows.size():
		_obj.add_child(UI.label("", 16, UI.TEXT, _obj.get_child_count() < 2))
	for i in _obj.get_child_count():
		var l: Label = _obj.get_child(i)
		l.visible = i < rows.size()
		if l.visible:
			l.text = rows[i][0]
			l.add_theme_font_size_override("font_size", rows[i][1])
			l.add_theme_color_override("font_color", rows[i][2])


func _item_chip(id: String, count: int, size: float) -> Control:
	var d := DB.item(id)
	var col: Color = DB.TIER_COLORS[d.tier]
	var p := UI.panel(Color(col.darkened(0.78), 0.95), col, 2 if d.tier > 0 else 1, 6, 5)
	p.add_child(UI.image(UI.icon(id), size, col))
	if count > 1:
		var l := UI.label("x%d" % count, 13, Color.WHITE, true)
		l.size_flags_horizontal = Control.SIZE_SHRINK_END
		l.size_flags_vertical = Control.SIZE_SHRINK_END
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 5)
		p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	_tooltip(p, func(): return "[b][color=#%s]%s[/color][/b]%s\n%s\n[color=#93a1b5]%s[/color]" % [col.to_html(false), d.name, "  x%d" % count if count > 1 else "", d.desc, _item_notes(d)])
	return p


## Small print of an item: which units its words mean, and whether it grows.
func _item_notes(d: Dictionary) -> String:
	var s := ""
	for r in d.get("roles", []):
		s += DB.ROLES[r] + ".\n"
	if d.has("grows"):
		s += "The damage grows with the stages.\n"
	return s + DB.TIER_NAMES[d.tier] + ". Stacks."


func _refresh_items() -> void:
	for n in _items_row.get_children():
		n.queue_free()
	for id in Run.items:
		var chip := _item_chip(id, Run.items[id], 30)
		_items_row.add_child(chip)
		if at_start.has("shown") and Run.items[id] > at_start.shown.get(id, 0):      # new: it glows for a while
			var tw := chip.create_tween()
			for i in 5:
				tw.tween_property(chip, "modulate", Color(2.2, 2.0, 1.5), 0.25)
				tw.tween_property(chip, "modulate", Color.WHITE, 0.45)
	at_start.shown = Run.items.duplicate()
	_refresh_hive_list()


func _refresh_selection() -> void:
	for n in _sel_box.get_children():
		n.queue_free()
	_live = []
	var list := c.sel.filter(func(e): return Entity.ok(e))
	_sel_panel.visible = not list.is_empty() or c.sel_chest != null
	if c.sel_chest:
		_selection_chest(c.sel_chest)
	elif list.size() == 1:
		_selection_one(list[0])
	elif list.size() > 1:
		_selection_many(list)


func _portrait(t: String, size: float) -> Control:
	var p := UI.panel(Color(0.1, 0.13, 0.19, 1), UI.LINE, 1, 7, 2)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(UI.image(Portraits.of(t), size))
	return p


func _selection_chest(ch: Chest) -> void:
	var d: Dictionary = DB.CHESTS[ch.tier]
	_sel_box.add_child(_portrait(d.model, 112))
	var v := VBoxContainer.new()
	_sel_box.add_child(v)
	v.add_child(UI.label(d.name, 24, d.color, true))
	var cost := UI.label("Free", 17, UI.GOLD)
	v.add_child(cost)
	if ch.cost > 0:
		_live.append(func(): cost.text = "Costs $%d. You have $%d." % [ch.cost, Run.credits])
	var o: Array = d.odds
	var parts := []
	for i in 3:
		if o[i] > 0:
			parts.append("%d%% %s" % [roundi(o[i] * 100), DB.TIER_NAMES[i].to_lower()])
	v.add_child(UI.label("Holds one item: " + ", ".join(parts), 16, UI.DIM))
	v.add_child(UI.label("Select a unit and right-click the chest to buy it.", 16, UI.DIM))


func _selection_one(e: Entity) -> void:
	_sel_box.add_child(_portrait(e.type, 112))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.custom_minimum_size.x = 400
	_sel_box.add_child(v)
	var mine := e.team == DB.PLAYER
	v.add_child(UI.label(e.d.name, 24, UI.TEXT if mine else DB.ENEMY_COLOR, true))
	var bar := _bar(UI.GOOD.darkened(0.15) if mine else Color("ff4f6a"), Vector2(400, 10))
	v.add_child(bar)
	var hp := UI.label("", 16)
	v.add_child(hp)
	_live.append(func():
		if Entity.ok(e):
			bar.value = e.hp / e.max_hp
			hp.text = "%d / %d health%s" % [ceili(e.hp), roundi(e.max_hp), "   +%d shield" % roundi(e.shield) if e.shield > 0 else ""])
	var st := UI.label("", 16, UI.DIM)
	v.add_child(st)
	_live.append(func():
		if not Entity.ok(e):
			return
		var parts := []
		if e is Building and e.progress < 1.0:
			parts.append("Under construction: %d%%" % int(e.progress * 100))
		if e.st.dmg > 0:
			parts.append("Damage %s" % _num(e.st.dmg))
			parts.append("Attacks/s %s" % _num(1.0 / e.st.rate))
			parts.append("Range %s" % _num(e.attack_range() if e is Unit else e.st.range))
		if e.st.armor > 0:
			parts.append("Armour %d" % e.st.armor)
		if mine and e.type == "workshop":
			parts.append("%d of %d levels researched" % [Run.research.size(), DB.RESEARCH.size()])
		if e is Unit and e.is_worker() and e.cargo > 0:
			parts.append("Carrying %d %s" % [e.cargo, e.cargo_kind])
		st.visible = not parts.is_empty()
		st.text = "   ".join(parts))
	var desc := UI.label(e.d.desc, 15, UI.DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	if e is Building and mine and e.d.has("trains"):
		_queue_view(e)


## Units in training: the current one with its progress, then the rest.
func _queue_view(e: Building) -> void:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(box)
	var title := UI.label("", 16, UI.TEXT)
	box.add_child(title)
	var bar := _bar(UI.ORE, Vector2(248, 10))
	box.add_child(bar)
	var q := HBoxContainer.new()
	box.add_child(q)
	var state := {key = "-"}
	_live.append(func():
		if not Entity.ok(e):
			return
		box.visible = not e.queue.is_empty()
		if e.queue.is_empty():
			return
		bar.value = e.train_t / e.train_time()
		title.text = "%s: %s, %d s" % ["Researching" if DB.RESEARCH.has(e.queue[0]) else "Training", DB.info(e.queue[0]).name, ceili(e.train_time() - e.train_t)]
		var key := ",".join(e.queue)
		if key == state.key:
			return
		state.key = key
		for n in q.get_children():
			n.queue_free()
		for t in e.queue:
			q.add_child(_portrait(t, 40) if not DB.RESEARCH.has(t) else UI.image(UI.icon(DB.RESEARCH[t].line), 40, UI.ORE)))


## Up to 12: one picture each, with its health. More than that: one picture per type.
func _selection_many(list: Array) -> void:
	var by := {}
	for e in list:
		by.get_or_add(e.type, []).append(e)
	if list.size() <= 12:
		var grid := GridContainer.new()
		grid.columns = 6 if list.size() > 6 else list.size()
		_sel_box.add_child(grid)
		for t in by:
			for e in by[t]:
				grid.add_child(_group_card(t, [e], 62 if list.size() <= 6 else 52))
	else:
		for t in by:
			_sel_box.add_child(_group_card(t, by[t], 74))
	if by.size() == 1:
		var l := UI.label(_count(list.size(), by.keys()[0]), 19, UI.TEXT, true)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_sel_box.add_child(l)


func _num(x: float) -> String:
	return str(snappedf(x, 0.1)).trim_suffix(".0")


func _count(n: int, t: String) -> String:
	var s: String = DB.info(t).name
	if n != 1 and not s.ends_with("s"):
		s = s.trim_suffix("y") + "ies" if s.ends_with("y") else s + "s"
	return "%d %s" % [n, s]


func _group_card(t: String, group: Array, size: float) -> Control:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 3)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	var p := _portrait(t, size)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(p)
	var bar := _bar(UI.GOOD.darkened(0.15), Vector2(size, 6))
	b.add_child(bar)
	_live.append(func():
		var hp := 0.0
		var full := 0.0
		for e in group:
			if Entity.ok(e):
				hp += e.hp
				full += e.max_hp
		bar.value = hp / maxf(1.0, full))
	if group.size() > 1 or size > 70:
		var l := UI.label(_count(group.size(), t), 15, UI.TEXT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)
	b.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: c.select(group))
	_tooltip(b, func(): return "[b]%s[/b]\nClick to select only %s." % [DB.info(t).name, "these" if group.size() > 1 else "this one"])
	return b


# ------------------------------------------------------------------ messages
func _on_message(s: String, col: Color) -> void:
	if s.begins_with("Courier down"):
		step_done("courier")
	if s == "The hive is attacking":
		_wave_from = _hive_side()
		_wave_until = w.time + 50.0
		banner("The hive is attacking", "It comes from the %s. Follow the red arrow." % compass(_wave_from - World.START))
		Sfx.play("horn")
	elif s == "Your base is under attack":
		banner(s, "Press Space to go there")
	elif s.begins_with("Stage %d:" % Run.stage) or s.begins_with("Hive destroyed!"):
		pass       # StageShow says it, bigger
	elif col.r > 0.9 and col.g < 0.5 and col.b < 0.45:
		alert(s)
	else:
		log_message(s, col)


func banner(title: String, note: String) -> void:
	_banner_text.text = title
	_banner_note.text = note
	_banner.visible = true
	_banner.modulate = Color(2.0, 1.6, 1.6, 1.0)
	if _banner_tw:
		_banner_tw.kill()
	_banner_tw = _banner.create_tween()
	_banner_tw.tween_property(_banner, "modulate", Color.WHITE, 0.5)
	_banner_tw.tween_interval(4.5)
	_banner_tw.tween_property(_banner, "modulate:a", 0.0, 0.5)
	_banner_tw.tween_callback(func(): _banner.visible = false)


## "north-east" for a direction on the map, whose top is north.
static func compass(v: Vector2) -> String:
	return ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"][posmod(roundi(v.angle() / (TAU / 8.0)), 8)]


## The hive building closest to the base: attacks start around there.
func _hive_side() -> Vector2:
	var best := Vector2(100, 28)
	var bd := INF
	for e in w.ents:
		if e.team == DB.ENEMY and e.type in ["heart", "spawner"] and e.pos.distance_to(World.START) < bd:
			bd = e.pos.distance_to(World.START)
			best = e.pos
	return best


## Where to point the red arrow: the front of the attack while it is on its way, INF when there is none.
func incoming() -> Vector2:
	return _wave_from if w.time < _wave_until and w.phase == World.Phase.PLAY else Vector2.INF


## Follows an announced attack, and sets the music. Once it has reached the base, the fight speaks for itself.
func _watch_attack() -> void:
	_hot = 0
	var sum := Vector2.ZERO        # the middle of everything on the move, so that one stray doesn't turn the arrow
	var n := 0
	var close := INF
	for e in w.ents:
		if e.seen and w.time - e.last_hit < 2.5:
			_hot += 1
		if e.team == DB.ENEMY and not e.is_building and e.moving and e.d.get("cost", 0) > 0:
			sum += e.pos
			n += 1
			close = minf(close, e.pos.distance_to(World.START))
	Sfx.heat(1.0 if w.phase == World.Phase.PLAY and (_hot >= 4 or Entity.ok(w.boss)) else 0.0)
	if w.time < _wave_until and n > 0:
		_wave_from = sum / n
		if close < 17.0:
			_wave_until = -1.0


## Hints about what this player leaves undone. Each comes once in a while, never two at a time.
func _give_advice() -> void:
	if w.phase != World.Phase.PLAY or not Settings.value("hints"):
		return
	if c.idle_workers().is_empty():
		_idle_since = -1.0
	elif _idle_since < 0:
		_idle_since = w.time
	var buying := w.ents.any(func(e): return e.team == DB.PLAYER and not e.is_building and e.order_kind() == "buy")
	if buying and _advice.visible and _advice.text == CHEST_HINT:       # someone is on the way: enough said
		_advice_tw.kill()
		_advice.visible = false
	if w.time < _advice_t or show.talking():
		return
	var used := w.supply_used()
	var cap := w.supply_cap()
	if Run.ore < 50 and Run.credits >= 150 and w.nearest_node(World.START, "ore", 26.0) == null:
		advise("dry", "The crystals at home are used up. Buy ore with credits (B), or build a Core at new ones.", 60.0)
	elif used >= cap and cap < 150 and not w.mine("habitat").any(func(b): return b.progress < 1.0) and w.mine().any(func(e): return e.is_building and e.d.has("trains") and not e.d.has("research")):
		advise("supply", "Supply is full, so nothing can be trained. Build a Habitat (Rig, then Q).", 45.0)
	elif _idle_since >= 0 and w.time - _idle_since > 6.0:
		var n := c.idle_workers().size()
		advise("idle", "%d Rig%s nothing to do. Press Tab, then right-click ore." % [n, " has" if n == 1 else "s have"], 60.0)
	elif _hot > 0:
		return            # no small talk in a fight
	elif Run.stage <= 2 and w.chests.any(func(x): return x.known and x.cost <= Run.credits) and not buying:
		advise("chest", CHEST_HINT, 90.0)
	elif Run.stage <= 2 and Run.ore > 450:
		advise("ore", "%d ore is lying around. Build, train, or sell some for chests (G)." % Run.ore, 90.0)


func advise(key: String, text: String, again: float) -> void:
	if w.time < _advised.get(key, -1.0):
		return
	_advised[key] = w.time + again
	_advice_t = w.time + 9.0
	_advice.text = text
	_advice.visible = true
	_advice.modulate.a = 0.0
	if _advice_tw:
		_advice_tw.kill()
	_advice_tw = _advice.create_tween()
	_advice_tw.tween_property(_advice, "modulate:a", 1.0, 0.3)
	_advice_tw.tween_interval(6.0)
	_advice_tw.tween_property(_advice, "modulate:a", 0.0, 0.6)
	_advice_tw.tween_callback(func(): _advice.visible = false)


## The stage is won: LIFT OFF, and a moment later what it brought and what comes next.
func _on_cleared() -> void:
	_lift.visible = true
	if _hints:
		_hints.visible = false         # no Couriers left to kill here; the next stage brings the list back
	_banner.visible = false
	_hive_card.visible = false
	Sfx.heat(0.0)
	var tw := _summary.create_tween()
	tw.tween_interval(2.4)
	tw.tween_callback(_show_summary)


func _show_summary() -> void:
	if w.phase != World.Phase.CLEARED:
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_summary.add_child(v)
	var title := UI.label("%s is yours" % w.stage.name if not joined_late else "%s, since you joined" % w.stage.name, 26, UI.GOOD, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(Summary.make(self, at_start))
	var next: Dictionary = DB.STAGES[mini(Run.stage, DB.STAGES.size() - 1)]
	var l := UI.label("Next: %s. %s.\nBase, army, items and money all come along. Open what chests you can before you go." % [next.name, StageShow.goal(next)], 16, UI.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	_summary.visible = true
	_summary.modulate.a = 0.0
	var tw := _summary.create_tween()
	tw.tween_property(_summary, "modulate:a", 1.0, 0.4)
	tw.tween_interval(11.0)                        # then it makes room: there may be chests left to open
	tw.tween_property(_summary, "modulate:a", 0.0, 0.8)
	tw.tween_callback(func(): _summary.visible = false)


## Warnings and refusals: one line above the selection panel.
func alert(s: String) -> void:
	_alert.text = s
	_alert.modulate.a = 1.0
	if _alert_tw:
		_alert_tw.kill()
	_alert_tw = _alert.create_tween()
	_alert_tw.tween_interval(2.4)
	_alert_tw.tween_property(_alert, "modulate:a", 0.0, 0.5)


func log_message(s: String, col: Color) -> void:
	var live := _log.get_children().filter(func(n): return not n.is_queued_for_deletion())
	for n in live:
		if n.text == s:
			n.queue_free()
	while live.size() > 4:
		live.pop_front().queue_free()
	var l := UI.label(s, 16, col, true)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 7)
	_log.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


## The host turned an order down.
func _on_refused(text: String) -> void:
	if text != "":
		alert(text)
	Sfx.play("deny")


func _on_run_over(_won: bool) -> void:
	over = true
	_lift.visible = false
	_banner.visible = false
	_summary.visible = false
	_advice.visible = false
	Sfx.heat(0.0)
	c.cancel_mode()


func _on_item(id: String, enemy: bool) -> void:
	if enemy:
		_flash_hive(id)
		return
	_toasts.append(id)
	if _toasts.size() == 1:
		_next_toast()


func _next_toast() -> void:
	if _toasts.is_empty():
		return
	var id: String = _toasts[0]
	var d := DB.item(id)
	var col: Color = DB.TIER_COLORS[d.tier]
	if d.tier > 0:
		Sfx.play("legend")
	var p := UI.panel(Color(col.darkened(0.86), 0.97), col, 3 if d.tier > 0 else 2, 13, 18)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	var pic := UI.image(UI.icon(id), 84, col)
	pic.pivot_offset = Vector2(42, 42)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pic)
	var v := VBoxContainer.new()
	h.add_child(v)
	var have := Run.count(DB.PLAYER, id)
	v.add_child(UI.label("New item: %s" % DB.TIER_NAMES[d.tier].to_lower() + ("  (you have %d, they add up)" % have if have > 1 else ""), 16, col, true))
	v.add_child(UI.label(d.name, 32, UI.TEXT, true))
	var text := UI.label(d.desc, 19, UI.TEXT)
	if text.get_minimum_size().x > 540:      # a wider one would push into the panels at the sides
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 540
	v.add_child(text)
	var who: Array = d.get("roles", []).map(func(r): return DB.ROLES[r])
	if not who.is_empty():
		v.add_child(UI.label("\n".join(who), 15, UI.DIM))
	_toast_box.add_child(p)
	p.modulate = Color(2.5, 2.5, 2.5, 0.0)
	pic.scale = Vector2.ONE * 0.3
	pic.create_tween().tween_property(pic, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw := p.create_tween()
	tw.tween_property(p, "modulate", Color.WHITE, 0.3)
	tw.tween_interval((4.0 + d.tier) if _toasts.size() < 3 else 1.4)
	tw.tween_property(p, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func(): p.queue_free(); _toasts.pop_front(); _next_toast())
