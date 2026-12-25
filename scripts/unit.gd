class_name Unit
extends Entity

const SLOW := 0.6
const HELP_LEASH := 20.0       # how far from its place a unit goes to help
const CRAWLERS := ["goblin", "potter", "labourer", "runner"]
const STEPS := {LegL = [-1.0, 0.0], LegR = [1.0, PI], LegL2 = [-1.0, PI], LegR2 = [1.0, 0.0]}     # side, phase

var orders: Array = []       # current order first; empty = idle
var target: Variant = null   # Entity being attacked, healed or chased
var cd := 0.0
var think := 0.0
var wait := 0.0              # in range and reloading: nothing to decide until then
var help_at := Vector2.INF   # where a friend called for help
var help_until := 0.0
var helped := false
var scouting := false      # the hive sent it to look around
var home := Vector2.ZERO
var champ := ""              # a champion's trait, see Choices.TRAITS
var champ_no := 0            # its name in Choices.NAMES, or in FRIENDS for one of the player's
var call_t := 0.0            # until a loud one calls again
var bandit := false          # belongs to nobody's army: guards a camp or a cage
var arms_until := -99.0      # a Villager with a pitchfork, until then
var resume: Array = []       # what a Villager was doing before it ran
var work_at := Vector2.ZERO  # and where
var flee_ready := -99.0      # it doesn't turn round for every blow, nor right after an order
var kept: Array = []         # what it was building when the horn called
var facing := 0.0
var aim := 0.0
var moving := false
var turn := 0                # spreads the crowding checks over the steps
var _look_at := 0            # the step in which it looks round again
var _room_at := -1           # the step of the next one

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
var drive_t := 0.0           # Down in One time left
var sieged := false
var slow_t := 0.0            # moves at SLOW of its speed until this runs out
var _tinted := Color.WHITE
var casts := 0               # spells so far: the look plays its clip when this goes up
var chant_t := 0.0           # until a Shaman sings again
var aid_t := 0.0             # until the next shield from Lucky Charms
var still_t := 0.0           # has been standing for this long

# mining
var cargo := 0
var cargo_kind := "gold"
var mine_t := 0.0
var gather_node: Variant = null
var pace := 1.0             # slower while the front line is still behind it
var pace_t := 0.0
var in_line := false         # waiting at the door of a mine

var carried_credits := 0     # runners: gold for a chest
var carried_item := ""       # bought, on its way to the Loot pile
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
var look: UnitLook           # moves a sculpted model; the old ones move their parts here


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	super(world, team_, type_, at)
	radius = d.radius
	room = d.get("room", radius if is_worker() else minf(radius * 1.25, World.SMALL))
	height = 1.5 if radius < 0.9 else 2.0
	home = at
	stuck_pos = at
	think = randf() * 0.3
	ability = d.get("ability", "")
	facing = randf() * TAU
	model.scale = Vector3.ONE * d.get("scale", 1.15)
	if model is Look.Soldier:
		look = UnitLook.new(self)
		return
	for c in model.find_children("*", "MeshInstance3D", true, false):
		parts[String(c.name)] = c
	if parts.has("Cargo"):
		parts.Cargo.visible = false
	if parts.has("Struts"):
		parts.Struts.visible = false


func is_worker() -> bool:
	return d.get("worker", false) and not armed()


func is_hero() -> bool:
	return d.has("hero")


func armed() -> bool:
	return arms_until > w.time


## What it takes out of the orcs' budget.
func worth() -> int:
	return d.get("cost", 0) * (Choices.CHAMP_COST if champ != "" else 1)


func title() -> String:
	if is_hero():
		return "%s, level %d" % [d.name, Run.hero_level()]
	if champ == "":
		return d.name
	return (Choices.NAMES if team == DB.ENEMY else Choices.FRIENDS)[champ_no]


