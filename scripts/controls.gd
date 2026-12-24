class_name Controls
extends Node3D
## Camera, selection and orders.

signal selection_changed
signal mining_ordered          # the player sent a Rig to ore

var w: World
var cam: Camera3D
var focus := World.START
var zoom := 34.0
var sel: Array = []
var groups := {}
var drag_from := Vector2.INF
var dragging := false
var pan_from := Vector2.INF
var mode := ""               # "", "attack", "place"
var place_type := ""
var ghost: Node3D
var ghost_ok := false
var sel_chest: Chest = null
var hover: Variant = null
var shake := 0.0
var _last_click := 0
var _last_at := Vector2.INF
var _double := false
var _last_type := ""
var _idle_i := 0
var _group_tap := {}
static var _mouse_in := true    # a browser keeps reporting the last position after the pointer has left the page


func setup(world: World) -> void:
	w = world
	if Run.is_boss_stage():
		# further back and towards the hive's side, so the boss fits under the interface
		zoom = 42.0
		focus += Vector2(4, -4)
	cam = Camera3D.new()
	cam.fov = 40
	cam.near = 1.0
	cam.far = 260.0
	add_child(cam)
	_apply_camera()


func _apply_camera() -> void:
	focus = focus.clamp(Vector2(10, 12), Vector2(World.SIZE - 10, World.SIZE - 4))
	var pitch := deg_to_rad(56.0)
	var off := Vector3(0, sin(pitch), cos(pitch)) * zoom
	cam.position = Vector3(focus.x, 0, focus.y) + off
	if shake > 0:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.35
	cam.rotation = Vector3(-pitch, 0, 0)
	Sfx.listener = focus


func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 1.6)
	var v := Vector2.ZERO
	if get_window().has_focus():
		if Input.is_key_pressed(KEY_LEFT): v.x -= 1
		if Input.is_key_pressed(KEY_RIGHT): v.x += 1
		if Input.is_key_pressed(KEY_UP): v.y -= 1
		if Input.is_key_pressed(KEY_DOWN): v.y += 1
		var m := get_viewport().get_mouse_position()
		var s := get_viewport().get_visible_rect().size
		if _mouse_in and not dragging and Rect2(Vector2.ZERO, s).has_point(m):
			if m.x < 6: v.x -= 1
			if m.x > s.x - 6: v.x += 1
			if m.y < 6: v.y -= 1
			if m.y > s.y - 6: v.y += 1
	focus += v.normalized() * delta * zoom * 1.1
	_apply_camera()
	var n := sel.size()
	sel = sel.filter(func(e): return Entity.ok(e))
	if sel.size() != n:
		selection_changed.emit()
	if sel_chest != null and (not is_instance_valid(sel_chest) or sel_chest.opened):
		sel_chest = null
		selection_changed.emit()
	if hover != null and not is_instance_valid(hover):
		hover = null
	_update_ghost()


# ------------------------------------------------------------------- picking
func ground_at(screen: Vector2) -> Vector2:
	var o := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if dir.y >= -0.01:
		return focus
	var p := o + dir * (-o.y / dir.y)
	return Vector2(p.x, p.z)


func pick(screen: Vector2) -> Variant:
	## Entity, Chest or ResourceNode under the cursor, or null.
	var best: Variant = null
	var bd := INF
	var px := _px_per_unit()
	for e in w.ents:
		if not e.seen:
			continue
		var c: Vector3 = e.center() if not e.is_building else Vector3(e.pos.x, e.height * 0.35, e.pos.y)
		var dd := cam.unproject_position(c).distance_to(screen)
		var reach: float = maxf(15.0, e.radius * px * (1.25 if not e.is_building else 1.05))
		if dd < reach and dd - (10.0 if not e.is_building else 0.0) < bd:
			bd = dd
			best = e
	if best != null:
		return best
	for c in w.chests:
		if c.known and cam.unproject_position(Vector3(c.pos.x, 0.6, c.pos.y)).distance_to(screen) < maxf(18.0, 1.3 * px):
			return c
	for n in w.nodes:
		if w.explored(n.pos) and cam.unproject_position(Vector3(n.pos.x, 0.6, n.pos.y)).distance_to(screen) < maxf(16.0, 1.15 * px):
			return n
	return null


func _px_per_unit() -> float:
	var a := cam.unproject_position(Vector3(focus.x, 0, focus.y))
	return a.distance_to(cam.unproject_position(Vector3(focus.x + 1, 0, focus.y)))


