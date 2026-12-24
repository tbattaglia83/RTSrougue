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
const START := Vector2(28.5, 99.5)   # centre of the first Core on every map
const FOG := 64
const LEAVE_TIME := 90.0

const GLOW := [Color("3d9bff"), Color("ff4fb0")]   # item effects, per side
const MAX_EXTRA := 260       # bombs, daggers, missiles and blasts in the air at once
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
var nodes: Array = []
var chests: Array = []
var map_seed := -1                     # stage + this number give the same map in every copy; -1 = pick one
var stage_no := 1
var by_id := {}                        # number -> entity, resource node or chest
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
var grid := AStarGrid2D.new()
var blocked_build := {}                # cells too close to resources
var projectiles: Array = []
var under_attack_t := -99.0
var under_attack_pos := Vector2.ZERO
var enemy_seen := {}                   # enemy buildings scouted so far

var _cells := [[], []]                 # per team: 32 x 32 lists of entities, 4 units a side
var _used := [[], []]
var _bursts: Array = []
var _chained := false                  # a Volatile Ichor burst is landing: its victims don't burst
var _path_budget := 0
var _strike_t := [0.0, 0.0]             # Orbital Contract, per side
var _scale_t := 10.0
var _stats_dirty := false
var _kill_times := [[], []]            # Blood Rush, per side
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
	stage = Run.stage_data()
	Run.uplinks = 0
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
		for i in 1024:
			_cells[team].append([])
	recalc_stats()
	Run.items_changed.connect(recalc_stats)
	_vision.resize(FOG * FOG)
	_fog.resize(FOG * FOG)
	_explored.resize(FOG * FOG)
	grid.region = Rect2i(0, 0, SIZE, SIZE)
	grid.offset = Vector2(0.5, 0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	ai = EnemyAI.new()
	ai.w = self
	if map_seed < 0:
		map_seed = randi()
	MapGen.new().build(self)
	_make_fog_quad()
	if puppet:
		Snapshot.finish(self, _full)
		_full.clear()
		if phase == Phase.LANDING:
			Sfx.play("engines")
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
		return "Not enough %s" % ("ore" if Run.ore < b.ore else "flux")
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
	s.crit = 0.08 * Run.count(team, "scope")
	s.leech = 0.06 * Run.count(team, "leech")
	s.regen = 1.0 * Run.count(team, "dressing")     # flat, so it means nothing to the boss
	if not u.has("ability"):
		s.rate /= 1.0 + 0.05 * Run.count(team, "capacitor")
	if not u.get("air", false):
		s.speed *= 1.0 + 0.08 * Run.count(team, "servo_boots")
	match DB.role(t):
		"light":
			s.dmg *= 1.0 + 0.15 * Run.count(team, "hollow_rounds")
		"heavy":
			s.hp *= 1.0 + 0.18 * Run.count(team, "plating")
			s.armor += Run.count(team, "plating")
			s.speed *= 1.0 + 0.2 * Run.count(team, "gyro_treads")
		"support":
			if Run.count(team, "glands") > 0:
				s.splash = 1.0 + 0.4 * Run.count(team, "glands")
	if team == DB.PLAYER:
		if t in ["trooper", "crawler", "gunship"]:
			s.dmg *= 1.0 + 0.15 * Run.level(t + "_arms")
		var shell := 0
		if t in ["trooper", "mender"]:
			shell = Run.level("infantry_armour")
		elif t in ["crawler", "gunship"]:
			shell = Run.level("vehicle_armour")
		s.armor += shell
		s.hp *= 1.0 + 0.08 * shell
	s.hp *= 1.0 + 0.01 * mini(int(Run.veterans[team].get(t, 0) / 10.0), 30 * Run.count(team, "veteran"))
	if t != "boss":
		s.shield = s.hp * 0.08 * Run.count(team, "ablative")
	return s


func _building_mods(team: int, t: String, s: Dictionary) -> Dictionary:
	if DB.role(t) == "defence":
		s.rate /= 1.0 + 0.2 * Run.count(team, "gyro_mount")
		s.hp *= 1.0 + 0.1 * Run.count(team, "gyro_mount")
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


## Two for One: does this new unit come out as a pair?
func comes_as_pair(team: int, type: String) -> bool:
	return DB.role(type) == "light" and chance(team, 0.08 * Run.count(team, "two_for_one"))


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
	enlist(b)
	ents.append(b)
	if team == DB.ENEMY:
		b.seen = false
		_update_creep()
	_count_uplinks()
	return b


func _count_uplinks() -> void:
	Run.uplinks = ents.filter(func(e): return e.team == DB.PLAYER and e.type == "uplink" and e.progress >= 1.0).size()


func set_cells(c: Vector2i, size: int, on: bool) -> void:
	for x in size:
		for y in size:
			grid.set_point_solid(c + Vector2i(x, y), on)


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


## The lowest level of a research line that is neither done nor in any queue, or "".
func next_research(line: String) -> String:
	for i in 3:
		var id := "%s_%d" % [line, i + 1]
		if not Run.research.has(id) and not ents.any(func(e): return e.is_building and e.team == DB.PLAYER and id in e.queue):
			return id
	return ""


func research_done(id: String, b: Building) -> void:
	Run.research[id] = true
	recalc_stats()
	message.emit("%s ready" % DB.info(id).name, Color("7dffa0"))
	Sfx.at("ready", b.pos)
	fx.ring_burst(b.pos, b.size, Color("6ff2ff"))


func building_finished(b: Building) -> void:
	if Run.count(b.team, "rally_flag") > 0:
		_plant_flag(b.team, b.pos)
	_count_uplinks()
	message.emit("%s ready" % b.d.name, Color("7dffa0"))
	Sfx.at("ready", b.pos)
	fx.ring_burst(b.pos, b.size, Color("7dffa0"))


func cancel_building(b: Building) -> void:
	if b.dead or b.progress >= 1.0:
		return
	Run.pay(b.d, -0.75)
	kill(b, null)


# -------------------------------------------------------------------- queries
func mine(type := "") -> Array:
	return ents.filter(func(e): return e.team == DB.PLAYER and not e.dead and (type == "" or e.type == type))


func has_ready(type: String) -> bool:
	for e in ents:
		if e.team == DB.PLAYER and e.type == type and e.ready_to_use():
			return true
	return false


## The oldest finished Core. A foundation doesn't count, except before the base has landed.
func main_core() -> Building:
	var half_built: Building = null
	for e in ents:
		if e.team == DB.PLAYER and e.type == "core" and not e.dead:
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
	var o := {heart = 0, spawner = 0}
	for e in ents:
		if e.team == DB.ENEMY and not e.dead and o.has(e.type):
			o[e.type] += 1
	return o


func _index_entities() -> void:
	for team in 2:
		for k in _used[team]:
			_cells[team][k].clear()
		_used[team].clear()
	for e in ents:
		var k := clampi(int(e.pos.x * 0.25), 0, 31) * 32 + clampi(int(e.pos.y * 0.25), 0, 31)
		e.hkey = k
		var cell: Array = _cells[e.team][k]
		if cell.is_empty():
			_used[e.team].append(k)
		cell.append(e)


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
	var y0 := maxi(0, int((p.y - reach) * 0.25))
	var y1 := mini(31, int((p.y + reach) * 0.25)) + 1
	for cx in range(maxi(0, int((p.x - reach) * 0.25)), mini(31, int((p.x + reach) * 0.25)) + 1):
		for k in range(cx * 32 + y0, cx * 32 + y1):
			for e in cells[k]:
				if p.distance_to(e.pos) <= r + e.radius:
					out.append(e)


## How far u should move to stop overlapping other units.
func crowd_push(u: Unit) -> Vector2:
	var push := Vector2.ZERO
	var p := u.pos
	var rad := u.radius
	var reach := rad + 1.1
	var x0 := maxi(0, int((p.x - reach) * 0.25))
	var x1 := mini(31, int((p.x + reach) * 0.25)) + 1
	var y0 := maxi(0, int((p.y - reach) * 0.25))
	var y1 := mini(31, int((p.y + reach) * 0.25)) + 1
	for team in 2:
		var cells: Array = _cells[team]
		var give_way := 0.5 if team == u.team else 0.3
		for cx in range(x0, x1):
			for k in range(cx * 32 + y0, cx * 32 + y1):
				for e in cells[k]:
					var v: Vector2 = p - e.pos
					var gap: float = rad + e.radius
					if v.length_squared() >= gap * gap or e == u or e.is_building or e.air != u.air or e.order_kind() == "gather":
						continue
					var l := v.length()
					if l < 0.01:
						v = Vector2.from_angle(randf() * TAU)
						l = 1.0
					push += v / l * (gap - l) * give_way
	return push


func foes_in(p: Vector2, r: float, team: int) -> Array:
	var out := near(p, r, 1 - team)
	return out if team == DB.ENEMY else out.filter(func(e): return e.seen)


func find_target(u: Entity, reach: float) -> Variant:
	var best: Variant = null
	var best_s := INF
	if u.st.dmg <= 0:
		return null
	var too_close: float = u.d.get("min_range", 0.0)
	for e in near(u.pos, reach + u.radius, 1 - u.team):
		if not u.can_hit(e):
			continue
		if u.team == DB.PLAYER and not e.seen:
			continue
		if too_close > 0 and u.dist_to(e) < too_close:
			continue
		var s: float = u.pos.distance_to(e.pos) - e.radius
		if e.st.dmg <= 0:
			s += 4.0 if not e.is_building else 7.0
		if s < best_s:
			best_s = s
			best = e
	return best


func find_hurt(u: Entity, reach: float) -> Variant:
	var best: Variant = null
	var worst := 0.99
	for e in near(u.pos, reach, u.team):
		if e != u and not e.is_building and e.hp / e.max_hp < worst:
			worst = e.hp / e.max_hp
			best = e
	return best


func nearest_node(p: Vector2, kind: String, max_d: float) -> ResourceNode:
	var best: ResourceNode = null
	var bd := max_d
	for n in nodes:
		if n.kind == kind and n.amount > 0:
			# spread workers out a little
			var dd: float = n.pos.distance_to(p) + randf() * 3.0
			if dd < bd:
				bd = dd
				best = n
	return best


func nearest_dropoff(u: Unit) -> Building:
	var best: Building = null
	var bd := INF
	for e in ents:
		if e.team == u.team and e.is_building and e.progress >= 1.0 and not e.dead and e.type in ["core", "heart"]:
			var dd: float = e.pos.distance_to(u.pos)
			if dd < bd:
				bd = dd
				best = e
	return best


func deposit(u: Unit) -> void:
	if u.team == DB.PLAYER:
		Run.set(u.cargo_kind, Run.get(u.cargo_kind) + u.cargo)
	else:
		ai.deposit(u.cargo)
	u.cargo = 0


func remove_node3(n: ResourceNode) -> void:
	nodes.erase(n)
	by_id.erase(n.id)
	for c in _disc(n.pos, 0.95):
		grid.set_point_solid(c, false)
	blocked_build.clear()
	for other in nodes:
		block_building_near(other)
	n.queue_free()


func block_building_near(n: ResourceNode) -> void:
	for c in _disc(n.pos, 3.0):
		blocked_build[c] = true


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
		grid.set_point_solid(c, true)


func solid(p: Vector2) -> bool:
	var c := Vector2i(floori(p.x), floori(p.y))
	return not grid.is_in_boundsv(c) or grid.is_point_solid(c)


func nearest_free(p: Vector2) -> Vector2:
	if not solid(p):
		return p
	for r in range(1, 14):
		var best := Vector2.INF
		for i in r * 8:
			var q := p + Vector2.from_angle(TAU * i / (r * 8.0)) * r * 0.7
			if not solid(q) and (best == Vector2.INF or q.distance_squared_to(p) < best.distance_squared_to(p)):
				best = q
		if best != Vector2.INF:
			return best
	return p


func take_path_budget() -> bool:
	_path_budget -= 1
	return _path_budget >= 0


func clear_line(a: Vector2, b: Vector2) -> bool:
	var v := b - a
	var l := v.length()
	if l < 0.01:
		return true
	var side := v.orthogonal() / l * 0.38
	var n := int(l / 0.5) + 1
	for i in n + 1:
		var p := a + v * (float(i) / n)
		if solid(p + side) or solid(p - side):
			return false
	return true


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var goal := to
	if solid(goal):
		# walk back from the target towards us until there is open ground
		var dir := (from - to).normalized()
		var l := from.distance_to(to)
		var k := 0.0
		while k < l and solid(goal):
			k += 0.4
			goal = to + dir * k
		if solid(goal):
			goal = nearest_free(to)
	var start := nearest_free(from)
	if clear_line(start, goal):
		return PackedVector2Array([goal])
	var raw := grid.get_point_path(Vector2i(start), Vector2i(goal), true)
	if raw.size() < 2:
		return PackedVector2Array([goal]) if raw.size() == 1 else PackedVector2Array()
	# pull the string tight: keep only the corners we need
	var out := PackedVector2Array()
	var at := start
	var i := 0
	while i < raw.size() - 1:
		var j := mini(i + 1, raw.size() - 1)
		var hop := 2
		while i + hop < raw.size() and hop <= 32 and clear_line(at, raw[i + hop]):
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
			if chance(a.team, 0.15 * Run.count(a.team, "arc_coil")):
				_lightning(a, t)
			if chance(a.team, 0.05 * Run.count(a.team, "sticky")) and _bursts.size() < MAX_EXTRA:
				_bursts.append({t = 1.0, p = t.pos, r = 1.4, dmg = 2.4 * a.st.dmg, team = a.team, on = t, src = a})
				fx.burst(t.center(), GLOW[a.team], 0.5, 2)
		"defence":
			_second_target(a, t)
		"heavy":
			if a.d.proj == "melee":
				_bomblets(t.pos, a.st.dmg, a, a.team)
		"flyer":
			if chance(a.team, 0.1 * Run.count(a.team, "rocket_pods")) and projectiles.size() < MAX_EXTRA:
				homing("missile", a.center(), a.team, t, 3.0 * a.st.dmg, a)


## Twin Barrels.
func _second_target(a: Entity, t: Entity) -> void:
	for i in Run.count(a.team, "twin_barrels"):
		var others := foes_in(a.pos, a.st.range + a.radius, a.team).filter(func(e): return e != t and not e.dead and a.can_hit(e) and a.dist_to(e) >= a.d.get("min_range", 0.0))
		if not others.is_empty():
			_fire(a, others.pick_random())


func _fire(a: Entity, t: Entity) -> void:
	if events:
		events.pair(Events.SHOT, a.id, t.id)
	var dmg: float = a.st.dmg
	var splash: float = a.st.splash
	match a.d.proj:
		"hit":
			_hush(1)
			_tracer(a, t)
			_hush(-1)
			hit(t, dmg, a)
			_explode(t.pos, dmg, a, a.team)
			_hush(1)
			Sfx.at("shot" if a.type != "turret" else "turret", a.pos)
			_hush(-1)
		"melee":
			if splash > 0:
				splash_hit(t.pos, splash, dmg, a, false)
			else:
				hit(t, dmg, a)
			_explode(t.pos, dmg, a, a.team)
			_hush(1)
			_bite(a, t)
			_hush(-1)
		"shell":
			var sieged: bool = a.sieged
			var r := splash
			if sieged:
				dmg *= 2.3
				r = 2.4
			_launch(a, t, dmg, r, 24.0, 0.25 if sieged else 0.08, Color("ffd27a"), 0.32, "cluster")
			_hush(1)
			_muzzle(a)
			_hush(-1)
		"acid":
			_launch(a, t, dmg, splash, 15.0, 0.22, Color("b6ff3c"), 0.26)
			_hush(1)
			Sfx.at("spit", a.pos)
			_hush(-1)
		"mortar":
			_launch(a, t, dmg, splash, 12.0, 0.4, Color("ffb05a"), 0.42, "mortar")
			_hush(1)
			fx.burst(a.center() + Vector3(0, 1.0, 0), Color("ffb347"), 1.1, 3)
			Sfx.at("cannon", a.pos)
			_hush(-1)


func _lightning(a: Entity, t: Entity) -> void:
	var last := t
	for e in foes_in(t.pos, 5.0, a.team).filter(func(x): return x != t and not x.dead).slice(0, 3):
		fx.tracer(last.center(), e.center(), GLOW[a.team], 0.14)
		last = e
		hit(e, a.st.dmg * 0.8, a, true)


## Cluster Shells: small blasts around the place an attack landed.
func _bomblets(at: Vector2, dmg: float, src: Variant, team: int) -> void:
	for i in 2 * Run.count(team, "cluster"):
		var q := at + Vector2.from_angle(randf() * TAU) * randf_range(1.0, 2.6)
		fx.burst(Vector3(q.x, 0.3, q.y), Color("ffb347") if team == DB.PLAYER else GLOW[team], 1.1, 3)
		splash_hit(q, 1.4, dmg * 0.35, src, true, team, true)


## Everything Explodes.
func _explode(at: Vector2, dmg: float, src: Variant, team: int) -> void:
	var n := Run.count(team, "explodes")
	if n > 0:
		fx.burst(Vector3(at.x, 0.6, at.y), GLOW[team], 1.0, 2)
		splash_hit(at, 1.5, dmg * 0.4 * n, src, true, team, true)


## A guest's side of attack(): what it looks and sounds like, without the damage.
func show_attack(a: Entity, t: Entity) -> void:
	match a.d.proj:
		"hit":
			_tracer(a, t)
			Sfx.at("shot" if a.type != "turret" else "turret", a.pos)
		"melee":
			_bite(a, t)
		"shell":
			_launch(a, t, 0.0, 2.4 if a.sieged else a.st.splash, 24.0, 0.25 if a.sieged else 0.08, Color("ffd27a"), 0.32, "cluster")
			_muzzle(a)
		"acid":
			_launch(a, t, 0.0, a.st.splash, 15.0, 0.22, Color("b6ff3c"), 0.26)
			Sfx.at("spit", a.pos)
		"mortar":
			_launch(a, t, 0.0, a.st.splash, 12.0, 0.4, Color("ffb05a"), 0.42, "mortar")
			fx.burst(a.center() + Vector3(0, 1.0, 0), Color("ffb347"), 1.1, 3)
			Sfx.at("cannon", a.pos)
	if a is Unit:
		a.recoil = 1.0


func _bite(a: Entity, t: Entity) -> void:
	Sfx.at("bite", a.pos)
	if t.seen:
		var v := (a.pos - t.pos).normalized() * t.radius
		fx.slash(t.center() + Vector3(v.x, 0.2, v.y), Color("ff9ad0") if a.team == DB.ENEMY else Color("ffd9a0"), a.radius)


func _muzzle(a: Entity) -> void:
	fx.burst(a.center() + Vector3(-sin(a.aim), 0.3, -cos(a.aim)) * 2.0, Color("ffb347"), 0.9, 0)
	Sfx.at("cannon", a.pos)


func _tracer(a: Entity, t: Entity) -> void:
	var from := a.center()
	var fwd := Vector3(t.pos.x - a.pos.x, 0, t.pos.y - a.pos.y).normalized()
	fx.tracer(from + fwd * (a.radius + 0.4), t.center(), Color("ffd08a"), 0.07 if a.type == "trooper" else 0.12)


func _launch(a: Entity, t: Entity, dmg: float, splash: float, spd: float, arc: float, col: Color, size: float, tag := "", delay := 0.0) -> void:
	var from := a.center()
	var to := t.center()
	projectiles.append({from = from, to = to, t = -delay, dur = maxf(0.12, from.distance_to(to) / spd), arc = arc * from.distance_to(to),
		target = t, src = a, team = a.team, dmg = dmg, splash = splash, col = col, size = size, tag = tag, node = null})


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


func _tick_projectiles(dt: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		p.t += dt
		if p.t < 0:
			continue
		if fx.enabled and (step + i) % (1 + projectiles.size() / 40) == 0:     # many at once: fewer trails
			fx.trail(_look_of(p), _flight(p, p.t / p.dur), p.col, p.size)
		if Entity.ok(p.target):
			p.to = p.target.center()
		if p.t >= p.dur:
			projectiles.remove_at(i)
			fx.drop_shot(p.node)
			_land_projectile(p)


func _look_of(p: Dictionary) -> String:
	return p.tag if p.tag != "" else "acid"


func _flight(p: Dictionary, k: float) -> Vector3:
	return p.from.lerp(p.to, k) + Vector3.UP * p.arc * 4.0 * k * (1.0 - k)


## The rules move 30 times a second; what flies is drawn in between as well, nose first.
func _draw_projectiles() -> void:
	var ahead := Engine.get_physics_interpolation_fraction() / 30.0
	for p in projectiles:
		if p.t < 0:
			continue
		if p.node == null:
			p.node = fx.shot(_look_of(p))
		var k := minf(1.0, (p.t + ahead) / p.dur)
		var way: Vector3 = p.to - p.from + Vector3.UP * p.arc * 4.0 * (1.0 - 2.0 * k)
		fx.aim_shot(p.node, _look_of(p), _flight(p, k), way, p.col, p.size)


func _land_projectile(p: Dictionary) -> void:
	var at := Vector2(p.to.x, p.to.z)
	var src: Variant = p.src if is_instance_valid(p.src) else null
	_hush(1)
	if p.splash > 0 or Entity.ok(p.target):
		fx.impact(_look_of(p), p.to, p.splash, p.col)
	if p.splash > 0 and p.tag != "":
		Sfx.at("boom", at)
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
		if p.tag == "":
			_explode(at, p.dmg, src, p.team)


func splash_hit(at: Vector2, r: float, dmg: float, src: Variant, air := true, team := -1, extra := false) -> void:
	var tm: int = team if team >= 0 else src.team
	for e in near(at, r, 1 - tm):
		if (air or not e.air):
			hit(e, dmg * (1.0 if e.pos.distance_to(at) - e.radius < r * 0.5 else 0.6), src, extra)


## extra: bombs, daggers, lightning, fire and other damage made by items. It doesn't set off
## items itself, so nothing can feed on its own effects.
func hit(t: Entity, dmg: float, src: Variant, extra := false) -> void:
	if t.dead or phase == Phase.LIFTOFF or phase == Phase.LANDING or time < t.shut_until:
		return
	var crit := false
	if src != null and not extra:
		dmg = _hit_items(t, dmg, src)
	if src != null and time < t.marked_until and Run.count(src.team, "marked") > 0:
		dmg *= 1.0 + 0.4 * Run.count(src.team, "marked")
	if src != null and not extra and src.st.crit > 0 and chance(src.team, src.st.crit):
		dmg *= 2.0
		crit = true
	if time < t.veil_until:
		dmg *= 0.65
		if t.seen:
			fx.puff(false, t.center(), Vector3(0, 3, 0), 0.9, 0.3, 0.35, Color("c07aff"))
	dmg = maxf(dmg * 0.2, dmg - t.st.armor)   # armour never stops everything
	if t.shield > 0:
		var s := minf(t.shield, dmg)
		t.shield -= s
		dmg -= s
	var dealt := minf(dmg, t.hp)
	t.hp -= dmg
	if t.is_building and t.hp < t.max_hp * 0.25 and Run.count(t.team, "shutters") > 0 and time >= t.shut_ready and t.progress >= 1.0:
		t.hp = maxf(1.0, t.hp)
		t.shut_until = time + 5.0 * Run.count(t.team, "shutters")
		t.shut_ready = time + 60.0
		_bubble(t, t.shut_until - time)
	t.last_hit = time
	t.hit_flash()
	if crit and t.seen:
		fx.text(t.center(), str(roundi(dmg)), Color("ffd23c"))
	if src != null and not src.dead:
		if src.st.leech > 0 and not extra and not src.is_building:
			src.hp = minf(src.max_hp, src.hp + dealt * src.st.leech)
		if not t.is_building:
			t.alert(src)
		if t.team == DB.ENEMY and time - t.help_t > 0.5:
			t.help_t = time
			ai.on_hit(t, src)
	if t.team == DB.PLAYER and time - under_attack_t > 12.0 and (t.is_building or t.is_worker()):
		under_attack_t = time
		under_attack_pos = t.pos
		message.emit("Your base is under attack", Color("ff6a5a"))
		Sfx.play("alert")
	if t.hp <= 0:
		kill(t, src)


func show_burn(e: Entity) -> void:
	if e.seen:
		fx.puff(false, e.center(), Vector3(0, 3, 0), 0.8 * e.radius + 0.3, 0.2, 0.5, Color("ff8a3c"))


## Items that act on a normal hit. Returns the new damage.
func _hit_items(t: Entity, dmg: float, src: Entity) -> float:
	if t.hp > t.max_hp * 0.9:
		dmg *= 1.0 + 0.4 * Run.count(src.team, "salvo")
	if src.is_building and t is Unit and t.type != "boss" and Run.count(src.team, "stasis") > 0:
		t.slow_t = maxf(t.slow_t, 2.0 * Run.count(src.team, "stasis"))
	if Run.count(src.team, "marked") > 0:
		t.marks[src.type] = time
		if t.marks.size() >= 3 and t.marks.values().filter(func(x): return time - x <= 5.0).size() >= 3:
			if time >= t.marked_until and t.seen:
				fx.ring_burst(t.pos, t.radius + 1.2, GLOW[src.team], 0.7)
				fx.text(t.center(), "Marked", GLOW[src.team])
			t.marked_until = time + 5.0
	if (t.is_building or t.d.get("role", "") == "heavy") and time >= t.barb_ready and Run.count(t.team, "barbed") > 0:
		t.barb_ready = time + 2.0
		for e in foes_in(t.pos, t.radius + 6.0, t.team).slice(0, 5):
			fx.tracer(t.center(), e.center(), GLOW[t.team], 0.12)
			hit(e, grown(8.0 * Run.count(t.team, "barbed")), t, true)
	return dmg


## Panic Shutters: a bright ring for as long as they are closed.
func _bubble(t: Entity, sec: float) -> void:
	message.emit("Panic Shutters: %s is closed for %d s" % [t.d.name, sec], Color("7dffa0") if t.team == DB.PLAYER else GLOW[t.team])
	if events:
		events.bubble(t.id, sec)
	show_bubble(t, sec)


func show_bubble(t: Entity, sec: float) -> void:
	if fx.enabled:
		var m := fx.make_ring(t.radius * 3.4, GLOW[t.team], 0.2, 0.35)
		m.position = Vector3(t.pos.x, 0.14, t.pos.y)
		add_child(m)
		get_tree().create_timer(sec, false, true).timeout.connect(m.queue_free)


## Flash Fuel. Called every step while something burns; the damage comes in half-second bites.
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
	fx.tracer(src.center(), t.center(), Color("7dffa0"), 0.1)


func kill(e: Entity, src: Variant) -> void:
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
		_count_uplinks()
	if phase == Phase.PLAY and not e.summon:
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
			fx.ring_burst(e.pos, 1.8, GLOW[e.team])
			for i in 3 * n:
				homing("dagger", e.center(), e.team, goals[i % mini(3, goals.size())], grown(8.0), e, 0.07 * i)
	if e.d.get("role", "") == "heavy" and Run.count(e.team, "broodcore") > 0:
		fx.burst(e.center(), GLOW[e.team], 1.35, 12)     # from 1.4 on a burst smokes, and many would hide the fight
		for i in 2 * Run.count(e.team, "broodcore"):
			spawn_light(e.team, e.pos, 1.0).give({k = "amove", p = e.pos + Vector2(0, 1)})
	if e.type not in ["boss", "pod", "courier"] and chance(e.team, 1.0 - pow(0.8, Run.count(e.team, "second_wind"))):
		var at := home_of(e.team, e.pos)
		if at != Vector2.INF:
			var u := spawn_unit(e.team, e.type, nearest_free(at + Vector2(4, 4)))
			u.hp = u.max_hp * 0.5
			if u.is_worker():
				_send_mining(u)
			_glint(e.pos, e.team)
			_glint(u.pos, e.team)
			if e.team == DB.PLAYER:
				message.emit("Second Wind: %s is back" % u.d.name, Color("7dffa0"))


func _kill_items(e: Entity, killer: Variant, foe: int) -> void:
	if foe == DB.PLAYER:
		Run.credits += Run.count(foe, "lucky_coin")
	else:
		ai.money += Run.count(foe, "lucky_coin")
	if Run.count(foe, "volatile") > 0 and not _chained and _bursts.size() < MAX_EXTRA:
		fx.burst(e.center(), Color("ff7a3c") if foe == DB.PLAYER else GLOW[foe], 1.35, 6)
		_bursts.append({t = 0.12, p = e.pos, r = 2.6, dmg = grown(12.0 * Run.count(foe, "volatile")), team = foe, ichor = true})
	if Run.count(foe, "flash_fuel") > 0:
		fx.burst(e.center(), Color("ff8a3c"), 1.2, 5)
		for x in near(e.pos, e.radius + 2.5, e.team):
			x.burn_t = 3.0
			x.burn = grown(5.0 * Run.count(foe, "flash_fuel"))
	if e.is_building and Run.count(foe, "rally_flag") > 0:
		_plant_flag(foe, e.pos)
	if Run.count(foe, "blood_rush") > 0:
		_kill_times[foe].append(time)
		_kill_times[foe] = _kill_times[foe].filter(func(x): return time - x <= 2.0)
		if _kill_times[foe].size() >= 4:
			_kill_times[foe] = []
			fx.ring_burst(e.pos, 8.0, GLOW[foe], 0.7)
			for f in near(e.pos, 8.0, foe):
				f.rush_until = time + 5.0 * Run.count(foe, "blood_rush")
	if killer != null and killer is Unit:
		var ranks: Dictionary = Run.veterans[foe]
		ranks[killer.type] = ranks.get(killer.type, 0) + 1
		if ranks[killer.type] % 10 == 0 and Run.count(foe, "veteran") > 0:
			_stats_dirty = true
		if killer.d.get("role", "") == "light" and Run.count(foe, "contagion") > 0:
			fx.ring_burst(killer.pos, 5.0, GLOW[foe])
			for f in near(killer.pos, 5.0, foe):
				if not f.is_building:
					f.drive_t = maxf(f.drive_t, 3.0 * Run.count(foe, "contagion"))
	if e is Unit and not e.is_worker() and e.type not in ["boss", "pod", "courier"] and chance(foe, 0.07 * Run.count(foe, "ghosts")):
		if ents.filter(func(x): return x.team == foe and x.summon and not x.is_building).size() < MAX_GHOSTS:
			var g := spawn_unit(foe, e.type, e.pos)
			g.summon = true
			g.life = 30.0
			g.give({k = "amove", p = e.pos + Vector2(0, 0.5)})
			_glint(e.pos, foe)


## Rally Flag: 20 seconds of haste for friends around it.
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


## A thin column of light and a ring: something appears or leaves here because of an item.
func _glint(p: Vector2, team: int) -> void:
	fx.tracer(Vector3(p.x, 0, p.y), Vector3(p.x, 9, p.y), GLOW[team], 0.4)
	fx.ring_burst(p, 2.2, GLOW[team])


## A ghost or a Guard Dog whose time is up.
func fade(e: Entity) -> void:
	fx.ring_burst(e.pos, e.radius + 0.8, GLOW[e.team])
	_forget(e)
	if e.is_building:
		set_cells(e.cell, e.size, false)
	e.queue_free()


func spawn_light(team: int, around: Vector2, r: float) -> Unit:
	return spawn_unit(team, DB.LIGHT[team], nearest_free(around + Vector2.from_angle(randf() * TAU) * r))


## Where a side's units come back to: the Core, or the closest Heart or Pit.
func home_of(team: int, from: Vector2) -> Vector2:
	if team == DB.PLAYER:
		var c := main_core()
		return c.pos if c else Vector2.INF
	var best := Vector2.INF
	for e in ents:
		if e.team == team and e.type in ["heart", "spawner"] and (best == Vector2.INF or e.pos.distance_to(from) < best.distance_to(from)):
			best = e.pos
	return best


func _show_death(e: Entity) -> void:
	var big := 3.2 if e.is_building else e.radius * 2.0
	if e.seen:
		fx.burst(e.center(), Color("ff9a4a") if e.team == DB.PLAYER or e.is_building else Color("d64a9a"), big, 14 if big > 1.5 else 7)
		Sfx.at("boom" if e.is_building or e.radius > 0.8 else "die", e.pos)
	if e.is_building:
		fx.ring_burst(e.pos, e.size * 1.4, Color("ffb347"))
	if e.team == DB.ENEMY:
		fx.corpse(e)
	else:
		fx.wreck(e)


## Takes an entity out of the simulation. Nothing may find it once it is freed.
func _forget(e: Entity) -> void:
	e.dead = true
	ents.erase(e)
	by_id.erase(e.id)
	if e.hkey >= 0:
		_cells[e.team][e.hkey].erase(e)


## A Courier is back at the hive: it hands in what it didn't spend and leaves the map.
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
	if e is Unit and e.carried_credits > 0:
		Run.credits += e.carried_credits
		message.emit("Courier down: +$%d" % e.carried_credits, Color("ffc04d"))
		fx.text(e.center(), "+$%d" % e.carried_credits, Color("ffc04d"))
		Sfx.play("cash")
	if e is Unit and e.carried_item != "":
		message.emit("Courier down: it dropped its chest", Color("ffc04d"))
		_free_chest(e.carried_tier, nearest_free(e.pos)).known = true
	if e.type == "boss":
		_win_run()
		return
	if e.is_building:
		_update_creep()
		if e.type == "heart" and phase == Phase.PLAY:
			message.emit("Hive Heart destroyed! It left a free chest behind.", Color("7dffa0"))
			_free_chest("large", e.pos)
		if e.type == "hoard" and phase == Phase.PLAY:
			var lost := Run.take_enemy_item()
			if lost != "":
				message.emit("Hoard destroyed! The hive lost its %s." % DB.item(lost).name, Color("7dffa0"))
			else:
				message.emit("Hoard destroyed! There is a free chest in the ruins.", Color("7dffa0"))
				_free_chest("small", e.pos)
		var o := objectives_left()
		if phase == Phase.PLAY and not Run.is_boss_stage() and o.heart + o.spawner == 0:
			_clear_stage()


func _friend_died(e: Entity) -> void:
	if e.type == "core" and main_core() == null and phase != Phase.OVER:
		phase = Phase.OVER
		Sfx.play("lose")
		run_over.emit(false)


func _clear_stage() -> void:
	phase = Phase.CLEARED
	phase_t = LEAVE_TIME
	for e in ents.duplicate():
		if e.team == DB.ENEMY:
			kill(e, null)
	message.emit("Hive destroyed! Lift off before the planet breaks up.", Color("7dffa0"))
	Sfx.play("win")
	cleared.emit()


func _win_run() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	for e in ents.duplicate():
		if e.team == DB.ENEMY:
			kill(e, null)
	Sfx.play("win")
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
		if Run.credits < c.cost:
			message.emit("Need $%d for this chest. Sell ore or flux to get credits." % c.cost, Color("ff6a5a"))
			Sfx.play("deny")
			return false
		Run.credits -= c.cost
		Run.chests += 1
		var id := Run.roll_item(odds)
		Run.add_item(id)
		item_found.emit(id, false)
		Sfx.play("chest")
	else:
		buyer.carried_credits = 0
		Run.enemy_chests += 1
		var id := Run.roll_item(odds)
		if ai.hoard(c.pos) != null:
			buyer.carried_item = id       # the hive has it once the Courier is home
			buyer.carried_tier = c.tier
		else:
			Run.add_item(id, true)
			item_found.emit(id, true)
			Sfx.play("enemy_chest")
	fx.burst(Vector3(c.pos.x, 1.0, c.pos.y), DB.CHESTS[c.tier].color, 2.2, 18)
	c.open()
	chests.erase(c)
	by_id.erase(c.id)
	if Run.count(buyer.team, "guard_dog") > 0:
		_guard_dog(buyer.team, c.pos)
	return true


func _guard_dog(team: int, at: Vector2) -> void:
	var type := "turret" if team == DB.PLAYER else "spine"
	var spot := find_spot(type, at, 6.0, DB.ENEMY)
	if spot == Vector2.INF:
		return
	var b := place_building(team, type, spot)
	b.summon = true
	b.life = 30.0 * Run.count(team, "guard_dog")
	_glint(spot, team)
	Sfx.at("thud", spot)


# ----------------------------------------------------------- landing and lift-off
func _land() -> void:
	phase = Phase.LANDING
	phase_t = 3.2
	if Run.saved_buildings.is_empty():
		place_building(DB.PLAYER, "core", START)
		for i in 6:
			spawn_unit(DB.PLAYER, "worker", START + Vector2(-2.5 + i, 3.6))
	else:
		# The main Core first, then the biggest, so that anything that no longer fits is
		# small and easy to move
		var list := Run.saved_buildings.duplicate()
		var order := func(s): return 1000.0 if s.type == "core" and s.off == Vector2.ZERO else DB.BUILDINGS[s.type].size * 100.0 - minf(s.off.length(), 99.0)
		list.sort_custom(func(a, b): return order.call(a) > order.call(b))
		for s in list:
			var at := _landing_spot(s.type, START + s.off)
			if at == Vector2.INF:
				continue
			var b := place_building(DB.PLAYER, s.type, at, s.progress)
			b.hp = b.max_hp * minf(1.0, s.hp + 0.35)
		var i := 0
		var parked: Array = []
		# Rigs stay at the Core; the army stands in the open, just outside the base, on the side the hive comes from
		var ahead := (Vector2(SIZE, SIZE) / 2 - START).normalized()
		var edge := 8.0
		for b in ents:
			if b.team == DB.PLAYER and b.is_building:
				edge = maxf(edge, (b.pos - START).dot(ahead) + b.size * 0.7)
		var front := START + ahead * (minf(edge, 20.0) + 6.0)
		var foes := ents.filter(func(e): return e.team == DB.ENEMY)
		while front.distance_to(START) > 6.0 and foes.any(func(e): return e.pos.distance_to(front) < 18.0):
			front = front.move_toward(START, 1.0)
		# the Core always has a few spare Rigs, so a stage never starts without an economy
		var crew := Run.saved_units.duplicate()
		for n in 3 - crew.filter(func(s): return s.type == "worker").size():
			crew.append({type = "worker", hp = 1.0})
		for s in crew:
			var u := spawn_unit(DB.PLAYER, s.type, nearest_free(START + Vector2.from_angle(i * 2.4) * 4.5))
			u.pos = _parking(u, START if u.is_worker() else front, parked, foes)
			u.prev = u.pos
			u.home = u.pos          # idle units walk back to their home
			parked.append(u)
			u.hp = u.max_hp * minf(1.0, s.hp + 0.35)
			i += 1
	for e in ents:
		if e.team == DB.PLAYER:
			if e.is_building:
				e.lift = 45.0
			else:
				e.position_lift = 45.0
	Sfx.play("engines")


## A place for a unit to come down near `home`, clear of buildings, ore, the hive and those already there.
func _parking(u: Unit, home: Vector2, parked: Array, foes: Array) -> Vector2:
	for i in 900:
		var p := home + Vector2.from_angle(i * 2.4) * 0.45 * sqrt(i)
		if solid(p) or nodes.any(func(n): return n.pos.distance_to(p) < 2.2 + u.radius):
			continue
		if parked.any(func(o): return o.air == u.air and o.pos.distance_to(p) < o.radius + u.radius + 0.6):
			continue
		if foes.any(func(e): return e.pos.distance_to(p) < 12.0):
			continue
		var tight := false
		for k in 8:
			tight = tight or solid(p + Vector2.from_angle(TAU * k / 8) * (u.radius + 0.3))
		if not tight:
			return p
	return u.pos


## Where a carried building comes down: its old place if that is free, on the map and
## away from the hive, otherwise the nearest place towards home.
func _landing_spot(type: String, want: Vector2) -> Vector2:
	want = want.clamp(Vector2(8, 8), Vector2(SIZE - 8, SIZE - 8))
	var hive := ents.filter(func(e): return e.team == DB.ENEMY)
	while want.distance_to(START) > 2.0 and hive.any(func(e): return e.pos.distance_to(want) < 17.0):
		want = want.move_toward(START, 2.0)
	var at := snap(type, want)
	if not can_place(type, at):
		at = find_spot(type, at, 30.0)
	return at if at != Vector2.INF else find_spot(type, START, 60.0)


func _send_mining(u: Unit) -> void:
	var nn := nearest_node(u.pos, "ore", 22.0)
	if nn:
		u.give({k = "gather", n = nn, kind = "ore", at = nn.pos})


func _landed() -> void:
	phase = Phase.PLAY
	for e in ents:
		if e.team == DB.PLAYER:
			if e.is_building:
				fx.ring_burst(e.pos, e.size * 1.5, Color("ffd9b0"), 0.7)
				fx.burst(Vector3(e.pos.x, 0.3, e.pos.y), Color("c9a888"), 2.0, 14)
			elif e.is_worker():
				_send_mining(e)
	Sfx.play("thud")
	message.emit("Stage %d: %s" % [Run.stage, stage.name], Color("ffc04d"))
	if Run.is_boss_stage():
		message.emit("Something huge is waking up. Get ready.", Color("ff6a5a"))


func can_lift_off() -> bool:
	return phase == Phase.CLEARED


func lift_off() -> void:
	if not can_lift_off():
		return
	phase = Phase.LIFTOFF
	phase_t = 5.0
	var c := main_core()
	Run.saved_buildings = []
	Run.saved_units = []
	for e in ents:
		if e.team != DB.PLAYER or e.summon:
			continue
		if e.is_building:
			while not e.queue.is_empty():
				e.cancel_last()
			Run.saved_buildings.append({type = e.type, off = e.pos - c.pos, hp = e.hp / e.max_hp, progress = e.progress})
		else:
			if e.cargo > 0:
				deposit(e)
			Run.saved_units.append({type = e.type, hp = e.hp / e.max_hp})
	Sfx.play("engines")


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


func arrive_node(id: int, kind: String, at: Vector2, full: int) -> ResourceNode:
	var n: Variant = find(id)
	if n is ResourceNode:
		if n.kind == kind and n.pos.distance_to(at) < 0.1:
			n.full = full
			return n
		remove_node3(n)
	n = ResourceNode.new()
	add_child(n)
	n.setup(self, kind, at, full)
	_next_id = id
	enlist(n)
	nodes.append(n)
	block_disc(at, 0.95)
	block_building_near(n)
	return n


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
			if e.type == "pod" and Entity.ok(boss) and boss.shell_t > 0:
				e.model.scale = Vector3.ONE * e.d.scale * lerpf(1.7, 1.0, boss.shell_t / Boss.POD_TIME)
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
			if phase_t <= 0:
				lift_off()
				return
	_path_budget = 14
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
		if not e.dead:
			e.tick(dt)
			if phase == Phase.LIFTOFF:
				return
	_tick_projectiles(dt)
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
				fx.beam(b.p, Color("ff6a5a") if b.team == DB.PLAYER else GLOW[b.team])
				Sfx.at("boom", b.p)
			var from: Variant = b.get("src")
			_chained = b.has("ichor")
			splash_hit(b.p, b.r, b.dmg, from if is_instance_valid(from) else null, true, b.team, true)
			_chained = false
	_update_vision(dt)


## Orbital Contract: a marked circle, and a second later the strike.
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
	_bursts.append({t = 1.0, p = t.pos, r = 2.2, dmg = grown(55.0), team = team, beam = true})


func _process(delta: float) -> void:
	for e in ents:
		e.update_visual(delta)
	if fx.enabled:
		_draw_projectiles()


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
		var r := int(e.d.sight * 0.5 * (0.5 if e.is_building and e.progress < 1.0 else 1.0))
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
				e.seen = now or e.type in ["boss", "courier"]
	for c in chests:
		if not c.known and sees(c.pos):
			c.known = true
		c.visible = c.known
	_fade_fog()


func _fade_fog() -> void:
	if _fog_tex:
		for i in _fog.size():
			var want := 255 if _vision[i] == 1 else (115 if _explored[i] == 1 else 18)
			var have := _fog[i]
			if have != want:
				_fog[i] = mini(have + 60, want) if have < want else maxi(have - 24, want)
		_fog_tex.update(Image.create_from_data(FOG, FOG, false, Image.FORMAT_R8, _fog))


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
	_fog_tex = ImageTexture.create_from_image(Image.create_from_data(FOG, FOG, false, Image.FORMAT_R8, _fog))
	var q := MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(2, 2)
	q.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fog.gdshader")
	mat.set_shader_parameter("fog_tex", _fog_tex)
	mat.set_shader_parameter("map_size", float(SIZE))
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
		if e.team == DB.ENEMY and e.type in ["heart", "spawner"] and list.size() < 14:
			list.append(Vector4(e.pos.x, e.pos.y, 15.0 if e.type == "heart" else 9.0, 0))
	var n := list.size()
	list.resize(14)
	ground_mat.set_shader_parameter("creep", list)
	ground_mat.set_shader_parameter("creep_count", n)
