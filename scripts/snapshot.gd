class_name Snapshot
extends RefCounted
## The game as bytes, for guests in online co-op. Nothing here sends anything.
##
## Host:   var bytes := Snapshot.full(world)      when a stage starts or someone joins: everything
##         var bytes := Snapshot.update(world)    several times a second: what moves, plus the events
##                                                since the last call. Send the same bytes to all guests.
## Guest:  var world := World.guest(full_bytes)   null if they are damaged or from another version of the game
##         Snapshot.apply(world, update_bytes)    false if they are damaged, late, or from another stage
##
## An update holds the complete list of what is on the map, so a lost one does no lasting harm
## (only its events are gone). Updates that arrive after a newer one are ignored.
## The relay takes at most 64 KB a message; see tests/sync_test.gd for measured sizes.
##
## All numbers are little-endian. "share" = 0..1 as u16 / 65535. "pos" = 2 x u16, in 1/500 of a map unit.
## Type and item numbers are places in the lists of db.gd, which is why both sides must run the same version.
##
## UPDATE
##   u8  'U'   u8 VERSION   u16 stage tag   f32 world time
##   u8  phase   f32 phase time left   u8 who paused + 1 (0 = running)   u8 lift-off votes, one bit a player
##   f32 seconds to the next wave   f32 last attack on the base   2 x u8 its place
##   f32 run time   f32 run time when the unit stats were last worked out
##   i32 gold, wood, kills   u16 chests, hive chests
##   u8 count, then (u8 item, u8 how many)      the players' items, in the order they were found
##   u8 count, then (u8 item, u8 how many)      the hive's
##   u8 x, u8 y of the raid that is coming, 0 0 = none   u16 tenths of a second to finish a Keep, 0 = no hurry
##   u8 the hero's type + 1, 0 = none   f32 what it has learnt   u16 tenths of a second until it is back
##   u32 finished research, one bit for each level in DB.RESEARCH
##   twice (players, hive): u8 count, then (u8 type, u16 kills)   War Stories, as of the last work on the stats
##   u16 first number, u16 how many, then one bit each: which mines and trees are still there
##   u16 count, then for each mine and each tree that has been worked on: u16 id, u16 amount
##   u8 count, then per chest: u16 id, u8 tier + 4 if known + 8 if free, pos, u16 cost
##   choices: u8 which of two lands is picked, u8 count + u8 land each   u8 count + u8 power each that can be learnt
##            u8 count, then per power of the horn: u8 power, u16 tenths of a second until it is ready
##   u8 count, then per find: u16 id, u8 kind + 16 if known + 32 if met, pos, and for a merchant 3 x u8 item
##   u16 count, then per unit (see _put_unit), 13 bytes plus what applies
##   u16 count, then per building (see _put_building), 8 bytes plus what applies
##   u16 count, then the events (see events.gd)
##
## FULL
##   u8  'F'   u8 VERSION   u32 fingerprint of db.gd   u8 stage   u8 difficulty   u8 land + 1   i64 map seed
##   512 bytes explored fog, one bit a cell   2048 bytes blocked cells of the map, one bit each
##   u16 count, then per mine or tree: u16 id, u8 kind (1 = wood), pos, u16 amount, u16 amount at the start, u8 way in
##   u16 count, then per unit and building that flew in: u16 its number on the land before, u16 its number here
##   an UPDATE without events
## The guest builds the same map from stage and seed (scenery included), then the lists above settle
## every difference, such as rocks one PC rounded differently or things that died before it joined.

const VERSION := 9

# unit flags
const ENEMY := 1
const MOVING := 2
const SIEGED := 4        # for the boss: shell closed
const SEEN := 8
const WORKING := 16      # swinging its tool
const FLUX := 32         # carries wood, not gold
const ORDERS := 64
const SHIELD := 128
const CARGO := 256
const CHARGING := 512    # ability not ready
const DRIVE := 1024
const RECOIL := 2048
const SUMMON := 4096     # a ghost
const BURNING := 8192
const SLOWED := 16384
const INSIDE := 32768    # down in a gold mine

