class_name Land
extends RefCounted
## The shape of a stage: ridges, woods, a river with bridges, roads, fields and landmarks.
## This is the part that counts for the rules: which cells are blocked. It uses only the map's own
## dice, so every copy of the game builds the same land. LandLook turns it into something to see.
##
## Walkable ground is always at height 0; hills only rise and water only sinks on blocked cells.

enum { OPEN, CLIFF, WATER, WOOD, THING }

const N := World.SIZE
const ROAD := 5.0             # half the width that stays free along a road

## What each land is made of. wall: thickness of the ridges. wood: share of them that is forest.
## lakes: open water besides the river. river: false = none.
## places: landmarks with the room they want, most important first.
const SHAPES := [
	{wall = 1.0, wood = 0.55, lakes = 1, river = true, places = [["village", 11.5], ["field", 9.5], ["mill", 7.0], ["stones", 7.5], ["field", 8.0]]},
	{wall = 0.9, wood = 0.55, lakes = 0, river = true, places = [["ship", 14.0], ["huts", 8.0], ["village", 10.5], ["stones", 7.5]]},
	{wall = 0.8, wood = 0.7, lakes = 5, river = true, posts = [["lantern_post", 0.5, 1.0]], places = [["tower", 7.0], ["old_tree", 7.0], ["caps", 7.0], ["stones", 7.5], ["caps", 6.0]]},
	{wall = 1.1, wood = 0.2, lakes = 3, river = true, river_w = 3.5, places = [["ribs", 9.0], ["cone", 6.5], ["village", 10.5], ["cone", 6.0]]},
	{wall = 1.0, wood = 0.25, lakes = 1, river = true, posts = [["palisade", 1.0, 1.0], ["banner_torn", 0.6, 1.0], ["fire_bowl", 0.7, 1.0]], places = [["totem", 8.0], ["drums", 8.0], ["arch", 7.0], ["pens", 9.0], ["arch", 7.0], ["pens", 8.5]]},
	{wall = 0.75, wood = 0.1, lakes = 0, river = false, posts = [["banner_torn", 0.6, 1.25], ["spire", 1.3, 1.0]], places = [["ribs", 11.0, 1.35], ["ribs", 10.0, 1.2], ["spires", 8.0]]},
]

const THROUGH := ["base", "village"]      # places a road may cross

var w: World
var dice: RandomNumberGenerator
var shape: Dictionary
var kind := PackedByteArray()
var sites: Array = []          # {p, r, k}: places that stay open. k: base, village, mill, stones, field
var roads: Array = []          # PackedVector2Array, a point about every unit
var river := PackedVector2Array()
var lakes: Array = []          # {p, r}
var bridges: Array = []        # {p, a}: middle, and direction one walks over it
var things: Array = []         # {m, p, a, s, r}: big models standing on blocked ground
var river_w := 2.4             # half the width of the river
var ice: Array = []            # {p, r}: frozen lakes one can walk on
var fixed := {}                # cells of the gold mines: the land leaves them alone
var fields: Array = []         # {p, a, half}: centre, angle, half the size
var road_d := PackedFloat32Array()     # distance to a road, up to 8, per cell
var river_d := PackedFloat32Array()
var _warp := FastNoiseLite.new()
var _wall := FastNoiseLite.new()


