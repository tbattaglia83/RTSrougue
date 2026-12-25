class_name Look
## The sculpted models of tools/convert.py: loads assets/look/<name>.glb with its textures and turns the
## clips into a texture that shaders/troop.gdshader reads. A soldier is one or two plain mesh instances.

const FPS := 30.0
const LEAN := 15.0
const DIR := "res://assets/look/"

static var _kits := {}
static var _mats: Array[ShaderMaterial] = []       # everything that needs to know the time


class Kit:
	var near: ArrayMesh
	var far: ArrayMesh
	var dark: ArrayMesh                # what throws the shadow: the far mesh, or for units a rougher one
	var mat: ShaderMaterial            # moved by the bone texture, with `flash`, `tint`, `clip` per instance
	var part: ShaderMaterial           # the same with holes: half built (`cut`) or fading away (`fade`)
	var multi: ShaderMaterial          # the same for a MultiMesh
	var solid: ShaderMaterial          # no bones: scenery
	var clips := {}                    # name -> Vector2(first row, frames; minus = plays once)
	var scene: PackedScene
	var box := AABB()
	# from the clip table, see tools/MODELS.md
	var info := {}
	var scale := 0.0                   # 0: what db.gd says
	var stride := 1.3
	var turns := false                 # aims with a part of itself
	var hide := {}                     # group -> bits of its bones
	var worn := {}                     # "2", "3": [near, far] after a beating

	func has(what: String) -> bool:
		return clips.has(what)

	## Seconds from the start of a clip to the blow or the shot.
	func hit(what: String) -> float:
		return info.get("hit", {}).get(what, length(what) * 0.45)

	func length(what: String) -> float:
		return absf(clips[what].y) / FPS

	func point(what: String, otherwise := Vector3.ZERO) -> Vector3:
		var p: Array = info.get("points", {}).get(what, [])
		return Vector3(p[0], p[1], p[2]) if p.size() == 3 else otherwise


## One model that can move: a soldier, a machine or a building. `play` starts a clip; flash and tint work
## as on every other model (Models.set_param).
class Soldier extends Node3D:
	var kit: Kit
	var body := MeshInstance3D.new()
	var shade := MeshInstance3D.new()      # casts the shadow
	var clip := Vector4(0, 1, 0, 30)
	var playing := ""
	var _detail := true
	var _hidden := 0
	var _turn := 0.0

	func _init(k: Kit) -> void:
		kit = k
		body.mesh = k.near if Look.close else k.far
		_detail = Look.close
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade.mesh = k.dark
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		for m: MeshInstance3D in [body, shade]:
			m.material_override = k.mat
			m.layers = 2                    # decals on the ground leave them alone
			m.custom_aabb = k.box
			add_child(m)
		if k.has("idle"):
			play("idle", Look.clock, 1.0, Look.dice.randf() * k.length("idle"))

	## Which way it looks. The camera looks down steeply, so everybody leans back from it a little:
	## faces, shields and chests show instead of hats.
	func face(yaw: float, size: float, lean := LEAN, bank := 0.0) -> void:
		basis = (Basis(Vector3.RIGHT, deg_to_rad(-lean)) * Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, bank)).scaled(Vector3.ONE * size)

	## Minus speed plays a clip backwards from its end.
	func play(what: String, now: float, speed := 1.0, since := 0.0) -> void:
		var c: Vector2 = kit.clips[what]
		var old := clip
		playing = what
		clip = Vector4(c.x, c.y, now - since, FPS * speed)
		for m: MeshInstance3D in [body, shade]:
			m.set_instance_shader_parameter(&"clip_was", old)
			m.set_instance_shader_parameter(&"clip", clip)
			m.set_instance_shader_parameter(&"swap_t", now)

	## Another speed from here on, without a jump.
	func pace(speed: float, now: float) -> void:
		var f := FPS * maxf(speed, 0.05)
		if absf(f - clip.w) < clip.w * 0.07:
			return
		clip.z = now - (now - clip.z) * clip.w / f
		clip.w = f
		for m: MeshInstance3D in [body, shade]:
			m.set_instance_shader_parameter(&"clip", clip)

	func length(what: String) -> float:
		return kit.length(what)

	func set_detail(on: bool) -> void:
		if on == _detail:
			return
		_detail = on
		body.mesh = kit.near if on else kit.far

	## Leaves out groups of bones: ["gold", "axe"]. Groups that the model lacks do not matter.
	func hide_groups(groups: Array) -> void:
		var bits := 0
		for g in groups:
			bits |= kit.hide.get(g, 0)
		if bits != _hidden:
			_hidden = bits
			Models.set_param([body, shade], &"hide", bits)

	## Turns the head of a man, or the weapon of a tower.
	func turn(a: float) -> void:
		if absf(a - _turn) > 0.015:
			_turn = a
			Models.set_param([body, shade], &"turn", a)

	## Shows only what is below `cut` (model metres), and `fade` 0..1 of it is gone. Off again with solid().
	func partial(cut: float, fade: float) -> void:
		for m: MeshInstance3D in [body, shade]:
			m.material_override = kit.part
			m.set_instance_shader_parameter(&"cut", cut)
			m.set_instance_shader_parameter(&"fade", fade)

	## The same model after a beating: "2" or "3".
	func wear(stage: String) -> void:
		if kit.worn.has(stage):
			body.mesh = kit.worn[stage][0]
			shade.mesh = kit.worn[stage][1]

	func solid() -> void:
		for m: MeshInstance3D in [body, shade]:
			m.material_override = kit.mat


