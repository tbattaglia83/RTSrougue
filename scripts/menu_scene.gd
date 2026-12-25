class_name MenuScene
extends Node3D
## What lies behind the menu: the base on its island among the clouds. Only pictures, no game.

## model, x, z, turn, size
const CAST := [
	["keep", 0.6, -3.4, 200.0, 1.15], ["barracks", 6.6, -4.6, 200.0, 0.95], ["watchtower", -4.6, -1.8, 170.0, 1.1],
	["footman", -2.2, 2.4, 190.0, 1.15], ["footman", -0.4, 3.3, 182.0, 1.15], ["crossbow", 1.5, 3.4, 172.0, 1.15],
	["friar", -3.6, 0.9, 200.0, 1.1], ["wagon", 5.4, 1.2, 208.0, 1.0], ["villager", 3.7, 4.0, 160.0, 1.1],
	["chest_legend", -2.9, 4.9, 200.0, 1.15],
]

var _t := 0.0
var _cam: Camera3D
var _isle: Node3D
var _far: Array = []
var _clouds: Array = []
var _owl: Node3D
var _noise := FastNoiseLite.new()


func _ready() -> void:
	_noise.seed = 4
	_noise.frequency = 0.13
	_noise.fractal_octaves = 4
	_sky()
	_isle = Node3D.new()
	add_child(_isle)
	_isle.add_child(_island(9.6, 7.4, 1))
	_isle.add_child(_grass())
	for c in CAST:
		_isle.add_child(_actor(c[0], Vector3(c[1], 0, c[2]), c[3], c[4]))
	for p in [[-6.6, -3.6, 1.2], [-7.6, -1.6, 0.95], [-5.6, -5.0, 1.35], [-3.0, -6.0, 1.1], [3.8, -6.6, 1.25], [8.4, -1.6, 1.05], [8.0, 1.0, 0.8], [-8.0, 0.8, 0.75], [9.0, -3.8, 1.2]]:
		var t := _pine(int(p[0] * 10))
		t.position = Vector3(p[0], 0, p[1])
		t.scale = Vector3.ONE * p[2]
		_isle.add_child(t)
	_runes(Vector3(0.6, 0.06, -3.4), 4.0)
	_owl = _actor("owl", Vector3(6, 7, -4), 210, 1.0)
	add_child(_owl)
	for f in [[-26.0, 1.5, -52.0, 0.9], [25.0, 5.5, -64.0, 1.1], [44.0, -3.0, -50.0, 0.7], [-4.0, -7.0, -46.0, 0.55]]:
		var i := Node3D.new()
		i.add_child(_island(9.0, 6.5, int(f[0])))
		for k in 7:
			var t := _pine(k)
			t.position = Vector3(cos(k * 2.4) * (2.0 + k * 0.7), 0, sin(k * 2.4) * (1.5 + k * 0.5))
			t.scale = Vector3.ONE * (1.2 + 0.12 * (k % 3))
			i.add_child(t)
		i.position = Vector3(f[0], f[1], f[2])
		i.scale = Vector3.ONE * f[3]
		add_child(i)
		_far.append(i)
	_sea_of_clouds()
	_cam = Camera3D.new()
	_cam.fov = 36
	_cam.far = 400
	add_child(_cam)
	_process(0.0)


func _process(delta: float) -> void:
	Look.tick(Look.clock + delta)      # no world here to do it
	_t += delta
	_isle.position.y = sin(_t * 0.5) * 0.16
	_isle.rotation.z = sin(_t * 0.37) * 0.006
	for i in _far.size():
		_far[i].position.y += sin(_t * 0.3 + i * 2.0) * 0.12 * delta
	for c in _clouds:
		c[0].position.x = c[1] + fposmod(c[0].position.x - c[1] + c[2] * delta, 190.0)
	if _owl:
		_owl.position = Vector3(5.5 + cos(_t * 0.25) * 3.0, 6.9 + sin(_t * 0.9) * 0.35, -4.5 + sin(_t * 0.25) * 2.0)
	# the menu stands on the left, so the island sits right of the middle; on a narrow screen a bit further away
	var wide := get_viewport().get_visible_rect().size.aspect()
	var back := 24.0 if wide > 2.0 else 29.5
	var side := -4.4 if wide > 2.0 else -6.4
	var eye := Vector3(side - 0.2 + sin(_t * 0.11) * 0.8, 7.4 + sin(_t * 0.17) * 0.25, back)
	_cam.look_at_from_position(eye, Vector3(side, 1.0, 0))


