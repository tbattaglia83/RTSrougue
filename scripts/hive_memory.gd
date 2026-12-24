class_name HiveMemory
extends RefCounted
## What the hive knows of the player. It lives under the same fog of war as the player does: a thing counts
## only after one of the hive's own units or buildings had it in sight. The one thing it knows from the
## start is where the ship came down, because the whole valley saw that.

const FRESH := 90.0        # seconds before a unit that was seen no longer counts
const SPOT := 16.0         # size of the squares the hive keeps watch by

var w: World
var known := {}            # id -> {type, pos, t, building}
var looked := {}           # square -> when it was last in sight


## Takes in everything in sight now.
func look() -> void:
	for e in w.ents:
		if e.team == DB.ENEMY:
			if not e.dead:
				looked[_square(e.pos)] = w.time
		elif not e.dead and sees(e.pos, e.radius):
			known[e.id] = {type = e.type, pos = e.pos, t = w.time, building = e.is_building}
	for id in known.keys():
		var k: Dictionary = known[id]
		if k.t == w.time:
			continue
		if not k.building:
			# a unit that died or left while in sight is known to be gone; any other is remembered for a while
			if w.time - k.t > FRESH or (w.time - k.t < 1.5 and not w.by_id.has(id)):
				known.erase(id)
		elif sees(k.pos, 0.0):
			known.erase(id)       # it stood here and does not any more


## Is this place in sight of anything of the hive?
func sees(p: Vector2, r: float) -> bool:
	return w.near(p, 14.0, DB.ENEMY).any(func(e): return not e.dead and e.pos.distance_to(p) <= e.d.sight + r)


func _square(p: Vector2) -> Vector2i:
	return Vector2i(p / SPOT)


## Where a scout should go: the place it knows least about, its landing spot counting most.
func blind_spot() -> Vector2:
	var best := World.START
	var most := (w.time - _seen_at(World.START)) * 2.0
	var places := []
	for n in w.nodes:
		if n.kind == "ore" and n.amount > 0:
			places.append(n.pos)      # whoever wants to expand has to go to the ore
	for k in known.values():
		if k.building:
			places.append(k.pos)
	for p in places:
		var age: float = w.time - _seen_at(p)
		if age > most:
			most = age
			best = p
	return best


func _seen_at(p: Vector2) -> float:
	return looked.get(_square(p), -30.0)


## How the known army and defences divide over what they are, each 0..1, or {} while too little is known.
func shares() -> Dictionary:
	var sum := {foot = 0.0, tank = 0.0, air = 0.0, wall = 0.0}
	var all := 0.0
	for k in known.values():
		var kind: String = {trooper = "foot", mender = "foot", crawler = "tank", gunship = "air", turret = "wall", mortar = "wall"}.get(k.type, "")
		if kind != "":
			var size: float = 2.0 if k.building else float(DB.UNITS[k.type].supply)
			sum[kind] += size
			all += size
	if all < 5.0:
		return {}
	for kind in sum:
		sum[kind] /= all
	return sum


## The stage's own mix, leaning towards what beats the army it has seen.
func counter(mix: Dictionary) -> Dictionary:
	var s := shares()
	if s.is_empty():
		return mix
	var lean := {
		skitter = 1.0 - 0.4 * s.tank - 0.6 * s.air,       # splash kills them, and they can't reach flyers
		spitter = 1.0 + 0.4 * s.foot + 2.0 * s.air,
		brute = 1.0 + 0.8 * s.foot + 0.6 * s.wall - 0.7 * s.air,
		wasp = 1.0 + 2.5 * s.tank + 1.0 * s.air,          # Crawlers and Mortars can't shoot up
	}
	var out := {}
	for t in mix:
		out[t] = mix[t] * lean.get(t, 1.0)
	return out


## How well guarded a place is, as far as the hive knows.
func guard(p: Vector2) -> float:
	var sum := 0.0
	for k in known.values():
		var gun: bool = k.type in ["turret", "mortar"]
		if (gun or (not k.building and k.type != "worker")) and k.pos.distance_to(p) < 12.0:
			sum += 2.0 if gun else float(DB.UNITS[k.type].supply)
	return sum


## The known places worth attacking, best first: much to break and little to guard it.
func targets(only_rigs := false) -> Array:
	var out := []
	for k in known.values():
		var worth := 0.0
		if k.type == "worker":
			worth = 1.5
		elif k.building and not only_rigs:
			worth = 3.0 if k.type == "core" else (2.0 if DB.BUILDINGS[k.type].has("trains") else 1.0)
		if worth > 0.0:
			out.append({pos = k.pos, score = worth / (4.0 + guard(k.pos))})
	out.sort_custom(func(a, b): return a.score > b.score)
	return out
