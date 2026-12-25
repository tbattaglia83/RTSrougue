class_name Hud
extends CanvasLayer

signal quit_to_menu

const CARD_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_A, KEY_S, KEY_D, KEY_F, KEY_Z, KEY_X, KEY_C, KEY_V]
const BUILD_LIST := [["cottage", KEY_Q], ["barracks", KEY_W], ["siege_yard", KEY_E], ["watchtower", KEY_R], ["keep", KEY_F],
	["wall", KEY_D], ["roost", KEY_Z], ["smithy", KEY_X], ["beacon", KEY_C], ["catapult", KEY_V]]

const MID_W := 644.0            # the part between the map and the commands
const MAP_SIDE := [236.0, 300.0, 380.0]     # the map with its frame, see Settings
const MID_H := 194.0            # its height between the map and the commands
const END_H := 236.0            # and at the end with the commands
const CARD_W := 300.0           # width of the end with the commands

var w: World
var c: Controls
var root: Control
var overlay: Overlay
var minimap: Minimap

var _res := {}
var _said := {}                # what the counters on the sign show now: they tick towards the truth
var _coin_t := 0.0
var _obj: VBoxContainer
var _hints: PanelContainer        # first steps, stage 1 only
var _hint_rows := {}               # step id -> its row
var _steps_done := {}
var _hints_count: Label
var _items_row: Control         # the shelf along the bottom bar
var _enemy_box: PanelContainer   # the orc's face with the count of their items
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
var _quick: VBoxContainer       # buttons that show while nothing can be commanded
var _col: Control               # the column at the top middle
var _people := ""              # who the bar shows while nothing is selected
var _advice_box: PanelContainer
var _toast_box: CenterContainer
var _toasts: Array = []
var _lift: Button
var _boss_box: Control
var _boss_bar: ProgressBar
var _boss_name: Label
var _idle: Button
var board: ChoiceBoard         # cards to choose from
var hero_slot: HeroSlot
var frozen := false            # time stands still, but orders can be given. Only for someone who plays alone
var _pace_box: Control
var _pace_buttons := {}        # speed (0 = frozen) -> button
var _still: Control            # the words that say so
var horn: Array = []           # the two slots of the horn of command
var _bar: Control
var _mid: Control
var _map_frame: Control
var _news: Control
var _words: Control
var _pause: Control
var _ask: Control               # "end this run?"
var _sure: Label
var _pause_row: Control
var _pause_title: Label
var _sound: Button
var _t := 0.0
var _sel_dirty := true
var over := false              # the run has ended
var _t2 := 0.07                # the notice and the hints, never in the same frame as the commands
var ready_in := {}              # ability -> [seconds until the first of the selected can use it, share of its wait]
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
	add_to_group("hud")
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
	c.mining_ordered.connect(func(kind): step_done("mine" if kind == "gold" else "wood"))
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
	var ears := WorldSound.new()
	add_child(ears)
	ears.setup(w, c)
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
	# goods, on a sign that hangs from the top of the screen
	var bar := UI.board("sign")
	bar.custom_minimum_size = Vector2(500, 100)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	bar.add_child(row)
	for r in [["gold", "gold", UI.ORE, "[b]Gold[/b]\nPays for buildings, units and chests alike. Villagers fetch it from the gold mine, and dead Loot runners drop theirs."],
			["wood", "wood", UI.FLUX, "[b]Wood[/b]\nFor buildings, Friars and everything with wheels or wings. Villagers chop it; a tree that is used up falls and leaves open ground."],
			["supply", "supply", UI.TEXT, "[b]Supply[/b]\nUsed / available. Build Cottages for more."]]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 5)
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_child(UI.image(UI.icon(r[1]), 40))
		var l := UI.label("0", 25, r[2], true)
		UI.loose(l, 6)
		l.custom_minimum_size.x = 72
		cell.add_child(l)
		row.add_child(cell)
		_tooltip(cell, func(): return r[3])
		_res[r[0]] = l
	_place(bar, Control.PRESET_CENTER_TOP, Vector2(0, -16))
	_place(_build_pace(), Control.PRESET_CENTER_TOP, Vector2(330, 4))

	if Run.stage == 1 and not tips_off():
		_place(_build_hints(), Control.PRESET_TOP_RIGHT, Vector2(-10, 8))

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 4)
	var p := UI.board("notice")
	p.custom_minimum_size.x = 272
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_obj = VBoxContainer.new()
	_obj.add_theme_constant_override("separation", 1)
	p.add_child(_obj)
	left.add_child(p)
	left.add_child(Roster.new())
	_build_hive_list(left)
	_place(left, Control.PRESET_TOP_LEFT, Vector2(8, 8))


const PACES := [[0.0, "freeze", "Stand still", "P", "Time stops, but you can still look around and give orders."],
	[0.5, "slow", "Half speed", "-", "For the busy moments."],
	[1.0, "play", "Normal speed", "", "The way it's meant to be played."],
	[2.0, "fast", "Double speed", "+", "For the quiet ones."]]


## Speed of the game, for someone who plays alone.
func _build_pace() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	for x in PACES:
		var b := UI.button("", 14)
		b.icon = UI.icon(x[1])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 24)
		b.custom_minimum_size = Vector2(42, 38)
		b.pressed.connect(set_pace.bind(x[0]))
		row.add_child(b)
		_pace_buttons[x[0]] = b
		_tooltip(b, func(): return "[b]%s[/b]  %s\n%s" % [x[2], _key(x[3]) if x[3] != "" else "", x[4]])
	_pace_box = row
	return row


func _alone() -> bool:
	return Run.players.size() < 2 and not w.puppet and w.events == null


## 0 freezes the game and lets it go again; anything else is how fast it runs.
func set_pace(k: float) -> void:
	if not _alone() or over or not c.can_command() or get_tree().paused:
		return
	Sfx.play("click")
	if k == 0.0:
		_freeze(not frozen)
		return
	Run.pace = k
	_freeze(false)


func faster(by: int) -> void:
	var steps := [0.5, 1.0, 2.0]
	set_pace(steps[clampi(steps.find(Run.pace) + by, 0, 2)])


func _freeze(on: bool) -> void:
	if on == frozen:
		return
	frozen = on
	w.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_PAUSABLE


## Keeps the clock of the game at what was chosen, and at 1 whenever it isn't only this player's.
func _tick_pace() -> void:
	var may := _alone() and c.can_command() and not over
	if not may:
		if frozen:
			_freeze(false)
		if _pace_box.visible:
			Engine.time_scale = 1.0
	elif not w.fx.is_slow() and Engine.time_scale != Run.pace:
		Engine.time_scale = Run.pace
	_pace_box.visible = may
	_still.visible = frozen
	for k in _pace_buttons:
		_pace_buttons[k].modulate = Color(1.25, 1.2, 1.0) if (k == 0.0 and frozen) or (k == Run.pace and not frozen) else Color(0.62, 0.6, 0.58)


func _exit_tree() -> void:
	if is_instance_valid(_pace_box) and _pace_box.visible:
		Engine.time_scale = 1.0