func select(list: Array, add := false) -> void:
	if not add:
		for e in sel:
			if Entity.ok(e):
				e.set_selected(false)
		sel = []
	sel_chest = null
	# units and buildings don't mix: the new pick wins
	var first: Variant = list.filter(func(e): return Entity.ok(e)).pop_front()
	if first != null and not sel.is_empty() and Entity.ok(sel[0]) and sel[0].is_building != first.is_building:
		select([])
	for e in list:
		if Entity.ok(e) and not sel.has(e):
			sel.append(e)
			e.set_selected(true)
	cancel_mode()
	selection_changed.emit()


func units() -> Array:
	return sel.filter(func(e): return Entity.ok(e) and e.team == DB.PLAYER and not e.is_building)


func buildings() -> Array:
	return sel.filter(func(e): return Entity.ok(e) and e.team == DB.PLAYER and e.is_building)


func workers() -> Array:
	return units().filter(func(e): return e.is_worker())


## Orders only make sense while the base is on the ground.
func can_command() -> bool:
	return w.phase == World.Phase.PLAY or w.phase == World.Phase.CLEARED


# --------------------------------------------------------------------- input
## A drag that has started belongs to the map, even when the pointer is over a panel.
func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		_mouse_in = true
	if drag_from == Vector2.INF and pan_from == Vector2.INF:
		return
	if ev is InputEventMouseMotion or (ev is InputEventMouseButton and not ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]):
		_unhandled_input(ev)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_in = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_mouse_in = true
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		drag_from = Vector2.INF
		pan_from = Vector2.INF
		dragging = false


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		_mouse_button(ev)
	elif ev is InputEventMouseMotion:
		if pan_from != Vector2.INF:
			focus -= (ground_at(ev.position) - ground_at(pan_from))
			pan_from = ev.position
		elif drag_from != Vector2.INF and ev.position.distance_to(drag_from) > 8:
			dragging = true
		hover = pick(ev.position) if not dragging else null
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		_key(ev)


func _mouse_button(ev: InputEventMouseButton) -> void:
	match ev.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if ev.pressed:
				zoom = maxf(18.0, zoom * 0.92)
		MOUSE_BUTTON_WHEEL_DOWN:
			if ev.pressed:
				zoom = minf(58.0, zoom * 1.08)
		MOUSE_BUTTON_MIDDLE:
			pan_from = ev.position if ev.pressed else Vector2.INF
		MOUSE_BUTTON_RIGHT:
			if ev.pressed:
				if mode != "":
					cancel_mode()
				else:
					smart_order(ground_at(ev.position), pick(ev.position), ev.shift_pressed)
		MOUSE_BUTTON_LEFT:
			if ev.pressed:
				if mode == "place":
					_place(ev.position, ev.shift_pressed)
				elif mode == "attack":
					var t: Variant = pick(ev.position)
					attack_order(ground_at(ev.position), t, ev.shift_pressed)
					if not ev.shift_pressed:
						cancel_mode()
				else:
					drag_from = ev.position
					_double = ev.double_click
			elif drag_from != Vector2.INF:
				if dragging:
					_box_select(Rect2(drag_from, Vector2.ZERO).expand(ev.position), ev.shift_pressed)
				else:
					_click_select(ev.position, ev.shift_pressed, ev.ctrl_pressed or ev.meta_pressed, _double)
				drag_from = Vector2.INF
				dragging = false


func _click_select(at: Vector2, add: bool, all_type: bool, from_os := false) -> void:
	var t: Variant = pick(at)
	if t is Chest:
		select([])
		sel_chest = t
		selection_changed.emit()
		return
	if t == null or t is ResourceNode:
		if not add:
			select([])
		return
	var now := Time.get_ticks_msec()
	# in the same place, or picking two units one after the other would count as a double-click
	var double: bool = (from_os or now - _last_click < 350 and at.distance_to(_last_at) < 8.0) and _last_type == t.type
	_last_click = now
	_last_at = at
	_last_type = t.type
	if t.team == DB.PLAYER and (double or all_type):
		var view := get_viewport().get_visible_rect()
		select(w.mine(t.type).filter(func(e): return view.has_point(cam.unproject_position(e.center()))), add)
	elif add and sel.has(t):
		select(sel.filter(func(e): return e != t))
	else:
		select([t], add and not sel.is_empty() and sel[0].team == DB.PLAYER and t.team == DB.PLAYER)
	Sfx.play("click")


