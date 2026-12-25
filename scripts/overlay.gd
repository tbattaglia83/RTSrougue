class_name Overlay
extends Control
## Drawn over the 3D view: health bars, chest prices, selection box, rally lines, floating text.

var w: World
var c: Controls
var hud: Hud
var font: Font = UI.bold
var _taken: Array[Rect2] = []      # bars, prices and names of this picture: nothing is written over them


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if w == null or not is_instance_valid(w):
		return
	var view := get_rect().grow(60)
	_taken.clear()
	var champs := []
	var cam := c.cam
	for e in ([] if w.phase == World.Phase.LANDING or w.phase == World.Phase.LIFTOFF else w.ents):
		if not e.seen or e.inside or e.type == "boss":
			continue
		var hurt: bool = e.hp < e.max_hp - 0.5
		var building: bool = e.is_building and (e.progress < 1.0 or not e.queue.is_empty()) and e.team == DB.PLAYER
		if not (hurt or building or is_instance_valid(c.hover) and c.hover == e or e.type == "runner" or (e is Unit and (e.champ != "" or e.is_hero()))):
			continue
		var p := cam.unproject_position(e.position + Vector3(0, e.height + 0.6, 0))
		if not view.has_point(p):
			continue
		var wd := clampf(e.radius * 42.0, 22.0, 110.0)
		var tall := 5.0 if e.is_building or e.selected else 3.0
		var r := Rect2(p.x - wd / 2, p.y - tall, wd, tall)
		draw_rect(r.grow(1.0), Color(0.1, 0.055, 0.03, 0.85))
		_taken.append(r.grow_individual(2, 6, 2, 3))
		var k: float = clampf(e.hp / e.max_hp, 0, 1)
		var col := Color("ef3a22") if e.team == DB.ENEMY else (Color("7ad63e") if k > 0.6 else (Color("ffb92e") if k > 0.3 else Color("ff5a3a")))
		draw_rect(Rect2(r.position, Vector2(wd * k, tall)), col)
		draw_rect(Rect2(r.position, Vector2(wd * k, tall * 0.33)), col.lightened(0.45))
		if e.shield > 0:
			draw_rect(Rect2(r.position + Vector2(0, -3), Vector2(wd * minf(1, e.shield / 50.0), 2)), Color("8fd8ff"))
		if building:
			var q: float = e.progress if e.progress < 1.0 else e.train_t / e.train_time()
			draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(wd, 4)).grow(1), Color(0.1, 0.055, 0.03, 0.9))
			draw_rect(Rect2(r.position + Vector2(0, 7), Vector2(wd * q, 4)), UI.GOLD)
		if e is Unit and e.champ != "":
			champs.append([p + Vector2(0, -13), e.title(), Choices.TRAITS[e.champ].color.lightened(0.35)])
		if e.type == "runner":
			_label(p + Vector2(0, -12), "%d gold" % e.carried_credits if e.carried_item == "" else "Bought: " + DB.item(e.carried_item).name, Color("ffc04d"), 17)
	for ch in w.chests:
		if ch.known and not ch.opened and not w.fx.buried(ch.pos):
			var p := c.cam.unproject_position(ch.position + Vector3(0, 2.3, 0))
			if view.has_point(p):
				_taken.append(Rect2(p.x - 36, p.y - 21, 72, 28))
				_price(p, ch.cost, Run.gold >= ch.cost, 21 if ch != c.sel_chest else 27)
	champs.sort_custom(func(a, b): return a[0].y > b[0].y)
	for x in champs:
		_name(x[0], x[1], x[2], 17)
	_find_names(view)
	for t in w.fx.texts:
		var p := c.cam.unproject_position(t.p + Vector3(0, 1.0 + t.t * 1.6, 0))
		_label(p, t.s, Color(t.col, 1.0 - t.t / 1.1), 20)
	for t in w.fx.icons:           # a legendary item at work: its picture jumps up
		var p := c.cam.unproject_position(t.p + Vector3(0, 1.0 + 1.3 * ease(minf(1.0, t.t * 2.0), 0.4), 0))
		var d := 44.0 * (1.0 + 0.5 * exp(-t.t * 9.0)) * minf(1.0, t.t * 10.0)
		var see := clampf((1.3 - t.t) * 3.0, 0.0, 1.0)
		draw_circle(p, d * 0.6, Color(0.1, 0.055, 0.03, 0.75 * see))
		draw_arc(p, d * 0.6, 0, TAU, 28, Color(Color("ffc93c") if t.team == DB.PLAYER else Color("ff4a2e"), see), 3.0, true)
		draw_texture_rect(UI.icon(t.id), Rect2(p - Vector2(d, d) / 2, Vector2(d, d)), false, Color(1, 1, 1, see))
	# rally points and queued orders. Units sent to the same place share one line from their middle.
	var trips := {}
	for e in c.sel:
		if not Entity.ok(e) or e.team != DB.PLAYER:
			continue
		if e.is_building:
			if e.rally != Vector2.INF:
				_line(e.pos, e.rally, Color("a8e85c"))
			continue
		var stops: Array = []
		var key := ""
		for o in e.orders:
			var to: Variant = o.get("p", null)
			if o.has("t") and Entity.ok(o.t): to = o.t.pos if o.t.seen else o.get("last", e.pos)
			if o.has("c") and is_instance_valid(o.c): to = o.c.pos
			if to == null:
				continue
			stops.append([to, Color("ff5a3a") if o.k in ["attack", "amove"] else Color("a8e85c")])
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
	for x in w.pings:
		_ping(x)
	if c.dragging:
		var r := Rect2(c.drag_from, Vector2.ZERO).expand(get_local_mouse_position())
		draw_rect(r, Color(0.49, 1, 0.63, 0.12))
		draw_rect(r, Color("a8e85c"), false, 1.5)


