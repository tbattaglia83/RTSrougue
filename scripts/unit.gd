class_name Unit
extends Entity

const SLOW := 0.6
const CRAWLERS := ["skitter", "spitter", "gatherer", "courier"]
const STEPS := {LegL = [-1.0, 0.0], LegR = [1.0, PI], LegL2 = [-1.0, PI], LegR2 = [1.0, 0.0]}     # side, phase

var orders: Array = []       # current order first; empty = idle
var target: Variant = null   # Entity being attacked, healed or chased
var cd := 0.0
var think := 0.0
var wait := 0.0              # in range and reloading: nothing to decide until then
var scouting := false      # the hive sent it to look around
var home := Vector2.ZERO
var facing := 0.0
var aim := 0.0
var moving := false
var turn := 0                # spreads the crowding checks over the steps

# movement
var path := PackedVector2Array()
var path_i := 0
var path_goal := Vector2.INF
var repath_t := 0.0
var stuck_t := 0.0
var stuck_pos := Vector2.ZERO

# abilities
var ability := ""
var ability_cd := 0.0
var drive_t := 0.0           # Overdrive time left
var sieged := false
var slow_t := 0.0            # moves at SLOW of its speed until this runs out
var _tinted := Color.WHITE
var aid_t := 0.0             # until the next shield from Overcharged Emitter
var still_t := 0.0           # has been standing for this long

# mining
var cargo := 0
var cargo_kind := "ore"
var mine_t := 0.0
var gather_node: Variant = null

var carried_credits := 0     # couriers
var carried_item := ""       # bought, on its way to the Hoard
var carried_tier := "small"
var walk := 0.0
var walk_k := 0.0            # 0..1, eases into and out of walking
var recoil := 0.0
var bank := 0.0
var position_lift := 0.0     # height while boarding or landing
var parts := {}
var siege_k := 0.0           # 0..1, how far the struts are out
var working := false         # guests: swinging its tool
var _from := Vector2.ZERO    # guests: gliding from here to there
var _to := Vector2.INF
var _glide := 1.0
var _puff_t := 0.0


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	super(world, team_, type_, at)
	radius = d.radius
	height = 1.5 if radius < 0.9 else 2.0
	home = at
	stuck_pos = at
	think = randf() * 0.3
	ability = d.get("ability", "")
	facing = randf() * TAU
	model.scale = Vector3.ONE * d.get("scale", 1.15)
	for c in model.find_children("*", "MeshInstance3D", true, false):
		parts[String(c.name)] = c
	if parts.has("Cargo"):
		parts.Cargo.visible = false
	if parts.has("Struts"):
		parts.Struts.visible = false


func is_worker() -> bool:
	return d.get("worker", false)


func give(o: Dictionary, queue := false) -> void:
	if queue and not orders.is_empty():
		orders.append(o)
		return
	orders = [o]
	_begin()


func done() -> void:
	orders.pop_front()
	_begin()


func _begin() -> void:
	target = null
	wait = 0.0
	path = PackedVector2Array()
	path_goal = Vector2.INF
	stuck_t = 0.0
	mine_t = 0.0
	if orders.is_empty():
		home = pos
	elif sieged and orders[0].k in ["move", "buy"] and Run.count(team, "gyro_treads") == 0:
		toggle_siege()


func order_kind() -> String:
	return "idle" if orders.is_empty() else orders[0].k


func attack_range() -> float:
	return st.range * (1.85 if sieged else 1.0)


func speed() -> float:
	var s: float = st.speed
	if drive_t > 0:
		s *= 1.35
	if slow_t > 0:
		s *= SLOW
	if w.time < flag_until:
		s *= 1.2
	if sieged:
		s *= 0.5 if Run.count(team, "gyro_treads") > 0 else 0.0
	return s


