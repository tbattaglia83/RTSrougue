class_name LandLook
extends Node3D
## Turns a Land into something to see: hills, water, turf, rocks, trees, ruins. Only for show: it has
## its own random numbers, and nothing here may change the rules. LOOKS holds the style of each land.

const PAINT := preload("res://assets/world/paint.png")
const WALL := preload("res://assets/world/rock_wall.png")
const LEAVES := preload("res://assets/world/leaves.png")
const DETAIL := preload("res://assets/models/ground.png")
const EDGE := 16              # the ground goes on this far outside the map
const SIDE := World.SIZE + 2 * EDGE      # cells a side, with the land outside
const N := World.SIZE
const CHUNK := 32.0           # MultiMeshes are split into squares, so that those out of sight are skipped
const PATCH := 16.0           # size of one square of grass
const NEAR := 32.0            # grass closer to the camera than this is drawn in full

## sun: colour, then how strong. dir: degrees, x = height over the horizon. shade: colour of the light
## in the shadows. drift: what floats in the air. trees: for woods; border trees are the same.
const LOOKS := [
	{name = "Harrowfield",
		grass = [Color("34501f"), Color("54702a"), Color("8f8a3c")], dry = 0.5, tip = Color("a3b04c"), grass_tall = 1.0,
		dirt = [Color("5c4430"), Color("937553")], field = Color("8a6a38"), litter = Color("4d3d20"), sand = Color("a8905c"),
		rock = [Color("6f695f"), Color("a59c8a")], tint = Color("b9b0a4"), thing_tint = Color("cfc6b8"), cover = [Color("41591f"), Color("6d8430")], cover_k = 0.95,
		water = [Color("5c9a86"), Color("123c4e"), Color("e8f4ee")], water_sky = Color("a9c6dc"),
		sun = Color("ffdca6"), power = 3.3, dir = Vector2(-37, 252), shade = Color("8fa6d8"), shade_k = 0.5,
		cloud = [Color("c9bfb4"), Color("66738a")],
		trees = ["tree_a", "tree_b", "tree_c", "tree_d"], flowers = [Color("9a55b0"), Color("e0452c"), Color("f6efd8")], flower_k = 0.54,
		drift = "leaves", leaf_cover = 0.0},
	{name = "Stillwater", under = "pine_b",
		grass = [Color("9ba8b6"), Color("c2ccd6"), Color("808d9c")], dry = 0.55, tip = Color("eef4fa"), grass_tall = 0.75, turf = 0.32,
		dirt = [Color("6d6a6c"), Color("a5a7ad")], field = Color("8a8a90"), litter = Color("a8b6c2"), sand = Color("c4d4e0"),
		rock = [Color("5c6672"), Color("a3b0bc")], tint = Color("9fabb8"), cover = [Color("9aaec2"), Color("bccad8")], cover_k = 1.15, thing_tint = Color("c8ccd4"), thing_cover = 0.95, settle = 0.22, leaf_snow = Color("e4edf6"), roof_snow = 0.8,
		water = [Color("3f8296"), Color("0b2c42"), Color("dcecf4")], water_sky = Color("cfe4f4"), water_more = {ice = 0.25}, surface = {ice_on = 1.0},
		sun = Color("ffe6cc"), power = 2.6, dir = Vector2(-31, 250), shade = Color("9cb2de"), shade_k = 0.7,
		cloud = [Color("dfe6ee"), Color("7f93b0")], fog = {shadows = 0.24},
		trees = ["pine_a", "pine_b", "pine_a", "tree_d"], flowers = [Color("7fb0e0"), Color("c03a3a"), Color("dfeaf6")], flower_k = 0.2, leaf_cover = 0.9, top_trees = 0.4,
		drift = "snow"},
	{name = "Mirkmoor",
		grass = [Color("2f4029"), Color("46563a"), Color("6d6a3c")], dry = 0.7, tip = Color("869a58"), grass_tall = 1.25,
		dirt = [Color("3b3428"), Color("5f5742")], field = Color("4a4430"), litter = Color("35301f"), sand = Color("55543c"),
		rock = [Color("4c524c"), Color("7d8576")], tint = Color("8b9688"), cover = [Color("34481f"), Color("6c8a3c")], cover_k = 1.2, thing_tint = Color("b4b8a4"), thing_cover = 0.35,
		water = [Color("4c6a4a"), Color("14241f"), Color("a9c08a")], water_sky = Color("8fae9c"), surface = {shine = 0.8},
		sun = Color("c4e6c8"), power = 1.25, dir = Vector2(-35, 254), shade = Color("5f9aa6"), shade_k = 0.5,
		cloud = [Color("a9baa8"), Color("4a5f5c")], fog = {shadows = 0.4, mist = 0.28, mist_col = Color("8db5ac")},
		trees = ["dead_a", "tree_swamp", "dead_b", "dead_a"], flowers = [Color("6a86c8"), Color("d8d27a"), Color("c9e6d0")], flower_k = 0.42, leaf_cover = 0.0, reeds = true,
		drift = "wisps"},
	{name = "Cinder Pass", under = "shard_a",
		grass = [Color("4a3f3c"), Color("5f5049"), Color("7c5f48")], dry = 0.6, tip = Color("a8784c"), grass_tall = 0.7, turf = 0.35,
		dirt = [Color("3c3230"), Color("6d5850")], field = Color("4a3c36"), litter = Color("3a302c"), sand = Color("4c3c36"),
		rock = [Color("3a3236"), Color("6e6062")], tint = Color("82737a"), cover = [Color("4c4442"), Color("8c807a")], cover_k = 0.7, thing_tint = Color("c0b0a4"), thing_cover = 0.3,
		water = [Color("ff7a28"), Color("300a04"), Color("ffc860")], water_sky = Color("ff9a50"), water_more = {lava = 1.0, flow = Vector2(0.35, 0.2)}, surface = {cracks = 0.5, crack_glow = Color("ff5a18"), shore_glow = Color("ff4a10")},
		sun = Color("ffb47c"), power = 2.3, dir = Vector2(-33, 252), shade = Color("a07a94"), shade_k = 0.52,
		cloud = [Color("a88a80"), Color("4a3a42")], fog = {shadows = 0.42},
		trees = ["dead_c", "dead_d", "dead_c", "dead_d"], flowers = [Color("e0602a"), Color("f0a040"), Color("8a3a2a")], flower_k = 0.18, leaf_cover = 0.0, top_trees = 0.12,
		drift = "embers"},
	{name = "Tuskhold", under = "shard_a",
		grass = [Color("6e3a22"), Color("8f552e"), Color("b08444")], dry = 0.8, tip = Color("cfa65a"), grass_tall = 0.95, turf = 0.7,
		dirt = [Color("6e3424"), Color("a65c3a")], field = Color("7a4a2c"), litter = Color("5a3a22"), sand = Color("b87a4c"),
		rock = [Color("7a2e1c"), Color("cf6a3a")], tint = Color("d08058"), cover = [Color("8a5a2c"), Color("b88a48")], cover_k = 0.5, cliff = {strata = 0.75, band = Color("eeb07a")}, thing_tint = Color("d8c8b4"),
		water = [Color("a86a4a"), Color("3c1a18"), Color("e0b48c")], water_sky = Color("e8b48c"),
		sun = Color("ffcf98"), power = 3.2, dir = Vector2(-34, 250), shade = Color("a48cc0"), shade_k = 0.5,
		cloud = [Color("cba88c"), Color("6c5264")], fog = {shadows = 0.3},
		trees = ["dead_d", "dead_c", "tree_c", "dead_d"], flowers = [Color("c8382a"), Color("e8a83a"), Color("efe0b8")], flower_k = 0.35, leaf_cover = 0.0, top_trees = 0.1,
		drift = "ash"},
	{name = "The Walking Stronghold", under = "spire",
		grass = [Color("454a4c"), Color("5b605f"), Color("74746c")], dry = 0.6, tip = Color("8a969c"), grass_tall = 0.8, turf = 0.4,
		dirt = [Color("3c3a3a"), Color("625e5a")], field = Color("40444c"), litter = Color("2c2e34"), sand = Color("565b64"),
		rock = [Color("15161d"), Color("747a8c")], tint = Color("5c606e"), cover = [Color("3a424a"), Color("5a656c")], cover_k = 0.5, thing_tint = Color("c4c8d4"),
		water = [Color("ff7a28"), Color("300a04"), Color("ffc860")], water_sky = Color("ff9a50"), surface = {cracks = 0.5, crack_glow = Color("2a6ad8"), shine = 0.9}, storm = true,
		sun = Color("ccd4ee"), power = 3.4, dir = Vector2(-34, 250), shade = Color("8490b4"), shade_k = 0.8,
		cloud = [Color("6c7488"), Color("262a38")], fog = {shadows = 0.5},
		trees = ["dead_c", "dead_d", "dead_c", "dead_d"], flowers = [Color("5a78b8"), Color("8a94a8"), Color("c0c8d8")], flower_k = 0.15, leaf_cover = 0.0, top_trees = 0.1,
		drift = "rain"},
]

