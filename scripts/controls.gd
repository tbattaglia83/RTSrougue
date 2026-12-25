class_name Controls
extends Node3D
## Camera, selection and orders.

signal selection_changed
signal mining_ordered(kind: String)     # the player sent a Villager to gold or wood

var w: World
var cam: Camera3D
var focus := World.START
var zoom := 34.0
var sel: Array = []
var groups := {}
var drag_from := Vector2.INF
var dragging := false
var pan_from := Vector2.INF
var mode := ""               # "", "attack", "place", "horn"
var place_type := ""
var ghost: Node3D
var ghost_ok := false
var wall_from := Vector2.INF     # where the line of wall that is being drawn begins
var _line: Array = []            # its pieces after the first
var sel_chest: Variant = null     # the Chest or Find that was clicked
var horn_slot := 0
var hover: Variant = null
var shake := 0.0
var _last_click := 0
var _last_at := Vector2.INF
var _double := false
var _last_type := ""
var _idle_i := 0
var _group_tap := {}
static var focus_for_tests := false     # act as if the window had the focus
var _pointer := Vector2.INF     # where the mouse last was in the window
var _push := Vector2.ZERO       # how fast the edge moves the camera now, -1..1 each way


func setup(world: World) -> void:
	w = world
	if Run.is_boss_stage():
		# further back and towards the hive's side, so the boss fits under the interface
		zoom = 42.0
		focus += Vector2(4, -4)
	for k in Run.groups:           # the control groups flew along; everyone in them has a new number
		groups[k] = Run.groups[k].map(func(id): return w.find(w.came.get(id, 0))).filter(func(e): return Entity.ok(e))
	Run.groups = {}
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
		var beat := Time.get_ticks_msec() * 0.001
		cam.position += Vector3(sin(beat * 71.0) + 0.5 * sin(beat * 113.0), sin(beat * 89.0 + 1.0) + 0.5 * sin(beat * 131.0), 0) * shake * 0.24
	cam.rotation = Vector3(-pitch, 0, 0)
	cam.v_offset = -zoom * 0.022       # what is looked at sits in the middle of the space above the bar
	Sfx.listener = focus
	Sfx.zoom = zoom


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.05)     # the camera keeps its own time
	shake = maxf(0.0, shake - delta * (0.5 + shake * 2.4))
	if is_instance_valid(w) and w.fx:
		shake = maxf(shake, w.fx.shaking)
		w.fx.shaking = 0.0
	if w.phase == World.Phase.LIFTOFF and Run.groups.is_empty():
		for k in groups:
			Run.groups[k] = ids(groups[k].filter(func(e): return Entity.ok(e)))
	var v := Vector2.ZERO
	var here := get_window().has_focus() or focus_for_tests
	_hold_mouse(here and Settings.value("edge"))
	if here:
		if Input.is_key_pressed(KEY_LEFT): v.x -= 1
		if Input.is_key_pressed(KEY_RIGHT): v.x += 1
		if Input.is_key_pressed(KEY_UP): v.y -= 1
		if Input.is_key_pressed(KEY_DOWN): v.y += 1
	var edge := _edge_push() if here and Settings.value("edge") and pan_from == Vector2.INF else Vector2.ZERO
	_push = _push.move_toward(edge, delta * 7.0) if edge != Vector2.ZERO else Vector2.ZERO
	# a selection box stays on the ground where it was begun while the camera moves
	var corner := ground_at(drag_from) if dragging else Vector2.ZERO
	focus += (v.normalized() + _push).limit_length(1.0) * delta * zoom * 1.1
	_apply_camera()
	if dragging:
		drag_from = cam.unproject_position(Vector3(corner.x, 0, corner.y))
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


## Which way the pointer at the edge of the screen pushes the camera: gently where the strip begins, at
## full speed on the last pixels.
func _edge_push() -> Vector2:
	var s := get_viewport().get_visible_rect().size
	if _pointer == Vector2.INF:
		return Vector2.ZERO
	var m := _pointer.clamp(Vector2.ZERO, s)
	var strip := maxf(14.0, s.y * 0.02)
	var full := strip * 0.6
	return Vector2(
		clampf((m.x - (s.x - strip)) / full, 0, 1) - clampf((strip - m.x) / full, 0, 1),
		clampf((m.y - (s.y - strip)) / full, 0, 1) - clampf((strip - m.y) / full, 0, 1)).limit_length(1.0)


