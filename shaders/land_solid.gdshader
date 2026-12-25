shader_type spatial;
render_mode specular_disabled;
// Rocks, ruins, bridges and other solid things of the land. Vertex alpha 0 marks a glowing face.
#include "res://shaders/paint.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D paint_tex : repeat_enable, filter_linear_mipmap;     // see tools/make_land_tex.py
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap;
uniform float grain = 0.35;              // brushwork in the surface
uniform float stone = 0.0;               // cracks and ledges of rock
uniform vec3 cover_a : source_color = vec3(0.2, 0.3, 0.1);     // moss, snow or ash that lies on top
uniform vec3 cover_b : source_color = vec3(0.3, 0.4, 0.15);
uniform float cover = 0.0;
uniform float settle = 0.0;              // more: it also lies on slanting faces, but never on gold
varying vec3 wp;
varying float flick;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Godot turns the normals of a MultiMesh with the plain instance matrix, wrong for stretched ones
	NORMAL /= vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2]));
	float t = TIME * 7.0 + MODEL_MATRIX[3].x * 3.0 + VERTEX.x * 4.0;
	flick = 1.0 + 0.16 * sin(t) + 0.1 * sin(t * 2.3 + 1.0);
}

void fragment() {
	vec3 raw = paint(COLOR.rgb);
	vec3 c = raw * tint;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 an = abs(n);
	vec2 side = an.x > an.z ? wp.zy : wp.xy;
	vec4 st = texture(paint_tex, side * vec2(0.17, 0.2));
	vec4 tp = texture(paint_tex, wp.xz * 0.17);
	vec4 t = mix(st, tp, smoothstep(0.55, 0.8, an.y));
	c *= mix(1.0, mix(0.62, 1.3, t.b), stone) * (1.0 + grain * (t.g - 0.5) * 0.6);
	float soft = texture(detail_tex, wp.xz * 0.11 + wp.y * 0.05).r;
	float on = smoothstep(0.62, 0.82, n.y + settle * (1.0 - smoothstep(0.12, 0.3, raw.r - raw.b)) + (tp.r - 0.5) * 0.35 + (soft - 0.5) * 0.7) * cover;
	c = mix(c, mix(cover_a, cover_b, soft) * mix(0.6, 1.3, tp.r), on);
	ALBEDO = c * COLOR.a;
	EMISSION = raw * (1.0 - COLOR.a) * 2.3 * flick;
	ROUGHNESS = 0.92;
}
