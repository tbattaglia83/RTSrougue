shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
// Soft glow round a lamp, so that it is seen through mist. INSTANCE_CUSTOM = colour, a = size.
varying vec3 col;

void vertex() {
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float flick = 1.0 + 0.07 * sin(TIME * 7.0 + MODEL_MATRIX[3].x * 5.0);
	v.xy += VERTEX.xy * INSTANCE_CUSTOM.a * 10.0 * flick;
	v.z += 1.0;
	VERTEX = v.xyz;
	col = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	float d = max(0.0, 1.0 - length(UV * 2.0 - 1.0));
	ALBEDO = col * (d * d * 0.55 + pow(d, 7.0) * 1.6);
}
