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
var doors: Array = []        # in front of the gold mines
var woods: Array = []        # forests to chop: {home, at, r}
var land := Land.new()
var _dice := RandomNumberGenerator.new()


func build(world: World) -> void:
	w = world
	_dice.seed = hash([w.map_seed, Run.stage])
	for i in World.SIZE:
		for e in 4:
			for c in [Vector2i(i, e), Vector2i(i, World.SIZE - 1 - e), Vector2i(e, i), Vector2i(World.SIZE - 1 - e, i)]:
				w.grid.set_point_solid(c, true)
	if w.fx.enabled:
		Models.light(w, w.stage)
	# at home everything has its fixed place, so that a base that flies in always fits
	_mine(World.START, Vector2(-1, -0.83).angle(), 11.7, 9000)
	for g in [[Vector2(-17, 4), 6.0], [Vector2(-3, 17), 6.0], [Vector2(-16, 16), 7.0], [Vector2(-18, -17), 6.0]]:
		woods.append({home = World.START, at = World.START + g[0], r = g[1]})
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
		var out: float = (h - Vector2(64, 64)).angle()
		_mine(h, out, 11.0, 8000)
		for side in [-1.25, 1.25]:
			woods.append({home = h, at = h + Vector2.from_angle(out + side) * 15.0, r = _dice.randf_range(3.5, 4.5)})
	for s in spots:
		var a := _dice.randf() * TAU
		_mine(s, a, 10.5, 6000)
		woods.append({home = s, at = s + Vector2.from_angle(a + (1.6 if _dice.randf() < 0.5 else -1.6)) * 14.5, r = _dice.randf_range(4.0, 5.5)})
	land.carve(self)
	for f in woods:
		_forest(f.home, f.at, f.r)
	w.seal_pockets(World.START + Vector2(0, 5))
	for h in hearts:
		w.place_building(DB.ENEMY, "great_hall", h)
	_hive()
	_chests()
	_finds()
	if w.fx.enabled:
		var look := LandLook.new()
		w.add_child(look)
		look.build(w, land)
	w.ai.start()


## The one gold mine of a base around `at`. Its way in looks at the base.
func _mine(at: Vector2, dir: float, far: float, amount: int) -> void:
	for turn in 24:        # a wall in the way? then a little further round
		var a := dir + ceilf(turn / 2.0) * 0.26 * (1 if turn % 2 == 0 else -1)
		var p := (at + Vector2.from_angle(a) * far).floor() + Vector2(0.5, 0.5)
		if turn < 23 and (w._disc(p, ResourceNode.MINE_R + 1.0).any(func(c): return w.grid.is_point_solid(c)) or not Rect2(8, 8, 112, 112).has_point(p)
				or (at != World.START and p.distance_to(World.START) < 30.0)):
			continue
		var n := w.add_node("gold", p, amount / 2 if w.twist == "swords" else amount, (at - p).normalized())
		doors.append(n.door())
		return


## Trees on every second cell, like the black squares of a chessboard: nobody walks through, and each one
## that falls opens the ground around it. The edge is ragged, and there is always room around the base.
func _forest(home: Vector2, at: Vector2, r: float) -> void:
	for c: Vector2i in w._disc(at, r):
		var p := Vector2(c) + Vector2(0.5, 0.5)
		var edge := p.distance_to(at) / r
		var skip := _dice.randf() < (0.4 if edge > 0.75 else 0.06)
		if (c.x + c.y) % 2 != 0 or skip or w.solid(p) or p.distance_to(home) < 11.0 or not Rect2(5, 5, 118, 118).has_point(p):
			continue
		if w.twist == "village" and _dice.randf() < 0.5:
			continue
		if land.road_d[c.y * World.SIZE + c.x] < 2.6:
			continue        # roads stay open
		if doors.any(func(d): return d.distance_to(p) < 5.0) or w.nodes.any(func(n): return n.kind == "gold" and n.pos.distance_to(p) < 4.5):
			continue
		w.add_node("wood", p, ResourceNode.TREE_WOOD)


func _hive() -> void:
	var data := w.stage
	if data.hearts == 0:
		return
	for i in data.pits:
		var h: Vector2 = hearts[i % hearts.size()]
		var p := w.find_spot("war_tent", h + Vector2.from_angle((World.START - h).angle() + _dice.randf_range(-1.5, 1.5)) * _dice.randf_range(7, 9), 14, DB.ENEMY, true)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, "war_tent", p)
	for i in data.spines:
		var h: Vector2 = hearts[i % hearts.size()]
		var a := (World.START - h).angle() + _dice.randf_range(-1.1, 1.1)
		var p := w.find_spot("spike_tower", h + Vector2.from_angle(a) * _dice.randf_range(10, 13), 12, DB.ENEMY, true)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, "spike_tower", p)
	for i in data.extras.size():
		var type: String = data.extras[i] if data.extras[i] != "?" else ["loot_pile", "hex_totem"][_dice.randi() % 2]
		var h: Vector2 = hearts[i % hearts.size()]
		var a := (World.START - h).angle()
		# the Hex totem stands in front; the Loot pile lies off to one side, where a raid can reach it
		a += _dice.randf_range(-0.7, 0.7) if type == "hex_totem" else _dice.randf_range(1.4, 2.2) * (1 if _dice.randf() < 0.5 else -1)
		var p := w.find_spot(type, h + Vector2.from_angle(a) * _dice.randf_range(8, 11), 14, DB.ENEMY, true)
		if p != Vector2.INF:
			w.place_building(DB.ENEMY, type, p)
	for h in w.ai.buildings("great_hall"):
		for i in maxi(1, data.gatherers / data.hearts):
			_gatherer(h, "wood" if i % 3 == 2 else "gold")
	var left: int = data.start
	for i in 3 if w.twist == "fair" else (1 if Run.stage > 1 else 0):
		var t: String = Choices.CHAMP_TYPES[_dice.randi() % Choices.CHAMP_TYPES.size()]
		left -= DB.UNITS[t].cost * Choices.CHAMP_COST
		var h: Vector2 = hearts[_dice.randi() % hearts.size()]
		_champion(t, h + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(6, 10))
	while left > 0:
		var t := _pick_type()
		left -= DB.UNITS[t].cost
		var h: Vector2 = hearts[_dice.randi() % hearts.size()]
		w.spawn_unit(DB.ENEMY, t, w.nearest_free(h + Vector2.from_angle(_dice.randf() * TAU) * _dice.randf_range(5, 11)))