func carve(gen: MapGen) -> void:
	w = gen.w
	dice = gen._dice
	shape = SHAPES[clampi(w.stage_no - 1, 0, SHAPES.size() - 1)]
	river_w = shape.get("river_w", 2.4)
	for n: FastNoiseLite in [_warp, _wall]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
		n.seed = dice.randi() & 0xffffff
	_warp.frequency = 0.045
	_wall.frequency = 0.035
	kind.resize(N * N)
	road_d.resize(N * N)
	road_d.fill(8.0)
	river_d.resize(N * N)
	river_d.fill(8.0)
	sites = [{p = World.START, r = 21.5, k = "base"}]
	for h in gen.hearts:
		sites.append({p = h, r = 15.0, k = "base"})
	for s in gen.spots:
		sites.append({p = s, r = 12.0, k = "base"})
	for n in w.nodes:
		for c in w._disc(n.pos, ResourceNode.MINE_R + 0.6):
			fixed[c.y * N + c.x] = true
		sites.append({p = n.pos, r = 5.0, k = "mine"})
	for f in gen.woods:
		sites.append({p = f.at, r = f.r, k = "forest"})
	if shape.river:
		_river()
	for want in shape.places:
		_claim(want[0], want[1], want[2] if want.size() > 2 else 1.0)
	for i in shape.lakes:
		var s := _room_for(6.0, 60)
		if not s.is_empty():
			lakes.append({p = s.p, r = dice.randf_range(3.5, 5.5)})
	_roads()
	_ridges()
	_bridges()
	for s in sites:
		match s.k:
			"village": _village(s)
			"mill": _mill(s)
			"stones": _stones(s)
			"field": _field(s)
			"huts":
				ice.append({p = s.p, r = s.r * 0.8})
				_around(s, [["ice_hut", 1.5], ["ice_hut", 1.5], ["ice_hut", 1.5]])
			"tower": _around(s, [["tower_sunken", 2.4], ["dead_a", 0.6], ["dead_b", 0.6]])
			"old_tree": _around(s, [["old_tree", 1.6], ["menhir_b", 0.8], ["menhir_b", 0.8]])
			"caps": _around(s, [["caps_giant", 1.9], ["caps_giant", 1.9], ["caps_giant", 1.9]])
			"cone": _around(s, [["fire_cone", 3.0], ["shard_a", 1.0], ["shard_a", 1.0]])
			"totem": _around(s, [["totem", 1.2], ["fire_bowl", 0.7], ["fire_bowl", 0.7], ["fire_bowl", 0.7], ["palisade", 1.0], ["palisade", 1.0], ["palisade", 1.0]])
			"drums": _around(s, [["drum_big", 1.4], ["drum_big", 1.4], ["drum_big", 1.4], ["fire_bowl", 0.7], ["fire_bowl", 0.7], ["palisade", 1.0], ["palisade", 1.0]])
			"ship":
				ice.append({p = s.p, r = s.r + 1.0})
				_long(s, "ship_ice", 2.1)
			"ribs":
				var big: float = s.get("big", 1.0)
				_long(s, "ribs_giant", 2.2 * big, 4.0 * big, big)
			"pens": _around(s, [["war_pen", 2.4], ["war_pen", 2.4], ["fire_bowl", 0.7], ["palisade", 1.0], ["banner_torn", 0.6]])
			"spires": _around(s, [["spire", 1.5], ["spire", 1.5], ["banner_torn", 0.6], ["spire", 1.5]])
			"arch": _long(s, "bone_arch", 0.9, 2.4)
	if shape.has("posts"):
		_posts()
	_loose()
	_connect(gen.hearts + gen.spots + gen.doors)


## Above 0 on the ice of a frozen lake, about 1 a step further in.
func ice_at(p: Vector2, l: Dictionary) -> float:
	return l.r * (1.0 + 0.3 * _warp.get_noise_2dv(p * 1.6)) - p.distance_to(l.p)


func at(p: Vector2) -> int:
	return kind[clampi(floori(p.y), 0, N - 1) * N + clampi(floori(p.x), 0, N - 1)]


func _put(c: Vector2i, k: int) -> void:
	if c.x < 4 or c.y < 4 or c.x >= N - 4 or c.y >= N - 4:
		return      # the outermost cells stay shut
	if fixed.has(c.y * N + c.x):
		return
	kind[c.y * N + c.x] = k
	w.grid.set_point_solid(c, k != OPEN)


