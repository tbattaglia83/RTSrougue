class_name BossLook
extends UnitLook
## The Walking Stronghold for the eye: its clips fall on the beat of the rules in boss.gd, the ground shakes
## when a foot lands, its bows send what the warning marks promise, and it wears out as its health goes.
## Only reads what guests know too: health, shell_t, act / act_at, and the warnings (see `warned`).

const FLIGHT := 0.75               # seconds a stake is in the air
const WEAR := {"2": 0.66, "3": 0.33}     # health at which it looks worse
const HEAVY := ["stomp", "fire", "roar"]
const EARTH := Color("b39a78")

var b: Boss
var gate: Node3D                   # hoardings round the platform
var stage := "1"
var _acted := -1.0
var _shut := 0.0
var _low := 0.0
var _beat := 0.0                   # where the clip of the gait was at the last look
var _gait_was := ""
var _marks: Array = []             # warnings: {p, r, t}
var _bow := 0
var _burn_t := 0.0
var _dust_t := 0.0


func _init(unit: Unit) -> void:
	super(unit)
	b = unit as Boss


func update(delta: float) -> void:
	var now := Look.clock
	man.set_detail(true)
	var at := Vector2(u.position.x, u.position.z)
	if _was != Vector2.INF and delta > 0.0:
		_speed = lerpf(_speed, minf(at.distance_to(_was) / delta, 20.0), minf(1.0, delta * 6.0))
	_was = at
	_walk_t = HOLD if u.moving else _walk_t - delta
	yaw = lerp_angle(yaw, u.facing, minf(1.0, delta * (7.0 if _speed > 6.0 else 2.2)))
	man.face(yaw, size, 5.0)
	u.recoil = 0.0
	_wear()
	_act(now)
	var shut := b.shell_t > 0.0
	if now >= _until:
		if shut:
			_go("guard", now, 1.0)
		elif _walk_t > 0.0:
			var fast := _speed > 6.0
			var way := "charge" if fast else "limp" if stage == "3" else "walk"
			_go(way, now, clampf(_speed / (kit.stride * size), 0.4, 1.7 if fast else 1.5))
		else:
			_go("idle", now, 1.0)
	_gates(delta, shut)
	_steps(now)
	_warnings()
	_burn(delta)


func _go(what: String, now: float, rate: float) -> void:
	if man.playing != what:
		man.play(what, now, rate)
	else:
		man.pace(rate, now)


## A new blow: the clip starts so that its hit falls on the moment the rules have set.
func _act(now: float) -> void:
	if b.act == "" or is_equal_approx(b.act_at, _acted) or b.w.time < b.act_at:
		return
	_acted = b.act_at
	var late := b.w.time - b.act_at
	if late > 1.0 or not kit.has(b.act):
		return
	man.play(b.act, now, 1.0, late)
	_until = now - late + kit.length(b.act) * (0.72 if b.act == "roar" else 0.85)
	if b.act == "roar":
		Sfx.at("war_shout", b.pos)


# ---------------------------------------------------------------- feet
func _steps(now: float) -> void:
	var what := man.playing
	var lands: Array = kit.info.get("steps", {}).get(what, [])
	if lands.is_empty():
		_gait_was = what
		return
	var len_ := kit.length(what)
	var t := fposmod((now - man.clip.z) * man.clip.w / Look.FPS, len_)
	if _gait_was == what and t != _beat:
		for s in lands:
			if (s[0] > _beat and s[0] <= t) if t > _beat else (s[0] > _beat or s[0] <= t):
				var p := u.position + man.basis * Vector3(s[1], 0, s[2])
				_foot(Vector2(p.x, p.z), what == "charge")
	_gait_was = what
	_beat = t


func _foot(p: Vector2, hard: bool) -> void:
	u.w.fx.dust(p, 1.5 if hard else 1.0, EARTH, 7 if hard else 5)
	quake(p, 0.5 if hard else 0.24)
	Sfx.at("step_giant", p)


## The camera feels it, less far away.
func quake(p: Vector2, power: float) -> void:
	tremble(u.w, p, power)


static func tremble(w: World, p: Vector2, power: float) -> void:
	if w.fx.has_method(&"quake"):
		w.fx.call(&"quake", p, power)
		return
	var c: Variant = w.get_parent().get("controls") if w.get_parent() else null
	if c is Controls:
		c.shake = maxf(c.shake, power * clampf(1.3 - p.distance_to(Sfx.listener) / (Sfx.zoom * 0.75), 0.0, 1.0))


