class_name HornSlot
extends Control
## One power of the horn of command: a big picture beside the command board, with its key and its clock.

const SIDE := 112.0
const KEYS := ["T", "G"]

var hud: Hud
var slot := 0
var _shown := "?"
var _pic: Control
var _top: Control
var _left := 0.0
var _shine := 0.0


func setup(hud_: Hud, slot_: int) -> void:
	hud = hud_
	slot = slot_
	custom_minimum_size = Vector2(SIDE, SIDE)
	size = custom_minimum_size
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.draw.connect(_draw_top)
	add_child(_top)
	mouse_entered.connect(func(): modulate = Color(1.18, 1.14, 1.06))
	mouse_exited.connect(func(): modulate = Color.WHITE)
	hud._tooltip(self, _tip)
	visible = false


func power() -> String:
	return Run.horns[slot] if slot < Run.horns.size() else ""


func _tip() -> String:
	var p := power()
	if p == "":
		return "[b]Horn of command[/b]\nIt has something to learn. Click to choose."
	var h: Dictionary = Choices.HORNS[p]
	return "[b]%s[/b]  %s\n%s\n[color=#6f4f2f]Then click a place. Again after %d s.[/color]" % [h.name, Hud._key(KEYS[slot]), h.desc, h.cd]


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		press()
		accept_event()


func press() -> void:
	if power() == "":
		if visible:
			hud.board.ask_again("learn")
		return
	Sfx.play("click")
	hud.c.start_horn(slot)


func _process(delta: float) -> void:
	var p := power()
	visible = p != "" or (slot == Run.horns.size() and not hud.w.learn.is_empty())
	if not visible:
		return
	if p != _shown:
		_shown = p
		if _pic:
			_pic.queue_free()
		_pic = UI.picture(UI.icon(Choices.HORNS[p].icon if p != "" else "turbine"), SIDE, "gold")
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pic.size = Vector2(SIDE, SIDE)
		add_child(_pic)
		move_child(_pic, 0)
	var left := hud.w.horn_left(p) if p != "" else 0.0
	if left <= 0 and _left > 0:
		_shine = 1.0
		Hud._pop(self, 1.12)
	_left = left
	_shine = maxf(0.0, _shine - delta)
	_top.queue_redraw()


func _draw_top() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-9)
	var p := power()
	if p != "" and _left > 0:
		var mid := r.get_center()
		var pts := PackedVector2Array([mid])
		var from := 1.0 - minf(1.0, _left / Choices.HORNS[p].cd)
		for i in 33:
			var v := Vector2.from_angle(-PI / 2 + TAU * lerpf(from, 1.0, i / 32.0))
			pts.append(mid + v * (r.size.x / 2 / maxf(absf(v.x), absf(v.y))))
		if from < 0.99:
			_top.draw_colored_polygon(pts, Color(0.05, 0.03, 0.02, 0.72))
		_word(str(ceili(_left)), mid + Vector2(0, 13), 38, UI.TEXT)
	elif p != "" and hud.c.mode == "horn" and hud.c.horn_slot == slot:
		_top.draw_rect(r, UI.GOLD, false, 4.0)
	if _shine > 0:
		_top.draw_texture_rect(UI.art("glow"), Rect2(Vector2.ZERO, size).grow(40.0 * (1.0 - _shine) + 8), false, Color(1.0, 0.82, 0.35, _shine))
	_word(KEYS[slot] if p != "" else "?", Vector2(24, 32), 24, Color("fff0b8"))


func _word(s: String, at: Vector2, size_: int, col: Color) -> void:
	at.x -= UI.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x / 2
	_top.draw_string_outline(UI.bold, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 8, Color(0.08, 0.04, 0.02, 0.9))
	_top.draw_string(UI.bold, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)
