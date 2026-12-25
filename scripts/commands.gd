class_name Commands
extends RefCounted
## Every player order, as plain data: a Dictionary of numbers, strings and one list of numbers.
## Always go through World.command(player, cmd). The host treats each one as if a stranger had
## sent it, so nothing here may trust a type, a number or a target.
##
##   k = "smart"    u units, x y, t target number (0 = the ground), q 1 = after the present orders
##       "attack"   the same; attack-move, or attack t
##       "stop"     u units
##       "hold"     u units
##       "ability"  u units, a ability
##       "build"    u Villagers (the nearest one goes), b building type, x y, q
##       "rally"    u buildings, x y, t resource node or 0
##       "train"    u buildings (the shortest queue takes it), b any id listed in their DB entry, n how many, 1 to 5
##       "untrain"  u buildings: takes the last unit off the longest queue; or, with i and b, the i-th one of the
##                  first building, if that is a b
##       "cancel"   u unfinished buildings: takes the first one down for a 75% refund
##       "lift"     no fields. The host's counts at once, guests need more than half of all players
##       "fly"      i 0 or 1: which of the two lands comes next (see World.decide)
##       "walls"    u Villagers, x y to x2 y2, q     a line of wall round one corner
##       "gate"     u pieces of wall                 turns them into gates
##       "tear"     u pieces of wall and gates       half the price comes back
##       "gift"     p one of the items to choose from after a land
##       "ping"     x y, i 0 = attack here, 1 = help
##       "learn"    p a power the horn can learn now
##       "horn"     i which power, x y
##       "trade"    t a merchant or shrine that someone has been to, i which offer
##       "pause"    on 1 or 0
##
## All three players own everything together, so any player may command any friendly unit.

const MAX_LIST := 400          # numbers in one order
const MAX_QUEUE := 40          # orders waiting in one unit
const FAR := 100.0             # how far off the map a click can land


static func run(w: World, player: int, cmd: Variant) -> bool:
	if not cmd is Dictionary or cmd.size() > 8 or not Run.players.has(player):
		return false
	var k: Variant = cmd.get("k")
	if not k is String:
		return false
	match k:
		"pause":
			var on: Variant = whole(cmd, "on", 0, 1)
			return on != null and w.set_pause(on == 1, player)
		"lift":
			return w.vote_lift_off(player)
		"fly":
			return w.decide(player, "fly", whole(cmd, "i", 0, 1))
		"gift":
			var p: Variant = cmd.get("p")
			return p is String and w.decide(player, "gift", p)
		"ping":
			var at: Variant = point(cmd)
			var i: Variant = whole(cmd, "i", 0, 1)
			return at != null and i != null and w.phase != World.Phase.OVER and w.ping(player, at, i)
	if w.phase != World.Phase.PLAY and w.phase != World.Phase.CLEARED:
		return false           # orders only make sense while the base is on the ground
	match k:
		"smart", "attack":
			return _go(w, cmd, k == "attack")
		"stop":
			var us := units(w, cmd)
			for u in us:
				u.orders = []
				u._begin()
			return not us.is_empty()
		"hold":
			var us := units(w, cmd)
			for u in us:
				u.give({k = "hold"})
			return not us.is_empty()
		"learn":
			var p: Variant = cmd.get("p")
			return p is String and w.decide(player, "learn", p)
		"horn":
			var i: Variant = whole(cmd, "i", 0, 1)
			var at: Variant = point(cmd)
			return i != null and at != null and w.blow_horn(i, at)
		"trade":
			var i: Variant = whole(cmd, "i", 0, 2)
			var f: Variant = _target(w, cmd)
			return i != null and f is Find and w.trade(f, i)
		"ability":
			var any := false
			var a: Variant = cmd.get("a")
			if a is String and a == "siege":
				return _dig_in(units(w, cmd).filter(func(u): return u.ability == a))
			if a is String and a == "pulse":
				return _bless(units(w, cmd).filter(func(u): return u.ability == a and u.ability_cd <= 0))
			if a is String and a == "cold":        # one Wizard a press
				return units(w, cmd).any(func(u): return u.ability == a and u.use_ability())
			for u in units(w, cmd):
				if a is String and u.ability == a and u.use_ability():
					any = true
			return any
		"build":
			return _build(w, cmd)
		"rally":
			return _rally(w, cmd)
		"train":
			return _train(w, cmd)
		"untrain":
			var bs := buildings(w, cmd).filter(func(b): return not b.queue.is_empty())
			if bs.is_empty():
				return false
			if cmd.has("i"):
				var i: Variant = whole(cmd, "i", 0, bs[0].queue.size() - 1)
				if i == null or not cmd.get("b") is String or bs[0].queue[i] != cmd.b:
					return false           # the queue has moved on meanwhile
				bs[0].cancel_at(i)
				return true
			bs.sort_custom(func(a, b): return a.queue.size() > b.queue.size())
			bs[0].cancel_last()
			return true
		"walls":
			var a: Variant = point(cmd)
			var b: Variant = point({x = cmd.get("x2"), y = cmd.get("y2")})
			var q: Variant = _whole(cmd.get("q", 0), 0, 1)
			var ws := units(w, cmd).filter(func(u): return u.is_worker() and u.orders.size() < MAX_QUEUE)
			return a != null and b != null and q != null and not ws.is_empty() and w.order_walls(a, b, ws, q == 1)
		"gate", "tear":
			var any := false
			for b in buildings(w, cmd):
				if not (w.make_gate(b) if cmd.k == "gate" else w.tear_down(b)):
					if cmd.k == "gate" and b.type == "wall":
						break
					continue
				any = true
			return any
		"cancel":
			for b in buildings(w, cmd):
				if b.progress < 1.0:
					w.cancel_building(b)
					return true
			return false
	return false