static var _mats := {}

var w: World
var land: Land
var look: Dictionary
var heights := PackedFloat32Array()      # two values per cell a side
var rise := PackedFloat32Array()         # per cell: how far inside raised land, smooth; 0.5 = its edge
var rise2 := PackedFloat32Array()        # the same for the second level
var wet := PackedFloat32Array()          # and for water
var behind := PackedFloat32Array()       # per cell: how deep the raised land goes on to the north
var veil := PackedByteArray()            # trees that thin out, because somebody stands behind them
var trees_at := PackedByteArray()        # 1 where a tree one can chop stands
var ground: ShaderMaterial
var press := PackedByteArray()
var life: LandLife
var under_cloud: Array = []    # [node, area]: hidden until somebody has been near, see LandLife._uncover
var _rng := RandomNumberGenerator.new()
var _props := {}               # [model, chunk] -> transforms
var _taken := {}               # coarse cell -> places of trees and rocks, to keep them apart
var _tex := {}
var _kinds := FastNoiseLite.new()


static func style(stage: int) -> Dictionary:
	return LOOKS[clampi(stage - 1, 0, LOOKS.size() - 1)]


## Is this one of the models made by tools/make_world.py that needs the materials of the land?
static func owns(model: String) -> bool:
	return model.begins_with("tree_") or model.begins_with("pine_") or model.begins_with("dead_") or model == "gold_mine" or model == "bush"


## The model to use for a tree one can chop: four per land.
static func tree(stage: int, i: int) -> String:
	var l: Array = style(stage).trees
	return l[posmod(i, l.size())]


## kind: "leaf", "rock" (tinted, mossy) or "thing".
static func material(stage: int, kind: String) -> ShaderMaterial:
	var key := [style(stage).name, kind]
	if _mats.has(key):
		return _mats[key]
	var s := style(stage)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/land_leaf.gdshader") if kind == "leaf" else preload("res://shaders/land_solid.gdshader")
	m.set_shader_parameter(&"detail_tex", DETAIL)
	if kind == "leaf":
		m.set_shader_parameter(&"leaf_tex", LEAVES)
		m.set_shader_parameter(&"cover", s.leaf_cover)
		m.set_shader_parameter(&"cover_col", s.get("leaf_snow", s.cover[1]))
		m.set_shader_parameter(&"tint", s.get("leaf_tint", Color.WHITE))
	else:
		m.set_shader_parameter(&"paint_tex", PAINT)
		m.set_shader_parameter(&"cover_a", s.cover[0])
		m.set_shader_parameter(&"cover_b", s.cover[1])
		if kind == "rock":
			m.set_shader_parameter(&"tint", s.tint)
			m.set_shader_parameter(&"stone", 0.8)
			m.set_shader_parameter(&"cover", s.cover_k)
		else:
			m.set_shader_parameter(&"cover", s.get("thing_cover", 0.0))
			m.set_shader_parameter(&"settle", s.get("settle", 0.0))
			m.set_shader_parameter(&"tint", s.get("thing_tint", Color.WHITE))
	_mats[key] = m
	return m


static func kind_of(model: String) -> String:
	for p in ["tree_", "pine_", "bush", "dead_", "reeds_", "old_tree"]:
		if model.begins_with(p):
			return "leaf"
	for p in ["cliff_", "boulder_", "pebbles", "menhir_", "trilithon", "shard_", "spire"]:
		if model.begins_with(p):
			return "rock"
	return "thing"


