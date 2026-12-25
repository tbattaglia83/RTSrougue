class_name HiveMemory
extends RefCounted
## What the hive knows of the player. It lives under the same fog of war as the player does: a thing counts
## only after one of the hive's own units or buildings had it in sight. That goes for the place where the
## ship came down and for chests too: it has to go and find them.

const FRESH := 90.0        # seconds before a unit that was seen no longer counts
const SPOT := 16.0         # size of the squares the hive keeps watch by

var w: World
var known := {}            # id -> {type, pos, t, building}
var chests := {}           # the chests it has seen
var finds := {}            # and the other things that lie about
var looked := {}           # square -> when it was last in sight


## Takes in everything in sight now.
func look() -> void:
	glance(0, 1)
	sort_out(0.0)


## Every n-th unit and building, from the i-th on: the horde looks round bit by bit.
func glance(i: int, n: int) -> void:
	for k in range(i, w.ents.size(), n):
		var e: Entity = w.ents[k]
		if e.team == DB.ENEMY:
			if not e.dead and not _outlaw(e):
				var sq := _square(e.pos)
				if e.pos.distance_to(_middle(sq)) < SPOT * 0.45:
					looked[sq] = w.time
		elif not e.dead and not e.inside and sees(e.pos, e.radius):
			known[e.id] = {type = e.type, pos = e.pos, t = w.time, building = e.is_building}


## Chests and finds in sight, and what is not where it was. `late`: how old the last look may be.
func sort_out(late: float) -> void:
	for c in w.chests:
		if not chests.has(c.id) and sees(c.pos, 0.0):
			chests[c.id] = true
	for f in w.finds:
		if not finds.has(f.id) and sees(f.pos, 0.0):
			finds[f.id] = true
	for id in known.keys():
		var k: Dictionary = known[id]
		if w.time - k.t <= late:
			continue
		if not k.building:
			# a unit that died or left while in sight is known to be gone; any other is remembered for a while
			if w.time - k.t > FRESH or (w.time - k.t < 1.5 and not w.by_id.has(id)):
				known.erase(id)
		elif sees(k.pos, 0.0):
			known.erase(id)       # it stood here and does not any more


## Is this place in sight of anything of the hive?
func sees(p: Vector2, r: float) -> bool:
	return w.watched(p, r, DB.ENEMY)


## Bandits don't tell the horde anything.
func _outlaw(e: Entity) -> bool:
	return e is Unit and e.bandit


func _square(p: Vector2) -> Vector2i:
	return Vector2i(p / SPOT)


## Has it found something to attack?
func found() -> bool:
	return known.values().any(func(k): return (k.building and not DB.BUILDINGS[k.type].has("wall")) or k.type == "villager")


## Where a scout at `from` should go next: long unseen, not far, and with some luck. Squares with a known
## building count double. Sending someone counts as looking, so that two scouts don't go to one place.
func blind_spot(from: Vector2) -> Vector2:
	var watched := {}
	for k in known.values():
		if k.building:
			watched[_square(k.pos)] = true
	var best := Vector2i(0, 0)
	var most := -INF
	for x in int(World.SIZE / SPOT):
		for y in int(World.SIZE / SPOT):
			var sq := Vector2i(x, y)
			var age: float = minf(w.time - looked.get(sq, -300.0), 300.0) * (2.0 if watched.has(sq) else 1.0)
			var score := age - _middle(sq).distance_to(from) * 1.5 + randf() * 40.0
			if score > most:
				most = score
				best = sq
	looked[best] = w.time
	return w.nearest_free(_middle(best))


func _middle(sq: Vector2i) -> Vector2:
	return (Vector2(sq) + Vector2(0.5, 0.5)) * SPOT


## How the known army and defences divide over what they are, each 0..1, or {} while too little is known.
func shares() -> Dictionary:
	var sum := {front = 0.0, foot = 0.0, tank = 0.0, air = 0.0, wall = 0.0}
	var all := 0.0
	for k in known.values():
		var kind: String = {footman = "front", marshal = "front", crossbow = "foot", friar = "foot", wizard = "foot", ranger = "foot", archmage = "foot", wagon = "tank", owl = "air", watchtower = "wall", catapult = "wall"}.get(k.type, "")
		if kind != "":
			var size: float = 2.0 if k.building else _weight(k.type)
			sum[kind] += size
			all += size
	if all < 5.0:
		return {}
	for kind in sum:
		sum[kind] /= all
	return sum


static func _weight(type: String) -> float:
	return 4.0 if DB.UNITS[type].has("hero") else float(DB.UNITS[type].supply)


## The stage's own mix, leaning towards what beats the army it has seen.
func counter(mix: Dictionary) -> Dictionary:
	var s := shares()
	if s.is_empty():
		return mix
	var lean := {
		goblin = 1.0 - 0.4 * s.tank - 0.6 * s.air - 0.5 * s.front,       # splash and swords kill them, and they can't reach flyers
		raider = 1.0 + 1.2 * s.foot + 0.6 * s.wall - 0.4 * s.tank - 0.8 * s.air,     # a door against bolts
		potter = 1.0 + 0.4 * s.foot + 2.0 * s.air - 0.4 * s.front,       # shields stop pots
		tusker = 1.0 + 0.8 * s.foot + 0.6 * s.wall - 0.7 * s.air + 0.8 * s.front,
		shaman = 1.0 + 0.5 * s.front + 0.5 * s.wall,
		vulture = 1.0 + 2.5 * s.tank + 1.0 * s.air + 1.5 * s.front,          # wagons, catapults and swords can't reach up
	}
	var out := {}
	for t in mix:
		out[t] = mix[t] * lean.get(t, 1.0)
	return out


## How well guarded a place is, as far as the hive knows.
func guard(p: Vector2) -> float:
	var sum := 0.0
	for k in known.values():
		var gun: bool = k.type in ["watchtower", "catapult"]
		if (gun or (not k.building and k.type != "villager")) and k.pos.distance_to(p) < 12.0:
			sum += 2.0 if gun else _weight(k.type)
	return sum


## The known places worth attacking, best first: much to break and little to guard it.
func targets(only_rigs := false) -> Array:
	var out := []
	for k in known.values():
		var worth := 0.0
		if k.type == "villager":
			worth = 1.5
		elif k.building and not only_rigs:
			worth = 3.0 if k.type == "keep" else 0.0 if DB.BUILDINGS[k.type].has("wall") else (2.0 if DB.BUILDINGS[k.type].has("trains") else 1.0)
		if worth > 0.0:
			out.append({pos = k.pos, score = worth / (4.0 + guard(k.pos))})
	out.sort_custom(func(a, b): return a.score > b.score)
	return out