## While playing the pointer can't leave the window: it would slip onto a second screen, or past the edge
## of the window, instead of moving the camera. Pausing or switching to another program lets it go.
func _hold_mouse(on: bool) -> void:
	var want := Input.MOUSE_MODE_CONFINED if on and Settings.owns_screen() else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _exit_tree() -> void:
	_hold_mouse(false)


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
		if not e.seen or e.inside:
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
	for f in w.finds:
		if f.known and cam.unproject_position(Vector3(f.pos.x, 0.9, f.pos.y)).distance_to(screen) < maxf(22.0, 2.2 * px):
			return f
	for n in w.nodes:
		var up := 1.2 if n.kind == "gold" else 0.9
		var dd := cam.unproject_position(Vector3(n.pos.x, up, n.pos.y)).distance_to(screen)
		if dd < minf(bd, maxf(16.0, (n.radius + 0.5) * px)) and w.explored(n.pos):
			bd = dd
			best = n
	return best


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
		_pointer = ev.position
	if drag_from == Vector2.INF and pan_from == Vector2.INF:
		return
	if ev is InputEventMouseMotion or (ev is InputEventMouseButton and not ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]):
		_unhandled_input(ev)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_hold_mouse(false)
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer = Vector2.INF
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
				if ev.alt_pressed and mode == "" and Run.players.size() > 1:
					ping(0)
				elif mode == "place" and place_type == "wall":
					wall_from = ground_at(ev.position)
				elif mode == "place":
					_place(ev.position, ev.shift_pressed)
				elif mode == "horn":
					horn_order(ground_at(ev.position))
				elif mode == "attack":
					var t: Variant = pick(ev.position)
					attack_order(ground_at(ev.position), t, ev.shift_pressed)
					if not ev.shift_pressed:
						cancel_mode()
				else:
					drag_from = ev.position
					_double = ev.double_click
			elif wall_from != Vector2.INF:
				_place_walls(ground_at(ev.position), ev.shift_pressed)
			elif drag_from != Vector2.INF:
				if dragging:
					_box_select(Rect2(drag_from, Vector2.ZERO).expand(ev.position), ev.shift_pressed)
				else:
					_click_select(ev.position, ev.shift_pressed, ev.ctrl_pressed or ev.meta_pressed, _double)
				drag_from = Vector2.INF
				dragging = false


func _click_select(at: Vector2, add: bool, all_type: bool, from_os := false) -> void:
	var t: Variant = pick(at)
	if t is Chest or t is Find:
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
			go_home()
		KEY_H:
			pick_hero()
		KEY_B, KEY_N:
			ping(int(k == KEY_N))
		KEY_F1, KEY_TAB:
			next_idle()
		KEY_F2:
			select(army())


## To an attack on the base, else to the Keep.
func go_home() -> void:
	if w.time - w.under_attack_t < 8.0:
		focus = w.under_attack_pos
	elif w.main_core():
		focus = w.main_core().pos


## Selects the hero, or goes there if it is selected already.
func pick_hero() -> bool:
	var h := w.hero()
	if h == null:
		return false
	if sel.size() == 1 and Entity.ok(sel[0]) and sel[0] == h:
		focus = h.pos
	else:
		select([h])
		Sfx.answer([h])
	return true


## Points at the place under the mouse, on the ground or on the small map, for friends in the same game.
func ping(i: int) -> void:
	if Run.players.size() < 2:
		return
	var over := get_viewport().gui_get_hovered_control()
	var at: Vector2 = over.place_under_mouse() if over is Minimap else ground_at(get_viewport().get_mouse_position())
	order({k = "ping", x = at.x, y = at.y, i = i})


func army() -> Array:
	return w.ents.filter(func(e): return e.team == DB.PLAYER and not e.is_building and not e.is_worker())


