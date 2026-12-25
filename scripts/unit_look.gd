class_name UnitLook
extends RefCounted
## Decides which clip a unit with a sculpted model plays. It only reads what every copy of the game knows,
## so that guests see the same as the host: position, `moving`, `recoil` (1 at the moment of a blow or shot).

const HOLD := 0.14            # walks on for this long after the last step
const BUSY := ["attack", "fire", "hit", "siege"]

var u: Unit
var man: Look.Soldier
var kit: Look.Kit
var size := 1.0
var lean := 0.0
var yaw := 0.0
var _until := 0.0             # the clip that plays once ends here
var _was := Vector2.INF
var _speed := 0.0             # metres a second on the screen
var _walk_t := 0.0
var _shot_t := -99.0          # the last blow or shot
var _due := -99.0             # the blow of the clip that plays now
var _hurt_t := -99.0
var _sieged := false
var _tool := "pick"
var _swing := 0
var _blows := 0
var _spilt := 0.0             # a Loot runner: when it last lost a coin
var _prey: Variant = null     # who it is after, as far as anybody can tell
var _prey_t := 0.0
var _shout_t := 0.0
var _casts := 0
var _dip := 0.0               # 0..1, how low a flyer is in its dive


func _init(unit: Unit) -> void:
	u = unit
	man = u.model
	kit = man.kit
	size = kit.scale if kit.scale > 0.0 else u.d.get("scale", 1.15)
	lean = Look.LEAN if u.radius < 0.9 else 5.0
	yaw = u.facing
	_hurt_t = u.last_hit
	_spilt = u.last_hit
	man.face(yaw, size, lean)


func update(delta: float) -> void:
	var now := Look.clock
	man.set_detail(Look.close)
	var at := Vector2(u.position.x, u.position.z)
	if _was != Vector2.INF and delta > 0.0:
		_speed = lerpf(_speed, minf(at.distance_to(_was) / delta, 12.0), minf(1.0, delta * 9.0))
	_was = at
	_walk_t = HOLD if u.moving else _walk_t - delta
	var walking := _walk_t > 0.0 and u.position_lift < 0.2
	yaw = lerp_angle(yaw, u.facing if u.moving else u.aim, minf(1.0, delta * (4.0 if u.sieged else 12.0)))
	if u.air:
		u.bank = lerpf(u.bank, clampf(angle_difference(yaw, u.facing) * 0.8, -0.45, 0.45), minf(1.0, delta * 6.0))
	man.face(yaw, size, lean, u.bank if u.air else 0.0)
	_look_up(delta, walking)
	if kit.has("charge") or kit.has("dive"):
		_hunt(delta, walking)
	if u.type == "runner" and u.last_hit > _spilt + 0.25:
		_spilt = u.last_hit
		Coins.spill(u.w, u.center() + Vector3(0, 0.7, 0), 5, 5.0, 2.2, 0.13)
	var busy := _working()
	if u.is_worker():
		_carry(busy)
	var struck := u.recoil >= 0.99 and not busy
	u.recoil = maxf(0.0, u.recoil - delta * 6.0) if busy else 0.0
	if u.sieged != _sieged:
		_sieged = u.sieged
		if kit.has("siege"):
			_once("siege", now, 1.0 if _sieged else -1.0)
	if u.casts != _casts:
		_casts = u.casts
		if kit.has("cast"):        # the spell is out already: join the clip shortly before that
			_once("cast", now, 1.0, maxf(0.0, kit.hit("cast") - 0.18))
			_due = -99.0
			return
	var blow := "fire" if kit.has("fire") and (_sieged or _blows % 3 == 1 and Entity.ok(_prey) and _prey.is_building) else "stomp" if kit.has("stomp") and _blows % 3 == 2 else "attack"
	if kit.has(blow):
		if struck:
			blow = man.playing if _due > 0.0 and absf(_due - now) <= 0.13 else blow
			_shot_t = now
			_blows += 1
			if blow == "fire" and u.type == "tusker":
				_lob()
			if absf(_due - now) > 0.13:          # nobody saw it coming: join the clip at the blow
				_strike(blow, now, kit.hit(blow))
			_due = -99.0
		elif not busy and not (man.playing == "cast" and now < _until) and (now >= _until and man.playing != blow or man.playing in ["idle", "walk", "hop", "charge", "hit"]):
			var left := _next_blow(now)
			if left <= kit.hit(blow):
				_strike(blow, now, kit.hit(blow) - left)
				_due = now + left
	if now < _until and not (walking and (man.playing == "hit" or now > _shot_t + 0.25 and _due < now)):
		return
	if u.last_hit > _hurt_t:
		_hurt_t = u.last_hit + 0.9
		if not walking and not busy and kit.has("hit") and man.playing == "idle":
			_once("hit", now)
			return
	if busy and kit.has("work"):
		_play("chop" if _tool == "axe" and kit.has("chop") else "work", now, 1.0)
		_chips(now)
	elif _dip > 0.25 and kit.has("dive"):
		_play("dive", now, 1.0)
	elif walking and kit.has("walk"):
		var rate := clampf(_speed / (kit.stride * size), 0.35, 2.4)
		var gait := _gait(now)
		if gait == "charge" or gait == "hop":
			rate = clampf(_speed / u.st.speed, 0.6, 1.5)
		_play(gait, now, rate)
		man.pace(rate, now)
	elif _sieged and kit.has("siege"):
		if man.playing in ["walk", "idle"]:
			man.play("siege", now, 1.0, 9.0)      # still stands on its legs
	else:
		_play("idle", now, 1.0)
		if u.air:
			man.pace(1.25 if u.moving else 1.0, now)