func build(world: World, land_: Land) -> void:
	w = world
	land = land_
	look = style(w.stage_no)
	Look.weather(look.get("roof_snow", 0.0))
	_rng.seed = hash([look.name, w.map_seed])
	_kinds.seed = w.map_seed & 0xffff
	_kinds.frequency = 0.05
	_heights()
	_textures()
	_ground()
	_water()
	_cliffs()
	_woods()
	_landmarks()
	_scatter()
	_flush()
	_grass()
	life = LandLife.new()
	add_child(life)
	life.setup(self)


# -------------------------------------------------------------------- heights
func height(p: Vector2) -> float:
	return _read(heights, SIDE * 2, (p + Vector2(EDGE, EDGE)) * 2.0 - Vector2(0.5, 0.5))


## Smooth value of one of the maps with one number per cell.
func _field(f: PackedFloat32Array, p: Vector2) -> float:
	return _read(f, SIDE, p + Vector2(EDGE - 0.5, EDGE - 0.5))


static func _read(f: PackedFloat32Array, side: int, at: Vector2) -> float:
	var q := at.clamp(Vector2.ZERO, Vector2(side - 1.01, side - 1.01))
	var x := int(q.x)
	var y := int(q.y)
	var k := q - Vector2(x, y)
	var i := y * side + x
	return lerpf(lerpf(f[i], f[i + 1], k.x), lerpf(f[i + side], f[i + side + 1], k.x), k.y)


## Rounds off the corners of the cells.
static func _soften(f: PackedFloat32Array, times := 2) -> PackedFloat32Array:
	for t in times:
		for step: int in [1, SIDE]:
			var g := f.duplicate()
			for i in range(SIDE, SIDE * SIDE - SIDE):
				var v := f[i - step] + f[i + step]
				if v != 0.0 or f[i] != 0.0:
					g[i] = v * 0.25 + f[i] * 0.5
			f = g
	return f


static func _finer(f: PackedFloat32Array) -> PackedFloat32Array:
	var img := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, f.to_byte_array())
	img.resize(SIDE * 2, SIDE * 2, Image.INTERPOLATE_CUBIC)
	return img.get_data().to_float32_array()


## Ground a walker can touch lies at 0. Raised land and water are only inside blocked cells. Seen from
## the camera nothing on open ground may hide behind raised land, so its north side is a slope.
func _heights() -> void:
	var under := {}            # cells below a bridge: open to walk, but the river goes on
	for b in land.bridges:
		for c in w._disc(b.p, 6.0):
			var v: Vector2 = (Vector2(c) + Vector2(0.5, 0.5) - b.p).rotated(-b.a)
			if absf(v.x) < land.river_w + 1.2 and absf(v.y) < 3.6 and land.river_d[c.y * N + c.x] < land.river_w + 0.2:
				under[c.y * N + c.x] = true
	var all := SIDE * SIDE
	var high := PackedFloat32Array()
	var deep := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var tops2 := PackedFloat32Array()
	high.resize(all)
	deep.resize(all)
	tops.resize(all)
	tops2.resize(all)
	wet.resize(all)
	behind.resize(all)
	for y in SIDE:
		for x in SIDE:
			var i := y * SIDE + x
			var at := clampi(y - EDGE, 0, N - 1) * N + clampi(x - EDGE, 0, N - 1)
			var k := land.kind[at]
			if k == Land.WATER or under.has(at):
				wet[i] = 1.0
			elif k == Land.CLIFF or k == Land.WOOD:
				high[i] = 1.0
				behind[i] = 1.0 + (behind[i - SIDE] if y > 0 else 9.0)
	# how far in from the edge, to find the middle of the big ones
	var d := PackedFloat32Array()
	d.resize(all)
	for i in all:
		d[i] = 40.0 * high[i]
	for i in range(SIDE + 1, all - SIDE - 1):
		if d[i] > 0.0:
			d[i] = minf(d[i], minf(minf(d[i - 1], d[i - SIDE]) + 1.0, minf(d[i - SIDE - 1], d[i - SIDE + 1]) + 1.414))
	for i in range(all - SIDE - 2, SIDE, -1):
		if d[i] > 0.0:
			d[i] = minf(d[i], minf(minf(d[i + 1], d[i + SIDE]) + 1.0, minf(d[i + SIDE - 1], d[i + SIDE + 1]) + 1.414))
	var lumps := FastNoiseLite.new()
	lumps.seed = w.map_seed & 0xffff
	lumps.frequency = 0.07
	for i in all:
		if high[i] == 0.0:
			continue
		var x := i % SIDE
		var y := i / SIDE
		var n := lumps.get_noise_2d(x, y)
		var wood := land.kind[clampi(y - EDGE, 0, N - 1) * N + clampi(x - EDGE, 0, N - 1)] == Land.WOOD
		tops[i] = minf((2.9 if wood else 3.4) + 0.6 * n, behind[i] * 1.3)
		if d[i] > 3.6 + n:
			deep[i] = 1.0
			tops2[i] = clampf(behind[i] * 1.3 - 1.0 - tops[i], 0.0, 1.9 if wood else 2.8)
	rise = _soften(high)
	rise2 = _soften(deep)
	wet = _soften(wet)
	tops = _soften(tops)
	tops2 = _soften(tops2)
	for i in all:
		if rise[i] > 0.02:
			tops[i] /= rise[i]          # the average of the raised cells only
		if rise2[i] > 0.02:
			tops2[i] /= rise2[i]
		if high[i] == 0.0:
			rise[i] = minf(rise[i], 0.54)      # open ground stays open
	var f1 := _finer(rise)
	var f2 := _finer(rise2)
	var fw := _finer(wet)
	var t1 := _finer(tops)
	var t2 := _finer(tops2)
	heights.resize(all * 4)
	for i in all * 4:
		if f1[i] > 0.6:
			heights[i] = smoothstep(0.6, 0.88, f1[i]) * t1[i] + (smoothstep(0.6, 0.88, f2[i]) * t2[i] if f2[i] > 0.6 else 0.0)
		elif fw[i] > 0.42:
			heights[i] = -2.1 * smoothstep(0.42, 0.95, fw[i])