static var dice := RandomNumberGenerator.new() # not the one of the rules
static var clock := 0.0                       # runs with the world and stops with it
static var close := true                      # is the camera near enough for the full models?
static var _there := {}
static var _snow := 0.0
static var _bare := DisplayServer.get_name() == "headless"


static func has(model: String) -> bool:
	if not _there.has(model):
		_there[model] = ResourceLoader.exists(DIR + model + ".glb")
	return _there[model]


## Once a frame, from the world: the clock of all clips, and how much detail is worth it.
static var _lines := []          # [material, its outline]
static var _lined := true


static func advance(delta: float, distance: float, crowd: int) -> void:
	tick(clock + delta)
	var most := 50.0 if crowd < 300 else 32.0
	close = distance < (most + 2.0 if close else most)


## Dark lines around soldiers, on Medium and High.
static func outline(on: bool) -> void:
	_lined = on
	for x in _lines:
		x[0].next_pass = x[1] if on else null


## Snow on the roofs of this land, 0..1. Only buildings and gold mines take it.
static func weather(snow: float) -> void:
	_snow = snow
	for model in _kits:
		if model == "gold_mine" or DB.BUILDINGS.has(model):
			var k: Kit = _kits[model]
			for m: ShaderMaterial in [k.solid, k.mat, k.part, k.multi]:
				m.set_shader_parameter(&"snow", snow)


## Call once a frame with the game time.
static func tick(now: float) -> void:
	clock = now
	for m in _mats:
		m.set_shader_parameter(&"now", now)


