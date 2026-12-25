// What the ground of a land looks like. Shared by the ground itself and by everything that grows on it.
#include "res://shaders/paint.gdshaderinc"
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap;    // soft noise, see tools/make_ground.py
uniform sampler2D height_tex : repeat_disable, filter_linear;          // two values per cell a side
uniform sampler2D splat_a : repeat_disable, filter_linear;             // road, field, burnt, forest floor
uniform sampler2D splat_b : repeat_disable, filter_linear;             // shore, length of the grass, direction of the furrows, trampled
uniform vec3 grass_a : source_color = vec3(0.2, 0.3, 0.1);
uniform vec3 grass_b : source_color = vec3(0.3, 0.4, 0.12);
uniform vec3 grass_dry : source_color = vec3(0.5, 0.45, 0.2);
uniform float dry = 0.6;
const float EDGE = 16.0;      // the land goes on this far outside the map
const float SIDE = 160.0;
const float MAP = 128.0;

float land_h(vec2 p) {
	return textureLod(height_tex, (p + EDGE) / SIDE, 0.0).r;
}

// Colour of the turf, only the big soft patches.
vec3 turf(vec2 p) {
	vec4 big = textureLod(detail_tex, p * 0.0113, 0.0);
	vec4 mid = textureLod(detail_tex, p.yx * 0.047 + 0.37, 1.0);
	vec3 c = mix(grass_a, grass_b, smoothstep(0.25, 0.75, big.r * 0.55 + mid.r * 0.45));
	return mix(c, grass_dry, smoothstep(0.5, 0.85, big.a * 0.6 + mid.a * 0.4) * dry);
}

// Wind that rolls over the land in waves; -1..1
float gust(vec2 p) {
	float slow = textureLod(detail_tex, p * 0.014 + vec2(TIME * 0.02, TIME * 0.007), 0.0).r;
	return (slow * 2.0 - 1.0) + 0.35 * sin(TIME * 2.3 + p.x * 0.9 + p.y * 0.6);
}
