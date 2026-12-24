class_name Building
extends Entity

var size := 2
var cell := Vector2i.ZERO    # top-left grid cell
var progress := 1.0          # 0..1 while under construction
var queue: Array = []        # unit types being trained
var train_t := 0.0
var rally := Vector2.INF
var rally_node: Variant = null
var cd := 0.0
var think := 0.0
var target: Variant = null
var aim_id := 0              # guests: number of the target
var lift := 0.0              # height above ground while flying
var parts := {}


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	super(world, team_, type_, at)
	is_building = true
	size = d.size
	radius = size * 0.5
	height = d.height
	think = randf() * 0.3
	for c in mesh_list:
		parts[String(c.name)] = c


func ready_to_use() -> bool:
	return progress >= 1.0 and not dead


func work(dt: float) -> void:
	var before := progress
	progress = minf(1.0, progress + dt / d.time)
	hp = minf(max_hp, hp + max_hp * 0.9 * (progress - before))
	if progress >= 1.0:
		w.building_finished(self)


func train(unit: String) -> String:
	## Queues a unit. Returns an error message, or "" when it worked.
	var u: Dictionary = DB.UNITS[unit]
	if not ready_to_use():
		return "Still under construction"
	if queue.size() >= 5:
		return "Queue is full"
	if not Run.can_afford(u):
		return "Not enough ore" if Run.ore < u.ore else "Not enough flux"
	# the first few Rigs ignore supply, so a ruined base can always recover
	var rescue: bool = u.get("worker", false) and w.mine("worker").size() + queue.size() < 4
	if w.supply_used() + u.supply > w.supply_cap() and not rescue:
		return "Not enough supply: build a Habitat"
	Run.pay(u)
	queue.append(unit)
	return ""


## Every id this kind of building can put in its queue: whatever the lists in its DB entry name.
static func offers(type_: String) -> Array:
	var out := []
	for v in DB.BUILDINGS[type_].values():
		if v is Array:
			out.append_array(v)
	return out


func cancel_last() -> void:
	if not queue.is_empty():
		Run.pay(DB.UNITS[queue.pop_back()], -1.0)
		if queue.is_empty():
			train_t = 0.0


func train_time() -> float:
	return DB.UNITS[queue[0]].time * pow(0.88, Run.n("turbine")) if not queue.is_empty() else 1.0


func tick(dt: float) -> void:
	prev = pos
	if progress < 1.0:
		return
	base_tick(dt)
	if not queue.is_empty():
		train_t += dt
		if train_t >= train_time():
			train_t = 0.0
			_finish_unit(queue.pop_front())
	if st.dmg > 0:
		cd -= dt
		think -= dt
		if target != null and (not Entity.ok(target) or dist_to(target) > st.range):
			target = null
		if think <= 0:
			think = 0.25
			if target == null:
				target = w.find_target(self, st.range)
		if target != null and cd <= 0:
			cd = maxf(cd, -dt) + st.rate
			w.attack(self, target)


func _finish_unit(unit: String) -> void:
	var exit := pos + Vector2(0.6, radius + 0.9)
	var u := w.spawn_unit(team, unit, exit if DB.UNITS[unit].get("air", false) else w.nearest_free(exit))
	if u.is_worker() and is_instance_valid(rally_node) and rally_node.amount > 0:
		u.give({k = "gather", n = rally_node, kind = rally_node.kind, at = rally_node.pos})
	elif u.is_worker() and typeof(rally_node) == TYPE_OBJECT and w.nearest_node(rally, "ore", 16.0):
		# the rally node has run dry
		var next := w.nearest_node(rally, "ore", 19.0)
		u.give({k = "gather", n = next, kind = "ore", at = next.pos})
	elif rally != Vector2.INF:
		u.give({k = "move", p = rally + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))})
	elif u.is_worker():
		var nn := w.nearest_node(pos, "ore", 18.0)
		if nn:
			u.give({k = "gather", n = nn, kind = "ore", at = nn.pos})
	Sfx.at("ready", pos)


var _puff_t := 0.0
var _flying := false
var _beat := randf()


func update_visual(delta: float) -> void:
	super(delta)
	visible = seen
	if not seen:
		return
	position = Vector3(pos.x, lift, pos.y)
	model.position.y = -(1.0 - progress) * height * 0.95
	_puff_t -= delta
	if lift > 0.15 and _puff_t <= 0:
		_puff_t = 0.05
		var corner := Vector3(1 if randf() < 0.5 else -1, 0, 1 if randf() < 0.7 else -1) * radius * 0.8
		w.fx.thrust(position + corner, 0.6 + size * 0.2)
		w.fx.thrust(position + corner * Vector3(-1, 1, 1), 0.6 + size * 0.2)
	if _flying and lift <= 0.15:
		w.fx.dust(pos, radius * 1.5, Color("c9ac90"), 6 + size * 2)
	_flying = lift > 0.15
	Models.animate_building(self, delta)
	if parts.has("Spin") and progress >= 1.0:
		parts.Spin.rotation.y += delta * (2.5 if not queue.is_empty() else 0.6)
	if parts.has("Pulse"):
		var s := 1.0 + sin(w.time * 2.6 + pos.x) * 0.05
		if type == "heart":     # two beats and a rest, faster when it is hurt
			_beat = fmod(_beat + delta * lerpf(1.9, 0.85, hp / max_hp), 1.0)
			s = 0.98 + 0.1 * exp(-_beat * 9.0) + (0.07 * exp(-(_beat - 0.26) * 9.0) if _beat > 0.26 else 0.0)
		parts.Pulse.scale = Vector3(s, 2.0 - s, s)
	if parts.has("Turret"):
		var a: float = parts.Turret.rotation.y
		if Entity.ok(target):
			var v: Vector2 = target.pos - pos
			parts.Turret.rotation.y = lerp_angle(a, atan2(-v.x, -v.y), minf(1.0, delta * 10.0))
		else:
			parts.Turret.rotation.y += delta * 0.3