func tick(dt: float) -> void:
	prev = pos
	still_t = 0.0 if moving else still_t + dt
	moving = false
	if still_t > 2.0 and hp < max_hp:
		hp = minf(max_hp, hp + max_hp * 0.015 * Run.count(team, "dig_in") * dt)
	if summon:
		life -= dt
		if life <= 0:
			w.fade(self)
			return
	base_tick(dt)
	if dead:
		return
	cd -= dt
	think -= dt
	repath_t -= dt
	ability_cd = maxf(0.0, ability_cd - dt)
	drive_t = maxf(0.0, drive_t - dt)
	slow_t = maxf(0.0, slow_t - dt)
	wait -= dt
	if wait > 0 and cd > 0 and Entity.ok(target):
		_separate()
		return
	var role: String = d.get("role", "")
	if role == "support" and Run.count(team, "emitter") > 0:
		_aid(dt)
	elif role == "heavy" and Run.count(team, "gyro_treads") > 0:
		_drive_by(dt)
	match order_kind():
		"idle": _tick_idle(dt)
		"move":
			if step_to(orders[0].p, 0.3, dt):
				done()
		"amove": _tick_amove(dt)
		"hold": _fight(dt, false)
		"attack":
			if Entity.ok(orders[0].t):
				engage(orders[0].t, dt)
			else:
				done()
		"gather": _tick_gather(dt)
		"build": _tick_build(dt)
		"buy": _tick_buy(dt)
	_separate()


# ------------------------------------------------------------------ fighting
func _acquire(reach: float) -> void:
	if target != null and (not Entity.ok(target) or dist_to(target) > reach + 2.0):
		target = null
	if think <= 0:
		think = 0.3
		if d.has("heal"):
			target = w.find_hurt(self, reach + 3.0)
		elif target == null or target.is_building or not target.can_hit(self):
			var t: Variant = w.find_target(self, reach)
			if t != null:
				target = t


## Fights whatever is near. Returns true while busy.
func _fight(dt: float, chase: bool) -> bool:
	if st.dmg <= 0 and not d.has("heal"):
		return false
	_acquire(attack_range() + (4.0 if chase and not sieged else 0.0))
	if target == null:
		return false
	if not chase and dist_to(target) > attack_range():
		target = null
		return false
	engage(target, dt)
	return true


func engage(t: Entity, dt: float) -> void:
	if dist_to(t) <= attack_range():
		path_goal = Vector2.INF
		face(t.pos)
		if cd <= 0:
			if d.has("heal"):
				w.heal(self, t)
				cd = maxf(cd, -dt) + st.rate
			elif can_hit(t):
				cd = maxf(cd, -dt) + st.rate / ((1.6 if drive_t > 0 else 1.0) * haste())
				recoil = 1.0
				w.attack(self, t)
		wait = minf(cd, 0.2)
	else:
		step_to(t.pos, attack_range() + radius + t.radius - 0.1, dt)


## Overcharged Emitter: a small shield for the nearest friend in a fight.
func _aid(dt: float) -> void:
	aid_t -= dt
	if aid_t > 0:
		return
	aid_t = 0.5
	var best: Variant = null
	for e in w.near(pos, 6.0, team):
		if e != self and not e.is_building and e.shield <= e.st.shield and w.time - e.last_hit < 3.0 and (best == null or e.pos.distance_to(pos) < best.pos.distance_to(pos)):
			best = e
	if best != null:
		best.shield = best.st.shield + 15.0 * Run.count(team, "emitter")
		best.shield_t = 7.0
		aid_t = 6.0
		w.fx.tracer(center(), best.center(), World.GLOW[team], 0.12)


## Gyro Treads: shoot or gore whatever is in reach without stopping for it.
func _drive_by(_dt: float) -> void:
	if cd > 0 or not order_kind() in ["move", "amove", "attack"] or w.step % 3 != 0:
		return
	if Entity.ok(target) and dist_to(target) <= attack_range():
		return
	var t: Variant = w.find_target(self, attack_range())
	if t != null and dist_to(t) <= attack_range():
		cd = st.rate / haste()
		aim = atan2(pos.x - t.pos.x, pos.y - t.pos.y)
		recoil = 1.0
		w.attack(self, t)


func _tick_idle(dt: float) -> void:
	if is_worker():
		return
	if type == "courier":
		w.courier_home(self)
		return
	if team == DB.ENEMY and pos.distance_to(home) > 24.0:
		give({k = "move", p = home})
		return
	if _fight(dt, true):
		return
	if pos.distance_to(home) > 5.0 and not sieged:
		var h := home
		give({k = "amove", p = h})


func _tick_amove(dt: float) -> void:
	if _fight(dt, true):
		return
	if step_to(orders[0].p, 0.4, dt):
		done()


func alert(from: Entity) -> void:
	## Called when hit: fight back if we were standing around.
	if orders.is_empty() and target == null and can_hit(from) and not is_worker():
		target = from
		think = 0.5


