class_name MapGen
extends RefCounted
## Builds a random stage. The landing zone is laid out the same way every time,
## so the player's base always fits when it comes back down.
## Every number comes from _dice, seeded with stage and World.map_seed: never use the global
## randf() and friends here, or two players would get different maps.

const SLOTS := [Vector2(101, 27), Vector2(100, 78), Vector2(50, 26)]

var w: World
var hearts: Array = []
var spots: Array = []        # expansions with resources
var _dice := RandomNumberGenerator.new()


func build(world: World) -> void:
	w = world
	_dice.seed = hash([w.map_seed, Run.stage])
	for i in World.SIZE:
		for e in 4:
			for c in [Vector2i(i, e), Vector2i(i, World.SIZE - 1 - e), Vector2i(e, i), Vector2i(World.SIZE - 1 - e, i)]:
				w.grid.set_point_solid(c, true)
	_scenery_base()
	_resources(World.START, Vector2(-1, 0.55).angle(), 8, 2, 1100)
	var slots := SLOTS.duplicate()
	for i in range(slots.size() - 1, 0, -1):
		var j := _dice.randi_range(0, i)
		var s: Vector2 = slots[i]
		slots[i] = slots[j]
		slots[j] = s
	var data := w.stage
	for i in data.hearts:
		hearts.append(slots[i] + Vector2(_dice.randi_range(-3, 3), _dice.randi_range(-3, 3)) + Vector2(0.5, 0.5))
	for p in [Vector2(28, 58), Vector2(68, 100), Vector2(66, 62)]:
		var q: Vector2 = p + Vector2(_dice.randf_range(-5, 5), _dice.randf_range(-5, 5))
		spots.append(q)
	for h in hearts:
		_resources(h, (h - Vector2(64, 64)).angle(), 7, 1, 900)
	for s in spots:
		_resources(s, _dice.randf() * TAU, 5, 1, 700)
	_obstacles()
	for h in hearts:
		w.place_building(DB.ENEMY, "heart", h)
	_hive()
	_chests()
	_flush_props()
	w.ai.start()


## Ore in an arc around `at`, with flux vents at the ends.
func _resources(at: Vector2, dir: float, ore: int, flux: int, amount: int) -> void:
	for i in ore + flux:
		var k := (float(i) / (ore + flux - 1)) - 0.5
		var kind := "flux" if (flux >= 1 and i == 0) or (flux >= 2 and i == ore + flux - 1) else "ore"
		var p := at + Vector2.from_angle(dir + k * 2.7) * (9.0 + (i % 2) * 1.1)
		p = p.floor() + Vector2(0.5, 0.5)
		if w.solid(p):
			continue
		var n := ResourceNode.new()
		w.add_child(n)
		n.setup(w, kind, p, amount * (2 if kind == "flux" else 1))
		w.enlist(n)
		w.nodes.append(n)
		w.block_disc(p, 0.95)
		w.block_building_near(n)


func _far_from_important(p: Vector2, r: float) -> bool:
	if p.distance_to(World.START) < 21.0 + r:
		return false
	for h in hearts:
		if p.distance_to(h) < 14.0 + r:
			return false
	for s in spots:
		if p.distance_to(s) < 11.5 + r:
			return false
	return true


func _obstacles() -> void:
	var placed: Array = []
	for tries in 600:
		if placed.size() >= 34:
			break
		var p := Vector2(_dice.randf_range(8, 120), _dice.randf_range(8, 120))
		var r := _dice.randf_range(2.2, 4.6)
		if not _far_from_important(p, r):
			continue
		if placed.any(func(o): return o.p.distance_to(p) < o.r + r + 3.2):
			continue
		placed.append({p = p, r = r})
		w.block_disc(p, r)
	# every important place must be reachable; open up anything that is not
	for goal in hearts + spots:
		while w.grid.get_point_path(Vector2i(World.START + Vector2(0, 5)), Vector2i(goal)).is_empty() and not placed.is_empty():
			var o: Dictionary = placed.pop_back()
			for c in w._disc(o.p, o.r):
				w.grid.set_point_solid(c, false)
	for o in placed:
		_rock_cluster(o.p, o.r)
	# seal pockets nobody can walk to
	var seen := {}
	var open: Array = [Vector2i(World.START + Vector2(0, 5))]
	seen[open[0]] = true
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for dv in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var q: Vector2i = c + dv
			if w.grid.is_in_boundsv(q) and not seen.has(q) and not w.grid.is_point_solid(q):
				seen[q] = true
				open.append(q)
	for x in World.SIZE:
		for y in World.SIZE:
			var c := Vector2i(x, y)
			if not seen.has(c) and not w.grid.is_point_solid(c):
				w.grid.set_point_solid(c, true)