## The face of the enemy with a count. The full list opens beside it.
func _build_hive_list(left: Control) -> void:
	_enemy_box = UI.board("tab")
	_enemy_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_enemy_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_enemy_box.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: pin_hive_list())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	_enemy_box.add_child(row)
	var seal := UI.image(UI.art("seal"), 46)
	seal.add_child(UI.image(UI.icon("hive"), 0))
	seal.get_child(0).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	row.add_child(seal)
	_enemy_count = UI.loose(UI.label("0", 24, UI.TEXT, true), 5)
	row.add_child(_enemy_count)
	_enemy_new = UI.label("", 16, UI.GOLD, true)
	_enemy_new.visible = false
	row.add_child(_enemy_new)
	left.add_child(_enemy_box)
	_hive_card = UI.board("paper")
	_hive_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hive_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hive_card.visible = false
	left.add_child(_hive_card)

	_enemy_list = UI.board("panel")
	_enemy_list.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_enemy_list.add_child(v)
	v.add_child(UI.label("What the orcs have bought", 22, Color("ff8f6a"), true))
	_enemy_rows = GridContainer.new()
	_enemy_rows.add_theme_constant_override("h_separation", 20)
	_enemy_rows.add_theme_constant_override("v_separation", 6)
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
		var chip := _item_chip(id, count, 38)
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
		_enemy_rows.add_child(UI.label("Nothing yet. Their loot runners buy chests: stop them.", 16, UI.TEXT))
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
		_enemy_hint.text = "Pinned. Click the orc to close." if hive_pinned else "Click the orc to keep this open."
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
	var pic := UI.image(UI.icon(id), 58)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -1)
	row.add_child(v)
	v.add_child(UI.label("The orcs opened a chest", 15, UI.INK_RED, true))
	v.add_child(UI.label(d.name + ("  x%d" % Run.count(DB.ENEMY, id) if Run.count(DB.ENEMY, id) > 1 else ""), 21, UI.INK, true))
	var t := UI.label(d.desc, 16, UI.INK)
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
	["mine", "Mine gold", "Select a Villager and right-click the gold mine."],
	["wood", "Chop wood", "Select a Villager and right-click a tree."],
	["cottage", "Build a Cottage", "Villager, then Q. Every unit needs supply."],
	["barracks", "Build a Barracks", "Villager, then W. Your army comes from here."],
	["crossbow", "Train 4 Crossbowmen", "Barracks, then Q. Footmen (W) shield them from the front."],
	["chest", "Open a chest", "Select a unit and right-click a chest you have the gold for."],
	["tech", "Add a Smithy, Beacon or Catapult", "Villager, then X, C or V. Point at a button to see what it does."],
	["runner", "Kill a Loot runner", "The orcs buy chests too. Stop their runner and take the gold."],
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
	_hints = UI.board("scroll")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_hints.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := UI.label("First steps", 22, UI.INK_RED, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var b := UI.button("Hide", 13)
	b.pressed.connect(func(): set_tips_off(true); _hints.queue_free(); _hints = null)
	top.add_child(b)
	_hints_count = UI.label("", 16, UI.INK_DIM)
	top.add_child(_hints_count)
	top.move_child(_hints_count, 1)
	top.add_theme_constant_override("separation", 10)
	for s in STEPS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var pic := UI.image(UI.icon("todo"), 22)
		pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pic.custom_minimum_size.y = 26
		row.add_child(pic)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -2)
		row.add_child(words)
		words.add_child(UI.label(s[1], 18, UI.INK, true))
		var how := UI.label(s[2], 16, UI.INK_DIM)
		how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		how.custom_minimum_size.x = 286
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
	if _hints == null or _steps_done.has(id) or not _hint_rows.has(id):
		return
	_steps_done[id] = true
	var row: Node = _hint_rows[id]
	row.get_child(0).texture = UI.icon("done")
	UI.ink(row.get_child(1).get_child(0), UI.INK_GREEN)
	row.modulate.a = 1.0
	Sfx.play("quill")
	_show_steps(id)
	_pop(row.get_child(0), 1.9)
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
	for u in w.mine("villager"):       # they start working by themselves
		if u.cargo > 0 and u.cargo_kind == "wood":
			step_done("wood")
	for t in ["cottage", "barracks"]:
		if w.has_ready(t):
			step_done(t)
	var n := w.mine("crossbow").size()
	if n >= 4:
		step_done("crossbow")
	if Run.chests > 0:
		step_done("chest")
	if ["smithy", "beacon", "catapult", "roost"].any(func(t): return w.has_ready(t)):
		step_done("tech")


## One piece of furniture at the bottom, in the middle: the map in its frame, the shelf with the items over
## the cloth where the selection shows, and the board with the commands. The battle goes on beside it.
func _build_bottom() -> void:
	var bar := Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(map_side() + MID_W + CARD_W, END_H)
	_bar = bar
	_place(bar, Control.PRESET_CENTER_BOTTOM, Vector2.ZERO)
	var mid := Panel.new()
	mid.add_theme_stylebox_override("panel", UI.box("bar_mid"))
	bar.add_child(mid)
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mid = mid
	mid.offset_left = map_side() - 14
	mid.offset_right = -CARD_W + 14
	mid.offset_top = END_H - MID_H
	_items_row = Control.new()
	_items_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(_items_row)
	_items_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_items_row.offset_left = 40
	_items_row.offset_right = -40
	_items_row.offset_top = 2
	_items_row.offset_bottom = 46
	_items_row.resized.connect(_lay_items)
	_sel_panel = PanelContainer.new()
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 10
	empty.content_margin_right = 10
	_sel_panel.add_theme_stylebox_override("panel", empty)
	mid.add_child(_sel_panel)
	_sel_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sel_panel.offset_left = 15        # the cloth goes on a little under the map and the commands
	_sel_panel.offset_right = -15
	_sel_panel.offset_top = 50
	_sel_panel.offset_bottom = -13
	_sel_box = HBoxContainer.new()
	_sel_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_sel_box.add_theme_constant_override("separation", 12)
	_sel_panel.add_child(_sel_box)

	var mp := Panel.new()          # keeps clicks on the frame away from the battle
	mp.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	minimap = Minimap.new()
	minimap.clip_contents = true
	minimap.setup(w, c)
	minimap.hud = self
	mp.add_child(minimap)
	var rim := UI.image(UI.art("bar_left"), 0)
	mp.add_child(rim)
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(mp)
	_map_frame = mp

	# news at the left edge, ending above the bar, so it never touches it on a narrow screen either
	var news := VBoxContainer.new()
	news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	news.add_theme_constant_override("separation", 6)
	_log = VBoxContainer.new()
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.add_theme_constant_override("separation", 2)
	news.add_child(_log)
	_idle = UI.button("", 16)
	_idle.icon = UI.icon("idle")
	_idle.expand_icon = true
	_idle.add_theme_constant_override("icon_max_width", 26)
	_idle.custom_minimum_size = Vector2(190, 0)
	_idle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_idle.pressed.connect(c.next_idle)
	news.add_child(_idle)
	_place(news, Control.PRESET_BOTTOM_LEFT, Vector2(8, -map_side() - 10))
	_news = news
	_tooltip(_idle, func(): return "[b]Idle Villagers[/b]  %s\nJump to one with nothing to do." % _key("Tab"))

	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 6)
	_advice_box = UI.board("paper")
	_advice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_advice_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_advice_box.visible = false
	_advice = UI.label("", 17, UI.INK, true)
	_advice.visible = false
	_advice_box.add_child(_advice)
	words.add_child(_advice_box)
	_alert = UI.loose(UI.label("", 21, UI.BAD, true), 9)
	_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_child(_alert)
	_place(words, Control.PRESET_CENTER_BOTTOM, Vector2((map_side() - CARD_W) / 2, -MID_H - 4))
	_words = words

	var cp := UI.board("bar_right", 27)
	cp.get_theme_stylebox("panel").zoom = 0.9
	bar.add_child(cp)
	cp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cp.offset_left = -CARD_W
	cp.anchor_left = 1.0
	var both := Control.new()
	both.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cp.add_child(both)
	_card = GridContainer.new()
	_card.columns = 4
	_card.add_theme_constant_override("h_separation", 4)
	_card.add_theme_constant_override("v_separation", 4)
	for i in 12:
		var b := CardButton.new()
		b.key = CARD_KEYS[i]
		b.pressed.connect(func(): run_action(b.key))
		_card.add_child(b)
		_slots.append(b)
		_tooltip(b, func(): return b.action.get("tip", ""))
	both.add_child(_card)
	# nothing to command: the board offers what is always useful
	_quick = VBoxContainer.new()
	_quick.add_theme_constant_override("separation", 5)
	both.add_child(_quick)
	_quick.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quick.alignment = BoxContainer.ALIGNMENT_CENTER
	for q in [["Whole army", "F2", "attack", _pick_army], ["Go home", "Space", "supply", c.go_home], ["Pause, settings", "Esc", "stop", toggle_pause]]:
		var b := UI.button("%s  [%s]" % [q[0], q[1]], 17)
		b.icon = UI.icon(q[2])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 34)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(q[3])
		_quick.add_child(b)

	for i in 2:
		var h := HornSlot.new()
		bar.add_child(h)
		h.setup(self, i)
		horn.append(h)
	hero_slot = HeroSlot.new()
	bar.add_child(hero_slot)
	hero_slot.setup(self)
	fit_map()

	_tip = UI.board("paper")
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_text = RichTextLabel.new()
	_tip_text.bbcode_enabled = true
	_tip_text.fit_content = true
	_tip_text.custom_minimum_size.x = 316
	_tip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_text.add_theme_font_override("normal_font", UI.font)
	_tip_text.add_theme_font_override("bold_font", UI.bold)
	_tip_text.add_theme_font_size_override("normal_font_size", 17)
	_tip_text.add_theme_font_size_override("bold_font_size", 20)
	_tip_text.add_theme_color_override("default_color", UI.INK)
	_tip.add_child(_tip_text)