func own_stats() -> Dictionary:
	var s := super()
	if champ == "" and arms_until < 0.0 and not is_hero():
		return s
	s = s.duplicate()
	if champ != "" or is_hero():
		s.hp *= 1.0 + 0.3 * Run.count(team, "old_medal")
		s.dmg *= 1.0 + 0.3 * Run.count(team, "old_medal")
	if is_hero():
		var more := Run.hero_level() - 1
		s.hp *= 1.0 + Choices.HERO_GROWS * more
		s.dmg *= 1.0 + Choices.HERO_GROWS * more
		s.regen += 1.0 + 0.5 * more
	if champ != "":
		s.hp *= Choices.CHAMP_HP
		s.dmg *= Choices.CHAMP_DMG
		if champ == "shielded":
			s.shield += s.hp * Choices.CHAMP_SHIELD
	if armed():
		s.dmg *= 4.0
	return s


## Makes it a champion: bigger, tougher, with a trait, a name and a ring of light.
func crown(trait_: String, no: int) -> void:
	champ = trait_
	champ_no = no
	refresh_stats()
	hp = max_hp
	shield = st.shield
	radius = minf(d.radius * 1.2, 1.5)
	room = maxf(radius, minf(room * 1.4, 1.6))
	height = 1.5 * Choices.CHAMP_SIZE
	model.scale = Vector3.ONE * d.get("scale", 1.15) * Choices.CHAMP_SIZE
	if look:
		look.size *= Choices.CHAMP_SIZE
	var col: Color = Choices.TRAITS[champ].color
	var aura := w.fx.make_ring(radius * 4.2, Color(col.darkened(0.18), 0.9), 0.055)
	aura.set_instance_shader_parameter(&"paint", 1.0)
	aura.position.y = 0.05
	add_child(aura)
	if w.fx.enabled:
		add_child(_banner(col))


## A pole with a small swallow-tailed flag in the colour of the champion's trick.
func _banner(col: Color) -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(-0.75 * radius - 0.25, 0, -0.35)
	n.rotation = Vector3(-0.2, 0, 0.12)
	var pole := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.045
	rod.bottom_radius = 0.06
	rod.height = 2.5
	rod.radial_segments = 6
	rod.material = _cloth(Color("6b4526"))
	pole.mesh = rod
	pole.position.y = 1.25
	n.add_child(pole)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0.5, 0.87))
	var at := [Vector3(0, 2.45, 0), Vector3(-1.05, 2.4, 0.1), Vector3(-0.78, 2.07, 0.05), Vector3(-1.05, 1.7, 0.1), Vector3(0, 1.75, 0)]
	for i in [0, 1, 2, 0, 2, 4, 2, 3, 4]:
		st.add_vertex(at[i])
	var flag := MeshInstance3D.new()
	flag.mesh = st.commit()
	flag.material_override = _cloth(col.darkened(0.12))
	n.add_child(flag)
	return n