## Like EnemyAI.spawn_gatherer, with this map's own random numbers.
func _gatherer(h: Building, kind: String) -> void:
	var best: ResourceNode = null
	var bd := INF
	for n in w.nodes:
		if n.kind != kind or (kind == "wood" and not w.can_reach_tree(n)):
			continue
		var dd: float = n.pos.distance_to(h.pos) + _dice.randf() * 3.0
		if dd < minf(bd, 24.0):
			bd = dd
			best = n
	if best:
		var u := w.spawn_unit(DB.ENEMY, "labourer", w.nearest_free(h.pos + Vector2.from_angle(_dice.randf() * TAU) * 3.6))
		u.give({k = "gather", n = best, kind = kind, at = best.pos})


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
	return "goblin"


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
						w.spawn_unit(DB.ENEMY, "potter" if g % 3 == 2 else "goblin", w.nearest_free(p + Vector2.from_angle(_dice.randf() * TAU) * 2.5))
				break


func _champion(type: String, at: Vector2) -> Unit:
	var u := w.spawn_unit(DB.ENEMY, type, w.nearest_free(at))
	u.crown(Choices.TRAITS.keys()[_dice.randi() % Choices.TRAITS.size()], _dice.randi() % Choices.NAMES.size())
	return u


## Two to four things to find, and never the same set as on the land before.
func _finds() -> void:
	if w.twist == "village":
		var at := _clearing(5.0, 28.0)
		if at != Vector2.INF:
			_empty_village(at)
	var kinds := Choices.FINDS.keys()
	if w.stage.get("boss", false):
		kinds = ["merchant", "shrine", "catapult", "cart"]
	var set_: Array = []
	for tries in 20:
		var bag := kinds.duplicate()
		set_ = []
		for i in 2 + _dice.randi() % 3:
			set_.append(bag.pop_at(_dice.randi() % bag.size()))
		set_.sort()
		if set_ != Run.last_finds:
			break
	if not w.puppet:
		Run.last_finds = set_
	for kind in set_:
		var p := _clearing(3.6, 44.0 if kind == "cart" else 30.0)
		if p == Vector2.INF:
			continue
		var f := w.add_find(kind, p)
		if kind == "merchant":
			var odds := [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 1.0, 0.0] if _dice.randf() < 0.7 else [0.0, 0.0, 1.0]]
			for o in odds:
				var tier: int = o.find(1.0)
				var pool := DB.ITEMS.keys().filter(func(id): return DB.ITEMS[id].tier == tier and not id in f.goods)
				f.goods.append(pool[_dice.randi() % pool.size()])
		if kind == "camp":
			_champion(Choices.CHAMP_TYPES[_dice.randi() % 2], p + Vector2(2.4, 2.6)).bandit = true
			w._free_chest("large", w.nearest_free(p + Vector2(-0.6, 3.2)))
		if kind in ["camp", "cage"]:
			for i in 2 + int(Run.stage / 2.0):
				w.spawn_unit(DB.ENEMY, "potter" if i % 3 == 2 else "goblin", w.nearest_free(p + Vector2.from_angle(_dice.randf() * TAU) * 3.4)).bandit = true


## An open place away from both sides and from everything else that lies about.
func _clearing(r: float, away: float) -> Vector2:
	for tries in 300:
		var p := Vector2(_dice.randf_range(12, 116), _dice.randf_range(12, 116))
		if p.distance_to(World.START) < away or p.distance_to(World.START) > 92.0 or hearts.any(func(h): return h.distance_to(p) < 24.0):
			continue
		if w._disc(p, r).any(func(c): return w.grid.is_point_solid(c)) or w.finds.any(func(f): return f.pos.distance_to(p) < 16.0):
			continue
		if w.chests.any(func(c): return c.pos.distance_to(p) < r + 2.5) or w.ents.any(func(e): return e.pos.distance_to(p) < 7.0) or doors.any(func(d): return d.distance_to(p) < 5.0):
			continue
		return p
	return Vector2.INF


## Nobody home: ruins around a square with three chests that nobody will ask money for.
func _empty_village(at: Vector2) -> void:
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		w._free_chest("small", w.nearest_free(at + Vector2.from_angle(a) * 2.4))
		var p := at + Vector2.from_angle(a + 1.0) * 6.8
		if w.fx.enabled and not w.solid(p):
			var m := Models.make(["ruin_a", "ruin_b", "well"][i])
			m.position = Vector3(p.x, 0, p.y)
			m.rotation.y = a
			w.add_child(m)