static func map_side() -> float:
	return MAP_SIDE[clampi(Settings.value("map"), 0, 2)]


## Lays the bar out around the map, whose size is a setting.
func fit_map() -> void:
	var side := map_side()
	var wide := side + MID_W + CARD_W
	_bar.custom_minimum_size.x = wide
	_bar.offset_left = -wide / 2
	_bar.offset_right = wide / 2
	_mid.offset_left = side - 14
	_map_frame.position = Vector2(0, END_H - side)
	_map_frame.size = Vector2(side, side)
	var rim := side * 21.0 / 236.0
	minimap.position = Vector2(rim, rim)
	minimap.size = Vector2.ONE * (side - rim * 2)
	_news.offset_bottom = -side - 10
	_news.offset_top = _news.offset_bottom - _news.get_combined_minimum_size().y
	var half := _words.get_combined_minimum_size().x / 2
	_words.offset_left = (side - CARD_W) / 2 - half
	_words.offset_right = (side - CARD_W) / 2 + half
	hero_slot.position = Vector2(-HeroSlot.SIDE - 6, END_H - HeroSlot.SIDE - 4)
	for i in horn.size():
		horn[i].position = Vector2(wide + 6, END_H - (HornSlot.SIDE + 4) * (i + 1))


## A key, as tooltips write it.
static func _key(k: String) -> String:
	return "[color=#a01a10][%s][/color]" % k


## One column at the top: warnings, boss bar, LIFT OFF, new items. Being one column, they can't overlap.
func _build_center() -> void:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)

	_banner = UI.board("flag_red")
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner.visible = false
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 14)
	_banner.add_child(strip)
	strip.add_child(UI.image(UI.icon("hive"), 60))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -3)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.add_child(words)
	_banner_text = UI.loose(UI.label("", 28, Color("fff0d2"), true), 6)
	words.add_child(_banner_text)
	_banner_note = UI.label("", 17, Color("ffd3b0"))
	words.add_child(_banner_note)
	col.add_child(_banner)

	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.add_theme_constant_override("separation", -2)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	var face := UI.picture(Portraits.of("boss"), 78, "red")
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(face)
	var beside := VBoxContainer.new()
	beside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beside.alignment = BoxContainer.ALIGNMENT_CENTER
	beside.add_theme_constant_override("separation", -2)
	row.add_child(beside)
	_boss_box.add_child(row)
	_boss_name = UI.loose(UI.label("", 21, Color("ffb08a"), true))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	beside.add_child(_boss_name)
	_boss_bar = UI.gauge(Color("e0301c"), Vector2(620, 20))
	beside.add_child(_boss_bar)
	_boss_bar.draw.connect(func():                    # where it shuts its gates
		for k in [0.33, 0.66]:
			_boss_bar.draw_rect(Rect2(_boss_bar.size.x * k - 1.5, 2, 3, _boss_bar.size.y - 4), Color(0.1, 0.05, 0.02, 0.75)))
	col.add_child(_boss_box)

	_lift = UI.button("LIFT OFF", 32, "blue")
	_lift.custom_minimum_size = Vector2(400, 76)
	_lift.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_lift.visible = false
	_lift.pressed.connect(lift_off)
	col.add_child(_lift)
	_tooltip(_lift, func(): return "[b]Lift off[/b]  %s\nYour whole base and every unit flies to the next land. Gold, wood and items come too." % _key("L"))

	board = ChoiceBoard.new()
	board.setup(self)
	col.add_child(board)

	_summary = UI.board("panel")
	_summary.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_summary.visible = false
	_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_summary, Control.PRESET_TOP_RIGHT, Vector2(-14, 96))     # beside the two flights

	_still = UI.board("paper")
	_still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_still.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_still.visible = false
	_still.add_child(UI.label("Time stands still. Give your orders, then press P", 19, UI.INK, true))
	col.add_child(_still)

	_toast_box = CenterContainer.new()
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_toast_box)
	_place(col, Control.PRESET_CENTER_TOP, Vector2(0, 82))
	_col = col
	root.add_child(_enemy_list)
	root.add_child(_tip)





func _build_pause() -> void:
	_pause = ColorRect.new()
	_pause.color = UI.SHADE
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.visible = false
	root.add_child(_pause)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(cc)
	var p := UI.board("panel")
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	_pause_title = UI.label("Paused", 40, UI.GOLD, true)
	_pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_pause_title)
	v.add_child(help_text())
	var h := HBoxContainer.new()
	_pause_row = h
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var a := UI.button("Resume", 21, "blue")
	a.pressed.connect(toggle_pause)
	h.add_child(a)
	_sound = UI.button("", 21)
	var m := _sound
	m.pressed.connect(_toggle_sound)
	h.add_child(m)
	var set_ := UI.button("Settings", 21)
	set_.pressed.connect(open_settings)
	h.add_child(set_)
	var q := UI.button("Quit to menu", 21, "red")
	q.pressed.connect(ask_to_quit.bind(true))
	h.add_child(q)
	_ask = VBoxContainer.new()
	_ask.visible = false
	_ask.add_theme_constant_override("separation", 10)
	v.add_child(_ask)
	var sure := UI.label("", 21, UI.GOLD, true)
	_sure = sure
	sure.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask.add_child(sure)
	var two := HBoxContainer.new()
	two.alignment = BoxContainer.ALIGNMENT_CENTER
	two.add_theme_constant_override("separation", 10)
	_ask.add_child(two)
	var stay := UI.button("Keep playing", 21, "blue")
	stay.pressed.connect(ask_to_quit.bind(false))
	two.add_child(stay)
	var go := UI.button("Leave", 21, "red")
	go.pressed.connect(func(): get_tree().paused = false; quit_to_menu.emit())
	two.add_child(go)


## Leaving gives up at least what was done on this land, so it takes two clicks.
func ask_to_quit(on: bool) -> void:
	if on:
		_sure.text = "Leave now? The others play on without you." if w.puppet else \
			"Leave now? You can go on later from the landing on this land." if Choices.keep and SaveGame.has_this() else "Leave now? This run is lost if you do."
	_ask.visible = on
	_pause_row.visible = not on


## Playing alone, the game waits while you look at another window.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(w) and is_inside_tree() and (Settings.owns_screen() or Controls.focus_for_tests) \
			and Run.players.size() == 1 and w.paused_by < 0 and not over and w.phase != World.Phase.OVER and (frozen or w.process_mode != Node.PROCESS_MODE_DISABLED):
		toggle_pause()


