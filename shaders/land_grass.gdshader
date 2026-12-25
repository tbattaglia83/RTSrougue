shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;
// Grass, crops and flowers. One square of blades is drawn again and again; where the ground has
// no grass the blades shrink to nothing. They sway, and lie down under feet, wheels and walls.
#include "res://shaders/land.gdshaderinc"
uniform sampler2D press_tex : repeat_disable, filter_linear;   // 1 where something stands
uniform int kind = 0;          // 0 grass, 1 crop, 2 flowers
uniform float tall = 1.0;
uniform vec3 tip : source_color = vec3(0.6, 0.65, 0.25);
uniform vec3 crop_a : source_color = vec3(0.6, 0.42, 0.12);
uniform vec3 crop_b : source_color = vec3(0.95, 0.75, 0.32);
uniform vec3 flower_a : source_color = vec3(0.5, 0.25, 0.6);
uniform vec3 flower_b : source_color = vec3(0.85, 0.2, 0.12);
uniform vec3 flower_c : source_color = vec3(0.95, 0.92, 0.8);
uniform float flower_share = 0.5;
varying vec3 col;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 p = root.xz;
	vec4 a = textureLod(splat_a, p / MAP, 0.0);
	vec4 b = textureLod(splat_b, p / MAP, 0.0);
	vec4 mid = textureLod(detail_tex, p.yx * 0.047 + 0.37, 0.0);
	float rnd = fract(sin(dot(p, vec2(12.98, 78.23))) * 43758.5);
	float inside = step(max(abs(p.x - 64.0), abs(p.y - 64.0)), 68.0);
	float h = land_h(p);
	float field = smoothstep(0.55, 0.7, a.g);
	float size;
	if (kind == 1) {
		size = field * (0.8 + 0.4 * rnd) * smoothstep(0.02, 0.2, fract(mid.a * 7.0) + 0.1);
	} else {
		float bare = max(smoothstep(0.25, 0.5, a.r + (mid.r - 0.5) * 0.4), smoothstep(0.35, 0.75, b.a + (mid.r - 0.5) * 0.7));
		size = b.g * 1.6 * (1.0 - bare) * (1.0 - field) * (1.0 - smoothstep(0.2, 0.55, a.b)) * (1.0 - 0.7 * smoothstep(0.3, 0.6, b.r));
		size *= 0.55 + 0.65 * rnd + 0.5 * (mid.a - 0.5);
		if (kind == 2) {
			vec4 far = textureLod(detail_tex, p * 0.031 + 0.13, 0.0);
			float patch_ = smoothstep(1.0 - flower_share * 0.7, 1.1 - flower_share * 0.7, far.r * 0.6 + mid.r * 0.4 + (rnd - 0.5) * 0.16);
			size = min(size, 1.0) * patch_;
		}
	}
	float press = textureLod(press_tex, p / MAP, 0.0).r;
	size *= inside * step(-0.15, h);
	if (size < 0.12) size = 0.0;
	vec3 v = mat3(MODEL_MATRIX) * VERTEX * tall;
	float up = UV.y;             // 0 at the root, 1 at the tip
	v.y *= size * mix(1.0, 0.16, press);
	v.xz *= min(size * 1.6, 1.0) * mix(1.0, 1.7, press);
	float g = gust(p);
	v.xz += (vec2(0.75, 0.35) * g * 0.26 + vec2(0.12, 0.05)) * up * up * size * tall * (1.0 - press);
	vec3 at = root + v;
	at.y += h;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	if (size <= 0.0) VERTEX = vec3(0.0, -50.0, 0.0);
	NORMAL = normalize(vec3(v.x * 0.25, 1.0, v.z * 0.25));
	vec3 ground = turf(p);
	if (kind == 1) {
		col = mix(crop_a * 0.55, mix(crop_a, crop_b, rnd * 0.5 + 0.5 * mid.r), smoothstep(0.0, 0.85, up)) * (1.0 + 0.16 * g * up);
	} else {
		col = ground * mix(0.5, 1.25, up);
		col = mix(col, mix(ground * 1.3, tip, 0.5), up * up * (0.35 + 0.5 * rnd)) * (1.0 + 0.2 * g * up);
		if (kind == 2 && COLOR.r > 0.5) {
			float pick = textureLod(detail_tex, p * 0.021 + 0.7, 0.0).a;
			vec3 f = pick < 0.5 ? flower_a : (pick < 0.72 ? flower_c : flower_b);
			col = f * mix(0.65, 1.2, COLOR.g) * (0.8 + 0.4 * rnd);
		}
	}
}

void fragment() {
	ALBEDO = col;
	ROUGHNESS = 0.8;
	if (!FRONT_FACING) NORMAL = -NORMAL;      // both sides are lit like the ground
}
