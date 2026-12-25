class_name Minimap
extends Control

## The fog map is bright where the player sees. Land nobody has walked yet is blank old paper.
const FOG_SHADER := "shader_type canvas_item;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9, 78.2))) * 43758.5); }
float n(vec2 p) {
	vec2 i = floor(p), f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float v = texture(TEXTURE, UV).r;
	float k = n(UV * 5.0) * 0.5 + n(UV * 13.0) * 0.3 + n(UV * 60.0) * 0.2;
	vec3 paper = mix(vec3(0.36, 0.26, 0.15), vec3(0.56, 0.43, 0.26), k);
	paper *= 1.0 - 0.55 * smoothstep(0.3, 0.75, length(UV - 0.5));
	float known = smoothstep(0.06, 0.4, v + (k - 0.5) * 0.12);
	vec3 c = mix(paper, vec3(0.09, 0.05, 0.03), smoothstep(0.0, 0.5, known) * step(0.0, v));
	COLOR = vec4(c, mix(0.96, 0.42, known) * (1.0 - smoothstep(0.45, 1.0, v)));
}"

var w: World
var c: Controls
var hud: Hud
var _back: ImageTexture
var _marks: Control
var _land: Control              # trees and mines. There are hundreds, and they hardly change
var _t := 0.0
var _land_t := 0.0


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
	_land = Control.new()
	_land.set_anchors_preset(Control.PRESET_FULL_RECT)
	_land.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_land.draw.connect(_draw_land)
	add_child(_land)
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
	_land_t -= delta
	if _land_t <= 0:
		_land_t = 1.0
		_land.queue_redraw()


func _p(v: Vector2) -> Vector2:
	return v / World.SIZE * size


func _draw() -> void:
	draw_texture_rect(_back, Rect2(Vector2.ZERO, size), false)


func _draw_land() -> void:
	if w == null or not is_instance_valid(w):
		return
	for n in w.nodes:
		if w.explored(n.pos):
			var s := 3.5 if n.kind == "gold" else 1.0
			_land.draw_rect(Rect2(_p(n.pos) - Vector2(s, s), Vector2(s, s) * 2.0), Color("ffc83c") if n.kind == "gold" else Color("3f8a4a"))


func _draw_marks() -> void:
	if w == null or not is_instance_valid(w):
		return
	for ch in w.chests:
		if ch.known:
			var p := _p(ch.pos)
			_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), Color.BLACK)
			_marks.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3.5), p + Vector2(3.5, 0), p + Vector2(0, 3.5), p + Vector2(-3.5, 0)]), DB.CHESTS[ch.tier].color.lerp(Color("ffc04d"), 0.4))
	for f in w.finds:
		if f.known:
			_marks.draw_circle(_p(f.pos), 6.0, Color.BLACK)
			_marks.draw_circle(_p(f.pos), 4.5, Choices.FINDS[f.kind].color)
			_marks.draw_circle(_p(f.pos), 1.8, Color(0.1, 0.05, 0.02))
	for e in w.ents:
		if not e.seen:
			continue
		var s: float = maxf(3.0, e.radius * 2.0 / World.SIZE * size.x)
		var col := Color("58a8ff") if e.team == DB.PLAYER else Color("ff3a22")
		if e.type == "runner":
			col = Color("ffe04d") if int(w.time * 4) % 2 == 0 else Color("ff3a22")
			s = 6
		if e.is_building:
			_marks.draw_rect(Rect2(_p(e.pos) - Vector2(s, s) / 2, Vector2(s, s)).grow(1), Color(0.08, 0.04, 0.02))
		_marks.draw_rect(Rect2(_p(e.pos) - Vector2(s, s) / 2, Vector2(s, s)), col)
		if e is Unit and e.champ != "":
			_marks.draw_arc(_p(e.pos), 6.0, 0, TAU, 16, Choices.TRAITS[e.champ].color, 2.0)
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
	var lead := w.hero()
	if lead != null:
		_marks.draw_circle(_p(lead.pos), 5.0, Color(0.08, 0.04, 0.02))
		_marks.draw_circle(_p(lead.pos), 3.6, UI.GOLD)
	for x in w.pings:
		var age: float = Time.get_ticks_msec() / 1000.0 - x.t
		if age < World.PING_TIME:
			var col: Color = World.PINGS[x.i].color
			for i in 2:
				var k := fmod(age * 1.1 + i * 0.5, 1.0)
				_marks.draw_arc(_p(x.p), 4 + k * 20, 0, TAU, 24, Color(col, 1.0 - k), 2.5)
			_marks.draw_texture_rect(UI.icon(World.PINGS[x.i].icon), Rect2(_p(x.p) - Vector2(11, 11), Vector2(22, 22)), false)
	# camera outline
	var vs := get_viewport_rect().size
	var pts := PackedVector2Array()
	for q in [Vector2(0, 0), Vector2(vs.x, 0), vs, Vector2(0, vs.y), Vector2(0, 0)]:
		pts.append(_p(c.ground_at(q)).clamp(Vector2.ZERO, size))
	_marks.draw_polyline(pts, Color(1, 0.95, 0.8, 0.9), 2.0)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
		if c.mode != "":
			c.cancel_mode()
		else:
			c.smart_order(_ground(ev.position), null, ev.shift_pressed)
		accept_event()
	elif (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var at := _ground(ev.position)
		if c.mode == "horn" and ev is InputEventMouseButton:
			c.horn_order(at)
		elif c.mode == "attack" and ev is InputEventMouseButton:
			c.attack_order(at, null, ev.shift_pressed)
			if not ev.shift_pressed:
				c.cancel_mode()
		else:
			c.focus = at
		accept_event()


func place_under_mouse() -> Vector2:
	return _ground(get_local_mouse_position())


func _ground(p: Vector2) -> Vector2:
	return (p / size * World.SIZE).clamp(Vector2(2, 2), Vector2(World.SIZE - 2, World.SIZE - 2))
