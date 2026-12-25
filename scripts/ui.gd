class_name UI
## Shared look for boards, labels, buttons, pictures and pointers. The frames themselves are in ui_frame.gd.

const TEXT := Color("f6e8c9")      # on wood and cloth
const DIM := Color("c9ae84")
const INK := Color("2b190d")       # on paper
const INK_DIM := Color("6f4f2f")
const INK_RED := Color("a01a10")
const INK_GREEN := Color("2c6b1c")
const GOLD := Color("ffcc4d")
const GOOD := Color("9be35c")
const BAD := Color("ff6b4a")
const ORE := Color("ffd45e")       # gold
const FLUX := Color("e6ad72")      # wood
const BLUE := Color("7db9ff")
const SHADE := Color(0.05, 0.025, 0.01, 0.66)      # over the game, behind a board
const PLAYERS := [Color("ffc04d"), Color("6fb7ff"), Color("d29bff")]   # by seat in co-op, the host first

static var font: Font = _font("Broadpen")
static var bold: Font = _font("Broadpen-Bold")
static var _pointer := ""
static var _kept := {}             # pictures in use: one drawn by hand would vanish if nobody held on to it


## Our own letters; the ones they lack (accents in a friend's name) come from the other font.
static func _font(name_: String) -> Font:
	var f := FontVariation.new()
	f.base_font = load("res://assets/fonts/%s.ttf" % name_)
	f.fallbacks = [load("res://assets/fonts/ChakraPetch-Bold.ttf")]
	return f


static func box(kind := "panel", pad := -1.0) -> UIFrame:
	return UIFrame.make(kind, pad)


static func board(kind := "panel", pad := -1.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(kind, pad))
	return p


static func label(text := "", size := 16, col := TEXT, is_bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_font_override("font", bold if is_bold else font)
	ink(l, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Light words get a shadow, dark ones on paper don't.
static func ink(l: Label, col: Color) -> void:
	if l.has_theme_color_override("font_color") and l.get_theme_color("font_color") == col:
		return       # each change makes the label lay itself out again
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.04, 0.02, 0.0, 0.8) if col.get_luminance() > 0.42 else Color.TRANSPARENT)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)


## Words that lie straight over the game.
static func loose(l: Label, thick := 8) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0.09, 0.045, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", thick)
	return l


static func icon(id: String) -> Texture2D:
	var path := "res://assets/icons/%s.png" % id
	if not _kept.has(path):
		_kept[path] = load(path if ResourceLoader.exists(path) else "res://assets/icons/hold.png")
	return _kept[path]


static func art(id: String) -> Texture2D:
	var path := "res://assets/ui/%s.png" % id
	if not _kept.has(path):
		_kept[path] = load(path)
	return _kept[path]


static func image(tex: Texture2D, size: float, tint := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate = tint
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## kind: wood for most, blue for the one that matters most, red for leaving.
static func button(text: String, size := 18, kind := "wood") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_font_override("font", bold)
	dress(b, kind)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	lively(b)
	return b


static func dress(b: Button, kind: String) -> void:
	for s in ["normal", "hover", "pressed", "disabled"]:
		var k := UIFrame.make("btn_" + kind, -1.0, "" if s == "normal" else "_" + s)
		if s == "pressed":
			k.content_margin_top += 3
			k.content_margin_bottom -= 3
		b.add_theme_stylebox_override(s, k)
	b.add_theme_stylebox_override("hover_pressed", b.get_theme_stylebox("pressed"))
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, Color("fff3d6"))
	b.add_theme_color_override("font_disabled_color", Color("a3917a"))
	b.add_theme_color_override("font_outline_color", Color(0.12, 0.05, 0.02, 0.85))
	b.add_theme_constant_override("outline_size", 5)


## Grows a little under the pointer, and gives way when pressed.
static func lively(b: BaseButton, by := 1.035) -> void:
	var to := func(k: float, t: float) -> void:
		if b.is_inside_tree():
			b.pivot_offset = b.size / 2
			b.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(b, "scale", Vector2.ONE * k, t).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.mouse_entered.connect(func(): if not b.disabled: to.call(by, 0.12))
	b.mouse_exited.connect(func(): to.call(1.0, 0.1))
	b.button_down.connect(func(): to.call(0.97, 0.05))
	b.button_up.connect(func(): to.call(by if b.is_hovered() else 1.0, 0.16))


## A bar in an iron trough. col is the colour of what fills it.
static func gauge(col: Color, size: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = size
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.0
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := box("bar")
	back.zoom = clampf(size.y / 14.0, 0.4, 1.4)
	b.add_theme_stylebox_override("background", back)
	var full := box("fill")
	full.tint = col
	var i := maxf(1.5, size.y * 0.25)
	full.inset = Vector4(i, i, i, i)
	b.add_theme_stylebox_override("fill", full)
	return b


## A picture in a brass frame, with painted light behind it. back: blue, red or gold.
static func picture(tex: Texture2D, size: float, back := "blue") -> Control:
	var p := Control.new()
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.clip_contents = false
	var k := clampf(size / 118.0, 0.42, 1.0)
	var rim := box("frame")
	rim.zoom = k
	p.draw.connect(func():
		var r := Rect2(Vector2.ZERO, p.size)
		var inner := r.grow(-9.0 * k)
		p.draw_texture_rect(art("back_" + back), inner, false)
		if tex:
			p.draw_texture_rect(tex, inner.grow(-1.0), false)
		p.draw_style_box(rim, r))
	return p


## The mouse pointer: point, hand, sword, pick, hammer or target.
static func pointer(kind: String) -> void:
	if DisplayServer.get_name() == "headless" or kind == _pointer:
		return
	_pointer = kind
	var img: Image = art("cur_" + kind).get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	var px := clampi(roundi(DisplayServer.window_get_size().y / 900.0 * 38.0), 30, 96)
	img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	var tip: Vector2 = {"hand": Vector2(0.33, 0.04), "target": Vector2(0.5, 0.5), "pick": Vector2(0.1, 0.1), "hammer": Vector2(0.1, 0.1)}.get(kind, Vector2(0.03, 0.03))
	Input.set_custom_mouse_cursor(ImageTexture.create_from_image(img), Input.CURSOR_ARROW, tip * px)
	if kind == "point":
		var hand: Image = art("cur_hand").get_image()
		if hand.is_compressed():
			hand.decompress()
		hand.clear_mipmaps()
		hand.resize(px, px, Image.INTERPOLATE_LANCZOS)
		Input.set_custom_mouse_cursor(ImageTexture.create_from_image(hand), Input.CURSOR_POINTING_HAND, Vector2(0.33, 0.04) * px)