# --------------------------------------------------------------------- places
func _slack(p: Vector2) -> float:
	var best := INF
	for s in sites:
		best = minf(best, p.distance_to(s.p) - s.r)
	for l in lakes:
		best = minf(best, p.distance_to(l.p) - l.r)
	return minf(best, minf(minf(p.x, p.y), minf(N - p.x, N - p.y)) - 6.0)


func _room_for(r: float, tries: int) -> Dictionary:
	var best := {}
	var most := r - 1.5
	for i in tries:
		var p := Vector2(dice.randf_range(12, N - 12), dice.randf_range(12, N - 12))
		var s := _slack(p)
		if s > most and river_d[int(p.y) * N + int(p.x)] >= 8.0:
			var dry := true
			for a in 8:
				var q := p + Vector2.from_angle(a * TAU / 8) * (r - 1.0)
				if river_d[clampi(int(q.y), 0, N - 1) * N + clampi(int(q.x), 0, N - 1)] < river_w + 1.0:
					dry = false
			if dry:
				most = s
				best = {p = p}
	return best


func _claim(k: String, r: float, big := 1.0) -> void:
	for less in 4:      # on a crowded map a place makes do with less room
		var s := _room_for(r - less, 90 + 60 * less)
		if not s.is_empty():
			sites.append({p = s.p, r = r - less, k = k, big = big})
			return


# ---------------------------------------------------------------- river, roads
## A way over the map on a coarse grid. cost: Callable(Vector2) -> weight, or INF for shut.
func _way(from: Vector2, to: Vector2, swing: float, cost: Callable) -> PackedVector2Array:
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, 32, 32)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	for x in 32:
		for y in 32:
			var c: float = cost.call(Vector2(x * 4 + 2, y * 4 + 2))
			if c == INF:
				g.set_point_solid(Vector2i(x, y), true)
			else:
				g.set_point_weight_scale(Vector2i(x, y), c)
	var a := Vector2i((from / 4).floor()).clampi(0, 31)
	var b := Vector2i((to / 4).floor()).clampi(0, 31)
	g.set_point_solid(a, false)
	g.set_point_solid(b, false)
	var pts := PackedVector2Array()
	for c in g.get_id_path(a, b):
		pts.append(Vector2(c) * 4 + Vector2(2, 2))
	if pts.size() < 2:
		return PackedVector2Array()
	pts[0] = from
	pts[-1] = to
	# round the corners, then put a point at every unit
	for k in 3:
		var soft := PackedVector2Array([pts[0]])
		for i in pts.size() - 1:
			soft.append(pts[i].lerp(pts[i + 1], 0.25))
			soft.append(pts[i].lerp(pts[i + 1], 0.75))
		soft.append(pts[-1])
		pts = soft
	var out := PackedVector2Array([pts[0]])
	var left := 1.0
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		while l >= left:
			out.append(pts[i].lerp(pts[i + 1], left / l))
			left += 1.0
		left -= l
	out.append(pts[-1])
	# nothing in nature runs straight
	for i in range(3, out.size() - 3):
		var ease := minf(1.0, minf(i, out.size() - 1 - i) / 8.0)
		out[i] += (out[i + 1] - out[i - 1]).orthogonal().normalized() * _warp.get_noise_1d(i * 2.1 + from.x * 7.0 + to.y * 3.0) * swing * ease
	return out


## Writes the distance to a line into `field`, up to `reach`.
func _stamp(line: PackedVector2Array, field: PackedFloat32Array, reach: int) -> void:
	for p in line:
		var c := Vector2i(p.floor())
		for y in range(maxi(0, c.y - reach), mini(N, c.y + reach + 1)):
			for x in range(maxi(0, c.x - reach), mini(N, c.x + reach + 1)):
				var d := Vector2(x + 0.5, y + 0.5).distance_to(p)
				if d < field[y * N + x]:
					field[y * N + x] = d