# building flags
const B_SEEN := 2
const B_HALF := 4        # under construction
const B_QUEUE := 8
const B_RALLY := 16
const B_TARGET := 32
const B_SUMMON := 64     # a Flat-Packed Tower

const KINDS := ["", "move", "amove", "attack", "buy", "build", "gather", "hold", "flee"]

static var _types: Array = DB.UNITS.keys() + DB.BUILDINGS.keys()
static var _items: Array = []
static var _tiers: Array = DB.CHESTS.keys()


# ------------------------------------------------------------------- small parts
static func _put_share(b: StreamPeerBuffer, v: float) -> void:
	b.put_u16(clampi(roundi(v * 65535.0), 0, 65535))


static func _share(b: StreamPeerBuffer) -> float:
	return b.get_u16() / 65535.0


static func _put_pos(b: StreamPeerBuffer, p: Vector2) -> void:
	b.put_u16(clampi(roundi(p.x * 500.0), 0, 65535))
	b.put_u16(clampi(roundi(p.y * 500.0), 0, 65535))


static func _pos(b: StreamPeerBuffer) -> Vector2:
	var x := b.get_u16() / 500.0
	return Vector2(x, b.get_u16() / 500.0)


static func _put_angle(b: StreamPeerBuffer, a: float) -> void:
	b.put_u8(roundi(fposmod(a, TAU) / TAU * 256.0) % 256)


static func _angle(b: StreamPeerBuffer) -> float:
	return b.get_u8() / 256.0 * TAU


static func _put_bag(b: StreamPeerBuffer, bag: Dictionary) -> void:
	var names := item_ids()
	b.put_u8(bag.size())
	for id in bag:
		b.put_u8(names.find(id))
		b.put_u8(mini(bag[id], 255))


static func _bag(b: StreamPeerBuffer) -> Dictionary:
	var names := item_ids()
	var out := {}
	for i in b.get_u8():
		var id := b.get_u8()
		var n := b.get_u8()
		if id < names.size():
			out[names[id]] = n
	return out


static func _put_bits(b: StreamPeerBuffer, count: int, is_on: Callable) -> void:
	for i in range(0, count, 8):
		var v := 0
		for k in 8:
			if is_on.call(i + k):
				v |= 1 << k
		b.put_u8(v)


## Different for every stage of every run, so that a late update can't land in the wrong one.
static func _tag(w: World) -> int:
	return hash([w.map_seed, w.stage_no]) & 0xffff


## Every item in db.gd, whichever tables hold them: anything there with a tier and a description.
static func item_ids() -> Array:
	if _items.is_empty():
		for table in (DB as Script).get_script_constant_map().values():
			if table is Dictionary and not table.is_empty() and table.values()[0] is Dictionary and table.values()[0].has_all(["tier", "desc"]):
				_items.append_array(table.keys())
	return _items


static func fingerprint() -> int:
	return hash([(DB as Script).get_script_constant_map(), (Choices as Script).get_script_constant_map()]) & 0xffffffff