static func help_text() -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.custom_minimum_size.x = 640
	t.add_theme_font_override("normal_font", UI.font)
	t.add_theme_font_override("bold_font", UI.bold)
	t.add_theme_font_size_override("normal_font_size", 18)
	t.add_theme_color_override("default_color", UI.TEXT)
	t.add_theme_constant_override("line_separation", 4)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := [
		["Left click / drag", "Select. Double-click picks all of that type"],
		["Right click", "Move, attack, mine, chop, repair, or open a chest"],
		["A then click", "Move, but fight everything on the way"],
		["T / G", "Blow the horn of command, then click a place"],
		["Q W E R ...", "The buttons at the bottom right"],
		["Arrows, screen edge", "Move the camera. Wheel zooms"],
		["Tab / F2 / H / Space", "Idle Villager / whole army / hero / base or latest attack"],
		["Ctrl+1..9, 1..9", "Save and recall a group"],
		["Hold Shift", "Queue orders, add to the selection, train 5"],
		["P / - and +", "Alone: time stands still while you give orders / slower and faster"],
		["B / N", "With friends: point at a place, \"Attack here\" or \"Help!\""],
		["Esc / M / F11", "Pause / sound on or off / full screen"],
	]
	var s := "[table=2]"
	for r in rows:
		s += "[cell padding=0,2,24,2][color=#ffcc4d]%s[/color][/cell][cell padding=0,2,0,2]%s[/cell]" % r
	t.text = s + "[/table]"
	return t


# ------------------------------------------------------------------- actions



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
	ask_to_quit(false)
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
			if ev.keycode == KEY_P and _alone() and not get_tree().paused:
				set_pace(0.0)
				return
			if is_instance_valid(_settings):
				_settings.close()
			elif _ask.visible and _pause.visible:
				ask_to_quit(false)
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
		KEY_L: lift_off()
		KEY_T: horn[0].press()
		KEY_G: horn[1].press()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: faster(1)
		KEY_MINUS, KEY_KP_SUBTRACT: faster(-1)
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
			var keys := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_F, KEY_Z, KEY_X, KEY_C]
			var seen := []
			for u in us:
				if u.ability != "" and not seen.has(u.ability):
					seen.append(u.ability)
			for i in seen.size():
				var id: String = seen[i]
				var ab: Dictionary = DB.ABILITIES[id]
				out[keys[i]] = {icon = id, tint = UI.GOLD, tip = "[b]%s[/b]\n%s\n[color=#6f4f2f]Recharge: %.1fs[/color]" % [ab.name, ab.desc, ab.cd * pow(0.8, Run.count(DB.PLAYER, "capacitor"))], ability = id, run = c.use_ability.bind(id)}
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
		var mine := ready.filter(func(b): return b.type in ["wall", "gate"])
		if not mine.is_empty() and mine.size() == ready.size():
			var plain := mine.filter(func(b): return b.type == "wall")
			if not plain.is_empty():
				out[KEY_Q] = {type = "gate", tip = "[b]Make it a gate[/b]\n%s\n[color=#8a5a00]%d gold[/color]   [color=#6b3d14]%d wood[/color]" % [DB.BUILDINGS.gate.desc, DB.GATE.gold, DB.GATE.wood],
					cost = DB.GATE, run = func():
						if not c.order({k = "gate", u = c.ids(plain)}) and w.why != "":
							alert(w.why)
							Sfx.play("deny")}
			out[KEY_V] = {icon = "tear_down", tint = UI.BAD, tip = "[b]Tear it down[/b]\nHalf the price comes back, less for a damaged piece.", run = func(): c.order({k = "tear", u = c.ids(mine)})}
		elif ready.is_empty():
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
	s += "[color=#8a5a00]%d gold[/color]" % d.gold
	if d.wood > 0:
		s += "   [color=#6b3d14]%d wood[/color]" % d.wood
	if DB.UNITS.has(t):
		s += "   %d supply" % d.supply
	elif DB.RESEARCH.has(t):
		s = s.replace("\n[color=#8a5a00]", "\nLevel %d of 3. Lasts the whole run.\n[color=#8a5a00]" % d.level)
	s += "   [color=#6f4f2f]%ds[/color]" % d.time
	var facts := _unit_facts(t, d)
	if facts != "":
		s += "\n[color=#6f4f2f]%s[/color]" % facts
	var missing := []
	if d.has("needs") and not w.has_ready(d.needs):
		missing.append("Build a %s first." % DB.info(d.needs).name)
	if not Run.can_afford(d):
		missing.append("You need %s more." % " and ".join([["gold", d.gold - Run.gold], ["wood", d.wood - Run.wood]].filter(func(x): return x[1] > 0).map(func(x): return "%d %s" % [x[1], x[0]])))
	if DB.UNITS.has(t) and w.supply_used() + d.supply > w.supply_cap():
		missing.append("No supply left: build a Cottage.")
	return s + ("\n[color=#a01a10]%s[/color]" % " ".join(missing) if missing else "")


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
	delta /= maxf(Engine.time_scale, 0.05)
	_tick_pace()
	_t -= delta
	if _sel_dirty:
		_sel_dirty = false
		_t = 0.0
		_refresh_selection()
	_count_goods(delta)
	var low := 82.0 + (show.words_h() if show and show.talking() else 0.0)      # the land's name goes above
	_col.offset_top = 82.0 if Entity.ok(w.boss) else move_toward(_col.offset_top, low, 900.0 * delta)     # a boss needs the room at once
	_point()
	if _tip.visible and _tip_owner:
		_tip.reset_size()
		var r := _tip_owner.get_global_rect()
		var vs := root.size
		var pos := Vector2(r.get_center().x - _tip.size.x / 2, r.position.y - _tip.size.y - 10)
		if pos.y < 6:
			pos.y = r.end.y + 10
		_tip.position = pos.clamp(Vector2(6, 6), vs - _tip.size - Vector2(6, 6))
	_tick_hive_list()
	_t2 -= delta
	if _t <= 0:
		_t = 0.15
		_slow_refresh()
	elif _t2 <= 0:
		_t2 = 0.15
		_slow_notices()
	for f in _live:
		f.call()
	ready_in.clear()             # once for all the buttons
	for u in c.sel:
		if Entity.ok(u) and not u.is_building and u.ability != "":
			var was: Array = ready_in.get(u.ability, [INF, 1.0])
			if u.ability_cd < was[0]:
				ready_in[u.ability] = [u.ability_cd, minf(1.0, u.ability_cd / DB.ABILITIES[u.ability].cd)]
	for b in _slots:
		b.tick(self)
	if _lift.visible:
		_lift.disabled = w.main_core() == null
		_lift.text = "LIFT OFF [L]   %d s" % ceili(w.phase_t) if not _lift.disabled else "Finish a Keep first"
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
	UI.ink(_res.supply, UI.BAD if used >= cap else UI.TEXT)
	if c.sel.is_empty() and c.sel_chest == null and _who() != _people:
		_sel_dirty = true
	var idle := c.idle_workers().size()
	_idle.visible = idle > 0 and w.phase != World.Phase.LANDING
	_idle.text = "%d idle  [Tab]" % idle
	var acts := _collect_actions()
	_actions = acts
	_card.visible = not acts.is_empty()
	_quick.visible = acts.is_empty()
	for b in _slots:
		var act: Dictionary = acts.get(b.key, {})
		b.set_action(act)
		b.locked = act.get("needs", "") != "" and not w.has_ready(act.needs)
	_refresh_tip()


func _slow_notices() -> void:
	_refresh_objectives()
	_check_steps()
	_watch_attack()
	_give_advice()


## The numbers on the sign run towards the truth, and jump a little when there is more.
func _count_goods(delta: float) -> void:
	_coin_t -= delta
	for k: String in ["gold", "wood"]:
		var now: int = Run.get(k)
		var was: float = _said.get(k, now)
		var v := move_toward(was, now, maxf(absf(now - was) * 9.0, 30.0) * delta)
		if not _said.has(k) or get_tree().paused:
			v = now
		if now > was + 0.5 and _coin_t <= 0.0:
			_coin_t = 0.9
			_fly(UI.icon(k), _home(), _res[k].get_parent().get_child(0))
		_said[k] = v
		_res[k].text = str(roundi(v))


