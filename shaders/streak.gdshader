shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Strips between two places that turn to the camera. The transform holds the way to the end / width, kind, seed /
// life, birth, bend. Kinds: 0 a ray, 1 lightning, 2 a flowing ribbon, 3 the tail of something fast.
#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
varying float age;
varying flat vec2 what;

void vertex() {
	vec3 way = MODEL_MATRIX[0].xyz;
	vec3 s = MODEL_MATRIX[1].xyz;
	vec3 l = MODEL_MATRIX[2].xyz;
	float t = now - l.y;
	age = t / max(l.x, 0.001);
	what = s.yz;
	float k = UV.x;
	vec3 at = MODEL_MATRIX[3].xyz + way * k + vec3(0.0, l.z * 4.0 * k * (1.0 - k), 0.0);
	vec3 side = normalize(cross(way + vec3(0.0, l.z * 4.0 * (1.0 - 2.0 * k), 0.0001), CAMERA_POSITION_WORLD - at));
	float len = length(way);
	if (s.y > 0.5 && s.y < 1.5) {
		float beat = floor(now * 22.0) + s.z * 10.0;
		float i = floor(k * 16.0 + 0.5);
		float j = fract(sin(i * 12.9 + beat * 78.2) * 437.5) - 0.5;
		at += side * j * min(1.1, len * 0.22) * sin(PI * k) * 1.6;
	} else if (s.y > 1.5 && s.y < 2.5) {
		at += side * sin(k * 12.0 - now * 11.0) * 0.16 * sin(PI * k);
	}
	float on = (t < 0.0 || age >= 1.0) ? 0.0 : 1.0;
	at += side * (UV.y - 0.5) * s.x * on;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(0.0, 0.0, 0.2) * on;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	vec3 c = paint(COLOR.rgb);
	float al;
	if (what.x > 2.5) {                      // tail
		al = (1.0 - y) * UV.x * UV.x * (1.0 - age);
		c *= 1.3;
	} else if (what.x > 1.5) {
		float flow = 0.5 + 0.5 * sin(UV.x * 20.0 - now * 16.0);
		al = smoothstep(1.0, 0.2, y) * (1.0 - age) * (0.45 + 0.55 * flow);
		c = mix(c * 1.4, vec3(2.0), smoothstep(0.5, 0.0, y) * 0.6);
	} else {
		float core = smoothstep(0.42, 0.18, y);
		al = max(pow(1.0 - y, 1.6) * 0.75, core) * (1.0 - age * age);
		c = mix(c * 1.6, vec3(2.6), core);
	}
	ALBEDO = c;
	ALPHA = clamp(al * COLOR.a, 0.0, 1.0);
}
