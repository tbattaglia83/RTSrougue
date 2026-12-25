class_name Models
## Loads the Blender models and gives them the shared game materials.
## Also holds the look of each stage: light, ground and scenery.

const HIVE := ["goblin", "raider", "potter", "tusker", "vulture", "labourer", "shaman", "runner", "boss", "great_hall", "war_tent", "spike_tower", "loot_pile", "hex_totem"]
const LOOT := ["chest_small", "chest_large", "chest_legend", "ore_a", "ore_b", "vent"]

static var _scenes := {}
static var _body: ShaderMaterial
static var _hive: ShaderMaterial
static var _loot: ShaderMaterial        # chests, gold and wood


static func make(model_name: String) -> Node3D:
	if _body == null:
		_body = ShaderMaterial.new()
		_body.shader = preload("res://shaders/body.gdshader")
		_hive = ShaderMaterial.new()
		_hive.shader = preload("res://shaders/hive.gdshader")
		_loot = _hive.duplicate()
		var look := {rim_col = Color.WHITE, rim_amount = 0.25, pattern = 0.0, embryo = 0.15, pulse = 0.22}
		for p in look:
			_loot.set_shader_parameter(p, look[p])
	if model_name == "barricade":
		model_name = "palisade"
	if Look.has(model_name):
		var s := Look.Soldier.new(Look.kit(model_name))
		s.hide_groups(["gold", "wood", "axe"])
		if DB.BUILDINGS.has(model_name):      # the front is where the camera is
			s.face(PI, s.kit.scale if s.kit.scale > 0.0 else 1.0, 0.0)
		elif s.kit.scale > 0.0:      # units come out as large as the old models, which unit.gd makes 1.15 times larger
			s.scale = Vector3.ONE * s.kit.scale / 1.15
		if model_name == "gold_mine":         # a little of the colour of the land it stands in
			var c: Color = LandLook.style(Run.stage).tint
			set_param([s.body, s.shade], &"tint", Color.WHITE.lerp(c / maxf(c.r, maxf(c.g, c.b)), 0.45))
		return s
	var root: Node3D = scene(model_name).instantiate()
	if LandLook.owns(model_name):      # trees and the gold mine look like the land they stand in
		for m: MeshInstance3D in meshes(root):
			m.material_override = LandLook.material(Run.stage, LandLook.kind_of(model_name))
			if m.name == "Shadow":
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			elif root.find_child("Shadow", true, false):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return root
	for m: MeshInstance3D in meshes(root):
		m.material_override = _hive if model_name in HIVE else _loot if model_name in LOOT else _body
	# models face away from the camera: turn buildings round, so that doors and windows show
	if DB.BUILDINGS.has(model_name) and model_name not in HIVE and root.find_child("Turret", true, false) == null:
		root.rotation.y = PI
	return root


static func scene(model_name: String) -> PackedScene:
	if not _scenes.has(model_name):
		_scenes[model_name] = load("res://assets/models/%s.glb" % model_name)
	return _scenes[model_name]


static func meshes(root: Node) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false)


static func set_param(list: Array, param: StringName, value: Variant) -> void:
	for m: MeshInstance3D in list:
		m.set_instance_shader_parameter(param, value)


## Working parts of a building, by name: Lit (windows and gates) shows and Pump moves while it
## trains, Barrel kicks back with each shot. Badly hurt buildings burn.
static func animate_building(b: Building, delta: float) -> void:
	var busy: bool = b.progress >= 1.0 and not b.queue.is_empty()
	if b.parts.has("Lit"):
		b.parts.Lit.visible = busy
	if b.parts.has("Pump"):
		var up := absf(sin(b.w.time * 5.0)) * 0.22 if busy else 0.0
		b.parts.Pump.position.y = lerpf(b.parts.Pump.position.y, _rest(b.parts.Pump).y + up, minf(1.0, delta * 12.0))
	if b.parts.has("Barrel"):
		b.parts.Barrel.position.z = _rest(b.parts.Barrel).z + 0.26 * clampf(1.0 - (b.st.rate - b.cd) / 0.22, 0.0, 1.0)
	if b.lift > 0.1 or b.progress < 1.0:
		return
	if b.type == "siege_yard" and busy and randf() < delta * 7.0:
		var at: Vector3 = [Vector3(-0.62, 2.9, -1.3), Vector3(-1.3, 2.6, -1.3)].pick_random()
		b.w.fx.puff(true, b.position + at, Vector3(0.8, 2.6, 0.2), 0.2, 0.75, 1.8, Color(0.3, 0.28, 0.28, 0.5))
	var hurt := 1.0 - b.hp / b.max_hp
	if hurt > 0.5 and randf() < delta * 9.0 * hurt:
		var p := b.position + Vector3(randf_range(-0.5, 0.5) * b.size * 0.7, b.height * 0.7, randf_range(-0.5, 0.5) * b.size * 0.7)
		b.w.fx.puff(true, p, Vector3(0.9, 3.2, 0.2), 0.3, 1.1, 1.7, Color(0.13, 0.12, 0.13, 0.6))
		b.w.fx.puff(false, p, Vector3(0, 2.2, 0), 0.5, 0.15, 0.5, Color("ff8a3c"))


