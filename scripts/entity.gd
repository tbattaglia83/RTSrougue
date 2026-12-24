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
var height := 1.5
var air := false
var is_building := false
var dead := false
var seen := true         # visible to the player right now
var selected := false
var last_hit := -99.0
var help_t := -99.0       # last time it called its neighbours
var hkey := -1            # cell in the world's position hash
var model: Node3D
var mesh_list: Array = []
var flash := 0.0
var ring: MeshInstance3D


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
	return st.dmg > 0 and (not e.air or d.get("hits_air", false))


func refresh_stats() -> void:
	st = w.stats[team][type]
	var frac := hp / max_hp
	max_hp = st.hp
	hp = max_hp * frac


func base_tick(dt: float) -> void:
	if shield_t > 0:
		shield_t -= dt
		if shield_t <= 0:
			shield = 0
	if st.regen > 0 and hp < max_hp:
		hp = minf(max_hp, hp + st.regen * dt)


func set_selected(on: bool) -> void:
	selected = on
	if on and ring == null:
		var col := Color("7dffa0") if team == DB.PLAYER else Color("ff5a5a")
		ring = w.fx.make_ring(radius * (2.5 if not is_building else 2.6), col, 0.1)
		add_child(ring)
		ring.position.y = 0.06
	if ring:
		ring.visible = on


func hit_flash() -> void:
	if flash <= 0:
		flash = 0.12
		Models.set_param(mesh_list, &"flash", 1.0)


func update_visual(delta: float) -> void:
	if flash > 0:
		flash -= delta
		if flash <= 0:
			Models.set_param(mesh_list, &"flash", 0.0)