# ------------------------------------------------------------------------ units
## u16 id, u8 type (+ 128 for a champion: then u8 trait, u8 name, u16 stolen gold), u16 flags, pos, u8 facing, u8 aim, share health
## + ORDERS (friends only): u8 kind + 16 x how many wait behind it (up to 15), 2 x u8 the place it leads to
## + SHIELD u16   + CARGO u8   + CHARGING u8 part of the recharge left, in 255ths
## + runner: u16 gold, u8 number of the item it carries + 1   + boss: u8 shell time in tenths, u8 which clip, u8 40 + 1/20 s since it began
static func _put_unit(b: StreamPeerBuffer, u: Unit) -> void:
	var shut: bool = u is Boss and u.shell_t > 0
	var kind := u.order_kind()
	var mine := u.team == DB.PLAYER
	var f := 0
	if not mine: f |= ENEMY
	if u.moving: f |= MOVING
	if u.sieged or shut: f |= SIEGED
	if u.seen: f |= SEEN
	if not u.moving and (kind == "gather" and u.mine_t > 0 or kind == "build"): f |= WORKING
	if u.cargo_kind == "wood": f |= FLUX
	if mine and not u.orders.is_empty(): f |= ORDERS
	if u.shield > 0: f |= SHIELD
	if u.cargo > 0: f |= CARGO
	if mine and u.ability_cd > 0 and u.ability != "": f |= CHARGING
	if u.drive_t > 0: f |= DRIVE
	if u.type == "boss" and u.recoil > 0.5: f |= RECOIL
	if u.summon: f |= SUMMON
	if u.burn_t > 0: f |= BURNING
	if u.slow_t > 0: f |= SLOWED
	if u.inside: f |= INSIDE
	b.put_u16(u.id)
	b.put_u8(_types.find(u.type) + (128 if u.champ != "" else 0))
	if u.champ != "":
		b.put_u8(Choices.TRAITS.keys().find(u.champ))
		b.put_u8(u.champ_no)
		b.put_u16(clampi(u.carried_credits, 0, 65535))
	b.put_u16(f)
	_put_pos(b, u.pos)
	_put_angle(b, u.facing)
	_put_angle(b, u.aim)
	_put_share(b, u.hp / u.max_hp)
	if f & ORDERS:
		var o: Dictionary = u.orders[0]
		var to: Vector2 = u.pos
		for key in ["p", "t", "b", "c"]:
			if o.has(key):
				var v: Variant = o[key]
				if v is Vector2:
					to = v
				elif is_instance_valid(v):
					to = v.pos if not v is Entity or v.seen else o.get("last", u.pos)
		b.put_u8(maxi(0, KINDS.find(kind)) + 16 * mini(15, u.orders.size() - 1))
		b.put_u8(clampi(roundi(to.x), 0, 255))
		b.put_u8(clampi(roundi(to.y), 0, 255))
	if f & SHIELD:
		b.put_u16(clampi(ceili(u.shield), 0, 65535))
	if f & CARGO:
		b.put_u8(mini(u.cargo, 255))
	if f & CHARGING:
		b.put_u8(clampi(ceili(u.ability_cd / DB.ABILITIES[u.ability].cd * 255.0), 0, 255))
	if u.type == "runner":
		b.put_u16(clampi(u.carried_credits, 0, 65535))
		b.put_u8(item_ids().find(u.carried_item) + 1)
	elif u is Boss:
		b.put_u8(clampi(ceili(u.shell_t * 10.0), 0, 255))
		b.put_u8(Boss.ACTS.find(u.act))
		b.put_u8(clampi(40 + roundi((u.w.time - u.act_at) * 20.0), 0, 255))