func _river() -> void:
	var ends := [[Vector2(0, 74), Vector2(52, 127)], [Vector2(0, 40), Vector2(127, 112)], [Vector2(0, 74), Vector2(127, 112)], [Vector2(14, 0), Vector2(92, 127)],
		[Vector2(0, 38), Vector2(92, 127)], [Vector2(74, 0), Vector2(92, 127)], [Vector2(74, 0), Vector2(127, 112)]]
	var from := dice.randi_range(0, ends.size() - 1)
	var bumps := _wall
	for i in ends.size():
		var e: Array = ends[(from + i) % ends.size()]
		var line := _way(e[0], e[1], 2.2, func(p: Vector2) -> float:
			for s in sites:
				if p.distance_to(s.p) < s.r + river_w + 1.6:
					return INF
			var rim := minf(minf(p.x, p.y), minf(N - p.x, N - p.y))
			return 1.0 + 3.0 * absf(bumps.get_noise_2dv(p * 1.7)) + (5.0 if rim < 14.0 else 0.0))
		if line.is_empty():
			continue
		var clear := true
		for p in line:       # rounding the corners may have brought it too close
			for s in sites:
				if p.distance_to(s.p) < s.r + river_w - 0.8:
					clear = false
		if not clear:
			continue
		if river.is_empty():
			river = line
		var beyond := 0        # best is a river that lies between the base and other places
		for s in sites.slice(1):
			var cuts := 0
			for k in range(0, line.size() - 4, 4):
				cuts += int(Geometry2D.segment_intersects_segment(line[k], line[k + 4], World.START, s.p) != null)
			beyond += cuts % 2
		if beyond >= 2:
			river = line
			break
	_stamp(river, river_d, 7)


func _roads() -> void:
	# the shortest net that joins every place, and two more ways, so that there is a choice
	var sites := sites.filter(func(s): return s.k not in ["mine", "forest"])
	var all: Array = self.sites
	var joined := [0]
	var links := []
	while joined.size() < sites.size():
		var best := [INF, 0, 0]
		for a in joined:
			for b in sites.size():
				if b not in joined:
					var d: float = sites[a].p.distance_to(sites[b].p)
					if d < best[0]:
						best = [d, a, b]
		links.append([best[1], best[2]])
		joined.append(best[2])
	for extra in 2:
		var best := [INF, 0, 0]
		for a in sites.size():
			for b in range(a + 1, sites.size()):
				if [a, b] in links or [b, a] in links:
					continue
				var d: float = sites[a].p.distance_to(sites[b].p) * dice.randf_range(0.8, 1.3)
				if d < best[0] and d > 24.0:
					best = [d, a, b]
		if best[0] < INF:
			links.append([best[1], best[2]])
	var bumps := _wall
	for l in links:
		var a: Dictionary = sites[l[0]]
		var b: Dictionary = sites[l[1]]
		var line := _way(a.p, b.p, 1.8, func(p: Vector2) -> float:
			var i := int(p.y) * N + int(p.x)
			for q in lakes:
				if p.distance_to(q.p) < q.r + 4.0:
					return 20.0
			for s in all:
				if s != a and s != b and s.k not in THROUGH and p.distance_to(s.p) < s.r:
					return 12.0
			if river_d[i] < river_w + 1.5:
				return 9.0
			return (0.8 if road_d[i] < 3.0 else 1.3) + 1.6 * absf(bumps.get_noise_2dv(p * 2.3 + Vector2(500, 0))))
		# roads end at the edge of a landmark; only villages have one through the middle
		for s in [a, b]:
			if s.k not in THROUGH:
				var kept := PackedVector2Array()
				for p in line:
					if p.distance_to(s.p) > s.r * 0.85:
						kept.append(p)
				line = kept
		roads.append(line)
		_stamp(line, road_d, 6)