func _actor(name_: String, at: Vector3, turn: float, size: float) -> Node3D:
	var n := Models.make(name_ if ResourceLoader.exists("res://assets/models/%s.glb" % name_) else "crossbow")
	n.position = at
	n.rotation_degrees.y = turn
	n.scale *= size
	var st := n.find_child("Struts", true, false)
	if st:
		st.visible = false
	return n


func _sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var m := ProceduralSkyMaterial.new()
	m.sky_top_color = Color("1f63c4")
	m.sky_horizon_color = Color("ffd9a0")
	m.sky_curve = 0.09
	m.ground_horizon_color = Color("ffe2b0")
	m.ground_bottom_color = Color("2f6fcb")
	m.ground_curve = 0.06
	m.sun_angle_max = 8.0
	env.sky = Sky.new()
	env.sky.sky_material = m
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("8fb6e6")
	env.fog_depth_begin = 34.0
	env.fog_depth_end = 130.0
	env.fog_density = 0.8
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	env.ssao_enabled = Models.fancy()
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	Models.smooth_edges(get_viewport())
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -38, 0)
	sun.light_color = Color("ffe2b4")
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_max_distance = 60
	add_child(sun)


## A disc of meadow with torn rock hanging under it.
func _island(rx: float, rz: float, seed_: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 96
	# share of the radius, height, colour
	var rings := [[0.0, 0.0, "5d9a35"], [0.3, 0.0, "68a63a"], [0.6, 0.0, "5f9c36"], [0.85, -0.02, "6cab3c"], [0.97, -0.12, "7ab545"], [1.0, -0.4, "4e7a2c"],
		[0.96, -0.62, "6b4526"], [0.9, -1.2, "5c3b22"], [0.8, -1.9, "6d6258"], [0.62, -3.1, "5f564f"], [0.42, -4.3, "544b46"], [0.2, -5.6, "463f3c"], [0.0, -6.6, "3a3432"]]
	for i in rings.size():
		for s in seg + 1:
			var a := TAU * (s % seg) / seg
			var v := Vector2.from_angle(a)
			var rough := 1.0 + _noise.get_noise_3d(v.x * 9.0, v.y * 9.0, seed_ * 7.0) * 0.36
			var k: float = rings[i][0]
			var y: float = rings[i][1]
			var n := _noise.get_noise_3d(v.x * 22.0 * maxf(k, 0.2), y * 5.0 + seed_, v.y * 22.0 * maxf(k, 0.2))
			if y < -0.5:
				k *= 1.0 + n * 0.55
				y += n * 1.7 * minf(1.0, -y * 0.5)
			var c := Color(rings[i][2]).srgb_to_linear()
			st.set_color(c * (1.0 + n * 0.7))
			st.add_vertex(Vector3(v.x * rx * rough * k, y, v.y * rz * rough * k))
	for i in rings.size() - 1:
		for s in seg:
			var a := i * (seg + 1) + s
			var b := a + seg + 1
			for x in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(x)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bumps := NoiseTexture2D.new()
	bumps.noise = _noise.duplicate()
	bumps.noise.frequency = 0.03
	bumps.as_normal_map = true
	bumps.bump_strength = 9.0
	bumps.seamless = true
	m.normal_enabled = true
	m.normal_texture = bumps
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.35
	st.set_material(m)
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	return out


func _edge(a: float) -> float:
	return 1.0 + _noise.get_noise_3d(cos(a) * 9.0, sin(a) * 9.0, 7.0) * 0.36


func _grass() -> MultiMeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var v := Vector2.from_angle(k * 1.7 + 0.3) * 0.09
		var side := v.orthogonal().normalized() * 0.035
		var h := 0.17 + 0.05 * (k % 3)
		for p in [[Vector3(v.x - side.x, 0, v.y - side.y), 0.55], [Vector3(v.x + side.x, 0, v.y + side.y), 0.55], [Vector3(v.x * 2.0, h, v.y * 2.0), 1.25]]:
			st.set_normal(Vector3(0, 1, 0))
			st.set_color(Color(p[1], p[1], p[1]))
			st.add_vertex(p[0])
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	st.set_material(m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = st.commit()
	mm.instance_count = 11000
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for i in mm.instance_count:
		var a := r.randf() * TAU
		var k := sqrt(r.randf()) * 0.97 * _edge(a)
		var at := Vector3(cos(a) * 9.6 * k, -0.02, sin(a) * 7.4 * k)
		var s := r.randf_range(0.7, 1.5)
		if Vector2(at.x - 0.6, at.z + 3.4).length() < 3.7:
			s = 0.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(s, s, s)), at))
		var flower := r.randf() < 0.05
		mm.set_instance_color(i, (Color("a86bd0") if flower else Color("4f8a2c").lerp(Color("9ccc4a"), r.randf())).srgb_to_linear())
	var out := MultiMeshInstance3D.new()
	out.multimesh = mm
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## A shaggy pine: skirts of needles on a trunk.
func _pine(seed_: int) -> MeshInstance3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ + 50
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skirts := 6
	for k in skirts:
		var base := 0.55 + k * 0.52
		var rad := 1.12 * (1.0 - k / (skirts + 0.8))
		var tip := Vector3(r.randf_range(-0.04, 0.04), base + 1.05, r.randf_range(-0.04, 0.04))
		var n := 15
		var ring := []
		for i in n:
			var a := TAU * i / n + k
			var out := rad * (r.randf_range(0.93, 1.1) if i % 2 == 0 else r.randf_range(0.62, 0.74))
			ring.append(Vector3(cos(a) * out, base - (0.16 if i % 2 == 0 else 0.0) + r.randf_range(-0.05, 0.05), sin(a) * out))
		for i in n:
			var p: Vector3 = ring[i]
			var q: Vector3 = ring[(i + 1) % n]
			var nor := (q - tip).cross(p - tip).normalized()
			for x in [[tip, 0.5], [p, 1.25], [q, 1.25]]:
				st.set_normal((nor + (x[0] - Vector3(0, base, 0)).normalized() * 0.7).normalized())
				st.set_color(Color("2f6a3a").srgb_to_linear() * x[1] * r.randf_range(0.85, 1.15))
				st.add_vertex(x[0])
			for x in [[p, 0.5], [Vector3(0, base + 0.25, 0), 0.25], [q, 0.5]]:
				st.set_normal(Vector3.DOWN)
				st.set_color(Color("1c4427").srgb_to_linear() * x[1])
				st.add_vertex(x[0])
	for i in 7:
		var a := TAU * i / 7
		var b := TAU * (i + 1) / 7
		for x in [[a, 0.0], [b, 0.9], [b, 0.0], [a, 0.0], [a, 0.9], [b, 0.9]]:
			st.set_normal(Vector3(cos(x[0]), 0, sin(x[0])))
			st.set_color(Color("5a3a20").srgb_to_linear())
			st.add_vertex(Vector3(cos(x[0]) * 0.15, x[1], sin(x[0]) * 0.15))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	return out


