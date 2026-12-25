class_name CardButton
extends Button
## One square of the command card: picture, hotkey, and cooldown or cost state.

const SIZE := 58.0

var locked := false             # the building it needs is missing
var key := 0
var action := {}
var _pic: TextureRect
var _hot: Label
var _ore: Label
var _flux: Label
var _cd := 0.0
var _left := 0.0             # seconds until the ability is ready
var _could := true           # could it be paid for a moment ago
var _shine := 0.0            # a flash of gold when it can be paid for again
var _top: Control            # drawn over the picture
var _empty: UIFrame


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_empty = UI.box("card_off")
	for s in ["normal", "hover", "pressed"]:
		add_theme_stylebox_override(s, UIFrame.make("card", -1.0, "" if s == "normal" else "_" + s))
	add_theme_stylebox_override("disabled", _empty)
	UI.lively(self, 1.06)
	_pic = UI.image(null, 0)
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	add_child(_pic)
	_top = Control.new()
	_top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)
	_hot = UI.label("", 16, Color("fff0b8"), true)
	_hot.position = Vector2(7, 0)
	_ore = UI.label("", 15, UI.ORE, true)
	_flux = UI.label("", 15, UI.FLUX, true)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 5)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -22
	row.offset_bottom = -3
	row.offset_right = -6
	row.add_child(_ore)
	row.add_child(_flux)
	add_child(row)
	add_child(_hot)
	for l in [_hot, _ore, _flux]:
		UI.loose(l, 7)


func set_action(a: Dictionary) -> void:
	var other: bool = a.get("tip", "").get_slice("\n", 0) != action.get("tip", "").get_slice("\n", 0)
	action = a
	disabled = a.is_empty()
	self_modulate.a = 0.0 if disabled else 1.0       # no button, no hole: just the board
	_hot.text = "" if a.is_empty() else OS.get_keycode_string(key) + ("  " + a.badge if a.has("badge") else "")
	var gold: int = a.get("cost", {}).get("gold", 0)
	var wood: int = a.get("cost", {}).get("wood", 0)
	_ore.text = str(gold) if gold > 0 else ""
	_flux.text = str(wood) if wood > 0 else ""
	_flux.visible = wood > 0
	UI.ink(_ore, UI.ORE if Run.gold >= gold else UI.BAD)
	UI.ink(_flux, UI.FLUX if Run.wood >= wood else UI.BAD)
	if a.is_empty():
		_pic.texture = null
	elif a.has("type"):
		_pic.texture = Portraits.of(a.type)
	else:
		_pic.texture = UI.icon(a.icon)
	if a.has("cost"):
		var can := Run.can_afford(a.cost)
		if can and not _could and not other:
			_shine = 1.0
		_could = can


## Every frame. hud keeps `locked` and `ready_in` up to date.
func tick(hud: Hud) -> void:
	if _shine > 0:
		_shine = maxf(0.0, _shine - get_process_delta_time() * 1.6)
		_top.queue_redraw()
	if action.is_empty():
		if _cd > 0:
			_cd = 0
			_top.queue_redraw()
		return
	var dull := 0.0
	if action.has("cost") and not Run.can_afford(action.cost):
		dull = 0.55
	if locked:
		dull = 0.72
	var cd := 0.0
	if action.has("ability"):
		var wait: Array = hud.ready_in.get(action.ability, [999.0, 1.0])
		_left = wait[0]
		cd = wait[1]
	var m := Color.WHITE.lerp(Color(0.34, 0.27, 0.22), dull)
	_pic.modulate = Color(m, 1.0 - dull * 0.35)
	if cd != _cd:
		if cd <= 0 and _cd > 0:
			_shine = 1.0
		_cd = cd
		_top.queue_redraw()


func _draw_top() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-6)
	if _cd > 0:                    # a shadow that turns away like the hand of a clock
		var mid := r.get_center()
		var pts := PackedVector2Array([mid])
		var from := 1.0 - minf(_cd, 1.0)
		for i in 33:
			var v := Vector2.from_angle(-PI / 2 + TAU * lerpf(from, 1.0, i / 32.0))
			pts.append(mid + v * (r.size.x / 2 / maxf(absf(v.x), absf(v.y))))
		if _cd > 0.01:
			_top.draw_colored_polygon(pts, Color(0.05, 0.03, 0.02, 0.72))
		if _left > 0.95 and _left < 900:
			var s := str(ceili(_left))
			var wd := UI.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			var at := mid + Vector2(-wd / 2, 9)
			_top.draw_string_outline(UI.bold, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 7, Color(0.08, 0.04, 0.02, 0.9))
			_top.draw_string(UI.bold, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UI.TEXT)
	if _shine > 0:
		_top.draw_texture_rect(UI.art("glow"), Rect2(Vector2.ZERO, size).grow(26.0 * (1.0 - _shine) + 6), false, Color(1.0, 0.82, 0.35, _shine))
