class_name Entity
extends Node3D
## Anything with health. `pos` is the simulated ground position (x, z); the node
## itself is moved smoothly between simulation steps in _process.

const AIR_HEIGHT := 3.4

var w: World
var id := 0               # the same number in every copy of the game, never reused within a stage
var team := 0
var type := ""
var d: Dictionary        # base data from DB
var st: Dictionary       # current stats, after items and scaling
var pos := Vector2.ZERO
var prev := Vector2.ZERO
var hp := 1.0
var max_hp := 1.0
var shield := 0.0
var shield_t := 0.0
var radius := 0.5
var room := 0.5          # the elbow room it wants among its own
var height := 1.5
var air := false
var is_building := false
var dead := false
var inside := false      # a worker down in a gold mine: out of sight and out of reach
var seen := true         # visible to the player right now
var selected := false
var last_hit := -99.0
# item effects; all times are world time
var burn_t := 0.0         # on fire for this long
var burn := 0.0           # damage a second
var flag_until := -99.0   # near a Victory Banner
var rush_until := -99.0   # Red Mist
var marks := {}           # kind of attacker -> time of its last hit
var marked_until := -99.0
var shut_until := -99.0   # Bolted Doors closed
var shut_ready := -99.0
var barb_ready := -99.0
var summon := false       # a ghost or a Flat-Packed Tower: fades away, never triggers effects on death
var life := 0.0           # seconds left for a summon
var veil_until := -99.0   # covered by a Hex totem until then
var help_t := -99.0       # last time it called its neighbours
var ring_of := {}         # fighters around it: their id -> [angle, until when]
var hkey := -1            # cell in the world's position hash
var crowd_cell: Array = []  # the list of its neighbours it is in, see World._index_entities
var nap := 0              # steps it sits out, because nothing can change for it until then
var owed := 0.0           # the time it slept through
var stride := Vector2.ZERO  # walks on by this much in each of those steps
var model: Node3D
var mesh_list: Array = []
var flash := 0.0
var ring: MeshInstance3D
var hurt := Vector3.ZERO  # where the last blow pushed it, for the eye only: see jolt()
var _jolt_t := 9.0
var shot_step := -1        # when it last loosed a bolt
var flash_in := 0.0       # the hit that is coming shows after this long: a bolt is still in the air


func setup(world: World, team_: int, type_: String, at: Vector2) -> void:
	w = world
	team = team_
	type = type_
	d = DB.info(type)
	st = w.stats[team][type]
	pos = at
	prev = at
	max_hp = st.hp
	hp = max_hp
	air = d.get("air", false)
	model = Models.make(type)
	add_child(model)
	mesh_list = Models.meshes(model)
	position = Vector3(at.x, 0, at.y)


static func ok(e: Variant) -> bool:
	return is_instance_valid(e) and not e.dead


func center() -> Vector3:
	return Vector3(pos.x, (AIR_HEIGHT if air else 0.0) + height * 0.55, pos.y)


## Distance between edges. Buildings are squares, so their corners count too.
func dist_to(e: Entity) -> float:
	var v := (pos - e.pos).abs()
	var r := 0.0
	if is_building:
		v -= Vector2(radius, radius)
	else:
		r += radius
	if e.is_building:
		v -= Vector2(e.radius, e.radius)
	else:
		r += e.radius
	return maxf(0.0, v.max(Vector2.ZERO).length() - r)


func can_hit(e: Entity) -> bool:
	return st.dmg > 0 and not e.inside and (not e.air or d.get("hits_air", false) or st.get("hits_air", false))


## Is this place in front of it, where a shield helps?
func faces(p: Vector2) -> bool:
	var a: float = get("facing") if not is_building else 0.0
	return Vector2(-sin(a), -cos(a)).dot((p - pos).normalized()) > 0.35      # 70 degrees to either side


## The numbers of its kind; a champion has better ones.
func own_stats() -> Dictionary:
	return w.stats[team][type]


func refresh_stats() -> void:
	st = own_stats()
	var frac := hp / max_hp
	max_hp = st.hp
	hp = max_hp * frac


func base_tick(dt: float) -> void:
	if shield_t > 0:
		shield_t -= dt
		if shield_t <= 0:
			shield = minf(shield, st.shield)
	elif shield < st.shield and w.time - last_hit > 6.0:
		shield = minf(st.shield, shield + st.shield * dt)
	if burn_t > 0:
		burn_t -= dt
		w.burn(self, dt)
	if st.regen > 0 and hp < max_hp:
		hp = minf(max_hp, hp + st.regen * dt)


## Attack speed from Victory Banners and Red Mist.
func haste() -> float:
	return (World.banner_k(team) if w.time < flag_until else 1.0) * (2.0 if w.time < rush_until else 1.0)


func set_selected(on: bool) -> void:
	selected = on
	if on and ring == null:
		var col := Color("7dffa0") if team == DB.PLAYER else Color("ff5a5a")
		ring = w.fx.make_ring(radius * (2.5 if not is_building else 2.6), col, 0.1)
		add_child(ring)
		ring.position.y = 0.06
	if ring:
		ring.visible = on


## Pushed or thrown up by a blow. The rules know nothing of it, and it is back in place at once.
func jolt(v: Vector3) -> void:
	if _jolt_t < 0.12 and v.length() < hurt.length():
		return
	hurt = v
	_jolt_t = 0.0


## How far from its place it is drawn now.
func jolted(delta: float) -> Vector3:
	if _jolt_t >= 1.0:
		return Vector3.ZERO
	_jolt_t += delta / (0.22 + 0.2 * hurt.length())
	var k := minf(1.0, _jolt_t)
	var out := sin(PI * sqrt(k))
	return Vector3(hurt.x * out * 0.6, hurt.y * 4.0 * k * (1.0 - k) * 0.6, hurt.z * out * 0.6)


func hit_flash() -> void:
	if flash_in > 0.0:
		return
	if flash <= 0:
		flash = 0.09
		Models.set_param(mesh_list, &"flash", 1.0)


func update_visual(delta: float) -> void:
	if flash_in > 0.0:
		flash_in -= delta
		if flash_in <= 0.0:
			hit_flash()
	if flash > 0:
		flash -= delta
		if flash <= 0:
			Models.set_param(mesh_list, &"flash", 0.0)