static func kit(model: String) -> Kit:
	if _kits.has(model):
		return _kits[model]
	var k := Kit.new()
	k.scene = load(DIR + model + ".glb")
	var root: Node3D = k.scene.instantiate()
	k.solid = _material(model, preload("res://shaders/painted.gdshader"))
	if ResourceLoader.exists(DIR + model + ".json"):
		k.info = load(DIR + model + ".json").data
	k.scale = k.info.get("scale", 0.0)
	k.stride = k.info.get("stride", 1.3)
	var sk: Skeleton3D = root.find_children("*", "Skeleton3D", true, false).pop_front()
	var found := {}
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name)
		found[n if n.begins_with("worn") else "far" if n.begins_with("far") else "near"] = m
	k.near = found.near.mesh
	k.far = found.far.mesh
	k.box = k.near.get_aabb().grow(1.2 if sk else 0.1)
	var tex: ImageTexture
	if sk:
		tex = _bone_texture(root.find_children("*", "AnimationPlayer", true, false)[0], sk, k)
	else:
		tex = ImageTexture.create_from_image(Image.create_from_data(3, 1, false, Image.FORMAT_RGBAF, PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]).to_byte_array()))
	if not _bare:
		k.near = _with_bones(found.near, sk)
		k.far = _with_bones(found.far, sk)
	k.dark = k.far
	if not _bare and DB.UNITS.has(model) and model != "boss":
		k.dark = _rough(k.far)
	for s in ["2", "3"]:
		if found.has("worn%s_near" % s):
			k.worn[s] = [found["worn%s_near" % s], found["worn%s_far" % s]].map(func(m): return m.mesh if _bare else _with_bones(m, sk))
	k.mat = _material(model, preload("res://shaders/troop.gdshader"))
	k.part = _material(model, preload("res://shaders/troop_part.gdshader"))
	k.multi = _material(model, preload("res://shaders/troop_multi.gdshader"))
	for g in k.info.get("hide", {}):
		k.hide[g] = _bits(sk, k.info.hide[g])
	# towers turn their weapon, men their head
	var aims: Dictionary = k.info.get("turn", {})
	k.turns = not aims.is_empty()
	var at := Vector3.ZERO
	var bits := 0
	if k.turns:
		at = Vector3(aims.at[0], aims.at[1], aims.at[2])
		bits = _bits(sk, aims.bones)
	elif sk and sk.find_bone("head") >= 0 and sk.find_bone("pelvis") >= 0:
		bits = _bits(sk, k.info.get("head", ["head"]))      # with what hangs on it: ears, braids
		at = sk.get_bone_global_rest(sk.find_bone("head")).origin
	var lines := []
	if not _bare and DB.UNITS.has(model) and model != "boss":
		for x in [[k.mat, preload("res://shaders/troop_line.gdshader")], [k.multi, preload("res://shaders/troop_line_multi.gdshader")]]:
			var l := ShaderMaterial.new()
			l.shader = x[1]
			if model in Models.HIVE:
				l.set_shader_parameter(&"ink", Color("3a0a06"))
			lines.append(l)
			_lines.append([x[0], l])
			if _lined:
				x[0].next_pass = l
	for m: ShaderMaterial in [k.mat, k.part, k.multi] + lines:
		m.set_shader_parameter(&"bone_tex", tex)
		m.set_shader_parameter(&"turn_bones", bits)
		m.set_shader_parameter(&"turn_at", at)
		m.set_shader_parameter(&"now", clock)
		_mats.append(m)
	root.free()
	_kits[model] = k
	return k


static func _bits(sk: Skeleton3D, names: Array) -> int:
	var bits := 0
	for n in names:
		var b := sk.find_bone(n) if sk else -1
		if b >= 0:
			bits |= 1 << b
	return bits


