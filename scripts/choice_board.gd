class_name ChoiceBoard
extends VBoxContainer
## Parchment cards to choose one of: what to take along, where to fly, what the horn learns, what a merchant sells
## and what a shrine wants. Flights lie side by side in the middle; what comes up during a fight is a slim pile at the
## right edge, out of the way. One question at a time. It only asks: World.command decides.

const CARD_W := 268.0
const GIFT_W := 204.0         # three of them fit beside the summary
const SLIM_W := 336.0

var hud: Hud
var w: World
var c: Controls
var asking := ""             # what the cards are about: "", "gift", "fly", "learn" or the number of a find
var later := {}              # questions that were put aside
var _title: Label
var _row: BoxContainer
var _middle: Control            # where the flights lie
var _slim := false
var _aside: Button
var _shown := ""
var _t := 0.0


func setup(hud_: Hud) -> void:
	hud = hud_
	w = hud.w
	c = hud.c
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_theme_constant_override("separation", 5)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	_title = UI.loose(UI.label("", 27, UI.GOLD, true), 10)
	top.add_child(_title)
	_aside = UI.button("Later", 14)
	_aside.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_aside.pressed.connect(func(): later[asking] = true; _t = 0.0)
	top.add_child(_aside)
	_row = BoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 14)
	add_child(_row)
	visible = false


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0 or not is_instance_valid(w):
		return
	_t = 0.15
	var cards := _question()
	visible = not cards.is_empty()
	if not _slim:
		_row.add_theme_constant_override("separation", 8 if asking == "gift" else 14)
	if _slim and hud._hints and w.phase == World.Phase.PLAY:
		hud._hints.visible = not visible      # they share the corner
	if not visible:
		_shown = ""
		return
	_settle(not asking in ["fly", "gift"])
	var now := str(cards.map(func(x): return [x.name, x.get("on", false), x.get("can", true)]))
	if now != _shown:
		var fresh := _shown.is_empty()
		_shown = now
		for n in _row.get_children():
			_row.remove_child(n)
			n.queue_free()
		for x in cards:
			_row.add_child(_card(x))
		if fresh:
			modulate.a = 0.0
			create_tween().tween_property(self, "modulate:a", 1.0, 0.3)
			Sfx.play("quill")


## Moves the pile between the middle and the right edge.
func _settle(slim: bool) -> void:
	if _middle == null:
		_middle = get_parent()
	if slim != _slim:
		_slim = slim
		_shown = ""
		_row.vertical = slim
		_row.add_theme_constant_override("separation", 7 if slim else 14)
		_title.add_theme_font_size_override("font_size", 21 if slim else 27)
		if slim:
			reparent(hud.root, false)
		else:
			var place := hud._lift.get_index() + 1
			reparent(_middle, false)
			_middle.move_child(self, place)
	if slim:
		size = Vector2.ZERO
		position = Vector2(hud.root.size.x - get_combined_minimum_size().x - 12, 14)


## The cards of the most urgent question: {name, icon or item, kicker, lines, price, can, on, run}.
func _question() -> Array:
	if hud.over or not c.can_command():
		return []
	if w.phase == World.Phase.CLEARED and not w.gifts.is_empty() and (hud._summary.get_child_count() > 0 or not hud.show.talking()):
		asking = "gift"
		_title.text = "The orcs left in a hurry. Take one of these"
		_aside.visible = false
		return w.gifts.map(func(id):
			var d := DB.item(id)
			return {name = d.name, item = id, kicker = DB.TIER_NAMES[d.tier], lines = [["", d.desc, UI.INK]], price = "Take it", run = func(): c.order({k = "gift", p = id})})
	if w.phase == World.Phase.CLEARED and w.offers.size() == 2 and (hud._summary.get_child_count() > 0 or not hud.show.talking()):
		asking = "fly"
		_title.text = "Where to next? Pick again any time"
		_aside.visible = false
		var next: Dictionary = DB.STAGES[Run.stage]
		return range(2).map(func(i):
			var l: Dictionary = Choices.LANDS[w.offers[i]]
			return {name = l.name, icon = l.icon, kicker = next.name, lines = [["+", l.plus, UI.INK_GREEN], ["\u2013", l.minus, UI.INK_RED], ["\u2013", Choices.more_orcs(), UI.INK_RED]],
				on = w.offer_pick == i, price = "Our course for now" if w.offer_pick == i else "Click to go here instead", run = func(): c.order({k = "fly", i = i})})
	if not w.learn.is_empty() and not later.has("learn") and not hud.show.talking():
		asking = "learn"
		_title.text = "What does your horn do?" if Run.horns.is_empty() else "A second tune for the horn"
		_aside.visible = true
		return w.learn.map(func(p):
			var h: Dictionary = Choices.HORNS[p]
			return {name = h.name, icon = h.icon, kicker = "", lines = [["", h.desc, UI.INK]], price = "Every %d s" % h.cd, run = func(): c.order({k = "learn", p = p})})
	for f in w.finds:
		if not f.met or later.has(str(f.id)):
			continue
		asking = str(f.id)
		_aside.visible = true
		if f.kind == "merchant":
			_title.text = "One of these, my friend?"
			return range(3).map(func(i):
				var d := DB.item(f.goods[i])
				return {name = d.name, item = f.goods[i], kicker = DB.TIER_NAMES[d.tier], lines = [["", d.desc, UI.INK]], price = "%d gold" % f.price(i), can = Run.gold >= f.price(i), run = _trade.bind(f, i)})
		_title.text = "The shrine is hungry"
		var men := w.volunteers(f).size()
		return [
			{name = "Feed it gold", icon = "gold", kicker = "", lines = [["", "It gives you an uncommon item, now and then a legendary one.", UI.INK]], price = "%d gold" % f.cost, can = Run.gold >= f.cost, run = _trade.bind(f, 0)},
			{name = "Feed it soldiers", icon = "skull", kicker = "", lines = [["", "The same, for the lives of the %d cheapest soldiers next to it." % Choices.LIVES, UI.INK]],
				price = "%d of %d are here" % [mini(men, Choices.LIVES), Choices.LIVES], can = men >= Choices.LIVES, run = _trade.bind(f, 1)}]
	asking = ""
	return []