func _textures() -> void:
	veil.resize(N * N)
	trees_at.resize(N * N)
	_tex.height = ImageTexture.create_from_image(Image.create_from_data(SIDE * 2, SIDE * 2, false, Image.FORMAT_RF, heights.to_byte_array()))
	var a := PackedByteArray()
	var b := PackedByteArray()
	a.resize(N * N * 4)
	b.resize(N * N * 4)
	var burnt: Array = land.sites.filter(func(s): return s.k in ["village", "mill"])
	var halls: Array = w.ents.filter(func(e): return e.team == DB.ENEMY and e.is_building)
	for y in N:
		for x in N:
			var i := y * N + x
			var p := Vector2(x + 0.5, y + 0.5)
			var k := land.kind[i]
			var road := clampf(1.0 - (land.road_d[i] - 0.5) / 2.6, 0.0, 1.0)
			var shore := clampf(1.0 - (land.river_d[i] - land.river_w + 0.2) / 1.7, 0.0, 1.0)
			for l in land.lakes:
				shore = maxf(shore, clampf(1.0 - (p.distance_to(l.p) - l.r * 1.15) / 2.0, 0.0, 1.0))
			var fire := 0.0
			for s in burnt:
				fire = maxf(fire, clampf(1.25 - p.distance_to(s.p) / s.r, 0.0, 0.85))
			var turf := 0.62
			var woods := 0.0
			match k:
				Land.WOOD:
					woods = 1.0
					turf = 0.5
				Land.CLIFF:
					turf = 0.75
				Land.WATER:
					turf = 0.0
				Land.THING:
					turf = 0.12
			var edge := _field(rise, p)
			if edge > 0.42 and edge < 0.66:
				turf *= 0.15          # the rock face
			var from_base := p.distance_to(World.START)
			var worn := 0.8 * (1.0 - smoothstep(4.0, 11.5, from_base))
			turf *= look.get("turf", 1.0) * (0.5 + 0.5 * smoothstep(8.0, 19.0, from_base))
			a[i * 4] = int(road * 255)
			a[i * 4 + 2] = int(fire * 255)
			a[i * 4 + 3] = int(woods * 255)
			b[i * 4] = int(shore * 255)
			b[i * 4 + 1] = int(turf * 255)
			b[i * 4 + 3] = int(worn * 255)
	for l in land.ice:
		for c in w._disc(l.p, l.r * 1.5):
			a[(c.y * N + c.x) * 4 + 1] = int(255 * clampf(land.ice_at(Vector2(c) + Vector2(0.5, 0.5), l) * 0.5 + 0.5, 0.0, 1.0))
			b[(c.y * N + c.x) * 4 + 1] = int(b[(c.y * N + c.x) * 4 + 1] * clampf(-land.ice_at(Vector2(c) + Vector2(0.5, 0.5), l), 0.0, 1.0))
	for f in land.fields:
		for c in w._disc(f.p, f.half.length() + 1.0):
			var v: Vector2 = (Vector2(c) + Vector2(0.5, 0.5) - f.p).rotated(-f.a)
			var i: int = c.y * N + c.x
			a[i * 4 + 1] = int(255 * clampf(minf(f.half.x - absf(v.x), f.half.y - absf(v.y)) + 0.5, 0.0, 1.0))
			b[i * 4 + 2] = int(fposmod(f.a, PI) / PI * 255)
	for e in halls:
		for c in w._disc(e.pos, {heart = 13.0, great_hall = 13.0, spawner = 7.0, war_tent = 7.0}.get(e.type, 2.5)):
			b[(c.y * N + c.x) * 4 + 1] = 0
	for n in w.nodes:
		if n.kind == "wood":
			trees_at[int(n.pos.y) * N + int(n.pos.x)] = 1
			# leaves and moss under the trees, short grass
			for c in w._disc(n.pos, 1.5):
				a[(c.y * N + c.x) * 4 + 3] = 255
				b[(c.y * N + c.x) * 4 + 1] = mini(b[(c.y * N + c.x) * 4 + 1], 110)
			continue
		for c in w._disc(n.pos, 3.4) + w._disc(n.door(), 2.2):
			b[(c.y * N + c.x) * 4 + 3] = maxi(b[(c.y * N + c.x) * 4 + 3], 190)
	for br in land.bridges:
		for c in w._disc(br.p, 7.0):
			var v: Vector2 = (Vector2(c) + Vector2(0.5, 0.5) - br.p).rotated(-br.a)
			if absf(v.x) < 6.0 and absf(v.y) < 3.5:
				b[(c.y * N + c.x) * 4 + 1] = 0
	_tex.a = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, a))
	_tex.b = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, b))
	press.resize(N * N)
	_tex.veil = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_R8, veil))
	material(w.stage_no, "leaf").set_shader_parameter(&"veil_tex", _tex.veil)
	_tex.press = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_R8, press))


## Gives a material what land.gdshaderinc needs.
func _dress(m: ShaderMaterial) -> ShaderMaterial:
	var s := {detail_tex = DETAIL, height_tex = _tex.height, splat_a = _tex.a, splat_b = _tex.b, press_tex = _tex.press, paint_tex = PAINT,
		grass_a = look.grass[0], grass_b = look.grass[1], grass_dry = look.grass[2], dry = look.dry}
	for k in s:
		m.set_shader_parameter(k, s[k])
	return m


# --------------------------------------------------------------------- ground
func _ground() -> void:
	ground = ShaderMaterial.new()
	ground.shader = preload("res://shaders/land_ground.gdshader")
	_dress(ground)
	var s := {dirt_a = look.dirt[0], dirt_b = look.dirt[1], field_col = look.field, litter = look.litter, sand = look.sand, rock_a = look.rock[0], rock_b = look.rock[1]}
	s.merge(look.get("surface", {}))
	for k in s:
		ground.set_shader_parameter(k, s[k])
	w.ground_mat = ground
	w._update_creep()
	# squares of CHUNK: a fine one for hills and banks, two triangles where all is flat, and a coarse
	# one, a bit lower, that throws the shadow of the hills
	var plane := func(cuts: int) -> PlaneMesh:
		var pm := PlaneMesh.new()
		pm.size = Vector2(CHUNK, CHUNK)
		pm.subdivide_width = cuts
		pm.subdivide_depth = cuts
		return pm
	var fine: PlaneMesh = plane.call(37)
	var rough: PlaneMesh = plane.call(15)
	var flat: PlaneMesh = plane.call(0)
	var dark := ground.duplicate() as ShaderMaterial
	dark.set_shader_parameter(&"sink", 0.3)
	var step := int(CHUNK) * 2
	for x in SIDE / int(CHUNK):
		for y in SIDE / int(CHUNK):
			var lo := 0.0
			var hi := 0.0
			for yy in range(y * step, mini(y * step + step + 1, SIDE * 2)):
				for xx in range(x * step, mini(x * step + step + 1, SIDE * 2)):
					lo = minf(lo, heights[yy * SIDE * 2 + xx])
					hi = maxf(hi, heights[yy * SIDE * 2 + xx])
			for shadow in [false, true]:
				if shadow and hi < 0.6:
					continue
				var m := MeshInstance3D.new()
				m.mesh = rough if shadow else fine if hi > 0.0 or lo < 0.0 else flat
				m.material_override = dark if shadow else ground
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.position = Vector3((x + 0.5) * CHUNK - EDGE, 0, (y + 0.5) * CHUNK - EDGE)
				m.custom_aabb = AABB(Vector3(-CHUNK * 0.5, -2.5, -CHUNK * 0.5), Vector3(CHUNK, 12.0, CHUNK))
				add_child(m)


