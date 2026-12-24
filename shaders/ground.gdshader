shader_type spatial;
// Calm ground: two close base colours in big soft patches, fine grain, thin cracks,
// and one accent (sand ripples, snow, puddles, embers, veins) that differs per stage.
// detail_tex: r = soft clouds, g = distance to a crack, b = grain, a = second clouds.
#include "res://shaders/paint.gdshaderinc"
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform vec3 col_c : source_color;       // accent patches
uniform float accent = 0.35;             // share of ground covered by the accent
uniform float accent_soft = 0.06;
uniform float accent_shine = 0.0;
uniform float ripples = 0.0;
uniform float crack = 0.25;              // darkness of the cracks
uniform vec3 crack_glow : source_color = vec3(0.0);
uniform float grain = 0.22;
uniform float bump = 0.3;                // how much light picks out dunes, stones and crack edges
uniform vec4 creep[14]; // xy = centre, z = radius
uniform int creep_count = 0;
varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Height of the ground, only for lighting: soft swells, small stones and sunken cracks.
float height_at(vec2 p) {
	vec4 mid = texture(detail_tex, p.yx * 0.047 + 0.37);
	vec4 near = texture(detail_tex, p * 0.19);
	float wave = sin(p.x * 2.1 + p.y * 3.4 + (mid.a - 0.5) * 9.0);
	return mid.r * 1.1 + near.r * 0.11 + smoothstep(0.0, 0.09, mid.g) * 0.06 * smoothstep(0.35, 0.65, mid.r) + wave * ripples * 0.05;
}

void fragment() {
	vec4 big = texture(detail_tex, wp * 0.0113);
	vec4 mid = texture(detail_tex, wp.yx * 0.047 + 0.37);
	vec4 near = texture(detail_tex, wp * 0.19);
	float fine = near.b - 0.5;
	vec3 c = mix(col_a, col_b, smoothstep(0.3, 0.7, big.r * 0.7 + mid.r * 0.3));
	float wave = sin(wp.x * 2.1 + wp.y * 3.4 + (mid.a - 0.5) * 9.0);
	float patch_n = big.a * 0.62 + mid.a * 0.38;
	float edge = 1.0 - accent;
	float acc = smoothstep(edge - accent_soft, edge + accent_soft, patch_n + fine * 0.12);
	float lines = 1.0 - smoothstep(0.01, 0.06, mid.g);
	lines *= smoothstep(0.35, 0.65, mid.r) * (1.0 - acc);
	c *= 1.0 - lines * crack;
	c = mix(c, col_c, acc);
	c *= 1.0 + fine * grain + wave * ripples * 0.07 * (0.4 + acc);
	vec3 glow = crack_glow * lines * smoothstep(0.45, 0.7, big.a) * (1.0 - smoothstep(0.0, 0.035, mid.g));
	// hive growth around enemy buildings
	float cr = 0.0;
	for (int i = 0; i < creep_count; i++) {
		float d = distance(wp, creep[i].xy) + (mid.r - 0.5) * 7.0 + (near.r - 0.5) * 1.6;
		cr = max(cr, 1.0 - smoothstep(creep[i].z - 0.7, creep[i].z, d));
	}
	float vein = 1.0 - smoothstep(0.02, 0.16, texture(detail_tex, wp * 0.1).g);
	vec3 creep_col = mix(vec3(0.24, 0.185, 0.26), vec3(0.37, 0.23, 0.35), vein * 0.8) * (1.0 + fine * 0.3);
	c = mix(c, paint(creep_col), cr);
	ALBEDO = c;
	float h = height_at(wp);
	vec2 slope = vec2(height_at(wp + vec2(0.12, 0.0)) - h, height_at(wp + vec2(0.0, 0.12)) - h) / 0.12;
	slope *= 1.0 - 0.85 * acc * min(1.0, accent_shine * 2.0) * (1.0 - cr);     // puddles and ice lie flat
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(vec3(-slope.x, 1.0 / bump, -slope.y)));
	EMISSION = glow * (1.0 - cr);
	ROUGHNESS = mix(mix(0.95, 0.35, acc * accent_shine), 0.55, cr);
	SPECULAR = mix(mix(0.1, 0.5, acc * accent_shine), 0.3, cr);
}
