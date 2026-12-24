class_name Models
## Loads the Blender models and gives them the shared game materials.

static var _scenes := {}
static var _body: ShaderMaterial
static var _glow: ShaderMaterial


static func make(model_name: String) -> Node3D:
	if _body == null:
		_body = ShaderMaterial.new()
		_body.shader = preload("res://shaders/body.gdshader")
		_glow = ShaderMaterial.new()
		_glow.shader = preload("res://shaders/glow.gdshader")
	if not _scenes.has(model_name):
		_scenes[model_name] = load("res://assets/models/%s.glb" % model_name)
	var root: Node3D = _scenes[model_name].instantiate()
	for m: MeshInstance3D in meshes(root):
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			var glows := mat != null and mat.resource_name == "Glow"
			m.set_surface_override_material(i, _glow if glows else _body)
	return root


static func meshes(root: Node) -> Array:
	return root.find_children("*", "MeshInstance3D", true, false)


static func set_param(list: Array, param: StringName, value: Variant) -> void:
	for m: MeshInstance3D in list:
		m.set_instance_shader_parameter(param, value)