static func _get_unit(w: World, b: StreamPeerBuffer, here: Dictionary) -> bool:
	var id := b.get_u16()
	var ti := b.get_u8()
	var champ := -1
	var champ_no := 0
	var loot := 0
	if ti >= 128:
		ti -= 128
		champ = b.get_u8() % Choices.TRAITS.size()
		champ_no = b.get_u8()
		loot = b.get_u16()
	var f := b.get_u16()
	var at := _pos(b)
	if ti >= DB.UNITS.size():
		return false
	var type: String = _types[ti]
	var u: Unit = w.arrive(id, type, DB.ENEMY if f & ENEMY else DB.PLAYER, at)
	here[id] = true
	u.carried_credits = loot
	if champ >= 0 and u.champ == "":
		u.crown(Choices.TRAITS.keys()[champ], champ_no % (Choices.NAMES if f & ENEMY else Choices.FRIENDS).size())
	u.facing = _angle(b)
	u.aim = _angle(b)
	u.moving = f & MOVING != 0
	u.drive_t = 1.0 if f & DRIVE else 0.0
	u.summon = f & SUMMON != 0
	u.burn_t = 1.0 if f & BURNING else 0.0
	u.slow_t = 1.0 if f & SLOWED else 0.0
	u.working = f & WORKING != 0
	u.inside = f & INSIDE != 0
	u.glide_to(at, f & SEEN != 0 and not u.seen)
	u.seen = f & SEEN != 0
	u.cargo_kind = "wood" if f & FLUX else "gold"
	if f & RECOIL:
		u.recoil = 1.0
	var hp := _share(b)
	u.orders = []
	if f & ORDERS:
		var v := b.get_u8()
		var to := Vector2(b.get_u8(), 0)
		to.y = b.get_u8()
		var kind: String = KINDS[mini(v & 15, KINDS.size() - 1)]
		u.orders.append({k = kind, p = to} if kind in ["move", "amove", "attack", "buy"] else {k = kind})
		for i in v >> 4:
			u.orders.append({k = ""})
	u.shield = b.get_u16() if f & SHIELD else 0
	u.cargo = b.get_u8() if f & CARGO else 0
	u.ability_cd = b.get_u8() / 255.0 * DB.ABILITIES[u.ability].cd if f & CHARGING and u.ability != "" else 0.0
	if type == "runner":
		u.carried_credits = b.get_u16()
		var item := b.get_u8()
		u.carried_item = item_ids()[item - 1] if item > 0 and item <= item_ids().size() else ""
	elif u is Boss:
		var was: float = u.shell_t
		u.shell_t = b.get_u8() / 10.0
		var act := b.get_u8()
		var since := (b.get_u8() - 40) / 20.0
		if act < Boss.ACTS.size() and since < 5.0 and absf(w.time - since - u.act_at) > 0.3:
			u.act = Boss.ACTS[act]
			u.act_at = w.time - since
		if (was > 0) != (u.shell_t > 0):
			u.refresh_stats()
	else:
		u.sieged = f & SIEGED != 0
	_health(u, hp)
	return true


static func _health(e: Entity, share: float) -> void:
	var hp := e.max_hp * share
	if hp < e.hp - 0.5:
		e.hit_flash()
		e.last_hit = e.w.time
	e.hp = hp


# -------------------------------------------------------------------- buildings
## u16 id, u8 type, u8 flags, 2 x u8 top left cell, share health
## + B_HALF share built   + B_QUEUE u8 count, u8 place in Building.offers() each, share of the first one done
## + B_RALLY pos   + B_TARGET u16 id
static func _put_building(b: StreamPeerBuffer, e: Building) -> void:
	var f := 0
	if e.team == DB.ENEMY: f |= ENEMY
	if e.seen: f |= B_SEEN
	if e.progress < 1.0: f |= B_HALF
	if not e.queue.is_empty(): f |= B_QUEUE
	if e.rally != Vector2.INF: f |= B_RALLY
	if Entity.ok(e.target): f |= B_TARGET
	if e.summon: f |= B_SUMMON
	b.put_u16(e.id)
	b.put_u8(_types.find(e.type))
	b.put_u8(f)
	b.put_u8(e.cell.x)
	b.put_u8(e.cell.y)
	_put_share(b, e.hp / e.max_hp)
	if f & B_HALF:
		b.put_u16(clampi(floori(e.progress * 65535.0), 0, 65534))    # never "finished" too early
	if f & B_QUEUE:
		var offers := Building.offers(e.type)
		b.put_u8(e.queue.size())
		for t in e.queue:
			b.put_u8(offers.find(t))
		_put_share(b, e.train_t / e.train_time())
	if f & B_RALLY:
		_put_pos(b, e.rally)
	if f & B_TARGET:
		b.put_u16(e.target.id)