func _water() -> void:
	if land.river.is_empty() and land.lakes.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/land_water.gdshader")
	_dress(mat)
	var s := {shallow = look.water[0], deep = look.water[1], foam = look.water[2], sky = look.water_sky}
	s.merge(look.get("water_more", {}))
	for k in s:
		mat.set_shader_parameter(k, s[k])
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SIDE, SIDE)
	m.mesh = pm
	m.material_override = mat
	m.position = Vector3(64, -0.62, 64)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


# ------------------------------------------------------------- rocks and trees
func _pick(list: Array) -> String:
	return list[_rng.randi() % list.size()]


## Trees of a kind keep together; the third, the bright one, is rare.
func _tree(p: Vector2) -> String:
	var l: Array = look.trees
	if l.size() > 2 and _rng.randf() < 0.07:
		return l[2]
	var n := _kinds.get_noise_2dv(p) + _rng.randf_range(-0.25, 0.25)
	return l[0] if n > 0.08 else l[3 % l.size()] if n < -0.12 else l[1 % l.size()]


## a: angle around the upright axis; the front of a model is +Z.
func _prop(model: String, p: Vector2, s: float, a := INF, y := INF, tall := 1.0, tilt := 0.0) -> void:
	var b := Basis(Vector3.UP, _rng.randf() * TAU if a == INF else a)
	if tilt > 0.0:
		b = Basis(Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized(), tilt) * b
	b = b * Basis.from_scale(Vector3(s, s * tall, s))
	_props.get_or_add([model, Vector2i((p / CHUNK).floor())], []).append(Transform3D(b, Vector3(p.x, height(p) if y == INF else y, p.y)))


## True, and takes the place, if nothing else stands within r.
func _free(p: Vector2, r: float) -> bool:
	var c := Vector2i((p / 4.0).floor())
	for x in range(-1, 2):
		for y in range(-1, 2):
			for q in _taken.get(c + Vector2i(x, y), []):
				if p.distance_to(q) < r:
					return false
	_taken.get_or_add(c, []).append(p)
	return true


func _kind(x: int, y: int) -> int:
	return land.kind[clampi(y, 0, N - 1) * N + clampi(x, 0, N - 1)]


func _shut(k: int) -> bool:
	return k == Land.CLIFF or k == Land.WOOD


## The rock face round all raised land, made in one piece: its foot follows the smooth edge, its top
## leans inwards and ends in turf. The relief is that of the sculpted wall in rock_wall.png.
func _cliffs() -> void:
	var lumps := FastNoiseLite.new()
	lumps.seed = w.map_seed & 0xffff
	lumps.frequency = 0.16
	var depth: Image = preload("res://assets/world/rock_depth.png").get_image()
	if depth.is_compressed():
		depth.decompress()
	var parts := {}
	for level in 2:
		var f := rise if level == 0 else rise2
		for line in _edges(f):
			_wall(parts, f, line, lumps, depth, level)
	var mat := _dress(ShaderMaterial.new())
	mat.shader = preload("res://shaders/land_cliff.gdshader")
	var set_ := {wall_tex = WALL, rock_a = look.rock[0], rock_b = look.rock[1], cover_a = look.cover[0], cover_b = look.cover[1], cover = look.cover_k, tip = look.tip}
	set_.merge(look.get("cliff", {}), true)
	for k in set_:
		mat.set_shader_parameter(k, set_[k])
	for key in parts:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = parts[key][0]
		arr[Mesh.ARRAY_NORMAL] = parts[key][1]
		arr[Mesh.ARRAY_TEX_UV] = parts[key][2]
		arr[Mesh.ARRAY_COLOR] = parts[key][3]
		arr[Mesh.ARRAY_INDEX] = parts[key][4]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = mat
		add_child(m)
		_cover(m, Rect2(Vector2(key) * CHUNK, Vector2(CHUNK, CHUNK)))
	# a few loose blocks at the foot, and trees and boulders on the bare tops
	for y in range(-6, N + 6):
		for x in range(-6, N + 6):
			if not _shut(_kind(x, y)):
				continue
			var p := Vector2(x + _rng.randf(), y + _rng.randf())
			var e := _field(rise, p)
			if e > 0.5 and e < 0.62 and _rng.randf() < 0.22 and _slope(rise, p).y < 0.3:
				_prop(_pick(["boulder_a", "boulder_b"]), p, _rng.randf_range(0.35, 0.8), INF, -0.15)
			elif e > 0.85 and _kind(x, y) == Land.CLIFF:
				if _rng.randf() < look.get("top_trees", 0.3) * 0.5:
					_top_tree(p)
				elif _rng.randf() < 0.05 and _free(p, 2.2):
					_prop(_pick(["boulder_a", "boulder_b"]), p, _rng.randf_range(0.4, 0.8), INF, height(p) - 0.2)


const SQUARES := [[], [[3, 0]], [[0, 1]], [[3, 1]], [[1, 2]], [[3, 0], [1, 2]], [[0, 2]], [[3, 2]], [[2, 3]], [[2, 0]], [[0, 1], [2, 3]], [[2, 1]], [[1, 3]], [[1, 0]], [[0, 3]], []]
const ROWS := 5
const STEP := 0.6             # distance between two columns of the rock face
const WALL_WIDE := 8.0        # units that rock_wall.png covers


static func _cross(a: float, b: float) -> float:
	return clampf((0.5 - a) / (b - a), 0.02, 0.98) if absf(b - a) > 0.0001 else 0.5


