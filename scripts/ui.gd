class_name UI
## Shared look for panels, labels and buttons.

const BG := Color(0.045, 0.06, 0.095, 0.9)
const LINE := Color(0.27, 0.35, 0.47, 0.85)
const TEXT := Color("e4ebf5")
const DIM := Color("93a1b5")
const ORANGE := Color("ff8a2b")
const GOLD := Color("ffc04d")
const GOOD := Color("7dffa0")
const BAD := Color("ff6a5a")
const ORE := Color("6ff2ff")
const FLUX := Color("7dffa0")
const PLAYERS := [Color("ffc04d"), Color("6fb7ff"), Color("d29bff")]   # by seat in co-op, the host first

static var bold: Font = preload("res://assets/fonts/ChakraPetch-Bold.ttf")


static func box(bg := BG, line := LINE, border := 1, cut := 9, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = line
	s.set_border_width_all(border)
	s.set_corner_radius_all(cut)
	s.corner_detail = 1    # one segment per corner = cut corners
	s.set_content_margin_all(pad)
	return s


static func panel(bg := BG, line := LINE, border := 1, cut := 9, pad := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, line, border, cut, pad))
	return p


static func label(text := "", size := 16, col := TEXT, is_bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if is_bold:
		l.add_theme_font_override("font", bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func icon(id: String) -> Texture2D:
	return load("res://assets/icons/%s.svg" % id)


static func image(tex: Texture2D, size: float, tint := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = Vector2(size, size)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate = tint
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func button(text: String, size := 18, accent := ORANGE, filled := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_font_override("font", bold)
	var base := accent if filled else Color(0.09, 0.12, 0.18, 0.95)
	b.add_theme_stylebox_override("normal", box(base, accent, 1, 7, 9))
	b.add_theme_stylebox_override("hover", box(base.lightened(0.14), accent.lightened(0.2), 2, 7, 9))
	b.add_theme_stylebox_override("pressed", box(base.darkened(0.2), accent, 2, 7, 9))
	b.add_theme_stylebox_override("disabled", box(Color(0.08, 0.1, 0.14, 0.8), Color(0.25, 0.3, 0.38), 1, 7, 9))
	var fg := Color("10151f") if filled else TEXT
	for s in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(s, fg)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.5, 0.58))
	return b