## Where a friend points: a sign that hops on the spot, or an arrow towards it.
func _ping(x: Dictionary) -> void:
	var age: float = Time.get_ticks_msec() / 1000.0 - x.t
	if age > World.PING_TIME:
		return
	var kind: Dictionary = World.PINGS[x.i]
	_pointer(x.p, "%s: %s" % [Run.player_name(x.who), kind.text], kind.color)
	var p := c.cam.unproject_position(Vector3(x.p.x, 0.1, x.p.y))
	if not get_rect().grow(-30).has_point(p):
		return
	var see := clampf((World.PING_TIME - age) * 2.0, 0.0, 1.0)
	for i in 2:
		var k := fmod(age * 0.9 + i * 0.5, 1.0)
		draw_set_transform(p, 0.0, Vector2(1.0, 0.55))
		draw_arc(Vector2.ZERO, 12.0 + 52.0 * k, 0, TAU, 40, Color(kind.color, (1.0 - k) * see), 4.0, true)
	draw_set_transform(Vector2.ZERO)
	var d := 58.0 * (1.0 + 0.5 * exp(-age * 7.0))
	var up := 46.0 + absf(sin(age * 4.0)) * 14.0
	draw_texture_rect(UI.icon(kind.icon), Rect2(p - Vector2(d / 2, d / 2 + up), Vector2(d, d)), false, Color(1, 1, 1, see))
	_label(p - Vector2(0, up + d * 0.5 + 6), Run.player_name(x.who), Color(UI.PLAYERS[x.who % UI.PLAYERS.size()], see), 18)


## An arrow towards a place that is off the screen. It moves on an ellipse that stays clear of the panels.
func _pointer(to: Vector2, what: String, tint := Color("ff4a3c")) -> void:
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
	for pass_ in [[Color(0, 0, 0, 0.7), 5.0], [tint.lightened(0.25 * beat), 0.0]]:
		var g: float = pass_[1]
		draw_colored_polygon(PackedVector2Array([at + dir * (34 + g * 1.6), at + side * (24 + g * 1.4) - dir * (12 + g), at - dir * (2 + g), at - side * (24 + g * 1.4) - dir * (12 + g)]), pass_[0])
	_label(at - dir * 42.0 + Vector2(0, 6), what, tint.lightened(0.3), 19)


func _line(a: Vector2, b: Vector2, col: Color) -> void:
	var p := c.cam.unproject_position(Vector3(a.x, 0.1, a.y))
	var q := c.cam.unproject_position(Vector3(b.x, 0.1, b.y))
	draw_line(p, q, Color(col, 0.35), 1.5, true)
	draw_circle(q, 4, Color(col, 0.7))


