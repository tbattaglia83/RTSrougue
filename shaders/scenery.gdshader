shader_type spatial;
render_mode specular_disabled;
// Rocks and small props, drawn as MultiMeshes. Vertex alpha 0 marks a glowing face.
#include "res://shaders/paint.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	vec3 c = paint(COLOR.rgb);
	ALBEDO = c * tint * COLOR.a;
	EMISSION = c * (1.0 - COLOR.a) * 0.9;
	ROUGHNESS = 0.95;
}
