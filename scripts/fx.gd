class_name Fx
extends Node3D
## Short-lived effects. All of them are pooled and capped, so big fights stay cheap.
## Glows, sparks, smoke and dust are two MultiMeshes whose particles move in the vertex
## shader: they cost something only at the moment they start.

const MAX_GLOW := 900
const MAX_SMOKE := 640
const MAX_MARKS := 220
const MAX_FLAMES := 320
const MAX_STREAKS := 160
const MAX_GLYPHS := 260
const STAYING := 200          # bubbles and rings that stay with units
const MAX_LIGHTS := 14
const MANY := 14             # remains lying around: from here on they go faster and don't smoke
const SIDE := [Color("a9d2ff"), Color("ff7a3a")]      # blades and hits, by whose they are
const BOLT_SPEED := 44.0      # metres a second; the rules use it too
const FIRE := Color("e8481a")
const PARTY := [Color("ff4a5e"), Color("ffd23c"), Color("5ad1ff"), Color("8cf05a"), Color("d98aff")]
enum { RAY, LIGHTNING, RIBBON, TAIL }                                  # streaks
enum { ARC, STAR, CLANG, BUBBLE, SPIRIT, PILLAR, TWINKLE }             # glyphs
enum { WAVE, STAIN, CRATER, AIM, OIL, CRACKS, SIGIL, AURA }            # marks

var enabled := DisplayServer.get_name() != "headless"
var live: Array = []          # {n, t, life, kind, ...}
var texts: Array = []         # floating text, drawn by the HUD overlay
var _pool := {}
var _ring_mat := ShaderMaterial.new()
var _box := BoxMesh.new()
var _ball := SphereMesh.new()
var _quad := QuadMesh.new()
var _now := 0.0
var _glow: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _next := [0, 0]
var _lit := 0                 # flashes of light burning now
var _glint_t := 0.0
var _beam_mat := ShaderMaterial.new()
var _quad_up := QuadMesh.new()
var bits: Bits        # solid things
var icons: Array = []         # pictures of legendary items that jump up, drawn by the HUD overlay
var shaking := 0.0            # taken by Controls
var _dice := RandomNumberGenerator.new()     # its own, so that looks never change what the game's dice do
var _marks: MultiMeshInstance3D
var _flames: MultiMeshInstance3D
var _streaks: MultiMeshInstance3D
var _glyphs: MultiMeshInstance3D
var _stay_glyphs: MultiMeshInstance3D
var _stay_marks: MultiMeshInstance3D
var _turn := {}               # which of them starts next
var _marks_n := 0
var _flights: Array = []      # bolts in the air
var _stuck: Array = []        # bolts that stick in someone who walks about
var _flying := 0
var _side := 1.0
var _cued := {}
var _met := {}                # orcs that have been in sight before
var _fresh: Array = []
var _came := -99.0
var _torn := {}               # building -> how many thirds of it still stand
var _beat := 0.0
var _burning := 0             # units on fire, counted this beat and the last
var _burnt := 0
var crowd := 0                # units in sight near the middle of the picture
var _purse := 0.0             # what small effects may still spend, see _room
var _iconed := -9.0
var _slow_until := 0
var _falls: Array = []        # halls that are coming down: [place, until]
var _corpses := 0


func _init() -> void:
	_ring_mat.shader = preload("res://shaders/ring.gdshader")
	_ball.radial_segments = 10
	_ball.rings = 5
	_quad.orientation = PlaneMesh.FACE_Y
	_beam_mat.shader = preload("res://shaders/beam.gdshader")
	if enabled:
		_glow = _swarm(MAX_GLOW, preload("res://shaders/puff.gdshader"))
		_smoke = _swarm(MAX_SMOKE, preload("res://shaders/puff_smoke.gdshader"))
		var strip := QuadMesh.new()
		strip.subdivide_width = 16
		_marks = _swarm(MAX_MARKS, preload("res://shaders/mark.gdshader"), _quad, 1)
		_stay_marks = _swarm(STAYING, preload("res://shaders/mark.gdshader"), _quad, 1)
		_streaks = _swarm(MAX_STREAKS, preload("res://shaders/streak.gdshader"), strip, 11)
		_flames = _swarm(MAX_FLAMES, preload("res://shaders/flame.gdshader"), QuadMesh.new(), 9)
		_glyphs = _swarm(MAX_GLYPHS, preload("res://shaders/glyph.gdshader"), QuadMesh.new(), 12)
		_stay_glyphs = _swarm(STAYING, preload("res://shaders/glyph.gdshader"), QuadMesh.new(), 8)
		bits = Bits.new()
		add_child(bits)


## Is there room for one more small effect? The soldiers are what one looks at, so there is a budget for a second
## that shrinks as more of them are in the picture. Big events always happen and use up what is left for small ones.
func _room(cost := 1.0, big := false) -> bool:
	if not big and _purse < cost:
		return false
	_purse = maxf(_purse - cost, -6.0)
	return true


## 1 with up to 30 units in the picture, 0.25 with 120 or more.
func calm() -> float:
	return clampf(30.0 / maxf(crowd, 1.0), 0.25, 1.0)


## A flash that lights up the ground and everyone around. Forward+ only.
func flash(at: Vector3, col: Color, reach: float, power: float, life: float) -> void:
	if not enabled or not Models.fancy() or _lit >= MAX_LIGHTS:
		return
	var pool: Array = _pool.get_or_add("light", [])
	var l: OmniLight3D
	if pool.is_empty():
		l = OmniLight3D.new()
		l.light_specular = 0.3
		add_child(l)
	else:
		l = pool.pop_back()
		l.visible = true
	l.position = at + Vector3(0, 0.8, 0)
	l.light_color = col
	l.omni_range = reach
	l.light_energy = power
	_lit += 1
	live.append({n = l, t = 0.0, life = life, kind = "light", power = power})


func _swarm(count: int, shader: Shader, mesh: Mesh = null, order := 10) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = mesh == _quad
	mm.mesh = mesh if mesh else QuadMesh.new()
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3(0.01, -9, 0)), Vector3.ZERO))
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = order
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))
	add_child(m)
	_turn[m] = 0
	return m


## Starts one particle. stretch > 0 makes a hard spark or chip, 0 a soft puff that slows down.
func puff(smoke: bool, at: Vector3, vel: Vector3, size0: float, size1: float, life: float, col: Color, gravity := 0.0, stretch := 0.0, delay := 0.0) -> void:
	if not enabled:
		return
	var mm := (_smoke if smoke else _glow).multimesh
	var i: int = _next[int(smoke)]
	_next[int(smoke)] = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(size0, size1, gravity), Vector3(life, _now + delay, stretch)), at))
	mm.set_instance_color(i, col)


func _around(spread: float, up: float) -> Vector3:
	var a := _dice.randf() * TAU
	return Vector3(cos(a) * spread, up, sin(a) * spread) * _dice.randf_range(0.4, 1.0)


## The colour of the ground in this land.
func _earth() -> Color:
	var w := get_parent() as World
	return Color("8a6a48").lerp(w.stage.ground[2], 0.35) if w else Color("8a6a48")


## Dust rolling outwards over the ground, mostly in the colour of this stage's ground.
func dust(p: Vector2, r: float, col := Color("c9ac90"), n := 8) -> void:
	var w := get_parent() as World
	if w:
		col = col.lerp(w.stage.ground[2].lightened(0.3), 0.75)
	for i in n:
		var a := TAU * i / n + _dice.randf() * 0.6
		var v := Vector3(cos(a), 0.12, sin(a))
		puff(true, Vector3(p.x, 0.25, p.y) + v * r * 0.6, v * r * _dice.randf_range(2.0, 4.0), r * 0.25, r * _dice.randf_range(0.5, 0.8),
			_dice.randf_range(0.8, 1.4), Color(col, 0.6))


## One moment of engine flame under something that flies, with dust when it is near the ground.
func thrust(at: Vector3, r: float) -> void:
	puff(false, at, Vector3(0, -14, 0), 0.95 * r, 0.25 * r, 0.34, Color(1.0, 0.55, 0.2))
	puff(false, at, Vector3(0, -8, 0), 0.5 * r, 0.15 * r, 0.2, Color(0.8, 0.92, 1.0))
	if at.y < 16.0:
		var near := 1.0 - at.y / 16.0
		puff(false, Vector3(at.x, 0.3, at.z), Vector3.ZERO, 1.2 * r, 1.7 * r, 0.25, Color(1.0, 0.6, 0.3, 0.5 * near))
		if _dice.randf() < 0.35 + 0.5 * near:
			dust(Vector2(at.x, at.z), r * (1.0 + near), Color("d8bfa4"), 1)


