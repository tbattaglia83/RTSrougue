class_name Hud
extends CanvasLayer

signal quit_to_menu

const CARD_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_A, KEY_S, KEY_D, KEY_F, KEY_Z, KEY_X, KEY_C, KEY_V]
const BUILD_LIST := [["habitat", KEY_Q], ["barracks", KEY_W], ["foundry", KEY_E], ["turret", KEY_R], ["core", KEY_F]]

var w: World
var c: Controls
var root: Control
var overlay: Overlay
var minimap: Minimap

var _res := {}
var _sell_ore: Button
var _sell_flux: Button
var _obj: VBoxContainer
var _items_row: HFlowContainer
var _enemy_row: HFlowContainer
var _enemy_box: Control
var _sel_panel: PanelContainer
var _sel_box: HBoxContainer
var _card: GridContainer
var _slots: Array = []         # 12 command buttons
var _actions := {}             # key -> action dictionary
var _tip: PanelContainer
var _tip_text: RichTextLabel
var _tip_owner: Control
var _log: VBoxContainer
var _toast_box: CenterContainer
var _toasts: Array = []
var _lift: Button
var _boss_box: Control
var _boss_bar: ProgressBar
var _idle: Button
var _pause: Control
var _help: Control
var _t := 0.0
var _sig := ""
var _sel_dirty := true
var _hp_label: Label
var _live: Array = []          # callables that refresh the selection panel


func setup(world: World, controls: Controls) -> void:
	w = world
	c = controls
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	overlay = Overlay.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.w = w
	overlay.c = c
	root.add_child(overlay)
	_build_top()
	_build_bottom()
	_build_center()
	_build_pause()
	c.selection_changed.connect(func(): _sel_dirty = true)
	w.message.connect(log_message)
	w.item_found.connect(_on_item)
	w.cleared.connect(func(): _lift.visible = true)
	w.boss_spawned.connect(func(_b): _boss_box.visible = true)
	Run.items_changed.connect(_refresh_items)
	_refresh_items()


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
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	for r in [["ore", "ore", UI.ORE], ["flux", "flux", UI.FLUX], ["credits", "lucky_coin", UI.GOLD], ["supply", "supply", UI.TEXT]]:
		row.add_child(UI.image(UI.icon(r[1]), 22, r[2]))
		var l := UI.label("0", 21, UI.TEXT, true)
		l.custom_minimum_size.x = 66
		row.add_child(l)
		_res[r[0]] = l
	col.add_child(bar)
	var sell := HBoxContainer.new()
	sell.add_theme_constant_override("separation", 6)
	_sell_ore = UI.button("", 15, UI.ORE)
	_sell_flux = UI.button("", 15, UI.FLUX)
	for b in [_sell_ore, _sell_flux]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sell.add_child(b)
	_sell_ore.pressed.connect(func(): sell_now("ore", Input.is_key_pressed(KEY_SHIFT)))
	_sell_flux.pressed.connect(func(): sell_now("flux", Input.is_key_pressed(KEY_SHIFT)))
	_tooltip(_sell_ore, func(): return "[b]Sell ore[/b]  [color=#ffc04d][G][/color]\nTurn ore into credits for chests. Each sale lowers the price for a while, so sell little and often.\n[color=#93a1b5]Shift: sell everything.[/color]")
	_tooltip(_sell_flux, func(): return "[b]Sell flux[/b]  [color=#ffc04d][T][/color]\nFlux is worth twice as much as ore, but you need it for Menders, Crawlers and Gunships.\n[color=#93a1b5]Shift: sell everything.[/color]")
	col.add_child(sell)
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
	_enemy_box = UI.panel(Color(0.12, 0.035, 0.09, 0.88), Color("8a3568"))
	var ev := VBoxContainer.new()
	ev.add_child(UI.label("HIVE ITEMS", 13, DB.ENEMY_COLOR, true))
	_enemy_row = HFlowContainer.new()
	_enemy_row.custom_minimum_size.x = 268
	ev.add_child(_enemy_row)
	_enemy_box.add_child(ev)
	left.add_child(_enemy_box)
	_place(left, Control.PRESET_TOP_LEFT, Vector2(14, 12))

	_items_row = HFlowContainer.new()
	_items_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_items_row.custom_minimum_size.x = 640
	_items_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_items_row, Control.PRESET_CENTER_TOP, Vector2(-30, 12))


