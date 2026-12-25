class_name Portraits
extends Node
## Renders each model once into a small picture for buttons and the selection panel.

static var tex := {}


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or not tex.is_empty():
		return
	for t in DB.UNITS.keys() + DB.BUILDINGS.keys() + ["chest_small", "chest_large", "chest_legend"]:
		_shoot(t)


func _shoot(t: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(224, 224)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	var m := Models.make(t)
	vp.add_child(m)
	var strut := m.find_child("Struts", true, false)
	if strut:
		strut.visible = false
	var bb := AABB()
	for x: MeshInstance3D in Models.meshes(m):
		if x.visible:
			var a: AABB = m.global_transform.affine_inverse() * x.global_transform * x.get_aabb()
			bb = a if bb.size == Vector3.ZERO else bb.merge(a)
	if m is Look.Soldier:
		m.set_detail(true)
	m.rotation.y = PI + 0.6 if not t.begins_with("chest") else PI + 0.45
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 38, 0)
	sun.light_color = Color("ffe6c2")
	sun.light_energy = 2.5 if Models.fancy() else 1.6
	vp.add_child(sun)
	var back := DirectionalLight3D.new()      # a cool edge that lifts the figure off the cloth behind it
	back.rotation_degrees = Vector3(-25, 205, 0)
	back.light_color = Color("a9ccff")
	back.light_energy = 1.7
	vp.add_child(back)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0, 0, 0, 0)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("c4b8b0")
	we.environment.ambient_light_energy = 0.8
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = bb.size.length() * 0.74 * m.scale.x
	vp.add_child(cam)
	var mid := m.transform.basis * bb.get_center()
	cam.look_at_from_position(mid + Vector3(0, 0.55, 1).normalized() * 30, mid)
	tex[t] = vp.get_texture()


static func of(t: String) -> Texture2D:
	return tex.get(t, null)
