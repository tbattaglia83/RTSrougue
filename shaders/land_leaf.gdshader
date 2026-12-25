shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;
// Trees and bushes. UV2 = place on the leaf texture, 0 for bark. UV.x = how far the wind moves a point, UV.y = a random number per leaf.
#include "res://shaders/paint.gdshaderinc"
uniform sampler2D leaf_tex : repeat_disable, filter_linear_mipmap;    // see tools/make_leaf_tex.py
uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 cover_col : source_color = vec3(0.9, 0.95, 1.0);  // snow or ash on the branches
uniform float cover = 0.0;
uniform float vary = 0.14;               // how much one tree differs from the next
varying vec3 look;
varying float up;
uniform sampler2D veil_tex : repeat_disable, filter_nearest, hint_default_black;   // 1: somebody stands behind this tree
instance uniform float shake = 0.0;      // 1 when an axe hits, below 0: falling, keeps its leaves

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float g = textureLod(detail_tex, root.xz * 0.014 + vec2(TIME * 0.02, TIME * 0.007), 0.0).r * 2.0 - 1.0;
	float flutter = sin(TIME * (2.2 + UV.y * 2.5) + UV.y * 6.28 + at.x * 1.7);
	vec3 push = vec3(0.8, 0.0, 0.4) * (g + 0.4) * UV.x * 1.1 + vec3(flutter, flutter * 0.6, flutter * 0.7) * UV.x * 0.22;
	push += vec3(sin(TIME * 46.0), 0.0, cos(TIME * 41.0)) * max(shake, 0.0) * UV.x * 0.6;
	at += push;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	float r1 = fract(sin(dot(root.xz, vec2(12.98, 78.23))) * 43758.5);
	float r2 = fract(r1 * 57.31);
	look = vec3(1.0) + vec3((r1 - 0.5) * 1.3, (r2 - 0.5) * 0.7, -(r1 - 0.5) * 0.5) * vary * 1.6;
	// leaves drop out one by one, so that trunk and a few leaves are left in front of a unit
	float thin = textureLod(veil_tex, root.xz / 128.0, 0.0).r * 0.95 * step(0.0, shake);
	if (UV.y > 0.005 && UV.y < thin) VERTEX = vec3(0.0, -60.0, 0.0);
	NORMAL = normalize(NORMAL);
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	vec3 c = paint(COLOR.rgb) * tint * look;
	bool card = UV2.x > 0.005;
	float grey = 1.0;                      // needles stay visible under the snow
	if (card) {
		vec4 t = texture(leaf_tex, UV2);
		if (t.a < 0.42) discard;
		c *= t.r * t.r * 0.8 + 0.12;
		grey = 0.55 + 0.7 * t.r;
	}
	float on = smoothstep(0.2, 0.75, up + (UV.y - 0.5) * 0.5) * step(0.001, UV.x);
	if (!card && UV.y > 0.005) on = 0.55 + 0.45 * smoothstep(-0.2, 0.6, up);     // the core between the branches: no dark holes in the snow
	else if (!card) on = max(on, 0.3 * step(0.1, up + 0.45));                    // frost on the bark
	c = mix(c, cover_col * (0.75 + 0.4 * UV.y) * grey, cover * on);
	ALBEDO = c * COLOR.a;
	EMISSION = paint(COLOR.rgb) * (1.0 - COLOR.a) * 2.4 + c * cover_col * cover * on * 0.09;      // lanterns
	if (!FRONT_FACING && !card) NORMAL = -NORMAL;
	BACKLIGHT = c * 0.35 * step(0.001, UV.x);
	ROUGHNESS = 0.85;
}