func _build_bottom() -> void:
	var mp := UI.panel(UI.BG, UI.LINE, 1, 9, 7)
	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(216, 216)
	minimap.clip_contents = true
	minimap.setup(w, c)
	mp.add_child(minimap)
	_place(mp, Control.PRESET_BOTTOM_LEFT, Vector2(14, -12))

	_idle = UI.button("", 15, UI.GOLD)
	_idle.pressed.connect(c.next_idle)
	_place(_idle, Control.PRESET_BOTTOM_LEFT, Vector2(14, -256))
	_tooltip(_idle, func(): return "[b]Idle Rigs[/b]  [color=#ffc04d][Tab][/color]\nJump to a Rig with nothing to do.")

	_sel_panel = UI.panel(UI.BG, UI.LINE, 1, 9, 12)
	_sel_panel.custom_minimum_size = Vector2(620, 150)
	_sel_box = HBoxContainer.new()
	_sel_box.add_theme_constant_override("separation", 14)
	_sel_panel.add_child(_sel_box)
	_place(_sel_panel, Control.PRESET_CENTER_BOTTOM, Vector2(-40, -12))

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

	_log = VBoxContainer.new()
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.alignment = BoxContainer.ALIGNMENT_END
	_place(_log, Control.PRESET_CENTER_BOTTOM, Vector2(-40, -186))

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


func _build_center() -> void:
	_toast_box = CenterContainer.new()
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_toast_box, Control.PRESET_CENTER_TOP, Vector2(0, 150))

	_lift = UI.button("LIFT OFF", 30, UI.ORANGE, true)
	_lift.custom_minimum_size = Vector2(380, 74)
	_lift.visible = false
	_lift.pressed.connect(func(): w.lift_off())
	_place(_lift, Control.PRESET_CENTER_TOP, Vector2(0, 84))

	_boss_box = VBoxContainer.new()
	_boss_box.visible = false
	var l := UI.label("THE WORLDHIVE", 20, Color("ff8a9a"), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(l)
	_boss_bar = ProgressBar.new()
	_boss_bar.custom_minimum_size = Vector2(620, 18)
	_boss_bar.show_percentage = false
	_boss_bar.add_theme_stylebox_override("background", UI.box(Color(0.08, 0.02, 0.04, 0.95), Color("8a2540"), 1, 5, 0))
	_boss_bar.add_theme_stylebox_override("fill", UI.box(Color("ff3b5e"), Color("ff8a9a"), 1, 5, 0))
	_boss_box.add_child(_boss_bar)
	_place(_boss_box, Control.PRESET_CENTER_TOP, Vector2(0, 104))
	root.add_child(_tip)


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
	v.add_child(UI.label("PAUSED", 34, UI.TEXT, true))
	v.add_child(help_text())
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	var a := UI.button("Resume", 20, UI.ORANGE, true)
	a.pressed.connect(toggle_pause)
	h.add_child(a)
	var m := UI.button("Sound on/off", 20)
	m.pressed.connect(Sfx.toggle_mute)
	h.add_child(m)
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
		["A then click", "Attack-move: fight everything on the way"],
		["Q W E R ...", "The buttons at the bottom right"],
		["G / T", "Sell ore / flux for credits (Shift sells all)"],
		["Arrows, screen edge", "Move the camera. Wheel zooms"],
		["Tab / F2 / Space", "Idle Rig / whole army / go to base"],
		["Ctrl+1..9, 1..9", "Save and recall a group"],
		["Shift", "Queue orders"],
		["Esc or P / M", "Pause / sound on or off"],
	]
	var s := "[table=2]"
	for r in rows:
		s += "[cell padding=0,2,24,2][color=#ffc04d]%s[/color][/cell][cell padding=0,2,0,2]%s[/cell]" % r
	t.text = s + "[/table]"
	return t


# ------------------------------------------------------------------- actions
func sell_now(kind: String, all: bool) -> void:
	var got := Run.sell(kind, 999999 if all else (50 if kind == "ore" else 25))
	if got > 0:
		Sfx.play("cash")
	else:
		log_message("No %s to sell" % kind, UI.BAD)
		Sfx.play("deny")