func _box_select(r: Rect2, add: bool) -> void:
	var u := []
	var b := []
	for e in w.ents:
		if e.team == DB.PLAYER and r.has_point(cam.unproject_position(e.center())):
			(b if e.is_building else u).append(e)
	if u.any(func(e): return not e.is_worker()):
		u = u.filter(func(e): return not e.is_worker())
	select(u if not u.is_empty() else b, add)


func _key(ev: InputEventKey) -> void:
	var k := ev.keycode
	if ev.alt_pressed and ev.physical_keycode >= KEY_0 and ev.physical_keycode <= KEY_9:
		k = ev.physical_keycode   # on a Mac, Option+1 types another character
	if k >= KEY_0 and k <= KEY_9:
		if ev.ctrl_pressed or ev.meta_pressed or ev.alt_pressed:
			groups[k] = sel.duplicate()
		elif ev.shift_pressed:
			groups[k] = (groups.get(k, []) + sel).filter(func(e): return Entity.ok(e))
		elif groups.has(k):
			groups[k] = groups[k].filter(func(e): return Entity.ok(e))
			select(groups[k])
			var now := Time.get_ticks_msec()
			if now - _group_tap.get(k, -999) < 350 and not sel.is_empty():
				focus = sel[0].pos
			_group_tap[k] = now
		return
	match k:
		KEY_SPACE:
			if w.time - w.under_attack_t < 8.0:
				focus = w.under_attack_pos
			elif w.main_core():
				focus = w.main_core().pos
		KEY_F1, KEY_TAB:
			next_idle()
		KEY_F2:
			select(army())


func army() -> Array:
	return w.ents.filter(func(e): return e.team == DB.PLAYER and not e.is_building and not e.is_worker())


func idle_workers() -> Array:
	return w.mine("worker").filter(func(e): return e.orders.is_empty())


func next_idle() -> void:
	var l := idle_workers()
	if l.is_empty():
		return
	_idle_i = (_idle_i + 1) % l.size()
	select([l[_idle_i]])
	focus = l[_idle_i].pos


# -------------------------------------------------------------------- orders
func smart_order(at: Vector2, t: Variant, queue := false) -> void:
	if not can_command():
		return
	var us := units()
	var bs := buildings()
	if us.is_empty():
		for b in bs:
			if b.d.has("trains") and not b.d.has("research"):
				b.rally = at
				b.rally_node = t if t is ResourceNode else null
				w.fx.ring_burst(at, 1.0, Color("7dffa0"))
		return
	Sfx.play("order")
	if t is Chest:
		# one unit is enough to buy it; the closest goes
		us.sort_custom(func(a, b): return a.pos.distance_to(t.pos) < b.pos.distance_to(t.pos))
		us[0].give({k = "buy", c = t}, queue)
		if us[0].is_worker() and is_instance_valid(us[0].gather_node):
			var n: ResourceNode = us[0].gather_node
			us[0].give({k = "gather", n = n, kind = n.kind, at = n.pos}, true)
		w.fx.ring_burst(t.pos, 2.0, Color("ffc04d"))
		return
	if t is ResourceNode:
		for u in us:
			if u.is_worker():
				u.give({k = "gather", n = t, kind = t.kind, at = t.pos}, queue)
				if t.kind == "ore":
					mining_ordered.emit()
		us = us.filter(func(u): return not u.is_worker())
		w.fx.ring_burst(t.pos, 1.6, Color("6ff2ff"))
		if us.is_empty():
			return
	if t is Entity and t.team == DB.ENEMY:
		for u in us:
			if u.can_hit(t):
				u.give({k = "attack", t = t}, queue)
			else:
				u.give({k = "amove", p = t.pos}, queue)
		w.fx.ring_burst(t.pos, t.radius + 0.6, Color("ff5a5a"))
		return
	if t is Building:
		if t.progress < 1.0 or t.hp < t.max_hp:
			for u in us:
				if u.is_worker():
					u.give({k = "build", b = t}, queue)
			us = us.filter(func(u): return not u.is_worker())
			w.fx.ring_burst(t.pos, t.radius + 0.6, Color("7dffa0"))
		elif t.type == "core":
			for u in us:
				if u.is_worker() and u.cargo > 0:
					u.give({k = "gather", n = u.gather_node, kind = u.cargo_kind, at = u.pos}, queue)
			us = us.filter(func(u): return not (u.is_worker() and u.cargo > 0))
	spread(us, at, "move", queue)
	if not us.is_empty():
		w.fx.ring_burst(at, 1.0, Color("7dffa0"))