## Walking, or a livelier way to get there: loaded, storming, or just a goblin in a good mood.
func _gait(now: float) -> String:
	if u.cargo > 0 and kit.has("carry"):
		return "carry"
	if kit.has("charge") and (u.drive_t > 0.0 or _speed > u.st.speed * 1.12 or _near_prey(7.5)):
		return "charge"
	if kit.has("hop") and sin(now * 0.8 + u.id * 2.4) > 0.35:
		return "hop"
	return "walk"


## Tuskers put their heads down for the last stretch and bellow when they stand and see somebody; vultures swoop.
func _hunt(delta: float, walking: bool) -> void:
	_prey_t -= delta
	if _prey_t <= 0.0:
		_prey_t = 0.3
		_prey = null
		if not u.w.puppet:
			var told: Variant = u.orders[0].get("t") if u.order_kind() == "attack" else null
			_prey = told if Entity.ok(told) else u.target if Entity.ok(u.target) else null
		if u.w.puppet and u.seen:
			var best := 9.0
			for e in u.w.near(u.pos, 9.0, 1 - u.team):
				if not e.dead and e.seen and u.dist_to(e) < best:
					best = u.dist_to(e)
					_prey = e
	if u.air:
		var low := walking and _near_prey(9.0) and u.dist_to(_prey) > u.attack_range() + 0.4
		_dip = move_toward(_dip, 1.0 if low else 0.0, delta * (1.6 if low else 1.1))
		u.position.y -= 1.5 * smoothstep(0.0, 1.0, _dip)
	elif kit.has("shout"):
		_shout_t -= delta
		if _shout_t < 0.0 and not walking and man.playing == "idle" and not _near_prey(1.5) and u.seen and u.w.near(u.pos, 13.0, 1 - u.team).size() > 0:
			_shout_t = Look.dice.randf_range(9.0, 14.0)
			_once("shout", Look.clock)
			Sfx.at("charge_beast", u.pos)


func _near_prey(far: float) -> bool:
	return Entity.ok(_prey) and u.dist_to(_prey) < far


## The catapult on its back throws a stone at the wall in front of it. The damage is the blow's.
func _lob() -> void:
	if not u.w.fx.enabled or not Entity.ok(_prey) or not u.seen:
		return
	var from := u.position + man.basis * kit.point("fire", Vector3(0, 4, 1))
	var to: Vector3 = _prey.center() + Vector3(0, 0.4, 0)
	var m := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.34
	ball.height = 0.6
	ball.radial_segments = 7
	ball.rings = 3
	m.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("7d7268")
	m.material_override = mat
	u.w.add_child(m)
	m.position = from
	var w := u.w
	var tw := m.create_tween()
	tw.tween_method(func(k: float):
		m.position = from.lerp(to, k) + Vector3.UP * 8.0 * k * (1.0 - k)
		m.rotation = Vector3(9, 4, 0) * k, 0.0, 1.0, 0.45)
	tw.tween_callback(func():
		w.fx.dust(Vector2(to.x, to.z), 0.9, Color("a8937c"), 6)
		Sfx.at("rock_hit", Vector2(to.x, to.z))
		m.queue_free())