# ------------------------------------------------------------------- checking
## A whole number between lo and hi, or null. Accepts 3.0, because JSON knows no whole numbers.
static func whole(cmd: Dictionary, key: String, lo: int, hi: int) -> Variant:
	return _whole(cmd.get(key), lo, hi)


static func _whole(v: Variant, lo: int, hi: int) -> Variant:
	if v is float:
		if not is_finite(v) or v != floorf(v) or absf(v) > 1e9:
			return null
		v = int(v)
	return v if v is int and v >= lo and v <= hi else null


## The place x, y, or null.
static func point(cmd: Dictionary) -> Variant:
	var out := Vector2.ZERO
	for i in 2:
		var v: Variant = cmd.get("xy"[i])
		if not (v is float or v is int) or not is_finite(v) or v < -FAR or v > World.SIZE + FAR:
			return null
		out[i] = v
	return out


## The living friendly things in `u`, each once. Ones that died on the way here are left out.
static func _mine(w: World, cmd: Dictionary, want_buildings: bool) -> Array:
	var out := []
	var list: Variant = cmd.get("u")
	if not list is Array or list.size() > MAX_LIST:
		return out
	var had := {}
	for v in list:
		var id: Variant = _whole(v, 1, 0x7fffffff)
		if id == null or had.has(id):
			continue
		had[id] = true
		var e: Variant = w.find(id)
		if e is Entity and Entity.ok(e) and e.team == DB.PLAYER and e.is_building == want_buildings:
			out.append(e)
	return out


static func units(w: World, cmd: Dictionary) -> Array:
	return _mine(w, cmd, false)


static func buildings(w: World, cmd: Dictionary) -> Array:
	return _mine(w, cmd, true)