static func _get_building(w: World, b: StreamPeerBuffer, here: Dictionary) -> bool:
	var id := b.get_u16()
	var ti := b.get_u8()
	var f := b.get_u8()
	var cell := Vector2(b.get_u8(), 0)
	cell.y = b.get_u8()
	if ti < DB.UNITS.size() or ti >= _types.size():
		return false
	var type: String = _types[ti]
	var e: Building = w.arrive(id, type, DB.ENEMY if f & ENEMY else DB.PLAYER, cell + Vector2.ONE * DB.BUILDINGS[type].size * 0.5)
	here[id] = true
	e.seen = f & B_SEEN != 0
	e.summon = f & B_SUMMON != 0
	_health(e, _share(b))
	e.progress = b.get_u16() / 65535.0 if f & B_HALF else 1.0
	e.queue = []
	e.train_t = 0.0
	if f & B_QUEUE:
		var offers := Building.offers(type)
		for i in b.get_u8():
			var t := b.get_u8()
			if t >= offers.size():
				return false
			e.queue.append(offers[t])
		e.train_t = _share(b) * e.train_time()
	e.rally = _pos(b) if f & B_RALLY else Vector2.INF
	e.aim_id = b.get_u16() if f & B_TARGET else 0
	return true


# ----------------------------------------------------------------------- update
static func update(w: World) -> PackedByteArray:
	return _pack(w, w.events != null).data_array


static func _pack(w: World, with_events: bool) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.put_u8(0x55)
	b.put_u8(VERSION)
	b.put_u16(_tag(w))
	b.put_float(w.time)
	b.put_u8(w.phase)
	b.put_float(w.phase_t)
	b.put_u8(w.paused_by + 1)
	var votes := 0
	for p in w.lift_votes:
		votes |= 1 << p
	b.put_u8(votes & 0xff)
	b.put_float(w.ai.wave_t)
	b.put_float(w.under_attack_t)
	b.put_u8(clampi(roundi(w.under_attack_pos.x), 0, 255))
	b.put_u8(clampi(roundi(w.under_attack_pos.y), 0, 255))
	b.put_float(Run.time)
	b.put_float(w.stats_time)
	for v in [Run.gold, Run.wood, Run.kills]:
		b.put_32(v)
	b.put_u16(Run.chests)
	b.put_u16(Run.enemy_chests)
	_put_bag(b, Run.items)
	_put_bag(b, Run.enemy_items)
	var done := 0
	var levels := DB.RESEARCH.keys()
	for i in levels.size():
		done |= int(Run.research.has(levels[i])) << i
	var front := w.ai.front()
	b.put_u8(0 if front == Vector2.INF else clampi(roundi(front.x), 1, 255))
	b.put_u8(0 if front == Vector2.INF else clampi(roundi(front.y), 1, 255))
	b.put_u16(clampi(ceili(w.keep_t * 10.0), 0, 65535))
	b.put_u8(_types.find(Run.hero) + 1)
	b.put_float(Run.hero_xp)
	b.put_u16(clampi(ceili(w.hero_t * 10.0), 0, 65535))
	b.put_u32(done)
	for ranks: Dictionary in w.stats_vets:
		b.put_u8(ranks.size())
		for t in ranks:
			b.put_u8(_types.find(t))
			b.put_u16(mini(ranks[t], 65535))
	_put_nodes(b, w)
	b.put_u8(w.chests.size())
	for c in w.chests:
		b.put_u16(c.id)
		b.put_u8(_tiers.find(c.tier) + (4 if c.known else 0) + (8 if c.free_reward else 0))
		_put_pos(b, c.pos)
		b.put_u16(clampi(c.cost, 0, 65535))
	_put_choices(b, w)
	var us := w.ents.filter(func(e): return not e.is_building)
	b.put_u16(us.size())
	for u in us:
		_put_unit(b, u)
	b.put_u16(w.ents.size() - us.size())
	for e in w.ents:
		if e.is_building:
			_put_building(b, e)
	if with_events:
		b.put_u16(w.events.count)
		b.put_data(w.events.take())
	else:
		b.put_u16(0)
	return b