## Barrel recoil, the drill of a Villager at work, and the bounce of infantry on the march.
static func animate_unit(u: Unit, delta: float) -> void:
	if u.parts.has("Barrel"):
		u.parts.Barrel.position.z = _rest(u.parts.Barrel).z + u.recoil * 0.4
	if u.parts.has("Drill") and u.mine_t > 0.0:
		u.parts.Drill.rotation.z += delta * 22.0
		if randf() < delta * 9.0:
			var tip := Vector3(-sin(u.model.rotation.y), 0.55, -cos(u.model.rotation.y)) * Vector3(1.4, 1, 1.4)
			u.w.fx.puff(false, u.position + tip, Vector3(randf_range(-2, 2), randf_range(2, 4), randf_range(-2, 2)), 0.09, 0.03, 0.4, Color("8ff3ff"), 12.0, 1.0)
	if u.parts.has("LegL") and u.d.get("ability", "") != "" and u.moving:
		u.model.position.y = absf(cos(u.walk)) * 0.07
		u.model.rotation.z = sin(u.walk) * 0.035


static func _rest(part: Node3D) -> Vector3:
	if not part.has_meta(&"rest"):
		part.set_meta(&"rest", part.position)
	return part.get_meta(&"rest")


## For weaker graphics cards: when a stage stays under 50 frames a second, the costly effects go
## one by one: first contact shading, then glow, then some of the resolution. Kept for the run of the program.
class Ease extends Node:
	const SLOW := 50.0
	const PATIENCE := 4.0          # seconds in a row

	const LEVELS := [3, 1, 0]      # where the player's setting starts: Low, Medium, High

	static var level := -1
	var env: Environment
	var _slow := 0.0
	var _warm := 3.0               # loading a stage is always slow

	func _ready() -> void:
		add_to_group("stage_light")
		if level < 0:
			level = LEVELS[Settings.value("quality")]
		_apply()

	func set_quality(q: int) -> void:
		level = LEVELS[q]
		_slow = 0.0
		_apply()

	func _process(delta: float) -> void:
		_warm -= delta
		if _warm > 0.0 or level >= 3 or not get_window().has_focus():
			return
		_slow = _slow + delta if Engine.get_frames_per_second() < SLOW else 0.0
		if _slow > PATIENCE:
			_slow = 0.0
			level += 1
			_apply()

	func _apply() -> void:
		env.ssao_enabled = level < 1
		env.glow_enabled = level < 2
		get_viewport().scaling_3d_scale = 0.75 if level >= 3 else 1.0


## True with the Forward+ renderer, which has contact shading, soft shadows and many lights.
static func fancy() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Forward+ smooths edges with SMAA, which is lighter than MSAA on a weak or busy card.
static func smooth_edges(view: Viewport) -> void:
	if fancy():
		view.msaa_3d = Viewport.MSAA_DISABLED
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA


## Sun, ambient light and tonemapping for a stage.
static func light(parent: Node, data: Dictionary) -> void:
	var sun := DirectionalLight3D.new()
	# From the left and a little behind: shadows fall to the right, beside things. With the sun
	# behind the camera every shadow hides behind the thing that throws it.
	var look := LandLook.style(Run.stage)
	sun.rotation_degrees = Vector3(look.dir.x, look.dir.y, 0)
	sun.light_color = look.sun
	sun.light_energy = 0.86
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.9
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.45
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.0
	RenderingServer.directional_shadow_atlas_set_size(4096, true)     # finer edges; costs little on a real card
	parent.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = data.sky.darkened(0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = look.shade
	env.ambient_light_energy = 0.5
	# Linear: anything filmic turns the team orange red and crushes the dark bugs
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.95
	if fancy():
		smooth_edges(parent.get_viewport())
		sun.light_energy = look.power
		sun.shadow_opacity = 1.0
		sun.shadow_blur = 1.1
		sun.shadow_bias = 0.05
		sun.shadow_normal_bias = 1.2
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		env.ambient_light_energy = look.shade_k
		# A weak cool light from the camera's side, so fronts in the shade keep their colours
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-30, 15, 0)
		fill.light_color = Color("b8c8ff")
		fill.light_energy = 0.55
		fill.light_specular = 0.0
		parent.add_child(fill)
		env.ssao_enabled = true
		env.ssao_radius = 2.4
		env.ssao_intensity = 4.0
		env.ssao_power = 1.4
		env.ssao_light_affect = 0.65     # darkens the ground right under things, also in the sun
		env.glow_intensity = 0.8
		env.glow_strength = 1.1
		env.glow_hdr_threshold = 1.1
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
	if fancy():
		var ease := Ease.new()
		ease.env = env
		parent.add_child(ease)


static func ground_material(data: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ground.gdshader")
	mat.set_shader_parameter(&"detail_tex", preload("res://assets/models/ground.png"))
	for i in 3:
		mat.set_shader_parameter(["col_a", "col_b", "col_c"][i], data.ground[i])
	for k in data.get("surface", {}):
		mat.set_shader_parameter(k, data.surface[k])
	return mat
