shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Soft pillar of light over a chest: a quad that turns around its upright axis to face the camera.
instance uniform vec4 color : source_color = vec4(1.0);

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD - base));
	vec3 at = base + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, VERTEX.y * length(MODEL_MATRIX[1].xyz), 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float side = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = color.rgb;
	// UV can dip just below 0 at the edge, and the root of that is not a number
	ALPHA = side * side * pow(max(UV.y, 0.0), 1.5) * color.a;
}
