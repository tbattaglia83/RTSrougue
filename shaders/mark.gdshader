shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Everything that lies on the ground for a while. One MultiMesh for all; custom data = birth, life, kind, seed.
// Kinds as in Fx.MARKS.
#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
varying flat vec4 what;
varying flat vec4 tone;
varying flat float wide;

float hash(float n) { return fract(sin(n * 91.7) * 4375.5); }

void vertex() {
	what = INSTANCE_CUSTOM;
	tone = COLOR;
	wide = length(MODEL_MATRIX[0].xyz) * 0.5;
	float t = now - what.x;
	float k = t / max(what.y, 0.001);
	float s = (t < 0.0 || k >= 1.0) ? 0.0 : 1.0;
	if (what.z < 0.5) s *= 0.25 + 0.75 * sqrt(max(k, 0.0));
	else if (what.z < 2.5) s *= min(1.0, 0.45 + t * 5.0);
	else if (what.z > 4.5 && what.z < 5.5) s *= min(1.0, 0.3 + t * 9.0);
	VERTEX *= s;
}

void fragment() {
	float t = now - what.x;
	float k = clamp(t / what.y, 0.0, 1.0);
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float a = atan(p.y, p.x);
	float s = what.w;
	float out_ = min(1.0, (1.0 - k) * 3.0);
	vec3 c = paint(tone.rgb);
	float al = 0.0;
	float wob = 0.11 * sin(a * 2.0 + s) + 0.07 * sin(a * 3.0 + s * 2.3) + 0.045 * sin(a * 7.0 - s * 1.7);
	if (what.z < 0.5) {                      // 0 ring running outwards
		float w = min(0.12, 0.2 / wide) * (1.0 - k) + 0.01;
		al = smoothstep(1.0, 0.97, d) * smoothstep(1.0 - w, 1.0 - w * 0.3, d) * (1.0 - k * k);
		c *= 1.4;
	} else if (what.z < 1.5) {               // 1 stain, soot
		float edge = 0.62 + wob;
		al = smoothstep(edge, edge - 0.3, d);
		for (int i = 0; i < 5; i++) {
			float b = float(i) * 1.37 + s;
			al = max(al, 0.8 * smoothstep(0.11, 0.05, distance(p, vec2(cos(b), sin(b)) * (0.7 + 0.18 * sin(s * 3.0 + float(i) * 2.0)))));
		}
		al *= out_ * 0.8;
	} else if (what.z < 2.5) {               // 2 crater: a dark hollow, a rim of earth lit from the upper left
		float r = d + wob * 0.5;
		float rim = smoothstep(0.42, 0.55, r) * smoothstep(0.78, 0.6, r);
		float lit = dot(p / max(d, 0.01), normalize(vec2(-0.6, -0.8)));
		float hole = smoothstep(0.55, 0.3, r);
		float rays = smoothstep(0.5, 1.0, sin(a * 9.0 + s) * 0.5 + 0.5 + 0.3 * sin(a * 5.0 - s * 2.0)) * smoothstep(1.0, 0.6, d) * 0.5;
		vec3 earth = c * (1.0 + 0.55 * lit);
		vec3 dark = c * (0.28 - 0.14 * lit);
		c = mix(earth, dark, hole);
		al = max(max(rim, hole), rays) * out_;
	} else if (what.z < 3.5) {               // 3 where a boulder is going to land: its shadow grows, a ring closes in
		float r = mix(1.0, 0.45, k);
		float ring = smoothstep(0.05, 0.02, abs(d - r * 0.95));
		float shade = smoothstep(0.75, 0.2, d) * (0.15 + 0.5 * k);
		al = max(shade, ring * 0.85 * smoothstep(0.0, 0.1, k));
		c = mix(vec3(0.02), c * 1.3, ring);
	} else if (what.z < 4.5) {               // 4 burning oil
		float edge = 0.7 + wob;
		float net = abs(sin(p.x * 9.0 + s + sin(p.y * 7.0 + now * 2.0)) * sin(p.y * 9.0 - s + sin(p.x * 6.0 - now * 1.6)));
		al = smoothstep(edge, edge - 0.12, d) * out_;
		c = mix(vec3(0.05, 0.015, 0.0), c * 2.0, pow(1.0 - net, 5.0) * (1.0 - k) + 0.25 * smoothstep(edge - 0.18, edge, d));
	} else if (what.z < 5.5) {               // 5 cracks around a stomp
		float n = 7.0;
		float q = a / TAU * n + 0.18 * sin(d * 9.0 + s) + 0.08 * sin(d * 23.0 + s * 3.0);
		float id = floor(q + s);
		float w = (0.12 + 0.1 * hash(id)) * (1.0 - d / (0.65 + 0.35 * hash(id + 3.0)));
		al = smoothstep(0.0, 0.03, w - abs(fract(q + s) - 0.5) * d) * out_ * 0.85;
		al = max(al, smoothstep(0.24, 0.1, d + wob * 0.3) * out_ * 0.8);
		c *= 0.22;
	} else if (what.z < 6.5) {               // 6 the wide mark of a legendary item: rays that turn
		float q = abs(fract(a / TAU * 12.0 + now * 0.35) - 0.5);
		float ray = smoothstep(0.32, 0.12, q + d * 0.18) * smoothstep(1.0, 0.25, d);
		float ring = smoothstep(0.06, 0.02, abs(d - 0.9 * min(1.0, k * 6.0)));
		al = max(ray * 0.7, ring) * (1.0 - k) * smoothstep(0.0, 0.06, k + 0.03);
		c *= 1.5;
	} else {                                  // 7 blade marks, 8 steady ring under a unit
		float seg = smoothstep(0.2, 0.3, abs(fract(a / TAU * 4.0 + now * 0.25) - 0.5));
		al = smoothstep(1.0, 0.95, d) * smoothstep(0.84, 0.9, d) * (0.4 + 0.6 * seg);
		c *= 1.3;
	}
	ALBEDO = c;
	ALPHA = clamp(al * tone.a, 0.0, 1.0);
}