func _play(what: String, now: float, speed: float) -> void:
	if man.playing != what and kit.has(what):
		# everybody out of step
		man.play(what, now, speed, float(u.id % 17) / 17.0 * kit.length(what) / speed if not what in ["work", "chop"] else 0.0)


func _once(what: String, now: float, speed := 1.0, since := 0.0) -> void:
	man.play(what, now, speed, since)
	_until = now + kit.length(what) / absf(speed) - since


## The clip fits between two blows, however fast they fall.
func _strike(what: String, now: float, since: float) -> void:
	var speed := maxf(1.0, kit.length(what) / maxf(0.15, _rate()))
	_once(what, now, speed, since / speed)


func _rate() -> float:
	return u.st.rate / ((1.6 if u.drive_t > 0 else 1.0) * u.haste())


## Seconds until the next blow, as far as anybody can tell.
func _next_blow(now: float) -> float:
	if u.w.puppet:          # guests know the last one and the rhythm
		if u.moving or now - _shot_t > _rate() * 1.2:
			return 99.0
		return maxf(0.0, _shot_t + _rate() - now)
	if not Entity.ok(u.target) or u.target.inside:
		return 99.0
	var gap: float = u.dist_to(u.target) - u.attack_range()
	if gap <= 0.02:
		return maxf(u.cd, 0.02) if u.cd > 0.0 or not u.moving else 0.02
	if u.moving and u.d.proj == "melee" and gap < 1.5:       # raises the weapon while it runs in
		return maxf(u.cd, gap / maxf(1.0, _speed) + 0.03)
	return 99.0


func _working() -> bool:
	if not u.is_worker() or u.moving:
		return false
	if u.w.puppet:
		return u.working
	var k := u.order_kind()
	return k == "gather" and u.mine_t > 0.0 or k == "build" and Entity.ok(u.orders[0].b) and u.dist_to(u.orders[0].b) <= 0.9


## Gold in the basket or logs on the back, and the right tool in hand.
func _carry(busy: bool) -> void:
	if busy and not man.playing in ["work", "chop"]:
		_tool = "axe" if _by_tree() and u.order_kind() != "build" else "pick"
	var out := ["pick" if _tool == "axe" else "axe"]
	if u.cargo <= 0 or u.cargo_kind != "gold":
		out.append("gold")
	if u.cargo <= 0 or u.cargo_kind != "wood":
		out.append("wood")
	man.hide_groups(out)


## Is there wood to cut here? Guests are not told what a worker works on.
func _by_tree() -> bool:
	for n in u.w.nodes:
		if n.kind == "wood" and n.pos.distance_squared_to(u.pos) < 5.0:
			return true
	return false


func _chips(now: float) -> void:
	var len_ := kit.length(man.playing)
	var n := floori((now - man.clip.z - kit.info.get("hit", {}).get(man.playing, len_ * 0.56)) / len_)
	if n == _swing:
		return
	_swing = n
	var to := Vector3(-sin(yaw), 0, -cos(yaw))
	for i in 3:
		u.w.fx.puff(false, u.position + to * 1.0 + Vector3(0, 0.6, 0), Vector3(randf_range(-2, 2), randf_range(2, 4), randf_range(-1, 2)), 0.08, 0.03, 0.45, Color("e0b070") if _tool == "axe" else Color("ffd98a"), 12.0, 0.5)


## Men turn their heads towards the camera a little, so that faces are seen.
func _look_up(delta: float, walking: bool) -> void:
	if kit.turns or not kit.has("walk") or u.radius >= 0.9:
		return
	var to := clampf(angle_difference(yaw, PI), -1.9, 1.9)       # PI: straight at the camera
	to = clampf(to, -0.6, 0.6) * (0.4 if walking else 1.0) * (1.0 if absf(to) < 1.8 else 0.4)
	man.turn(lerpf(man._turn, to, minf(1.0, delta * 5.0)))
