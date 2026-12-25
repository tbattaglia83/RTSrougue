shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// Ground decal: a ring with an optional fill. Used for selection, telegraphs and shockwaves.
instance uniform vec4 color : source_color = vec4(1.0);
instance uniform float width = 0.1;
instance uniform float fill = 0.0;
// 1: painted by hand, the stroke swells and runs dry
instance uniform float paint = 0.0;

void fragment() {
	float d = distance(UV, vec2(0.5)) * 2.0;
	float a = atan(UV.y - 0.5, UV.x - 0.5);
	float brush = 0.5 + 0.5 * sin(a * 2.0 + 1.9 * sin(a) + 0.7);
	float w = width * mix(1.0, 0.45 + 0.9 * brush, paint);
	float ring = smoothstep(1.0, 0.97, d) * smoothstep(1.0 - w - mix(0.04, 0.015, paint), 1.0 - w, d);
	ring *= mix(1.0, 0.72 + 0.28 * sin(a * 23.0 + d * 60.0) * (1.0 - brush), paint);
	float inner = step(d, 1.0) * fill;
	ALBEDO = color.rgb;
	ALPHA = clamp(max(ring, inner), 0.0, 1.0) * color.a;
}