func _trade(f: Find, i: int) -> void:
	if is_instance_valid(f) and not c.order({k = "trade", t = f.id, i = i}):
		hud.alert(w.why)
		Sfx.play("deny")


## Shows a question again that was put aside.
func ask_again(what: String) -> void:
	later.erase(what)
	_t = 0.0


func _card(x: Dictionary) -> Control:
	var can: bool = x.get("can", true)
	var on: bool = x.get("on", false)
	var gift := asking == "gift"
	var wide := SLIM_W if _slim else GIFT_W if gift else CARD_W
	var side := 46 if _slim or gift else 62
	var p := UI.board("paper", 9 if _slim else 14)
	p.custom_minimum_size.x = wide
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var plain := Color.WHITE if can else Color(0.72, 0.68, 0.64)
	if on:
		plain = Color(1.12, 1.08, 0.94)
		p.draw.connect(func(): p.draw_rect(Rect2(Vector2.ZERO, p.size).grow(3), UI.GOLD, false, 5.0))
	p.modulate = plain
	p.mouse_entered.connect(func(): p.modulate = plain * Color(1.1, 1.08, 1.02); p.pivot_offset = p.size / 2; p.scale = Vector2.ONE * 1.02)
	p.mouse_exited.connect(func(): p.modulate = plain; p.scale = Vector2.ONE)
	p.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			Sfx.play("click")
			x.run.call()
			_t = 0.0)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var pic: Control
	if x.has("item"):
		pic = UI.image(UI.art("medal_%d" % DB.item(x.item).tier), side)
		var inner := UI.image(UI.icon(x.item), 0)
		pic.add_child(inner)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	else:
		pic = UI.picture(UI.icon(x.icon), side, "gold")
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(pic)
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	names.add_theme_constant_override("separation", -4)
	top.add_child(names)
	if x.kicker != "" and not _slim:
		names.add_child(UI.label(x.kicker, 16, UI.INK_DIM, true))
	var title := UI.label(x.name, 20 if _slim or gift else 24, UI.INK, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size.x = wide - side - 40 - (92 if _slim and x.get("price", "") != "" else 0)
	title.add_theme_constant_override("line_spacing", -6)
	names.add_child(title)
	for l in x.lines:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 7)
		v.add_child(row)
		if l[0] != "":
			var sign_ := UI.label(l[0], 30, l[2], true)
			sign_.custom_minimum_size = Vector2(17, 0)
			sign_.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			sign_.add_theme_constant_override("line_spacing", -10)
			row.add_child(sign_)
		var t := UI.label(l[1], 16 if _slim else 18, l[2] if l[0] != "" else UI.INK, l[0] != "")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = wide - (54 if l[0] != "" else 30)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.add_theme_constant_override("line_spacing", -3)
		row.add_child(t)
	if x.get("price", "") != "":
		var cost := UI.label(x.price, 17 if _slim or not on and x.has("on") else 21, UI.INK_GREEN if on else (UI.INK if can else UI.INK_RED), true)
		if _slim:
			cost.custom_minimum_size.x = 88
			cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			top.add_child(cost)
			return p
		cost.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(cost)
	return p