## Where the first keep is on the screen, or the middle of it when that is out of sight.
func _home() -> Vector2:
	var core := w.main_core()
	if core == null:
		return root.size / 2
	var p := c.cam.unproject_position(Vector3(core.pos.x, 2.5, core.pos.y))
	return p if root.get_rect().has_point(p) else Vector2.INF


## A small picture that flies to `to`, which then hops.
func _fly(tex: Texture2D, from: Vector2, to: Control, size := 28.0) -> void:
	if from == Vector2.INF:
		_pop(to, 1.2)
		return
	var n := UI.image(tex, size)
	root.add_child(n)
	root.move_child(n, _pause.get_index())       # never in front of a board that covers the game
	n.size = Vector2.ONE * size
	n.pivot_offset = n.size / 2
	var a := from - n.size / 2
	var b := to.get_global_rect().get_center() - n.size / 2
	var bend := a.lerp(b, 0.4) + Vector2((a.y - b.y) * 0.25, -60)
	var tw := n.create_tween()
	tw.tween_method(func(t: float): n.position = a.bezier_interpolate(bend, bend, b, t), 0.0, 1.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(n, "scale", Vector2.ONE * 0.8, 0.65).from(Vector2.ONE * 1.3)
	var goal: WeakRef = weakref(to)       # the shelf may have been laid out anew by the time it lands
	tw.tween_callback(func():
		if goal.get_ref() != null:
			_pop(goal.get_ref(), 1.25)
		n.queue_free())


func _pick_army() -> void:
	c.select(c.army())


static func _pop(n: Control, by: float) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	n.pivot_offset = n.size / 2
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector2.ONE * by, 0.07)
	tw.tween_property(n, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The mouse pointer says what a click would do.
func _point() -> void:
	var on := get_viewport().gui_get_hovered_control()
	var kind := "point"
	if over or get_tree().paused or (on != null and on.mouse_filter == Control.MOUSE_FILTER_STOP):
		pass
	elif c.mode in ["attack", "horn"]:
		kind = "target"
	elif is_instance_valid(c.hover):
		if c.hover is Chest or c.hover is Find:
			kind = "hand"
		elif c.hover is ResourceNode:
			kind = "pick"
		elif c.hover is Entity and c.hover.team == DB.ENEMY:
			kind = "sword"
		elif c.hover is Building and c.hover.hp < c.hover.max_hp - 0.5 and not c.workers().is_empty():
			kind = "hammer"
	UI.pointer(kind)


## The notice at the top left: where we are, what is left to do, and when they come.
func _refresh_objectives() -> void:
	# picture (or ""), text, size, colour
	var rows := [["", "Land %d of 6" % Run.stage, 15, UI.INK_RED], ["", w.stage.name, 27, UI.INK]]
	if w.twist != "":
		rows.append([Choices.LANDS[w.twist].icon, Choices.LANDS[w.twist].name, 18, UI.INK_RED])
	if w.keep_t > 0.0:
		rows.append(["keep", "Finish a Keep: %d s left" % ceili(w.keep_t), 21, UI.INK_RED])
	match w.phase:
		World.Phase.CLEARED:
			rows.append(["done", "Spend what you can, then lift off", 17, UI.INK_GREEN])
		World.Phase.PLAY:
			if Run.is_boss_stage():
				if w.boss == null:
					rows.append(["hourglass", "It gets up in %d s" % maxi(0, ceili(w.ai.wave_t)), 19, UI.INK_RED])
				else:
					rows.append(["skull", "Topple it", 19, UI.INK])
			else:
				var o := w.objectives_left()
				for x in [["great_hall", o.great_hall], ["war_tent", o.war_tent]]:
					rows.append(["done" if x[1] <= 0 else x[0], "%s: %d left" % [DB.info(x[0]).name, x[1]] if x[1] > 0 else DB.info(x[0]).name, 18, UI.INK if x[1] > 0 else UI.INK_GREEN])
				var t := maxi(0, ceili(w.ai.wave_t))
				if t > 0:
					rows.append(["hourglass", "Next raid in %d:%02d" % [t / 60, t % 60], 18, UI.INK_RED if t < 15 else UI.INK])
				else:
					rows.append(["scope", "They are looking for you", 18, UI.INK_RED])
	var s := int(Run.time)
	rows.append(["", "Playing for %d:%02d" % [s / 60, s % 60], 15, UI.INK_DIM])
	while _obj.get_child_count() < rows.size():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 7)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(UI.image(null, 28))
		h.add_child(UI.label("", 16, UI.INK, true))
		_obj.add_child(h)
	for i in _obj.get_child_count():
		var h: Control = _obj.get_child(i)
		h.visible = i < rows.size()
		if not h.visible:
			continue
		var pic: TextureRect = h.get_child(0)
		var l: Label = h.get_child(1)
		pic.visible = rows[i][0] != ""
		if pic.visible:
			pic.texture = Portraits.of(rows[i][0]) if DB.BUILDINGS.has(rows[i][0]) else UI.icon(rows[i][0])
		if l.text != rows[i][1]:
			l.text = rows[i][1]
			l.add_theme_font_size_override("font_size", rows[i][2])
			UI.ink(l, rows[i][3])


## An item as a painted medal. The metal says how rare it is.
func _item_chip(id: String, count: int, size: float) -> Control:
	var d := DB.item(id)
	var p := UI.image(UI.art("medal_%d" % d.tier), size)
	var pic := UI.image(UI.icon(id), 0)
	p.add_child(pic)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(size * 0.13))
	if count > 1:
		var l := UI.loose(UI.label("x%d" % count if size > 30 else str(count), roundi(clampf(size * 0.4, 12, 16)), Color.WHITE, true), 6)
		p.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.pivot_offset = Vector2(size, size) / 2
	p.mouse_entered.connect(func(): p.scale = Vector2.ONE * 1.18; p.z_index = 1)
	p.mouse_exited.connect(func(): p.scale = Vector2.ONE; p.z_index = 0)
	_tooltip(p, func(): return "[b][color=#%s]%s[/color][/b]%s\n%s\n[color=#6f4f2f]%s[/color]" % [["2b190d", "2c6b1c", "a01a10"][d.tier], d.name, "  x%d" % count if count > 1 else "", d.desc, _item_notes(d)])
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
		_items_row.remove_child(n)
		n.queue_free()
	for id in Run.items:
		var chip := _item_chip(id, Run.items[id], 42 if Run.items.size() <= 20 else 23)
		_items_row.add_child(chip)
		if at_start.has("shown") and Run.items[id] > at_start.shown.get(id, 0):      # new: it glows for a while
			var tw := chip.create_tween()
			for i in 5:
				tw.tween_property(chip, "modulate", Color(1.9, 1.7, 1.3), 0.25)
				tw.tween_property(chip, "modulate", Color.WHITE, 0.45)
	at_start.shown = Run.items.duplicate()
	_lay_items()
	_refresh_hive_list()


## Side by side on the shelf, a bit closer when it gets crowded; more than 20 kinds go in two rows.
func _lay_items() -> void:
	var n := _items_row.get_child_count()
	var size := 42.0 if n <= 20 else 23.0
	var per := n if n <= 20 else maxi(1, ceili(n / 2.0))
	var step := minf(size + 4.0, (_items_row.size.x - size) / maxf(1.0, per - 1))
	for i in n:
		_items_row.get_child(i).position = Vector2(i % per * step, 0 if n <= 20 else (-1 if i < per else 22))
		_items_row.get_child(i).size = Vector2(size, size)


func _refresh_selection() -> void:
	for n in _sel_box.get_children():
		n.queue_free()
	_live = []
	var list := c.sel.filter(func(e): return Entity.ok(e))
	if list.is_empty() and c.sel_chest == null:
		_selection_none()
	elif c.sel_chest is Find:
		_selection_find(c.sel_chest)
	elif c.sel_chest:
		_selection_chest(c.sel_chest)
	elif list.size() == 1:
		_selection_one(list[0])
	elif list.size() > 1:
		_selection_many(list)