func idle_workers() -> Array:
	return w.mine("villager").filter(func(e): return e.orders.is_empty())


func next_idle() -> void:
	var l := idle_workers()
	if l.is_empty():
		return
	_idle_i = (_idle_i + 1) % l.size()
	select([l[_idle_i]])
	focus = l[_idle_i].pos


# -------------------------------------------------------------------- orders
## Everything below only asks: World.command decides. The rings and sounds are for this player.
func ids(list: Array) -> Array:
	return list.map(func(e): return e.id)


## Sends an order. Returns false when it is refused right here; a guest hears from the host later.
func order(cmd: Dictionary) -> bool:
	return w.command(Run.me, cmd)


func smart_order(at: Vector2, t: Variant, queue := false) -> void:
	if not can_command():
		return
	var us := units()
	if us.is_empty():
		var bs := buildings().filter(func(b): return b.d.has("trains") and not b.d.has("research"))
		if not bs.is_empty() and order({k = "rally", u = ids(bs), x = at.x, y = at.y, t = t.id if t is ResourceNode else 0}):
			w.fx.ring_burst(at, 1.0, Color("7dffa0"))
		return
	if t is Chest and Run.gold < t.cost:
		w.message.emit("This chest costs %d gold and you have %d. They will wait there for the rest." % [t.cost, Run.gold], Color("ff6a5a"))
	Sfx.play("order")
	Sfx.answer(us, 1.4)
	_order_ring(us, at, t)
	order({k = "smart", u = ids(us), x = at.x, y = at.y, t = t.id if t != null else 0, q = int(queue)})
	if t is ResourceNode and us.any(func(u): return u.is_worker()):
		mining_ordered.emit(t.kind)


## Shows where the group is going and why.
func _order_ring(us: Array, at: Vector2, t: Variant) -> void:
	var rest := us
	if t is Chest or t is Find:
		w.fx.ring_burst(t.pos, 2.0 if t is Chest else 3.0, Color("ffc04d"))
		return
	if t is ResourceNode:
		w.fx.ring_burst(t.pos, 1.6, Color("6ff2ff"))
		rest = us.filter(func(u): return not u.is_worker())
	elif t is Entity and t.team == DB.ENEMY:
		w.fx.ring_burst(t.pos, t.radius + 0.6, Color("ff5a5a"))
		return
	elif t is Building and (t.progress < 1.0 or t.hp < t.max_hp):
		w.fx.ring_burst(t.pos, t.radius + 0.6, Color("7dffa0"))
		rest = us.filter(func(u): return not u.is_worker())
	elif t is Building and t.type == "keep":
		rest = us.filter(func(u): return not (u.is_worker() and u.cargo > 0))
	if not rest.is_empty():
		w.fx.ring_burst(at, 1.0, Color("7dffa0"))


func attack_order(at: Vector2, t: Variant, queue := false) -> void:
	if not can_command():
		return
	Sfx.play("order")
	if t is Entity and t.team == DB.ENEMY:
		smart_order(at, t, queue)
		return
	var us := units()
	if not us.is_empty():
		Sfx.answer(us, 1.4)
		order({k = "attack", u = ids(us), x = at.x, y = at.y, t = 0, q = int(queue)})
	w.fx.ring_burst(at, 1.0, Color("ff5a5a"))


func stop() -> void:
	order({k = "stop", u = ids(units())})


func hold() -> void:
	order({k = "hold", u = ids(units())})


func use_ability(id: String) -> void:
	if not order({k = "ability", u = ids(units()), a = id}):
		Sfx.play("deny")


# ----------------------------------------------------------------- placement
func start_place(type: String) -> void:
	cancel_mode()
	if not can_command():
		return
	var b := DB.info(type)
	var missing := w.cannot_afford(type)
	if missing != "":
		w.message.emit(missing, Color("ff6a5a"))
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


