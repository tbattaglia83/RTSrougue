class_name Boss
extends Unit
## Final boss. Walks to the player's Keep through anything, slower while an army is in its face.
## Every big attack is marked on the ground first. At 66% and 33% health it closes its shell
## and can't be hurt until its drums are dead or hatched, then starts the next phase:
## 1 slams, spit and brood; 2 adds ripping lines; 3 adds charges and a sweep of lines.

const POD_TIME := 16.0
const RED := Color("ff3b4e")
const HOT := Color("ffb060")
# how wide the marks are; boss_look.gd knows by that what is coming
const SPIT := 2.6
const LINE := 2.0
const CHARGE := 4.2
const SLAM := 8.5
const ACTS := ["", "stomp", "fire", "roar"]     # clips

var stage_no := 1
var attack_t := 4.0
var brood_t := 0.0
var trample_t := 0.0
var drive_wait := 0.0
var plant_t := 0.0        # stands still while winding up
var pending: Array = []   # {t, p, r, dmg, air, kind, once} attacks about to land
var drums: Array = []
var shell_t := 0.0        # above 0: shell closed, can't be hurt
var charge := {}          # {wait, to} while charging
var act := ""             # the clip of its last big move, and when that starts (world time)
var act_at := -9.0
var last_attack := ""
var dealt := {}           # damage done by each attack, for tests/boss_test.gd
var _flash_gap := 0.0
var _crouch := 0.0


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	super(world, team_, type_, at)
	model.scale = Vector3.ONE
	height = 8.0
	if look:
		look = BossLook.new(self)
	refresh_stats()


## Own copy of the stats: with its shell closed it counts as harmless, so guns pick the drums.
func refresh_stats() -> void:
	var frac := hp / max_hp
	super()
	st = st.duplicate()
	max_hp = st.hp
	hp = max_hp * frac
	if shell_t > 0:
		st.dmg = 0.0


func power() -> float:
	return w.stats[team][type].dmg


func give(_o: Dictionary, _queue := false) -> void:
	pass


func alert(_from: Entity) -> void:
	pass


func tick(dt: float) -> void:
	prev = pos
	moving = false
	base_tick(dt)
	if dead:
		return
	attack_t -= dt
	brood_t -= dt
	plant_t -= dt
	_land_attacks(dt)
	var keep := w.main_core()
	if keep == null:
		return
	_trample(dt)
	_drive_brood(dt, keep)
	if shell_t > 0:
		_tick_shell(dt)
		return
	if not charge.is_empty():
		_tick_charge(dt)
		return
	if stage_no < 3 and hp < max_hp * (0.66 if stage_no == 1 else 0.33):
		_close_shell()
		return
	if plant_t <= 0 and dist_to(keep) > 1.5:
		var held := w.foes_in(pos, 11.0, team).filter(func(e): return not e.is_building).size() >= 4
		var dir := (keep.pos - pos).normalized()
		pos += dir * st.speed * (1.0 + 0.2 * (stage_no - 1)) * ([0, 0.1, 0.15, 0.2][stage_no] if held else 1.0) * dt
		moving = true
		facing = atan2(-dir.x, -dir.y)
	if attack_t <= 0:
		attack_t = [0, 4.0, 3.6, 3.2][stage_no]
		_attack(keep)


# ------------------------------------------------------------------- attacks
func _attack(keep: Entity) -> void:
	var foes := w.foes_in(pos, 22.0, team)
	if foes.is_empty():
		_brood()
		return
	var odds := {spit = 3.0, brood = 1.5}
	if foes.filter(func(e): return dist_to(e) < 5.0 and not e.air).size() >= 3:
		odds.slam = 3.0
	if stage_no >= 2:
		odds.line = 3.0
	if stage_no == 3:
		odds.charge = 2.5
	odds.erase(last_attack)
	if brood_t > 0:
		odds.erase("brood")
	var pick := "spit"
	var r := randf() * float(odds.values().reduce(func(a, b): return a + b, 0.0))
	for k in odds:
		r -= odds[k]
		if r <= 0:
			pick = k
			break
	last_attack = pick
	recoil = 1.0
	match pick:
		"slam":
			plant_t = 2.3
			_mark("slam", pos, SLAM, 2.2, 1.0, false)
			_show("stomp", 2.2)
			Sfx.at("roar_boss", pos)
		"spit":
			# more shots at a bigger army, so a small one isn't wiped out at once
			for i in clampi(foes.size() / 3, 4, 5 + 3 * stage_no):
				var t: Entity = foes.pick_random()
				_mark("spit", t.pos + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)), SPIT, 1.5 + i * 0.09, 0.75, true)
			_show("fire", 1.4)
			Sfx.at("catapult", pos)
		"line":
			_lines(foes, keep)
		"charge":
			_start_charge(foes, keep)
		"brood":
			_brood()