# -------------------------------------------------------------------- working
func _tick_gather(dt: float) -> void:
	var o: Dictionary = orders[0]
	if cargo > 0:
		var c := w.nearest_dropoff(self)
		if c == null:
			return
		if dist_to(c) < 0.7:
			w.deposit(self)
			path_goal = Vector2.INF
			if not is_instance_valid(o.n) or o.n.amount <= 0:
				_next_node(o)
		else:
			step_to(c.pos, c.radius + radius + 0.4, dt)
		return
	if not is_instance_valid(o.n) or o.n.amount <= 0:
		_next_node(o)
		return
	var node: ResourceNode = o.n
	gather_node = node
	if pos.distance_to(node.pos) > node.radius + radius + 0.55:
		step_to(node.pos, node.radius + radius + 0.45, dt)
		mine_t = 0.0
		return
	face(node.pos)
	mine_t += dt
	recoil = maxf(recoil, 0.5 + 0.5 * sin(mine_t * 12.0))
	if mine_t >= 2.0:
		mine_t = 0.0
		cargo_kind = node.kind
		cargo = node.take(5 + Run.count(team, "titan_picks"))
		path_goal = Vector2.INF


func _next_node(o: Dictionary) -> void:
	var from: Vector2 = o.get("at", pos)
	var nn := w.nearest_node(from, o.get("kind", "ore"), 16.0)
	if nn:
		orders[0] = {k = "gather", n = nn, kind = nn.kind, at = nn.pos}
		path_goal = Vector2.INF
	else:
		done()


func _tick_build(dt: float) -> void:
	var b: Variant = orders[0].b
	if not Entity.ok(b):
		done()
		return
	var needs_work: bool = b.progress < 1.0 or b.hp < b.max_hp
	if not needs_work:
		done()
		_back_to_work()
		return
	if dist_to(b) > 0.8:
		step_to(b.pos, b.radius + radius + 0.5, dt)
		return
	face(b.pos)
	recoil = 0.5 + 0.5 * sin(w.time * 14.0)
	if b.is_building and b.progress < 1.0:
		b.work(dt)
	else:
		bank += dt * 14.0 / 12.0   # repairs cost 1 ore per 12 health
		if bank >= 1.0:
			if Run.ore < 1:
				done()
				return
			bank -= 1.0
			Run.ore -= 1
		b.hp = minf(b.max_hp, b.hp + 14.0 * dt)


func _back_to_work() -> void:
	if orders.is_empty() and is_worker() and is_instance_valid(gather_node):
		give({k = "gather", n = gather_node, kind = gather_node.kind, at = gather_node.pos})


func _tick_buy(dt: float) -> void:
	var c: Variant = orders[0].c
	if not is_instance_valid(c) or c.opened:
		done()
		return
	if pos.distance_to(c.pos) > radius + 1.9:
		step_to(c.pos, radius + 1.6, dt)
		return
	face(c.pos)
	w.buy_chest(c, self)
	done()
	_back_to_work()


# ------------------------------------------------------------------ abilities
func use_ability() -> bool:
	if ability == "" or ability_cd > 0 or dead:
		return false
	match ability:
		"overdrive":
			var cost := 10
			if hp <= cost + 1:
				return false
			hp -= cost
			drive_t = maxf(drive_t, 6.0)
			w.fx.ring_burst(pos, 1.6, Color("ff8a2b"))
		"pulse":
			for e in w.near(pos, 6.0):
				if e.team == team and not e.is_building:
					e.shield = maxf(e.shield, 35.0)
					e.shield_t = 7.0
			w.fx.ring_burst(pos, 6.0, Color("7dffa0"))
		"siege":
			toggle_siege()
		"barrage":
			var foes: Array = w.foes_in(pos, 11.0, team)
			if foes.is_empty():
				return false
			for i in 6:
				var t: Entity = foes[i % foes.size()]
				w.rocket(self, t, 0.08 * i)
	ability_cd = DB.ABILITIES[ability].cd * pow(0.86, Run.count(team, "capacitor"))
	Sfx.at("ability", pos)
	return true


func toggle_siege() -> void:
	sieged = not sieged
	target = null
	cd = maxf(cd, 0.8)
	parts.Struts.visible = sieged


# ------------------------------------------------------------------- movement
func face(p: Vector2) -> void:
	var v := p - pos
	if v.length_squared() > 0.001:
		aim = atan2(-v.x, -v.y)
		if not (parts.has("Turret") and moving):
			if not sieged:
				facing = aim