## The ring of blue runes that every human building stands on.
func _runes(at: Vector3, r: float) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("7fd4ff") * 1.5
	for k in [r, r * 0.84]:
		var t := TorusMesh.new()
		t.inner_radius = k - 0.045
		t.outer_radius = k + 0.045
		t.rings = 96
		t.material = m
		var n := MeshInstance3D.new()
		n.mesh = t
		n.position = at
		_isle.add_child(n)
	for i in 14:
		var a := TAU * i / 14
		for j in 2 + i % 2:
			var b := BoxMesh.new()
			b.size = Vector3(0.07, 0.03, 0.3 - 0.06 * j)
			b.material = m
			var n := MeshInstance3D.new()
			n.mesh = b
			n.position = at + Vector3(cos(a + j * 0.035 - 0.03), 0, sin(a + j * 0.035 - 0.03)) * r * 0.92
			n.rotation.y = -a + PI / 2 + [0.6, -0.6, 1.5][(i + j) % 3]
			_isle.add_child(n)


func _sea_of_clouds() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 12
	for i in 46:
		var n := Sprite3D.new()
		n.texture = UI.art("cloud_%d" % (i % 3))
		n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		n.shaded = false
		n.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		var z := lerpf(-95.0, 6.0, pow(i / 45.0, 0.8))
		var near := z > -30.0
		n.pixel_size = r.randf_range(0.026, 0.044) * (1.5 if not near else 0.8)
		n.position = Vector3(r.randf_range(-95, 95), r.randf_range(-13.0, -8.5) if near else r.randf_range(-15, -5) + (r.randf_range(8, 30) if i % 5 == 0 else 0.0), z)
		n.flip_h = r.randf() < 0.4
		n.modulate = Color(1, 1, 1, 0.95 if near else 0.72)
		n.render_priority = i - 60
		add_child(n)
		_clouds.append([n, -95.0, r.randf_range(0.25, 0.7)])
