shader_type spatial;
render_mode specular_schlick_ggx;
// River and ponds: one flat sheet under the banks. Colour by depth, foam along the shore,
// ripples where a fish comes up. ice > 0 freezes it, lava makes it glow.
#include "res://shaders/land.gdshaderinc"
uniform sampler2D paint_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 shallow : source_color = vec3(0.3, 0.55, 0.5);
uniform vec3 deep : source_color = vec3(0.05, 0.2, 0.3);
uniform vec3 foam : source_color = vec3(0.85, 0.95, 0.95);
uniform vec3 sky : source_color = vec3(0.7, 0.8, 0.95);
uniform vec2 flow = vec2(0.6, 0.35);
uniform float ice = 0.0;
uniform float lava = 0.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wave(vec2 p) {
	return texture(detail_tex, p * 0.075 + flow * TIME * 0.03).r + texture(detail_tex, p.yx * 0.11 - flow.yx * TIME * 0.024 + 0.4).r;
}

void fragment() {
	vec2 p = wp.xz;
	float depth = wp.y - land_h(p);
	float w = wave(p);
	vec2 slope = vec2(wave(p + vec2(0.25, 0.0)), wave(p + vec2(0.0, 0.25))) - w;
	// a ring now and then
	vec2 cell = floor(p / 5.0);
	float r = fract(sin(dot(cell, vec2(41.3, 289.1))) * 7543.13);
	float t = fract(TIME * 0.13 + r);
	vec2 mid = (cell + 0.3 + 0.4 * vec2(r, fract(r * 17.0))) * 5.0;
	float d = distance(p, mid);
	float ring = smoothstep(0.12, 0.0, abs(d - t * 5.0)) * smoothstep(0.35, 0.0, t) * (1.0 - ice) * (1.0 - lava);
	vec3 c = mix(shallow, deep, smoothstep(0.05, 0.95, depth + (w - 1.0) * 0.25));
	float edge = depth + (w - 1.0) * 0.45 + sin(TIME * 1.1 + w * 5.0) * 0.04;
	float lace = smoothstep(0.13, 0.03, edge) + smoothstep(0.035, 0.0, abs(edge - 0.3)) * 0.35;
	c = mix(c, foam, clamp(lace + ring * 0.6, 0.0, 1.0) * 0.75 * (1.0 - lava));
	c = mix(c, sky, smoothstep(0.12, 0.4, slope.x + slope.y) * 0.3 * (1.0 - lava));
	// ice: pale plates with dark cracks and blown snow
	vec4 plate = texture(detail_tex, p * 0.06);
	float crack = 1.0 - smoothstep(0.02, 0.09, plate.g);
	vec3 frozen = mix(mix(deep, shallow, 0.55 + 0.45 * plate.r), foam, smoothstep(0.55, 0.75, texture(detail_tex, p * 0.045 + 0.3).a + (texture(paint_tex, p * 0.1).a - 0.5) * 0.3));
	frozen = mix(frozen, foam, crack * 0.6);
	c = mix(c, frozen, ice > 0.5 ? ice : smoothstep(0.52, 0.6, plate.r + (0.5 - depth) * 0.18) * step(0.01, ice));
	// lava: dark skin that breaks open
	vec4 skin = texture(detail_tex, p * 0.055 + flow * TIME * 0.006);
	float hot = smoothstep(0.2, 0.0, skin.g + (w - 1.0) * 0.12) + smoothstep(0.42, 0.1, depth) * 0.8;
	c = mix(c, vec3(0.05, 0.02, 0.02) * (0.6 + skin.b), lava);
	EMISSION = lava * mix(vec3(0.5, 0.04, 0.0), vec3(2.3, 0.62, 0.07), clamp(hot, 0.0, 1.0)) * clamp(hot + 0.12, 0.0, 1.0);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.2, 0.35, ice), 0.9, lava);
	SPECULAR = 0.22;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * 1.0 * (1.0 - ice), 1.0, -slope.y * 1.0 * (1.0 - ice))), 0.0)).xyz);
}