## Faint pillar of light over an unopened chest. Parent it to the chest's ring.
func chest_beam(parent: Node3D, col: Color, tall: float) -> void:
	if not enabled:
		return
	var m := MeshInstance3D.new()
	m.mesh = _quad_up
	m.material_override = _beam_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.set_instance_shader_parameter(&"color", Color(col, 0.8))
	parent.add_child(m)
	m.scale = Vector3(0.55, tall, 0.55)
	m.position.y = tall * 0.5


## Light and sparks shooting out of a chest that has just been opened.
func fountain(chest: Node3D, col: Color, power: float) -> void:
	if not enabled:
		return
	chest_beam(chest, col, 5.0 * power)
	var ray: Node3D = chest.get_child(-1)
	ray.scale.x = 0.1
	var tw := ray.create_tween()
	tw.tween_property(ray, "scale:x", 2.0 + power, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ray, "scale:x", 0.01, 1.3).set_ease(Tween.EASE_IN)
	tw.tween_callback(ray.queue_free)
	var at := chest.position + Vector3(0, 1.1, 0)
	for i in int(16 * power):
		var c := col.lightened(0.35) if i % 3 else Color("ffd84a")
		puff(false, at, _around(2.6, _dice.randf_range(7, 10) * sqrt(power)), 0.17, 0.07, _dice.randf_range(0.8, 1.3), c, 15.0, 0.8, 0.12 + i * 0.05 / sqrt(power))
	if power > 2.0:
		ring_burst(Vector2(at.x, at.z), 7.0, col, 0.7)


## An orc's body or building is left behind. Bodies fly the way the last blow sent them, their gear lands
## around them; buildings come down in their own dust. No blood: this is a toy box.
func corpse(e: Entity) -> void:
	if not enabled or not e.seen:
		return
	_torn.erase(e.id)
	if e.is_building:
		_corpses += 1
		_come_down(e)
		return
	_gear(e)
	if _corpses >= 48:
		return
	if e.model is Look.Soldier:
		_fallen(e)
	else:
		_topple(e)


func wreck(e: Entity) -> void:
	corpse(e)


## What each kind drops: a list of [thing, how many, size].
const GEAR := {
	footman = [["shield", 1, 1.0], ["helmet", 1, 0.9], ["sword", 1, 0.9]], crossbow = [["crossbow", 1, 1.0], ["helmet", 1, 0.8]], villager = [["hat", 1, 1.0]],
	wizard = [["hat", 1, 1.0]], marshal = [["helmet", 1, 1.1], ["shield", 1, 1.0]], ranger = [["crossbow", 1, 1.0], ["hat", 1, 0.9]], archmage = [["hat", 1, 1.1]],
	shaman = [["cap", 1, 1.0], ["chip", 5, 0.9]],
	wagon = [["wheel", 4, 1.0], ["beam", 3, 0.8], ["chip", 8, 1.3]], owl = [["helmet", 1, 1.0], ["lance", 1, 0.8]],
	goblin = [["cap", 1, 0.85], ["cleaver", 1, 0.6]], raider = [["door", 1, 0.95], ["cleaver", 1, 0.9], ["cap", 1, 1.1]], potter = [["shard", 7, 1.2], ["cap", 1, 1.1]],
	tusker = [["tusk", 2, 1.1], ["door", 1, 1.1], ["chip", 5, 1.2]], vulture = [["cap", 1, 1.1], ["shard", 4, 1.0]], labourer = [["cap", 1, 1.0]], runner = [["coin", 16, 1.0], ["cap", 1, 1.0]],
	boss = [["beam", 30, 1.4], ["door", 8, 1.5], ["stone", 30, 2.0], ["coin", 60, 1.2], ["wheel", 6, 1.5]], drum = [["beam", 6, 0.8], ["chip", 10, 1.3]],
}


func _gear(e: Entity) -> void:
	var way: Vector3 = e.hurt * 2.2
	for g in GEAR.get(e.type, []):
		for i in g[1]:
			if g[1] == 1 and _corpses >= MANY and _dice.randf() < 0.5:
				continue
			var v := _around(1.7 + e.radius, _dice.randf_range(4.5, 7.0)) + Vector3(way.x, 0, way.z)
			bits.toss(g[0], e.center() + Vector3(0, 0.3, 0), v, g[2] * _dice.randf_range(0.92, 1.08), _dice.randf_range(6, 9) if _corpses < MANY else 3.5, _dice.randf_range(6, 12))
	if e.type == "boss":
		_hall_cloud(e.pos, e.radius, 6.0, true)
	if e.air:
		for i in 9:         # feathers
			puff(true, e.center(), _around(2.6, 1.6), 0.16, 0.12, 1.7, Color("efe2c8") if e.team == DB.PLAYER else Color("4a3a34"), 1.6, 0.8)


## Where a body goes: along the last blow, over the ground in one hop.
func _hurl(m: Node3D, e: Entity) -> void:
	if e.air or e.radius >= 0.9:
		return
	var h: Vector3 = e.hurt
	var far := minf(Vector2(h.x, h.z).length(), 1.5)
	var from := m.position
	var to := from + Vector3(h.x, 0, h.z).normalized() * far * 1.5
	var tw := m.create_tween()
	tw.tween_method(func(k: float): m.position = from.lerp(to, k) + Vector3.UP * 4.0 * k * (1.0 - k) * (0.25 + far * 1.1), 0.0, 1.0, 0.24 + 0.2 * far)
	tw.tween_callback(func():
		puff(true, to + Vector3(0, 0.15, 0), Vector3(0, 0.6, 0), 0.3, 0.9, 0.6, Color(_earth().lightened(0.2), 0.5)))