static func _material(model: String, shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for t in ["col.webp", "orm.jpg", "nrm.jpg"]:      # tools/look_shrink.py makes them
		m.set_shader_parameter(t.left(3) + "_tex", load("%s%s_%s" % [DIR, model, t]))
	if model == "gold_mine" or DB.BUILDINGS.has(model):
		m.set_shader_parameter(&"snow", _snow)
	if model in Models.HIVE:             # dark skins on dark earth: a thin warm edge and more light in the shade
		m.set_shader_parameter(&"rim_col", Color("ffb070"))
		m.set_shader_parameter(&"rim_amount", 1.0)
		m.set_shader_parameter(&"lift", 0.24)
	return m


## A copy of the mesh with bone numbers and weights in the custom channels, where any shader can read them.
static func _with_bones(from: MeshInstance3D, sk: Skeleton3D) -> ArrayMesh:
	var a: Array = from.mesh.surface_get_arrays(0)
	var n: int = a[Mesh.ARRAY_VERTEX].size()
	var ids := PackedByteArray()
	var ws := PackedByteArray()
	ids.resize(n * 4)
	ws.resize(n * 4)
	if sk == null:
		for v in n:
			ws[v * 4] = 255
	else:
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / n
		var to := PackedInt32Array()
		for i in from.skin.get_bind_count():
			var b := from.skin.get_bind_bone(i)
			to.append(b if b >= 0 else sk.find_bone(from.skin.get_bind_name(i)))
		for v in n:                          # the converter leaves at most three, the heaviest first
			var o := v * per
			var sum := w[o] + w[o + 1] + w[o + 2]
			for i in 3:
				ids[v * 4 + i] = to[bones[o + i]]
				ws[v * 4 + i] = roundi(255.0 * w[o + i] / sum)
	a[Mesh.ARRAY_BONES] = null
	a[Mesh.ARRAY_WEIGHTS] = null
	a[Mesh.ARRAY_CUSTOM0] = ids
	a[Mesh.ARRAY_CUSTOM1] = ws
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	return out


## A quarter of the triangles, for shadows only: one vertex a place, and no colours to keep apart.
static func _rough(from: ArrayMesh) -> ArrayMesh:
	var a := from.surface_get_arrays(0)
	var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ids: PackedByteArray = a[Mesh.ARRAY_CUSTOM0]
	var ws: PackedByteArray = a[Mesh.ARRAY_CUSTOM1]
	var norm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var had := {}
	var to := PackedInt32Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA8_UNORM)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA8_UNORM)
	for v in at.size():
		var key := at[v].snapped(Vector3.ONE * 0.001)
		if not had.has(key):
			had[key] = had.size()
			st.set_normal(norm[v])
			st.set_uv(Vector2.ZERO)
			st.set_custom(0, Color8(ids[v * 4], ids[v * 4 + 1], ids[v * 4 + 2], ids[v * 4 + 3]))
			st.set_custom(1, Color8(ws[v * 4], ws[v * 4 + 1], ws[v * 4 + 2], ws[v * 4 + 3]))
			st.add_vertex(at[v])
		to.append(had[key])
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in index:
		st.add_index(to[i])
	var b := st.commit_to_arrays()
	var format := (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var lods := ImporterMesh.new()
	lods.add_surface(Mesh.PRIMITIVE_TRIANGLES, b, [], {}, null, "", format)
	lods.generate_lods(60.0, 25.0, [])
	var few := index
	for i in lods.get_surface_lod_count(0):
		var fewer := lods.get_surface_lod_indices(0, i)
		if fewer.size() >= index.size() / 5 and fewer.size() < few.size():
			few = fewer
	if few.size() == index.size():
		return from
	b[Mesh.ARRAY_INDEX] = few
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], {}, format)
	return out


## Every frame of every clip: one row a frame, three texels a bone.
static func _bone_texture(ap: AnimationPlayer, sk: Skeleton3D, k: Kit) -> ImageTexture:
	var n := sk.get_bone_count()
	var data := PackedFloat32Array()
	var row := 0
	for c in ap.get_animation_list():
		var an := ap.get_animation(c)
		var frames := roundi(an.length * FPS)
		var loop: bool = c in k.info.get("loops", ["idle", "walk", "work"])
		if not loop:
			frames += 1
		k.clips[String(c)] = Vector2(row, frames if loop else -frames)
		row += frames
		if _bare:
			continue
		var tr := {}
		for t in an.get_track_count():
			var b := sk.find_bone(an.track_get_path(t).get_concatenated_subnames())
			if b >= 0:
				tr[[b, an.track_get_type(t)]] = t
		var start := data.size()
		data.resize(start + frames * n * 12)
		for b in n:
			var rest := sk.get_bone_rest(b)
			var back := sk.get_bone_global_rest(b).affine_inverse()
			var tp: int = tr.get([b, Animation.TYPE_POSITION_3D], -1)
			var tq: int = tr.get([b, Animation.TYPE_ROTATION_3D], -1)
			var ts: int = tr.get([b, Animation.TYPE_SCALE_3D], -1)
			for f in frames:
				var p := an.position_track_interpolate(tp, f / FPS) if tp >= 0 else rest.origin
				var q := an.rotation_track_interpolate(tq, f / FPS) if tq >= 0 else rest.basis.get_rotation_quaternion()
				var s := an.scale_track_interpolate(ts, f / FPS) if ts >= 0 else Vector3.ONE
				var m := Transform3D(Basis(q).scaled_local(s), p) * back
				var o := start + (f * n + b) * 12
				for r in 3:
					data[o + r * 4] = m.basis.x[r]
					data[o + r * 4 + 1] = m.basis.y[r]
					data[o + r * 4 + 2] = m.basis.z[r]
					data[o + r * 4 + 3] = m.origin[r]
	if _bare:
		return null
	return ImageTexture.create_from_image(Image.create_from_data(n * 3, row, false, Image.FORMAT_RGBAF, data.to_byte_array()))