## The names of the things near the mouse or near someone of yours, two at most.
func _find_names(view: Rect2) -> void:
	var near := []
	for f in w.finds:
		if not f.known:
			continue
		var p := c.cam.unproject_position(f.position + Vector3(0, Find.TALL[f.kind], 0))
		if not view.has_point(p) or hud and hud.board.visible and hud.board.get_global_rect().grow(12).has_point(p):
			continue
		var far := c.cam.unproject_position(f.position + Vector3(0, 1.0, 0)).distance_to(get_local_mouse_position())
		if f == c.sel_chest or far < 110.0:
			near.append([far if f != c.sel_chest else 0.0, f, p])
		elif not w.near(f.pos, 11.0, DB.PLAYER).is_empty():
			near.append([1000.0 + far, f, p])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for x in near.slice(0, 2):
		var d: Dictionary = Choices.FINDS[x[1].kind]
		_name(x[2], d.name, d.color.lightened(0.3), 18 if x[1] != c.sel_chest else 21)


## A name in the nearest place, above or a little to the side, where it covers no bar, price or other name.
func _name(p: Vector2, s: String, col: Color, size_: int) -> void:
	var wd := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var r := Rect2(p.x - wd / 2 - 4, p.y - size_, wd + 8, size_ + 5)
	var home := r.position
	var least := INF
	for up in 12:
		for side in [0.0, -0.3, 0.3, -0.6, 0.6]:
			var q := Rect2(home + Vector2(side * wd, up * -7.0), r.size)
			var away := up * 7.0 + absf(side) * wd * 0.6
			if away < least and not _taken.any(func(t): return t.intersects(q)):
				least = away
				r = q
	_taken.append(r)
	_label(r.position + Vector2(r.size.x / 2, size_), s, col, size_)


func _label(p: Vector2, s: String, col: Color, size_: int) -> void:
	var wd := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var at := p - Vector2(wd / 2, 0)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 6, Color(0, 0, 0, 0.8 * col.a))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)


## A little board on a string, sawn by somebody in a hurry.
func _tag(r: Rect2) -> void:
	var cut := r.size.y * 0.32
	var a := r.position
	var z := r.end
	var edge := PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(z.x, a.y + 1.5), Vector2(z.x - 2.0, z.y), Vector2(a.x + cut, z.y - 1.0), Vector2(a.x, z.y - cut), Vector2(a.x + 1.0, a.y + cut)])
	var hole := Vector2(a.x + cut * 0.95, (a.y + z.y) * 0.5)
	draw_polyline(PackedVector2Array([hole, hole + Vector2(-r.size.y * 0.55, r.size.y * 0.35), hole + Vector2(-r.size.y * 0.3, r.size.y * 1.25)]), Color("c9a878"), 2.0, true)
	draw_colored_polygon(Transform2D(0.0, Vector2(1.5, 2.5)) * edge, Color(0.06, 0.03, 0.015, 0.75))
	draw_colored_polygon(edge, Color("6d4424"))
	for k in [0.3, 0.55, 0.8]:
		var y: float = lerpf(a.y, z.y, k)
		draw_line(Vector2(a.x + 4.0, y), Vector2(z.x - 4.0, y + 1.5), Color(0.27, 0.15, 0.07, 0.55), 1.0, true)
	draw_line(edge[0], edge[1], Color("a8743f"), 2.0, true)
	edge.append(edge[0])
	draw_polyline(edge, Color("2c180b"), 1.5, true)
	draw_circle(hole, 2.6, Color("1c0f07"))


## What a chest costs: a coin and a number, bright when it can be paid.
func _price(p: Vector2, cost: int, can: bool, size_: int) -> void:
	var wide := font.get_string_size("Free" if cost == 0 else str(cost), HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x + (0.0 if cost == 0 else size_ * 1.25)
	_tag(Rect2(p.x - wide / 2 - size_ * 0.75, p.y - size_ * 1.12, wide + size_ * 1.2, size_ * 1.5))
	if cost == 0:
		_label(p, "Free", UI.GOOD, size_)
		return
	var s := str(cost)
	var wd := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var d := size_ * 1.25
	var tint := Color.WHITE if can else Color(0.62, 0.58, 0.54)
	draw_texture_rect(UI.icon("credits"), Rect2(p.x - (wd + d) / 2, p.y - size_ * 0.98, d, d), false, tint)
	_label(p + Vector2(d / 2 + 2, 0), s, UI.GOLD if can else Color(0.76, 0.7, 0.62), size_)
