class_name CardButton
extends Button
## One square of the command card: picture, hotkey, and cooldown or cost state.

var key := 0
var action := {}
var _pic: TextureRect
var _hot: Label
var _cd := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(66, 66)
	focus_mode = Control.FOCUS_NONE
	add_theme_stylebox_override("normal", UI.box(Color(0.09, 0.12, 0.18, 1), UI.LINE, 1, 7, 2))
	add_theme_stylebox_override("hover", UI.box(Color(0.15, 0.2, 0.29, 1), UI.ORANGE, 2, 7, 2))
	add_theme_stylebox_override("pressed", UI.box(Color(0.24, 0.16, 0.1, 1), UI.ORANGE, 2, 7, 2))
	add_theme_stylebox_override("disabled", UI.box(Color(0.05, 0.07, 0.11, 0.7), Color(0.16, 0.2, 0.27), 1, 7, 2))
	_pic = UI.image(null, 0)
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	add_child(_pic)
	_hot = UI.label("", 13, UI.GOLD, true)
	_hot.position = Vector2(6, 1)
	_hot.add_theme_color_override("font_outline_color", Color.BLACK)
	_hot.add_theme_constant_override("outline_size", 5)
	add_child(_hot)


func set_action(a: Dictionary) -> void:
	action = a
	disabled = a.is_empty()
	_hot.text = "" if a.is_empty() else OS.get_keycode_string(key)
	if a.is_empty():
		_pic.texture = null
	elif a.has("type"):
		_pic.texture = Portraits.of(a.type)
		_pic.modulate = Color.WHITE
	else:
		_pic.texture = UI.icon(a.icon)
		_pic.modulate = Color(a.tint, 1)


func tick(hud: Hud) -> void:
	if action.is_empty():
		if _cd > 0:
			_cd = 0
			queue_redraw()
		return
	var a := 1.0
	if action.has("cost") and not Run.can_afford(action.cost):
		a = 0.35
	if action.get("needs", "") != "" and not hud.w.has_ready(action.needs):
		a = 0.25
	var cd := 0.0
	if action.has("ability"):
		cd = 1.0
		for u in hud.c.units():
			if u.ability == action.ability:
				cd = minf(cd, u.ability_cd / DB.ABILITIES[u.ability].cd)
	_pic.modulate.a = a if cd <= 0 else 0.4
	if cd != _cd:
		_cd = cd
		queue_redraw()


func _draw() -> void:
	if _cd > 0:
		var h := size.y * minf(_cd, 1.0)
		draw_rect(Rect2(2, size.y - h, size.x - 4, h - 2), Color(1, 0.75, 0.3, 0.2))