func run_action(key: int) -> void:
	var a: Variant = _actions.get(key)
	if a == null:
		return
	Sfx.play("click")
	a.run.call()


func toggle_pause() -> void:
	_pause.visible = not _pause.visible
	get_tree().paused = _pause.visible


func _unhandled_key_input(ev: InputEvent) -> void:
	if not ev.pressed or ev.echo:
		return
	match ev.keycode:
		KEY_ESCAPE, KEY_P:
			toggle_pause()
			return
		KEY_M:
			Sfx.toggle_mute()
			return
	if get_tree().paused or ev.ctrl_pressed or ev.meta_pressed:
		return
	match ev.keycode:
		KEY_G: sell_now("ore", ev.shift_pressed)
		KEY_T: sell_now("flux", ev.shift_pressed)
		KEY_L: w.lift_off()
		_: run_action(ev.keycode)


func _collect_actions() -> Dictionary:
	var out := {}
	var us := c.units()
	var bs := c.buildings()
	if c.mode != "":
		out[KEY_V] = {icon = "cancel", tint = UI.BAD, tip = "[b]Cancel[/b]", run = c.cancel_mode}
		return out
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
				out[keys[i]] = {icon = id, tint = UI.GOLD, tip = "[b]%s[/b]\n%s\n[color=#93a1b5]Recharge: %.1fs[/color]" % [ab.name, ab.desc, ab.cd * pow(0.86, Run.n("capacitor"))], ability = id, run = c.use_ability.bind(id)}
	elif not bs.is_empty():
		var b: Building = bs[0]
		if b.progress < 1.0:
			out[KEY_V] = {icon = "cancel", tint = UI.BAD, tip = "[b]Cancel building[/b]\nRefunds 75%.", run = func(): w.cancel_building(b)}
		elif b.d.has("trains"):
			for i in b.d.trains.size():
				var t: String = b.d.trains[i]
				out[CARD_KEYS[i]] = {type = t, tip = _unit_tip(t), cost = DB.info(t), run = _train.bind(t)}
			out[KEY_V] = {icon = "cancel", tint = UI.BAD, tip = "[b]Cancel last unit[/b]\nFull refund.", run = func(): _busiest().cancel_last()}
	return out


func _busiest() -> Building:
	var bs := c.buildings()
	bs.sort_custom(func(a, b): return a.queue.size() > b.queue.size())
	return bs[0]


## With several buildings selected, the one with the shortest queue takes the order.
func _train(t: String) -> void:
	var bs := c.buildings().filter(func(b): return b.ready_to_use() and t in b.d.get("trains", []))
	if bs.is_empty():
		return
	bs.sort_custom(func(a, b): return a.queue.size() < b.queue.size())
	var n := 5 if Input.is_key_pressed(KEY_SHIFT) else 1
	for i in n:
		var err: String = bs[i % bs.size()].train(t)
		if err != "":
			if i == 0:
				log_message(err, UI.BAD)
				Sfx.play("deny")
			break
	_sel_dirty = true


func _unit_tip(t: String) -> String:
	var d := DB.info(t)
	var s := "[b]%s[/b]\n%s\n" % [d.name, d.desc]
	s += "[color=#6ff2ff]%d ore[/color]" % d.ore
	if d.flux > 0:
		s += "   [color=#7dffa0]%d flux[/color]" % d.flux
	if DB.UNITS.has(t):
		s += "   %d supply" % d.supply
	return s + "   [color=#93a1b5]%ds[/color]" % d.time


func _tooltip(n: Control, text: Callable) -> void:
	n.mouse_entered.connect(func(): _tip_owner = n; _show_tip(text.call()))
	n.mouse_exited.connect(func(): if _tip_owner == n: _tip.visible = false; _tip_owner = null)
	n.tree_exiting.connect(func(): if _tip_owner == n: _tip.visible = false; _tip_owner = null)


func _show_tip(s: String) -> void:
	_tip.visible = s != ""
	_tip_text.text = s
	_tip.reset_size()


