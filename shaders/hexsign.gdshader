shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// How far a Hex totem reaches: signs that somebody painted on the ground, all the way round.
// Old paint, so earth shows through; what is fresh glows a little, and the glow wanders.
uniform float radius = 11.0;             // metres
uniform vec4 tint : source_color = vec4(0.52, 0.86, 0.22, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float ink(float d, float w) { return smoothstep(w + 0.035, w - 0.02, abs(d)); }
float seg(vec2 p, vec2 a, vec2 b) {
	vec2 q = b - a;
	return length(p - a - q * clamp(dot(p - a, q) / dot(q, q), 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * radius;
	float a = atan(p.y, p.x) / TAU + 0.5;
	float r = length(p) + 0.14 * (noise(p * 0.8) - 0.5);
	float d = r - (radius - 0.75);
	float n = floor(radius * 2.6);
	float cell = a * n;
	float id = floor(cell);
	vec2 q = vec2((fract(cell) - 0.5) * TAU * radius / n, d);
	float lean = (hash(vec2(id, 3.0)) - 0.5) * 0.5;
	q = mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * q;
	float kind = floor(hash(vec2(id, 9.0)) * 5.0);
	vec2 m = vec2(abs(q.x), q.y);
	float s;
	if (kind < 1.0) s = max(ink(length(q * vec2(0.75, 1.35)) - 0.3, 0.06), smoothstep(0.13, 0.08, length(q)));          // an eye
	else if (kind < 2.0) s = max(ink(seg(m, vec2(0.34, 0.34), vec2(0.0, -0.4)), 0.07), ink(seg(m, vec2(0.0, 0.3), vec2(0.0, 0.02)), 0.06)); // a fang
	else if (kind < 3.0) s = min(1.0, ink(seg(q, vec2(-0.35, 0.36), vec2(-0.18, -0.36)), 0.06) + ink(seg(q, vec2(-0.05, 0.4), vec2(0.05, -0.4)), 0.07) + ink(seg(q, vec2(0.24, 0.36), vec2(0.34, -0.3)), 0.06)); // claws
	else if (kind < 4.0) s = max(ink(q.x + 0.22 * (abs(fract(q.y * 1.7) - 0.5) * 4.0 - 1.0), 0.09) * step(abs(q.y), 0.42), 0.0);     // lightning
	else s = min(1.0, max(smoothstep(0.24, 0.19, length(q + vec2(0.0, 0.1))), ink(seg(m, vec2(0.16, 0.12), vec2(0.27, 0.42)), 0.05) + ink(seg(q, vec2(0.0, 0.14), vec2(0.0, 0.46)), 0.05)));       // a paw
	s *= step(0.12, hash(vec2(id, 5.0)));
	float band = ink(d - 0.66 + 0.05 * sin(a * 190.0), 0.05) * smoothstep(0.3, 0.42, noise(vec2(a * 70.0, 2.0)));
	float wear = smoothstep(0.14, 0.36, 0.65 * noise(p * 2.1) + 0.35 * noise(p * 9.0));
	float mark = max(s, band) * wear;
	float wander = 0.5 + 0.5 * sin(a * TAU * 3.0 - TIME * 0.7);
	float haze = exp(-pow(max(0.0, abs(d) - 0.1), 2.0) * 2.2) * 0.16 * (0.4 + 0.6 * wander) * (0.5 + noise(p * 0.9 + TIME * 0.15));
	vec3 c = tint.rgb;
	ALBEDO = mix(c * 0.5, c * (0.55 + 0.75 * wander), mark);
	ALPHA = clamp(mark * 0.85 + haze, 0.0, 1.0);
}