static func _cloth(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Drops the bucket and takes the pitchfork, or the other way round.
func take_arms(sec: float) -> void:
	if not armed():
		kept = orders.filter(func(o): return o.k == "build")
	arms_until = w.time + sec
	refresh_stats()


## A Villager under attack runs for the Keep or a tower and goes back to its work when it is quiet there.
## Whoever has just been sent somewhere by hand does as told.
func flee(from: Vector2) -> void:
	if not is_worker() or inside or w.time < flee_ready or not order_kind() in ["idle", "gather", "build", "flee"]:
		return
	var to := w.refuge(self, from)
	if to == Vector2.INF:
		return
	flee_ready = w.time + 2.0
	if order_kind() != "flee":
		resume = orders.duplicate()
		work_at = pos
	give({k = "flee", p = to, until = w.time + 25.0, calm = 0.0})


func _tick_flee(dt: float) -> void:
	var o: Dictionary = orders[0]
	if not step_to(o.p, 1.0, dt):
		return
	if cargo > 0:
		var c := w.nearest_dropoff(self)
		if c != null and dist_to(c) < 2.5:
			w.deposit(self)
	o.calm += dt
	if o.calm < 2.0:
		return
	if w.time < o.until and not (w.foes_in(pos, 9.0, team).is_empty() and w.foes_in(work_at, 9.0, team).is_empty()):
		o.calm = 1.0
		return
	orders = resume
	resume = []
	_begin()
	if orders.is_empty() and pos.distance_to(work_at) > 2.0:
		give({k = "move", p = work_at})


func _lay_down_arms() -> void:
	arms_until = -99.0
	refresh_stats()
	orders = []
	_begin()
	kept = kept.filter(func(o): return Entity.ok(o.b) and (o.b.progress < 1.0 or o.b.hp < o.b.max_hp))
	if not kept.is_empty():
		for o in kept:
			give(o, true)
		kept = []
		return
	if cargo > 0 or not is_instance_valid(gather_node):
		w._send_mining(self)
	else:
		_back_to_work()


## A loud champion calls Goblins. They come out of the orcs' own budget, so a starving horde sends nobody.
func _call_friends(dt: float) -> void:
	call_t -= dt
	if call_t > 0 or not Entity.ok(target):
		return
	call_t = Choices.CHAMP_CALL
	var came := 0
	while came < 2 and w.ai.growth >= DB.UNITS.goblin.cost:
		w.ai.growth -= DB.UNITS.goblin.cost
		came += 1
		var g := w.spawn_light(team, pos, 2.0)
		g.home = home
		g.give({k = "amove", p = target.pos})
	if came > 0:
		w.fx.ring_burst(pos, 4.0, Choices.TRAITS.summoning.color, 0.7)
		Sfx.at("war_shout", pos)



## A Shaman in a fight sings: the orcs around it that fight as well get into a frenzy.
func _chant(dt: float) -> void:
	chant_t -= dt
	if chant_t > 0.0 or not Entity.ok(target):
		return
	var band := w.near(pos, 7.0, team).filter(func(e): return e != self and not e.is_building and e.st.dmg > 0 and e.drive_t <= 0.0 and Entity.ok(e.target) and e.type != "boss")
	if band.is_empty():
		chant_t = 1.0
		return
	chant_t = 12.0
	for e in band.slice(0, d.chant):
		e.drive_t = 5.0
	cast()
	w.fx.ring_burst(pos, 7.0, Color("8dff4a"), 0.7)
	Sfx.ability(self)


## Raises its arms. For the eye only, in every copy of the game.
func cast() -> void:
	casts += 1
	if w.events:
		w.events.cast(id)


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
	nap = 0
	stride = Vector2.ZERO
	leave_mine()
	target = null
	wait = 0.0
	path = PackedVector2Array()
	path_goal = Vector2.INF
	stuck_t = 0.0
	mine_t = 0.0
	if orders.is_empty():
		home = pos
	elif sieged and orders[0].k in ["move", "amove", "buy"] and Run.count(team, "gyro_treads") == 0:
		toggle_siege()


func leave_mine() -> void:
	if inside or in_line:
		if is_instance_valid(gather_node):
			gather_node.leave(self)
		inside = false
		in_line = false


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
		s *= World.banner_k(team)
	if order_kind() == "amove" and target == null:
		s *= pace
	if sieged:
		s *= 0.5 if Run.count(team, "gyro_treads") > 0 else 0.0
	return s


func tick(dt: float) -> void:
	prev = pos
	var all := dt + owed         # with the steps it slept through
	owed = 0.0
	stride = Vector2.ZERO
	still_t = 0.0 if moving else still_t + all
	moving = false
	if still_t > 2.0 and hp < max_hp:
		hp = minf(max_hp, hp + max_hp * 0.025 * Run.count(team, "dig_in") * all)
	if summon:
		life -= all
		if life <= 0:
			w.fade(self)
			return
	base_tick(all)
	if dead:
		return
	if arms_until > 0.0 and not armed():
		_lay_down_arms()
	if champ == "summoning":
		_call_friends(all)
	if d.has("chant"):
		_chant(all)
	cd -= all
	think -= all
	repath_t -= all
	if ability_cd > 0:
		ability_cd = maxf(0.0, ability_cd - all)
	if drive_t > 0:
		drive_t = maxf(0.0, drive_t - all)
	if slow_t > 0:
		slow_t = maxf(0.0, slow_t - all)
	wait -= all
	if wait > 0 and cd > 0 and Entity.ok(target) and dist_to(target) <= attack_range():
		_separate()
		_doze(minf(wait, cd), dt)
		return
	var role: String = d.get("role", "")
	if role == "support" and Run.count(team, "emitter") > 0:
		_aid(all)
	elif role == "heavy" and Run.count(team, "gyro_treads") > 0:
		_drive_by(dt)
	match order_kind():
		"idle":
			_tick_idle(dt)
			if orders.is_empty() and target == null and not moving:
				_separate()
				_doze(think if st.dmg > 0 or d.has("heal") else 1.0, dt)
				return
		"move":
			if step_to(orders[0].p, 0.3, dt):
				done()
		"amove": _tick_amove(dt)
		"hold": _fight(dt, false)
		"attack":
			if not Entity.ok(orders[0].t):
				done()
			elif team == DB.ENEMY or orders[0].t.seen:
				orders[0].last = orders[0].t.pos
				if sieged and dist_to(orders[0].t) > attack_range() and Run.count(team, "gyro_treads") == 0:
					toggle_siege()
				engage(orders[0].t, dt)
			elif step_to(orders[0].get("last", orders[0].t.pos), 1.0, dt):
				done()               # it was last seen here
		"gather":
			_tick_gather(all if inside else dt)
			if inside:
				_doze(1.0, dt)
		"build": _tick_build(dt)
		"buy": _tick_buy(dt)
		"flee": _tick_flee(dt)
	_separate()
	if stride != Vector2.ZERO:
		nap = 3 if burn_t <= 0 else 0
	elif wait > 0 and cd > 0:
		_doze(minf(wait, cd), dt)


## Nothing to decide for this many seconds: sleeps through a few steps. Orders and hits wake it.
func _doze(sec: float, dt: float) -> void:
	for t in [ability_cd, slow_t, drive_t]:      # awake when one of these runs out
		if t > 0:
			sec = minf(sec, t)
	if st.regen > 0 and hp < max_hp:
		sec = minf(sec, 0.1)
	if burn_t <= 0 and not summon:
		nap = clampi(int(sec / dt + 0.01) - 1, 0, 8)


# ------------------------------------------------------------------ fighting
func _acquire(reach: float) -> void:
	if target != null and (not Entity.ok(target) or target.inside or dist_to(target) > reach + 2.0):
		target = null
	if think <= 0:
		think = 0.3
		if d.has("heal"):
			target = w.find_hurt(self, reach + 3.0)
		elif target == null or target.is_building or not target.can_hit(self):
			var t: Variant = w.find_target(self, reach)
			if t != null:
				target = t
			elif w.quiet:
				think = 0.5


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
		if t.ring_of.has(id):
			t.ring_of[id][1] = w.time + 1.0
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
		if air and dist_to(t) < attack_range() * 0.55:       # flyers keep their distance, not above the melee
			_shift((pos - t.pos).normalized() * speed() * 0.4 * dt)
		else:
			wait = cd
	elif d.proj == "melee" and not air and not is_worker() and dist_to(t) < 5.0:
		var p := w.place_around(self, t)
		if p != Vector2.INF:
			if not _walk_round(t, p, dt) and step_to(p, 0.12, dt):
				step_to(t.pos, attack_range() + radius + t.radius - 0.1, dt)
		else:
			step_to(t.pos, radius * 3.0 + t.radius + attack_range() + 0.6, dt)      # full: wait in the second row
	else:
		step_to(t.pos, attack_range() + radius + t.radius - 0.1, dt)


## The place is on the far side: walk around the target, just out of reach, instead of stopping at the
## near side where the others are. Returns false when there is nothing to walk around.
func _walk_round(t: Entity, p: Vector2, dt: float) -> bool:
	if t.is_building:
		return false
	var here := (pos - t.pos).angle()
	var left := angle_difference(here, (p - t.pos).angle())
	if absf(left) < 0.45:
		return false
	var far := t.radius + radius * 3.0 + attack_range() * 0.6      # behind the backs of those who stand there already
	var next := t.pos + Vector2.from_angle(here + clampf(left, -0.5, 0.5)) * far
	if not w.clear_line(pos, next, team):
		return false
	var v := next - pos
	moving = true
	facing = atan2(-v.x, -v.y)
	aim = facing
	path_goal = Vector2.INF
	_shift(v.normalized() * minf(speed() * dt, v.length()))
	return true


## Lucky Charms: a small shield for the nearest friend in a fight.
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
		best.shield = best.st.shield + 25.0 * Run.count(team, "emitter")
		w.show_item("emitter", best, team)
		best.shield_t = 7.0
		aid_t = 6.0
		w.fx.tracer(center(), best.center(), Color("ffe08a"), 0.12, Fx.RIBBON)


## Runaway Wheels: shoot or gore whatever is in reach without stopping for it.
func _drive_by(_dt: float) -> void:
	if cd > 0 or not order_kind() in ["move", "amove", "attack"] or w.step < _look_at:
		return
	_look_at = w.step + 3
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
	if type == "runner":
		w.courier_home(self)
		return
	if team == DB.ENEMY and carried_credits > 0 and champ != "thieving" and w.ai.at_home(pos):
		w.ai.money += carried_credits
		carried_credits = 0
	if team == DB.ENEMY and pos.distance_to(home) > 24.0:
		give({k = "move", p = home})
		return
	if _fight(dt, true):
		return
	if w.time < help_until and not sieged:
		if pos.distance_to(home) > HELP_LEASH:
			help_until = 0.0
		elif not step_to(help_at, 1.5, dt):
			return
	if pos.distance_to(home) > (2.0 if helped else 5.0) and not sieged:
		var h := home
		give({k = "amove", p = h, back = true})
	elif still_t > 0.8 and w.step > _look_at and not sieged and not summon:
		_look_at = w.step + 45
		aim = w.lookout(self)        # nothing to do: the group stands guard, facing outwards
		facing = aim
	helped = false


func _tick_amove(dt: float) -> void:
	if _fight(dt, true):
		return
	pace_t -= dt
	if pace_t <= 0:
		pace_t = 0.3 + 0.02 * (turn % 11)      # not all in the same step
		_keep_pace()
	if step_to(orders[0].p, 0.4, dt):
		done()


## On attack-move shields go first. Whoever shoots or heals slows down while fighters that march with it
## are close by but further from the goal.
func _keep_pace() -> void:
	pace = 1.0
	if d.proj == "melee" or air:
		return
	var goal: Vector2 = orders[0].p
	var mine := pos.distance_to(goal)
	if mine < 3.0:
		return
	var sum := 0.0
	var n := 0
	for e in w.near(pos, 9.0, team):
		if e.is_building or e.d.proj != "melee" or e.air or e.target != null or e.order_kind() != "amove" or e.orders[0].p.distance_to(goal) > 9.0:
			continue
		sum += e.pos.distance_to(goal)
		n += 1
	if n > 0 and mine < sum / n + 2.0:
		pace = 0.55


func alert(from: Entity) -> void:
	## Called when hit: fight back if we were standing around.
	if orders.is_empty() and target == null and can_hit(from) and not is_worker():
		target = from
		think = 0.5
		nap = 0
		stride = Vector2.ZERO


## A friend close by was hit. Whoever stands around, or is on the way back from helping, joins in and
## returns to its place afterwards. Orders of the player and "hold position" always win.
func call_in(at: Vector2) -> void:
	if is_worker() or type in ["runner", "boss"] or sieged or home.distance_to(at) > HELP_LEASH:
		return
	if not orders.is_empty():
		if not orders[0].has("back") or orders.size() > 1 or target != null:
			return
		var h := home
		orders.clear()
		_begin()
		home = h
	help_at = at
	help_until = w.time + 3.0
	nap = 0
	helped = true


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
			if not is_instance_valid(o.n) or not w.by_id.has(o.n.id):
				_next_node(o)
		else:
			step_to(c.pos, c.radius + radius + 0.4, dt)
		return
	if not is_instance_valid(o.n) or not w.by_id.has(o.n.id):
		_next_node(o)
		return
	gather_node = o.n
	if o.n.kind == "gold":
		_tick_mine(o.n, dt)
	else:
		_tick_chop(o.n, dt)


## Into the mine when there is room, and out again with the gold.
func _tick_mine(node: ResourceNode, dt: float) -> void:
	if inside:
		mine_t += dt
		if mine_t >= ResourceNode.DIG_TIME:
			leave_mine()
			mine_t = 0.0
			cargo_kind = "gold"
			cargo = roundi(node.take(5 + Run.count(team, "titan_picks")) * (Choices.GOLD_LOAD if w.twist == "rich" else 1.0))
			face(pos + node.way)
			path_goal = Vector2.INF
		return
	mine_t = 0.0
	if pos.distance_to(node.door()) > (2.4 if in_line else 0.9):
		step_to(node.door(), 0.7, dt)
		return
	if node.enter(self):
		in_line = false
		inside = true
		path_goal = Vector2.INF
	else:
		in_line = true
		face(node.pos)


func _tick_chop(node: ResourceNode, dt: float) -> void:
	if pos.distance_to(node.pos) > 1.5:
		mine_t = 0.0
		var side := w.tree_side(node, pos)
		if side == Vector2.INF:
			_next_node(orders[0])       # closed in by other trees
		else:
			step_to(side, 0.3, dt)
		return
	face(node.pos)
	mine_t += dt
	recoil = maxf(recoil, 0.5 + 0.5 * sin(mine_t * 12.0))
	if mine_t >= 2.0:
		mine_t = 0.0
		cargo_kind = "wood"
		cargo = node.take(5 + Run.count(team, "titan_picks"))
		path_goal = Vector2.INF


func _next_node(o: Dictionary) -> void:
	var from: Vector2 = o.get("at", pos)
	var nn := w.nearest_node(from, o.get("kind", "gold"), 20.0)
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
		bank += dt * 14.0 / 12.0   # repairs cost 1 gold per 12 health
		if bank >= 1.0:
			if Run.gold < 1:
				done()
				return
			bank -= 1.0
			Run.gold -= 1
		b.hp = minf(b.max_hp, b.hp + 14.0 * dt)


func _back_to_work() -> void:
	if orders.is_empty() and is_worker() and is_instance_valid(gather_node):
		give({k = "gather", n = gather_node, kind = gather_node.kind, at = gather_node.pos})


func _tick_buy(dt: float) -> void:
	var c: Variant = orders[0].c
	if not is_instance_valid(c) or c.opened:
		done()
		return
	var off := 2.9 if c is Find else 1.9      # finds are as wide as a cart
	if pos.distance_to(c.pos) > radius + off:
		step_to(c.pos, radius + off - 0.3, dt)
		return
	if c is Chest and team == DB.PLAYER and Run.gold < c.cost:      # waits for the gold, and keeps its eyes open
		if is_worker() or not _fight(dt, false):
			face(c.pos)
		return
	face(c.pos)
	done()
	if c is Find:
		w.visit(c, self)
	else:
		w.buy_chest(c, self)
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
			w.fx.ring_burst(pos, 1.6, Color("ffb03a"))
		"pulse":
			for e in w.near(pos, 6.0):
				if e.team == team and not e.is_building:
					e.shield = maxf(e.shield, 35.0)
					e.shield_t = 7.0
			w.fx.ring_burst(pos, 6.0, Color("ffe08a"), 0.7)
			w.fx.cue("pulse", center(), team)
		"siege":
			toggle_siege()
		"barrage":
			var foes: Array = w.foes_in(pos, 11.0, team)
			if foes.is_empty():
				return false
			for i in 6:
				var t: Entity = foes[i % foes.size()]
				w.rocket(self, t, 0.08 * i)
		"cold":
			var at := w.crowd_at(pos, 10.0, 3.0, team)
			if at == Vector2.INF:
				return false
			face(at)
			w.splash_hit(at, 3.0, 3.0 * st.dmg, self)
			for e in w.near(at, 3.0, 1 - team):
				if not e.is_building and e.type != "boss":
					e.slow_t = maxf(e.slow_t, 4.0)
			w.fx.ring_burst(at, 3.2, Color("a8e8ff"), 0.8)
			w.fx.cue("cold", Vector3(at.x, 0.4, at.y), team)
		"rousing":
			for e in w.near(pos, 8.0, team):
				if not e.is_building and not e.is_worker():
					e.drive_t = maxf(e.drive_t, 5.5 + 0.5 * Run.hero_level())
			w.fx.ring_burst(pos, 8.0, Color("ffb03a"), 0.8)
			w.fx.cue("rousing", center(), team)
		"volley":
			var foes: Array = w.foes_in(pos, 11.0, team).filter(func(e): return can_hit(e))
			if foes.is_empty():
				return false
			foes.sort_custom(func(a, b): return int(a.is_building) * 100.0 + a.pos.distance_to(pos) < int(b.is_building) * 100.0 + b.pos.distance_to(pos))
			for i in 5 + Run.hero_level():
				w.homing("dagger", center(), team, foes[i % foes.size()], 3.0 * st.dmg, self, 0.05 * i)
		"storm":
			var struck := []
			for i in 5:
				var at := w.crowd_at(pos, 11.0, 2.0, team, struck)
				if at == Vector2.INF:
					break
				struck.append(at)
				w.strike(at, 2.0, 0.35 + 0.22 * i, 3.0 * st.dmg, team, self)
			if struck.is_empty():
				return false
			face(struck[0])
			w.fx.cue("storm", center(), team)
	ability_cd = DB.ABILITIES[ability].cd * pow(0.8, Run.count(team, "capacitor"))
	if look and look.kit.has("cast"):
		cd = maxf(cd, 0.5)
		cast()
	Sfx.ability(self)
	return true


func toggle_siege() -> void:
	sieged = not sieged
	target = null
	cd = maxf(cd, 0.8)
	if parts.has("Struts"):
		parts.Struts.visible = sieged


# ------------------------------------------------------------------- movement
func face(p: Vector2) -> void:
	var v := p - pos
	if v.length_squared() > 0.001:
		aim = atan2(-v.x, -v.y)
		if not (parts.has("Turret") and moving):
			if not sieged:
				facing = aim


var breach: Variant = null       # the piece of wall that an orc has to get through
var breach_t := 0.0


## Knocks on the wall. Any piece within reach will do, so that a crowd doesn't queue at one.
func _break_in(dt: float) -> void:
	breach_t += dt
	if breach_t > 6.0:               # maybe there is another way by now
		breach_t = 0.0
		breach = null
		path_goal = Vector2.INF
		return
	var t: Entity = breach
	for e in w.near(pos, attack_range() + 2.0, DB.PLAYER):
		if e.is_building and e.d.has("wall") and dist_to(e) < dist_to(t):
			t = e
	if dist_to(t) <= attack_range() and can_hit(t):
		face(t.pos)
		if cd <= 0:
			cd = maxf(cd, -dt) + st.rate / haste()
			recoil = 1.0
			w.attack(self, t)
	else:
		step_to(breach.pos, attack_range() + radius + breach.radius - 0.1, dt)


## Walks towards goal. Returns true once within `stop` of it (or as near as it can get).
func step_to(goal: Vector2, stop: float, dt: float) -> bool:
	var dist := pos.distance_to(goal)
	if dist <= stop:
		return true
	var spd := speed()
	if spd <= 0:
		return false
	if breach != null and not Entity.ok(breach):
		breach = null
		path_goal = Vector2.INF
	if breach != null and goal != breach.pos:
		_break_in(dt)
		return false
	var next := goal
	if not air:
		if path_goal == Vector2.INF or (path_goal.distance_to(goal) > maxf(1.0, dist * 0.15) and repath_t <= 0):
			if w.take_path_budget():
				if team == DB.ENEMY and w.walls > 0 and breach == null and not is_worker():
					breach = w.wall_between(pos, goal)
					if breach != null and st.dmg <= 0:      # it can't knock: it goes back to where it came from
						breach = null
						if orders.size() > 1:
							orders.pop_front()
							return false
				path = w.find_path(pos, goal, team)
				path_i = 0
				path_goal = goal
				repath_t = 0.4 + randf() * 0.2
			elif path_goal == Vector2.INF:
				return false     # no path yet; otherwise keep to the old one
		while path_i < path.size() and pos.distance_to(path[path_i]) < (0.3 if path_i < path.size() - 1 else 0.1):
			path_i += 1
		if path_i >= path.size():
			if repath_t <= -1.0:
				path_goal = Vector2.INF
			return order_kind() in ["move", "amove", "flee"]
		next = path[path_i]
	var v := next - pos
	var step := minf(spd * dt, v.length())
	var dir := v.normalized()
	moving = true
	facing = atan2(-dir.x, -dir.y)
	aim = facing
	_shift(dir * step)
	# a long way to go: the next steps are the same, without thinking
	if v.length() > step * 6.0 and dist - stop > step * 6.0 and (air or not w.solid(pos + dir * step * 3.0, team)):
		stride = dir * step
	# stuck: repath, or give up when already close
	stuck_t += dt * (4.0 if stride != Vector2.ZERO else 1.0)
	if stuck_t > 0.9:
		if pos.distance_to(stuck_pos) < 0.35:
			if dist < 7.0 and order_kind() in ["move", "amove", "flee"]:
				return true
			path_goal = Vector2.INF
		stuck_t = 0.0
		stuck_pos = pos
	return false


func _shift(v: Vector2) -> void:
	var to := pos + v
	if air:
		pos = to.clamp(Vector2(2, 2), Vector2(World.SIZE - 2, World.SIZE - 2))
	elif not w.solid(to, team) or w.solid(pos, team):
		pos = to
	elif not w.solid(Vector2(to.x, pos.y), team):
		pos.x = to.x
	elif not w.solid(Vector2(pos.x, to.y), team):
		pos.y = to.y


func _separate() -> void:
	if not air and w.solid(pos, team):
		pos = pos.move_toward(w.nearest_free(pos, team), 0.25)
		return
	if sieged or inside or (order_kind() == "gather" and not in_line):
		return
	# every other step is enough, and less while standing
	if w.step < _room_at:
		return
	if _room_at < 0:
		_room_at = w.step + turn % 4
		return
	var push := w.crowd_push(self)
	_room_at = w.step + (2 if moving else 4 if push != Vector2.ZERO else 8)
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
	visible = seen and not inside
	if not visible or model == null:      # its body may just have been taken by fx.gd
		return
	var p := prev.lerp(pos, Engine.get_physics_interpolation_fraction())
	var y := 0.0
	if air:
		y = AIR_HEIGHT + sin(w.time * 2.0 + float(get_instance_id() % 97)) * 0.15
	position = Vector3(p.x, y + position_lift, p.y) + jolted(delta)
	if ring:
		ring.position.y = 0.06 - position.y
	if look:
		_recolour()
		look.update(delta)
		_trail(delta)
		return
	var watchtower: Node3D = parts.get("Turret")
	model.rotation.y = lerp_angle(model.rotation.y, facing, minf(1.0, delta * 12.0))
	if watchtower:
		watchtower.rotation.y = lerp_angle(watchtower.rotation.y, aim - model.rotation.y, minf(1.0, delta * 10.0))
	_recolour()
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


## Ghosts, burning and slowed units.
func _recolour() -> void:
	var tint_ := Color.WHITE
	if summon:
		tint_ = Color(0.55, 1.0, 1.7) if team == DB.PLAYER else Color(1.7, 0.6, 1.3)
	elif burn_t > 0:
		tint_ = Color(1.2, 0.88, 0.72)
	elif slow_t > 0:
		tint_ = Color(0.92, 0.74, 0.55)      # Sticky Mud
	if tint_ != _tinted:
		_tinted = tint_
		Models.set_param(mesh_list, &"tint", tint_)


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


## Engine flames while landing or leaving, gold dust behind runners, the boss's footsteps.
func _trail(delta: float) -> void:
	_puff_t -= delta
	if _puff_t > 0:
		return
	if position_lift > 0.3:
		_puff_t = 0.09
		if look:      # floats down on the magic of the runes
			w.fx.puff(false, position + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)), Vector3(0, -2.0, 0), 0.2, 0.04, 0.6, Color("66b8ff"))
		else:
			w.fx.thrust(position, radius * 0.9)
	elif champ != "":
		_puff_t = 0.13
		w.fx.puff(false, position + Vector3(randf_range(-0.7, 0.7), 0.3, randf_range(-0.7, 0.7)), Vector3(0, 1.9, 0), 0.26, 0.04, 1.0, Choices.TRAITS[champ].color)
	elif type == "runner":
		_puff_t = 0.12
		w.fx.puff(false, position + Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.5, 0.5)), Vector3(0, 1.5, 0), 0.22, 0.04, 0.9, Color("ffc83c"))
	elif type == "boss" and look == null:
		_puff_t = 0.45
		w.fx.puff(false, position + Vector3(randf_range(-2, 2), 4.0, randf_range(-2, 2)), Vector3(0, 9, 0), 0.4, 0.1, 1.6, Color("ff6a3c"))
		if moving:
			w.fx.dust(pos + Vector2.from_angle(randf() * TAU) * 4.2, 1.5, Color("9a7a78"), 3)