# ------------------------------------------------------------- what the warnings promise
## Called with every mark on the ground, on all machines. The size tells what is coming.
func warned(p: Vector2, r: float, sec: float) -> void:
	if not u.w.fx.enabled:
		return
	_marks.append({p = p, r = r, t = u.w.time + sec, sent = false})


func _warnings() -> void:
	var now := u.w.time
	for i in range(_marks.size() - 1, -1, -1):
		var m: Dictionary = _marks[i]
		if m.r == Boss.SPIT and not m.sent and now >= m.t - FLIGHT:
			m.sent = true
			_loose(m.p, maxf(0.1, m.t - now))
		if now < m.t:
			continue
		_marks.remove_at(i)
		match m.r:
			Boss.SPIT:
				u.w.fx.dust(m.p, 1.1, EARTH, 5)
				quake(m.p, 0.12)
			Boss.LINE:
				_burst_up(m.p)
			Boss.SLAM:
				for k in 9:                   # round the feet and out to the rim, thin enough to see through
					u.w.fx.dust(m.p + Vector2.from_angle(TAU * k / 9.0) * m.r * (0.55 if k % 2 else 0.85), 1.5, EARTH, 4)
				u.w.fx._splat(m.p, m.r * 0.5, Color("2b1d14"), 7.0)
				quake(m.p, 1.3)


## A stake leaves one of the two bows, and stays in the ground for a while.
func _loose(to: Vector2, sec: float) -> void:
	_bow = 1 - _bow
	var from := u.position + man.basis * Vector3(2.45 if _bow else -2.45, 9.5, -3.6)
	var end := Vector3(to.x, 0.55, to.y)
	var s := _stake(1.15)
	var fly := func(k: float):
		var arc := Vector3.UP * 2.6
		var way := (end - from) + arc * 4.0 * (1.0 - 2.0 * k)
		s.look_at_from_position(from.lerp(end, k) + arc * 4.0 * k * (1.0 - k), from.lerp(end, k) + arc * 4.0 * k * (1.0 - k) + way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)
		s.scale = Vector3.ONE * 1.15
	fly.call(0.0)
	u.w.fx.puff(true, from, Vector3(0, 1, 0), 0.3, 0.9, 0.7, Color(0.75, 0.68, 0.58, 0.5))
	var tw := s.create_tween()
	tw.tween_method(fly, 0.0, 1.0, sec)
	tw.tween_interval(3.0)
	tw.tween_property(s, "position:y", -1.6, 0.8)
	tw.tween_callback(s.queue_free)


## Stakes shoot out of the ground, one group after the other.
func _burst_up(p: Vector2) -> void:
	u.w.fx.dust(p, 1.2, EARTH, 6)
	quake(p, 0.2)
	for i in 3:
		var a := TAU * i / 3.0 + p.x
		var s := _stake(0.9 + 0.3 * Look.dice.randf())
		var q := p + Vector2.from_angle(a) * 0.6
		var way := Vector3(cos(a) * 0.4, 1.0, sin(a) * 0.4)
		s.look_at_from_position(Vector3(q.x, -1.6, q.y), Vector3(q.x, -1.6, q.y) + way, Vector3.RIGHT)
		s.scale = Vector3.ONE * (1.0 + 0.4 * Look.dice.randf())
		var tw := s.create_tween()
		tw.tween_property(s, "position:y", 0.75, 0.09).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.1)
		tw.tween_property(s, "position:y", -1.8, 0.6).set_ease(Tween.EASE_IN)
		tw.tween_callback(s.queue_free)


func _stake(k: float) -> Node3D:
	var m := Look.Soldier.new(Look.kit("boss_bolt"))
	m.scale = Vector3.ONE * k
	u.w.add_child(m)
	return m


# ----------------------------------------------------------------- gates and wear
func _gates(delta: float, up: bool) -> void:
	var was := _shut
	_shut = move_toward(_shut, 1.0 if up else 0.0, delta * (2.6 if up else 3.5))
	if gate == null:
		if _shut <= 0.0:
			return
		gate = Look.Soldier.new(Look.kit("boss_gate"))
		man.add_child(gate)
	gate.visible = _shut > 0.0
	_low = move_toward(_low, 1.0 if man.playing == "guard" else 0.0, delta * 3.0)
	gate.position = Vector3(0, 7.0 - 1.05 * _low, 0)       # the edge of the platform, which sinks when the beast kneels
	if _shut == was:
		return
	gate.scale = Vector3(lerpf(0.94, 1.0, _shut), maxf(0.01, _shut * (1.0 + 0.35 * sin(_shut * PI))), lerpf(0.94, 1.0, _shut))
	if _shut == 1.0:
		Sfx.at("slam", b.pos)
		quake(b.pos, 0.7)