# ------------------------------------------------------------------ refresh
func _process(delta: float) -> void:
	if not is_instance_valid(w):
		return
	_t -= delta
	_res.ore.text = str(Run.ore)
	_res.flux.text = str(Run.flux)
	_res.credits.text = "$%d" % Run.credits
	if _tip.visible and _tip_owner:
		var r := _tip_owner.get_global_rect()
		var vs := root.size
		var pos := Vector2(r.get_center().x - _tip.size.x / 2, r.position.y - _tip.size.y - 10)
		if pos.y < 6:
			pos.y = r.end.y + 10
		_tip.position = pos.clamp(Vector2(6, 6), vs - _tip.size - Vector2(6, 6))
	if _t <= 0:
		_t = 0.15
		_slow_refresh()
	for f in _live:
		f.call()
	for b in _slots:
		b.tick(self)
	if _lift.visible:
		_lift.text = "LIFT OFF [L]   %ds" % ceili(w.phase_t)
		if w.phase != World.Phase.CLEARED:
			_lift.visible = false
	if Entity.ok(w.boss):
		_boss_bar.max_value = w.boss.max_hp
		_boss_bar.value = w.boss.hp


func _slow_refresh() -> void:
	var used := w.supply_used()
	var cap := w.supply_cap()
	_res.supply.text = "%d/%d" % [used, cap]
	_res.supply.add_theme_color_override("font_color", UI.BAD if used >= cap else UI.TEXT)
	_sell_ore.text = "Sell 50 ore  $%d" % roundi(50 * Run.price("ore"))
	_sell_flux.text = "Sell 25 flux  $%d" % roundi(25 * Run.price("flux"))
	_sell_ore.disabled = Run.ore <= 0
	_sell_flux.disabled = Run.flux <= 0
	var idle := c.idle_workers().size()
	_idle.visible = idle > 0 and w.phase != World.Phase.LANDING
	_idle.text = "%d idle Rig%s [Tab]" % [idle, "" if idle == 1 else "s"]
	_refresh_objectives()
	var acts := _collect_actions()
	var sig := ""
	for k in acts:
		sig += "%d%s%s," % [k, acts[k].get("type", ""), acts[k].get("icon", "")]
	_actions = acts
	if sig != _sig:
		_sig = sig
		_tip.visible = false
	for b in _slots:
		b.set_action(acts.get(b.key, {}))
	if _sel_dirty:
		_sel_dirty = false
		_refresh_selection()


func _refresh_objectives() -> void:
	for n in _obj.get_children():
		n.queue_free()
	_obj.add_child(UI.label("STAGE %d OF 6" % Run.stage, 13, UI.ORANGE, true))
	_obj.add_child(UI.label(w.stage.name, 22, UI.TEXT, true))
	match w.phase:
		World.Phase.CLEARED:
			_obj.add_child(UI.label("Spend what you can, then lift off", 15, UI.GOOD))
		World.Phase.PLAY:
			if Run.is_boss_stage():
				if w.boss == null:
					_obj.add_child(UI.label("It wakes in %d s" % maxi(0, ceili(w.ai.wave_t)), 15, UI.BAD))
				else:
					_obj.add_child(UI.label("Kill the Worldhive", 15))
			else:
				var o := w.objectives_left()
				_obj.add_child(UI.label("Destroy Hive Hearts: %d left" % o.heart, 15, UI.TEXT if o.heart > 0 else UI.GOOD))
				_obj.add_child(UI.label("Destroy Brood Pits: %d left" % o.spawner, 15, UI.TEXT if o.spawner > 0 else UI.GOOD))
				var t := maxi(0, ceili(w.ai.wave_t))
				_obj.add_child(UI.label("Next attack in %d:%02d" % [t / 60, t % 60], 15, UI.BAD if t < 15 else UI.DIM))
	var s := int(Run.time)
	_obj.add_child(UI.label("Run time %d:%02d" % [s / 60, s % 60], 13, UI.DIM))


func _item_chip(id: String, count: int, size: float) -> Control:
	var d := DB.item(id)
	var enemy := DB.ENEMY_ITEMS.has(id)
	var col: Color = DB.ENEMY_COLOR if enemy else DB.TIER_COLORS[d.tier]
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
	_tooltip(p, func(): return "[b][color=#%s]%s[/color][/b]%s\n%s\n[color=#93a1b5]%s[/color]" % [col.to_html(false), d.name, "  x%d" % count if count > 1 else "", d.desc, "Bought by the hive" if enemy else DB.TIER_NAMES[d.tier] + ". Stacks."])
	return p


