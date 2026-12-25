shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Flat drawings that face the camera: blade arcs, stars where something hits, bubbles around the shielded, spirits.
// The transform holds size, turn, seed / drift / life, birth, kind. Kinds as in Fx.GLYPHS.
#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
varying float age;
varying flat float kind;
varying flat float seed;

void vertex() {
	vec3 s = MODEL_MATRIX[0].xyz;
	vec3 l = MODEL_MATRIX[2].xyz;
	float t = now - l.y;
	age = t / max(l.x, 0.001);
	kind = l.z;
	seed = s.z;
	float k = (t < 0.0 || age >= 1.0) ? 0.0 : 1.0;
	if (kind > 0.5 && kind < 2.5) k *= 0.55 + 0.45 * smoothstep(0.0, 0.25, age);
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + MODEL_MATRIX[1].xyz * t, 1.0);
	vec2 q = (UV - 0.5) * vec2(2.0, -2.0);
	v.xy += mat2(vec2(cos(s.y), sin(s.y)), vec2(-sin(s.y), cos(s.y))) * q * s.x * k;
	v.z += 0.7;
	VERTEX = v.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = (UV - 0.5) * vec2(2.0, -2.0);
	float d = length(q);
	float a = atan(q.y, q.x);
	vec3 c = paint(COLOR.rgb);
	float al = 0.0;
	if (kind < 0.5) {                        // 0 blade arc, drawn from one end to the other
		float r = length(q - vec2(-0.35, 0.0));
		float an = atan(q.y, q.x + 0.35) / 1.35;
		float w = 0.3 * (1.0 - an * an);
		float shown = step(an, age * 5.0 - 1.0) * smoothstep(age * 3.2 - 2.2, age * 3.2 - 1.4, an);
		float body = smoothstep(0.0, 0.05, w - abs(r - 1.12 + w * 0.7)) * step(abs(an), 1.0);
		al = body * shown;
		c = mix(c * 1.5, vec3(2.2), smoothstep(1.02, 1.13, r));
	} else if (kind < 1.5) {                 // 1 star of a hit
		float n = 5.0 + floor(seed * 3.0);
		float ray = abs(fract(a / TAU * n + seed) - 0.5) * 2.0;
		float edge = mix(0.28, 0.98, pow(ray, 1.8));
		float hole = smoothstep(0.45, 1.0, age) * 1.0;
		al = smoothstep(edge, edge - 0.05, d) * smoothstep(hole - 0.05, hole + 0.02, d + 0.02);
		c = mix(vec3(2.4, 2.2, 1.7), c * 1.5, smoothstep(edge * 0.35, edge * 0.7, d));
	} else if (kind < 2.5) {                 // 2 clang on a shield: a cross of light and a ring
		vec2 p = abs(q);
		float cross_ = max(smoothstep(0.09, 0.0, p.x * (0.3 + p.y)) * (1.0 - p.y), smoothstep(0.09, 0.0, p.y * (0.3 + p.x)) * (1.0 - p.x));
		float ring = smoothstep(0.07, 0.02, abs(d - 0.75 * age));
		al = max(cross_, ring * 0.7) * (1.0 - age);
		c = mix(c * 1.5, vec3(2.4), cross_ * 0.7);
	} else if (kind < 3.5) {                 // 3 bubble around whoever has a shield
		float edge = smoothstep(1.0, 0.94, d);
		float shine = smoothstep(0.16, 0.05, distance(q, vec2(-0.5, 0.56)));
		al = edge * (pow(min(d, 1.0), 16.0) * (0.4 + 0.6 * smoothstep(-0.6, 0.8, q.y)) + 0.25 * shine);
		c = mix(c * 1.3, vec3(1.9), shine);
	} else if (kind < 4.5) {                 // 4 spirit
		vec2 p = q * vec2(1.35, 1.0);
		float body = p.y > 0.25 ? length(p - vec2(0.0, 0.25)) - 0.55 : abs(p.x) - 0.55 - 0.05 * sin(p.y * 9.0 + now * 9.0);
		float hem = -0.75 + 0.14 * sin(p.x * 13.0 + now * 6.0);
		al = smoothstep(0.03, -0.03, body) * smoothstep(hem, hem + 0.08, p.y);
		float eyes = min(length((p - vec2(0.2, 0.32)) * vec2(1.3, 1.0)), length((p - vec2(-0.2, 0.32)) * vec2(1.3, 1.0))) - 0.1;
		float mouth = length((p - vec2(0.0, 0.0)) * vec2(1.0, 0.75)) - 0.12;
		c = mix(mix(vec3(1.7), c * 1.3, smoothstep(-0.35, 0.0, body)), vec3(0.03, 0.04, 0.12), smoothstep(0.03, -0.02, min(eyes, mouth)));
		al *= 0.85 * smoothstep(0.0, 0.15, age) * (1.0 - smoothstep(0.6, 1.0, age));
	} else if (kind < 5.5) {                 // 5 pillar of light
		float w = 0.35 * (1.0 - age) + 0.05;
		al = smoothstep(w, 0.0, abs(q.x)) * smoothstep(-1.0, -0.85, q.y) * smoothstep(1.0, -0.2, q.y);
		c = mix(c * 1.4, vec3(2.2), smoothstep(w * 0.5, 0.0, abs(q.x)));
	} else {                                  // 6 small star that twinkles
		float r = pow(abs(q.x), 0.55) + pow(abs(q.y), 0.55);
		al = smoothstep(1.0, 0.8, r) * (1.0 - age);
		c = mix(c * 1.5, vec3(2.3), smoothstep(0.7, 0.3, r));
	}
	ALBEDO = c;
	ALPHA = clamp(al * COLOR.a, 0.0, 1.0);
}