# --------------------------------------------------------------- shut ground
func _ridges() -> void:
	var wall: float = shape.wall
	for y in N:
		for x in N:
			var i := y * N + x
			var p := Vector2(x + 0.5, y + 0.5)
			var k := OPEN
			var rim := minf(minf(p.x, p.y), minf(N - p.x, N - p.y))
			var n1 := _wall.get_noise_2dv(p)
			if river_d[i] < river_w + _warp.get_noise_2dv(p * 3.0) * 0.35:
				k = WATER
			else:
				for l in lakes:
					if p.distance_to(l.p) < l.r * (1.0 + 0.4 * _warp.get_noise_2dv(p * 2.0)) and road_d[i] > 3.0:
						k = WATER
				if k == OPEN and road_d[i] > ROAD and river_d[i] > river_w + 1.8:
					var q := p + Vector2(_warp.get_noise_2dv(p), _warp.get_noise_2dv(p + Vector2(300, 90))) * 6.0
					var d1 := INF
					var d2 := INF
					var free := true
					for s in sites:
						var d: float = p.distance_to(s.p) - s.r
						if d < 0.0:
							free = false
							break
						d = q.distance_to(s.p) - s.r
						if d < d1:
							d2 = d1
							d1 = d
						elif d < d2:
							d2 = d
					# borders between two places become ridges, thick here and open there
					if free and (d2 - d1 < (5.0 + 11.0 * n1) * wall or rim < 6.5 + 5.0 * n1):
						k = WOOD if _warp.get_noise_2dv(p * 0.5 + Vector2(-700, 40)) * 0.5 + 0.5 < shape.wood else CLIFF
			if rim < 4.0:
				if k != WATER:
					k = WOOD if _warp.get_noise_2dv(p * 0.5 + Vector2(-700, 40)) * 0.5 + 0.5 < shape.wood else CLIFF
				kind[i] = k
			elif k != OPEN:
				_put(Vector2i(x, y), k)
	# crumbs of one or two cells look like a mistake
	for y in range(5, N - 5):
		for x in range(5, N - 5):
			var k := kind[y * N + x]
			if k == CLIFF or k == WOOD:
				var n := 0
				for o in [-1, 1, -N, N]:
					n += int(kind[y * N + x + o] != OPEN)
				if n < 2:
					_put(Vector2i(x, y), OPEN)


func _bridges() -> void:
	for line in roads:
		var i := 1
		while i < line.size() - 1:
			if _river_at(line[i]) >= river_w:
				i += 1
				continue
			var j := i
			while j < line.size() - 1 and _river_at(line[j]) < river_w:
				j += 1
			var mid: Vector2 = line[(i + j) / 2]
			i = j + 1
			# straight across the river, whatever way the road comes in
			var near := 0
			for r in river.size():
				if river[r].distance_to(mid) < river[near].distance_to(mid):
					near = r
			mid = river[near]
			var along := river[mini(near + 4, river.size() - 1)] - river[maxi(near - 4, 0)]
			if not bridges.any(func(b): return b.p.distance_to(mid) < 9.0):
				bridges.append({p = mid, a = along.orthogonal().angle()})
	for b in bridges:
		for c in w._disc(b.p, 7.5):
			var v: Vector2 = (Vector2(c) + Vector2(0.5, 0.5) - b.p).rotated(-b.a)
			if absf(v.y) < 2.6 and absf(v.x) < 5.4:
				_put(c, OPEN)
			elif absf(v.x) >= 4.4 and v.length() < 7.4 and at(c) != WATER:
				_put(c, OPEN)          # the ends stay clear


func _river_at(p: Vector2) -> float:
	return river_d[clampi(int(p.y), 0, N - 1) * N + clampi(int(p.x), 0, N - 1)]


# ------------------------------------------------------------------ landmarks
## Shut already, or part of the landing zone, where nothing may ever stand.
func _taken(c: Vector2i) -> bool:
	return w.grid.is_point_solid(c) or Vector2(c).distance_to(World.START) < 21.5


