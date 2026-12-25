class_name Building
extends Entity

var size := 2
var cell := Vector2i.ZERO    # top-left grid cell
var progress := 1.0          # 0..1 while under construction
var queue: Array = []        # unit types being trained, or research ids
var train_t := 0.0
var rally := Vector2.INF
var rally_node: Variant = null
var cd := 0.0
var think := 0.0
var target: Variant = null
var aim_id := 0              # guests: number of the target
var lift := 0.0              # height above ground while flying
var parts := {}
var pulse_t := 0.0           # until the next scan or repair
var look: BuildingLook       # moves a sculpted model; the old ones move their parts here


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	super(world, team_, type_, at)
	is_building = true
	size = d.size
	radius = size * 0.5
	height = d.height
	think = randf() * 0.3
	if model is Look.Soldier:
		look = BuildingLook.new(self)
	else:
		for c in mesh_list:
			parts[String(c.name)] = c
	if d.has("veil"):
		add_child(Signs.new(d.veil + radius))


func ready_to_use() -> bool:
	return progress >= 1.0 and not dead


func work(dt: float) -> void:
	var before := progress
	progress = minf(1.0, progress + dt / d.time)
	hp = minf(max_hp, hp + max_hp * 0.9 * (progress - before))
	if progress >= 1.0:
		w.building_finished(self)


func train(unit: String) -> String:
	## Queues a unit or a research level. Returns an error message, or "" when it worked.
	var u := DB.info(unit)
	if not unit in d.get("trains", []):
		return "%s can't do that" % d.name
	if not ready_to_use():
		return "Still under construction"
	if queue.size() >= 5:
		return "Queue is full"
	if DB.UNITS.has(unit) and u.has("needs") and not w.has_ready(u.needs):
		return "Build a %s first" % DB.info(u.needs).name
	if DB.RESEARCH.has(unit) and w.next_research(u.line) != unit:
		return "Already researched, or the level before it is missing"
	if not Run.can_afford(u):
		return "Not enough gold" if Run.gold < u.gold else "Not enough wood"
	# the first few Villagers ignore supply, so a ruined base can always recover
	var rescue: bool = u.get("worker", false) and w.mine("villager").size() + queue.size() < 4
	if w.supply_used() + u.supply > w.supply_cap() and not rescue:
		return "Not enough supply: build a Cottage"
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
	cancel_at(queue.size() - 1)


## Takes one out of the queue and pays it back in full.
func cancel_at(i: int) -> void:
	if i < 0 or i >= queue.size():
		return
	var id: String = queue.pop_at(i)
	Run.pay(DB.info(id), -1.0)
	if i == 0:
		train_t = 0.0
	if DB.RESEARCH.has(id):
		w.drop_research_after(id)


func train_time() -> float:
	if queue.is_empty():
		return 1.0
	return DB.info(queue[0]).time * (pow(0.82, Run.count(team, "turbine")) if DB.UNITS.has(queue[0]) else 1.0)


func tick(dt: float) -> void:
	prev = pos
	if progress < 1.0:
		return
	base_tick(dt)
	if dead:
		return
	if summon:
		life -= dt
		if life <= 0:
			w.fade(self)
			return
	if not queue.is_empty():
		train_t = minf(train_t + dt, train_time())
		if train_t >= train_time() and not w.research_waits(queue[0]):
			train_t = 0.0
			var got: String = queue.pop_front()
			if DB.RESEARCH.has(got):
				w.research_done(got, self)
			else:
				var pair := w.comes_as_pair(team, got)
				if pair:
					w.show_item("two_for_one", self, team)
				for i in 2 if pair else 1:
					_finish_unit(got)
	pulse_t -= dt
	if pulse_t <= 0:
		pulse_t = 0.5
		_pulse(0.5)
	if st.dmg > 0:
		cd -= dt
		think -= dt
		if target != null and (not Entity.ok(target) or dist_to(target) > st.range or dist_to(target) < d.get("min_range", 0.0)):
			target = null
		if think <= 0:
			think = 0.25
			if target == null:
				target = w.find_target(self, st.range)
		if target != null and cd <= 0:
			cd = maxf(cd, -dt) + st.rate / haste()
			w.attack(self, target)


## What some buildings do all the time: the Beacon tower scans, the Owl roost repairs, the Hex totem covers.
func _pulse(dt: float) -> void:
	if d.has("scan"):
		for c in w.chests:
			if c.pos.distance_to(pos) <= d.scan:
				c.known = true
		for e in w.near(pos, d.scan, 1 - team):
			if e.is_building:
				w.enemy_seen[e.get_instance_id()] = true
			elif e.type == "runner":
				e.slow_t = maxf(e.slow_t, dt + 0.1)
	if d.has("repair"):
		for e in w.near(pos, radius + d.repair_range, team):
			if e.air and e.hp < e.max_hp:
				e.hp = minf(e.max_hp, e.hp + d.repair * dt)
				w.fx.tracer(center(), e.center(), Color("a8f06a"), 0.06, Fx.RIBBON)
	if d.has("veil"):
		for e in w.near(pos, radius + d.veil, team):
			if e.type != type:
				e.veil_until = w.time + dt + 0.1


func _finish_unit(unit: String) -> void:
	var exit := pos + Vector2(0.6, radius + 0.9)
	if team == DB.PLAYER:
		Run.note(unit)
		if unit == "wizard":
			w._check_goals()
	var u := w.spawn_unit(team, unit, exit if DB.UNITS[unit].get("air", false) else w.nearest_free(exit))
	if u.is_worker() and is_instance_valid(rally_node) and w.by_id.has(rally_node.id):
		u.give({k = "gather", n = rally_node, kind = rally_node.kind, at = rally_node.pos})
	elif u.is_worker() and typeof(rally_node) == TYPE_OBJECT and w.nearest_node(rally, "wood", 16.0):
		# the tree they were sent to is gone
		var next := w.nearest_node(rally, "wood", 16.0)
		u.give({k = "gather", n = next, kind = "wood", at = next.pos})
	elif rally != Vector2.INF:
		u.give({k = "move", p = w.muster(u, rally)})
	elif u.is_worker():
		var nn := w.nearest_node(pos, "gold", 18.0)
		if nn:
			u.give({k = "gather", n = nn, kind = "gold", at = nn.pos})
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
	if look:
		if _flying and lift <= 0.15:
			w.fx.dust(pos, radius * 1.5, Color("c9ac90"), 6 + size * 2)
		_flying = lift > 0.15
		look.update(delta)
		return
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
		if type == "great_hall":     # two beats and a rest, faster when it is hurt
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