## The old models have no clip for it: they are knocked flat on their backs.
func _topple(e: Entity) -> void:
	_corpses += 1
	var m: Node3D = e.model
	m.reparent(self)
	var skins: Array = e.mesh_list
	Models.set_param(skins, &"flash", 0.0)
	for part in ["Spin", "Cargo", "Lit"]:
		var p := m.find_child(part, true, false)
		if p:
			p.visible = false
	_hurl(m, e)
	var tw := m.create_tween()
	var side := 1.0 if _dice.randf() < 0.5 else -1.0
	if e.radius >= 0.9 or e.air:
		if e.air:
			tw.tween_property(m, "position:y", 0.3, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(m, "rotation:y", m.rotation.y + 2.6 * side, 0.5)
			tw.tween_callback(_thud.bind(e.pos, 1.0))
			tw.tween_property(m, "rotation:z", 1.2 * side, 0.15)
		else:
			tw.tween_property(m, "rotation:z", 0.25 * side, 0.18)
			tw.tween_property(m, "rotation:z", -1.35 * side, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.parallel().tween_property(m, "position:y", e.radius * 0.55, 0.4)
			tw.tween_callback(_thud.bind(e.pos, 1.5))
	else:
		tw.tween_property(m, "rotation:x", 1.5, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(m, "rotation:z", 0.4 * side, 0.3)
	tw.parallel().tween_method(func(k: float): Models.set_param(skins, &"tint", Color.WHITE.lerp(Color(0.66, 0.62, 0.6), k)), 0.0, 1.0, 0.4)
	tw.tween_interval(_dice.randf_range(2.2, 3.4) if _corpses < MANY else 0.8)
	tw.tween_property(m, "position:y", -maxf(1.4, e.height), 1.4).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_corpses -= 1
		m.queue_free())


## Something heavy meets the ground.
func _thud(p: Vector2, r: float) -> void:
	dust(p, r, Color("b39a78"), 9)
	mark(CRACKS, p, r * 1.2, 4.0, _earth())
	quake(p, 0.13 * r)


## A building breaks: beams and stones fly, and fires burn in the ruin. A sculpted one falls by its own clip and
## its pieces are the ruin; any other goes down inside its dust and leaves a ruin model.
func _come_down(e: Entity) -> void:
	var m: Node3D = e.model
	m.reparent(self)
	Models.set_param(e.mesh_list, &"flash", 0.0)
	var great: bool = e.type in ["great_hall", "keep"]
	var p := e.pos
	var r := e.radius
	var tall := maxf(e.height * 1.3, 2.0)
	var n: int = e.size
	var own: bool = m is Look.Soldier and m.kit.has("death")
	var shake := 1.7 if great else 0.32
	quake(p, 0.6 if great else 0.4)
	glyph(STAR, Vector3(p.x, tall * 0.5, p.y), r * 0.9, 0.18, Color("ffc060"))
	flash(Vector3(p.x, tall * 0.5, p.y), Color("ffb060"), 6.0 + r * 3.0, 3.0, 0.4)
	bits.spray("beam", Vector3(p.x, tall * 0.7, p.y), 3 + n * 2, 3.0 + n * 0.5, 7.0, 0.75, 8.0)
	bits.spray("chip", Vector3(p.x, tall * 0.6, p.y), 10, 5.0, 6.0, 1.5, 4.0)
	if great:
		slow(1.0, 0.3)
		_falls.append([p, _now + shake + 1.2 + (m.length("death") if own else 0.0)])
	var home := m.position
	var lean := 0.0 if own else _dice.randf_range(0.1, 0.2) * (1.0 if _dice.randf() < 0.5 else -1.0)
	var spin := m.rotation.z
	var tw := m.create_tween()
	tw.tween_method(func(k: float):
		m.position = home + Vector3(_dice.randf_range(-1, 1), 0, _dice.randf_range(-1, 1)) * 0.09 * (1.0 - k * 0.5)
		m.rotation.z = spin + lean * 0.4 * k * k, 0.0, 1.0, shake)
	if great:
		for i in 9:
			tw.parallel().tween_callback(_jet.bind(p + Vector2.from_angle(i * 2.4) * r * 0.65, tall)).set_delay(0.05 + 0.17 * i)
	var ruin: Look.Soldier
	if own:
		ruin = m
		tw.tween_callback(func():
			m.position = home
			m.play("death", Look.clock))
		tw.tween_interval(m.length("death") * 0.4)
		tw.tween_callback(_hall_cloud.bind(p, r, tall, great))
		tw.tween_interval(m.length("death") * 0.6)
	else:
		tw.tween_property(m, "position:y", home.y - tall * 1.6, 0.6 if not great else 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(m, "rotation:z", spin + lean, 0.6)
		tw.parallel().tween_property(m, "scale:y", m.scale.y * 0.7, 0.6)
		tw.parallel().tween_callback(_hall_cloud.bind(p, r, tall, great)).set_delay(0.3)
		tw.tween_callback(m.hide)
		var name_ := "ruin_big" if n > 2 else "ruin_small"
		if Look.has(name_):
			ruin = Look.Soldier.new(Look.kit(name_))
			var fit: float = n / ruin.kit.info.get("fits", {}).get("size", 4.0 if n > 2 else 2.0)
			ruin.face(_dice.randf_range(-0.3, 0.3), fit, 0.0)
			add_child(ruin)
			ruin.position = Vector3(p.x, -1.6 * fit, p.y)
			tw.tween_property(ruin, "position:y", 0.0, 0.25)
	for i in 26 if great else 9 + n:
		tw.tween_callback(_smoulder.bind(p, r))
		tw.tween_interval(0.28)
	if ruin:
		tw.tween_method(_sink.bind(ruin), 0.0, 1.0, 2.0)
		if ruin != m:
			tw.tween_callback(ruin.queue_free)
	tw.tween_callback(func():
		_corpses -= 1
		m.queue_free())


## Remains go into the ground, and holes eat them up.
func _sink(k: float, m: Look.Soldier) -> void:
	m.partial(99.0, k * k)
	m.position.y = -0.7 * k


## Is a hall still coming down here? Then nobody can read a sign on what lies below it.
func buried(p: Vector2) -> bool:
	_falls = _falls.filter(func(x): return x[1] > _now)
	return _falls.any(func(x): return x[0].distance_to(p) < 4.0)


func _smoulder(p: Vector2, r: float) -> void:
	var q := p + Vector2.from_angle(_dice.randf() * TAU) * r * 0.6 * _dice.randf()
	flame(Vector3(q.x, 0.05, q.y), 0.9, 1.5, 0.8)
	puff(true, Vector3(q.x, 0.9, q.y), Vector3(0.6, 3.2, 0.2), 0.45, 1.7, 2.0, Color(0.2, 0.18, 0.18, 0.5))


## Fire bursts out of a roof.
func _jet(p: Vector2, tall: float) -> void:
	var at := Vector3(p.x, tall * _dice.randf_range(0.5, 0.9), p.y)
	for i in 4:
		flame(at + _around(0.8, 0.0), 0.9, 1.9 - 0.3 * i, 0.7, FIRE, Vector3(0, 2.0, 0), 0.05 * i)
	glyph(STAR, at, 1.2, 0.16, Color("ffb040"), _dice.randf() * TAU)
	bits.spray("beam", at, 2, 4.0, 9.0, 0.7, 7.0)
	bits.spray("chip", at, 5, 5.0, 8.0, 1.4, 4.0)
	quake(p, 0.4)


## The walls reach the ground: a wave of dust runs out, and with a hall the treasure comes with it.
func _hall_cloud(p: Vector2, r: float, tall: float, great: bool) -> void:
	var at := Vector3(p.x, 0.4, p.y)
	quake(p, 1.5 if great else 0.55)
	mark(STAIN, p, r * 1.5, 16.0, Color("1c1512"))
	mark(WAVE, p, r * (3.6 if great else 2.0), 0.55, _earth().lightened(0.5))
	dust(p, r * 1.2, Color("b7a384"), 26 if great else 14)
	for i in 14 if great else 6:
		puff(true, at + _around(r * 0.8, tall * 0.2), _around(2.2, _dice.randf_range(2, 6)), r * 0.35, r * _dice.randf_range(0.6, 0.95), _dice.randf_range(1.3, 2.4), Color(0.72, 0.6, 0.46, 0.9) if i % 3 else Color(0.3, 0.26, 0.24, 0.85))
	bits.spray("stone", at, 10 if not great else 26, 4.0 + r, 7.0, 1.6, 9.0)
	bits.spray("beam", at, 5 if not great else 14, 2.5 + r * 0.8, 5.5, 0.85, 14.0)
	fire(p, r * 0.7, 2.4)
	if not great:
		_scatter(p, r + 2.0, 0.5, DB.PLAYER)
		_scatter(p, r + 2.0, 0.5, DB.ENEMY)
		return
	mark(WAVE, p, r * 5.0, 0.9, Color("ffb347"), 0.1)
	for i in 16:            # what is left of the hall burns
		var q := p + Vector2.from_angle(i * 2.4) * r * 0.95 * sqrt(i / 16.0)
		flame(Vector3(q.x, 0.1, q.y), 1.4, 2.6, 2.6, FIRE, Vector3.ZERO, 0.25 + 0.05 * i)
	bits.spray("coin", at, 60, 5.5, 13.0, 1.2, 9.0)
	bits.spray("door", at, 5, 5.0, 9.0, 1.0, 12.0)
	bits.spray("helmet", at, 4, 6.0, 9.0, 1.0, 12.0)
	for i in 30:            # embers high above the ruin
		puff(false, at + _around(r, 1.0), _around(1.5, _dice.randf_range(4, 9)), 0.13, 0.04, _dice.randf_range(1.5, 3.2), Color("ffb040"), 0.6, 0.25, 0.05 * i)
	flash(at, Color("ff9a40"), 20.0, 5.0, 0.8)
	_scatter(p, r + 8.0, 1.3, DB.PLAYER)
	_scatter(p, r + 8.0, 1.3, DB.ENEMY)


## A sculpted model dies by its own clip, lies there for a while, then sinks into the ground and fades.
func _fallen(e: Entity) -> void:
	_corpses += 1
	var m: Look.Soldier = e.model
	m.reparent(self)
	Models.set_param(e.mesh_list, &"flash", 0.0)
	_hurl(m, e)
	var tw := m.create_tween()
	var living := e.team == DB.ENEMY or e.radius < 0.9
	if m.kit.has("death"):
		m.play("death", Look.clock)
		if e.air:
			tw.tween_property(m, "position:y", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(_thud.bind(e.pos, 1.1))
		else:
			tw.tween_interval(0.1 + m.length("death"))
	else:
		tw.tween_property(m, "rotation:x", 1.5, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if not living:
		_splat(e.pos, e.radius * 1.3, Color("1c1614"))
		for i in 7 if _corpses < MANY else 2:
			tw.tween_callback(_smoulder.bind(e.pos, 0.8))
			tw.tween_interval(0.25)
	tw.tween_interval(_dice.randf_range(3.0, 4.5) if _corpses < MANY else 1.0)
	tw.tween_method(_sink.bind(m), 0.0, 1.0, 1.6)
	tw.tween_callback(func():
		_corpses -= 1
		m.queue_free())


func _splat(p: Vector2, r: float, stain := Color.TRANSPARENT, life := 9.0) -> void:
	mark(STAIN, p, r * 1.3, life, stain if stain.a > 0.0 else Color(_earth().darkened(0.45), 0.7))


func _glints() -> void:
	var w := get_parent() as World
	if w == null:
		return
	for n: ResourceNode in w.nodes:     # dust from a mine with someone in it
		if n.kind == "gold" and _dice.randf() < 0.4 and w.explored(n.pos) and w.ents.any(func(e): return e.inside and e.seen and e.pos.distance_to(n.pos) < 5.0):
			var at := n.door() - n.way * 0.9
			puff(true, Vector3(at.x, 0.7, at.y) + _around(0.5, 0.0), Vector3(n.way.x * 0.8, 0.7, n.way.y * 0.8), 0.3, 0.9, 1.6, Color(0.75, 0.65, 0.5, 0.3))
	for c in w.chests:
		if is_instance_valid(c) and c.visible and not c.opened and _dice.randf() < 0.55:
			puff(false, Vector3(c.pos.x, 0.4, c.pos.y) + _around(1.0, 0.0), Vector3(0, 3.2, 0), 0.24, 0.05, 1.1, DB.CHESTS[c.tier].color)


func make_ring(size: float, col: Color, width: float, fill := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _quad
	m.material_override = _ring_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.scale = Vector3(size, 1, size)
	m.set_instance_shader_parameter(&"color", col)
	m.set_instance_shader_parameter(&"width", width)
	m.set_instance_shader_parameter(&"fill", fill)
	return m


## A strip of light between two places. kind as in shaders/streak.gdshader: RAY, LIGHTNING, RIBBON, TAIL.
func tracer(a: Vector3, b: Vector3, col: Color, thick := 0.07, kind := RAY) -> void:
	if not enabled or a.distance_to(b) < 0.1:
		return
	match kind:
		LIGHTNING:
			for i in 2:
				streak(a, b, col, 0.34 if i == 0 else 0.2, LIGHTNING, 0.2, 0.0)
			for i in 3:
				puff(false, b, _around(4.0, 3.0), 0.1, 0.03, 0.35, col.lightened(0.4), 10.0, 1.4)
		RIBBON:
			if _room(2.0):
				streak(a, b, Color(col, 0.45), 0.16, RIBBON, 0.4, 0.8)
		_:
			streak(a, b, col, thick * 3.0, kind, 0.16, 0.0)


func streak(a: Vector3, b: Vector3, col: Color, wide: float, kind: int, life: float, bend := 0.0, delay := 0.0) -> void:
	if not enabled:
		return
	_put(_streaks, Transform3D(Basis(b - a, Vector3(wide, kind, _dice.randf()), Vector3(life, _now + delay, bend)), a), col)


## A flat drawing that faces the camera. Kinds: ARC, STAR, CLANG, BUBBLE, SPIRIT, PILLAR, TWINKLE.
func glyph(kind: int, at: Vector3, size: float, life: float, col: Color, turn := 0.0, drift := Vector3.ZERO, delay := 0.0) -> void:
	if not enabled:
		return
	_put(_glyphs, Transform3D(Basis(Vector3(size, turn, _dice.randf()), drift, Vector3(life, _now + delay, kind)), at), col)


func flame(at: Vector3, wide: float, tall: float, life: float, col := FIRE, drift := Vector3.ZERO, delay := 0.0) -> void:
	if not enabled:
		return
	_put(_flames, Transform3D(Basis(drift, Vector3(wide * 1.5, tall, _dice.randf()), Vector3(life, _now + delay, 0)), at), col)


## Something on the ground. Kinds: WAVE, STAIN, CRATER, AIM, OIL, CRACKS, SIGIL, AURA.
func mark(kind: int, p: Vector2, r: float, life: float, col: Color, delay := 0.0) -> int:
	if not enabled:
		return -1
	var mm := _marks.multimesh
	var i := _put(_marks, _flat(p, r, 0.05 + 0.002 * (_marks_n % 24)), col)
	_marks_n += 1
	mm.set_instance_custom_data(i, Color(_now + delay, life, kind, _dice.randf() * 6.0))
	return i


func _flat(p: Vector2, r: float, y: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _dice.randf() * TAU).scaled(Vector3(r, 1, r) * 2.0), Vector3(p.x, y, p.y))


func _put(on: MultiMeshInstance3D, t: Transform3D, col: Color) -> int:
	var mm := on.multimesh
	var i: int = _turn[on]
	_turn[on] = (i + 1) % mm.instance_count
	mm.set_instance_transform(i, t)
	mm.set_instance_color(i, col)
	return i


## Fire on the ground: a pool of burning oil and tongues over it.
func fire(p: Vector2, r: float, life: float, col := FIRE) -> void:
	if not enabled:
		return
	mark(OIL, p, r, life * 1.5, col)
	for i in maxi(2, int((3.0 + r * 4.0) * calm())):
		var q := p + Vector2.from_angle(_dice.randf() * TAU) * r * 0.75 * sqrt(_dice.randf())
		var tall := _dice.randf_range(0.6, 1.0) * (0.35 + 0.4 * r)
		flame(Vector3(q.x, 0.05, q.y), tall * 0.75, tall, life * _dice.randf_range(0.5, 1.0), col, Vector3.ZERO, 0.03 + 0.12 * _dice.randf())


## Shakes the camera, less when it happens far from where the player looks.
func quake(p: Vector2, power: float) -> void:
	if enabled:
		shaking = maxf(shaking, power * clampf(1.3 - p.distance_to(Sfx.listener) / (Sfx.zoom * 0.75), 0.0, 1.0))


## A moment of slow motion. Only for someone who plays alone: a shared game has one clock.
func slow(sec: float, pace := 0.3) -> void:
	var w := get_parent() as World
	if enabled and w and not w.puppet and w.events == null and Run.players.size() < 2:
		Engine.time_scale = pace
		_slow_until = Time.get_ticks_msec() + int(sec * 1000.0)


func is_slow() -> bool:
	return _slow_until > 0


func _exit_tree() -> void:
	if _slow_until > 0:
		Engine.time_scale = 1.0


# ------------------------------------------------------------------ things that fly
## A bolt from a crossbow, tower or lance. The rules deal its damage when it arrives. It stays in what it hits
## for a while. Returns how long it flies.
func bolt(from: Vector3, t: Entity, big: bool, team: int, second := false) -> float:
	var to := t.center()
	var sec := maxf(0.05, from.distance_to(to) / BOLT_SPEED)
	if not enabled or not (t.seen or _dice.randf() < 0.5):
		return sec
	var kind := "lance" if big else "bolt"
	var off := Vector3(_dice.randf_range(-0.6, 0.6), _dice.randf_range(-0.35, 0.3), _dice.randf_range(-0.6, 0.6)) * t.radius * (0.5 if t.is_building else 0.7)
	var tint := Color(1.6, 1.25, 0.5, 0.3) if second else Color.WHITE
	_flights.append({kind = kind, i = bits.put(kind, 30.0, tint), from = from, to = to + off, off = off, t = 0.0, dur = sec, on = t, big = big, team = team, second = second})
	streak(from, to + off, Color("ffd84a") if second else Color(SIDE[team].lerp(Color.WHITE, 0.45), 0.6), 0.24 if big else 0.13, TAIL, sec + 0.1)
	return sec


func _fly(delta: float) -> void:
	for i in range(_flights.size() - 1, -1, -1):
		var f: Dictionary = _flights[i]
		f.t += delta
		var alive := Entity.ok(f.on)
		if alive:
			f.to = f.on.center() + f.off
		var way: Vector3 = f.to - f.from
		if way.length_squared() < 0.01:
			way = Vector3.FORWARD
		var turn := Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)
		if f.t < f.dur:
			bits.place(f.kind, f.i, Transform3D(turn, f.from + way * (f.t / f.dur)))
			continue
		_flights.remove_at(i)
		if not alive:                  # nobody there any more: into the ground behind
			var g: Vector3 = f.to + way.normalized() * f.to.y * 1.2
			g.y = 0.02
			bits.place(f.kind, f.i, Transform3D(Basis.looking_at(Vector3(way.x, -way.length() * 0.7, way.z) + Vector3(0.001, 0, 0)), g))
			bits.settle(f.kind, f.i, 5.0)
			puff(true, g, Vector3(0, 1.0, 0), 0.12, 0.4, 0.5, Color(_earth(), 0.7))
			continue
		var on: Entity = f.on
		_struck(on, f.to, way.normalized(), 0.8 if f.big else 0.35, f.team)
		if on.d.has("guard") and on.faces(on.pos - Vector2(way.x, way.z)) and _dice.randf() < 0.7:
			bits.drop(f.kind, f.i)     # glances off
			bits.toss("chip", f.to, _around(2.5, 4.0), 1.0, 2.5)
			continue
		if _stuck.size() >= 70:
			bits.drop(_stuck[0].kind, _stuck[0].i)
			_stuck.pop_front()
		var way_in := turn * (Vector3.FORWARD * 0.22)
		bits.place(f.kind, f.i, Transform3D(turn, f.to + way_in))
		bits.settle(f.kind, f.i, 9.0 if on.is_building else 5.0, 0.16)
		if not on.is_building:
			var yaw := _yaw(on)
			_stuck.append({kind = f.kind, i = f.i, on = on, until = _now + 5.0, at = (f.to + way_in - on.position).rotated(Vector3.UP, -yaw), turn = Basis(Vector3.UP, -yaw) * turn})
	for i in range(_stuck.size() - 1, -1, -1):
		var s: Dictionary = _stuck[i]
		if _now > s.until or not Entity.ok(s.on):
			if _now <= s.until:
				bits.drop(s.kind, s.i)
			_stuck.remove_at(i)
		elif s.on.seen:
			var b := Basis(Vector3.UP, _yaw(s.on))
			bits.place(s.kind, s.i, Transform3D(b * s.turn, s.on.position + b * s.at))


func _yaw(e: Entity) -> float:
	if e.is_building:
		return 0.0
	return e.look.yaw if e.look else e.model.rotation.y


## How each kind of shot of the rules looks: what flies, how large, how fast it tumbles.
const SHOTS := {
	cluster = ["boulder", 0.62, 7.0], mortar = ["boulder", 0.95, 5.0], rocket = ["rocket", 0.95, 0.0], missile = ["rocket", 1.25, 0.0],
	dagger = ["dagger", 1.5, 0.0], jar = ["jar", 0.62, 8.0], spear = ["lance", 0.95, 0.0], magic = ["", 1.0, 0.0],
}


## Starts to show a shot of the rules. `p` is World's.
func shot(look: String, p: Dictionary) -> Dictionary:
	var s: Array = SHOTS[look]
	var tint := Color.WHITE
	if look in ["missile", "dagger"]:
		tint = Color(World.GLOW[p.team].lerp(Color.WHITE, 0.35), 0.4)
	var n: Dictionary = {kind = s[0], i = bits.put(s[0], 30.0, tint) if s[0] != "" else -1, aim = -1, axis = _dice.randf() * TAU, puff = 0.0}
	if s[0] == "boulder":
		n.aim = mark(AIM, Vector2(p.to.x, p.to.z), maxf(1.0, p.splash), maxf(0.1, p.dur - p.t), Color(Color("ff5a3a") if p.team == DB.ENEMY else Color("ffe08a"), 0.8 if look == "mortar" else 0.45))
	return n


func aim_shot(n: Dictionary, look: String, at: Vector3, way: Vector3, p: Dictionary, delta: float) -> void:
	var s: Array = SHOTS[look]
	var b: Basis
	if s[2] > 0.0:
		b = Basis(Vector3(cos(n.axis), 0.2, sin(n.axis)).normalized(), p.t * s[2] + n.axis)
	else:
		b = Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)
	var big: float = s[1] * (1.35 if look == "cluster" and p.splash > 2.0 else 1.0)
	if n.kind != "":
		bits.place(n.kind, n.i, Transform3D(b.scaled(Vector3.ONE * big), at))
	if n.aim >= 0:
		_marks.multimesh.set_instance_transform(n.aim, _flat(Vector2(p.to.x, p.to.z), maxf(1.0, p.splash), 0.06))
	n.puff -= delta
	if n.puff > 0.0:
		return
	n.puff = 0.03 if _flying < 30 else 0.09
	match look:
		"magic":
			var col: Color = World.MAGIC[p.team]
			var k := 1.5 if p.splash > 0.5 else 1.0
			puff(false, at, Vector3.ZERO, 0.3 * k, 0.26 * k, 0.05, col.lightened(0.65))
			puff(false, at, _around(0.7, 0.2), 0.26 * k, 0.05, 0.36, Color(col, 0.8))
			if _dice.randf() < 0.35:
				glyph(TWINKLE, at + _around(0.25, 0.0), 0.24 * k, 0.35, col.lightened(0.4), 0.0, Vector3(0, -0.8, 0), 0.05)
		"jar":
			flame(at + Vector3(0, 0.1, 0), 0.42, 0.75, 0.24)
			if _dice.randf() < 0.4:
				puff(true, at, Vector3(0, 0.8, 0), 0.12, 0.45, 0.6, Color(0.2, 0.18, 0.18, 0.4))
		"rocket", "missile":
			var tail := at - way.normalized() * 0.8
			puff(false, tail, Vector3.ZERO, 0.3, 0.08, 0.2, Color("ffb03a"))
			puff(false, tail, _around(2.0, 0.5), 0.09, 0.03, 0.5, Color("ffe9a0"), 9.0, 0.9)
			puff(true, tail, Vector3(0, 0.4, 0), 0.09, 0.3, 0.6, Color(0.8, 0.77, 0.74, 0.25))
		"dagger":
			puff(false, at, Vector3.ZERO, 0.42, 0.1, 0.25, Color(World.GLOW[p.team], 0.8))
		"cluster", "mortar":
			puff(true, at, Vector3.ZERO, 0.16, 0.32, 0.4, Color(0.75, 0.68, 0.58, 0.28))


func drop_shot(n: Variant) -> void:
	if n is Dictionary and n.kind != "":
		bits.drop(n.kind, n.i)


## A shot of the rules lands. Every copy of the game does this by itself.
func impact(look: String, at: Vector3, splash: float, p: Dictionary) -> void:
	if not enabled:
		return            # and no dice rolled: tests with a seed count on that
	var ground := Vector2(at.x, at.z)
	var way := Vector3(p.to.x - p.from.x, 0, p.to.z - p.from.z).normalized()
	match look:
		"jar":
			bits.spray("shard", at, 5 if crowd < 50 else 3, 2.6, 4.5, 1.0, 2.5, way)
			fire(ground, maxf(0.8, splash * 0.85), 1.1)
			mark(STAIN, ground, maxf(0.8, splash), 5.0, Color("20140e"))
			_scatter(ground, maxf(0.8, splash), 0.22, p.team)
		"magic":
			var col: Color = World.MAGIC[p.team]
			var k := maxf(0.7, splash)
			if Entity.ok(p.target):
				_struck(p.target, at, way, 0.5, p.team)
			if not _room(1.0, splash > 0.5):
				return
			puff(false, at, Vector3.ZERO, 0.35 * k, 1.0 * k, 0.2, Color(col.lightened(0.4), 0.85))
			for i in 7 if crowd < 50 else 3:
				puff(false, at, _around(3.4 * k, _dice.randf_range(0.5, 3.0)), 0.13, 0.03, 0.45, col.lightened(0.3), 7.0, 1.2)
			glyph(STAR, at, 0.45 * k, 0.16, col.lightened(0.5))
			if splash > 0.5:
				mark(WAVE, ground, splash * 1.2, 0.3, Color(col, 0.7))
				flash(at, col, 2.5, 0.8, 0.12)
		"spear":
			var on := Entity.ok(p.target)
			if on:
				_struck(p.target, at, way, 0.7, p.team)
			var i := bits.put("lance", 5.0)
			bits.place("lance", i, Transform3D(Basis.looking_at(Vector3(way.x, -0.9, way.z) + Vector3(0.001, 0, 0)).scaled(Vector3.ONE * 0.95), Vector3(at.x, 0.05, at.z) + way * 0.3))
			bits.settle("lance", i, 4.0)
		"cluster", "mortar":
			var big := look == "mortar" or splash > 2.0
			var r := maxf(1.0, splash)
			mark(CRATER, ground, r * 0.95, 9.0 if big else 6.0, _earth().darkened(0.1))
			_room(3.0 if big else 1.0, true)
			if big:
				mark(WAVE, ground, r * 1.5, 0.35, Color(_earth().lightened(0.45), 0.7))
				glyph(STAR, Vector3(at.x, 0.5, at.z), 0.6 + r * 0.4, 0.14, Color("ffd08a"))
			bits.toss("boulder", Vector3(at.x, 0.5, at.z), way * _dice.randf_range(3.0, 5.0) + Vector3(0, 5.5 if big else 4.0, 0), 0.9 if big else 0.6, 5.0, 7.0, 0.42)
			bits.spray("stone", Vector3(at.x, 0.2, at.z), 9 if big else 5, 4.2, 6.5, 1.1, 3.5, way * 1.4)
			dust(ground, r * 0.75, Color("b39a78"), 9 if big else 6)
			for i in 4 if big else 2:       # earth thrown straight up
				puff(true, Vector3(at.x, 0.2, at.z) + _around(r * 0.3, 0.0), _around(1.2, _dice.randf_range(5, 9)), 0.3, r * 0.42, 0.75, Color(_earth().darkened(0.2), 0.85), 5.0)
			_scatter(ground, r, 0.95 if big else 0.6, p.team)
			quake(ground, 0.3 if big else 0.13)
		"rocket", "missile":
			firework(at, 0.9 if look == "rocket" else 1.15, p.team, int(p.to.x * 7.0 + p.from.z * 3.0 + p.dur * 50.0))
			_scatter(ground, maxf(1.2, splash), 0.5, p.team)
		"dagger":
			if Entity.ok(p.target):
				_struck(p.target, at, way, 0.5, p.team)
			if _room():
				glyph(CLANG, at, 0.5, 0.18, World.GLOW[p.team])


## A ball of coloured stars, and a second, smaller one inside it.
func firework(at: Vector3, size: float, team: int, pick: int) -> void:
	var a: Color = PARTY[absi(pick) % PARTY.size()]
	var b: Color = PARTY[(absi(pick) + 2) % PARTY.size()]
	if team == DB.ENEMY:
		a = Color("ff4a2a")
		b = Color("ffb02a")
	_room(2.0, true)
	puff(false, at, Vector3.ZERO, 0.7 * size, 1.5 * size, 0.22, Color(a, 0.7))
	for i in int(8.0 + 14.0 * calm()):
		var v := Vector3(_dice.randfn(), _dice.randfn() * 0.8 + 0.35, _dice.randfn()).normalized()
		var outer := i < 14
		puff(false, at, v * (7.5 if outer else 4.0) * size, 0.15 * size, 0.05, _dice.randf_range(0.5, 0.8), a if outer else b, 6.0, 1.5)
		if i % 5 == 0 and crowd < 50:
			glyph(TWINKLE, at + v * 1.9 * size, 0.3, 0.35, b.lightened(0.4), 0.0, Vector3(0, -1.2, 0), 0.22 + 0.2 * _dice.randf())
	puff(true, at, Vector3(0, 0.8, 0), 0.5 * size, 1.1 * size, 0.9, Color(a.lerp(Color(0.8, 0.8, 0.8), 0.7), 0.4))
	flash(at, a, 5.0, 1.2, 0.2)


# ------------------------------------------------------------------ hits
## Something strikes `t` at this place, coming along `way`. How it answers depends on what it is made of.
func _struck(t: Entity, at: Vector3, way: Vector3, power: float, team: int) -> void:
	if not t.seen:
		return
	if t.is_building:
		bits.spray("chip", at, 2 + int(power * 3.0), 2.4, 4.0, 1.0, 2.5, -way * 1.6, Color.WHITE if t.team == DB.ENEMY else Color(1.05, 1.0, 0.95))
		puff(true, at, -way, 0.2, 0.6 + 0.3 * power, 0.6, Color(0.72, 0.64, 0.52, 0.55))
		return
	t.jolt(Vector3(way.x, 0, way.z) * power * (0.45 if t.radius < 0.9 else 0.16))
	var back := Vector2(-way.x, -way.z)
	if t.d.has("guard") and t.faces(t.pos + back):
		if not _room():
			return
		glyph(CLANG, at - way * 0.3, 0.3 + 0.3 * power, 0.16, Color("ffe9b0"))
		for i in 3:
			puff(false, at - way * 0.3, _around(3.6, _dice.randf_range(1.5, 4.5)) - way * 2.0, 0.09, 0.03, 0.32, Color("ffcf70"), 14.0, 1.8)
		if _dice.randf() < 0.35:
			bits.toss("chip", at, _around(1.6, 4.0) - way * 2.0, 0.9, 2.0)
	elif _room():
		glyph(STAR, at - way * 0.2, 0.17 + 0.3 * power, 0.11, SIDE[team].lightened(0.45), _dice.randf() * TAU)
		if t.air:
			for i in 2:
				puff(true, at, _around(1.3, 0.6), 0.1, 0.14, 0.9, Color("efe6d2"), 1.5, 0.6)


## A blow with a hand weapon: a blade's arc in the colour of its side, and what it does to the target.
func blow(a: Entity, t: Entity) -> void:
	if not enabled or not t.seen:
		return
	var v := Vector3(t.pos.x - a.pos.x, 0, t.pos.y - a.pos.y).normalized()
	var at := t.center() - v * t.radius * (0.9 if t.is_building else 0.55)
	at.y = maxf(at.y, 0.7) if not t.is_building else 0.9
	var s: float = 0.55 + a.radius * 0.6
	_side = -_side
	if a.type != "tusker" and not a.is_worker() and _room():
		glyph(ARC, a.center().lerp(at, 0.62) + Vector3(0, 0.15, 0), s * 0.72, 0.18, Color(SIDE[a.team], 0.75), Vector2(v.x, -v.z).angle() + _side * 0.35)
	_struck(t, at, v, 0.35 if a.radius < 0.5 else 0.5, a.team)
	if a.type == "tusker":
		stomp(t.pos - Vector2(v.x, v.z) * t.radius * 0.5, a.st.splash, a.team)


## A tusker comes down: cracks, a wall of dust, and everybody close by leaves the ground.
func stomp(p: Vector2, r: float, team: int) -> void:
	mark(CRACKS, p, r * 1.25, 5.0, _earth())
	_room(2.0, true)
	dust(p, r * 0.7, Color("b39a78"), 10)
	bits.spray("stone", Vector3(p.x, 0.1, p.y), 6, 3.4, 5.5, 0.9, 2.5)
	_scatter(p, r, 1.0, team)
	quake(p, 0.24)


## Throws soldiers of the other side about, for the eye only: they are back in their place a moment later.
func _scatter(p: Vector2, r: float, power: float, team: int) -> void:
	var w := get_parent() as World
	if w == null:
		return
	for e in w.near(p, r + 0.4, 1 - team):
		if e.is_building or not e.seen or e.air:
			continue
		var v: Vector2 = e.pos - p
		var k := power * clampf(1.25 - v.length() / (r + 0.8), 0.3, 1.0) * (1.0 if e.radius < 0.9 else 0.25)
		v = v.normalized() if v.length() > 0.05 else Vector2.from_angle(_dice.randf() * TAU)
		e.jolt(Vector3(v.x * 1.1, 1.5, v.y * 1.1) * k)


## Kept for whoever asks for a plain bite.
func slash(at: Vector3, col: Color, size: float) -> void:
	glyph(ARC, at, 0.5 + size * 0.6, 0.24, col, _dice.randf() * TAU)


func burst(at: Vector3, col: Color, size := 1.0, sparks := 8) -> void:
	if not enabled:
		return
	if not _room(size, size >= 2.0):
		return
	glyph(STAR, at, size * (0.85 if size >= 2.0 else 0.5), 0.1 + 0.04 * size, col, _dice.randf() * TAU)
	for i in (sparks if size >= 2.0 else mini(sparks, 4)):
		puff(false, at, _around(4.5, _dice.randf_range(2, 7)) * sqrt(size), 0.13, 0.05, _dice.randf_range(0.35, 0.7), col.lightened(0.3), 14.0, 1.6)
	if size >= 0.9:
		flash(at, col.lerp(Color("ffb060"), 0.4), 3.0 + size * 2.4, 0.5 + size * 0.6, 0.16 + size * 0.06)
	if size < 1.4:
		return
	var grey := col.lerp(Color("5a4c42"), 0.75)
	for i in 2 + int(size * 1.5):
		puff(true, at + _around(size * 0.35, 0.0), _around(size * 1.6, size * 1.3), size * 0.3, size * _dice.randf_range(0.7, 1.05),
			_dice.randf_range(0.7, 1.3), Color(grey, 0.8 if size > 2.8 else 0.45))
	if size < 2.8:
		return
	# something big: stones fly and it keeps blowing up for a moment
	bits.spray("stone", at, 10, 6.0, 9.0, 1.3, 4.0)
	quake(Vector2(at.x, at.z), 0.35)
	for i in 4:
		var q := at + _around(size * 0.7, _dice.randf_range(-0.3, 0.5))
		glyph(STAR, q, size * 0.45, 0.2, Color("ffb35a"), _dice.randf() * TAU, Vector3.ZERO, 0.08 + 0.1 * i)
		puff(true, q, Vector3(0, 4, 0), size * 0.3, size * 0.8, 1.3, Color(grey, 0.8), 0.0, 0.0, 0.12 + 0.1 * i)


func ring_burst(p: Vector2, r: float, col: Color, life := 0.45) -> void:
	mark(WAVE, p, r, minf(life, 0.5), Color(col, 0.6))


## Warning circle that fills until an attack lands.
func telegraph(p: Vector2, r: float, life: float, col := Color("ff3b4e")) -> void:
	if not enabled:
		return
	var m := make_ring(r * 2.0, col, 0.06, 0.1)
	m.material_override = Signs.danger()
	m.position = Vector3(p.x, 0.1, p.y)
	add_child(m)
	live.append({n = m, t = 0.0, life = life, kind = "tele", col = col})


## A flag on a pole with its circle. The caller frees it. Null without a screen.
func flag(at: Vector2, r: float, col: Color) -> Node3D:
	if not enabled:
		return null
	var root := make_ring(r * 2.0, Color(col, 0.2), 0.004, 0.03)     # faint: several of them often overlap
	add_child(root)
	root.position = Vector3(at.x, 0.09, at.y)
	for x in [[Vector3(0, 1.9, 0), Vector3(0.09, 3.8, 0.09), Color("c2c9d4")], [Vector3(0.7, 3.2, 0), Vector3(1.4, 0.8, 0.06), col]]:
		var m := MeshInstance3D.new()
		m.mesh = _box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = x[2]
		mat.emission_enabled = true
		mat.emission = x[2] * 0.5
		m.material_override = mat
		m.top_level = true
		root.add_child(m)
		m.global_transform = Transform3D(Basis.from_scale(x[1]), Vector3(at.x, 0, at.y) + x[0])
	return root


## Angry Weather: a cloud gathers its breath and lets go.
func beam(p: Vector2, col: Color) -> void:
	if not enabled:
		return
	var top := Vector3(p.x + 1.5, 13, p.y - 4)
	var at := Vector3(p.x, 0.1, p.y)
	for i in 9:
		puff(true, top + _around(2.6, _dice.randf_range(-0.5, 0.7)), _around(0.6, 0.0), 1.3, 2.3, 1.3, Color(0.2, 0.22, 0.32, 0.8))
	for i in 3:
		streak(top, at, Color(0.75, 0.88, 1.0), 1.5 - 0.4 * i, LIGHTNING, 0.3, 0.0, 0.09 * i)
	for i in 5:
		var a := TAU * i / 5.0 + _dice.randf()
		streak(at + Vector3(0, 0.3, 0), at + Vector3(cos(a) * 2.6, 0.25, sin(a) * 2.6), col, 0.4, LIGHTNING, 0.3)
	glyph(STAR, at + Vector3(0, 0.6, 0), 2.6, 0.22, Color(0.85, 0.93, 1.0))
	mark(CRATER, p, 2.0, 8.0, _earth().darkened(0.3))
	mark(WAVE, p, 4.0, 0.4, col)
	bits.spray("stone", at, 9, 4.5, 8.0, 1.2, 3.0)
	fire(p, 1.0, 1.2)
	flash(at, Color(0.8, 0.9, 1.0), 14.0, 4.0, 0.3)
	quake(p, 0.4)
	_scatter(p, 2.2, 1.1, DB.ENEMY if col == World.GLOW[1] else DB.PLAYER)


# ------------------------------------------------------------------ items
## A legendary item does its work here, with a look of its own. Its picture jumps up too (Overlay draws it), but only
## one at a time and only for what happens seldom.
const RARE := ["broodcore", "second_wind", "ghosts", "orbital", "guard_dog", "contagion"]


func cue(item: String, at: Vector3, team: int) -> void:
	if not enabled:
		return
	var p := Vector2(at.x, at.z)
	var w := get_parent() as World
	if w and not w.sees(p):
		return
	var col: Color = World.GLOW[team]
	var rare := item in RARE
	if not _room(1.0, rare):
		return
	match item:
		"scope":                 # a weak spot
			glyph(STAR, at + Vector3(0, 0.4, 0), 1.0, 0.28, Color("ffe23c"))
		"salvo":
			glyph(CLANG, at + Vector3(0, 0.3, 0), 0.85, 0.24, Color("ffa04a"))
		"lucky_coin":
			for i in 3:
				glyph(TWINKLE, at + _around(0.4, 0.3), 0.3, 0.7, Color("ffcf3c"), 0.0, Vector3(0, 2.6, 0), 0.07 * i)
		"leech":
			for i in 2:
				glyph(TWINKLE, at + _around(0.4, 0.2), 0.26, 0.6, Color("ff4a50"), 0.0, Vector3(0, 1.6, 0), 0.08 * i)
		"emitter":
			glyph(BUBBLE, at, 1.3, 0.5, Color("ffe08a"))
		"veteran":
			glyph(PILLAR, Vector3(at.x, 2.6, at.z), 2.6, 0.7, Color(Color("ffd060"), 0.6))
			text(at + Vector3(0, 1.0, 0), "Tougher", Color("ffd060"))
		"two_for_one":
			glyph(STAR, at + Vector3(0, 0.6, 0), 1.2, 0.4, Color("ff9ad0"))
			text(at + Vector3(0, 1.0, 0), "Twins!", Color("ffb0d8"))
		"explodes":              # black powder: often, so small
			for i in 2:
				puff(true, Vector3(at.x, 0.5, at.z), _around(1.6, 1.4), 0.14, 0.4, 0.5, Color(0.14, 0.13, 0.14, 0.6))
			for i in 3:
				puff(false, Vector3(at.x, 0.5, at.z), _around(4.5, _dice.randf_range(2, 5)), 0.08, 0.03, 0.35, Color("ffb040"), 14.0, 1.5)
		"broodcore":
			bits.toss("coat", at + Vector3(0, 0.6, 0), Vector3(1.0, 8.5, 0.8), 1.4, 3.0, 5.0, 0.1)
			dust(p, 1.0, Color("c9ac90"), 6)
		"second_wind":
			glyph(PILLAR, Vector3(at.x, 4.6, at.z), 4.6, 0.6, Color(Color("ffe9a0"), 0.7))
		"ghosts":
			glyph(SPIRIT, Vector3(at.x, 1.3, at.z), 0.85, 1.2, col.lerp(Color.WHITE, 0.45), 0.0, Vector3(0, 1.8, 0))
		"dice":
			bits.toss("die", at + Vector3(0, 0.5, 0), _around(1.6, 7.0), 0.8, 2.0, 15.0, 0.5)
			bits.toss("die", at + Vector3(0, 0.5, 0), _around(1.6, 8.0), 0.8, 2.0, 13.0, 0.5)
		"cold":
			mark(WAVE, p, 3.6, 0.6, Color("bfeaff"))
			for i in 10:
				puff(true, Vector3(at.x, 0.4, at.z) + _around(1.8, 0.2), _around(1.4, 0.8), 0.5, 1.2, 1.1, Color(0.86, 0.95, 1.0, 0.5))
				glyph(TWINKLE, Vector3(at.x, 0.7, at.z) + _around(2.4, 0.6), 0.36, 0.8, Color("e4f8ff"), 0.0, Vector3(0, 0.7, 0), 0.03 * i)
		"rousing":
			glyph(PILLAR, Vector3(at.x, 2.8, at.z), 2.8, 0.7, Color(Color("ffb03a"), 0.6))
			for i in 8:         # beer
				puff(true, at + Vector3(0, 1.1, 0), _around(2.6, _dice.randf_range(2.0, 4.5)), 0.14, 0.05, 0.7, Color("fff2cc"), 11.0, 0.6)
		"volley":
			glyph(STAR, at + Vector3(0, 0.7, 0), 1.1, 0.3, Color("a8ffb0"))
		"storm":
			glyph(STAR, at + Vector3(0, 1.6, 0), 1.6, 0.4, Color("9fdcff"))
			for i in 6:
				glyph(TWINKLE, at + _around(0.9, 0.8), 0.4, 0.9, Color("bfe4ff"), 0.0, Vector3(0, 2.4, 0), 0.06 * i)
		"contagion":
			for i in 4:
				glyph(TWINKLE, at + _around(0.6, 0.4), 0.24, 0.6, Color("ffe070"), 0.0, Vector3(0, 2.0, 0), 0.06 * i)
	if rare and icons.is_empty() and _now - _iconed > 2.5 and _now - _cued.get(item, -99.0) > 8.0:
		_iconed = _now
		_cued[item] = _now
		icons.append({p = at + Vector3(0, 0.8, 0), id = item, team = team, t = 0.0})


## Someone has just got something from a new item.
func gift(e: Entity) -> void:
	mark(WAVE, e.pos, e.radius * 1.4 + 0.5, 0.7, World.GLOW[e.team])
	for i in 3:
		glyph(TWINKLE, e.position + _around(e.radius * 0.8, 0.4) + Vector3(0, 0.5, 0), 0.34, 0.9, Color("ffe27a"), 0.0, Vector3(0, 2.2, 0), 0.1 * i)


## Looks over everybody in sight once a frame: the one thing that stays with a unit (a flame on its back, a shield's
## rim or a thin ring at its feet, in this order), dust under a charge, and pieces that break off a building.
## Reads only what guests know too.
func _watch(delta: float) -> void:
	var w := get_parent() as World
	if w == null:
		return
	_beat -= delta
	var beat := _beat <= 0.0
	if beat:
		_beat = 0.14
		_burnt = _burning
		_burning = 0
	var glyphs := 0
	var rings := 0
	var g := _stay_glyphs.multimesh
	var m := _stay_marks.multimesh
	var lunch := [Run.count(0, "dig_in") > 0, Run.count(1, "dig_in") > 0]
	var paste := [Run.count(0, "dressing") > 0, Run.count(1, "dressing") > 0]
	var wheels := [Run.count(0, "gyro_treads") > 0, Run.count(1, "gyro_treads") > 0]
	var fresh := 0
	var fresh_at := Vector2.ZERO
	var many := 0
	var few := calm()
	for e in w.ents:
		if not e.seen or e.inside:
			continue
		if e.is_building:
			if e.progress >= 1.0 and e.hp < e.max_hp * 0.7:
				_crumble(e, beat)
			if beat and e.burn_t > 0.0:
				_alight(e)
			continue
		if beat and e.team == DB.ENEMY and not _met.has(e.id):
			_met[e.id] = true
			if e.moving and not e.is_worker():
				fresh += 1
				fresh_at += e.pos
		many += int(e.pos.distance_to(Sfx.listener) < Sfx.zoom * 0.8)
		var ring := Color.TRANSPARENT
		if e.burn_t > 0.0:
			pass
		elif e.shield > e.st.shield + 0.5:      # lights up where it holds a blow, else hardly there
			var felt := exp(-5.0 * maxf(0.0, w.time - e.last_hit))
			var see := maxf(0.22 * few, 0.75 * felt)
			if glyphs < STAYING and see > 0.1:
				g.set_instance_transform(glyphs, Transform3D(Basis(Vector3(e.radius * 0.8 + 0.3, 0, float(e.id % 7) / 7.0), Vector3.ZERO, Vector3(1e9, 0, BUBBLE)), e.position + Vector3(0, 0.7 if e.radius < 0.9 else 1.0, 0)))
				g.set_instance_color(glyphs, Color(1.0, 0.86, 0.45, see) if e.team == DB.PLAYER else Color(1.0, 0.35, 0.3, see))
				glyphs += 1
		elif w.time < e.marked_until:
			ring = Color(1.0, 0.16, 0.1, 0.7)
		elif w.time < e.rush_until:
			ring = Color(1.0, 0.25, 0.08, 0.45)
		elif e.drive_t > 0.0:
			ring = Color(1.0, 0.66, 0.2, 0.4)
		if ring.a > 0.0 and rings < STAYING:
			m.set_instance_transform(rings, Transform3D(Basis.from_scale(Vector3.ONE * (e.radius * 2.0 + 0.35)), Vector3(e.position.x, 0.07, e.position.z)))
			m.set_instance_color(rings, Color(ring, ring.a * (0.5 + 0.5 * few)))
			m.set_instance_custom_data(rings, Color(0, 1e9, AURA, 0))
			rings += 1
		if not beat:
			continue
		if e.burn_t > 0.0:
			_alight(e)
		if e.drive_t > 0.0 and _dice.randf() < 0.25 * few:      # froth over the brim
			puff(true, e.position + Vector3(_dice.randf_range(-0.2, 0.2), 1.7, 0), _around(1.2, 2.6), 0.07, 0.05, 0.5, Color("fff6dc"), 9.0, 0.1)
		if e.slow_t > 0.0 and e.moving and _dice.randf() < 0.5 * few:
			puff(true, e.position + Vector3(0, 0.1, 0), _around(1.6, 2.2), 0.14, 0.12, 0.5, Color("5a3d22"), 11.0, 0.3)
		if e.hp < e.max_hp - 1.0 and (paste[e.team] or lunch[e.team] and not e.moving) and _dice.randf() < 0.12 * few:      # it heals
			glyph(TWINKLE, e.position + _around(0.4, 0.2) + Vector3(0, 0.9, 0), 0.24, 0.8, Color("7dff8a"), 0.0, Vector3(0, 1.4, 0))
		if e.summon and _dice.randf() < 0.4 * few:
			puff(false, e.position + _around(0.4, 0.5), Vector3(0, 2.2, 0), 0.25, 0.05, 0.8, World.GLOW[e.team])
		if e.moving and not e.air:
			var heavy: bool = e.radius >= 0.9
			if heavy and wheels[e.team]:                    # Runaway Wheels
				flame(Vector3(e.position.x, 0.03, e.position.z) + _around(0.5, 0.0), 0.5, 0.85, 0.7, Color("ff7a1a"))
			if _dice.randf() < (0.6 if heavy else 0.13) * few:
				puff(true, Vector3(e.position.x, 0.15, e.position.z), _around(0.5, 0.7), 0.16, 0.75 if heavy else 0.42, 0.8, Color(_earth().lightened(0.25), 0.42))
	crowd = many
	_purse = minf(_purse + delta * (14.0 + 26.0 * few), 8.0)
	g.visible_instance_count = glyphs
	m.visible_instance_count = rings
	_stay_glyphs.visible = glyphs > 0
	_stay_marks.visible = rings > 0
	if beat:
		_arrivals(w, fresh, fresh_at)


## Small flames on the back, one after the other.
func _alight(e: Entity) -> void:
	_burning += 1
	if _dice.randf() > 16.0 / maxf(16.0, _burnt):        # a whole crowd on fire: they take turns
		return
	var yaw := _yaw(e)
	var back := Vector3(sin(yaw), 0, cos(yaw)) * e.radius * 0.5
	var at := e.position + back + _around(e.radius * 0.25, 0.0) + Vector3(0, e.height * _dice.randf_range(0.35, 0.6), 0)
	flame(at, 0.2 + e.radius * 0.14, 0.34 + e.radius * 0.24, 0.4, FIRE, Vector3(0, 0.5, 0))


## Six or more that come into sight together are an attack: the ground shakes and dust rises behind them.
func _arrivals(w: World, n: int, sum: Vector2) -> void:
	_fresh = _fresh.filter(func(x): return _now - x[0] < 1.6)
	if n > 0:
		_fresh.append([_now, n, sum])
	var all := 0
	var at := Vector2.ZERO
	for x in _fresh:
		all += x[1]
		at += x[2]
	if all < 6 or _now - _came < 25.0 or w.phase != World.Phase.PLAY:
		return
	_came = _now
	at /= all
	quake(at, 0.45)
	Sfx.at("war_shout", at)
	mark(WAVE, at, 7.0, 0.8, Color("ff4a24"))
	for e in w.near(at, 9.0, DB.ENEMY):
		if e.is_building or e.air:
			continue
		dust(e.pos, 0.9, Color("a58a66"), 4)
		if _dice.randf() < 0.4:
			e.jolt(Vector3(0, 0.9, 0))


## A building that is badly hurt sheds a beam now and then, and a lot of it at two thirds and one third.
func _crumble(e: Entity, beat: bool) -> void:
	var left := 2 if e.hp > e.max_hp * 0.4 else 1
	var top := e.position + Vector3(0, e.height * 0.9, 0)
	if _torn.get(e.id, 3) > left:
		_torn[e.id] = left
		bits.spray("beam", top, 2 + e.size, 2.4 + e.size * 0.5, 5.0, 0.7, 6.0)
		bits.spray("chip", top, 8, 4.0, 5.0, 1.3, 3.0)
		dust(e.pos, e.radius, Color("a8937c"), 8)
		for i in 4:
			puff(true, top + _around(e.radius * 0.6, 0.0), _around(1.0, 1.0), 0.5, 1.5, 1.1, Color(0.66, 0.58, 0.48, 0.6))
		quake(e.pos, 0.2)
	if beat and e.hp < e.max_hp * 0.5:
		var i := _dice.randi() % (2 if e.hp > e.max_hp * 0.25 else 4)
		var a := float(e.id * 7 % 13) + i * 1.9
		var s: float = 0.6 + 0.18 * e.size
		flame(e.position + Vector3(cos(a) * e.radius * 0.6, e.height * (0.75 - 0.12 * i), absf(sin(a)) * e.radius * 0.55 + 0.2), s, s * 1.7, 0.55, FIRE, Vector3(0, 0.3, 0))


func text(at: Vector3, s: String, col: Color) -> void:
	if enabled and texts.size() < 60:
		texts.append({p = at, s = s, col = col, t = 0.0})


func _process(delta: float) -> void:
	if enabled:
		_now += delta
		for m in _turn:
			m.material_override.set_shader_parameter(&"now", _now)
		bits.tick(_now)
		_flying = (get_parent() as World).projectiles.size() if get_parent() is World else 0
		_fly(delta)
		_watch(delta)
		if _slow_until > 0 and Time.get_ticks_msec() > _slow_until:
			_slow_until = 0
			Engine.time_scale = 1.0
		for i in range(icons.size() - 1, -1, -1):
			icons[i].t += delta
			if icons[i].t > 1.3:
				icons.remove_at(i)
		_glint_t -= delta
		if _glint_t <= 0:
			_glint_t = 0.3
			_glints()
	for i in range(live.size() - 1, -1, -1):
		var e: Dictionary = live[i]
		e.t += delta
		var k: float = e.t / e.life
		if k >= 1.0:
			live.remove_at(i)
			if e.kind == "light":
				_lit -= 1
			if e.kind == "tele":
				e.n.queue_free()
			else:
				e.n.visible = false
				_pool.get_or_add(e.kind, []).append(e.n)
			continue
		match e.kind:
			"light":
				e.n.light_energy = e.power * (1.0 - k) * (1.0 - k)
			"tele":
				e.n.set_instance_shader_parameter(&"fill", 0.12 + 0.4 * k)
	for i in range(texts.size() - 1, -1, -1):
		texts[i].t += delta
		if texts[i].t > 1.1:
			texts.remove_at(i)