## Puts a big model down, if there is room off the road. r: radius of the ground it blocks.
func _thing(m: String, p: Vector2, a: float, r: float, s := 1.0, gap := 1.6) -> bool:
	for c in w._disc(p, r + gap):
		if _taken(c):
			return false
	for c in w._disc(p, r + 0.3):
		if road_d[c.y * N + c.x] < 2.0:
			return false
	for c in w._disc(p, r):
		_put(c, THING)
	things.append({m = m, p = p, a = a, s = s, r = r})
	return true


## The same, somewhere between two distances from the middle of a place.
func _thing_near(m: String, s: Dictionary, from: float, to: float, r: float, lean: float, gap := 1.3) -> bool:
	for i in 24:
		if _thing(m, s.p + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(from, to), dice.randf_range(-lean, lean), r, 1.0, gap):
			return true
	return false


func _around(s: Dictionary, list: Array) -> void:
	for i in list.size():
		_thing_near(list[i][0], s, 0.0 if i == 0 else 2.5, s.r * (0.5 if i == 0 else 0.9), list[i][1], 0.5, 0.9)


## A long model: it blocks several circles in a row, `half` to either side.
func _long(s: Dictionary, m: String, r: float, half := 4.0, big := 1.0) -> void:
	for i in 120:
		# the longer it takes, the farther out and the more turned
		var p: Vector2 = s.p + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0.0, s.r * (0.5 + i / 200.0))
		var a := dice.randf_range(-0.6, 0.6) * (1.0 + i / 60.0)
		var along := Vector2(cos(a), -sin(a))
		var cells := []
		for k in range(-2, 3):
			cells.append_array(w._disc(p + along * half * k / 2.0, r))
		if cells.any(func(c): return _taken(c) or road_d[c.y * N + c.x] < 2.0):
			continue
		for c in cells:
			_put(c, THING)
		things.append({m = m, p = p, a = a, s = big, r = r})
		return


func _village(s: Dictionary) -> void:
	var ruins := ["ruin_a", "ruin_b", "ruin_c", "ruin_b", "ruin_a"]
	_thing_near("well", s, 2.5, 4.5, 1.1, 0.4, 0.7)
	var a0 := dice.randf() * TAU
	var built := 0
	for i in 60:
		if built >= 5:
			break
		var p: Vector2 = s.p + Vector2.from_angle(a0 + i * 2.4) * dice.randf_range(5.2, 9.0)
		if _thing(ruins[built], p, dice.randf_range(-0.35, 0.35), 2.5, 1.0, 1.2):
			built += 1
	_thing_near("cart_broken", s, 3.0, 9.0, 1.5, 0.7)
	if w.stage_no == 1:
		_thing_near("haystack", s, 4.0, 10.0, 1.0, 3.0)


func _mill(s: Dictionary) -> void:
	_thing_near("windmill", s, 2.0, 5.5, 2.2, 0.5)
	_thing_near("cart_broken", s, 3.0, 6.5, 1.5, 0.8)
	_thing_near("haystack", s, 4.0, 7.0, 1.0, 3.0)


func _stones(s: Dictionary) -> void:
	var a0 := dice.randf() * TAU
	for i in 8:
		var a := a0 + TAU * i / 8
		var p: Vector2 = s.p + Vector2.from_angle(a) * 4.9
		var face := PI * 0.5 - a       # turned towards the middle
		if i == 0:
			_thing("trilithon", p, face, 1.7, 1.0, 0.3)
		else:
			_thing("menhir_a" if i % 2 == 0 else "menhir_b", p, face if i % 2 else dice.randf_range(-0.3, 0.3), 0.75, dice.randf_range(0.85, 1.15), 0.3)