## Walks towards goal. Returns true once within `stop` of it (or as near as it can get).
func step_to(goal: Vector2, stop: float, dt: float) -> bool:
	var dist := pos.distance_to(goal)
	if dist <= stop:
		return true
	var spd := speed()
	if spd <= 0:
		return false
	var next := goal
	if not air:
		if path_goal == Vector2.INF or (path_goal.distance_to(goal) > maxf(1.0, dist * 0.15) and repath_t <= 0):
			if w.take_path_budget():
				path = w.find_path(pos, goal)
				path_i = 0
				path_goal = goal
				repath_t = 0.4 + randf() * 0.2
			elif path_goal == Vector2.INF:
				return false     # no path yet; otherwise keep to the old one
		while path_i < path.size() and pos.distance_to(path[path_i]) < 0.3:
			path_i += 1
		if path_i >= path.size():
			if repath_t <= -1.0:
				path_goal = Vector2.INF
			return order_kind() in ["move", "amove"]
		next = path[path_i]
	var v := next - pos
	var step := minf(spd * dt, v.length())
	var dir := v.normalized()
	moving = true
	facing = atan2(-dir.x, -dir.y)
	aim = facing
	_shift(dir * step)
	# stuck: repath, or give up when already close
	stuck_t += dt
	if stuck_t > 0.9:
		if pos.distance_to(stuck_pos) < 0.35:
			if dist < 7.0 and order_kind() in ["move", "amove"]:
				return true
			path_goal = Vector2.INF
		stuck_t = 0.0
		stuck_pos = pos
	return false


func _shift(v: Vector2) -> void:
	var to := pos + v
	if air:
		pos = to.clamp(Vector2(2, 2), Vector2(World.SIZE - 2, World.SIZE - 2))
	elif not w.solid(to) or w.solid(pos):
		pos = to
	elif not w.solid(Vector2(to.x, pos.y)):
		pos.x = to.x
	elif not w.solid(Vector2(pos.x, to.y)):
		pos.y = to.y


func _separate() -> void:
	if not air and w.solid(pos):
		pos = pos.move_toward(w.nearest_free(pos), 0.25)
		return
	if sieged or order_kind() == "gather":
		return
	# every other step is enough, and less while standing
	if (w.step + turn) % (2 if moving else 4) != 0:
		return
	var push := w.crowd_push(self)
	if push != Vector2.ZERO:
		_shift(push.limit_length(0.24))


# ---------------------------------------------------------------------- guests
## The host says it is there now. `jump`: it was out of sight, so nobody saw it walk.
func glide_to(at: Vector2, jump := false) -> void:
	if jump or pos.distance_to(at) > 6.0:
		pos = at
		prev = at
	_from = pos
	_to = at
	_glide = 0.0


## Stands in for tick() in a guest's world.
func puppet_tick(dt: float, gap: float) -> void:
	prev = pos
	if _glide < 1.0:
		_glide = minf(1.0, _glide + dt / gap)
		pos = _from.lerp(_to, _glide)
	ability_cd = maxf(0.0, ability_cd - dt)
	if working:
		recoil = maxf(recoil, 0.5 + 0.5 * sin(w.time * 13.0))