func _refresh_items() -> void:
	for r in [_items_row, _enemy_row]:
		for n in r.get_children():
			n.queue_free()
	for id in Run.items:
		_items_row.add_child(_item_chip(id, Run.items[id], 30))
	for id in Run.enemy_items:
		_enemy_row.add_child(_item_chip(id, Run.enemy_items[id], 22))
	_enemy_box.visible = not Run.enemy_items.is_empty()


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
	v.add_child(UI.label("Free" if ch.cost == 0 else "Costs $%d. You have $%d." % [ch.cost, Run.credits], 17, UI.GOLD))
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
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_box.add_child(v)
	v.add_child(UI.label(e.d.name, 24, UI.TEXT if e.team == DB.PLAYER else DB.ENEMY_COLOR, true))
	var hp := UI.label("", 17, UI.GOOD)
	v.add_child(hp)
	_live.append(func(): if Entity.ok(e): hp.text = "%d / %d health%s" % [ceili(e.hp), roundi(e.max_hp), "   +%d shield" % roundi(e.shield) if e.shield > 0 else ""])
	var st := UI.label("", 16, UI.DIM)
	v.add_child(st)
	_live.append(func():
		if not Entity.ok(e):
			return
		var parts := []
		if e.st.dmg > 0:
			parts.append("Damage %s" % str(snappedf(e.st.dmg, 0.1)))
			parts.append("Attacks/s %s" % str(snappedf(1.0 / e.st.rate, 0.1)))
			parts.append("Range %s" % str(snappedf(e.attack_range() if e is Unit else e.st.range, 0.1)))
		if e.st.armor > 0:
			parts.append("Armour %d" % e.st.armor)
		if e is Unit and e.is_worker() and e.cargo > 0:
			parts.append("Carrying %d %s" % [e.cargo, e.cargo_kind])
		st.text = "   ".join(parts))
	var desc := UI.label(e.d.desc, 15, UI.DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	if e is Building and e.team == DB.PLAYER and e.d.has("trains"):
		var q := HBoxContainer.new()
		q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_sel_box.add_child(q)
		var state := {key = ""}
		_live.append(func():
			if not Entity.ok(e):
				return
			var key := ",".join(e.queue)
			if key == state.key:
				return
			state.key = key
			for n in q.get_children():
				n.queue_free()
			for t in e.queue:
				q.add_child(_portrait(t, 40)))


func _selection_many(list: Array) -> void:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_box.add_child(flow)
	var by := {}
	for e in list:
		by.get_or_add(e.type, []).append(e)
	for t in by:
		var b := VBoxContainer.new()
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.add_child(_portrait(t, 74))
		var group: Array = by[t]
		var l := UI.label("", 16, UI.TEXT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_child(l)
		_live.append(func(): l.text = "%d %s" % [group.filter(func(e): return Entity.ok(e)).size(), DB.info(t).name])
		b.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: c.select(group))
		flow.add_child(b)


# ------------------------------------------------------------------ messages
func log_message(s: String, col: Color) -> void:
	for n in _log.get_children():
		if n.text == s and not n.is_queued_for_deletion():
			n.queue_free()
	if _log.get_child_count() > 4:
		_log.get_child(0).queue_free()
	var l := UI.label(s, 18, col, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 7)
	_log.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


func _on_item(id: String, enemy: bool) -> void:
	if enemy:
		log_message("The hive bought a chest: %s" % DB.item(id).name, DB.ENEMY_COLOR)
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
	var p := UI.panel(Color(0.04, 0.055, 0.09, 0.95), col, 2, 11, 14)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	p.add_child(h)
	h.add_child(UI.image(UI.icon(id), 58, col))
	var v := VBoxContainer.new()
	h.add_child(v)
	v.add_child(UI.label(DB.TIER_NAMES[d.tier].to_upper(), 13, col, true))
	v.add_child(UI.label(d.name, 25, UI.TEXT, true))
	v.add_child(UI.label(d.desc, 17, UI.DIM))
	_toast_box.add_child(p)
	p.modulate.a = 0.0
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.6 if _toasts.size() < 3 else 1.1)
	tw.tween_property(p, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func(): p.queue_free(); _toasts.pop_front(); _next_toast())
