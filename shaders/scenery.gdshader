shader_type spatial;
render_mode specular_disabled;
// Rocks and small props, drawn as MultiMeshes. Vertex alpha 0 marks a glowing face.
uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	ALBEDO = COLOR.rgb * tint * COLOR.a;
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 0.9;
	ROUGHNESS = 0.95;
}
