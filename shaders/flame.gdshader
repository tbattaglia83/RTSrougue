shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Drawn flames: upright tongues with a hard edge, dark red outside and yellow inside. One MultiMesh for all.
// The transform holds drift / width, height, seed / life, birth, 0. Colour = outside; alpha = how strong.
#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
varying float age;
varying float seed;

void vertex() {
	vec3 s = MODEL_MATRIX[1].xyz;
	vec3 l = MODEL_MATRIX[2].xyz;
	float t = now - l.y;
	age = t / max(l.x, 0.001);
	seed = s.z;
	float k = (t < 0.0 || age >= 1.0) ? 0.0 : smoothstep(0.0, 0.18, age) * (1.0 - 0.75 * smoothstep(0.5, 1.0, age));
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * t, 1.0);
	v.x += (UV.x - 0.5) * s.x * (0.6 + 0.4 * k) * step(0.001, k);
	v.y += ((1.0 - UV.y) * s.y - 0.08 * s.y) * k;
	v.z += 0.3;
	VERTEX = v.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float y = 1.0 - UV.y;
	float t = now * 7.0 + seed * 17.0;
	float x = (UV.x - 0.5) * 2.0;
	x += (0.22 * sin(y * 5.0 - t) + 0.1 * sin(y * 11.0 - t * 1.7)) * y;
	float w = 0.72 * sqrt(max(y, 0.0) * 3.2) * pow(max(1.0 - y, 0.0), 0.85);
	w *= 1.0 + 0.22 * sin(y * 16.0 - t * 1.4 + sign(x) * 1.3) * y;
	float d = w - abs(x);
	float e = fwidth(d) * 1.2 + 0.01;
	float outer = smoothstep(0.0, e, d);
	float mid = smoothstep(0.0, e, d - 0.12 - 0.22 * y);
	float core = smoothstep(0.0, e, d - 0.27 - 0.5 * y);
	vec3 c = paint(COLOR.rgb);
	vec3 hot = mix(c, vec3(1.0, 0.85, 0.35), 0.5) * 1.7;
	ALBEDO = mix(mix(c * 1.1, hot, mid), vec3(2.2, 1.9, 1.1), core);
	ALPHA = outer * COLOR.a * (1.0 - smoothstep(0.75, 1.0, age));
}
