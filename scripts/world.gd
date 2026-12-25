class_name World
extends Node3D
## One stage: the map, everything on it, and the rules. Simulated at 30 steps a second.

signal message(text: String, color: Color)
signal item_found(id: String, enemy: bool)
signal stage_done              # the base has left the planet
signal run_over(won: bool)
signal cleared
signal boss_spawned(b: Unit)
signal pause_changed(on: bool, player: int)
signal ordered(cmd: Dictionary)          # guests only: this order has to go to the host
signal refused(text: String)             # guests only: the host turned one down, for this reason (may be "")

const SIZE := 128
const START := Vector2(28.5, 99.5)   # centre of the first Keep on every map
const FOG := 64
const HELP_R := 12.0        # who hears a friend that is hit
const LEAVE_TIME := 90.0

const GLOW := [Color("3d9bff"), Color("ff3a28")]   # item effects, per side
const MAGIC := [Color("6fd0ff"), Color("8dff4a")]    # spells, per side
const MAX_EXTRA := 260       # bombs, daggers, missiles and blasts in the air at once
const BIG_HIT := 30.0            # and more in a big fight
const MAX_GHOSTS := 16       # per side

enum Phase { LANDING, PLAY, CLEARED, LIFTOFF, OVER }

var phase := Phase.LANDING
var phase_t := 0.0
var time := 0.0
var step := 0
var _turn := 0
var stage: Dictionary
var stats := [{}, {}]
var ents: Array = []
var nodes: Array = []                  # gold mines and trees
var pockets := {}                      # cells that trees and rocks close in; opened when a tree there falls
var _spill := 0.0                      # part of a gold piece left over from the Beacon towers' bonus
var chests: Array = []
var finds: Array = []                  # merchants, shrines, cages and so on, see Find
var twist := ""                        # what is special about this land, see Choices.LANDS
var sight_k := 1.0                     # how far everyone sees, as a share
var offers: Array = []                 # once the land is won: the two to choose from
var gifts: Array = []                  # after a land: three items, one of them comes along
var offer_pick := 0
var learn: Array = []                  # powers of the horn that can be learnt now
var horn_ready := {}                   # power -> world time at which it can be blown again
var votes := {}                        # what is decided -> {player: choice}
var map_seed := -1                     # stage + this number give the same map in every copy; -1 = pick one
var stage_no := 1
var by_id := {}                        # number -> entity, resource node or chest
var _shown := {}                       # item -> when it last gave a sign
var came := {}                         # number on the land before -> number here, for all that flew in
var _next_id := 1
var fx: Fx
var events: Events                     # what guests have to be told; only while hosting
var puppet := false                    # a guest's copy: no rules, only what the host reports
var host_time := -1.0                  # guests: world time of the newest report
var stats_time := 0.0                  # run time at which `stats` were worked out
var _full := PackedByteArray()
var _gap := 0.15                       # guests: seconds between reports
var stats_vets := [{}, {}]             # Run.veterans at that time
var ai: EnemyAI
var boss: Unit = null
var grid := AStarGrid2D.new()           # what is blocked for the orcs and for builders
var ways := AStarGrid2D.new()           # the same for the players' side: gates are open
var rough := AStarGrid2D.new()          # the same as if no wall stood: where the orcs would like to walk
var walls := 0                          # pieces of wall and gates on the map
var blocked_build := {}                # cells too close to resources
var projectiles: Array = []
var bolts: Array = []                  # crossbow bolts and lances in the air: [time left, target, who shot, damage, team, place]
var keep_t := 0.0                      # the last Keep has fallen: seconds left to finish another, else 0
var under_attack_t := -99.0
var under_attack_pos := Vector2.ZERO
var enemy_seen := {}                   # enemy buildings scouted so far

var _cells := [[], []]                 # per team: 32 x 32 lists of entities, 4 units a side
var _used := [[], []]
const SMALL := 0.85                     # elbow room of the biggest unit that counts as small
var _crowd := _lists(64 * 64)          # small units on foot: 64 x 64 lists, 2 units a side
var _bulky := _lists(32 * 32)          # big ones, in cells of 4 units
var _flying := _lists(32 * 32)
var _crowd_used: Array = []
var _homes := [[], []]                 # Keeps, Great halls and War tents
var _region := [PackedByteArray(), PackedByteArray()]     # 1 where a team is, in squares of 16 units
var quiet := false                     # find_target saw nobody for 16 units around
var _indexed := 0                      # steps the lists may still be used
var hero_t := 0.0                      # the hero has fallen: seconds until it is back, else 0
var _bursts: Array = []
var _chained := false                  # a Explosive Porridge burst is landing: its victims don't burst
var _path_budget := 0
var _strike_t := [0.0, 0.0]             # Angry Weather, per side
var _scale_t := 10.0
var _stats_dirty := false
var _kill_times := [[], []]            # Red Mist, per side
var _number_t := -9.0
var _dice_t := -9.0
var _flags: Array = []
var _flag_t := 0.0
var _vis_t := 0.0
var _vision := PackedByteArray()       # 1 where the player sees now
var _fog := PackedByteArray()          # smoothed brightness, 0..255
var _explored := PackedByteArray()
var _fog_tex: ImageTexture
var _stamps := {}
var _offsets := {}
var ground_mat: ShaderMaterial
var land: Land                         # the shape of the map: ridges, roads, river, landmarks


## A copy of the host's world for a guest, from Snapshot.full(). Add it to the tree like any other.
## Null if the bytes are damaged or come from another version of the game.
static func guest(full: PackedByteArray) -> World:
	if Snapshot.stage_of(full) == 0:
		return null
	var w := World.new()
	w.puppet = true
	w._full = full
	return w


func _ready() -> void:
	if puppet:
		Snapshot.begin(self, _full)
	stage_no = Run.stage
	twist = Run.land
	stage = Choices.twist(Run.stage_data(), twist)
	sight_k = Choices.SOUP if twist == "soup" else 1.0
	Run.beacons = 0
	if Run.hosting and not puppet:
		events = Events.new()
		events.setup(self)
		var tap := Events.Tap.new()
		tap.ev = events
		fx = tap
	else:
		fx = Fx.new()
	add_child(fx)
	for team in 2:
		_region[team].resize(64)
		for i in 1024:
			_cells[team].append([])
	recalc_stats()
	Run.items_changed.connect(recalc_stats)
	_vision.resize(FOG * FOG)
	_fog.resize(FOG * FOG)
	_explored.resize(FOG * FOG)
	for g in [grid, ways, rough]:
		g.region = Rect2i(0, 0, SIZE, SIZE)
		g.offset = Vector2(0.5, 0.5)
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
	ai = EnemyAI.new()
	ai.w = self
	if map_seed < 0:
		map_seed = Run.map_seed if Run.map_seed >= 0 else randi()
	var gen := MapGen.new()
	gen.build(self)
	land = gen.land
	_make_fog_quad()
	if puppet:
		Snapshot.finish(self, _full)
		_full.clear()
	else:
		_land()


# -------------------------------------------------------------- player orders
var why := ""                          # why the last order was refused, for the player; may be ""
var paused_by := -1                    # the player who paused, or -1
var lift_votes := {}                   # player -> true


## The one way for players to change anything. `cmd` is plain data, see commands.gd.
func command(player: int, cmd: Variant) -> bool:
	why = ""
	if puppet:
		ordered.emit(cmd)
		return true
	if events:
		events.open()
	var ok := Commands.run(self, player, cmd)
	if events:
		if not ok and player != Run.me:
			events.refuse(player, why)
		if ok:
			events.ordered(player, cmd)
		events.close()
	return ok


## Marks where another player sent something, with their name.
func show_order(player: int, at: Vector2) -> void:
	var col: Color = UI.PLAYERS[player % UI.PLAYERS.size()]
	fx.ring_burst(at, 1.3, col, 0.8)
	fx.text(Vector3(at.x, 0.5, at.y), Run.player_name(player), col)


## What is missing for this building, or "".
func cannot_afford(type: String) -> String:
	var b := DB.info(type)
	if b.has("needs") and not has_ready(b.needs):
		return "Build a %s first" % DB.info(b.needs).name
	if not Run.can_afford(b):
		return "Not enough %s" % ("gold" if Run.gold < b.gold else "wood")
	return ""


## Anyone may stop the game for everyone, and anyone may start it again.
func set_pause(on: bool, player: int) -> bool:
	if on == (paused_by >= 0) or (on and phase == Phase.OVER):
		return false
	paused_by = player if on else -1
	get_tree().paused = on
	pause_changed.emit(on, player)
	if Run.players.size() > 1:
		message.emit("%s %s the game" % [Run.player_name(player), "paused" if on else "resumed"], Color("ffc04d"))
	return true


## The host leaves at once. Guests need more than half of all players.
func vote_lift_off(player: int) -> bool:
	if not can_lift_off():
		return false
	lift_votes[player] = true
	var votes := lift_votes.keys().filter(func(p): return Run.players.has(p)).size()
	if player == 0 or votes * 2 > Run.players.size():
		lift_off()
	else:
		message.emit("%s wants to lift off (%d of %d)" % [Run.player_name(player), votes, Run.players.size() / 2 + 1], Color("ffc04d"))
	return true


## Where to fly and what to learn are for the whole group: the host's word counts at once, that of guests
## when more than half of all players say the same.
func decide(player: int, what: String, choice: Variant) -> bool:
	if what == "gift":
		if phase != Phase.CLEARED or not choice in gifts:
			return false
	elif (what == "fly" and (phase != Phase.CLEARED or not choice is int or choice < 0 or choice >= offers.size())) or (what == "learn" and not choice in learn):
		return false
	votes.get_or_add(what, {})[player] = choice
	var same: int = votes[what].keys().filter(func(p): return Run.players.has(p) and typeof(votes[what][p]) == typeof(choice) and votes[what][p] == choice).size()
	if player != 0 and same * 2 <= Run.players.size():
		message.emit("%s is for \"%s\" (%d of %d)" % [Run.player_name(player), Choices.LANDS[offers[choice]].name if what == "fly" else DB.item(choice).name if what == "gift" else Choices.HORNS[choice].name, same, Run.players.size() / 2 + 1], Color("ffc04d"))
		return true
	votes.erase(what)
	if what == "fly":
		offer_pick = choice
	elif what == "gift":
		_take_gift(choice)
	else:
		Run.horns.append(choice)
		learn = Choices.horns_offered(map_seed)
		message.emit("The horn of command knows \"%s\" now" % Choices.HORNS[choice].name, Color("ffc04d"))
		Sfx.play("quill")
	return true


## One of the three things the horde has left behind.
func _take_gift(id: String) -> void:
	gifts = []
	votes.erase("gift")
	Run.add_item(id)
	item_found.emit(id, false)
	Sfx.play("chest_small")


# ------------------------------------------------------------------- pings
const PINGS := [{text = "Attack here", icon = "ping_attack", sound = "ping_attack", color = Color("ff5a4a")}, {text = "Help!", icon = "ping_help", sound = "ping_help", color = Color("5ab8ff")}]
const PING_TIME := 7.0                 # seconds that one stays on the map
var pings: Array = []                  # {p, i, who, t = when it came, in seconds of the real clock}


## A player points at a place for the others.
func ping(player: int, at: Vector2, i: int) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if pings.any(func(x): return x.who == player and now - x.t < 0.5):
		return false
	show_ping(player, at, i)
	if events:
		events.ping(player, at, i)
	message.emit("%s: %s" % [Run.player_name(player), PINGS[i].text], PINGS[i].color)
	Sfx.play(PINGS[i].sound)
	return true