## A field with a broken fence round it. The crop is walked through; only the fence is in the way.
func _field(s: Dictionary) -> void:
	var a := dice.randf_range(-0.5, 0.5)
	var half := Vector2(s.r * dice.randf_range(0.72, 0.84), s.r * dice.randf_range(0.5, 0.62))
	fields.append({p = s.p, a = a, half = half})
	for side in 4:
		var along := Vector2.RIGHT.rotated(a + side * PI * 0.5)
		var out := along.rotated(-PI * 0.5)
		var len_: float = half.x if side % 2 == 0 else half.y
		var off: float = (half.y if side % 2 == 0 else half.x) + 0.9
		var n := int(len_ / 1.1)
		var gap := dice.randi_range(0, maxi(0, n - 2))
		for i in n:
			if i == gap or i == gap + 1 or dice.randf() < 0.12:
				continue
			var p: Vector2 = s.p + out * off + along * ((i + 0.5) * 2.2 - n * 1.1)
			_thing("fence_broken" if dice.randf() < 0.25 else "fence", p, -along.angle(), 0.7, 1.0, 0.0)
	_thing("scarecrow", s.p + Vector2(dice.randf_range(-3, 3), dice.randf_range(-2, 2)), dice.randf_range(-0.4, 0.4), 0.5)
	for i in 5:
		_thing("haystack", s.p + Vector2.from_angle(dice.randf() * TAU) * s.r * dice.randf_range(0.75, 1.0), dice.randf() * TAU, 1.0)


## Lantern posts, banners and the like beside the roads, now on this side, now on that.
func _posts() -> void:
	var turn := 0
	for line in roads:
		for i in range(8, line.size() - 6, 13):
			# never on a bridge or in the way of a mine
			if bridges.any(func(b): return b.p.distance_to(line[i]) < 10.0) or w.nodes.any(func(n): return n.pos.distance_to(line[i]) < 9.0):
				continue
			var out: Vector2 = (line[i + 1] - line[i - 1]).orthogonal().normalized() * (1 if (i / 13) % 2 == 0 else -1)
			if not things.any(func(t): return t.get("post", false) and t.p.distance_to(line[i]) < 9.0):
				var m: Array = shape.posts[turn % shape.posts.size()]
				if _thing(m[0], line[i] + out * (2.5 + m[1]), 0.0, m[1], m[2], 0.6):
					things[-1].post = true
					turn += 1


## Single rocks and copses that break up the open ground between the places.
func _loose() -> void:
	var n := 0
	for i in 90:
		if n >= 12:
			break
		var p := Vector2(dice.randf_range(10, N - 10), dice.randf_range(10, N - 10))
		var r := dice.randf_range(1.2, 2.6)
		if _slack(p) < r + 0.5 or road_d[int(p.y) * N + int(p.x)] < ROAD + r - 1.5 or river_d[int(p.y) * N + int(p.x)] < 6.0:
			continue
		var disc := w._disc(p, r + 2.5)
		if disc.any(func(c): return w.grid.is_point_solid(c)):
			continue
		var k := WOOD if dice.randf() < shape.wood + 0.2 else CLIFF
		for c in w._disc(p, r):
			_put(c, k)
		n += 1


# --------------------------------------------------------------- can one walk?
func _flood() -> Dictionary:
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
	return seen


func _connect(goals: Array) -> void:
	var seen := _flood()
	if goals.any(func(g): return not seen.has(Vector2i(g))):
		# every place lies on a road: open those from end to end, over a dam if there is no bridge
		for y in N:
			for x in N:
				if road_d[y * N + x] < 2.2:
					_put(Vector2i(x, y), OPEN)
		things = things.filter(func(t): return w._disc(t.p, t.r * 0.6).all(func(c): return kind[c.y * N + c.x] == THING))
		seen = _flood()
	# shut pockets nobody can walk to
	for y in range(4, N - 4):
		for x in range(4, N - 4):
			var c := Vector2i(x, y)
			if not w.grid.is_point_solid(c) and not seen.has(c):
				_put(c, CLIFF)
