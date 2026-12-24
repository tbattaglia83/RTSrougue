class_name Minimap
extends Control

var w: World
var c: Controls
var _back: ImageTexture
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


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0:
		_t = 0.06
		queue_redraw()


func _p(v: Vector2) -> Vector2:
	return v / World.SIZE * size


func _draw() -> void:
	if w == null or not is_instance_valid(w):
		return
	draw_texture_rect(_back, Rect2(Vector2.ZERO, size), false)
	if w.fog_texture():
		# the fog map is a brightness map, so multiply by drawing its dark parts per cell
		var cell := size / World.FOG
		for y in World.FOG:
			var run := 0
			var last := -1
			for x in World.FOG + 1:
				var v: int = -2 if x == World.FOG else (0 if w._vision[y * World.FOG + x] == 1 else (1 if w._explored[y * World.FOG + x] == 1 else 2))
				if v != last:
					if last > 0:
						draw_rect(Rect2(run * cell.x, y * cell.y, (x - run) * cell.x, cell.y + 0.5), Color(0.01, 0.015, 0.03, 0.42 if last == 1 else 0.86))
					run = x
					last = v
	for n in w.nodes:
		if w.explored(n.pos):
			draw_rect(Rect2(_p(n.pos) - Vector2(1.5, 1.5), Vector2(3, 3)), Color("6ff2ff") if n.kind == "ore" else Color("7dffa0"))
	for ch in w.chests:
		if ch.known:
			var p := _p(ch.pos)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), Color.BLACK)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3.5), p + Vector2(3.5, 0), p + Vector2(0, 3.5), p + Vector2(-3.5, 0)]), DB.CHESTS[ch.tier].color.lerp(Color("ffc04d"), 0.4))
	for e in w.ents:
		if not e.seen:
			continue
		var s: float = maxf(3.0, e.radius * 2.0 / World.SIZE * size.x)
		var col := Color("ff8a2b") if e.team == DB.PLAYER else Color("ff3b6e")
		if e.type == "courier":
			col = Color("ffe04d") if int(w.time * 4) % 2 == 0 else Color("ff3b6e")
			s = 6
		draw_rect(Rect2(_p(e.pos) - Vector2(s, s) / 2, Vector2(s, s)), col)
	if w.time - w.under_attack_t < 4.0:
		draw_arc(_p(w.under_attack_pos), 6 + fmod(w.time * 20, 14), 0, TAU, 20, Color("ff5a5a"), 2.0)
	# camera outline
	var vs := get_viewport_rect().size
	var pts := PackedVector2Array()
	for q in [Vector2(0, 0), Vector2(vs.x, 0), vs, Vector2(0, vs.y), Vector2(0, 0)]:
		pts.append(_p(c.ground_at(q)).clamp(Vector2.ZERO, size))
	draw_polyline(pts, Color(1, 1, 1, 0.8), 1.5)


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
		c.smart_order(ev.position / size * World.SIZE, null, ev.shift_pressed)
		accept_event()
	elif (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var at: Vector2 = ev.position / size * World.SIZE
		if c.mode == "attack" and ev is InputEventMouseButton:
			c.attack_order(at, null, ev.shift_pressed)
			c.cancel_mode()
		else:
			c.focus = at
		accept_event()
