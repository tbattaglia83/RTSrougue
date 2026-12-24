class_name Minimap
extends Control

## The fog map is bright where the player sees: turn it into a dark cover.
const FOG_SHADER := "shader_type canvas_item;
void fragment() {
	float v = texture(TEXTURE, UV).r;
	COLOR = vec4(0.012, 0.018, 0.035, mix(0.93, 0.5, smoothstep(0.08, 0.45, v)) * (1.0 - smoothstep(0.45, 1.0, v)));
}"

var w: World
var c: Controls
var hud: Hud
var _back: ImageTexture
var _marks: Control
var _t := 0.0


func setup(world: World, controls: Controls) -> void:
	w = world
	c = controls
	var img := Image.create(World.SIZE, World.SIZE, false, Image.FORMAT_RGB8)
	var g: Color = w.stage.ground[1].darkened(0.25)
	var r: Color = w.stage.rock.darkened(0.65)
	for x in World.SIZE:
		for y in World.SIZE:
			img.set_pixel(x, y, r if w.grid.is_point_solid(Vector2i(x, y)) else g)
	_back = ImageTexture.create_from_image(img)
	if w.fog_texture():
		var fog := TextureRect.new()
		fog.texture = w.fog_texture()
		fog.set_anchors_preset(Control.PRESET_FULL_RECT)
		fog.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh := Shader.new()
		sh.code = FOG_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = sh
		fog.material = mat
		add_child(fog)
	_marks = Control.new()
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0:
		_t = 0.06
		_marks.queue_redraw()


func _p(v: Vector2) -> Vector2:
	return v / World.SIZE * size


func _draw() -> void:
	draw_texture_rect(_back, Rect2(Vector2.ZERO, size), false)


func _draw_marks() -> void:
	if w == null or not is_instance_valid(w):
		return
	for n in w.nodes:
		if w.explored(n.pos):
			_marks.draw_rect(Rect2(_p(n.pos) - Vector2(1.5, 1.5), Vector2(3, 3)), Color("6ff2ff") if n.kind == "ore" else Color("7dffa0"))
	for ch in w.chests:
		if ch.known:
			var p := _p(ch.pos)
			_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), Color.BLACK)
			_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3.5), p + Vector2(3.5, 0), p + Vector2(0, 3.5), p + Vector2(-3.5, 0)]), DB.CHESTS[ch.tier].color.lerp(Color("ffc04d"), 0.4))
	for e in w.ents:
		if not e.seen:
			continue
		var s: float = maxf(3.0, e.radius * 2.0 / World.SIZE * size.x)
		var col := Color("ff8a2b") if e.team == DB.PLAYER else Color("ff3b6e")
		if e.type == "courier":
			col = Color("ffe04d") if int(w.time * 4) % 2 == 0 else Color("ff3b6e")
			s = 6
		_marks.draw_rect(Rect2(_p(e.pos) - Vector2(s, s) / 2, Vector2(s, s)), col)
	if w.time - w.under_attack_t < 8.0:
		for i in 2:
			var k := fmod(w.time * 0.9 + i * 0.5, 1.0)
			_marks.draw_arc(_p(w.under_attack_pos), 5 + k * 22, 0, TAU, 24, Color(1.0, 0.35, 0.3, 1.0 - k), 2.5)
	if hud and hud.incoming() != Vector2.INF:      # arrows that run from the attack to the base
		var from := _p(hud.incoming())
		var to := _p(World.START)
		var dir := (to - from).normalized()
		var way := maxf(0.0, from.distance_to(to) - 14.0)
		var side := dir.orthogonal() * 5.0
		for i in 4:
			var k := fmod(w.time * 0.45 + i * 0.25, 1.0)
			var tip := from + dir * way * k
			_marks.draw_polyline(PackedVector2Array([tip - dir * 5 + side, tip, tip - dir * 5 - side]), Color(1.0, 0.36, 0.3, sin(k * PI)), 2.5)
	# camera outline
	var vs := get_viewport_rect().size
	var pts := PackedVector2Array()
	for q in [Vector2(0, 0), Vector2(vs.x, 0), vs, Vector2(0, vs.y), Vector2(0, 0)]:
		pts.append(_p(c.ground_at(q)).clamp(Vector2.ZERO, size))
	_marks.draw_polyline(pts, Color(1, 1, 1, 0.8), 1.5)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
		if c.mode != "":
			c.cancel_mode()
		else:
			c.smart_order(_ground(ev.position), null, ev.shift_pressed)
		accept_event()
	elif (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var at := _ground(ev.position)
		if c.mode == "attack" and ev is InputEventMouseButton:
			c.attack_order(at, null, ev.shift_pressed)
			if not ev.shift_pressed:
				c.cancel_mode()
		else:
			c.focus = at
		accept_event()


func _ground(p: Vector2) -> Vector2:
	return (p / size * World.SIZE).clamp(Vector2(2, 2), Vector2(World.SIZE - 2, World.SIZE - 2))
