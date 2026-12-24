shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// Stain that a dead hive creature leaves on the ground: a ragged pool with drops around it.
instance uniform vec4 color : source_color = vec4(1.0);
instance uniform float kind = 0.0;       // any number: the shape

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float a = atan(p.y, p.x);
	float edge = 0.55 + 0.11 * sin(a * 2.0 + kind) + 0.07 * sin(a * 3.0 + kind * 2.3) + 0.045 * sin(a * 7.0 - kind * 1.7);
	float d = length(p);
	float pool = smoothstep(edge, edge - 0.06, d);
	for (int i = 0; i < 5; i++) {
		float b = float(i) * 1.37 + kind;
		vec2 q = vec2(cos(b), sin(b)) * (0.68 + 0.2 * sin(kind * 3.0 + float(i) * 2.0));
		pool = max(pool, smoothstep(0.1, 0.05, distance(p, q)));
	}
	ALBEDO = color.rgb * mix(1.35, 0.8, smoothstep(edge - 0.25, edge, d));
	ALPHA = pool * color.a;
}
