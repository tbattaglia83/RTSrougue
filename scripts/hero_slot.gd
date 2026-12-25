class_name HeroSlot
extends Control
## The one who leads the run, as a portrait beside the map: health, level, what is missing for the next one,
## and the seconds until it is back when it has fallen. A click selects it, a second one goes there.

const SIDE := 124.0

var hud: Hud
var _pic: Control
var _top: Control
var _shown := ""
var _level := 0
var _shine := 0.0


func setup(hud_: Hud) -> void:
	hud = hud_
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
	_level = Run.hero_level()
	visible = false


func _tip() -> String:
	if Run.hero == "":
		return ""
	var d := DB.info(Run.hero)
	var l := Run.hero_level()
	var ab: Dictionary = DB.ABILITIES[d.ability]
	var next := "The highest level there is." if l > Choices.HERO_XP.size() else "%d of %d for level %d. Orcs that die nearby teach the most." % [int(Run.hero_xp), Choices.HERO_XP[l - 1], l + 1]
	return "[b]%s, level %d[/b]  %s\n%s\n[b]%s:[/b] %s\n[color=#6f4f2f]%s[/color]" % [d.name, l, Hud._key("H"), d.desc, ab.name, ab.desc, next]


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		press()
		accept_event()


func press() -> void:
	if not hud.c.pick_hero():
		Sfx.play("deny")


func _process(delta: float) -> void:
	visible = Run.hero != ""
	if not visible:
		return
	if _shown != Run.hero:
		_shown = Run.hero
		if _pic:
			_pic.queue_free()
		_pic = UI.picture(Portraits.of(Run.hero), SIDE, "blue")
		_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pic.size = Vector2(SIDE, SIDE)
		add_child(_pic)
		move_child(_pic, 0)
	if Run.hero_level() != _level:
		_level = Run.hero_level()
		_shine = 1.0
		Hud._pop(self, 1.14)
	_shine = maxf(0.0, _shine - delta * 0.7)
	_pic.modulate = Color(0.45, 0.42, 0.42) if hud.w.hero_t > 0.0 else Color.WHITE
	_top.queue_redraw()


func _draw_top() -> void:
	if Run.hero == "":
		return
	var r := Rect2(Vector2.ZERO, size).grow(-9)
	if _shine > 0:
		_top.draw_texture_rect(UI.art("glow"), Rect2(Vector2.ZERO, size).grow(46.0 * (1.0 - _shine) + 8), false, Color(1.0, 0.82, 0.35, _shine))
	var h := hud.w.hero()
	var bar := Rect2(r.position.x + 4, r.end.y - 19, r.size.x - 8, 9)
	_top.draw_rect(bar.grow(2), Color(0.1, 0.055, 0.03, 0.9))
	if h != null:
		var k := clampf(h.hp / h.max_hp, 0.0, 1.0)
		_top.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), Color("7ad63e") if k > 0.6 else (Color("ffb92e") if k > 0.3 else Color("ff5a3a")))
	elif hud.w.hero_t > 0.0:
		_word(str(ceili(hud.w.hero_t)), r.get_center() + Vector2(0, 12), 40, UI.TEXT)
	var xp := Rect2(bar.position.x, bar.end.y + 3, bar.size.x, 5)
	_top.draw_rect(xp.grow(1), Color(0.1, 0.055, 0.03, 0.9))
	var l := Run.hero_level()
	var from: float = 0.0 if l == 1 else Choices.HERO_XP[l - 2]
	var part: float = 1.0 if l > Choices.HERO_XP.size() else (Run.hero_xp - from) / (Choices.HERO_XP[l - 1] - from)
	_top.draw_rect(Rect2(xp.position, Vector2(xp.size.x * part, xp.size.y)), UI.GOLD)
	# a round shield with the level on the corner, the key on the other
	var at := Vector2(size.x - 20, 21)
	_top.draw_circle(at, 17, Color(0.1, 0.055, 0.03))
	_top.draw_circle(at, 14.5, Color("b8862a"))
	_word(str(l), at + Vector2(0, 8), 22, Color("fff6dc"))
	_word("H", Vector2(24, 32), 24, Color("fff0b8"))


func _word(s: String, at: Vector2, size_: int, col: Color) -> void:
	at.x -= UI.bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x / 2
	_top.draw_string_outline(UI.bold, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 8, Color(0.08, 0.04, 0.02, 0.9))
	_top.draw_string(UI.bold, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)