func show_ping(player: int, at: Vector2, i: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	pings = pings.filter(func(x): return x.who != player and now - x.t < PING_TIME)
	pings.append({p = at.clamp(Vector2.ZERO, Vector2(SIZE, SIZE)), i = i, who = player, t = now})


# ------------------------------------------------------------------- stats
func recalc_stats() -> void:
	_stats_dirty = false
	stats_time = Run.time
	stats_vets = Run.veterans.duplicate(true)
	var tough := [1.0, Run.enemy_hp_mult()]
	var fierce := [1.0, Run.enemy_dmg_mult()]
	for team in 2:
		for t in DB.UNITS:
			var u: Dictionary = DB.UNITS[t]
			stats[team][t] = _unit_mods(team, t, u, {hp = u.hp * tough[team], armor = u.armor, dmg = u.dmg * fierce[team], range = u.range, rate = u.rate,
				speed = u.speed, regen = 0.0, crit = 0.0, splash = u.get("splash", 0.0), leech = 0.0, shield = 0.0})
		for t in DB.BUILDINGS:
			var b: Dictionary = DB.BUILDINGS[t]
			stats[team][t] = _building_mods(team, t, {hp = b.hp * tough[team], armor = b.armor, dmg = b.get("dmg", 0) * fierce[team], range = b.get("range", 0.0),
				rate = b.get("rate", 1.0), speed = 0.0, regen = 0.0, crit = 0.0, splash = b.get("splash", 0.0), leech = 0.0, shield = 0.0})
	for e in ents:
		e.refresh_stats()


## What a side's items, and for the player its research, do to one unit type.
func _unit_mods(team: int, t: String, u: Dictionary, s: Dictionary) -> Dictionary:
	s.crit = 0.12 * Run.count(team, "scope")
	s.leech = 0.09 * Run.count(team, "leech")
	s.regen = 1.5 * Run.count(team, "dressing")     # flat, so it means nothing to the boss
	if not u.has("ability"):
		s.rate /= 1.0 + 0.08 * Run.count(team, "capacitor")
	if not u.get("air", false):
		s.speed *= 1.0 + 0.12 * Run.count(team, "servo_boots")
	match DB.role(t):
		"light":
			s.dmg *= 1.0 + 0.25 * Run.count(team, "hollow_rounds")
		"heavy":
			s.hp *= 1.0 + 0.28 * Run.count(team, "plating")
			s.armor += Run.count(team, "plating")
			s.speed *= 1.0 + 0.3 * Run.count(team, "gyro_treads")
		"support":
			if Run.count(team, "glands") > 0:
				s.splash = 1.3 + 0.4 * Run.count(team, "glands")
	if team == DB.PLAYER:
		if t in ["crossbow", "footman", "wagon", "owl"]:
			s.dmg *= 1.0 + 0.15 * Run.level("crossbow_arms" if t == "footman" else t + "_arms")
		var shell := 0
		if t in ["crossbow", "footman", "friar", "wizard"]:
			shell = Run.level("infantry_armour")
		elif t in ["wagon", "owl"]:
			shell = Run.level("vehicle_armour")
		s.armor += shell
		s.hp *= 1.0 + 0.08 * shell
	s.hp *= 1.0 + 0.01 * mini(int(Run.veterans[team].get(t, 0) / 10.0) * 2, 40 * Run.count(team, "veteran"))
	if t != "boss":
		s.shield = s.hp * 0.12 * Run.count(team, "ablative")
	return s


func _building_mods(team: int, t: String, s: Dictionary) -> Dictionary:
	s.hp *= 1.0 + 0.25 * Run.count(team, "good_mortar")
	s.regen = 2.0 * Run.count(team, "good_mortar")
	if DB.role(t) == "defence":
		s.rate /= 1.0 + 0.3 * Run.count(team, "gyro_mount")
		s.hp *= 1.0 + 0.2 * Run.count(team, "gyro_mount")
		if team == DB.PLAYER:
			s.dmg *= 1.0 + 0.15 * Run.level("defence_arms")
			s.range += 0.5 * Run.level("defence_arms")
	return s


## Every chance an item gives goes through here, so that Loaded Dice helps all of them.
func chance(team: int, p: float) -> bool:
	if p <= 0:
		return false
	for i in 1 + Run.count(team, "dice"):
		if randf() < p:
			return true
	return false


## Flat item damage keeps up with the stages.
func grown(dmg: float) -> float:
	return dmg * DB.GROWTH[Run.stage - 1]


## Twins: does this new unit come out as a pair?
func comes_as_pair(team: int, type: String) -> bool:
	return DB.role(type) == "light" and chance(team, 0.12 * Run.count(team, "two_for_one"))


# -------------------------------------------------------------------- numbers
## Gives something its number. Numbers go up only, so an old one never means something new.
func enlist(o: Node3D) -> void:
	o.id = _next_id
	by_id[_next_id] = o
	_next_id += 1


## The living entity, resource node or unopened chest with this number, or null.
func find(id: int) -> Variant:
	var o: Variant = by_id.get(id)
	return o if is_instance_valid(o) and not o.is_queued_for_deletion() else null


# ------------------------------------------------------------------------ hero
## The one who leads the run, or null while it is on its way back.
func hero() -> Unit:
	for e in ents:
		if e.team == DB.PLAYER and not e.is_building and e.is_hero() and not e.dead and not e.summon:
			return e
	return null


## An orc has died: the hero learns from it, all of it when it was close by.
func _hero_learns(e: Entity) -> void:
	if Run.hero == "" or phase != Phase.PLAY or e.summon:
		return
	var h := hero()
	var n: float = Choices.HERO_BUILDING if e.is_building else e.worth()
	var was := Run.hero_level()
	Run.hero_xp += n if h and h.pos.distance_to(e.pos) < Choices.HERO_FAR else n * 0.5
	if Run.hero_level() == was:
		return
	message.emit("%s is level %d now" % [DB.info(Run.hero).name, Run.hero_level()], Color("ffc04d"))
	Sfx.play("research")
	_check_goals()
	if h:
		h.refresh_stats()
		h.hp = minf(h.max_hp, h.hp + h.max_hp * 0.3)
		fx.ring_burst(h.pos, 2.6, Color("ffd23c"), 0.8)
		fx.burst(h.center(), Color("ffd23c"), 1.4, 14)


## A fallen hero comes back at the Keep after a while.
func _tick_hero(dt: float) -> void:
	if hero_t <= 0.0:
		return
	hero_t = maxf(0.0, hero_t - dt)
	if hero_t > 0.0:
		return
	var c := main_core()
	if c == null:
		hero_t = 1.0
		return
	var h := spawn_unit(DB.PLAYER, Run.hero, nearest_free(c.pos + Vector2(0.6, c.radius + 0.9)))
	fx.ring_burst(h.pos, 3.0, Color("ffd23c"), 0.9)
	Sfx.at("ready", h.pos)
	message.emit("%s is back" % h.d.name, Color("7dffa0"))


## The middle of the thickest crowd of the other side around p, or INF. `but`: places already taken.
func crowd_at(p: Vector2, reach: float, r: float, team: int, but := []) -> Vector2:
	var foes := foes_in(p, reach, team).filter(func(e): return not e.dead)
	var best := Vector2.INF
	var most := 0.0
	for e in foes:
		if but.any(func(q): return q.distance_to(e.pos) < r * 1.5):
			continue
		var sum := 0.0
		for x in foes:
			if x.pos.distance_to(e.pos) - x.radius < r:
				sum += 0.6 if x.is_building or x.is_worker() else 1.0 + x.radius
		if sum > most:
			most = sum
			best = e.pos
	return best


## Lightning on a place after a moment, with a circle as a warning.
func strike(at: Vector2, r: float, delay: float, dmg: float, team: int, src: Variant) -> void:
	fx.telegraph(at, r, delay, GLOW[team])
	_bursts.append({t = delay, p = at, r = r, dmg = dmg, team = team, beam = true, src = src})


# -------------------------------------------------------------------- spawning
func spawn_unit(team: int, type: String, at: Vector2) -> Unit:
	var u: Unit = Boss.new() if type == "boss" else Unit.new()
	add_child(u)
	u.setup(self, team, type, at)
	_turn += 1
	u.turn = _turn
	enlist(u)
	ents.append(u)
	if team == DB.ENEMY:
		u.seen = false
	return u


func place_building(team: int, type: String, at: Vector2, progress := 1.0) -> Building:
	var b := Building.new()
	add_child(b)
	b.setup(self, team, type, at)
	b.progress = progress
	if progress < 1.0:
		b.hp = b.max_hp * (0.1 + 0.9 * progress)
	b.cell = Vector2i((at - Vector2.ONE * b.size * 0.5).round())
	set_cells(b.cell, b.size, true)
	if b.d.has("wall"):
		walls += 1
		for x in b.size:
			for y in b.size:
				rough.set_point_solid(b.cell + Vector2i(x, y), false)
				if type == "gate":
					ways.set_point_solid(b.cell + Vector2i(x, y), false)
	enlist(b)
	ents.append(b)
	if team == DB.ENEMY:
		b.seen = false
		_update_creep()
	_count_beacons()
	return b


func _count_beacons() -> void:
	Run.beacons = ents.filter(func(e): return e.team == DB.PLAYER and e.type == "beacon" and e.progress >= 1.0).size()


## Nothing else may write to the three grids.
func block(c: Vector2i, on: bool) -> void:
	grid.set_point_solid(c, on)
	ways.set_point_solid(c, on)
	rough.set_point_solid(c, on)


func set_cells(c: Vector2i, size: int, on: bool) -> void:
	for x in size:
		for y in size:
			block(c + Vector2i(x, y), on)


func snap(type: String, at: Vector2) -> Vector2:
	var s: float = DB.BUILDINGS[type].size
	return (at - Vector2.ONE * s * 0.5).round() + Vector2.ONE * s * 0.5


## `at` must be snapped. Player buildings can't sit on resources, chests or enemies.
func can_place(type: String, at: Vector2, team := DB.PLAYER) -> bool:
	var s: int = DB.BUILDINGS[type].size
	var c := Vector2i((at - Vector2.ONE * s * 0.5).round())
	for x in s:
		for y in s:
			var p := c + Vector2i(x, y)
			if not grid.is_in_boundsv(p) or grid.is_point_solid(p) or blocked_build.has(p):
				return false
	for ch in chests:
		if is_instance_valid(ch) and not ch.opened and ch.pos.distance_to(at) < s * 0.5 + 1.6:
			return false
	for f in finds:
		if f.pos.distance_to(at) < s * 0.5 + 2.4:
			return false
	if team == DB.PLAYER:
		if phase != Phase.LANDING and not explored(at):
			return false
		for e in near(at, s * 0.5 + 1.0):
			if e.team != team and not e.air:
				return false
	return true


## `roomy` keeps one free cell all around, so that nothing gets walled in.
func find_spot(type: String, around: Vector2, max_r := 24.0, team := DB.PLAYER, roomy := false) -> Vector2:
	var r := 0.0
	while r <= max_r:
		var steps := maxi(1, int(r * 4))
		for i in steps:
			var p := snap(type, around + Vector2.from_angle(TAU * i / steps) * r)
			if can_place(type, p, team) and (not roomy or _has_room(type, p)):
				return p
		r += 1.0
	return Vector2.INF


func _has_room(type: String, at: Vector2) -> bool:
	var s: int = DB.BUILDINGS[type].size
	var c := Vector2i((at - Vector2.ONE * s * 0.5).round())
	for i in range(-1, s + 1):
		for p in [Vector2i(i, -1), Vector2i(i, s), Vector2i(-1, i), Vector2i(s, i)]:
			if not grid.is_in_boundsv(c + p) or grid.is_point_solid(c + p):
				return false
	return true


## Player places a building. Workers then have to construct it.
func order_building(type: String, at: Vector2, workers: Array, queue := false) -> bool:
	var b := DB.info(type)
	if not Run.can_afford(b) or not can_place(type, at):
		return false
	Run.pay(b)
	var e := place_building(DB.PLAYER, type, at, 0.0001)
	for wk in workers:
		wk.give({k = "build", b = e}, queue)
	Sfx.at("place", at)
	return true


# ---------------------------------------------------------------------- walls
const MAX_WALLS := 90
const WALL_LINE := 30                  # pieces in one order


## The pieces of a wall from a to b: first along the longer side, then round the corner.
static func wall_line(a: Vector2, b: Vector2) -> Array:
	var from := (a - Vector2.ONE).round() + Vector2.ONE
	var n := Vector2i(((b - from) / 2.0).round())
	var across := absi(n.x) >= absi(n.y)
	var out := []
	for i in (absi(n.x) if across else absi(n.y)) + 1:
		out.append(from + (Vector2(i * signi(n.x), 0) if across else Vector2(0, i * signi(n.y))) * 2.0)
	var corner: Vector2 = out[-1]
	for i in absi(n.y) if across else absi(n.x):
		out.append(corner + (Vector2(0, (i + 1) * signi(n.y)) if across else Vector2((i + 1) * signi(n.x), 0)) * 2.0)
	return out.slice(0, WALL_LINE)


## Every Villager gets a stretch of its own. What doesn't fit or can't be paid is left out.
func order_walls(a: Vector2, b: Vector2, workers: Array, queue := false) -> bool:
	var spots := wall_line(a, b).filter(func(p): return can_place("wall", p))
	var room := MAX_WALLS - walls
	if room <= 0:
		why = "That is enough wall for one kingdom"
		return false
	spots = spots.slice(0, mini(room, mini(Run.gold / DB.BUILDINGS.wall.gold, Run.wood / DB.BUILDINGS.wall.wood)))
	if spots.is_empty():
		why = cannot_afford("wall")
		if why == "":
			why = "Can't build there"
		return false
	workers.sort_custom(func(x, y): return x.pos.distance_to(spots[0]) < y.pos.distance_to(spots[0]))
	var hands := mini(workers.size(), ceili(spots.size() / 2.0))
	var last := -1
	for i in spots.size():
		var k := i * hands / spots.size()
		order_building("wall", spots[i], [workers[k]], queue or k == last)
		last = k
	return true


func make_gate(b: Building) -> bool:
	if b.type != "wall" or not b.ready_to_use():
		return false
	if not Run.can_afford(DB.GATE):
		why = "Not enough gold" if Run.gold < DB.GATE.gold else "Not enough wood"
		return false
	Run.pay(DB.GATE)
	var part := b.hp / b.max_hp
	var at := b.pos
	fade(b)
	var g := place_building(DB.PLAYER, "gate", at)
	g.hp = g.max_hp * part
	Sfx.at("finished", at)
	return true


## Half of the price comes back, less for a damaged piece.
func tear_down(b: Building) -> bool:
	if not b.d.has("wall") or b.summon or b.team != DB.PLAYER:
		return false
	if b.progress < 1.0:
		cancel_building(b)
		return true
	for k in ["gold", "wood"]:
		var paid: int = DB.BUILDINGS.wall[k] + (DB.GATE[k] if b.type == "gate" else 0)
		Run.set(k, Run.get(k) + int(paid * 0.5 * b.hp / b.max_hp))
	Sfx.at("place", b.pos)
	fade(b)
	return true


## The piece of wall that stands between an orc and where it wants to go, or null when there is a decent way round.
func wall_between(from: Vector2, to: Vector2) -> Building:
	if walls == 0:
		return null
	var raw := rough.get_point_path(Vector2i(nearest_free(from)), Vector2i(to.clamp(Vector2.ONE, Vector2.ONE * (SIZE - 1))), true)
	var hit := Vector2.INF
	for p in raw:
		if grid.is_point_solid(Vector2i(p)) and not rough.is_point_solid(Vector2i(p)):
			hit = p
			break
	if hit == Vector2.INF:
		return null
	var round_ := grid.get_point_path(Vector2i(nearest_free(from)), Vector2i(to.clamp(Vector2.ONE, Vector2.ONE * (SIZE - 1))), true)
	if round_.size() > 0 and round_[-1].distance_to(raw[-1]) < 2.0 and round_.size() < raw.size() * 2.5 + 15:
		return null
	for e in near(hit, 1.6, DB.PLAYER):
		if e.is_building and e.d.has("wall") and Rect2(Vector2(e.cell), Vector2.ONE * e.size).has_point(hit):
			return e
	return null


## The lowest level of a research line that is neither done nor in any queue, or "".
func next_research(line: String) -> String:
	for i in 3:
		var id := "%s_%d" % [line, i + 1]
		if not Run.research.has(id) and not ents.any(func(e): return e.is_building and e.team == DB.PLAYER and id in e.queue):
			return id
	return ""


## A level that is called off takes the higher ones with it, in whichever Smithy they are.
func drop_research_after(id: String) -> void:
	var r: Dictionary = DB.RESEARCH[id]
	for b in mine("smithy"):
		for i in range(b.queue.size() - 1, -1, -1):
			var q: Dictionary = DB.RESEARCH[b.queue[i]] if i < b.queue.size() else {}
			if q.get("line", "") == r.line and q.level > r.level:
				b.cancel_at(i)


## A second Smithy may be done with a level before the first one is with the level below.
func research_waits(id: String) -> bool:
	return DB.RESEARCH.has(id) and DB.RESEARCH[id].level > 1 and not Run.research.has("%s_%d" % [DB.RESEARCH[id].line, DB.RESEARCH[id].level - 1])


func research_done(id: String, b: Building) -> void:
	Run.research[id] = true
	recalc_stats()
	message.emit("%s ready" % DB.info(id).name, Color("7dffa0"))
	Sfx.at("research", b.pos)
	fx.ring_burst(b.pos, b.size, Color("6ff2ff"))


func building_finished(b: Building) -> void:
	if b.d.has("wall"):
		Run.note("wall")
		_check_goals()
		Sfx.at("finished", b.pos)
		return
	if Run.count(b.team, "rally_flag") > 0:
		_plant_flag(b.team, b.pos)
	_count_beacons()
	message.emit("%s ready" % b.d.name, Color("7dffa0"))
	Sfx.at("finished", b.pos)
	fx.ring_burst(b.pos, b.size, Color("7dffa0"))


func cancel_building(b: Building) -> void:
	if b.dead or b.progress >= 1.0:
		return
	Run.pay(b.d, -0.75)
	kill(b, null, true)


# -------------------------------------------------------------------- queries
func mine(type := "") -> Array:
	return ents.filter(func(e): return e.team == DB.PLAYER and not e.dead and (type == "" or e.type == type))


func has_ready(type: String) -> bool:
	for e in ents:
		if e.team == DB.PLAYER and e.type == type and e.ready_to_use():
			return true
	return false


## The oldest finished Keep. A foundation doesn't count, except before the base has landed.
func main_core() -> Building:
	var half_built: Building = null
	for e in ents:
		if e.team == DB.PLAYER and e.type == "keep" and not e.dead:
			if e.progress >= 1.0:
				return e
			if half_built == null:
				half_built = e
	return half_built if phase == Phase.LANDING else null


func supply_used() -> int:
	var s := 0
	for e in ents:
		if e.team == DB.PLAYER and not e.dead:
			if e.is_building:
				for q in e.queue:
					s += DB.info(q).supply
			elif not e.summon:
				s += e.d.supply
	return s


func supply_cap() -> int:
	var s := 0
	for e in ents:
		if e.team == DB.PLAYER and e.is_building and e.progress >= 1.0 and not e.dead:
			s += e.d.get("supply", 0)
	return mini(s, 150)


func objectives_left() -> Dictionary:
	var o := {great_hall = 0, war_tent = 0}
	for e in ents:
		if e.team == DB.ENEMY and not e.dead and o.has(e.type):
			o[e.type] += 1
	return o


## Who stands where, for near(), find_target() and crowd_push(). Done every third step.
func _index_entities() -> void:
	for team in 2:
		for k in _used[team]:
			_cells[team][k].clear()
		_used[team].clear()
		_homes[team].clear()
		_region[team].fill(0)
	for cell in _crowd_used:
		cell.clear()
	_crowd_used.clear()
	for e: Entity in ents:
		if e.inside:
			continue           # down in a mine: nobody can find or touch it
		var p := e.pos
		var team := e.team
		var cx := clampi(int(p.x * 0.25), 0, 31)
		var cy := clampi(int(p.y * 0.25), 0, 31)
		var k := cx * 32 + cy
		e.hkey = k
		var cell: Array = _cells[team][k]
		if cell.is_empty():
			_used[team].append(k)
			_region[team][(cx >> 2) * 8 + (cy >> 2)] = 1
		cell.append(e)
		if e.is_building:
			if e.type == "keep" or e.type == "great_hall" or e.type == "war_tent":
				_homes[team].append(e)
			continue
		var crowd: Array
		if e.air:
			crowd = _flying[k]
		elif e.room > SMALL:
			crowd = _bulky[k]
		else:
			crowd = _crowd[clampi(int(p.x * 0.5), 0, 63) * 64 + clampi(int(p.y * 0.5), 0, 63)]
		if crowd.is_empty():
			_crowd_used.append(crowd)
		crowd.append(e)
		e.crowd_cell = crowd


## Entities whose edge is within r of p; of one team, or of both.
func near(p: Vector2, r: float, team := -1) -> Array:
	var out := []
	if team != DB.ENEMY:
		_near(_cells[DB.PLAYER], p, r, out)
	if team != DB.PLAYER:
		_near(_cells[DB.ENEMY], p, r, out)
	return out


func _near(cells: Array, p: Vector2, r: float, out: Array) -> void:
	var reach := r + 3.2    # biggest radius
	var most := reach * reach
	var y0 := maxi(0, int((p.y - reach) * 0.25))
	var y1 := mini(31, int((p.y + reach) * 0.25)) + 1
	for cx in range(maxi(0, int((p.x - reach) * 0.25)), mini(31, int((p.x + reach) * 0.25)) + 1):
		for k in range(cx * 32 + y0, cx * 32 + y1):
			for e: Entity in cells[k]:
				var far := p.distance_squared_to(e.pos)
				if far < most and far <= (r + e.radius) * (r + e.radius):
					out.append(e)


## Does anything of that team have this place in sight? Bandits tell nobody. Stops at the first one.
func watched(p: Vector2, r: float, team: int) -> bool:
	var cells: Array = _cells[team]
	var reach := 17.0
	var y0 := maxi(0, int((p.y - reach) * 0.25))
	var y1 := mini(31, int((p.y + reach) * 0.25)) + 1
	for cx in range(maxi(0, int((p.x - reach) * 0.25)), mini(31, int((p.x + reach) * 0.25)) + 1):
		for k in range(cx * 32 + y0, cx * 32 + y1):
			for e in cells[k]:
				if not e.dead and p.distance_to(e.pos) <= minf(e.d.sight * sight_k + r, 14.0 + e.radius) and not (e is Unit and e.bandit):
					return true
	return false


## How far u should move to stop overlapping other units. Most are small and only look at small cells;
## the few big ones and the flyers have lists of their own.
func crowd_push(u: Unit) -> Vector2:
	if u.air:
		return _push_from(_flying, 0.25, 32, u, u.room + 1.6)
	return _push_from(_crowd, 0.5, 64, u, u.room + SMALL) + _push_from(_bulky, 0.25, 32, u, u.room + (1.6 if boss == null else 3.2))


func _push_from(cells: Array, per: float, n: int, u: Unit, reach: float) -> Vector2:
	var push := Vector2.ZERO
	var p := u.pos
	var most := reach * reach
	var idle := u.orders.is_empty()
	var fighter: bool = u.d.proj == "melee"
	var y0 := maxi(0, int((p.y - reach) * per))
	var y1 := mini(n - 1, int((p.y + reach) * per)) + 1
	for cx in range(maxi(0, int((p.x - reach) * per)), mini(n - 1, int((p.x + reach) * per)) + 1):
		for k in range(cx * n + y0, cx * n + y1):
			for e: Unit in cells[k]:
				var v := p - e.pos
				var far := v.length_squared()
				if far >= most or e == u:
					continue
				var ours := e.team == u.team
				var gap := u.room + e.room if ours else u.radius + e.radius
				if idle and ours and e.orders.is_empty():
					gap *= 1.15          # at ease
				if far >= gap * gap or e.inside or (e.order_kind() == "gather" and not e.in_line):
					continue
				var l := sqrt(far)
				if l < 0.01:
					v = Vector2.from_angle(randf() * TAU)
					l = 1.0
				var share := 0.5 if ours else 0.3
				if ours and not u.air and fighter != (e.d.proj == "melee"):
					share = 0.2 if fighter else 0.8        # shooters step aside for fighters
				push += v / l * (gap - l) * share
	return push


func foes_in(p: Vector2, r: float, team: int) -> Array:
	var out := near(p, r, 1 - team)
	return out if team == DB.ENEMY else out.filter(func(e): return e.seen)


## Quick look: is anybody of that team in this square of the map or the ones around it?
func _any_near(p: Vector2, team: int) -> bool:
	var here: PackedByteArray = _region[team]
	var cx := clampi(int(p.x / 16.0), 0, 7)
	var cy := clampi(int(p.y / 16.0), 0, 7)
	for x in range(maxi(0, cx - 1), mini(7, cx + 1) + 1):
		for y in range(maxi(0, cy - 1), mini(7, cy + 1) + 1):
			if here[x * 8 + y]:
				return true
	return false


static func _lists(n: int) -> Array:
	var out := []
	out.resize(n)
	for i in n:
		out[i] = []
	return out


func find_target(u: Entity, reach: float) -> Variant:
	var best: Variant = null
	var best_s := INF
	if u.st.dmg <= 0:
		return null
	var too_close: float = u.d.get("min_range", 0.0)
	quiet = reach <= 12.0 and not _any_near(u.pos, 1 - u.team)
	if quiet:
		return null
	var hand: bool = u.d.proj == "melee" and not u.is_building
	# square after square around it, and no further than something closer can still be
	var p := u.pos
	var mine := u.team == DB.PLAYER
	var cells: Array = _cells[1 - u.team]
	var most := reach + u.radius
	var cx := clampi(int(p.x * 0.25), 0, 31)
	var cy := clampi(int(p.y * 0.25), 0, 31)
	for ring in int((most + 3.2) * 0.25) + 2:
		if best_s < ring * 4.0 - 7.9:
			break
		for x in range(maxi(0, cx - ring), mini(31, cx + ring) + 1):
			var edge := absi(x - cx) == ring
			for y in range(cy - ring, cy + ring + 1, 1 if edge or ring == 0 else ring * 2):
				if y < 0 or y > 31:
					continue
				for e: Entity in cells[x * 32 + y]:
					var s := p.distance_to(e.pos) - e.radius
					if s > most:
						continue
					if e.is_building and e.d.has("wall") and not e.summon:
						continue             # only when it is in the way, see Unit.breach
					if s >= best_s or (mine and not e.seen) or not u.can_hit(e):
						continue
					if too_close > 0 and u.dist_to(e) < too_close:
						continue
					if e.st.dmg <= 0:
						s += 4.0 if not e.is_building else 7.0
					if hand and ring_full(u, e):
						s += 3.0             # no elbow room left there
					if s < best_s:
						best_s = s
						best = e
	return best


## Half the angle one fighter takes up around a target.
func _elbow(u: Entity, t: Entity) -> float:
	return clampf(u.radius * (0.8 if t.is_building else 0.95) / (t.radius + u.radius + 0.25), 0.05, 1.3)


func _ring(t: Entity) -> Dictionary:
	for id in t.ring_of.keys():
		if t.ring_of[id][1] < time:
			t.ring_of.erase(id)
	return t.ring_of


func ring_full(u: Entity, t: Entity) -> bool:
	return not t.ring_of.is_empty() and not t.ring_of.has(u.id) and _ring(t).size() * _elbow(u, t) * 1.8 > TAU - 0.5


## Where a fighter should stand to hit t: the free place around it that is the shortest way for u.
## Each one keeps its place while it fights, so a group closes in from all sides and nobody queues.
func place_around(u: Unit, t: Entity) -> Vector2:
	var ring := _ring(t)
	var w_ := _elbow(u, t)
	var want: float = ring[u.id][0] if ring.has(u.id) else (u.pos - t.pos).angle()
	var room := w_ * 1.95        # shoulder to shoulder
	if not ring.has(u.id) and not t.is_building:
		# the more go for it, the further round the first ones walk
		var gang := near(u.pos, 7.0, u.team).filter(func(e): return not e.is_building and e.d.proj == "melee" and (e.target == t or (e.order_kind() == "attack" and e.orders[0].t == t))).size()
		room = maxf(room, minf(TAU / maxi(gang, 1) * 0.8, 1.0))
	var steps := int(PI / w_ * 2.0) + 1
	for wide in [room, w_ * 1.65]:           # no gap that wide left? then a tight one
		for i in steps * 2:
			var a := want + ceilf(i / 2.0) * w_ * 0.5 * (1 if i % 2 == 0 else -1)
			var taken := false
			for id in ring:
				if id != u.id and absf(angle_difference(ring[id][0], a)) < wide:
					taken = true
					break
			if taken:
				continue
			var p := _beside(u, t, a)
			if not solid(p):
				ring[u.id] = [a, time + 1.0]
				return p
	return Vector2.INF


func _beside(u: Unit, t: Entity, a: float) -> Vector2:
	var way := Vector2.from_angle(a)
	var gap: float = u.radius + u.attack_range() * 0.6
	if not t.is_building:
		return t.pos + way * (t.radius + gap)
	# buildings are square: along the walls, and round the corners
	var p := way * (t.radius + gap) / maxf(absf(way.x), absf(way.y))
	var wall := p.clamp(Vector2.ONE * -t.radius, Vector2.ONE * t.radius)
	return t.pos + wall + (p - wall).normalized() * gap


## Away from home: where trouble comes from.
func _outwards(team: int, at: Vector2) -> Vector2:
	var v := at - home_of(team, at)
	return v.normalized() if v.is_finite() and v.length() > 0.5 else Vector2.UP


## Which way an idle unit looks.
func lookout(u: Unit) -> float:
	var v := _outwards(u.team, u.pos)
	return atan2(-v.x, -v.y)


## A place in the ranks around a rally point: fighters in front, shooters behind them, then wagons and friars.
func muster(u: Unit, at: Vector2) -> Vector2:
	var out := _outwards(u.team, at)
	var side := out.orthogonal()
	var gap := u.room * 2.0 + 0.25
	var first := 0.4 + u.room if u.d.proj == "melee" else (-0.4 - u.room if u.radius < 0.9 and not u.d.has("heal") else -3.6 - u.room)
	var way := 1.0 if first > 0 else -1.0
	var there := near(at, 14.0, u.team).filter(func(e): return e != u and not e.is_building and e.air == u.air)
	for row in 6:
		for i in 9:
			var p := at + out * (first + way * row * gap) + side * ceilf(i / 2.0) * gap * (1 if i % 2 == 0 else -1)
			if not u.air and solid(p):
				continue
			if there.all(func(e): return (e.orders[-1].p if e.order_kind() == "move" else e.pos).distance_to(p) > (u.room + e.room) * 0.95):
				return p
	return nearest_free(at)


func find_hurt(u: Entity, reach: float) -> Variant:
	var best: Variant = null
	var worst := 0.99
	for e in near(u.pos, reach, u.team):
		if e != u and not e.is_building and e.hp / e.max_hp < worst:
			worst = e.hp / e.max_hp
			best = e
	return best


## The closest gold mine (a dry one only if there is no other), or the closest tree that can be reached,
## with few workers at it.
func nearest_node(p: Vector2, kind: String, max_d: float) -> ResourceNode:
	var busy := {}
	if kind == "wood":
		for e in ents:
			if not e.is_building and e.is_worker() and e.order_kind() == "gather" and is_instance_valid(e.orders[0].n):
				busy[e.orders[0].n.id] = busy.get(e.orders[0].n.id, 0) + 1
	var best: ResourceNode = null
	var bs := INF
	for n in nodes:
		if n.kind != kind:
			continue
		var s: float = n.pos.distance_to(p)
		if s >= max_d or (kind == "wood" and not can_reach_tree(n)):
			continue
		s += (busy.get(n.id, 0) * 2.5 + randf()) if kind == "wood" else (0.0 if n.amount > 0 else 1000.0)
		if s < bs:
			bs = s
			best = n
	return best


## A tree in the middle of a forest has to wait until the ones around it are gone.
func can_reach_tree(n: ResourceNode) -> bool:
	return tree_side(n, n.pos) != Vector2.INF


## The open place next to a tree that is closest to `from`, or INF.
func tree_side(n: ResourceNode, from: Vector2) -> Vector2:
	var best := Vector2.INF
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var p: Vector2 = n.pos + d
		if not solid(p) and (best == Vector2.INF or p.distance_squared_to(from) < best.distance_squared_to(from)):
			best = p
	return best


func nearest_dropoff(u: Unit) -> Building:
	var best: Building = null
	var bd := INF
	for e in _homes[u.team]:
		if e.progress >= 1.0 and not e.dead and e.type != "war_tent":
			var dd: float = e.pos.distance_to(u.pos)
			if dd < bd:
				bd = dd
				best = e
	return best


func deposit(u: Unit) -> void:
	if u.team == DB.PLAYER:
		var more := 0
		if u.cargo_kind == "gold":
			_spill += u.cargo * 0.1 * mini(Run.beacons, 3)
			more = int(_spill + 0.001)
			_spill -= more
		Run.set(u.cargo_kind, Run.get(u.cargo_kind) + u.cargo + more)
	else:
		ai.deposit(u.cargo, u.cargo_kind)
	u.cargo = 0


## Puts a gold mine or a tree on the map.
func add_node(kind: String, at: Vector2, amount: int, way := Vector2.DOWN) -> ResourceNode:
	var n := ResourceNode.new()
	add_child(n)
	n.setup(self, kind, at, amount, way)
	enlist(n)
	nodes.append(n)
	block_disc(at, ResourceNode.MINE_R if kind == "gold" else 0.6)
	block_building_near(n)
	return n


## `show`: let the tree fall where the players can see it.
func remove_node3(n: ResourceNode, show := false) -> void:
	nodes.erase(n)
	by_id.erase(n.id)
	for c in _disc(n.pos, ResourceNode.MINE_R if n.kind == "gold" else 0.6):
		block(c, false)
	# the ground behind it is open now
	var open: Array = [Vector2i(floori(n.pos.x), floori(n.pos.y))]
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if pockets.has(c + d):
				pockets.erase(c + d)
				block(c + d, false)
				open.append(c + d)
	if n.kind == "gold":
		blocked_build.clear()
		for other in nodes:
			block_building_near(other)
	if show and fx.enabled and explored(n.pos):
		n.fall()
	else:
		n.queue_free()


## Nothing may be built on top of a mine, or in the way of the workers at its door.
func block_building_near(n: ResourceNode) -> void:
	if n.kind == "gold":
		for c in _disc(n.pos, ResourceNode.MINE_R + 0.8) + _disc(n.door(), 2.6):
			blocked_build[c] = true


## Closes every place nobody can walk to from `from`, and remembers it for when a tree there falls.
func seal_pockets(from: Vector2) -> void:
	var seen := {}
	var open: Array = [Vector2i(from)]
	seen[open[0]] = true
	while not open.is_empty():
		var c: Vector2i = open.pop_back()
		for dv in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var q: Vector2i = c + dv
			if grid.is_in_boundsv(q) and not seen.has(q) and not grid.is_point_solid(q):
				seen[q] = true
				open.append(q)
	for x in SIZE:
		for y in SIZE:
			var c := Vector2i(x, y)
			if not seen.has(c) and not grid.is_point_solid(c):
				block(c, true)
				pockets[c] = true


# ---------------------------------------------------------------- pathfinding
func _disc(p: Vector2, r: float) -> Array:
	var out := []
	for x in range(floori(p.x - r), ceili(p.x + r) + 1):
		for y in range(floori(p.y - r), ceili(p.y + r) + 1):
			if Vector2(x + 0.5, y + 0.5).distance_to(p) <= r and grid.is_in_bounds(x, y):
				out.append(Vector2i(x, y))
	return out


func block_disc(p: Vector2, r: float) -> void:
	for c in _disc(p, r):
		block(c, true)


## Is this place blocked? With `team` = DB.PLAYER gates are open.
func solid(p: Vector2, team := DB.ENEMY) -> bool:
	var c := Vector2i(floori(p.x), floori(p.y))
	return not grid.is_in_boundsv(c) or (ways if team == DB.PLAYER else grid).is_point_solid(c)


func nearest_free(p: Vector2, team := DB.ENEMY) -> Vector2:
	if not solid(p, team):
		return p
	for r in range(1, 14):
		var best := Vector2.INF
		for i in r * 8:
			var q := p + Vector2.from_angle(TAU * i / (r * 8.0)) * r * 0.7
			if not solid(q, team) and (best == Vector2.INF or q.distance_squared_to(p) < best.distance_squared_to(p)):
				best = q
		if best != Vector2.INF:
			return best
	return p


func take_path_budget() -> bool:
	_path_budget -= 1
	return _path_budget >= 0


func clear_line(a: Vector2, b: Vector2, team := DB.ENEMY) -> bool:
	var v := b - a
	var l := v.length()
	if l < 0.01:
		return true
	var side := v.orthogonal() / l * 0.38
	var n := int(l / 0.5) + 1
	for i in n + 1:
		var p := a + v * (float(i) / n)
		if solid(p + side, team) or solid(p - side, team):
			return false
	return true


func find_path(from: Vector2, to: Vector2, team := DB.ENEMY) -> PackedVector2Array:
	var goal := to
	if solid(goal, team):
		# walk back from the target towards us until there is open ground
		var dir := (from - to).normalized()
		var l := from.distance_to(to)
		var k := 0.0
		while k < l and solid(goal, team):
			k += 0.4
			goal = to + dir * k
		if solid(goal, team):
			goal = nearest_free(to, team)
	var start := nearest_free(from, team)
	if clear_line(start, goal, team):
		return PackedVector2Array([goal])
	var raw := (ways if team == DB.PLAYER else grid).get_point_path(Vector2i(start), Vector2i(goal), true)
	if raw.size() < 2:
		return PackedVector2Array([goal]) if raw.size() == 1 else PackedVector2Array()
	# pull the string tight: keep only the corners we need
	var out := PackedVector2Array()
	var at := start
	var i := 0
	while i < raw.size() - 1:
		var j := mini(i + 1, raw.size() - 1)
		var hop := 2
		while i + hop < raw.size() and hop <= 32 and clear_line(at, raw[i + hop], team):
			j = i + hop
			hop += 3
		out.append(raw[j])
		at = raw[j]
		i = j
	if raw[-1].distance_to(goal) < 1.0:
		out.append(goal)
	return out


# --------------------------------------------------------------------- combat
## Between _hush(1) and _hush(-1): things the guests draw by themselves.
func _hush(by: int) -> void:
	if events:
		events.quiet += by


func attack(a: Entity, t: Entity) -> void:
	_fire(a, t)
	match a.d.get("role", ""):
		"light":
			_second_target(a, t)
			if chance(a.team, 0.22 * Run.count(a.team, "arc_coil")):
				_lightning(a, t)
			if chance(a.team, 0.08 * Run.count(a.team, "sticky")) and _bursts.size() < MAX_EXTRA:
				_bursts.append({t = 1.0, p = t.pos, r = 1.4, dmg = 2.4 * a.st.dmg, team = a.team, on = t, src = a})
				fx.burst(t.center(), GLOW[a.team], 0.5, 2)
		"defence":
			_second_target(a, t)
		"heavy":
			if a.d.proj == "melee":
				_bomblets(t.pos, a.st.dmg, a, a.team)
		"flyer":
			if chance(a.team, 0.15 * Run.count(a.team, "rocket_pods")) and projectiles.size() < MAX_EXTRA:
				homing("missile", a.center(), a.team, t, 3.0 * a.st.dmg, a)


## Two Strings.
func _second_target(a: Entity, t: Entity) -> void:
	for i in Run.count(a.team, "twin_barrels"):
		# starts looking anywhere in the list and takes the first one that will do
		var others := near(a.pos, a.st.range + a.radius, 1 - a.team)
		var least: float = a.d.get("min_range", 0.0)
		var from := randi()
		for k in others.size():
			var e: Entity = others[(from + k) % others.size()]
			if e != t and not e.dead and (e.seen or a.team == DB.ENEMY) and a.can_hit(e) and (least <= 0.0 or a.dist_to(e) >= least):
				_fire(a, e)
				break


func _fire(a: Entity, t: Entity) -> void:
	if events:
		events.pair(Events.SHOT, a.id, t.id)
	if a is Building and a.look:
		a.look.shot()
	var dmg: float = a.st.dmg
	var splash: float = a.st.splash
	match a.d.proj:
		"hit":
			_hush(1)
			_tracer(a, t)
			bolts.append([_mouth(a, t).distance_to(t.center()) / Fx.BOLT_SPEED, t, a, dmg, a.team, t.pos])
			Sfx.attack(a, t)
			_hush(-1)
		"melee":
			_hush(1)
			_bite(a, t)
			_hush(-1)
			if splash > 0:
				splash_hit(t.pos, splash, dmg, a, false)
			else:
				hit(t, dmg, a)
			_explode(t.pos, dmg, a, a.team)
		"shell":
			var sieged: bool = a.sieged
			var r := splash
			if sieged:
				dmg *= 2.3
				r = 2.4
			_launch(a, t, dmg, r, 24.0, 0.42 if sieged else 0.3, Color("ffd27a"), 0.32, "cluster")
			_hush(1)
			_muzzle(a, t)
			_hush(-1)
		"acid":
			_launch(a, t, dmg, splash, 15.0, 0.3, Color("ff9a3a"), 0.26)
			_hush(1)
			Sfx.attack(a, t)
			_hush(-1)
		"magic":
			_launch(a, t, dmg, splash, 17.0, 0.06, MAGIC[a.team], 0.3, "magic")
			_hush(1)
			Sfx.attack(a, t)
			_hush(-1)
		"mortar":
			_launch(a, t, dmg, splash, 12.0, 0.4, Color("ffb05a"), 0.42, "mortar")
			_hush(1)
			_heave(a)
			Sfx.attack(a, t)
			_hush(-1)


func _lightning(a: Entity, t: Entity) -> void:
	var last := t
	for e in foes_in(t.pos, 5.0, a.team).filter(func(x): return x != t and not x.dead).slice(0, 3):
		fx.tracer(last.center(), e.center(), Color("a8dcff") if a.team == DB.PLAYER else Color("ff8a6a"), 0.14, Fx.LIGHTNING)
		last = e
		hit(e, a.st.dmg * 0.8, a, true)


## Splitting Stones: small blasts around the place an attack landed.
func _bomblets(at: Vector2, dmg: float, src: Variant, team: int) -> void:
	for i in 2 * Run.count(team, "cluster"):
		var q := at + Vector2.from_angle(randf() * TAU) * randf_range(1.0, 2.6)
		fx.burst(Vector3(q.x, 0.3, q.y), Color("ffb347") if team == DB.PLAYER else GLOW[team], 1.1, 3)
		splash_hit(q, 1.4, dmg * 0.5, src, true, team, true)


## Too Much Gunpowder.
func _explode(at: Vector2, dmg: float, src: Variant, team: int) -> void:
	var n := Run.count(team, "explodes")
	if n > 0:
		fx.cue("explodes", Vector3(at.x, 0.6, at.y), team)
		splash_hit(at, 1.5, dmg * 0.55 * n, src, true, team, true)


## A guest's side of attack(): what it looks and sounds like, without the damage.
func show_attack(a: Entity, t: Entity) -> void:
	match a.d.proj:
		"hit":
			_tracer(a, t)
			Sfx.attack(a, t)
		"melee":
			_bite(a, t)
		"shell":
			_launch(a, t, 0.0, 2.4 if a.sieged else a.st.splash, 24.0, 0.42 if a.sieged else 0.3, Color("ffd27a"), 0.32, "cluster")
			_muzzle(a, t)
		"acid":
			_launch(a, t, 0.0, a.st.splash, 15.0, 0.3, Color("ff9a3a"), 0.26)
			Sfx.attack(a, t)
		"magic":
			_launch(a, t, 0.0, a.st.splash, 17.0, 0.06, MAGIC[a.team], 0.3, "magic")
			Sfx.attack(a, t)
		"mortar":
			_launch(a, t, 0.0, a.st.splash, 12.0, 0.4, Color("ffb05a"), 0.42, "mortar")
			_heave(a)
			Sfx.attack(a, t)
	if a is Building and a.look:
		a.look.shot()
	if a is Unit:
		a.recoil = 1.0


func _bite(a: Entity, t: Entity) -> void:
	Sfx.attack(a, t)
	fx.blow(a, t)


func _muzzle(a: Entity, t: Entity) -> void:
	_heave(a)
	Sfx.attack(a, t)


## A throwing arm lets go: dust from under it, and a small kick.
func _heave(a: Entity) -> void:
	if fx.enabled and a.seen:
		fx.dust(a.pos, 0.7 + a.radius * 0.5, Color("c9ac90"), 4)
		fx.quake(a.pos, 0.05)


## Where shots come from, for the eye.
func _mouth(a: Entity, t: Entity) -> Vector3:
	var fwd := Vector3(t.pos.x - a.pos.x, 0, t.pos.y - a.pos.y).normalized()
	if a.is_building:
		return Vector3(a.pos.x, a.height * 1.15, a.pos.y) + fwd * 0.6
	return a.center() + fwd * (a.radius + 0.3) + Vector3(0, 0.9 if a.type == "wagon" else 0.15, 0)


## A bolt of a crossbow, tower or lance. A guest hears of the damage by itself, so there the flash waits for the bolt.
func _tracer(a: Entity, t: Entity) -> void:
	var second: bool = a.shot_step == step and Run.count(a.team, "twin_barrels") > 0
	a.shot_step = step
	if fx.enabled:
		var sec := fx.bolt(_mouth(a, t), t, not a.type in ["crossbow", "ranger"], a.team, second)
		if puppet:
			t.flash_in = sec
		if second:
			fx.cue("twin_barrels", a.center(), a.team)


## The rules know how long it takes; for the eye it starts at the mouth of the weapon.
func _launch(a: Entity, t: Entity, dmg: float, splash: float, spd: float, arc: float, col: Color, size: float, tag := "", delay := 0.0) -> void:
	var from := a.center()
	var to := t.center()
	projectiles.append({from = from, to = to, t = -delay, dur = maxf(0.12, from.distance_to(to) / spd), arc = arc * from.distance_to(to),
		target = t, src = a, by = a.type, team = a.team, dmg = dmg, splash = splash, col = col, size = size, tag = tag, node = null})
	projectiles[-1].from = _mouth(a, t)


## A shot that an item adds. It flies on when whoever fired it is dead.
func homing(kind: String, from: Vector3, team: int, t: Entity, dmg := 0.0, src: Variant = null, delay := 0.0) -> void:
	if events:
		events.homing(kind, from, team, t.id, delay)
	var fast := kind == "missile"
	var way := from.distance_to(t.center())
	projectiles.append({from = from, to = t.center(), t = -delay, dur = maxf(0.12, way / (13.0 if fast else 11.0)), arc = (0.25 if fast else 0.5) * way,
		target = t, src = src, team = team, dmg = dmg, splash = 0.0, col = GLOW[team], size = 0.34 if fast else 0.24, tag = kind, node = null})


func rocket(a: Unit, t: Entity, delay: float) -> void:
	if events:
		events.rocket(a.id, t.id, delay)
	_launch(a, t, 26.0 * a.st.dmg / a.d.dmg, 1.6, 17.0, 0.2, Color("ff9a4a"), 0.24, "rocket", delay)


## Bolts arrive a moment after the shot. When their target has died meanwhile, they strike whoever is right there.
func _tick_bolts(dt: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var b: Array = bolts[i]
		b[0] -= dt
		if Entity.ok(b[1]):
			b[5] = b[1].pos
		if b[0] > 0.0:
			continue
		bolts.remove_at(i)
		var src: Variant = b[2] if is_instance_valid(b[2]) else null
		var t: Variant = b[1]
		if not Entity.ok(t):
			t = null
			var best := 1.2
			for e in near(b[5], best, 1 - b[4]):
				if e.pos.distance_to(b[5]) < best and not e.dead and not e.inside:
					best = e.pos.distance_to(b[5])
					t = e
		if t != null:
			hit(t, b[3], src)
			_explode(b[5], b[3], src, b[4])


func _tick_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		p.t += dt
		if p.t < 0:
			continue
		if Entity.ok(p.target):
			p.to = p.target.center()
		if p.t >= p.dur:
			projectiles.remove_at(i)
			fx.drop_shot(p.node)
			_land_projectile(p)


func _look_of(p: Dictionary) -> String:
	return p.tag if p.tag != "" else "spear" if p.by == "spike_tower" else "jar"


func _flight(p: Dictionary, k: float) -> Vector3:
	return p.from.lerp(p.to, k) + Vector3.UP * p.arc * 4.0 * k * (1.0 - k)


## The rules move 30 times a second; what flies is drawn in between as well, nose first.
func _draw_projectiles(delta: float) -> void:
	var ahead := Engine.get_physics_interpolation_fraction() / 30.0
	for p in projectiles:
		if p.t < 0:
			continue
		if p.node == null:
			p.node = fx.shot(_look_of(p), p)
		var k := minf(1.0, (p.t + ahead) / p.dur)
		var way: Vector3 = p.to - p.from + Vector3.UP * p.arc * 4.0 * (1.0 - 2.0 * k)
		fx.aim_shot(p.node, _look_of(p), _flight(p, k), way, p, delta)


func _land_projectile(p: Dictionary) -> void:
	var at := Vector2(p.to.x, p.to.z)
	var src: Variant = p.src if is_instance_valid(p.src) else null
	_hush(1)
	if p.splash > 0 or Entity.ok(p.target):
		fx.impact(_look_of(p), p.to, p.splash, p)
	Sfx.landed(p)
	_hush(-1)
	if puppet:
		return
	if p.splash > 0:
		splash_hit(at, p.splash, p.dmg, src, true, p.team)
		if p.tag != "rocket":
			_explode(at, p.dmg, src, p.team)
		if p.tag == "cluster":
			_bomblets(at, p.dmg, src, p.team)
	elif Entity.ok(p.target):
		hit(p.target, p.dmg, src, p.tag in ["missile", "dagger"])
		if p.tag in ["", "magic"]:
			_explode(at, p.dmg, src, p.team)


func splash_hit(at: Vector2, r: float, dmg: float, src: Variant, air := true, team := -1, extra := false) -> void:
	var tm: int = team if team >= 0 else src.team
	for e in near(at, r, 1 - tm):
		if (air or not e.air):
			hit(e, dmg * (1.0 if e.pos.distance_to(at) - e.radius < r * 0.5 else 0.6), src, extra)


## extra: bombs, daggers, lightning, fire and other damage made by items. It doesn't set off
## items itself, so nothing can feed on its own effects.
func hit(t: Entity, dmg: float, src: Variant, extra := false) -> void:
	if t.dead or t.inside or phase == Phase.LIFTOFF or phase == Phase.LANDING or time < t.shut_until:
		return
	var crit := false
	if t is Unit and t.armed():
		dmg *= 0.5
	if src is Unit and src.champ != "" and not extra:
		_champion_hits(t, src)
	if src != null and not extra:
		dmg = _hit_items(t, dmg, src)
	if src != null and time < t.marked_until and Run.count(src.team, "marked") > 0:
		dmg *= 1.0 + 0.6 * Run.count(src.team, "marked")
	if src != null and not extra and src.st.crit > 0 and chance(src.team, src.st.crit):
		dmg *= 2.0
		crit = true
	if src != null and not extra and t.d.has("guard") and src.d.proj != "melee" and t.faces(src.pos):
		dmg *= 1.0 - t.d.guard
	if src != null and src.team == DB.ENEMY:
		dmg *= 1.0 + 0.08 * ai.rage()      # out of patience: no siege lasts for ever
	if time < t.veil_until:
		dmg *= 0.65
		if t.seen:
			fx.glyph(Fx.CLANG, t.center(), 0.7, 0.2, Signs.LIGHT)
	dmg = maxf(dmg * 0.2, dmg - t.st.armor)   # armour never stops everything
	if t.shield > 0:
		var s := minf(t.shield, dmg)
		t.shield -= s
		dmg -= s
	var dealt := minf(dmg, t.hp)
	t.hp -= dmg
	if t.is_building and t.hp < t.max_hp * 0.25 and Run.count(t.team, "shutters") > 0 and time >= t.shut_ready and t.progress >= 1.0:
		t.hp = maxf(1.0, t.hp)
		t.shut_until = time + 8.0 * Run.count(t.team, "shutters")
		t.shut_ready = time + 60.0
		_bubble(t, t.shut_until - time)
	t.last_hit = time
	t.hit_flash()
	if t.seen and dmg >= BIG_HIT / fx.calm() and time - _number_t > 0.12 / fx.calm():      # numbers only for what is worth a number
		_number_t = time
		fx.text(t.center(), str(roundi(dmg)), Color("ffd23c") if crit else Color("fff0d0"))
	if crit:
		show_item("scope", t, src.team)
	if crit and t.seen and Run.count(src.team, "dice") > 0 and time - _dice_t > 2.5:
		_dice_t = time
		fx.cue("dice", t.center(), src.team)
	if src is Unit and not extra and t is Unit and t.type != "boss" and src.d.get("role", "") == "support" and Run.count(src.team, "cold_coffee") > 0:
		t.slow_t = maxf(t.slow_t, 1.0 + Run.count(src.team, "cold_coffee"))
	if src != null and not src.dead:
		if src.st.leech > 0 and not extra and not src.is_building:
			if src.hp < src.max_hp - 1.0:
				show_item("leech", src, src.team)
			src.hp = minf(src.max_hp, src.hp + dealt * src.st.leech)
		if not t.is_building:
			t.alert(src)
			if t.team == DB.PLAYER and src.team != t.team and t.is_worker():
				for e in near(t.pos, 5.0, t.team):
					if not e.is_building:
						e.flee(src.pos)
		if time - t.help_t > 0.5:
			t.help_t = time
			_call_help(t, src)
			if t.team == DB.ENEMY:
				ai.on_hit(t)
	if t.team == DB.PLAYER and time - under_attack_t > 12.0 and (t.is_building or t.is_worker()):
		under_attack_t = time
		under_attack_pos = t.pos
		message.emit("Your base is under attack", Color("ff6a5a"))
		Sfx.play("alarm")
	if t.hp <= 0:
		kill(t, src)


## Friends within HELP_R of whoever was hit come and fight, on both sides. They go for the attacker if
## their side can see it, otherwise to the one who was hit.
func _call_help(t: Entity, src: Entity) -> void:
	if src.team == t.team:
		return
	var known: bool = src.seen if t.team == DB.PLAYER else ai.memory.sees(src.pos, src.radius)
	for e in near(t.pos, HELP_R, t.team):
		if not e.is_building and (e.can_hit(src) or e.d.has("heal")):
			e.call_in(src.pos if known and not e.d.has("heal") else t.pos)


func show_burn(e: Entity) -> void:
	if e.seen:
		fx._alight(e)


## What a champion's blow does besides hurting.
func _champion_hits(t: Entity, src: Unit) -> void:
	match src.champ:
		"burning":
			if t.burn_t <= 0 or t.burn < grown(Choices.CHAMP_BURN):
				t.burn = grown(Choices.CHAMP_BURN)
			t.burn_t = 3.0
		"frosty":
			if t is Unit and t.type != "boss":
				t.slow_t = maxf(t.slow_t, 2.0)
		"thieving":
			var n := mini(Run.gold, Run.bounty(Choices.CHAMP_THEFT)) if t.team == DB.PLAYER else 0
			if n > 0:
				Run.gold -= n
				src.carried_credits += n
				if t.seen:
					fx.text(t.center(), "-%d gold" % n, Color("ffc04d"))


## The small sign an item gives when it does its work. Not more often than the eye can follow.
func show_item(id: String, on: Entity, team: int) -> void:
	if (fx.enabled or events) and on.seen and time - _shown.get(id, -9.0) > 0.18:
		_shown[id] = time
		fx.cue(id, on.center(), team)


## Whoever gets something from an item that has just been found lights up. Guests do this by themselves.
func show_who(id: String, team: int) -> void:
	if not fx.enabled:
		return
	var n := 0
	var roles: Array = DB.ITEMS[id].get("roles", [])
	for e in ents:
		if e.team != team or not e.seen or e.inside or n >= 40 or (e.is_building and e.progress < 1.0):
			continue
		var role: String = e.d.get("role", "")
		if role in roles or (roles.is_empty() and not e.is_building) or ("producer" in roles and e.is_building and e.d.has("trains")) or ("worker" in roles and not e.is_building and e.is_worker()):
			n += 1
			fx.gift(e)


## Items that act on a normal hit. Returns the new damage.
func _hit_items(t: Entity, dmg: float, src: Entity) -> float:
	if t.hp > t.max_hp * 0.9:
		if Run.count(src.team, "salvo") > 0:
			dmg *= 1.0 + 0.6 * Run.count(src.team, "salvo")
			show_item("salvo", t, src.team)
	if src.is_building and t is Unit and t.type != "boss" and Run.count(src.team, "stasis") > 0:
		t.slow_t = maxf(t.slow_t, 3.0 * Run.count(src.team, "stasis"))
	if Run.count(src.team, "marked") > 0:
		t.marks[src.type] = time
		if t.marks.size() >= 3 and t.marks.values().filter(func(x): return time - x <= 5.0).size() >= 3:
			if time >= t.marked_until and t.seen:
				fx.ring_burst(t.pos, t.radius + 1.6, Color("ff3a24"), 0.5)
			t.marked_until = time + 5.0
	if (t.is_building or t.d.get("role", "") == "heavy") and time >= t.barb_ready and Run.count(t.team, "barbed") > 0:
		t.barb_ready = time + 2.0
		for e in foes_in(t.pos, t.radius + 6.0, t.team).slice(0, 5):
			fx.tracer(t.center(), e.center(), Color("f0e6d0"), 0.1, Fx.TAIL)
			hit(e, grown(12.0 * Run.count(t.team, "barbed")), t, true)
	return dmg


## Bolted Doors: a bright ring for as long as they are closed.
func _bubble(t: Entity, sec: float) -> void:
	message.emit("Bolted Doors: %s is closed for %d s" % [t.d.name, sec], Color("7dffa0") if t.team == DB.PLAYER else GLOW[t.team])
	if events:
		events.bubble(t.id, sec)
	show_bubble(t, sec)


func show_bubble(t: Entity, sec: float) -> void:
	if fx.enabled:
		var m := fx.make_ring(t.radius * 3.4, GLOW[t.team], 0.2, 0.35)
		m.position = Vector3(t.pos.x, 0.14, t.pos.y)
		add_child(m)
		get_tree().create_timer(sec, false, true).timeout.connect(m.queue_free)


## Lamp Oil. Called every step while something burns; the damage comes in half-second bites.
func burn(e: Entity, dt: float) -> void:
	if int(e.burn_t * 2.0) != int((e.burn_t + dt) * 2.0):
		show_burn(e)
		hit(e, e.burn * 0.5 + e.st.armor, null, true)   # fire ignores armour


func heal(src: Unit, t: Entity) -> void:
	t.hp = minf(t.max_hp, t.hp + src.d.heal)
	if src.st.splash > 0:
		for e in near(t.pos, src.st.splash, src.team):
			if e != t and not e.is_building:
				e.hp = minf(e.max_hp, e.hp + src.d.heal)
	if events:
		events.pair(Events.HEAL, src.id, t.id)
	_hush(1)
	show_heal(src, t)
	_hush(-1)


func show_heal(src: Entity, t: Entity) -> void:
	Sfx.at("heal", t.pos)
	fx.tracer(src.center() + Vector3(0, 0.6, 0), t.center(), Color("ffe08a"), 0.1, Fx.RIBBON)
	if fx.enabled and t.seen and fx._room():
		for i in 2:
			fx.glyph(Fx.TWINKLE, t.center() + Vector3(0.35 * (i - 1), 0.1, 0.3), 0.26, 0.7, Color("fff0a8"), 0.0, Vector3(0, 1.6, 0), 0.25 + 0.1 * i)
	if src is Unit:
		src.recoil = 1.0


## `own`: its owner's choice, such as a building called off or a gift to the shrine. No item of either side acts on it.
func kill(e: Entity, src: Variant, own := false) -> void:
	if e.dead:
		return
	if events:
		events.died(e.id)
	_forget(e)
	_hush(1)
	_show_death(e)
	_hush(-1)
	if e.is_building:
		set_cells(e.cell, e.size, false)
		_count_beacons()
	if phase == Phase.PLAY and not e.summon and not own:
		_death_items(e, src)
	if e.team == DB.ENEMY:
		_enemy_died(e)
	else:
		_friend_died(e)
	e.queue_free()


## Items that act when something dies, for the side that killed it and the side that lost it.
## Blasts are delayed, so that chains ripple outwards instead of recursing.
func _death_items(e: Entity, src: Variant) -> void:
	var foe := 1 - e.team
	var killer: Variant = src if src != null and is_instance_valid(src) and src.team == foe else null
	if killer == null or not killer.summon:
		_kill_items(e, killer, foe)
	if e.is_building:
		return
	var n := Run.count(e.team, "dead_switch")
	if n > 0 and e.type != "boss":
		var goals := foes_in(e.pos, 10.0, e.team)
		if killer != null and not killer.dead and not killer in goals:
			goals.append(killer)
		goals.sort_custom(func(a, b): return a == killer or (b != killer and a.pos.distance_to(e.pos) < b.pos.distance_to(e.pos)))
		if not goals.is_empty() and projectiles.size() < MAX_EXTRA:
			fx.cue("dead_switch", e.center(), e.team)
			for i in 3 * n:
				homing("dagger", e.center(), e.team, goals[i % mini(3, goals.size())], grown(12.0), e, 0.07 * i)
	if e.d.get("role", "") == "heavy" and Run.count(e.team, "broodcore") > 0:
		fx.cue("broodcore", e.center(), e.team)
		for i in 3 * Run.count(e.team, "broodcore"):
			spawn_light(e.team, e.pos, 1.0).give({k = "amove", p = e.pos + Vector2(0, 1)})
	if e.type not in ["boss", "drum", "runner"] and not e.is_hero() and chance(e.team, 1.0 - pow(0.72, Run.count(e.team, "second_wind"))):
		var at := home_of(e.team, e.pos)
		if at != Vector2.INF:
			var u := spawn_unit(e.team, e.type, nearest_free(at + Vector2(4, 4)))
			if e.champ != "":
				u.crown(e.champ, e.champ_no)
			u.hp = u.max_hp * 0.5
			if u.is_worker():
				_send_mining(u)
			fx.cue("second_wind", e.center(), e.team)
			fx.cue("second_wind", u.center(), e.team)
			if e.team == DB.PLAYER:
				message.emit("Long Walk Home: %s is back" % u.title(), Color("7dffa0"))


func _kill_items(e: Entity, killer: Variant, foe: int) -> void:
	if foe == DB.PLAYER:
		Run.gold += Run.count(foe, "lucky_coin") * Run.reward(2)
	else:
		ai.money += Run.count(foe, "lucky_coin") * Run.reward(2)
	if Run.count(foe, "lucky_coin") > 0:
		show_item("lucky_coin", e, foe)
	if Run.count(foe, "volatile") > 0 and not _chained and _bursts.size() < MAX_EXTRA:
		fx.burst(e.center(), Color("ff7a3c") if foe == DB.PLAYER else GLOW[foe], 1.35, 6)
		_bursts.append({t = 0.12, p = e.pos, r = 2.6, dmg = grown(18.0 * Run.count(foe, "volatile")), team = foe, ichor = true})
	if Run.count(foe, "flash_fuel") > 0:
		fx.burst(e.center(), Color("ff8a3c"), 1.2, 5)
		for x in near(e.pos, e.radius + 2.5, e.team):
			x.burn_t = 3.0
			x.burn = grown(8.0 * Run.count(foe, "flash_fuel"))
	if e.is_building and Run.count(foe, "rally_flag") > 0:
		_plant_flag(foe, e.pos)
	if Run.count(foe, "blood_rush") > 0:
		_kill_times[foe].append(time)
		_kill_times[foe] = _kill_times[foe].filter(func(x): return time - x <= 2.0)
		if _kill_times[foe].size() >= 4:
			_kill_times[foe] = []
			fx.ring_burst(e.pos, 8.0, GLOW[foe], 0.7)
			for f in near(e.pos, 8.0, foe):
				f.rush_until = time + 7.0 * Run.count(foe, "blood_rush")
	if killer != null and killer is Unit:
		var ranks: Dictionary = Run.veterans[foe]
		ranks[killer.type] = ranks.get(killer.type, 0) + 1
		if ranks[killer.type] % 10 == 0 and Run.count(foe, "veteran") > 0:
			_stats_dirty = true
			show_item("veteran", killer, foe)
		if killer.d.get("role", "") == "light" and Run.count(foe, "contagion") > 0:
			fx.cue("contagion", killer.center(), foe)
			for f in near(killer.pos, 5.0, foe):
				if not f.is_building:
					f.drive_t = maxf(f.drive_t, 4.0 * Run.count(foe, "contagion"))
	if e is Unit and not e.is_worker() and not e.is_hero() and e.type not in ["boss", "drum", "runner"] and chance(foe, 0.1 * Run.count(foe, "ghosts")):
		if ents.filter(func(x): return x.team == foe and x.summon and not x.is_building).size() < MAX_GHOSTS:
			var g := spawn_unit(foe, e.type, e.pos)
			g.summon = true
			g.life = 30.0
			g.give({k = "amove", p = e.pos + Vector2(0, 0.5)})
			fx.cue("ghosts", e.center(), foe)


## Victory Banner: how much faster friends near one are. The first gives 30%, every further one 15%.
static func banner_k(team: int) -> float:
	return 1.15 + 0.15 * maxi(1, Run.count(team, "rally_flag"))


## Victory Banner: 20 seconds of haste for friends around it.
func _plant_flag(team: int, at: Vector2) -> void:
	if events:
		events.flag(at, team)
	_flags.append({p = at, team = team, until = time + 20.0, node = fx.flag(at, 8.0, GLOW[team])})


func _tick_flags() -> void:
	for i in range(_flags.size() - 1, -1, -1):
		var f: Dictionary = _flags[i]
		if time > f.until:
			if f.node:
				f.node.queue_free()
			_flags.remove_at(i)
			continue
		for e in near(f.p, 8.0, f.team):
			e.flag_until = time + 0.6


## A ghost or a Flat-Packed Tower whose time is up.
func fade(e: Entity) -> void:
	fx.ring_burst(e.pos, e.radius + 0.8, GLOW[e.team])
	_forget(e)
	if e.is_building:
		set_cells(e.cell, e.size, false)
	e.queue_free()


func spawn_light(team: int, around: Vector2, r: float) -> Unit:
	return spawn_unit(team, DB.LIGHT[team], nearest_free(around + Vector2.from_angle(randf() * TAU) * r))


## Where a side's units come back to: the Keep, or the closest Great hall or War tent.
func home_of(team: int, from: Vector2) -> Vector2:
	if team == DB.PLAYER:
		var c: Variant = main_core() if _homes[team].size() != 1 else _homes[team][0]
		return c.pos if c else Vector2.INF
	var best := Vector2.INF
	for e in _homes[team] if not _homes[team].is_empty() else ents:
		if e.team == team and e.type in ["great_hall", "war_tent"] and (best == Vector2.INF or e.pos.distance_to(from) < best.distance_to(from)):
			best = e.pos
	return best


func _show_death(e: Entity) -> void:
	if e is Boss and e.look:
		e.look.fall()
	if e.seen:
		Sfx.death(e)
	if e.team == DB.ENEMY:
		fx.corpse(e)
	else:
		fx.wreck(e)


## Takes an entity out of the simulation. Nothing may find it once it is freed.
func _forget(e: Entity) -> void:
	e.dead = true
	ents.erase(e)
	by_id.erase(e.id)
	if e.is_building and e.d.has("wall"):
		walls -= 1
	if e.hkey >= 0:
		_cells[e.team][e.hkey].erase(e)
	e.crowd_cell.erase(e)
	_homes[e.team].erase(e)


## A Loot runner is back at the hive: it hands in what it didn't spend and leaves the map.
func courier_home(u: Unit) -> void:
	ai.money += u.carried_credits
	if u.carried_item != "":
		Run.add_item(u.carried_item, true)
		item_found.emit(u.carried_item, true)
		Sfx.play("enemy_chest")
	_forget(u)
	u.queue_free()


func _enemy_died(e: Entity) -> void:
	if phase == Phase.PLAY:
		Run.kills += 1
		_hero_learns(e)
	if e is Unit and e.champ != "" and phase == Phase.PLAY:
		_champion_died(e)
	if e is Unit and e.carried_credits > 0:
		Run.gold += e.carried_credits
		message.emit("%s down: +%d gold" % [e.title(), e.carried_credits], Color("ffc04d"))
		fx.text(e.center(), "+%d gold" % e.carried_credits, Color("ffc04d"))
		Sfx.play("coins", 4.0)
	if e is Unit and e.carried_item != "":
		message.emit("Loot runner down: it dropped its chest", Color("ffc04d"))
		_free_chest(e.carried_tier, nearest_free(e.pos)).known = true
	if e.type == "boss":
		_win_run()
		return
	if e.is_building:
		_update_creep()
		if e.type == "great_hall" and phase == Phase.PLAY:
			message.emit("Great hall destroyed! The warlord's best chest is yours.", Color("7dffa0"))
			_free_chest("large", e.pos)
		if e.type == "loot_pile" and phase == Phase.PLAY:
			var lost := Run.take_enemy_item()
			if lost != "":
				message.emit("Loot pile destroyed! The orcs lost their %s." % DB.item(lost).name, Color("7dffa0"))
			else:
				message.emit("Loot pile destroyed! There is a free chest under it.", Color("7dffa0"))
				_free_chest("small", e.pos)
		var o := objectives_left()
		if phase == Phase.PLAY and not Run.is_boss_stage() and o.great_hall + o.war_tent == 0:
			_clear_stage()


## A champion always leaves something: a chest or a purse.
func _champion_died(e: Unit) -> void:
	Run.note("champion")
	_check_goals()
	if e.bandit or twist == "fair" or randf() < 0.25:
		_free_chest("small", nearest_free(e.pos)).known = true
		message.emit("%s is no more, and left a chest" % e.title(), Color("ffc04d"))
	else:
		var n := Run.bounty(Choices.CHAMP_GOLD)
		Run.gold += n
		message.emit("%s is no more, and left %d gold" % [e.title(), n], Color("ffc04d"))
		fx.text(e.center(), "+%d gold" % n, Color("ffc04d"))
	Sfx.play("coins", 4.0)


func _friend_died(e: Entity) -> void:
	if not e.is_building and e.is_hero() and not e.summon and e.type == Run.hero:
		hero_t = Choices.HERO_BACK + Choices.HERO_BACK_LEVEL * Run.hero_level()
		message.emit("%s has fallen, and will be back in %d s" % [e.d.name, hero_t], Color("ff6a5a"))
	if e.type == "keep" and e.progress >= 1.0 and keep_t <= 0.0 and main_core() == null and phase in [Phase.PLAY, Phase.CLEARED]:
		keep_t = DB.KEEP_GRACE
		if mine("villager").is_empty():
			_lose()
			return
		message.emit("Your last Keep has fallen! Finish another within %d s" % DB.KEEP_GRACE, Color("ff6a5a"))
		Sfx.play("alarm")


## Without a finished Keep the run is over after a while, or at once when nobody is left to build one.
func _tick_keep(dt: float) -> void:
	if keep_t <= 0.0:
		return
	if main_core() != null:
		keep_t = 0.0
		message.emit("A Keep stands again. That was close.", Color("7dffa0"))
		return
	if phase == Phase.PLAY:
		keep_t = maxf(0.0, keep_t - dt)
	if keep_t <= 0.0 or mine("villager").is_empty():
		_lose()


func _lose() -> void:
	keep_t = 0.0
	phase = Phase.OVER
	Sfx.play("defeat")
	run_over.emit(false)


## Where a Villager runs from an attacker: behind the closest Keep or Watchtower. INF when there is none.
func refuge(u: Unit, from: Vector2) -> Vector2:
	var best: Entity = null
	var least := INF
	for e in ents:
		if e.team == u.team and e.is_building and e.type in ["keep", "watchtower"] and e.progress >= 1.0:
			var s: float = e.pos.distance_to(u.pos) + (12.0 if e.pos.distance_to(from) + 2.0 < e.pos.distance_to(u.pos) else 0.0)
			if s < least:
				least = s
				best = e
	if best == null:
		return Vector2.INF
	var way := (best.pos - from).normalized() if best.pos.distance_to(from) > 0.5 else Vector2.DOWN
	return nearest_free(best.pos + way * (best.radius * 1.2 + 1.2) + way.orthogonal() * (u.turn % 5 - 2) * 0.9)


func _clear_stage() -> void:
	phase = Phase.CLEARED
	phase_t = LEAVE_TIME
	for e in ents.duplicate():
		if e.team == DB.ENEMY:
			kill(e, null)
	offers = Choices.offers(Run.stage + 1, map_seed)
	offer_pick = 0
	gifts = Run.roll_items(Choices.GIFTS, Choices.GIFT_ODDS)
	message.emit("The horde is broken! Lift off before the neighbours hear about it.", Color("7dffa0"))
	Sfx.play("stage_won")
	cleared.emit()


func _win_run() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	for e in ents.duplicate():
		if e.team == DB.ENEMY:
			kill(e, null)
	Sfx.play("victory")
	run_over.emit(true)


# --------------------------------------------------------------------- chests
func add_chest(tier: String, at: Vector2) -> Chest:
	var c := Chest.new()
	add_child(c)
	c.setup(self, tier, at)
	enlist(c)
	chests.append(c)
	return c


func _free_chest(tier: String, at: Vector2) -> Chest:
	var c := add_chest(tier, at)
	c.cost = 0
	c.free_reward = true
	return c


func buy_chest(c: Chest, buyer: Unit) -> bool:
	if c.opened:
		return false
	var odds: Array = DB.CHESTS[c.tier].odds
	if buyer.team == DB.PLAYER:
		if Run.gold < c.cost:
			message.emit("This chest costs %d gold. It is firm about that." % c.cost, Color("ff6a5a"))
			Sfx.play("deny")
			return false
		Run.gold -= c.cost
		Run.chests += 1
		var id := Run.roll_item(odds)
		Run.add_item(id)
		item_found.emit(id, false)
		Sfx.play("chest_" + c.tier)
	else:
		buyer.carried_credits = 0
		Run.enemy_chests += 1
		var id := Run.roll_item(odds)
		if ai.loot_pile(c.pos) != null:
			buyer.carried_item = id       # the hive has it once the Loot runner is home
			buyer.carried_tier = c.tier
		else:
			Run.add_item(id, true)
			item_found.emit(id, true)
			Sfx.play("enemy_chest")
	fx.burst(Vector3(c.pos.x, 1.0, c.pos.y), DB.CHESTS[c.tier].color, 2.2, 18)
	c.open()
	chests.erase(c)
	by_id.erase(c.id)
	for f in finds.duplicate():
		if f.kind == "camp" and f.pos.distance_to(c.pos) < 5.0:
			_gone(f)       # nothing left to guard
	_check_goals()
	if Run.count(buyer.team, "guard_dog") > 0:
		_guard_dog(buyer.team, c.pos)
	return true


func _check_goals() -> void:
	for line in Choices.check_goals() if Choices.keep else []:
		message.emit(line, Color("ffc04d"))


# ------------------------------------------------------------- things to find
func add_find(kind: String, at: Vector2) -> Find:
	var f := Find.new()
	add_child(f)
	f.setup(self, kind, at)
	enlist(f)
	finds.append(f)
	f.visible = false
	return f


## It has given what it had.
func _gone(f: Find) -> void:
	finds.erase(f)
	by_id.erase(f.id)
	f.use_up()
	fx.burst(Vector3(f.pos.x, 1.0, f.pos.y), Choices.FINDS[f.kind].color, 2.0, 14)


## A unit has reached something. The merchant and the shrine then wait for a choice, see trade().
func visit(f: Find, u: Unit) -> void:
	if f.opened:
		return
	if u.team == DB.ENEMY:
		_orc_visit(f, u)
		return
	match f.kind:
		"merchant", "shrine":
			if not f.met:
				message.emit("The merchant unrolls his rug" if f.kind == "merchant" else "The shrine opens one eye", Color("ffc04d"))
			f.met = true
		"cage":
			if near(f.pos, 9.0, DB.ENEMY).any(func(e): return not e.is_building and not e.is_worker()):
				message.emit("Not while the guards are watching", Color("ff6a5a"))
				return
			var type := f.prisoner()
			var free := spawn_unit(DB.PLAYER, type, nearest_free(f.pos))
			free.crown("shielded" if type == "footman" else "frosty", f.id % 2 if type == "footman" else [2, 4][f.id / 2 % 2])
			free.home = nearest_free(f.pos + Vector2(0, 3.6))
			free.give({k = "move", p = free.home})       # out of the cage first
			message.emit("%s is free and fights for you" % free.title(), Color("7dffa0"))
			Sfx.at("finished", f.pos)
			_gone(f)
		"catapult":
			if not Run.can_afford(Choices.MEND):
				message.emit("Mending the catapult takes %d wood" % Choices.MEND.wood, Color("ff6a5a"))
				return
			Run.pay(Choices.MEND)
			_gone(f)
			_mended(DB.PLAYER, "catapult", f.pos)
			message.emit("The old catapult creaks, and works", Color("7dffa0"))
		"cart":
			var n := Run.bounty(Choices.CART_GOLD)
			Run.gold += n
			message.emit("The treasure cart is yours: +%d gold" % n, Color("ffc04d"))
			fx.text(Vector3(f.pos.x, 1.5, f.pos.y), "+%d gold" % n, Color("ffc04d"))
			Sfx.play("coins", 4.0)
			_gone(f)


func _mended(team: int, type: String, at: Vector2) -> void:
	var spot := find_spot(type, at, 9.0, team)
	if spot != Vector2.INF:
		place_building(team, type, spot)
		Sfx.at("place", spot)


## The orcs use what they find, and pay for it like anyone else.
func _orc_visit(f: Find, u: Unit) -> void:
	if f.kind in ["merchant", "shrine"]:
		if ai.money < f.cost:
			return
		ai.money -= f.cost
		var id: String = f.goods.pick_random() if f.kind == "merchant" else Run.roll_item(Choices.SHRINE_ODDS)
		Run.add_item(id, true)
		item_found.emit(id, true)
		Sfx.play("enemy_chest")
	elif f.kind == "cage":
		ai.money += Run.bounty(20)
	elif f.kind == "catapult":
		if ai.growth < 3.0:
			return
		ai.growth -= 3.0
		_mended.call_deferred(DB.ENEMY, "spike_tower", f.pos)
	elif f.kind == "cart":
		u.carried_credits += Run.bounty(Choices.CART_GOLD)      # stop it on the way home and the gold is yours
	else:
		return
	if f.known:
		message.emit({merchant = "The orcs were at the merchant first", shrine = "The orcs have fed the shrine", cage = "The orcs dragged the captive off for ransom",
			catapult = "The orcs made a Spike tower of the old catapult", cart = "The orcs have the treasure! Stop the one who carries it"}[f.kind], DB.ENEMY_COLOR)
	_gone(f)


## A player's choice at the merchant (which of three) or at the shrine (0 gold, 1 lives).
func trade(f: Find, i: int) -> bool:
	if not f.met or f.opened:
		return false
	var id := ""
	if f.kind == "merchant" and i < f.goods.size():
		if Run.gold < f.price(i):
			why = "Not enough gold"
			return false
		Run.gold -= f.price(i)
		id = f.goods[i]
	elif f.kind == "shrine" and i == 0:
		if Run.gold < f.cost:
			why = "Not enough gold"
			return false
		Run.gold -= f.cost
		id = Run.roll_item(Choices.SHRINE_ODDS)
	elif f.kind == "shrine" and i == 1:
		var men := volunteers(f)
		if men.size() < Choices.LIVES:
			why = "The shrine wants to see %d soldiers next to it" % Choices.LIVES
			return false
		for u in men.slice(0, Choices.LIVES):
			fx.cue("ghosts", u.center(), DB.PLAYER)
			kill(u, null, true)
		id = Run.roll_item(Choices.SHRINE_ODDS)
	else:
		return false
	_gone(f)
	Run.add_item(id)
	item_found.emit(id, false)
	Sfx.play("chest_large")
	return true


## Soldiers close to a shrine, the least valuable first.
func volunteers(f: Find) -> Array:
	var men := near(f.pos, 14.0, DB.PLAYER).filter(func(e): return not e.is_building and not e.d.get("worker", false) and not e.summon and e.champ == "" and not e.is_hero())
	men.sort_custom(func(a, b): return a.d.get("supply", 9) * 1000.0 + a.hp < b.d.get("supply", 9) * 1000.0 + b.hp)
	return men


# ------------------------------------------------------------ horn of command
func horn_left(power: String) -> float:
	return maxf(0.0, horn_ready.get(power, 0.0) - time)


func blow_horn(slot: int, at: Vector2) -> bool:
	if slot >= Run.horns.size():
		return false
	var power: String = Run.horns[slot]
	var h: Dictionary = Choices.HORNS[power]
	if horn_left(power) > 0:
		why = "The horn needs another %d s of breath" % ceili(horn_left(power))
		return false
	if not explored(at) or not Rect2(4, 4, SIZE - 8, SIZE - 8).has_point(at):
		why = "Nobody has been there yet"
		return false
	match power:
		"rocks":
			fx.telegraph(at, h.r, 1.0, Color("ffb347"))
			for i in Choices.ROCKS:
				drop_rock(at + Vector2.from_angle(randf() * TAU) * h.r * sqrt(randf()), 0.8 + i * 0.22, grown(Choices.ROCK_DMG))
		"arms":
			var men := mine("villager")
			if men.is_empty():
				return false
			for u in men:
				u.leave_mine()
				u.take_arms(Choices.ARMS_TIME)
			Commands.spread(self, men, at, "amove")
		"barricade":
			var way := (at - START).normalized().orthogonal()
			var up := 0
			for i in Choices.WALLS:
				var p := snap("barricade", at + way * (i - (Choices.WALLS - 1) * 0.5) * 2.1)
				if can_place("barricade", p):
					var b := place_building(DB.PLAYER, "barricade", p)
					b.summon = true
					b.life = Choices.WALL_TIME
					b.model.rotation.y = -way.angle()
					up += 1
			if up == 0:
				why = "No room for a barricade"
				return false
		"feast":
			for e in near(at, h.r, DB.PLAYER):
				if not e.is_building:
					e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.6)
			fx.ring_burst(at, h.r, Color("7dffa0"), 0.8)
		"fright":
			for e in near(at, h.r, DB.ENEMY):
				if e.is_building or e.type in ["boss", "drum"] or e.champ != "":
					continue
				var v: Vector2 = (e.pos - at).normalized() if e.pos != at else Vector2.UP
				e.orders.push_front({k = "move", p = nearest_free((e.pos + v * e.speed() * Choices.FRIGHT_TIME).clamp(Vector2(6, 6), Vector2(SIZE - 6, SIZE - 6)))})
				e._begin()
			fx.ring_burst(at, h.r, Color("c9a0ff"), 0.8)
	horn_ready[power] = time + h.cd
	Sfx.play("war_shout" if power == "fright" else "attack_horn")
	return true


## One of the rocks that fall from the sky.
func drop_rock(at: Vector2, delay: float, dmg: float) -> void:
	if events:
		events.rockfall(at, delay)
	projectiles.append({from = Vector3(at.x - 3.0, 26.0, at.y - 5.0), to = Vector3(at.x, 0.3, at.y), t = -delay, dur = 0.75, arc = 0.0,
		target = null, src = null, by = "catapult", team = DB.PLAYER, dmg = dmg, splash = 1.9, col = Color("ffb05a"), size = 0.75, tag = "mortar", node = null})


func _guard_dog(team: int, at: Vector2) -> void:
	var type := "watchtower" if team == DB.PLAYER else "spike_tower"
	var spot := find_spot(type, at, 6.0, DB.ENEMY)
	if spot == Vector2.INF:
		return
	var b := place_building(team, type, spot)
	b.summon = true
	b.life = 45.0 * Run.count(team, "guard_dog")
	fx.cue("guard_dog", Vector3(spot.x, 0.8, spot.y), team)
	Sfx.at("place", spot)


# ----------------------------------------------------------- landing and lift-off
func _land() -> void:
	phase = Phase.LANDING
	phase_t = 3.2
	if Run.saved_buildings.is_empty():
		place_building(DB.PLAYER, "keep", START)
		var begin: Dictionary = Choices.STARTS[Run.start]
		var i := 0
		for t in begin.units:
			for k in begin.units[t]:
				spawn_unit(DB.PLAYER, t, START + (Vector2(-2.5 + i, 3.6) if t == "villager" else Vector2(5.0 + i % 3 * 1.2, -8.0 + i / 3 * 1.3)))
				i += 1
		if Run.hero != "":
			spawn_unit(DB.PLAYER, Run.hero, nearest_free(START + Vector2(4.5, 4.0)))
		if begin.has("walls"):
			_first_walls()
		for t in begin.get("buildings", []):
			place_building(DB.PLAYER, t, find_spot(t, START + Vector2(8, -7), 12.0))
	else:
		# The main Keep first, then the biggest, so that anything that no longer fits is
		# small and easy to move
		var list := Run.saved_buildings.duplicate()
		var order := func(s): return 1000.0 if s.type == "keep" and s.off == Vector2.ZERO else (0.0 if DB.BUILDINGS[s.type].has("wall") else DB.BUILDINGS[s.type].size * 100.0) - minf(s.off.length(), 99.0)
		list.sort_custom(func(a, b): return order.call(a) > order.call(b))
		var rallies := []
		var unfit := 0
		for s in list:
			var at := _landing_spot(s.type, START + s.off)
			if at == Vector2.INF:
				if s.type in ["wall", "gate"]:
					Run.gold += DB.BUILDINGS.wall.gold + (DB.GATE.gold if s.type == "gate" else 0)
					Run.wood += DB.BUILDINGS.wall.wood + (DB.GATE.wood if s.type == "gate" else 0)
					unfit += 1
				continue
			var b := place_building(DB.PLAYER, s.type, at, s.progress)
			b.hp = b.max_hp * minf(1.0, s.hp + 0.35)
			came[s.get("was", 0)] = b.id
			if s.has("rally"):
				rallies.append([b, s])
		if unfit > 0:
			message.emit.call_deferred("%d pieces of wall don't fit on this land. You get their price back" % unfit, Color("ffc04d"))
		for x in rallies:
			_carry_rally(x[0], x[1])
		var i := 0
		var parked: Array = []
		# Villagers stay at the Keep; the army stands in the open, just outside the base, on the side the orcs come from
		var ahead := (Vector2(SIZE, SIZE) / 2 - START).normalized()
		var edge := 8.0
		for b in ents:
			if b.team == DB.PLAYER and b.is_building and not b.d.has("wall"):
				edge = maxf(edge, (b.pos - START).dot(ahead) + b.size * 0.7)
		var front := START + ahead * (minf(edge, 20.0) + 6.0)
		var foes := ents.filter(func(e): return e.team == DB.ENEMY)
		while front.distance_to(START) > 6.0 and foes.any(func(e): return e.pos.distance_to(front) < 18.0):
			front = front.move_toward(START, 1.0)
		# the Keep always has a few spare Villagers, so a stage never starts without an economy
		var crew := Run.saved_units.duplicate()
		for n in 3 - crew.filter(func(s): return s.type == "villager").size():
			crew.append({type = "villager", hp = 1.0})
		if Run.hero != "" and not crew.any(func(s): return s.type == Run.hero):
			crew.append({type = Run.hero, hp = 1.0})
		for s in crew:
			var u := spawn_unit(DB.PLAYER, s.type, nearest_free(START + Vector2.from_angle(i * 2.4) * 4.5))
			u.pos = _parking(u, START if u.is_worker() else front, parked, foes)
			u.prev = u.pos
			u.home = u.pos          # idle units walk back to their home
			parked.append(u)
			if s.get("champ", "") != "":
				u.crown(s.champ, s.no)
			u.hp = u.max_hp * minf(1.0, s.hp + 0.35)
			came[s.get("was", 0)] = u.id
			i += 1
		came.erase(0)
	_welcome()
	for e in ents:
		if e.team == DB.PLAYER:
			if e.is_building:
				e.lift = 45.0
			else:
				e.position_lift = 45.0


## The Masons bring a corner of wall towards the middle of the land, with a gate in each half.
func _first_walls() -> void:
	var out := (Vector2(SIZE, SIZE) / 2 - START).sign()
	for side in 2:
		for i in 7:
			var off := Vector2(11.5, 11.5 - 2.0 * i) if side == 0 else Vector2(11.5 - 2.0 * i, 11.5)
			var at := _landing_spot("wall", START + off * out)
			if at != Vector2.INF and (side == 0 or i > 0):
				place_building(DB.PLAYER, "gate" if i == 4 else "wall", at)


## A rally point keeps its place beside the building. One on a mine or a tree looks for another of its kind.
func _carry_rally(b: Building, s: Dictionary) -> void:
	if s.has("rally_kind"):
		var n := nearest_node(b.pos, s.rally_kind, 26.0)
		if n:
			b.rally = n.pos
			b.rally_node = n
		return
	b.rally = nearest_free((b.pos + s.rally).clamp(Vector2(4, 4), Vector2(SIZE - 4, SIZE - 4)))


## Who or what the twist of this land has waiting for the base.
func _welcome() -> void:
	if twist == "fort":
		for t in ["watchtower", "watchtower", "catapult"]:
			var at := find_spot(t, START + Vector2(11, -11), 24.0)
			if at != Vector2.INF:
				var b := place_building(DB.PLAYER, t, at)
				for u in mine():         # nobody stands inside it
					if not u.is_building and not u.air and solid(u.pos):
						u.pos = _parking(u, b.pos, _landed_units(u), [])
						u.prev = u.pos
						u.home = u.pos
	elif twist == "swords":
		for t in Choices.HIRED:
			for i in Choices.HIRED[t]:
				var u := spawn_unit(DB.PLAYER, t, START)
				u.pos = _parking(u, START + Vector2(9, -8), _landed_units(u), [])
				u.prev = u.pos
				u.home = u.pos


func _landed_units(but: Unit) -> Array:
	return mine().filter(func(e): return not e.is_building and e != but)


## A place for a unit to come down near `home`, clear of buildings, gold, the hive and those already there.
func _parking(u: Unit, home: Vector2, parked: Array, foes: Array) -> Vector2:
	var mines := nodes.filter(func(n): return n.kind == "gold")
	for i in 1600:
		var p := home + Vector2.from_angle(i * 2.4) * 0.45 * sqrt(i)
		if solid(p) or mines.any(func(n): return n.pos.distance_to(p) < ResourceNode.MINE_R + 1.2 + u.radius or n.door().distance_to(p) < 1.5 + u.radius):
			continue
		if not u.air and nodes.any(func(n): return n.kind == "wood" and n.pos.distance_to(p) < n.radius + u.radius + 0.15):
			continue       # a trunk is thinner than the cell it blocks
		if parked.any(func(o): return o.air == u.air and o.pos.distance_to(p) < o.room + u.room + 0.25):
			continue
		if foes.any(func(e): return e.pos.distance_to(p) < 12.0):
			continue
		var tight := false
		for k in 8:
			tight = tight or solid(p + Vector2.from_angle(TAU * k / 8) * (u.radius + 0.3))
		if not tight:
			return p
	return _parking(u, START, parked, foes) if home != START else u.pos      # no room out there: beside the Keep


## Where a carried building comes down: its old place if that is free, on the map and
## away from the hive, otherwise the nearest place towards home.
func _landing_spot(type: String, want: Vector2) -> Vector2:
	if DB.BUILDINGS[type].has("wall"):         # a wall somewhere else is no use to anybody
		var place := snap(type, want)
		for n in nodes.duplicate():
			var v: Vector2 = (n.pos - place).abs()
			if n.kind == "wood" and maxf(v.x, v.y) < 1.5:
				remove_node3(n)
		return place if can_place(type, place) else Vector2.INF
	want = want.clamp(Vector2(8, 8), Vector2(SIZE - 8, SIZE - 8))
	var hive := ents.filter(func(e): return e.team == DB.ENEMY)
	while want.distance_to(START) > 2.0 and hive.any(func(e): return e.pos.distance_to(want) < 17.0):
		want = want.move_toward(START, 2.0)
	var at := snap(type, want)
	# trees are no match for a flying castle
	var half: float = DB.BUILDINGS[type].size * 0.5 + 1.0
	for n in nodes.duplicate():
		var v: Vector2 = (n.pos - at).abs()
		if n.kind == "wood" and maxf(v.x, v.y) < half:
			remove_node3(n)
	if not can_place(type, at):
		at = find_spot(type, at, 30.0)
	if at != Vector2.INF and hive.any(func(e): return e.pos.distance_to(at) < 14.0):
		at = Vector2.INF       # the nearest room was among the orcs
	return at if at != Vector2.INF else find_spot(type, START, 60.0)


func _send_mining(u: Unit, kind := "gold") -> void:
	var nn := nearest_node(u.pos, kind, 24.0)
	if nn:
		u.give({k = "gather", n = nn, kind = kind, at = nn.pos})


func _landed() -> void:
	phase = Phase.PLAY
	learn = Choices.horns_offered(map_seed)
	_check_goals()
	var hands := 0
	for e in ents:
		if e.team == DB.PLAYER:
			if e.is_building:
				fx.ring_burst(e.pos, e.size * 1.5, Color("ffd9b0"), 0.7)
				fx.burst(Vector3(e.pos.x, 0.3, e.pos.y), Color("c9a888"), 2.0, 14)
			elif e.is_worker():
				hands += 1
				_send_mining(e, "wood" if hands % 4 == 0 else "gold")     # three dig, one chops
	Sfx.play("touchdown")
	message.emit("Stage %d: %s" % [Run.stage, stage.name], Color("ffc04d"))
	if Run.is_boss_stage():
		message.emit("Something huge is getting up. Get ready.", Color("ff6a5a"))


func can_lift_off() -> bool:
	return phase == Phase.CLEARED and main_core() != null


func lift_off() -> void:
	if not can_lift_off():
		return
	if not gifts.is_empty():
		_take_gift(gifts[0])       # nobody chose, so the nearest one comes along
	phase = Phase.LIFTOFF
	phase_t = 5.0
	if not offers.is_empty():
		Run.land = offers[offer_pick]
	else:
		Run.land = ""
	var c := main_core()
	Run.saved_buildings = []
	Run.saved_units = []
	for e in ents:
		if not e.is_building:
			e.leave_mine()
		if e.team != DB.PLAYER or e.summon:
			continue
		if e.is_building:
			while not e.queue.is_empty():
				e.cancel_last()
			var s := {type = e.type, off = e.pos - c.pos, hp = e.hp / e.max_hp, progress = e.progress, was = e.id}
			if e.rally != Vector2.INF:
				s.rally = e.rally - e.pos
				if typeof(e.rally_node) == TYPE_OBJECT:       # a tree that is gone was still a tree
					s.rally_kind = e.rally_node.kind if is_instance_valid(e.rally_node) else "wood"
			Run.saved_buildings.append(s)
		else:
			if e.cargo > 0:
				deposit(e)
			Run.saved_units.append({type = e.type, hp = e.hp / e.max_hp, champ = e.champ, no = e.champ_no, was = e.id})
	Sfx.play("uproot")


func _animate_flight(dt: float) -> void:
	if phase == Phase.LIFTOFF:
		for f in _flags:
			if f.node:
				f.node.queue_free()
		_flags = []
	for e in ents:
		if e.team != DB.PLAYER:
			continue
		var h := 0.0
		if phase == Phase.LANDING:
			var k := clampf(phase_t / 3.2, 0.0, 1.0)
			h = 45.0 * k * k
		else:
			var k := clampf((5.0 - phase_t - (0.0 if not e.is_building else 0.8)) / 3.8, 0.0, 1.0)
			h = 60.0 * k * k * k
		if e.is_building:
			e.lift = h
		else:
			e.position_lift = h
			e.prev = e.pos


# ---------------------------------------------------------------------- guests
## Everything here is called by Snapshot while it reads what the host sent.
func clock(t: float) -> void:
	if host_time >= 0 and t > host_time:
		_gap = clampf(lerpf(_gap, t - host_time, 0.3), 0.034, 0.6)
	host_time = t
	if absf(time - t) > 0.4:
		time = t


## The entity with this number, made on the spot if it is new.
func arrive(id: int, type: String, team: int, at: Vector2) -> Entity:
	var e: Variant = find(id)
	if e is Entity:
		if e.type == type and e.team == team and (not e.is_building or e.pos.distance_to(at) < 0.1):
			return e
		drop(e, false)
	_next_id = id
	if DB.BUILDINGS.has(type):
		return place_building(team, type, at)
	var u := spawn_unit(team, type, at)
	u.glide_to(at)
	if u is Boss:
		boss = u
		boss_spawned.emit(u)
	return u


func arrive_chest(id: int, tier: String, at: Vector2) -> Chest:
	var c: Variant = find(id)
	if c is Chest:
		if c.tier == tier and c.pos.distance_to(at) < 0.1:
			return c
		chests.erase(c)
		c.queue_free()
	_next_id = id
	return add_chest(tier, at)


func arrive_find(id: int, kind: String, at: Vector2) -> Find:
	var f: Variant = find(id)
	if f is Find:
		if f.kind == kind and f.pos.distance_to(at) < 0.1:
			return f
		finds.erase(f)
		f.queue_free()
	_next_id = id
	return add_find(kind, at)


func arrive_node(id: int, kind: String, at: Vector2, full: int, way: Vector2) -> ResourceNode:
	var n: Variant = find(id)
	if n is ResourceNode:
		if n.kind == kind and n.pos.distance_to(at) < 0.1:
			n.full = full
			return n
		remove_node3(n)
	_next_id = id
	return add_node(kind, at, full, way)


## Takes something off the map; `show` = with a bang.
func drop(e: Entity, show: bool) -> void:
	_forget(e)
	if show:
		_show_death(e)
	if e.is_building:
		set_cells(e.cell, e.size, false)
		if e.team == DB.ENEMY:
			_update_creep()
	e.queue_free()


func enter_phase(p: int, left: float) -> void:
	var was := phase
	phase = p as Phase
	phase_t = left
	if was == Phase.LANDING and p != Phase.LANDING:
		for e in ents:
			if e.is_building:
				e.lift = 0.0
			else:
				e.position_lift = 0.0
	if p == Phase.CLEARED and was != Phase.CLEARED:
		cleared.emit()


func show_pause(player: int) -> void:
	if player == paused_by:
		return
	var was := paused_by
	paused_by = player
	get_tree().paused = player >= 0
	pause_changed.emit(player >= 0, player if player >= 0 else was)


## A guest's step: glide, fly, fade. Nothing is decided here.
func _puppet_step(dt: float) -> void:
	if phase != Phase.OVER:
		phase_t = maxf(0.0, phase_t - dt)
	if phase == Phase.PLAY:
		Run.time += dt
		ai.wave_t -= dt
	for e in ents:
		if not e.is_building:
			e.puppet_tick(dt, _gap * 1.25)     # a little slow, so that nobody stops when a report is late
			if e.burn_t > 0 and int(time * 2.0) != int((time - dt) * 2.0):
				show_burn(e)
			if e.type == "drum" and Entity.ok(boss) and boss.shell_t > 0:
				boss.louder(e)
			continue
		e.target = find(e.aim_id) if e.aim_id > 0 else null
		if not e.queue.is_empty():
			e.train_t = minf(e.train_t + dt, e.train_time())
	_tick_flags()
	if phase == Phase.LANDING or phase == Phase.LIFTOFF:
		_animate_flight(dt)
	_index_entities()
	if phase == Phase.LIFTOFF:
		return
	_tick_projectiles(dt)
	_tick_bolts(dt)
	_update_vision(dt)


# ------------------------------------------------------------------- main loop
func _physics_process(dt: float) -> void:
	if events:
		events.open()
	_step(dt)
	if events:
		events.close()


func _step(dt: float) -> void:
	time += dt
	step += 1
	if puppet:
		_puppet_step(dt)
		return
	match phase:
		Phase.LANDING:
			phase_t -= dt
			_animate_flight(dt)
			_update_vision(dt)
			if phase_t <= 0:
				_landed()
			return
		Phase.LIFTOFF:
			phase_t -= dt
			_animate_flight(dt)
			if phase_t <= 0:
				phase = Phase.OVER
				stage_done.emit()
			return
		Phase.CLEARED:
			phase_t -= dt
			if phase_t <= 0 and can_lift_off():
				lift_off()
				return
			phase_t = maxf(phase_t, 0.0)
	_tick_keep(dt)
	_tick_hero(dt)
	_path_budget = 14
	_indexed -= 1
	if _indexed <= 0:
		_indexed = 3
		_index_entities()
	if phase == Phase.PLAY:
		Run.tick(dt)
		ai.tick(dt)
		for team in 2:
			_tick_orbital(team, dt)
		_flag_t -= dt
		if _flag_t <= 0:
			_flag_t = 0.4
			_tick_flags()
		if _stats_dirty:
			recalc_stats()
		_scale_t -= dt
		if _scale_t <= 0:
			_scale_t = 10.0
			recalc_stats()   # the hive toughens with time
	for e in ents.duplicate():
		if e.nap > 0:
			e.nap -= 1
			e.owed += dt
			e.prev = e.pos
			e.pos += e.stride
		elif not e.dead:
			e.tick(dt)
			if phase == Phase.LIFTOFF:
				return
	_tick_projectiles(dt)
	_tick_bolts(dt)
	for i in range(_bursts.size() - 1, -1, -1):
		_bursts[i].t -= dt
		if _bursts[i].t <= 0:
			var b: Dictionary = _bursts[i]
			_bursts.remove_at(i)
			if b.has("on"):
				if Entity.ok(b.on):
					b.p = b.on.pos
				fx.burst(Vector3(b.p.x, 0.8, b.p.y), GLOW[b.team], 1.35, 6)
			if b.has("beam"):
				fx.beam(b.p, MAGIC[b.team] if b.get("src") != null else Color("ff6a5a") if b.team == DB.PLAYER else GLOW[b.team])
				Sfx.at("blast", b.p)
			var from: Variant = b.get("src")
			_chained = b.has("ichor")
			splash_hit(b.p, b.r, b.dmg, from if is_instance_valid(from) else null, true, b.team, true)
			_chained = false
	_update_vision(dt)


## Angry Weather: a marked circle, and a second later the strike.
func _tick_orbital(team: int, dt: float) -> void:
	if Run.count(team, "orbital") == 0:
		return
	_strike_t[team] -= dt * Run.count(team, "orbital")
	if _strike_t[team] > 0:
		return
	var foes := ents.filter(func(e): return e.team != team and (e.type == "boss" or (sees(e.pos) if team == DB.PLAYER else not near(e.pos, 9.0, team).is_empty())))
	var fighters := foes.filter(func(e): return e.is_building or not e.is_worker())
	if not fighters.is_empty():
		foes = fighters
	if foes.is_empty():
		_strike_t[team] = 0.5
		return
	_strike_t[team] = 12.0
	var t: Entity = foes.pick_random()
	fx.telegraph(t.pos, 2.2, 1.0, GLOW[team])
	fx.cue("orbital", t.center(), team)
	_bursts.append({t = 1.0, p = t.pos, r = 2.2, dmg = grown(85.0), team = team, beam = true})


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	Look.advance(delta, cam.global_position.y / maxf(0.2, cam.global_basis.z.y) if cam else 30.0, ents.size())
	for e in ents:
		e.update_visual(delta)
	if fx.enabled:
		_draw_projectiles(delta)


# -------------------------------------------------------------- sight and fog
func _update_vision(dt: float) -> void:
	_vis_t -= dt
	if _vis_t > 0:
		return
	_vis_t = 0.12
	_vision.fill(0)
	var done := {}     # crowds share a cell: stamp it once
	for e in ents:
		if e.team != DB.PLAYER and e.type != "boss":     # the boss lights up its own surroundings
			continue
		var r := int(e.d.sight * sight_k * 0.5 * (0.5 if e.is_building and e.progress < 1.0 else 1.0))
		var cx := int(e.pos.x * 0.5)
		var cy := int(e.pos.y * 0.5)
		var key := (r * FOG + cy) * FOG + cx
		if done.has(key):
			continue
		done[key] = true
		if cx >= r and cy >= r and cx < FOG - r and cy < FOG - r:
			var at := cy * FOG + cx
			for o in _stamp_offsets(r):
				_vision[at + o] = 1
				_explored[at + o] = 1
			continue
		for o: Vector2i in _stamp(r):
			var x := cx + o.x
			var y := cy + o.y
			if x >= 0 and y >= 0 and x < FOG and y < FOG:
				_vision[y * FOG + x] = 1
				_explored[y * FOG + x] = 1
	if puppet:
		_fade_fog()     # the host says who is in sight
		return
	for e in ents:
		if e.team == DB.ENEMY:
			var now := sees(e.pos)
			if e.is_building:
				if now:
					enemy_seen[e.get_instance_id()] = true
				e.seen = now or enemy_seen.has(e.get_instance_id())
			else:
				e.seen = now or e.type in ["boss", "runner"]
	for c in chests:
		if not c.known and sees(c.pos):
			c.known = true
		c.visible = c.known
	for f in finds:
		if not f.known and sees(f.pos):
			f.known = true
			message.emit("Found: %s" % Choices.FINDS[f.kind].name, Color("ffc04d"))
		f.visible = f.known
	_fade_fog()


func _fade_fog() -> void:
	if _fog_tex:
		for i in _fog.size():
			var want := 255 if _vision[i] == 1 else (115 if _explored[i] == 1 else 18)
			var have := _fog[i]
			if have != want:
				_fog[i] = mini(have + 60, want) if have < want else maxi(have - 24, want)
		_fog_tex.update(_fog_image())


## With a coarser copy inside, which the clouds use for a soft edge.
func _fog_image() -> Image:
	var img := Image.create_from_data(FOG, FOG, false, Image.FORMAT_R8, _fog)
	img.generate_mipmaps()
	return img


func _stamp_offsets(r: int) -> PackedInt32Array:
	if not _offsets.has(r):
		var a := PackedInt32Array()
		for o in _stamp(r):
			a.append(o.y * FOG + o.x)
		_offsets[r] = a
	return _offsets[r]


func _stamp(r: int) -> Array:
	if not _stamps.has(r):
		var a: Array = []
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if x * x + y * y <= r * r + r * 0.6:
					a.append(Vector2i(x, y))
		_stamps[r] = a
	return _stamps[r]


func _fog_i(p: Vector2) -> int:
	return clampi(int(p.y * 0.5), 0, FOG - 1) * FOG + clampi(int(p.x * 0.5), 0, FOG - 1)


func sees(p: Vector2) -> bool:
	return _vision[_fog_i(p)] == 1


func explored(p: Vector2) -> bool:
	return _explored[_fog_i(p)] == 1


func reveal_all() -> void:
	_explored.fill(1)


func fog_texture() -> Texture2D:
	return _fog_tex


func _make_fog_quad() -> void:
	if not fx.enabled:
		return
	_fog.fill(18)
	_fog_tex = ImageTexture.create_from_image(_fog_image())
	var q := MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(2, 2)
	q.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fog.gdshader")
	mat.set_shader_parameter("fog_tex", _fog_tex)
	mat.set_shader_parameter("map_size", float(SIZE))
	for l in find_children("*", "LandLook", false, false):
		l.dress_fog(mat)
	mat.render_priority = 100
	q.material_override = mat
	q.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)


func _update_creep() -> void:
	if ground_mat == null:
		return
	var list := PackedVector4Array()
	for e in ents:
		if e.team == DB.ENEMY and e.type in ["great_hall", "war_tent"] and list.size() < 14:
			list.append(Vector4(e.pos.x, e.pos.y, 15.0 if e.type == "great_hall" else 9.0, 0))
	var n := list.size()
	list.resize(14)
	ground_mat.set_shader_parameter("creep", list)
	ground_mat.set_shader_parameter("creep_count", n)
