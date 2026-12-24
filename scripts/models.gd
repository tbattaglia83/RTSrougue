class_name Models
## Loads the Blender models and gives them the shared game materials.
## Also holds the look of each stage: light, ground and scenery.

const HIVE := ["skitter", "spitter", "brute", "wasp", "gatherer", "courier", "boss", "heart", "spawner", "spine", "hoard", "shroud"]
const LOOT := ["chest_small", "chest_large", "chest_legend", "ore_a", "ore_b", "vent"]

static var _scenes := {}
static var _body: ShaderMaterial
static var _hive: ShaderMaterial
static var _loot: ShaderMaterial        # chests, ore and flux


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
	if model_name == "pod":
		model_name = "spawner"     # a small Brood Pit
	var root: Node3D = scene(model_name).instantiate()
	for m: MeshInstance3D in meshes(root):
		m.material_override = _hive if model_name in HIVE else _loot if model_name in LOOT else _body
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


## Sun, ambient light and tonemapping for a stage.
static func light(parent: Node, data: Dictionary) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 38, 0)
	sun.light_color = data.sun
	sun.light_energy = 0.74
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.8
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.45
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.06
	parent.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = data.sky.darkened(0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = data.sky.lerp(Color.WHITE, 0.6)
	env.ambient_light_energy = 0.56
	# Linear: anything filmic turns the team orange red and crushes the dark bugs
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)


static func ground_material(data: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/ground.gdshader")
	mat.set_shader_parameter(&"detail_tex", preload("res://assets/models/ground.png"))
	for i in 3:
		mat.set_shader_parameter(["col_a", "col_b", "col_c"][i], data.ground[i])
	for k in data.get("surface", {}):
		mat.set_shader_parameter(k, data.surface[k])
	return mat