## Everyone there is, by kind, as text: tells when the overview has to be drawn again.
func _who() -> String:
	var n := {}
	for e in w.ents:
		if e.team == DB.PLAYER and not e.is_building:
			n[e.type] = n.get(e.type, 0) + 1
	return str(n)


## Nothing selected: the whole crowd, one picture a kind. A click selects them.
func _selection_none() -> void:
	_people = _who()
	var by := {}
	for t in DB.UNITS:
		var all := w.mine(t).filter(func(e): return not e.is_building)
		if not all.is_empty():
			by[t] = all
	_kinds(by)


## One big picture for each kind.
func _kinds(by: Dictionary) -> void:
	for t in by:
		_sel_box.add_child(_group_card(t, by[t], minf(96.0, 600.0 / by.size() - 12.0), true))


func _portrait(t: String, size: float) -> Control:
	var enemy: bool = DB.UNITS.has(t) and DB.UNITS[t].has("cost") or t in ["great_hall", "war_tent", "spike_tower", "loot_pile", "hex_totem"]
	return UI.picture(Portraits.of(t), size, "gold" if t.begins_with("chest") else ("red" if enemy else "blue"))


func _selection_chest(ch: Chest) -> void:
	var d: Dictionary = DB.CHESTS[ch.tier]
	_sel_box.add_child(_portrait(d.model, 104))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(v)
	v.add_child(UI.label(d.name, 25, UI.TEXT, true))
	var cost := UI.label("Free", 19, UI.GOLD, true)
	v.add_child(cost)
	if ch.cost > 0:
		_live.append(func(): cost.text = "Costs %d gold. You have %d." % [ch.cost, Run.gold]; UI.ink(cost, UI.GOLD if Run.gold >= ch.cost else UI.BAD))
	var o: Array = d.odds
	var parts := []
	for i in 3:
		if o[i] > 0:
			parts.append("%d%% %s" % [roundi(o[i] * 100), DB.TIER_NAMES[i].to_lower()])
	v.add_child(UI.label("Holds one item: " + ", ".join(parts), 17, UI.TEXT))
	v.add_child(UI.label("Select a unit and right-click the chest to buy it.", 17, UI.DIM))


func _selection_find(f: Find) -> void:
	board.ask_again(str(f.id))
	var d: Dictionary = Choices.FINDS[f.kind]
	_sel_box.add_child(UI.picture(UI.icon(d.icon), 104, "gold"))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(v)
	v.add_child(UI.label(d.name, 25, UI.TEXT, true))
	var t := UI.label(d.desc, 17, UI.TEXT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 480
	v.add_child(t)
	if f.kind != "camp":
		v.add_child(UI.label("Select a unit and right-click it to go there.", 17, UI.DIM))


func _selection_one(e: Entity) -> void:
	_sel_box.add_child(_portrait(e.type, 126))
	var mine := e.team == DB.PLAYER
	var trains: bool = e is Building and mine and e.d.has("trains")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.custom_minimum_size.x = 460
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	top.add_child(UI.label(e.title() if e is Unit else e.d.name, 24, UI.TEXT if mine else Color("ff9a78"), true))
	var note := UI.label("", 16, UI.GOLD)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(note)
	var bar := UI.gauge(Color("5cb82e") if mine else Color("d8321e"), Vector2(460, 20))
	v.add_child(bar)
	var hp := UI.loose(UI.label("", 15, UI.TEXT, true), 5)
	hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(hp)
	hp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# what it can do, as small pictures with a number
	var facts := HBoxContainer.new()
	facts.add_theme_constant_override("separation", 16)
	v.add_child(facts)
	var nums := {}
	for f in [["dmg", "attack", "Damage of one attack"], ["rate", "hourglass", "Attacks a second"], ["range", "marked", "Range"], ["armor", "hold", "Armour: every hit does this much less"]]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 3)
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.add_child(UI.image(UI.icon(f[1]), 24))
		var l := UI.label("", 18, UI.TEXT, true)
		cell.add_child(l)
		facts.add_child(cell)
		_tooltip(cell, func(): return f[2])
		nums[f[0]] = l
	if e.d.has("guard"):
		var shield := UI.label("shield %d%%" % roundi(e.d.guard * 100), 16, UI.GOLD, true)
		shield.mouse_filter = Control.MOUSE_FILTER_PASS
		_tooltip(shield, func(): return "Stops this much of every shot, throw and blast from the front")
		facts.add_child(shield)
	# the items that help it
	var helps := HBoxContainer.new()
	helps.add_theme_constant_override("separation", 2)
	helps.alignment = BoxContainer.ALIGNMENT_END
	helps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_child(helps)
	var have := _items_for(e)
	var desc := UI.label(e.d.desc if not e is Unit or e.champ == "" else "A %s champion. %s." % [Choices.TRAITS[e.champ].name, Choices.TRAITS[e.champ].desc], 16, UI.DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.max_lines_visible = 2
	desc.add_theme_constant_override("line_spacing", -4)
	v.add_child(desc)
	for id in have.slice(0, 6):
		helps.add_child(_item_chip(id, Run.count(e.team, id), 31))
	if have.size() > 6:
		helps.add_child(UI.label("+%d" % (have.size() - 6), 16, UI.DIM, true))
	helps.visible = not have.is_empty()
	if not have.is_empty():
		_tooltip(top.get_child(0), func(): return e.d.desc)
		top.get_child(0).mouse_filter = Control.MOUSE_FILTER_PASS
	_live.append(func():
		if not Entity.ok(e):
			return
		bar.value = e.hp / e.max_hp
		hp.text = "%d / %d%s" % [ceili(e.hp), roundi(e.max_hp), "   +%d shield" % roundi(e.shield) if e.shield > 0 else ""]
		nums.dmg.text = _num(e.st.dmg)
		nums.rate.text = _num(1.0 / maxf(e.st.rate, 0.01))
		nums.range.text = _num(e.attack_range() if e is Unit else e.st.range)
		nums.armor.text = str(int(e.st.armor))
		for k in ["dmg", "rate", "range"]:
			nums[k].get_parent().visible = e.st.dmg > 0
		nums.armor.get_parent().visible = e.st.armor > 0
		note.text = ""
		if e is Building and e.progress < 1.0:
			note.text = "Going up: %d%%" % int(e.progress * 100)
		elif mine and e.d.has("research"):
			note.text = "%d of %d levels researched" % [Run.research.size(), DB.RESEARCH.size()]
		elif mine and e is Unit and e.order_kind() == "buy" and e.orders[0].get("c") is Chest and e.orders[0].c.cost > Run.gold:
			note.text = "Waiting for %d more gold" % (e.orders[0].c.cost - Run.gold)
		elif e is Unit and e.is_worker() and e.cargo > 0:
			note.text = "Carrying %d %s" % [e.cargo, e.cargo_kind]
		if trains:       # while something is being trained, the queue takes the right half
			var busy: bool = not e.queue.is_empty()
			v.custom_minimum_size.x = 210 if busy else 460
			bar.custom_minimum_size.x = v.custom_minimum_size.x
			note.visible = not busy
			helps.visible = not busy and not have.is_empty()
			desc.visible = not busy)
	if trains:
		_queue_view(e, _sel_box, 58, 42, true)


## The items that change something for this one: those for its role, and those for everybody.
func _items_for(e: Entity) -> Array:
	var all: Dictionary = Run.items if e.team == DB.PLAYER else Run.enemy_items
	if e is Building and e.d.get("role", "") == "":
		return []
	var out := []
	for id in all:
		var roles: Array = DB.item(id).get("roles", [])
		if e.d.get("role", "-") in roles or (roles.is_empty() and not e.is_building):
			out.append(id)
	return out


## Units in training: the current one with its progress, then the rest.
## A click on a picture calls that one off.
func _queue_view(e: Building, into: Control, first: float, rest: float, titled := false) -> void:
	var box := VBoxContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_theme_constant_override("separation", 4 if titled else 0)
	into.add_child(box)
	var title := UI.label("", 16, UI.TEXT, true)
	title.visible = titled
	box.add_child(title)
	var bar := UI.gauge(UI.GOLD, Vector2(240, 18) if titled else Vector2(first + 4.0 * (rest + 3.0), 7))
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(bar)
	var q := HBoxContainer.new()
	q.add_theme_constant_override("separation", 3)
	box.add_child(q)
	var state := {key = "-"}
	_live.append(func():
		if not Entity.ok(e):
			return
		box.visible = not e.queue.is_empty() or not titled
		bar.modulate.a = 0.0 if e.queue.is_empty() else 1.0
		if e.queue.is_empty():
			if state.key != "":
				state.key = ""
				for n in q.get_children():
					n.queue_free()
			return
		bar.value = e.train_t / e.train_time()
		title.text = "%s, %d s" % [DB.info(e.queue[0]).name, ceili(e.train_time() - e.train_t)]
		var key := ",".join(e.queue)
		if key == state.key:
			return
		state.key = key
		for n in q.get_children():
			n.queue_free()
		for i in e.queue.size():
			var t: String = e.queue[i]
			var big := first if i == 0 else rest
			var pic := _portrait(t, big) if not DB.RESEARCH.has(t) else UI.picture(UI.icon(DB.RESEARCH[t].line), big, "gold")
			pic.mouse_filter = Control.MOUSE_FILTER_STOP
			pic.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			pic.mouse_entered.connect(func(): pic.modulate = Color(1.3, 0.75, 0.65))
			pic.mouse_exited.connect(func(): pic.modulate = Color.WHITE)
			pic.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					Sfx.play("click")
					c.order({k = "untrain", u = [e.id], i = i, b = t}))
			_tooltip(pic, func(): return "[b]%s[/b]\nClick to call it off. Full refund." % DB.info(t).name)
			q.add_child(pic))


