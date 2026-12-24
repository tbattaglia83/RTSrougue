shader_type spatial;
render_mode specular_disabled;
// Rocks and small props, drawn as MultiMeshes. Vertex alpha 0 marks a glowing face.
#include "res://shaders/paint.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap;    // see ground.gdshader
uniform float detail = 0.0;              // stone grain and dark streaks
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Godot turns the normals of a MultiMesh with the plain instance matrix. That is wrong for
	// rocks that are stretched sideways, and made flat tops as dark as walls.
	NORMAL /= vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2]));
}

void fragment() {
	vec3 raw = paint(COLOR.rgb);
	vec3 c = raw * tint;
	if (detail > 0.0) {
		vec4 side = texture(detail_tex, vec2(wp.x + wp.z, wp.y * 2.4) * 0.13);
		vec4 top = texture(detail_tex, wp.xz * 0.17);
		vec3 n = abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec4 t = mix(side, top, smoothstep(0.5, 0.8, n.y));
		c *= 1.0 + detail * ((t.b - 0.5) * 0.7 + (t.r - 0.5) * 0.7 - (1.0 - smoothstep(0.01, 0.07, t.g)) * 0.3);
	}
	ALBEDO = c * COLOR.a;
	EMISSION = raw * (1.0 - COLOR.a) * 0.9;
	ROUGHNESS = 0.95;
}