func _hive() -> void:
	var data := w.stage
	if data.hearts == 0:
		return
	for i in data.pits:
		var h: Vector2 = hearts[i % hearts.size()]
		var p := w.find_spot("spawner", h + Vector2.from_angle((World.START - h).angle() + _dice.randf_range(-1.5, 1.5)) * _dice.randf_range(7, 9), 14, DB.ENEMY, true)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, "spawner", p)
	for i in data.spines:
		var h: Vector2 = hearts[i % hearts.size()]
		var a := (World.START - h).angle() + _dice.randf_range(-1.1, 1.1)
		var p := w.find_spot("spine", h + Vector2.from_angle(a) * _dice.randf_range(10, 13), 12, DB.ENEMY, true)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, "spine", p)
	for i in data.extras.size():
		var type: String = data.extras[i] if data.extras[i] != "?" else ["hoard", "shroud"][_dice.randi() % 2]
		var h: Vector2 = hearts[i % hearts.size()]
		var a := (World.START - h).angle()
		# the Shroud stands in front; the Hoard lies off to one side, where a raid can reach it
		a += _dice.randf_range(-0.7, 0.7) if type == "shroud" else _dice.randf_range(1.4, 2.2) * (1 if _dice.randf() < 0.5 else -1)
		var p := w.find_spot(type, h + Vector2.from_angle(a) * _dice.randf_range(8, 11), 14, DB.ENEMY, true)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, type, p)
	for h in w.ai.buildings("heart"):
		for i in maxi(1, data.gatherers / data.hearts):
			_gatherer(h)
	var left: int = data.start
	while left > 0:
		var t := _pick_type()
		left -= DB.UNITS[t].cost
		var h: Vector2 = hearts[_dice.randi() % hearts.size()]
		w.spawn_unit(DB.ENEMY, t, w.nearest_free(h + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(5, 11)))


## Like EnemyAI.spawn_gatherer, with this map's own random numbers.
func _gatherer(h: Building) -> void:
	var best: ResourceNode = null
	var bd := INF
	for n in w.nodes:
		var dd: float = n.pos.distance_to(h.pos) + _dice.randf() * 3.0
		if n.kind == "ore" and dd < minf(bd, 18.0):
			bd = dd
			best = n
	if best:
		var u := w.spawn_unit(DB.ENEMY, "gatherer", w.nearest_free(h.pos + Vector2.from_angle(_dice.randf() * TAU) * 3.6))
		u.give({k = "gather", n = best, kind = "ore", at = best.pos})


## Like EnemyAI.pick_type, with this map's own random numbers.
func _pick_type() -> String:
	var mix: Dictionary = w.stage.mix.duplicate()
	for k in w.stage.get("late", {}):
		mix.erase(k)
	var r := _dice.randi() % int(mix.values().reduce(func(a, b): return a + b, 0))
	for k in mix:
		r -= mix[k]
		if r < 0:
			return k
	return "skitter"


func _chests() -> void:
	var data := w.stage
	var taken: Array = []
	var tiers := ["small", "large", "legend"]
	for ti in 3:
		for i in data.chests[ti]:
			for tries in 80:
				var p := Vector2(_dice.randf_range(9, 119), _dice.randf_range(9, 119))
				var ds := p.distance_to(World.START)
				# two small chests are always close to home
				if ti == 0 and i < 2:
					p = World.START + Vector2.from_angle(_dice.randf_range(-1.7, 0.4)) * _dice.randf_range(13, 22)
				elif ds < 24.0 + ti * 10.0:
					continue
				if w.solid(p) or taken.any(func(q): return q.distance_to(p) < 9.0):
					continue
				if w._disc(p, 1.8).any(func(c): return w.grid.is_point_solid(c)):
					continue
				taken.append(p)
				w.add_chest(tiers[ti], p)
				if ti > 0 and data.hearts > 0:
					# better chests are guarded
					for g in ti + 1 + int(Run.stage / 2.0):
						w.spawn_unit(DB.ENEMY, "spitter" if g % 3 == 2 else "skitter", w.nearest_free(p + Vector2.from_angle(_dice.randf() * TAU) * 2.5))
				break


# -------------------------------------------------------------------- scenery
# Everything here is only for show. It has its own random numbers, so that maps are the
# same with and without a screen, and it is drawn with a few MultiMeshes.
const CHUNK := 44.0          # MultiMeshes are split into squares, so that far ones are culled