## The lines along which raised land begins, with a point every STEP.
func _edges(f: PackedFloat32Array) -> Array:
	var next := {}
	var at := {}
	var ends := {}
	for y in range(8, SIDE - 9):
		for x in range(8, SIDE - 9):
			var i := y * SIDE + x
			var v0 := f[i]
			var v1 := f[i + 1]
			var v2 := f[i + SIDE + 1]
			var v3 := f[i + SIDE]
			var k := int(v0 > 0.5) + int(v1 > 0.5) * 2 + int(v2 > 0.5) * 4 + int(v3 > 0.5) * 8
			if k == 0 or k == 15:
				continue
			# where the edge crosses the sides of this square: top, right, bottom, left
			var cut := [i * 2, (i + 1) * 2 + 1, (i + SIDE) * 2, i * 2 + 1]
			var o := Vector2(x + 0.5 - EDGE, y + 0.5 - EDGE)
			var p := [o + Vector2(_cross(v0, v1), 0), o + Vector2(1, _cross(v1, v2)), o + Vector2(_cross(v3, v2), 1), o + Vector2(0, _cross(v0, v3))]
			for pair in SQUARES[k]:
				next[cut[pair[0]]] = cut[pair[1]]
				ends[cut[pair[1]]] = true
				at[cut[pair[0]]] = p[pair[0]]
				at[cut[pair[1]]] = p[pair[1]]
	var starts: Array = next.keys().filter(func(c): return not ends.has(c))
	var out := []
	for from in starts + next.keys():
		if not next.has(from):
			continue
		var line := PackedVector2Array([at[from]])
		var c: int = from
		while next.has(c):
			var to: int = next[c]
			next.erase(c)
			line.append(at[to])
			c = to
		var long := 0.0
		for i in line.size() - 1:
			long += line[i].distance_to(line[i + 1])
		var n := maxi(2, roundi(long / STEP))
		var even := PackedVector2Array([line[0]])
		var gone := 0.0
		for i in line.size() - 1:
			var d := line[i].distance_to(line[i + 1])
			while even.size() < n and gone + d >= even.size() * long / n:
				even.append(line[i].lerp(line[i + 1], (even.size() * long / n - gone) / d))
			gone += d
		even.append(line[-1])
		out.append(even)
	return out


## Which way it goes up, per cell.
func _slope(f: PackedFloat32Array, p: Vector2) -> Vector2:
	return Vector2(_field(f, p + Vector2(0.6, 0)) - _field(f, p - Vector2(0.6, 0)), _field(f, p + Vector2(0, 0.6)) - _field(f, p - Vector2(0, 0.6)))