## Takes aim with a power of the horn.
func start_horn(slot: int) -> void:
	cancel_mode()
	if not can_command() or slot >= Run.horns.size():
		return
	var p: String = Run.horns[slot]
	if w.horn_left(p) > 0:
		w.message.emit("The horn needs another %d s of breath" % ceili(w.horn_left(p)), Color("ff6a5a"))
		Sfx.play("deny")
		return
	mode = "horn"
	horn_slot = slot
	ghost = Node3D.new()
	add_child(ghost)
	ghost.add_child(w.fx.make_ring(Choices.HORNS[p].r * 2.0, Color("ffc04d"), 0.05, 0.18))


func horn_order(at: Vector2) -> void:
	if order({k = "horn", i = horn_slot, x = at.x, y = at.y}):
		cancel_mode()
	else:
		if w.why != "":
			w.message.emit(w.why, Color("ff6a5a"))
		Sfx.play("deny")


func _update_ghost() -> void:
	if ghost == null:
		return
	if mode == "horn":
		var p := ground_at(get_viewport().get_mouse_position())
		ghost.position = Vector3(p.x, 0.1, p.y)
		ghost.get_child(0).set_instance_shader_parameter(&"color", Color("ffc04d") if w.explored(p) else Color("ff5a5a"))
		return
	if place_type == "wall" and wall_from != Vector2.INF:
		_show_line(World.wall_line(wall_from, ground_at(get_viewport().get_mouse_position())))
		return
	var at := w.snap(place_type, ground_at(get_viewport().get_mouse_position()))
	ghost.position = Vector3(at.x, 0.02, at.y)
	ghost_ok = w.can_place(place_type, at)
	var col := Color("7dffa0") if ghost_ok else Color("ff5a5a")
	Models.set_param(Models.meshes(ghost).filter(func(m): return m.mesh is ArrayMesh), &"tint", col)
	ghost.get_node("GhostRing").set_instance_shader_parameter(&"color", col)


## The line of wall under the mouse: green pieces will be built, red ones have no room or no money.
func _show_line(spots: Array) -> void:
	while _line.size() < spots.size() - 1:
		var m := Models.make("wall")
		ghost.add_child(m)
		_line.append(m)
	var pay := mini(Run.gold / DB.BUILDINGS.wall.gold, Run.wood / DB.BUILDINGS.wall.wood)
	ghost.position = Vector3(spots[0].x, 0.02, spots[0].y)
	for i in _line.size() + 1:
		var m: Node3D = ghost if i == 0 else _line[i - 1]
		m.visible = i < spots.size()
		if not m.visible:
			continue
		if i > 0:
			m.position = m.get_parent().basis.inverse() * Vector3(spots[i].x - spots[0].x, 0, spots[i].y - spots[0].y)
			m.basis = Basis.IDENTITY
		var ok := w.can_place("wall", spots[i]) and pay > 0
		pay -= int(ok)
		var parts := Models.meshes(m).filter(func(x): return x.mesh is ArrayMesh and (i > 0 or not _line.any(func(l): return l.is_ancestor_of(x) or l == x)))
		Models.set_param(parts, &"tint", Color("7dffa0") if ok else Color("ff5a5a"))
	ghost.get_node("GhostRing").visible = false


func _place_walls(to: Vector2, again: bool) -> void:
	var from := wall_from
	wall_from = Vector2.INF
	var ws := workers()
	if ws.is_empty() or not can_command():
		cancel_mode()
		return
	if not order({k = "walls", u = ids(ws), x = from.x, y = from.y, x2 = to.x, y2 = to.y, q = int(again)}):
		w.message.emit(w.why if w.why != "" else "Can't build there", Color("ff6a5a"))
		Sfx.play("deny")
	var type := place_type
	cancel_mode()
	if again and w.cannot_afford(type) == "":
		start_place(type)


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
	if not order({k = "build", u = ids(ws), b = place_type, x = at.x, y = at.y, q = int(again)}) and w.why != "":
		w.message.emit(w.why, Color("ff6a5a"))
		Sfx.play("deny")
	if not again or not Run.can_afford(DB.info(place_type)):
		cancel_mode()


func cancel_mode() -> void:
	mode = ""
	wall_from = Vector2.INF
	_line = []
	if ghost:
		ghost.queue_free()
		ghost = null


func start_attack() -> void:
	if not units().is_empty():
		cancel_mode()
		mode = "attack"