static func _put_choices(b: StreamPeerBuffer, w: World) -> void:
	b.put_u8(w.offer_pick)
	for list in [[w.offers, Choices.LANDS], [w.learn, Choices.HORNS]]:
		b.put_u8(list[0].size())
		for k in list[0]:
			b.put_u8(list[1].keys().find(k))
	b.put_u8(w.gifts.size())
	for i in w.gifts:
		b.put_u8(item_ids().find(i))
	b.put_u8(Run.horns.size())
	for h in Run.horns:
		b.put_u8(Choices.HORNS.keys().find(h))
		b.put_u16(ceili(w.horn_left(h) * 10.0))
	b.put_u8(w.finds.size())
	for f in w.finds:
		b.put_u16(f.id)
		b.put_u8(Choices.FINDS.keys().find(f.kind) + (16 if f.known else 0) + (32 if f.met else 0))
		_put_pos(b, f.pos)
		if f.kind == "merchant":
			for i in 3:
				b.put_u8(item_ids().find(f.goods[i]))


static func _get_choices(b: StreamPeerBuffer, w: World) -> bool:
	w.offer_pick = b.get_u8()
	var lists := []
	for table in [Choices.LANDS, Choices.HORNS]:
		var l := []
		for i in b.get_u8():
			var k := b.get_u8()
			if k >= table.size():
				return false
			l.append(table.keys()[k])
		lists.append(l)
	w.offers = lists[0]
	w.learn = lists[1]
	w.gifts = []
	for i in b.get_u8():
		var it := b.get_u8()
		if it >= item_ids().size():
			return false
		w.gifts.append(item_ids()[it])
	Run.horns = []
	for i in b.get_u8():
		var h := b.get_u8()
		var left := b.get_u16() / 10.0
		if h >= Choices.HORNS.size():
			return false
		Run.horns.append(Choices.HORNS.keys()[h])
		w.horn_ready[Run.horns[-1]] = w.time + left
	var there := {}
	for i in b.get_u8():
		var id := b.get_u16()
		var v := b.get_u8()
		var at := _pos(b)
		if v & 15 >= Choices.FINDS.size():
			return false
		var f := w.arrive_find(id, Choices.FINDS.keys()[v & 15], at)
		there[id] = true
		f.known = v & 16 != 0
		f.met = v & 32 != 0
		f.visible = f.known
		if f.kind == "merchant":
			f.goods = []
			for k in 3:
				f.goods.append(item_ids()[b.get_u8() % item_ids().size()])
	for f in w.finds.duplicate():
		if not there.has(f.id):
			w.finds.erase(f)
			w.by_id.erase(f.id)
			f.use_up()
	return true


## Hundreds of trees, and nearly all of them untouched: a bit for each is enough.
static func _put_nodes(b: StreamPeerBuffer, w: World) -> void:
	var first := 0xffff
	var last := 0
	var there := {}
	var worked := []
	for n in w.nodes:
		first = mini(first, n.id)
		last = maxi(last, n.id)
		there[n.id] = true
		if n.kind == "gold" or n.amount != n.full:
			worked.append(n)
	var count := maxi(0, last - first + 1)
	b.put_u16(first)
	b.put_u16(count)
	_put_bits(b, count, func(i): return there.has(first + i))
	b.put_u16(worked.size())
	for n in worked:
		b.put_u16(n.id)
		b.put_u16(clampi(n.amount, 0, 65535))


static func _get_nodes(b: StreamPeerBuffer, w: World) -> void:
	var first := b.get_u16()
	var count := b.get_u16()
	var bits: PackedByteArray = b.get_data((count + 7) / 8)[1]
	for n in w.nodes.duplicate():
		var i: int = n.id - first
		if i < 0 or i >= count or i >> 3 >= bits.size() or not (bits[i >> 3] >> (i & 7)) & 1:
			w.remove_node3(n, true)
		elif n.kind == "wood":
			n.set_amount(n.full)
	for i in b.get_u16():
		var n: Variant = w.find(b.get_u16())
		var amount := b.get_u16()
		if n is ResourceNode:
			n.set_amount(amount)