## One rock face along a line. Every point of the line gets a column from the foot to the turf.
func _wall(parts: Dictionary, f: PackedFloat32Array, line: PackedVector2Array, lumps: FastNoiseLite, depth: Image, level: int) -> void:
	var n := line.size()
	var closed := line[0].distance_to(line[-1]) < 0.01
	var tiles := maxf(1.0, roundf(n * STEP / WALL_WIDE)) if closed else n * STEP / WALL_WIDE
	var cols: Array = []
	var ins: Array = []
	for i in n:
		var p := line[i]
		var into := _slope(f, p).normalized()
		ins.append(into)
		var col := PackedVector3Array()
		cols.append(col)
		if into.y > 0.8:
			continue           # looks away from the camera
		var top := height(p + into * 1.5)
		var foot := height(p - into * 0.7) - 0.15 if level == 1 else -0.15
		if top - foot < 0.45:
			continue
		var u := fposmod(float(i) / (n - 1) * tiles, 1.0)
		var big := lumps.get_noise_2dv(p)
		top += (0.12 + 0.35 * big) * minf(1.0, (top - foot) * 0.4)
		# faces to the side lean back, so that they are seen from above
		var lean := (0.45 + 0.75 * absf(into.x)) * minf(1.0, (top - foot) / 2.5)
		for k in ROWS:
			var t := float(k) / (ROWS - 1)
			var stick := (depth.get_pixel(int(u * 63.9), int((1.0 - t) * 31.9)).r - 0.5) * 0.42 + big * 0.35
			var q := p + into * (0.1 + lean * t - stick * (1.0 - 0.4 * t))
			col.append(Vector3(q.x, lerpf(foot, top, t), q.y))
		var q := p + into * (lean + 0.75)
		col.append(Vector3(q.x, maxf(height(q) + 0.05, minf(top, height(q) + 0.5) - 0.2), q.y))
		cols[i] = col
	for i in n - 1:
		if cols[i].is_empty() or cols[i + 1].is_empty():
			continue
		var key := Vector2i((line[i] / CHUNK).floor())
		if not parts.has(key):
			parts[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
		var part: Array = parts[key]
		var first: int = part[0].size()
		for j in [i, i + 1]:
			var c: PackedVector3Array = cols[j]
			var l: PackedVector3Array = cols[maxi(j - 1, 0)]
			var r: PackedVector3Array = cols[mini(j + 1, n - 1)]
			if l.is_empty():
				l = c
			if r.is_empty():
				r = c
			for k in ROWS + 1:
				part[0].append(c[k])
				part[1].append((r[k] - l[k]).cross(c[mini(k + 1, ROWS)] - c[maxi(k - 1, 0)]).normalized())
				part[2].append(Vector2(float(j) / (n - 1) * tiles, float(k) / (ROWS - 1) if k < ROWS else 1.3))
				part[3].append(Color.BLACK)
		for k in ROWS:
			var a := first + k
			var b := a + ROWS + 1
			part[4].append_array(PackedInt32Array([a, b + 1, b, a, a + 1, b + 1]))
		# blades of grass that hang over the rim
		if look.cover_k <= 0.0 or look.get("bald", false):
			continue
		var out := Vector3(-ins[i].x, 0, -ins[i].y)
		for g in 2:
			var o: Vector3 = cols[i][ROWS - 1].lerp(cols[i + 1][ROWS - 1], _rng.randf()) - out * 0.12 + Vector3(0, 0.05, 0)
			var side := out.cross(Vector3.UP).rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * 0.1
			var s := _rng.randf_range(0.7, 1.3)
			first = part[0].size()
			part[0].append_array(PackedVector3Array([o - side, o + side, o + (out * 0.28 + Vector3(0, 0.1, 0)) * s - side * 0.8, o + (out * 0.28 + Vector3(0, 0.1, 0)) * s + side * 0.8, o + (out * 0.42 - Vector3(0, 0.3, 0)) * s]))
			for q in 5:
				part[1].append(out)
				part[2].append(Vector2.ZERO)
				part[3].append(Color(1, [0.0, 0.0, 0.6, 0.6, 1.0][q], 0))
			part[4].append_array(PackedInt32Array([first, first + 1, first + 3, first, first + 3, first + 2, first + 2, first + 3, first + 4]))


## A tree on raised land, never so tall that it hides who stands behind the hill.
func _top_tree(p: Vector2) -> void:
	var deep := _read(behind, SIDE, p + Vector2(EDGE - 0.5, EDGE - 0.5))
	var most := (deep * 1.48 + 1.1 - height(p)) / 5.6
	if most < 0.42:
		if _rng.randf() < 0.5 and _free(p, 1.2):
			_prop(look.get("under", "bush"), p, _rng.randf_range(0.6, 0.9))
	elif _free(p, 1.75):
		_prop(_tree(p), p, minf(most, _rng.randf_range(0.8, 1.1)), INF, height(p) - 0.08, _rng.randf_range(0.9, 1.1))


func _open_near(c: Vector2i, r: int) -> bool:
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			if not _shut(_kind(c.x + dx, c.y + dy)):
				return true
	return false


func _woods() -> void:
	for y in range(-6, N + 6):
		for x in range(-6, N + 6):
			if _kind(x, y) == Land.WOOD:
				var p := Vector2(x + _rng.randf(), y + _rng.randf())
				if _field(rise, p) > 0.76:
					_top_tree(p)


func _landmarks() -> void:
	for t in land.things:
		if t.m == "windmill":
			var n: Node3D = Models.scene("windmill").instantiate()
			for m: MeshInstance3D in Models.meshes(n):
				m.material_override = material(w.stage_no, "thing")
			n.position = Vector3(t.p.x, 0, t.p.y)
			n.rotation.y = t.a
			add_child(n)
			n.set_meta(&"sails", n.find_child("Sails", true, false))
			_tex.mill = n
		else:
			_prop(t.m, t.p, t.s, t.a, 0.0)
	for b in land.bridges:
		_prop("bridge", b.p, 1.0, -b.a, 0.0)


## Small things that nobody has to walk around.
func _scatter() -> void:
	for i in 260:
		var p := Vector2(_rng.randf_range(4, N - 4), _rng.randf_range(4, N - 4))
		var k := land.at(p)
		if k == Land.OPEN and p.distance_to(World.START) > 7.0 and _clear(p):
			_prop("pebbles", p, _rng.randf_range(0.6, 1.2), INF, -0.02)
	# stones and driftwood along the banks
	for i in range(3, land.river.size() - 3, 2):
		var out := (land.river[i + 1] - land.river[i - 1]).orthogonal().normalized() * (1 if _rng.randf() < 0.5 else -1)
		var p := land.river[i] + out * (land.river_w - _rng.randf_range(0.1, 0.5))
		if land.at(p) == Land.WATER and not land.bridges.any(func(b): return b.p.distance_to(p) < 5.5):
			_prop(_pick(["boulder_a", "boulder_b", "pebbles"]), p, _rng.randf_range(0.35, 0.65), INF, height(p) * 0.4 - 0.2)
	if look.get("reeds", false):
		for y in N:
			for x in N:
				if land.kind[y * N + x] == Land.WATER and _rng.randf() < 0.4:
					var p := Vector2(x + _rng.randf(), y + _rng.randf())
					if height(p) > -0.85 and not land.bridges.any(func(b): return b.p.distance_to(p) < 4.5):
						_prop("reeds_a", p, _rng.randf_range(0.8, 1.3), INF, -0.55)
	for i in 400:
		var p := Vector2(_rng.randf_range(6, N - 6), _rng.randf_range(6, N - 6))
		var c := Vector2i(p)
		if land.at(p) == Land.WOOD and _open_near(c, 3) and _field(rise, p) > 0.85 and _free(p, 1.3):
			_prop(_pick(["fallen_log", "tree_stump", "tree_stump"]), p, _rng.randf_range(0.8, 1.1))
	# where the horde lives
	for e: Entity in w.ents:
		if e.team == DB.ENEMY and e.is_building:
			for i in {heart = 12, great_hall = 12, spawner = 6, war_tent = 6}.get(e.type, 1):
				var p := e.pos + Vector2.from_angle(_rng.randf() * TAU) * (e.radius + _rng.randf_range(0.8, 1.5 + e.radius * 1.7))
				if not w.solid(p) and _clear(p):
					_prop("bones", p, _rng.randf_range(0.7, 1.2), INF, 0.0)


func _clear(p: Vector2) -> bool:
	return not w.chests.any(func(c): return c.pos.distance_to(p) < 2.2) and not w.nodes.any(func(n): return n.pos.distance_to(p) < n.radius + 1.2)


func _cover(n: Node3D, area: Rect2) -> void:
	n.visible = false
	under_cloud.append([n, area.grow(5.0)])


## Draws everything collected by _prop: trees of one kind as MultiMeshes, stones and buildings of one
## square melted into one mesh, and one simple mesh per square that throws the shadows of its trees.
func _flush() -> void:
	var melted := {}           # [material, throws a shadow, square] -> SurfaceTool
	for key in _props:
		var list: Array = _props[key]
		var node := Models.scene(key[0]).instantiate()
		var body: Mesh = node.find_child("Body", true, false).mesh
		var plain: MeshInstance3D = node.find_child("Shadow", true, false)     # a simpler shape that throws the shadow
		var plain_mesh: Mesh = plain.mesh if plain else null
		node.free()
		var kind := kind_of(key[0])
		if kind != "leaf":
			_melt(melted, [kind, key[0] not in ["pebbles", "bones"], key[1]], body, list)
			continue
		if plain_mesh:
			_melt(melted, ["shadow", true, key[1]], plain_mesh, list)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = body
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.material_override = material(w.stage_no, kind)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_cover(m, Rect2(Vector2(key[1]) * CHUNK, Vector2(CHUNK, CHUNK)))
	for key in melted:
		var m := MeshInstance3D.new()
		m.mesh = melted[key].commit()
		if key[0] == "shadow":
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		else:
			m.material_override = material(w.stage_no, key[0])
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_cover(m, Rect2(Vector2(key[2]) * CHUNK, Vector2(CHUNK, CHUNK)))
	_props.clear()


static func _melt(into: Dictionary, key: Array, mesh: Mesh, list: Array) -> void:
	if not into.has(key):
		into[key] = SurfaceTool.new()
	for at in list:
		into[key].append_from(mesh, 0, at)


# ---------------------------------------------------------------------- grass
## thin: for grass far from the camera, fewer and broader blades.
static func _tuft(kind: String, thin := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades: int = {grass = 3 if thin else 6, crop = 2 if thin else 4, flowers = 3}[kind]
	for i in blades:
		var a := TAU * i / blades + rng.randf_range(-0.5, 0.5)
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a)).rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
		var h := rng.randf_range(0.34, 0.6) if kind == "grass" else (rng.randf_range(0.62, 0.8) if kind == "crop" else rng.randf_range(0.32, 0.52))
		var wide := (0.14 if thin else 0.078) if kind == "grass" else (0.05 if thin else 0.028)
		var lean := rng.randf_range(0.1, 0.3) if kind == "grass" else 0.08
		var base := out * rng.randf_range(0.02, 0.14)
		var tri := func(l: Array, col := Color(0, 0.5, 0)) -> void:
			for q in l:
				st.set_color(col)
				st.set_uv(Vector2(0, q[1]))
				st.add_vertex(q[0])
		var top := base + out * lean * 1.1 + Vector3(0, h, 0)
		tri.call([[base - side * wide, 0.0], [base + side * wide, 0.0], [top, 1.0]])
		if kind == "crop":     # an ear of corn
			for s in [side, out]:
				tri.call([[top - s * 0.055 - Vector3(0, 0.16, 0), 0.85], [top + s * 0.055 - Vector3(0, 0.16, 0), 0.85], [top + Vector3(0, 0.12, 0), 1.0]])
		elif kind == "flowers":
			var r := 0.1
			for k in 4:
				var b0 := TAU * k / 4
				tri.call([[top, 1.0], [top + Vector3(cos(b0) * r, 0.03, sin(b0) * r), 1.0], [top + Vector3(cos(b0 + 1.1) * r, 0.03, sin(b0 + 1.1) * r), 1.0]], Color(1, 0.55 + 0.1 * k, 0))
	st.index()
	return st.commit()