func _wear() -> void:
	var share := u.hp / u.max_hp
	var s := "3" if share < WEAR["3"] else "2" if share < WEAR["2"] else "1"
	if s <= stage:
		return
	stage = s
	man.wear(s)
	var fx := u.w.fx
	for i in 26:
		var p := _roof() if i % 2 or s == "2" else u.position + man.basis * Vector3(4.0 * (1 if i % 4 else -1), 7.5, Look.dice.randf_range(-4, 4))
		var v := Vector3(Look.dice.randf_range(-6, 6), Look.dice.randf_range(3, 8), Look.dice.randf_range(-6, 6))
		fx.puff(true, p, v, 0.3, 0.18, 1.3, Color("5a3a22") if i % 3 else Color("a3241a"), 15.0, 0.7)
	fx.burst(u.position + man.basis * Vector3(0, 11, 1), Color("ff8a3c"), 3.2, 18)
	Sfx.at("collapse", b.pos)
	quake(b.pos, 0.9)


## A place on the great tent.
func _roof() -> Vector3:
	var v := Vector2.from_angle(Look.dice.randf() * TAU) * Look.dice.randf_range(0.8, 2.5)
	return u.position + man.basis * Vector3(v.x, 13.2 - v.length() * 0.95 - (1.0 if man.playing == "guard" else 0.0), 1.15 + v.y)


func _burn(delta: float) -> void:
	if stage == "1":
		return
	_burn_t -= delta
	if _burn_t > 0.0:
		return
	_burn_t = 0.045 if stage == "2" else 0.035
	var fx := u.w.fx
	var d := Look.dice
	fx.puff(false, _roof(), Vector3(0.3, 2.6, 0), d.randf_range(0.6, 1.0), 0.12, 0.6, Color("ff7a2a").lerp(Color("ffb04a"), d.randf()))
	if d.randf() < 0.4:
		fx.puff(true, _roof() + Vector3(0, 0.8, 0), Vector3(1.3, 3.2, 0.2), 0.5, 1.7, 2.0, Color(0.14, 0.12, 0.12, 0.42))
	if stage == "3" and d.randf() < 0.35:
		var p := u.position + man.basis * Vector3(3.6 if d.randf() < 0.5 else -3.6, 7.2, d.randf_range(-4, 4))
		fx.puff(false, p, Vector3(0, 2.2, 0), 0.6, 0.1, 0.5, Color("ff8a3c"))


# ---------------------------------------------------------------- the end
## The clip is played by Fx; this is everything that goes with it.
func fall() -> void:
	var w := u.w
	if not w.fx.enabled:
		return
	if gate:
		gate.queue_free()
		gate = null
	var at := b.pos
	var frame := man.basis
	var from := u.position
	var here := func(p: Vector3) -> Vector3: return from + frame * p
	var tw := w.create_tween()
	var thud := func(p: Vector3, r: float, power: float):
		var q: Vector3 = here.call(p)
		w.fx.dust(Vector2(q.x, q.z), r, EARTH, 12)
		tremble(w, Vector2(q.x, q.z), power)
		Sfx.at("slam", Vector2(q.x, q.z))
	var len_ := kit.length("death")
	tw.tween_interval(len_ * 0.33)
	tw.tween_callback(thud.bind(Vector3(0, 0, -4), 3.0, 1.0))                # the front knees
	tw.tween_interval(len_ * 0.25)
	tw.tween_callback(thud.bind(Vector3(-1, 0, -9.5), 1.3, 0.5))             # the warlord
	tw.tween_interval(len_ * 0.06)
	tw.tween_callback(func():                                                # the belly, and the whole fort on it
		thud.call(Vector3.ZERO, 5.0, 1.8)
		Sfx.at("collapse", at)
		Sfx.play("coins", 5.0)
		w.fx.burst(here.call(Vector3(0, 6, 1)), Color("ff9a4a"), 3.6, 24))
	for i in 34:                                                             # what he had taken from everybody
		tw.tween_callback(func():
			Coins.spill(w, here.call(Vector3(Look.dice.randf_range(-3, 3), Look.dice.randf_range(6, 9), Look.dice.randf_range(-3, 4))), 11, 9.0, 8.5, 0.2, 3.5))
		tw.tween_interval(0.07)