var _rng := RandomNumberGenerator.new()
var _props := {}             # [model, chunk] -> transforms


func _scenery_base() -> void:
	if not w.fx.enabled:
		return
	_rng.seed = hash(w.stage.name)
	Models.light(w, w.stage)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(230, 230)
	g.mesh = pm
	g.position = Vector3(64, 0, 64)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	w.ground_mat = Models.ground_material(w.stage)
	g.material_override = w.ground_mat
	w.add_child(g)
	# border wall, on the four blocked cells along each edge
	for i in 100:
		var k := i / 100.0 * 4.0
		var side := int(k)
		var t := (k - side) * 128.0
		var p: Vector2 = [Vector2(t, 0), Vector2(128, t), Vector2(128 - t, 128), Vector2(0, 128 - t)][side]
		_prop(_pick(w.stage.rocks), p + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)), _rng.randf_range(2.2, 3.4))


func _pick(list: Array) -> String:
	return list[_rng.randi() % list.size()]


func _prop(model: String, p: Vector2, scale: float, tall := 1.0, sink := 0.1) -> void:
	if not w.fx.enabled:
		return
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(scale, scale * tall * _rng.randf_range(0.85, 1.15), scale))
	_props.get_or_add([model, Vector2i(p / CHUNK)], []).append(Transform3D(b, Vector3(p.x, -sink, p.y)))


## A pile of rocks that covers the blocked circle: the rubble under it marks the edge.
func _rock_cluster(p: Vector2, r: float) -> void:
	if not w.fx.enabled:
		return
	_prop("rubble", p, r + 0.1, 1.0 / r, 0.0)
	var list: Array = w.stage.rocks
	_prop(list[0] if _rng.randf() < 0.7 else _pick(list), p + Vector2.from_angle(_rng.randf() * TAU) * r * 0.12, r * 0.62)
	var n := int(r * 1.6) + 1
	var a := _rng.randf() * TAU
	for i in n:
		var k := _rng.randf_range(0.22, 0.34)
		_prop(list[1 + _rng.randi() % (list.size() - 1)], p + Vector2.from_angle(a + TAU * i / n + _rng.randf_range(-0.2, 0.2)) * r * (0.92 - k), r * k)


## Small plants and stones, in loose groups of one or two kinds.
func _scatter() -> void:
	for i in 60:
		var at := Vector2(_rng.randf_range(6, 122), _rng.randf_range(6, 122))
		var kind := _pick(w.stage.props)
		for j in _rng.randi_range(2, 5):
			var p := at + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.6, 3.2)
			var spots_near := w.chests.any(func(c): return c.pos.distance_to(p) < 2.2) or w.nodes.any(func(n): return n.pos.distance_to(p) < 1.8)
			if p.distance_to(World.START) < 9.0 or w.solid(p) or spots_near:
				continue
			_prop(kind if _rng.randf() < 0.75 else _pick(w.stage.props), p, _rng.randf_range(0.7, 1.35), 1.0, 0.03)


## Feelers and egg pods that grow around the buildings of the hive.
func _hive_growth() -> void:
	for e: Entity in w.ents:
		if e.team != DB.ENEMY or not e.is_building:
			continue
		for i in {heart = 16, spawner = 8}.get(e.type, 3):
			var p := e.pos + Vector2.from_angle(_rng.randf() * TAU) * (e.radius + _rng.randf_range(0.7, 1.2 + e.radius * 1.6))
			if w.solid(p) or w.nodes.any(func(n): return n.pos.distance_to(p) < 1.8):
				continue
			_prop("pods" if _rng.randf() < 0.45 else "tendrils", p, _rng.randf_range(0.6, 1.15), 1.0, 0.03)


## Turns everything collected by _prop into MultiMeshes. Call once, at the end.
func _flush_props() -> void:
	if not w.fx.enabled:
		return
	_scatter()
	_hive_growth()
	var mats := []
	for tint in [w.stage.rock, Color.WHITE]:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/scenery.gdshader")
		mat.set_shader_parameter(&"tint", tint)
		mat.set_shader_parameter(&"detail_tex", preload("res://assets/models/ground.png"))
		mat.set_shader_parameter(&"detail", 0.0 if tint == Color.WHITE else 0.7)
		mats.append(mat)
	for key in _props:
		var list: Array = _props[key]
		var small: bool = key[0] != "rubble" and key[0] not in w.stage.rocks
		var node := Models.scene(key[0]).instantiate()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Models.meshes(node)[0].mesh
		node.free()
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.material_override = mats[1 if small else 0]
		if small or key[0] == "rubble":
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.add_child(m)
	_props.clear()