func _mark(kind: String, p: Vector2, r: float, t: float, mult: float, hits_air: bool, once := {}) -> void:
	w.fx.telegraph(p, r, t)
	if look:
		look.warned(p, r, t)
	pending.append({t = t, p = p, r = r, dmg = power() * mult, air = hits_air, kind = kind, once = once})


## Plays a clip so that its blow falls `sec` from now.
func _show(clip: String, sec: float) -> void:
	act = clip
	act_at = w.time + maxf(0.0, sec - {stomp = 1.36, fire = 1.4, roar = 0.0}[clip])


func _land_attacks(dt: float) -> void:
	for i in range(pending.size() - 1, -1, -1):
		pending[i].t -= dt
		if pending[i].t > 0:
			continue
		var a: Dictionary = pending[i]
		pending.remove_at(i)
		w.fx.burst(Vector3(a.p.x, 0.5, a.p.y), HOT, a.r * 0.8, 16 if a.r > 2.5 else 6)
		w.fx.ring_burst(a.p, a.r, HOT)
		Sfx.at("rock_hit" if a.kind == "spit" else "slam", a.p)
		for e in w.near(a.p, a.r):
			# `once` is shared by the circles of one line, so that overlaps don't hit twice
			if e.team == team or e.dead or (e.air and not a.air) or a.once.has(e):
				continue
			if a.kind in ["line", "charge"]:
				a.once[e] = true
			var before: float = e.hp + e.shield
			w.hit(e, a.dmg * (1.0 if e.pos.distance_to(a.p) - e.radius < a.r * 0.5 else 0.6), self)
			dealt[a.kind] = dealt.get(a.kind, 0.0) + before - maxf(0.0, e.hp) - e.shield


## Spikes rip along a line towards the crowd or the Keep. The last phase sweeps five lines round.
func _lines(foes: Array, keep: Entity) -> void:
	var at: Entity = keep if pos.distance_to(keep.pos) < 24.0 and randf() < 0.4 else foes.pick_random()
	var a := (at.pos - pos).angle()
	plant_t = 1.5
	var n := 5 if stage_no == 3 else 1
	var turn := 0.42 * (1.0 if randf() < 0.5 else -1.0)
	for k in n:
		var dir := Vector2.from_angle(a + (k - (n - 1) * 0.5) * turn)
		var once := {}
		for i in 9:
			_mark("line", pos + dir * (radius + 1.5 + i * 2.4), LINE, 1.6 + k * 0.45 + i * 0.06, 0.9, false, once)
	_show("stomp", 1.6)
	Sfx.at("roar_boss", pos)


func _start_charge(foes: Array, keep: Entity) -> void:
	var to: Entity = keep if dist_to(keep) > 7.0 else foes.pick_random()
	var gap := pos.distance_to(to.pos) - to.radius - radius + (-1.5 if to.is_building else 4.0)   # stops short of a building, runs through an army
	var end := (pos + (to.pos - pos).normalized() * clampf(gap, 0.0, 18.0)).clamp(Vector2(7, 7), Vector2(World.SIZE - 7, World.SIZE - 7))
	var l := pos.distance_to(end)
	if l < 5.0:
		_lines(foes, keep)
		return
	var once := {}
	var n := ceili(l / 3.5)
	for i in n + 1:
		_mark("charge", pos.lerp(end, float(i) / n), CHARGE, 1.9 + l / 17.0 * i / n, 1.2, false, once)
	charge = {wait = 1.9, to = end}
	_show("roar", 0.0)
	facing = atan2(pos.x - end.x, pos.y - end.y)
	Sfx.at("roar_boss", pos)


func _tick_charge(dt: float) -> void:
	charge.wait -= dt
	if charge.wait > 0:
		return
	pos = pos.move_toward(charge.to, 17.0 * dt)
	moving = true
	if pos.distance_to(charge.to) < 0.1:
		charge = {}
		plant_t = 1.2
		attack_t = maxf(attack_t, 2.2)


## Buildings under its feet get crushed.
func _trample(dt: float) -> void:
	trample_t -= dt
	if trample_t > 0:
		return
	trample_t = 0.5
	for e in w.near(pos, radius):
		if e.team != team and e.is_building:
			var before: float = e.hp
			w.hit(e, power() * 0.5, self)
			dealt["trample"] = dealt.get("trample", 0.0) + before - maxf(0.0, e.hp)


func _brood() -> void:
	if brood_t > 0:
		return
	brood_t = 11.0
	_show("roar", 0.0)
	_hatch(pos, 3 + 2 * stage_no, stage_no, 0)


