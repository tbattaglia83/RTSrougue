shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_add;
// The glowing ring round a main building: two hand-drawn lines with made-up marks between them.
instance uniform vec4 color : source_color = vec4(0.25, 0.65, 1.0, 1.0);
instance uniform float radius = 7.0;       // in metres, like all sizes here

float line(float d, float w) {
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + 0.035, abs(d));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * radius;
	float r = length(p);
	float a = atan(p.y, p.x);
	float wob = 0.035 * sin(a * 7.0) + 0.02 * sin(a * 17.0 + 2.0);
	float d = r + wob - (radius - 0.55);       // 0 = middle of the band
	float ink = max(line(d - 0.36, 0.07), line(d + 0.36, 0.07));
	float n = 32.0;
	float cell = (a / TAU + 0.5) * n;
	float kind = mod(floor(cell), 4.0);
	vec2 q = vec2((fract(cell) - 0.5) * TAU * radius / n, d);
	float mark = kind < 0.5 ? line(length(q - vec2(0.0, -0.05)) - 0.17, 0.06) * step(q.y, 0.03)
		: kind < 1.5 ? 1.0 - smoothstep(0.06, 0.09, length(q))
		: kind < 2.5 ? max(line(abs(q.x) * 0.8 + q.y - 0.12, 0.07), line(abs(q.x) * 0.8 + q.y + 0.1, 0.07)) * step(abs(q.x), 0.19)
		: line(q.x, 0.06) * step(abs(q.y), 0.17);
	ink = max(ink, mark);
	float haze = exp(-d * d * 5.0) * 0.10;
	ALBEDO = color.rgb;
	ALPHA = (ink * 0.95 + haze) * color.a * (0.9 + 0.1 * sin(TIME * 1.5));
}