## Several buildings that train or research: each with its own queue beside it.
func _producers(list: Array) -> void:
	var n := list.size()
	var sizes: Array = [2, 58.0, 44.0, 36.0] if n <= 4 else ([3, 38.0, 32.0, 26.0] if n <= 9 else [4, 28.0, 24.0, 20.0])
	var grid := GridContainer.new()
	grid.columns = sizes[0]
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(grid)
	for e in list:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.custom_minimum_size.x = sizes[1] + sizes[2] + 4.0 * (sizes[3] + 3.0) + 6.0
		grid.add_child(row)
		var pic := _portrait(e.type, sizes[1])
		pic.mouse_filter = Control.MOUSE_FILTER_STOP
		pic.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pic.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: c.select([e]))
		_tooltip(pic, func(): return "[b]%s[/b]\nClick to select only this one." % e.d.name if Entity.ok(e) else "")
		row.add_child(pic)
		_queue_view(e, row, sizes[2], sizes[3])


## Up to 12: one picture each, with its health. More than that: one picture per kind.
func _selection_many(list: Array) -> void:
	if list.size() <= 16 and list.all(func(e): return e is Building and e.team == DB.PLAYER and e.d.has("trains")):
		_producers(list)
		return
	var by := {}
	for e in list:
		by.get_or_add(e.type, []).append(e)
	if list.size() > 12:
		_kinds(by)
		return
	var few := list.size() <= 5
	var grid := GridContainer.new()
	grid.columns = 5 if few else 6
	grid.add_theme_constant_override("h_separation", 10 if few else 28)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(grid)
	for t in by:
		for e in by[t]:
			grid.add_child(_group_card(t, [e], 100 if few else 54, few))


func _num(x: float) -> String:
	return str(snappedf(x, 0.1)).trim_suffix(".0")


func _count(n: int, t: String) -> String:
	var s: String = DB.info(t).name
	if n != 1 and not s.ends_with("s"):
		s = s.trim_suffix("y") + "ies" if s.ends_with("y") else s + "s"
	return "%d %s" % [n, s]


## named: with the name under it, and the number in the corner.
func _group_card(t: String, group: Array, size: float, named := false) -> Control:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 0)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_entered.connect(func(): b.modulate = Color(1.22, 1.18, 1.1))
	b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
	var p := _portrait(t, size)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(p)
	var bar := UI.gauge(Color("5cb82e"), Vector2(size, 9))
	b.add_child(bar)
	_live.append(func():
		var hp := 0.0
		var full := 0.0
		for e in group:
			if Entity.ok(e):
				hp += e.hp
				full += e.max_hp
		var now := snappedf(hp / maxf(1.0, full), 0.01)
		if now == bar.value:
			return
		bar.value = now
		bar.get_theme_stylebox("fill").tint = Color("d8321e") if bar.value < 0.3 else (Color("e8a020") if bar.value < 0.6 else Color("5cb82e")))
	if group.size() > 1:
		var many := UI.loose(UI.label(str(group.size()), 26, UI.TEXT, true), 9)
		p.add_child(many)
		many.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 7)
		many.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		many.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if named:
		var l := UI.label(DB.info(t).name, 15 if DB.info(t).name.length() < 11 else 13, UI.TEXT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		b.add_child(l)
	b.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: c.select(group))
	_tooltip(b, func(): return "[b]%s[/b]\nClick to select only %s." % [DB.info(t).name, "these" if group.size() > 1 else "this one"])
	return b


# ------------------------------------------------------------------ messages
func _on_message(s: String, col: Color) -> void:
	if s.begins_with("Loot runner down"):
		step_done("runner")
	if s.ends_with("is attacking") or s.ends_with("are attacking"):
		_wave_from = w.ai.front() if w.ai.front() != Vector2.INF else _hive_side()
		_wave_until = w.time + 90.0
		banner(s, "They come from the %s. Follow the red arrow." % compass(_wave_from - World.START))
	elif s.begins_with("Your last Keep"):
		banner(s, "Any Villager can do it: press F and pick a place, or help with one that is going up.")
	elif s == "Your base is under attack":
		banner(s, "Press Space to go there")
	elif s.begins_with("Stage %d:" % Run.stage) or s.begins_with("The horde is broken!"):
		pass       # StageShow says it, bigger
	elif col.r > 0.9 and col.g < 0.5 and col.b < 0.45:
		alert(s)
	else:
		log_message(s, col)


func banner(title: String, note: String) -> void:
	_banner_text.text = title
	_banner_note.text = note
	_banner.visible = true
	_banner.modulate = Color(1.8, 1.5, 1.4, 1.0)
	_pop.call_deferred(_banner, 1.12)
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
		if e.team == DB.ENEMY and e.type in ["great_hall", "war_tent"] and e.pos.distance_to(World.START) < bd:
			bd = e.pos.distance_to(World.START)
			best = e.pos
	return best


## Where to point the red arrow: the front of the attack while it is on its way, INF when there is none.
func incoming() -> Vector2:
	return _wave_from if w.time < _wave_until and w.phase == World.Phase.PLAY else Vector2.INF