## What `t` points at: null for the ground, false when it is wrong, gone, or not known to the players.
static func _target(w: World, cmd: Dictionary) -> Variant:
	var id: Variant = _whole(cmd.get("t", 0), 0, 0x7fffffff)
	if id == null:
		return false
	if id == 0:
		return null
	var t: Variant = w.find(id)
	if t is Entity and Entity.ok(t) and (t.team == DB.PLAYER or t.seen):
		return t
	if (t is Chest or t is Find) and t.known and not t.opened:
		return t
	if t is ResourceNode and w.explored(t.pos):
		return t
	return false


# ------------------------------------------------------------------- orders
## One Friar a press: the one with the most friends around who need it.
static func _bless(friars: Array) -> bool:
	var best: Variant = null
	var most := -1
	for u in friars:
		var n := 0
		for e in u.w.near(u.pos, 6.0, u.team):
			if not e.is_building and e.shield < 20.0:
				n += 5 if u.w.time - e.last_hit < 3.0 else 1
		if n > most:
			most = n
			best = u
	return best != null and best.use_ability()


## A mixed group ends up the same: all dug in, or if they all were already, all rolling.
static func _dig_in(ws: Array) -> bool:
	var down := ws.any(func(u): return not u.sieged)
	var turn := ws.filter(func(u): return u.sieged != down)
	if turn.is_empty() or turn.all(func(u): return u.ability_cd > 0):
		return false
	for u in turn:
		u.ability_cd = 0.0
		u.use_ability()
	return true


static func _give(u: Unit, o: Dictionary, queue: bool) -> void:
	u.flee_ready = maxf(u.flee_ready, u.w.time + 8.0)
	if not queue or u.orders.size() < MAX_QUEUE:
		u.give(o, queue)


static func _go(w: World, cmd: Dictionary, fight: bool) -> bool:
	var us := units(w, cmd)
	var at: Variant = point(cmd)
	var t: Variant = _target(w, cmd)
	var q: Variant = _whole(cmd.get("q", 0), 0, 1)
	if us.is_empty() or at == null or q == null or (t is bool):
		return false
	var queue: bool = q == 1
	if fight and not (t is Entity and t.team == DB.ENEMY):
		spread(w, us, at, "amove", queue)
		return true
	if t is Find and t.kind == "camp":
		t = null
	if t is Chest or t is Find:
		# one unit is enough to buy it; the closest goes
		us.sort_custom(func(a, b): return a.pos.distance_to(t.pos) < b.pos.distance_to(t.pos))
		_give(us[0], {k = "buy", c = t}, queue)
		if us[0].is_worker() and is_instance_valid(us[0].gather_node):
			var n: ResourceNode = us[0].gather_node
			_give(us[0], {k = "gather", n = n, kind = n.kind, at = n.pos}, true)
		return true
	if t is ResourceNode:
		var first := true
		for u in us:
			if u.is_worker():
				var n: ResourceNode = t
				# a tree has room for one; the others take the ones around it
				if t.kind == "wood" and (not first or not w.can_reach_tree(t)):
					var other := w.nearest_node(t.pos, "wood", 12.0)
					n = other if other != null else t
				first = false
				_give(u, {k = "gather", n = n, kind = n.kind, at = n.pos}, queue)
		us = us.filter(func(u): return not u.is_worker())
	elif t is Entity and t.team == DB.ENEMY:
		for u in us:
			if u.can_hit(t):
				_give(u, {k = "attack", t = t, last = t.pos}, queue)
			else:
				_give(u, {k = "amove", p = t.pos}, queue)
		return true
	elif t is Building:
		if t.progress < 1.0 or t.hp < t.max_hp:
			for u in us:
				if u.is_worker():
					_give(u, {k = "build", b = t}, queue)
			us = us.filter(func(u): return not u.is_worker())
		elif t.type == "keep":
			for u in us:
				if u.is_worker() and u.cargo > 0:
					_give(u, {k = "gather", n = u.gather_node, kind = u.cargo_kind, at = u.pos}, queue)
			us = us.filter(func(u): return not (u.is_worker() and u.cargo > 0))
	spread(w, us, at, "move", queue)
	return true


