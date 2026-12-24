class_name Boss
extends Unit
## Final boss. Walks to the player's base through anything, with telegraphed attacks
## and a new phase at 66% and 33% health.

var stage_no := 1
var attack_t := 4.0
var rage_t := 0.0
var pending: Array = []   # {t, p, r, dmg} attacks about to land


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	super(world, team_, type_, at)
	model.scale = Vector3.ONE
	height = 8.0


func give(_o: Dictionary, _queue := false) -> void:
	pass


func alert(_from: Entity) -> void:
	pass


func tick(dt: float) -> void:
	prev = pos
	moving = false
	base_tick(dt)
	rage_t -= dt
	attack_t -= dt
	for i in range(pending.size() - 1, -1, -1):
		pending[i].t -= dt
		if pending[i].t <= 0:
			var a: Dictionary = pending[i]
			pending.remove_at(i)
			w.fx.burst(Vector3(a.p.x, 0.5, a.p.y), Color("ff5a7a"), a.r * 0.8, 16)
			w.fx.ring_burst(a.p, a.r, Color("ff5a7a"))
			w.splash_hit(a.p, a.r, a.dmg, self, a.air)
			Sfx.at("boom", a.p)
	var want := 1 if hp > max_hp * 0.66 else (2 if hp > max_hp * 0.33 else 3)
	if want > stage_no:
		stage_no = want
		_new_phase()
	var prey := _prey()
	if prey == null:
		return
	if dist_to(prey) > 1.5:
		var dir := (prey.pos - pos).normalized()
		pos += dir * st.speed * (1.0 + 0.3 * (stage_no - 1)) * (3.2 if rage_t > 0 else 1.0) * dt
		moving = true
		facing = atan2(-dir.x, -dir.y)
	if attack_t <= 0:
		attack_t = [0, 3.6, 2.9, 2.3][stage_no]
		_attack(prey)


func _prey() -> Entity:
	# goes for the Core, but turns on an army that is in its face
	return w.main_core()


func _attack(_prey_: Entity) -> void:
	recoil = 1.0
	var close := w.foes_in(pos, 7.0, team)
	var far := w.foes_in(pos, 22.0, team)
	var roll := randf()
	var dmg: float = st.dmg
	if close.size() >= 3 and roll < 0.45:
		_mark(pos, 8.5, 1.3, dmg, false)
	elif roll < 0.75 and not far.is_empty():
		for i in 4 + 3 * stage_no:
			var t: Entity = far.pick_random()
			_mark(t.pos + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)), 2.6, 1.2 + i * 0.09, dmg * 0.75, true)
		Sfx.at("spit", pos)
	elif stage_no == 3 and roll < 0.85:
		rage_t = 2.5
		Sfx.at("roar", pos)
	else:
		_brood(4 + 2 * stage_no, stage_no)


func _mark(p: Vector2, r: float, t: float, dmg: float, hits_air: bool) -> void:
	w.fx.telegraph(p, r, t)
	pending.append({t = t, p = p, r = r, dmg = dmg, air = hits_air})


func _brood(skitters: int, spitters: int) -> void:
	if w.ai.army().size() > 40:
		return
	var core := w.main_core()
	for i in skitters + spitters:
		var u := w.spawn_unit(DB.ENEMY, "skitter" if i < skitters else "spitter", w.nearest_free(pos + Vector2.from_angle(randf() * TAU) * 4.0))
		if core:
			u.give({k = "amove", p = core.pos})


func _new_phase() -> void:
	w.message.emit("The Worldhive is %s" % ("enraged" if stage_no == 2 else "desperate"), Color("ff3b4e"))
	Sfx.play("roar")
	_mark(pos, 11.0, 1.6, st.dmg, false)
	_brood(8, 2 * stage_no)
	attack_t = 2.5


func update_visual(delta: float) -> void:
	super(delta)
	walk += delta * (st.speed * 1.4 if moving else 0.0)
	model.position.y = sin(w.time * 1.6) * 0.15
	if parts.has("Head"):
		parts.Head.rotation.x = sin(w.time * 1.1) * 0.06 - recoil * 0.4
