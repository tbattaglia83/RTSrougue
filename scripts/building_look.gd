class_name BuildingLook
extends RefCounted
## Moves a building with a sculpted model: clips, weapons that aim, building sites, flight on a clod of
## earth, chimney smoke and fire when it is badly hurt. Only reads what guests know as well.

var b: Building
var man: Look.Soldier
var kit: Look.Kit
var size := 1.0
var top := 4.0                 # height of the model, in its own metres
var _site: Look.Soldier        # the scaffold while it is being built
var _clod: Look.Soldier        # what it flies on
var _runes: MeshInstance3D
var _aim := 0.0
var _shot_t := -99.0
var _due := -99.0
var _until := 0.0
var _smoke_t := 0.0
var _fire_t := 0.0
var _whole := true
var _flames: Array[Vector3] = []     # fires that always burn
var _flame_t := 0.0


func _init(building: Building) -> void:
	b = building
	man = b.model
	kit = man.kit
	size = man.scale.x
	top = kit.near.get_aabb().end.y
	_aim = Look.dice.randf() * TAU
	if b.type == "keep":
		_make_runes()
	elif Look.has("runes_" + b.type):         # stones that glow in the ground around an orc building
		var r := Look.Soldier.new(Look.kit("runes_" + b.type))
		r.face(PI, size, 0.0)
		b.add_child(r)
		r.position.y = 0.02
	for p in kit.info.get("points", {}):
		if p.begins_with("fire") and not kit.has("flame"):
			_flames.append(kit.point(p))


## The host calls this for its own shots, guests when they hear of one.
func shot() -> void:
	_shot_t = Look.clock
	if kit.has("attack") and absf(_due - _shot_t) > 0.13:
		_strike(kit.hit("attack"))
	_due = -99.0


func _strike(since: float) -> void:
	var speed := maxf(1.0, kit.length("attack") / maxf(0.15, b.st.rate / b.haste()))
	man.play("attack", Look.clock, speed, since / speed)
	_until = Look.clock + (kit.length("attack") - since) / speed


func update(delta: float) -> void:
	var now := Look.clock
	man.set_detail(Look.close)
	_build(delta)
	_fly(delta)
	if b.progress < 1.0:
		return
	if kit.turns:
		if Entity.ok(b.target):
			var v: Vector2 = b.target.pos - b.pos
			_aim = lerp_angle(_aim, atan2(-v.x, -v.y), minf(1.0, delta * 10.0))
		else:
			_aim += delta * 0.2
		man.turn(wrapf(_aim - PI, -PI, PI))
	if kit.has("attack") and man.playing != "attack" and Entity.ok(b.target):
		var left: float = b.cd if not b.w.puppet else _shot_t + b.st.rate / b.haste() - now
		if left > 0.0 and left <= kit.hit("attack"):
			_strike(kit.hit("attack") - left)
			_due = now + left
	if b.type == "gate":
		_mind_the_gate(delta)
	if now >= _until:
		var busy := _open if b.type == "gate" else not b.queue.is_empty()
		var want := "work" if busy and kit.has("work") else "idle"
		if kit.has(want) and man.playing != want:
			man.play(want, now, 1.0, Look.dice.randf() * kit.length(want))
	if b.lift < 0.1:
		_smoke(delta)


var _open := false
var _look_t := 0.0


## Opens for its own side and turns with the wall it stands in.
func _mind_the_gate(delta: float) -> void:
	_look_t -= delta
	if _look_t > 0.0:
		return
	_look_t = 0.2
	_open = b.w.near(b.pos, 2.6, DB.PLAYER).any(func(e): return not e.is_building and not e.air)
	var beside := func(v: Vector2) -> int:
		var n := 0
		for e in b.w.near(b.pos + v, 1.2):
			n += int(e.is_building and e != b)
		return n
	var along: int = beside.call(Vector2(2, 0)) + beside.call(Vector2(-2, 0))
	var up: int = beside.call(Vector2(0, 2)) + beside.call(Vector2(0, -2))
	man.face(PI + (PI / 2 if up > along else 0.0), size, 0.0)


## Model metres to the world.
func spot(p: Vector3) -> Vector3:
	return b.position + man.basis * p


