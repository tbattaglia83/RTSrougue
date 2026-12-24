shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Full-screen quad: finds each pixel's place in the world and darkens it by the fog-of-war map.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform float map_size = 128.0;
uniform vec3 fog_col : source_color = vec3(0.02, 0.025, 0.045);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	vec2 uv = w.xz / map_size;
	float seen = texture(fog_tex, uv).r;
	vec2 e = max(abs(uv - 0.5) - 0.5, 0.0) * map_size;
	seen *= 1.0 - smoothstep(0.0, 6.0, max(e.x, e.y));
	ALBEDO = fog_col;
	ALPHA = clamp(1.0 - seen, 0.0, 0.93);
}