static func apply(w: World, bytes: PackedByteArray) -> bool:
	if not is_instance_valid(w) or not w.puppet or not w.is_node_ready():
		return false
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	return _unpack(w, b)


static func _unpack(w: World, b: StreamPeerBuffer) -> bool:
	if b.get_available_bytes() < 80 or b.get_u8() != 0x55 or b.get_u8() != VERSION or b.get_u16() != _tag(w):
		return false
	var time := b.get_float()
	if time < w.host_time - 0.001:
		return false
	w.clock(time)
	var phase := b.get_u8()
	var phase_t := b.get_float()
	var paused_by := b.get_u8() - 1
	var votes := b.get_u8()
	w.lift_votes = {}
	for p in 8:
		if votes & (1 << p):
			w.lift_votes[p] = true
	w.ai.wave_t = b.get_float()
	w.under_attack_t = b.get_float()
	w.under_attack_pos.x = b.get_u8()
	w.under_attack_pos.y = b.get_u8()
	var run_time := b.get_float()
	var stats_time := b.get_float()
	Run.gold = b.get_32()
	Run.wood = b.get_32()
	Run.kills = b.get_32()
	Run.chests = b.get_u16()
	Run.enemy_chests = b.get_u16()
	var bag := _bag(b)
	var hive_bag := _bag(b)
	var front := Vector2(b.get_u8(), 0)
	front.y = b.get_u8()
	w.ai.told = front if front != Vector2.ZERO else Vector2.INF
	w.keep_t = b.get_u16() / 10.0
	var leads := b.get_u8()
	Run.hero = _types[leads - 1] if leads > 0 and leads <= DB.UNITS.size() else ""
	var level := Run.hero_level()
	Run.hero_xp = b.get_float()
	w.hero_t = b.get_u16() / 10.0
	if Run.hero_level() != level and w.hero():
		w.hero().refresh_stats()
	var done := b.get_u32()
	var levels := DB.RESEARCH.keys()
	Run.research = {}
	for i in levels.size():
		if done & (1 << i):
			Run.research[levels[i]] = true
	for team in 2:
		var ranks := {}
		for i in b.get_u8():
			var t := b.get_u8()
			var kills := b.get_u16()
			if t < DB.UNITS.size():
				ranks[_types[t]] = kills
		Run.veterans[team] = ranks
	# the hive grows with time: use the very moment at which the host worked it out
	Run.time = stats_time
	if bag != Run.items or hive_bag != Run.enemy_items:
		Run.items = bag
		Run.enemy_items = hive_bag
		Run.items_changed.emit()         # the world listens to this too
	elif stats_time != w.stats_time:
		w.recalc_stats()
	Run.time = run_time
	var good := true
	var here := {}
	_get_nodes(b, w)
	for i in b.get_u8():
		var id := b.get_u16()
		var f := b.get_u8()
		var at := _pos(b)
		var cost := b.get_u16()
		if f & 3 >= _tiers.size():
			good = false
			break
		here[id] = true
		var c := w.arrive_chest(id, _tiers[f & 3], at)
		c.cost = cost
		c.known = f & 4 != 0
		c.free_reward = f & 8 != 0
		c.visible = c.known
	good = good and _get_choices(b, w)
	if good:
		for i in b.get_u16():
			if b.get_available_bytes() < 13 or not _get_unit(w, b, here):
				good = false
				break
	if good:
		for i in b.get_u16():
			if b.get_available_bytes() < 8 or not _get_building(w, b, here):
				good = false
				break
	if not good:
		return false
	# events before the clean-up: what died has to be there to explode
	good = Events.play(w, b, b.get_u16())
	for c in w.chests.duplicate():
		if not here.has(c.id):
			w.chests.erase(c)
			w.by_id.erase(c.id)
			c.open()
	for e in w.ents.duplicate():
		if not here.has(e.id):
			w.drop(e, false)
	w._count_beacons()
	w.enter_phase(phase, phase_t)
	w.show_pause(paused_by)
	return good