## Sends a group to a spot in a loose block, so they don't fight over one point.
static func spread(w: World, us: Array, at: Vector2, kind: String, queue := false) -> void:
	if us.is_empty():
		return
	var mid := Vector2.ZERO
	for u in us:
		mid += u.pos
	mid /= us.size()
	var dir := (at - mid).normalized() if at.distance_to(mid) > 1.0 else Vector2.UP
	var right := dir.orthogonal()
	# swords in front, then wagons, then bows, friars last
	var row_of := func(u) -> float: return 99.0 if u.d.has("heal") else (-1.0 if u.d.proj == "melee" else 20.0 - u.d.range)
	us.sort_custom(func(a, b): return row_of.call(a) < row_of.call(b))
	# ranks as wide as the ones in them need; another kind of soldier starts a new one if the last is half full
	var area := 0.0
	for u in us:
		area += pow(u.room * 2.0 + 0.15, 2.0)
	var width := maxf(3.4, sqrt(area * 1.9))
	var ranks := [[]]
	var full := 0.0
	for i in us.size():
		var need: float = us[i].room * 2.0 + 0.15
		if full + need > width + 0.01 or (full > width * 0.5 and row_of.call(us[i]) != row_of.call(us[i - 1])):
			ranks.append([])
			full = 0.0
		ranks[-1].append(us[i])
		full += need
	var back := 0.0
	for rank in ranks:
		var deep := 0.0
		var x := 0.0
		for u in rank:
			deep = maxf(deep, u.room * 2.0 + 0.15)
			x -= u.room + 0.075
		if back > 0.0:
			back += deep * 0.5
		for u in rank:
			x += u.room + 0.075
			var p: Vector2 = at + right * x - dir * back
			x += u.room + 0.075
			if not u.air:
				p = w.nearest_free(p)
			_give(u, {k = kind, p = p}, queue)
		back += maxf(deep * 0.5, 0.01)

static func _rally(w: World, cmd: Dictionary) -> bool:
	var at: Variant = point(cmd)
	var t: Variant = _target(w, cmd)
	var any := false
	if at == null or t is bool:
		return false
	for b in buildings(w, cmd):
		if b.d.has("trains") and not b.d.has("research"):
			b.rally = at
			b.rally_node = t if t is ResourceNode else null
			any = true
	return any


static func _build(w: World, cmd: Dictionary) -> bool:
	var type: Variant = cmd.get("b")
	var at: Variant = point(cmd)
	var q: Variant = _whole(cmd.get("q", 0), 0, 1)
	var ws := units(w, cmd).filter(func(u): return u.is_worker())
	if not type is String or not DB.BUILDINGS.get(type, {}).has("gold") or at == null or q == null or ws.is_empty():
		return false
	w.why = w.cannot_afford(type)
	if w.why != "":
		return false
	at = w.snap(type, at)
	# the nearest villager builds; the others keep working
	ws.sort_custom(func(a, b): return a.pos.distance_to(at) < b.pos.distance_to(at))
	if (q == 1 and ws[0].orders.size() >= MAX_QUEUE) or not w.order_building(type, at, [ws[0]], q == 1):
		w.why = "Can't build there"
		return false
	return true


## With several buildings in the order, the one with the shortest queue goes first.
static func _train(w: World, cmd: Dictionary) -> bool:
	var type: Variant = cmd.get("b")
	var n: Variant = whole(cmd, "n", 1, 5)
	if not type is String or n == null:
		return false
	var bs := buildings(w, cmd).filter(func(b): return b.ready_to_use() and type in Building.offers(b.type))
	if bs.is_empty():
		return false
	bs.sort_custom(func(a, b): return a.queue.size() < b.queue.size())
	for i in n:
		var err: String = bs[i % bs.size()].train(type)
		if err != "":
			w.why = err
			return i > 0
	return true
