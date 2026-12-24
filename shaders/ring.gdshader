shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// Ground decal: a ring with an optional fill. Used for selection, telegraphs and shockwaves.
instance uniform vec4 color : source_color = vec4(1.0);
instance uniform float width = 0.1;
instance uniform float fill = 0.0;

void fragment() {
	float d = distance(UV, vec2(0.5)) * 2.0;
	float ring = smoothstep(1.0, 0.97, d) * smoothstep(1.0 - width - 0.04, 1.0 - width, d);
	float inner = step(d, 1.0) * fill;
	ALBEDO = color.rgb;
	ALPHA = clamp(max(ring, inner), 0.0, 1.0) * color.a;
}
