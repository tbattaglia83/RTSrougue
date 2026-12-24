shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Full-screen quad: finds each pixel's place in the world and darkens it by the fog-of-war map.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform float map_size = 128.0;
uniform vec3 fog_col : source_color = vec3(0.115, 0.14, 0.19);   // never seen: dark blue-grey
uniform vec3 dim_col : source_color = vec3(0.03, 0.04, 0.07);     // seen before: just darker

// Smooth (B-spline) read of the coarse map: plain filtering shows its squares as steps.
float fog_at(vec2 uv) {
	vec2 size = vec2(textureSize(fog_tex, 0));
	vec2 p = uv * size - 0.5;
	vec2 f = fract(p);
	p -= f;
	vec2 g = 1.0 - f;
	vec2 w0 = g * g * g / 6.0;
	vec2 w1 = 2.0 / 3.0 - f * f * (2.0 - f) * 0.5;
	vec2 w2 = 2.0 / 3.0 - g * g * (2.0 - g) * 0.5;
	vec2 w3 = f * f * f / 6.0;
	vec2 a = (p - 0.5 + w1 / (w0 + w1)) / size;
	vec2 b = (p + 1.5 + w3 / (w2 + w3)) / size;
	vec2 k = w2 + w3;
	return mix(mix(texture(fog_tex, a).r, texture(fog_tex, vec2(b.x, a.y)).r, k.x),
			mix(texture(fog_tex, vec2(a.x, b.y)).r, texture(fog_tex, b).r, k.x), k.y);
}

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
	float seen = fog_at(uv);
	vec2 e = max(abs(uv - 0.5) - 0.5, 0.0) * map_size;
	seen *= 1.0 - smoothstep(0.0, 6.0, max(e.x, e.y));
	ALBEDO = mix(fog_col, dim_col, smoothstep(0.1, 0.42, seen));
	ALPHA = clamp((1.0 - seen) * 1.06, 0.0, 0.985);
	#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALPHA = 1.0 - pow(1.0 - ALPHA, 2.0);     // blending in linear light lets more shine through
	#endif
}
