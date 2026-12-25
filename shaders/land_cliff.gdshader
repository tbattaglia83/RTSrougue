shader_type spatial;
render_mode specular_disabled;
// The rock face round raised land. Its relief and shade are baked from sculpted blocks, see
// tools/make_rock_wall.py. UV.x runs along the wall, UV.y from the foot (0) to the rim (1) and on
// into the turf. COLOR.r = 1: grass that hangs over the rim.
#include "res://shaders/land.gdshaderinc"
uniform sampler2D wall_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D paint_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_a : source_color;
uniform vec3 rock_b : source_color;
uniform vec3 cover_a : source_color;
uniform vec3 cover_b : source_color;
uniform float cover = 1.0;
uniform float strata = 0.0;                // bands of colour, as in a canyon
uniform vec3 band : source_color = vec3(0.8, 0.5, 0.3);
uniform vec3 tip : source_color = vec3(0.6, 0.65, 0.25);
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
	if (COLOR.r > 0.5) VERTEX.xz += vec2(0.08, 0.05) * gust(wp.xz) * COLOR.g;
}

void fragment() {
	vec3 n = normalize(wn);
	vec4 brush = texture(paint_tex, wp.xz * 0.105);
	float soft = texture(detail_tex, wp.xz * 0.11 + wp.y * 0.05).r;
	vec3 grass = turf(wp.xz) * mix(0.55, 1.3, brush.r);
	if (COLOR.r > 0.5) {
		ALBEDO = mix(turf(wp.xz) * 0.55, mix(turf(wp.xz) * 1.25, tip, 0.35), COLOR.g);
		n = normalize(n + vec3(0.0, 1.2, 0.0));
	} else {
		vec4 t = texture(wall_tex, vec2(UV.x, 1.0 - clamp(UV.y, 0.01, 0.985)));
		vec3 along = normalize(cross(vec3(0.0, 1.0, 0.0), n));
		vec3 upward = cross(n, along);
		vec2 d = (t.rg * 2.0 - 1.0) * 1.15;
		vec3 m = normalize(along * d.x + upward * d.y + n * max(0.25, sqrt(max(0.0, 1.0 - dot(d, d) * 0.7))));
		float layer = sin(wp.y * 5.2 + soft * 3.0) * 0.5 + 0.5;
		vec3 light = mix(rock_b, band, strata * smoothstep(0.35, 0.65, layer));
		vec3 c = mix(rock_a * 0.35, light * 1.25, smoothstep(0.02, 0.85, t.b)) * mix(0.82, 1.14, texture(paint_tex, vec2(UV.x * 1.6, wp.y * 0.2)).b);
		c *= mix(0.55, 1.0, smoothstep(0.0, 0.35, UV.y));
		// moss, snow or dust on what looks up
		float on = smoothstep(0.35, 0.75, t.a + (soft - 0.5) * 0.9 + (brush.r - 0.5) * 0.3) * cover;
		c = mix(c, mix(cover_a, cover_b, brush.r) * mix(0.75, 1.15, soft), clamp(on, 0.0, 1.0) * 0.85);
		// turf comes down over the rim in tongues
		float hang = smoothstep(0.0, 0.05, UV.y - 0.985 + 0.2 * smoothstep(0.35, 0.8, texture(paint_tex, vec2(UV.x * 1.3, 0.3)).r) * step(0.01, cover));
		ALBEDO = mix(c, grass, hang);
		n = normalize(mix(m, n, hang * 0.8));
	}
	ROUGHNESS = 0.92;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