## Follows an announced attack, and sets the music. Once it has reached the base, the fight speaks for itself.
func _watch_attack() -> void:
	_hot = 0
	for e in w.ents:
		if e.seen and w.time - e.last_hit < 2.5:
			_hot += 1
	Sfx.heat(1.0 if w.phase == World.Phase.PLAY and (_hot >= 4 or Entity.ok(w.boss)) else 0.0)
	if _wave_until > 0.0:
		var at := w.ai.front()
		if at == Vector2.INF or w.time > _wave_until or w.mine().any(func(e): return e.is_building and e.pos.distance_to(at) < 15.0):
			_wave_until = -1.0        # beaten on the way, or here
		else:
			_wave_from = at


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
		_advice_box.visible = false
	if w.time < _advice_t or show.talking():
		return
	var used := w.supply_used()
	var cap := w.supply_cap()
	if Run.gold < 150 and w.nodes.any(func(n): return n.kind == "gold" and n.amount <= 0 and n.pos.distance_to(World.START) < 26.0):
		advise("dry", "The gold mine at home is down to crumbs. Build a Keep near another mine.", 60.0)
	elif Run.wood < 20 and Run.stage == 1 and w.time > 40.0 and not w.mine("villager").any(func(u): return u.orders.any(func(o): return o.get("kind", "") == "wood")):
		advise("wood", "Nobody is chopping wood, and buildings need it. Send two Villagers to the trees.", 60.0)
	elif used >= cap and cap < 150 and not w.mine("cottage").any(func(b): return b.progress < 1.0) and w.mine().any(func(e): return e.is_building and e.d.has("trains") and not e.d.has("research")):
		advise("supply", "Supply is full, so nothing can be trained. Build a Cottage (Villager, then Q).", 45.0)
	elif _idle_since >= 0 and w.time - _idle_since > 6.0:
		var n := c.idle_workers().size()
		advise("idle", "%d Villager%s nothing to do. Press Tab, then right-click gold." % [n, " has" if n == 1 else "s have"], 60.0)
	elif _hot > 0:
		return            # no small talk in a fight
	elif Run.stage <= 2 and w.chests.any(func(x): return x.known and x.cost <= Run.gold) and not buying:
		advise("chest", CHEST_HINT, 90.0)
	elif Run.stage <= 2 and Run.gold > 450:
		advise("gold", "%d gold is lying around. Build, train, or open a chest." % Run.gold, 90.0)


func advise(key: String, text: String, again: float) -> void:
	if w.time < _advised.get(key, -1.0):
		return
	_advised[key] = w.time + again
	_advice_t = w.time + 9.0
	_advice.text = text
	_advice.visible = true
	_advice_box.visible = true
	_advice_box.modulate.a = 0.0
	if _advice_tw:
		_advice_tw.kill()
	_advice_tw = _advice_box.create_tween()
	_advice_tw.tween_property(_advice_box, "modulate:a", 1.0, 0.3)
	_advice_tw.tween_interval(6.0)
	_advice_tw.tween_property(_advice_box, "modulate:a", 0.0, 0.6)
	_advice_tw.tween_callback(func(): _advice.visible = false; _advice_box.visible = false)


## The stage is won: LIFT OFF, and a moment later what it brought and what comes next.
func _on_cleared() -> void:
	_lift.visible = true
	if _hints:
		_hints.visible = false         # no Loot runners left to kill here; the next stage brings the list back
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
	var title := UI.label("%s is yours" % w.stage.name if not joined_late else "%s, since you joined" % w.stage.name, 34, UI.GOLD, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(Summary.make(self, at_start, true))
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
	for k: String in ["gold", "wood", "supply"]:       # show which number is meant
		if k in s.to_lower():
			_pop(_res[k], 1.35)
	if _alert_tw:
		_alert_tw.kill()
	_alert_tw = _alert.create_tween()
	_alert_tw.tween_interval(2.4)
	_alert_tw.tween_property(_alert, "modulate:a", 0.0, 0.5)


## News: a strip of paper with a small picture. The same news again moves to the bottom.
func log_message(s: String, col: Color) -> void:
	var live := _log.get_children().filter(func(n): return not n.is_queued_for_deletion())
	for n in live:
		if n.get_meta(&"said") == s:
			n.queue_free()
	while live.size() > 4:
		live.pop_front().queue_free()
	var strip := UI.board("strip")
	strip.set_meta(&"said", s)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	strip.add_child(row)
	var pic := UI.image(_news_picture(s), 28)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var l := UI.label(s, 16, UI.INK_RED if col.r > 0.9 and col.g < 0.6 else UI.INK, true)
	if l.get_minimum_size().x > 290:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 290
		l.add_theme_constant_override("line_spacing", -4)
	row.add_child(l)
	_log.add_child(strip)
	strip.modulate = Color(1.6, 1.5, 1.3, 0.0)
	var tw := strip.create_tween()
	tw.tween_property(strip, "modulate", Color.WHITE, 0.25)
	tw.tween_interval(6.0)
	tw.tween_property(strip, "modulate:a", 0.0, 0.8)
	tw.tween_callback(strip.queue_free)


func _news_picture(s: String) -> Texture2D:
	if s.ends_with(" ready"):
		for all in [DB.UNITS, DB.BUILDINGS]:
			for t in all:
				if s == all[t].name + " ready" and Portraits.of(t):
					return Portraits.of(t)
		return UI.icon("done")
	for p in [["horn of command", "turbine"], ["Found:", "scope"], ["oot runner", "hive"], ["chest", "purse"], ["gold", "gold"], ["orcs", "hive"], ["paused", "hourglass"], ["lift off", "rally_flag"]]:
		if p[0] in s:
			return UI.icon(p[1])
	for id in DB.ITEMS:
		if s.begins_with(DB.ITEMS[id].name):
			return UI.icon(id)
	return UI.icon("pulse")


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
	_advice_box.visible = false
	Sfx.heat(0.0)
	c.cancel_mode()


func _on_item(id: String, enemy: bool) -> void:
	w.show_who(id, int(enemy))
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
	Sfx.reveal(d.tier)
	# a sheet of paper slides out from behind the medal
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", -34)
	var coin := UI.image(null, 132)
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.z_index = 1
	h.add_child(coin)
	var rays := UI.image(UI.art("rays"), 0, Color(col.lerp(Color("ffd060"), 0.5), 0.85))
	coin.add_child(rays)
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, -44)
	rays.create_tween().set_loops().tween_property(rays, "rotation", TAU, 9.0).as_relative()
	rays.resized.connect(func(): rays.pivot_offset = rays.size / 2)
	var medal := UI.image(UI.art("medal_%d" % d.tier), 0)
	coin.add_child(medal)
	medal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pic := UI.image(UI.icon(id), 0)
	medal.add_child(pic)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 15)
	medal.pivot_offset = Vector2(66, 66)
	var p := UI.board("paper")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.get_theme_stylebox("panel").content_margin_left = 52
	h.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var have := Run.count(DB.PLAYER, id)
	v.add_child(UI.label("New item: %s" % DB.TIER_NAMES[d.tier].to_lower() + ("  (you have %d, they add up)" % have if have > 1 else ""), 17, [UI.INK_DIM, UI.INK_GREEN, UI.INK_RED][d.tier], true))
	v.add_child(UI.label(d.name, 32, UI.INK, true))
	var text := UI.label(d.desc, 19, UI.INK)
	if text.get_minimum_size().x > 500:      # a wider one would push into the panels at the sides
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 500
	v.add_child(text)
	var who: Array = d.get("roles", []).map(func(r): return DB.ROLES[r])
	if not who.is_empty():
		v.add_child(UI.label("\n".join(who), 15, UI.INK_DIM))
	_toast_box.add_child(h)
	medal.scale = Vector2.ONE * 0.1
	medal.rotation = -1.2
	var spin := medal.create_tween().set_parallel()
	spin.tween_property(medal, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	spin.tween_property(medal, "rotation", 0.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	medal.modulate = Color(2.6, 2.4, 1.8)
	spin.tween_property(medal, "modulate", Color.WHITE, 0.7)
	p.modulate.a = 0.0
	var tw := h.create_tween()
	tw.tween_interval(0.22)
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval((4.0 + d.tier) if _toasts.size() < 3 else 1.4)
	tw.tween_callback(func(): _to_shelf(id, coin))
	tw.tween_property(h, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func(): h.queue_free(); _toasts.pop_front(); _next_toast())


## The new medal flies to its place on the shelf.
func _to_shelf(id: String, from: Control) -> void:
	var i := Run.items.keys().find(id)
	if i >= 0 and i < _items_row.get_child_count():
		_fly(UI.icon(id), from.get_global_rect().get_center(), _items_row.get_child(i), 64.0)