## First the scaffold goes up, then the walls grow inside it, and at the end the scaffold comes down.
func _build(delta: float) -> void:
	if b.progress >= 1.0:
		if not _whole:
			_whole = true
			man.solid()
			b.w.fx.dust(b.pos, b.radius * 1.3, Color("c9ac90"), 8 + b.size * 3)
			if _site:
				var s := _site
				_site = null
				var tw := s.create_tween()
				tw.tween_method(func(k: float): s.partial(4.6 * (1.0 - k), 0.0), 0.0, 1.0, 0.8)
				tw.tween_callback(s.queue_free)
		return
	if _whole:
		_whole = false
		if Look.has("scaffold"):
			_site = Look.Soldier.new(Look.kit("scaffold"))
			var fits: Dictionary = _site.kit.info.get("fits", {})
			var wide: float = b.size / fits.get("size", 4.0)
			_site.face(PI, wide, 0.0)
			_site.scale.y = clampf(top * size * 0.72 / fits.get("height", 3.0), wide * 0.8, wide * 1.9)
			b.add_child(_site)
	man.partial(lerpf(0.15, top + 0.3, clampf((b.progress - 0.1) / 0.88, 0.0, 1.0)), 0.0)
	if _site:
		_site.set_detail(Look.close)
		_site.partial(4.8 * clampf(b.progress / 0.14, 0.05, 1.0), 0.0)
	_smoke_t -= delta
	if _smoke_t < 0.0 and b.hp < b.max_hp:
		_smoke_t = 0.35
		var at := b.position + Vector3(randf_range(-1, 1) * b.radius, 0.3 + b.progress * top * size * 0.7, b.radius)
		b.w.fx.puff(true, at, Vector3(randf_range(-0.4, 0.4), 0.5, 0.3), 0.15, 0.5, 0.8, Color(0.72, 0.62, 0.5, 0.3))


## Main buildings travel with the ground they stand on, carried by a ring of runes.
func _fly(delta: float) -> void:
	var up := b.lift > 0.15
	var clod := "orc_clod" if b.type in Models.HIVE else "clod"
	if up and _clod == null and Look.has(clod):
		_clod = Look.Soldier.new(Look.kit(clod))
		_clod.face(PI, b.size / _clod.kit.info.get("fits", {}).get("size", 4.0) * 1.05, 0.0)
		b.add_child(_clod)
		_clod.position.y = -0.04
	if up and _runes == null and _clod == null:      # the clod has runes of its own
		_make_runes()
	if _clod:
		_clod.visible = up
	if _runes:
		_runes.visible = not up or _clod == null
		var c := Color(0.25, 0.65, 1.0, 1.0 if up else 0.28)
		_runes.set_instance_shader_parameter(&"color", c)
		_runes.position.y = -0.35 if up else 0.07
		_runes.rotation.y += delta * (0.9 if up else 0.05)
	if up:
		_fire_t -= delta
		if _fire_t < 0.0:
			_fire_t = 0.06
			var r := Vector2.from_angle(randf() * TAU) * b.radius * 1.2
			b.w.fx.puff(false, b.position + Vector3(r.x, -0.5, r.y), Vector3(0, -3.0, 0), 0.22, 0.04, 0.7, Color("66b8ff"))


func _make_runes() -> void:
	_runes = MeshInstance3D.new()
	var q := PlaneMesh.new()
	var r := b.radius * 1.42
	q.size = Vector2.ONE * r * 2.0
	_runes.mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/runes.gdshader")
	_runes.material_override = m
	_runes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_runes.set_instance_shader_parameter(&"radius", r)
	_runes.layers = 2
	b.add_child(_runes)


func _smoke(delta: float) -> void:
	_smoke_t -= delta
	if _smoke_t < 0.0 and kit.info.get("points", {}).has("smoke"):
		var busy := not b.queue.is_empty()
		_smoke_t = 0.35 if busy else 0.8
		b.w.fx.puff(true, spot(kit.point("smoke")), Vector3(0.5, 1.3, 0.1), 0.14, 0.6, 2.2, Color(0.75, 0.73, 0.72, 0.3))
	if b.type == "smithy" and man.playing == "work" and randf() < delta * 6.0:
		b.w.fx.puff(false, spot(kit.point("sparks", Vector3(0, 1, 0))), Vector3(randf_range(-2, 2), randf_range(1, 4), randf_range(0, 2)), 0.07, 0.02, 0.4, Color("ffb347"), 12.0, 0.5)
	_flame_t -= delta
	if _flame_t < 0.0 and not _flames.is_empty() and b.type != "beacon":
		_flame_t = 0.11 / _flames.size()
		b.w.fx.puff(false, spot(_flames.pick_random()) + Vector3(randf_range(-0.12, 0.12), 0.1, randf_range(-0.12, 0.12)), Vector3(0, 1.6, 0), 0.3, 0.06, 0.5, Color("ff8a3c"))
	var hurt := 1.0 - b.hp / b.max_hp
	if hurt < 0.4:
		return
	_fire_t -= delta
	if _fire_t > 0.0:
		return
	_fire_t = 0.09
	# always the same places on this building: one, then two, then three of them
	var i := randi() % clampi(floori((hurt - 0.25) * 5.0), 1, 3)
	var a := float(b.id * 7 % 13) + i * 2.3
	var at := b.position + Vector3(cos(a) * b.radius * 0.55, top * size * (0.62 - 0.14 * i), absf(sin(a)) * b.radius * 0.6)
	b.w.fx.puff(true, at + Vector3(0, 0.3, 0), Vector3(0.7, 2.6, 0.2), 0.25, 1.0, 1.7, Color(0.13, 0.12, 0.13, 0.5))
	if hurt > 0.55:
		b.w.fx.puff(false, at + Vector3(randf_range(-0.2, 0.2), 0, 0.1), Vector3(0, 2.0, 0), 0.5, 0.12, 0.5, Color("ff8a3c"))