# --------------------------------------------------------------------- visuals
func update_visual(delta: float) -> void:
	super(delta)
	visible = seen
	if not seen:
		return
	var p := prev.lerp(pos, Engine.get_physics_interpolation_fraction())
	var y := 0.0
	if air:
		y = AIR_HEIGHT + sin(w.time * 2.0 + float(get_instance_id() % 97)) * 0.15
	position = Vector3(p.x, y + position_lift, p.y)
	if ring:
		ring.position.y = 0.06 - position.y
	var turret: Node3D = parts.get("Turret")
	model.rotation.y = lerp_angle(model.rotation.y, facing, minf(1.0, delta * 12.0))
	if turret:
		turret.rotation.y = lerp_angle(turret.rotation.y, aim - model.rotation.y, minf(1.0, delta * 10.0))
	var tint_ := Color.WHITE
	if summon:
		tint_ = Color(0.55, 1.0, 1.7) if team == DB.PLAYER else Color(1.7, 0.6, 1.3)
	elif burn_t > 0:
		tint_ = Color(1.7, 0.95, 0.6)
	elif slow_t > 0:
		tint_ = Color(0.62, 0.85, 1.35)
	if tint_ != _tinted:
		_tinted = tint_
		Models.set_param(mesh_list, &"tint", tint_)
	recoil = maxf(0.0, recoil - delta * 6.0)
	if moving:
		walk += delta * st.speed * (3.2 if radius < 0.9 else 1.6)
	if type in CRAWLERS:
		_crawl(delta)
	else:
		var swing := sin(walk) * (0.55 if moving else 0.0)
		_swing("LegL", swing)
		_swing("LegR", -swing)
		_swing("LegL2", -swing)
		_swing("LegR2", swing)
	if parts.has("Gun"):
		parts.Gun.rotation.x = recoil * 0.12
	if parts.has("Tool"):
		parts.Tool.rotation.x = -recoil * 0.5
	if parts.has("Cargo"):
		parts.Cargo.visible = cargo > 0
	if parts.has("RotorL"):
		parts.RotorL.rotation.y += delta * 30.0
		parts.RotorR.rotation.y -= delta * 30.0
		model.rotation.z = lerpf(model.rotation.z, clampf(angle_difference(model.rotation.y, facing) * 0.8, -0.45, 0.45), minf(1.0, delta * 6.0))
	if parts.has("WingL"):
		var f := sin(w.time * 34.0) * 0.5
		parts.WingL.rotation.z = -f
		parts.WingR.rotation.z = f
	if parts.has("Struts"):
		_show_siege(delta)
	if parts.has("Spin"):
		parts.Spin.rotation.y += delta * 3.0
	Models.animate_unit(self, delta)
	_trail(delta)
	if d.proj == "melee" and not is_worker():
		model.position = Vector3(-sin(model.rotation.y), 0, -cos(model.rotation.y)) * recoil * 0.4


func _swing(part: String, a: float) -> void:
	if parts.has(part):
		parts[part].rotation.x = lerpf(parts[part].rotation.x, a, 0.4)


## Insect gait: legs sweep back along the ground and are lifted on their way forward, one
## set down while the other is up. The body breathes, and rears up or dips when it attacks.
func _crawl(delta: float) -> void:
	var was := walk_k
	walk_k = move_toward(walk_k, 1.0 if moving else 0.0, delta * 6.0)
	if walk_k > 0.0 or was > 0.0:
		for p in STEPS:
			var side: float = STEPS[p][0]
			var ph: float = walk + STEPS[p][1]
			parts[p].rotation = Vector3(0, side * sin(ph) * 0.46 * walk_k, side * maxf(0.0, cos(ph)) * 0.34 * walk_k)
	parts.Body.position.y = absf(sin(walk)) * 0.07 * walk_k + sin(w.time * 2.4 + float(get_instance_id() % 97)) * 0.025
	parts.Body.rotation.x = recoil * (0.3 if d.proj == "acid" else -0.16)


## The feet swing out and down, then push the hull up and the gun rises.
func _show_siege(delta: float) -> void:
	var was := siege_k
	siege_k = move_toward(siege_k, 1.0 if sieged else 0.0, delta * 2.2)
	if was < 0.7 and siege_k >= 0.7:
		w.fx.dust(pos, 1.6)
	var out := smoothstep(0.0, 0.7, siege_k)
	var up := smoothstep(0.6, 1.0, siege_k)
	parts.Struts.visible = siege_k > 0.01
	parts.Struts.scale = Vector3(lerpf(0.45, 1.0, out), 1.0, lerpf(0.6, 1.0, out))
	parts.Struts.position.y = (1.0 - out) * 0.45
	parts.Body.position.y = up * 0.22
	parts.Turret.position.y = 0.85 + up * 0.22
	parts.Turret.rotation.x = up * 0.3


## Engine flames while landing or leaving, gold dust behind couriers, the boss's footsteps.
func _trail(delta: float) -> void:
	_puff_t -= delta
	if _puff_t > 0:
		return
	if position_lift > 0.3:
		_puff_t = 0.09
		w.fx.thrust(position, radius * 0.9)
	elif type == "courier":
		_puff_t = 0.12
		w.fx.puff(false, position + Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.5, 0.5)), Vector3(0, 1.5, 0), 0.22, 0.04, 0.9, Color("ffc83c"))
	elif type == "boss":
		_puff_t = 0.45
		w.fx.puff(false, position + Vector3(randf_range(-2, 2), 4.0, randf_range(-2, 2)), Vector3(0, 9, 0), 0.4, 0.1, 1.6, Color("ff6a3c"))
		if moving:
			w.fx.dust(pos + Vector2.from_angle(randf() * TAU) * 4.2, 1.5, Color("9a7a78"), 3)
