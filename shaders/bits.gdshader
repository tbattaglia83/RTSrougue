shader_type spatial;
render_mode cull_back, skip_vertex_transform;
// Solid things of a fight, one MultiMesh for each kind (see Bits): bolts in flight, and whatever is
// thrown about. Custom data = birth, life, a number, and what it is:
//   0 placed by the game; the number makes it quiver for a moment (a bolt that has just struck)
//   1 thrown: the transform holds speed / gravity, turns, rest height / yaw, size, bounce.
//     It bounces twice, ends up flat and sinks into the ground at the end of its life.
#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
uniform sampler2D col_tex : source_color, hint_default_white, filter_linear_mipmap;
varying vec4 tone;

mat3 around(vec3 a, float r) {
	float c = cos(r), s = sin(r), d = 1.0 - c;
	return mat3(vec3(c + a.x * a.x * d, a.y * a.x * d + a.z * s, a.z * a.x * d - a.y * s),
		vec3(a.x * a.y * d - a.z * s, c + a.y * a.y * d, a.z * a.y * d + a.x * s),
		vec3(a.x * a.z * d + a.y * s, a.y * a.z * d - a.x * s, c + a.z * a.z * d));
}

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	float t = now - c.x;
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	bool on = t >= 0.0 && t < c.y;
	if (c.w > 0.5) {
		vec3 v = MODEL_MATRIX[0].xyz;
		vec3 a = MODEL_MATRIX[1].xyz;
		vec3 b = MODEL_MATRIX[2].xyz;
		vec3 at = MODEL_MATRIX[3].xyz;
		float g = a.x;
		float rest = a.z * b.y;
		float t1 = (v.y + sqrt(max(0.0, v.y * v.y + 2.0 * g * (at.y - rest)))) / g;
		float up1 = b.z * (g * t1 - v.y);
		float t2 = t1 + 2.0 * up1 / g;
		float up2 = b.z * up1;
		float t3 = t2 + 2.0 * up2 / g;
		float y = rest;
		if (t < t1) y = at.y + v.y * t - 0.5 * g * t * t;
		else if (t < t2) y = rest + up1 * (t - t1) - 0.5 * g * (t - t1) * (t - t1);
		else if (t < t3) y = rest + up2 * (t - t2) - 0.5 * g * (t - t2) * (t - t2);
		at.xz += v.xz * (min(t, t1) + 0.5 * clamp(t - t1, 0.0, t2 - t1) + 0.25 * clamp(t - t2, 0.0, t3 - t2));
		at.y = y - smoothstep(c.y - 1.0, c.y, t) * (rest + 0.25 * b.y + 0.1);
		// half turns, so that flat things end up lying flat
		float turns = max(1.0, round(a.y * t3 / PI)) * PI;
		float k = 1.0 - pow(1.0 - clamp(t / t3, 0.0, 1.0), 1.5);
		mat3 m = around(normalize(vec3(cos(c.z), 0.15 * (1.0 - k), sin(c.z))), turns * k) * around(vec3(0.0, 1.0, 0.0), b.x);
		p = m * p * b.y * smoothstep(0.0, 0.03, t) + at;
		n = m * n;
	} else {
		if (c.z > 0.0) {
			mat3 q = around(vec3(1.0, 0.0, 0.0), c.z * exp(-8.0 * t) * sin(t * 70.0));
			p = q * p;
			n = q * n;
		}
		p *= smoothstep(c.y, c.y - 0.3, t);
		p = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
		n = normalize(mat3(MODEL_MATRIX) * n);
	}
	if (!on) p = vec3(0.0, -99.0, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * n;
	tone = COLOR;
}

void fragment() {
	vec3 c = paint(tone.rgb) * texture(col_tex, UV).rgb;
	ALBEDO = c;
	EMISSION = c * (0.1 + (1.0 - tone.a) * 2.4);
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
}