# ------------------------------------------------------------------------- full
static func full(w: World) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(0x46)
	b.put_u8(VERSION)
	b.put_u32(fingerprint())
	b.put_u8(w.stage_no)
	b.put_u8(Run.difficulty)
	b.put_u8(Choices.LANDS.keys().find(w.twist) + 1)
	b.put_64(w.map_seed)
	_put_bits(b, World.FOG * World.FOG, func(i): return w._explored[i] == 1)
	_put_bits(b, World.SIZE * World.SIZE, func(i): return w.grid.is_point_solid(Vector2i(i % World.SIZE, i / World.SIZE)))
	b.put_u16(w.nodes.size())
	for n in w.nodes:
		b.put_u16(n.id)
		b.put_u8(int(n.kind == "wood"))
		_put_pos(b, n.pos)
		b.put_u16(n.amount)
		b.put_u16(n.full)
		_put_angle(b, n.way.angle())
	b.put_u16(w.came.size())
	for was in w.came:
		b.put_u16(was)
		b.put_u16(w.came[was])
	b.put_data(_pack(w, false).data_array)
	return b.data_array


static func _open_full(bytes: PackedByteArray) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	if bytes.size() < 2600 or b.get_u8() != 0x46 or b.get_u8() != VERSION or b.get_u32() != fingerprint():
		return null
	return b


## The stage a full snapshot is about, or 0 when it can't be used here.
static func stage_of(bytes: PackedByteArray) -> int:
	var b := _open_full(bytes)
	var s := b.get_u8() if b else 0
	return s if s <= DB.STAGES.size() else 0


## Called by a guest's world before it builds its map.
static func begin(w: World, bytes: PackedByteArray) -> void:
	var b := _open_full(bytes)
	Run.stage = b.get_u8()
	Run.difficulty = clampi(b.get_u8(), 0, DB.DIFFICULTY.size() - 1)
	var land := b.get_u8()
	Run.land = Choices.LANDS.keys()[land - 1] if land > 0 and land <= Choices.LANDS.size() else ""
	w.map_seed = b.get_64()


## Called by a guest's world after it has built its map.
static func finish(w: World, bytes: PackedByteArray) -> bool:
	var b := _open_full(bytes)
	b.seek(17)
	for i in range(0, World.FOG * World.FOG, 8):
		var v := b.get_u8()
		for k in 8:
			w._explored[i + k] = (v >> k) & 1
	# the blocked cells come last, because everything created below blocks and frees cells too
	var solid := b.get_data(World.SIZE * World.SIZE / 8)[1] as PackedByteArray
	var keep := {}
	for i in b.get_u16():
		var id := b.get_u16()
		var kind := "wood" if b.get_u8() == 1 else "gold"
		var at := _pos(b)
		var amount := b.get_u16()
		var most := b.get_u16()
		w.arrive_node(id, kind, at, most, Vector2.from_angle(_angle(b))).set_amount(amount)
		keep[id] = true
	for n in w.nodes.duplicate():
		if not keep.has(n.id):
			w.remove_node3(n)
	for i in b.get_u16():
		var was := b.get_u16()
		w.came[was] = b.get_u16()
	var ok := _unpack(w, b)
	for i in World.SIZE * World.SIZE:
		w.grid.set_point_solid(Vector2i(i % World.SIZE, i / World.SIZE), (solid[i >> 3] >> (i & 7)) & 1 == 1)
	return ok


# --------------------------------------------------------------------- commands
## An order as bytes, for the way to the host. bytes_to_var never builds objects, and
## World.command checks everything else, so the host can feed it whatever arrives.
static func pack_command(cmd: Dictionary) -> PackedByteArray:
	return var_to_bytes(cmd)


static func unpack_command(bytes: PackedByteArray) -> Variant:
	return bytes_to_var(bytes) if bytes.size() >= 4 and bytes.size() < 16000 else null