func attack_order(at: Vector2, t: Variant, queue := false) -> void:
	if not can_command():
		return
	Sfx.play("order")
	if t is Entity and t.team == DB.ENEMY:
		smart_order(at, t, queue)
		return
	spread(units(), at, "amove", queue)
	w.fx.ring_burst(at, 1.0, Color("ff5a5a"))


## Sends a group to a spot in a loose block, so they don't fight over one point.
func spread(us: Array, at: Vector2, kind: String, queue := false) -> void:
	if us.is_empty():
		return
	var mid := Vector2.ZERO
	for u in us:
		mid += u.pos
	mid /= us.size()
	var dir := (at - mid).normalized() if at.distance_to(mid) > 1.0 else Vector2.UP
	var right := dir.orthogonal()
	# tanks and guns in front, menders behind
	us.sort_custom(func(a, b): return a.d.range * (0.0 if a.d.has("heal") else 1.0) > b.d.range * (0.0 if b.d.has("heal") else 1.0))
	var cols := ceili(sqrt(us.size() * 1.6))
	var gap := 1.15
	for u in us:
		gap = maxf(gap, u.radius * 2.0 + 0.1 if us.size() < 8 else u.radius * 1.5)
	for i in us.size():
		var row := i / cols
		var col := i % cols
		var in_row := mini(cols, us.size() - row * cols)
		var p: Vector2 = at + right * (col - (in_row - 1) * 0.5) * gap - dir * row * gap
		if not us[i].air:
			p = w.nearest_free(p)
		us[i].give({k = kind, p = p}, queue)


func stop() -> void:
	for u in units():
		u.orders = []
		u._begin()


func hold() -> void:
	for u in units():
		u.give({k = "hold"})


func use_ability(id: String) -> void:
	var any := false
	for u in units():
		if u.ability == id and u.use_ability():
			any = true
	if not any:
		Sfx.play("deny")


# ----------------------------------------------------------------- placement
func start_place(type: String) -> void:
	cancel_mode()
	if not can_command():
		return
	var b := DB.info(type)
	if b.has("needs") and not w.has_ready(b.needs):
		w.message.emit("Build a %s first" % DB.info(b.needs).name, Color("ff6a5a"))
		Sfx.play("deny")
		return
	if not Run.can_afford(b):
		w.message.emit("Not enough %s" % ("ore" if Run.ore < b.ore else "flux"), Color("ff6a5a"))
		Sfx.play("deny")
		return
	mode = "place"
	place_type = type
	ghost = Models.make(type)
	add_child(ghost)
	var r := w.fx.make_ring(b.size * 1.42, Color.WHITE, 0.08, 0.2)
	r.name = "GhostRing"
	r.position.y = 0.08
	ghost.add_child(r)
	for k in ["range", "min_range", "scan"]:
		if b.has(k):
			var rr := w.fx.make_ring((b[k] + (b.size * 0.5 if k != "scan" else 0.0)) * 2.0, Color("ff6a5a") if k == "min_range" else Color("ffc04d"), 0.01)
			rr.position.y = 0.07
			ghost.add_child(rr)


func _update_ghost() -> void:
	if ghost == null:
		return
	var at := w.snap(place_type, ground_at(get_viewport().get_mouse_position()))
	ghost.position = Vector3(at.x, 0.02, at.y)
	ghost_ok = w.can_place(place_type, at)
	var col := Color("7dffa0") if ghost_ok else Color("ff5a5a")
	Models.set_param(Models.meshes(ghost).filter(func(m): return m.mesh is ArrayMesh), &"tint", col)
	ghost.get_node("GhostRing").set_instance_shader_parameter(&"color", col)


func _place(screen: Vector2, again: bool) -> void:
	var at := w.snap(place_type, ground_at(screen))
	var ws := workers()
	if ws.is_empty() or not can_command():
		cancel_mode()
		return
	if not w.can_place(place_type, at):
		w.message.emit("Can't build there", Color("ff6a5a"))
		Sfx.play("deny")
		return
	# the nearest worker builds; the others keep working
	ws.sort_custom(func(a, b): return a.pos.distance_to(at) < b.pos.distance_to(at))
	w.order_building(place_type, at, [ws[0]], again)
	if not again or not Run.can_afford(DB.info(place_type)):
		cancel_mode()


func cancel_mode() -> void:
	mode = ""
	if ghost:
		ghost.queue_free()
		ghost = null


func start_attack() -> void:
	if not units().is_empty():
		cancel_mode()
		mode = "attack"
