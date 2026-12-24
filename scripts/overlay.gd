class_name Overlay
extends Control
## Drawn over the 3D view: health bars, chest prices, selection box, rally lines, floating text.

var w: World
var c: Controls
var hud: Hud
var font: Font = preload("res://assets/fonts/ChakraPetch-Bold.ttf")


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if w == null or not is_instance_valid(w):
		return
	var view := get_rect().grow(60)
	for e in w.ents:
		if not e.seen or e.type == "boss":
			continue
		var hurt: bool = e.hp < e.max_hp - 0.5
		var building: bool = e.is_building and (e.progress < 1.0 or not e.queue.is_empty()) and e.team == DB.PLAYER
		if not (hurt or e.selected or e.shield > e.st.shield + 0.5 or building or is_instance_valid(c.hover) and c.hover == e or e.type == "courier"):
			continue
		if w.phase == World.Phase.LANDING or w.phase == World.Phase.LIFTOFF:
			continue
		var p := c.cam.unproject_position(e.position + Vector3(0, e.height + 0.6, 0))
		if not view.has_point(p):
			continue
		var wd := clampf(e.radius * 46.0, 26.0, 110.0)
		var r := Rect2(p.x - wd / 2, p.y - 5, wd, 5)
		draw_rect(r.grow(1.5), Color(0, 0, 0, 0.75))
		var k: float = clampf(e.hp / e.max_hp, 0, 1)
		var col := Color("ff4f6a") if e.team == DB.ENEMY else (Color("6be58a") if k > 0.6 else (Color("ffc04d") if k > 0.3 else Color("ff6a5a")))
		draw_rect(Rect2(r.position, Vector2(wd * k, 5)), col)
		if e.shield > 0:
			draw_rect(Rect2(r.position + Vector2(0, -4), Vector2(wd * minf(1, e.shield / 50.0), 3)), Color("8fd8ff"))
		if building:
			var q: float = e.progress if e.progress < 1.0 else e.train_t / e.train_time()
			draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(wd, 4)), Color(0, 0, 0, 0.7))
			draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(wd * q, 4)), Color("6ff2ff"))
		if e.type == "courier":
			_label(p + Vector2(0, -12), "$%d" % e.carried_credits if e.carried_item == "" else "Bought: " + DB.item(e.carried_item).name, Color("ffc04d"), 17)
	for ch in w.chests:
		if ch.known and not ch.opened:
			var p := c.cam.unproject_position(ch.position + Vector3(0, 2.3, 0))
			if view.has_point(p):
				var s := "FREE" if ch.cost == 0 else "$%d" % ch.cost
				_label(p, s, DB.CHESTS[ch.tier].color if Run.credits >= ch.cost else Color(0.72, 0.74, 0.78), 19 if ch != c.sel_chest else 24)
	for t in w.fx.texts:
		var p := c.cam.unproject_position(t.p + Vector3(0, 1.0 + t.t * 1.6, 0))
		_label(p, t.s, Color(t.col, 1.0 - t.t / 1.1), 20)
	# rally points and queued orders. Units sent to the same place share one line from their middle.
	var trips := {}
	for e in c.sel:
		if not Entity.ok(e) or e.team != DB.PLAYER:
			continue
		if e.is_building:
			if e.rally != Vector2.INF:
				_line(e.pos, e.rally, Color("7dffa0"))
			continue
		var stops: Array = []
		var key := ""
		for o in e.orders:
			var to: Variant = o.get("p", null)
			if o.has("t") and Entity.ok(o.t): to = o.t.pos
			if o.has("c") and is_instance_valid(o.c): to = o.c.pos
			if to == null:
				continue
			stops.append([to, Color("ff5a5a") if o.k in ["attack", "amove"] else Color("7dffa0")])
			# places in a formation lie side by side, so a rough place is enough
			key += "%s%d,%d " % [o.k, roundi(to.x / 9.0), roundi(to.y / 9.0)]
		if key == "":
			continue
		if not trips.has(key):
			trips[key] = {n = 0, from = Vector2.ZERO, stops = stops.map(func(x): return [Vector2.ZERO, x[1]])}
		var trip: Dictionary = trips[key]
		trip.n += 1
		trip.from += e.pos
		for i in stops.size():
			trip.stops[i][0] += stops[i][0]
	for trip in trips.values():
		var from: Vector2 = trip.from / trip.n
		for x in trip.stops:
			_line(from, x[0] / trip.n, x[1])
			from = x[0] / trip.n
	if w.phase == World.Phase.PLAY:
		if w.time - w.under_attack_t < 8.0:
			_pointer(w.under_attack_pos, "Base")
		if hud and hud.incoming() != Vector2.INF:
			_pointer(hud.incoming(), "Attack")
	if c.dragging:
		var r := Rect2(c.drag_from, Vector2.ZERO).expand(get_local_mouse_position())
		draw_rect(r, Color(0.49, 1, 0.63, 0.12))
		draw_rect(r, Color("7dffa0"), false, 1.5)
	if c.mode == "attack":
		var m := get_local_mouse_position()
		draw_arc(m, 14, 0, TAU, 24, Color("ff5a5a"), 2.0)
		for i in 4:
			var v := Vector2.from_angle(TAU * i / 4)
			draw_line(m + v * 9, m + v * 20, Color("ff5a5a"), 2.0)


## A red arrow towards a place that is off the screen. It moves on an ellipse that stays clear of the panels.
func _pointer(to: Vector2, what: String) -> void:
	var p := c.cam.unproject_position(Vector3(to.x, 0, to.y))
	if get_rect().grow(-30).has_point(p):
		return
	var mid := size * Vector2(0.5, 0.46)
	var v := to - c.focus                    # the camera looks north, so map directions are screen directions
	var dir := v.normalized()
	var at := mid + dir * Vector2(size.x * 0.5 - 420.0, size.y * 0.27)
	var beat := 0.5 + 0.5 * sin(w.time * 7.0)
	var side := dir.orthogonal()
	at += dir * beat * 9.0
	for pass_ in [[Color(0, 0, 0, 0.7), 5.0], [Color("ff4a3c").lightened(0.25 * beat), 0.0]]:
		var g: float = pass_[1]
		draw_colored_polygon(PackedVector2Array([at + dir * (34 + g * 1.6), at + side * (24 + g * 1.4) - dir * (12 + g), at - dir * (2 + g), at - side * (24 + g * 1.4) - dir * (12 + g)]), pass_[0])
	_label(at - dir * 42.0 + Vector2(0, 6), what, Color("ff8a7a"), 19)


func _line(a: Vector2, b: Vector2, col: Color) -> void:
	var p := c.cam.unproject_position(Vector3(a.x, 0.1, a.y))
	var q := c.cam.unproject_position(Vector3(b.x, 0.1, b.y))
	draw_line(p, q, Color(col, 0.35), 1.5, true)
	draw_circle(q, 4, Color(col, 0.7))


func _label(p: Vector2, s: String, col: Color, size_: int) -> void:
	var wd := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var at := p - Vector2(wd / 2, 0)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 6, Color(0, 0, 0, 0.8 * col.a))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)