func _blades(kind: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/land_grass.gdshader")
	_dress(mat)
	var set_ := {kind = {grass = 0, crop = 1, flowers = 2}[kind], tip = look.tip, tall = look.grass_tall, flower_a = look.flowers[0], flower_b = look.flowers[1], flower_c = look.flowers[2], flower_share = look.flower_k}
	if look.has("crop"):
		set_.crop_a = look.crop[0]
		set_.crop_b = look.crop[1]
	for k in set_:
		mat.set_shader_parameter(k, set_[k])
	return mat


## Flowers stand in drifts: the same sum as in land_grass.gdshader says where, so that no others are drawn.
func _flowers() -> void:
	var img := DETAIL.get_image()
	if img.is_compressed():
		img.decompress()
	var size := img.get_width()
	var least: float = 1.0 - look.flower_k * 0.7 - 0.06
	var some := {}
	for y in N:
		for x in N:
			if land.kind[y * N + x] in [Land.WATER, Land.THING] or land.road_d[y * N + x] < 1.0:
				continue
			var p := Vector2(x + 0.5, y + 0.5)
			var a := Vector2i((p * 0.031 + Vector2(0.13, 0.13)).posmod(1.0) * size)
			var b := Vector2i((Vector2(p.y, p.x) * 0.047 + Vector2(0.37, 0.37)).posmod(1.0) * size)
			if img.get_pixelv(a).r * 0.6 + img.get_pixelv(b).r * 0.4 < least:
				continue
			var list: Array = some.get_or_add(Vector2i((p / CHUNK).floor()), [])
			for i in 2:
				var s := _rng.randf_range(0.8, 1.25)
				list.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x + _rng.randf(), 0, y + _rng.randf())))
	var mesh := _tuft("flowers")
	var mat := _blades("flowers")
	for c in some:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = some[c].size()
		for i in some[c].size():
			mm.set_instance_transform(i, some[c][i])
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.material_override = mat
		m.custom_aabb = AABB(Vector3(c.x * CHUNK - 1, -1, c.y * CHUNK - 1), Vector3(CHUNK + 2, 8, CHUNK + 2))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_to_group("grass")
		add_child(m)
		_cover(m, Rect2(Vector2(c) * CHUNK, Vector2(CHUNK, CHUNK)))


func _grass() -> void:
	var some := {grass = {}, crop = {}}
	for y in range(-4, N + 4):
		for x in range(-4, N + 4):
			var k := _kind(x, y)
			if k != Land.WATER:
				some.grass[Vector2i(floori(x / PATCH), floori(y / PATCH))] = true
	_flowers()
	for f in land.fields:
		for c in w._disc(f.p, f.half.length()):
			some.crop[Vector2i(floori(c.x / PATCH), floori(c.y / PATCH))] = true
	for kind in some:
		var mat := _blades(kind)
		for thin in [false, true]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _tuft(kind, thin)
			var n: int = {grass = 1050 if thin else 1450, crop = 1500 if thin else 2600}[kind]
			mm.instance_count = n
			for i in n:
				var s := _rng.randf_range(0.8, 1.25)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(_rng.randf() * PATCH, 0, _rng.randf() * PATCH)))
			for c: Vector2i in some[kind]:
				var m := MultiMeshInstance3D.new()
				m.multimesh = mm
				m.material_override = mat
				m.position = Vector3(c.x * PATCH, 0, c.y * PATCH)
				m.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(PATCH + 2, 8, PATCH + 2))
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if thin:
					m.visibility_range_begin = NEAR
				else:
					m.visibility_range_end = NEAR
				m.add_to_group("grass")
				add_child(m)
				_cover(m, Rect2(Vector2(c) * PATCH, Vector2(PATCH, PATCH)))


# ------------------------------------------------------------------------ fog
## Colours for the cloud over unseen land.
func dress_fog(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"noise_tex", DETAIL)
	m.set_shader_parameter(&"cloud_lit", look.cloud[0])
	m.set_shader_parameter(&"cloud_shade", look.cloud[1])
	for k in look.get("fog", {}):
		m.set_shader_parameter(k, look.fog[k])