func _hatch(at: Vector2, goblins: int, potters: int, tuskers: int) -> void:
	var keep := w.main_core()
	for i in goblins + potters + tuskers:
		if w.ai.army().size() > 34:
			return
		var t := "goblin" if i < goblins else ("potter" if i < goblins + potters else "tusker")
		var u := w.spawn_unit(DB.ENEMY, t, w.nearest_free(at + Vector2.from_angle(randf() * TAU) * (4.0 if at == pos else 1.0)))
		if keep:
			u.give({k = "amove", p = keep.pos})


## Hive units with nothing to do (Two in a Coat spawns, lost ones) go for the Keep too.
func _drive_brood(dt: float, keep: Entity) -> void:
	drive_wait -= dt
	if drive_wait > 0:
		return
	drive_wait = 3.0
	for u in w.ai.army():
		if u.orders.is_empty() and not Entity.ok(u.target):
			u.give({k = "amove", p = keep.pos})


# --------------------------------------------------------------- shell and drums
func _close_shell() -> void:
	shell_t = POD_TIME
	attack_t = 3.0
	refresh_stats()
	w.message.emit("The Walking Stronghold shuts its gates. Smash the War drums before help arrives!", RED)
	Sfx.play("roar_boss")
	_mark("slam", pos, SLAM, 2.2, 1.0, false)
	_show("stomp", 2.2)
	var n := 3 + stage_no - 1
	var a0 := randf() * TAU
	for i in n:
		var p := (pos + Vector2.from_angle(a0 + TAU * i / n) * 10.5).clamp(Vector2(7, 7), Vector2(World.SIZE - 7, World.SIZE - 7))
		var u := w.spawn_unit(DB.ENEMY, "drum", w.nearest_free(p))
		u.give({k = "hold"})
		drums.append(u)


func _tick_shell(dt: float) -> void:
	var beat := ceilf(shell_t) != ceilf(shell_t - dt)
	shell_t -= dt
	shield = 1e6     # soaks up everything
	shield_t = 1.0
	drums = drums.filter(func(p): return Entity.ok(p))
	for p in drums:
		louder(p)
		if beat:
			w.fx.ring_burst(p.pos, 2.4, Color("ffc27a"))
			Sfx.at("war_drum", p.pos)
	if drums.is_empty() or shell_t <= 0:
		_open_shell()
	elif attack_t <= 0:
		attack_t = 4.0
		var foes := w.foes_in(pos, 22.0, team)
		if not foes.is_empty():
			for i in 6:
				var t: Entity = foes.pick_random()
				_mark("spit", t.pos + Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)), SPIT, 1.5 + i * 0.12, 0.75, true)


## A drum swells the longer it is beaten.
func louder(p: Unit) -> void:
	var k := 1.0 - clampf(shell_t / POD_TIME, 0.0, 1.0)
	if p.look:
		p.look.size = p.look.kit.scale * (1.0 + 0.3 * k)
	else:
		p.model.scale = Vector3.ONE * p.d.scale * (1.0 + 0.7 * k)


func _open_shell() -> void:
	for p in drums:
		var at: Vector2 = p.pos
		w.kill(p, null)
		_hatch(at, 3, 1, 1)
	drums = []
	shell_t = 0.0
	shield = 0.0
	shield_t = 0.0
	stage_no += 1
	attack_t = 2.0
	_show("roar", 0.0)
	refresh_stats()
	w.message.emit("The Walking Stronghold is %s" % ("enraged" if stage_no == 2 else "desperate. It charges!"), RED)
	Sfx.play("roar_boss")


# ------------------------------------------------------------------- visuals
## A whole army shooting would keep it white all the time, so it only blinks.
func hit_flash() -> void:
	if _flash_gap <= 0 and shell_t <= 0:
		_flash_gap = 0.6
		super()


## So large a thing would be one orange lump if it burned like a goblin.
func _recolour() -> void:
	super()
	if look and _tinted != Color.WHITE:
		Models.set_param(mesh_list, &"tint", Color.WHITE.lerp(_tinted, 0.3))


func update_visual(delta: float) -> void:
	super(delta)
	_flash_gap -= delta
	if look:
		return
	walk += delta * (st.speed * 1.4 if moving else 0.0)
	var was := _crouch
	_crouch = move_toward(_crouch, 1.0 if shell_t > 0 else 0.0, delta * 1.5)
	if was != _crouch:
		Models.set_param(mesh_list, &"tint", Color.WHITE.lerp(Color("5f86b8"), _crouch))
	model.position.y = sin(w.time * 1.6) * 0.15 - _crouch * 1.6
	if parts.has("Head"):
		parts.Head.rotation.x = sin(w.time * 1.1) * 0.06 - recoil * 0.4 + _crouch * 0.5
