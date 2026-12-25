shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Full-screen quad for the fog of war. Land nobody has seen lies under drifting cloud, with a hint
// of what is below; land that was seen before is dim and pale. Also draws the shadows of clouds.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D fog_tex : filter_linear_mipmap, repeat_disable;     // its first mipmap is the soft version
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;      // see tools/make_ground.py
uniform float map_size = 128.0;
uniform vec3 cloud_lit : source_color = vec3(0.78, 0.76, 0.74);
uniform vec3 cloud_shade : source_color = vec3(0.3, 0.36, 0.46);
uniform vec3 dim_tint : source_color = vec3(0.66, 0.7, 0.8);
uniform float cloud_height = 2.6;
uniform float thin = 0.55;               // cover of the thinnest places
uniform float mist = 0.0;                // low fog that drifts over land in sight
uniform vec3 mist_col : source_color = vec3(0.6, 0.7, 0.65);
uniform float shadows = 0.34;            // how dark the shadows of clouds are

// Smooth (B-spline) read of the coarse map: plain filtering shows its squares as steps.
float fog_at(vec2 uv) {
	vec2 size = vec2(textureSize(fog_tex, 1));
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
	return mix(mix(textureLod(fog_tex, a, 1.0).r, textureLod(fog_tex, vec2(b.x, a.y), 1.0).r, k.x),
			mix(textureLod(fog_tex, vec2(a.x, b.y), 1.0).r, textureLod(fog_tex, b, 1.0).r, k.x), k.y);
}

float seen_at(vec2 p) {
	vec2 uv = p / map_size;
	vec2 e = max(abs(uv - 0.5) - 0.5, 0.0) * map_size;
	return fog_at(clamp(uv, 0.0, 1.0)) * (1.0 - smoothstep(0.0, 6.0, max(e.x, e.y)));
}

// the same, but plainly filtered: good enough for a cloud
float seen_soft(vec2 p) {
	vec2 uv = p / map_size;
	vec2 e = max(abs(uv - 0.5) - 0.5, 0.0) * map_size;
	return textureLod(fog_tex, clamp(uv, 0.0, 1.0), 1.0).r * (1.0 - smoothstep(0.0, 6.0, max(e.x, e.y)));
}

float cloud(vec2 p) {
	vec2 t = vec2(TIME * 0.0032, TIME * 0.0013);
	float n = texture(noise_tex, p * 0.0085 + t).r * 0.5 + texture(noise_tex, p.yx * 0.021 - t * 1.7 + 0.31).a * 0.32;
	return n + texture(noise_tex, p * 0.057 + t * 3.0).r * 0.18;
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
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 dir = w - eye;
	vec2 wob = vec2(texture(noise_tex, w.xz * 0.06).r, texture(noise_tex, w.zx * 0.06 + 0.4).r) - 0.5;
	float seen = seen_at(w.xz + wob * 5.0);

	// shadows of clouds that drift over the land
	vec2 s = w.xz + w.y * vec2(-1.2, 0.2) + vec2(TIME * 0.9, TIME * 0.35);
	float shade = smoothstep(0.52, 0.66, texture(noise_tex, s * 0.0062).r * 0.75 + texture(noise_tex, s * 0.023).r * 0.25) * shadows;

	// seen before: pale and dim
	float dim = smoothstep(0.96, 0.5, seen);
	vec3 dim_col = vec3(0.0);
	float a = 0.0;
	vec3 puff = vec3(0.0);
	vec2 p = eye.xz + dir.xz * (eye.y - cloud_height) / max(eye.y - w.y, 0.1);
	float over = seen_soft(p);
	if (min(seen, over) < 0.97) {
		vec3 under = texture(screen_tex, SCREEN_UV).rgb;
		float grey = dot(under, vec3(0.3, 0.55, 0.15));
		dim_col = mix(under, vec3(grey), 0.55) * dim_tint;
		// never seen: cloud. It floats above the ground, so its edge moves against what is below
		if (min(seen, over) < 0.46) {
			float n = cloud(p);
			float lost = 1.0 - smoothstep(0.09, 0.37, mix(seen, over, 0.65) + (n - 0.5) * 0.16);
			a = smoothstep(0.0, 0.7, lost * (0.75 + n * 0.7)) * mix(thin, 0.97, smoothstep(0.36, 0.62, n));
			// lit from the side of the sun, softly
			float lit = clamp(0.5 + (n - cloud(p + vec2(-3.0, 0.8))) * 2.2 + (n - 0.5) * 0.7, 0.0, 1.0);
			puff = mix(cloud_shade, cloud_lit, lit);
			dim_col *= 1.0 - 0.45 * lost;      // what lies below is in the shade of the cloud
		}
	}
	if (mist > 0.0) {      // banks of fog close to the ground: trees and towers stick out of them
		vec2 t = vec2(TIME * 0.006, TIME * 0.0022);
		float m = texture(noise_tex, w.xz * 0.0125 + t).r * 0.65 + texture(noise_tex, w.zx * 0.034 - t * 1.6).a * 0.35;
		m = smoothstep(0.42, 0.78, m) * (0.7 + 0.6 * texture(noise_tex, w.xz * 0.09 - t * 3.0).r) * smoothstep(3.2, -0.3, w.y) * mist * (1.0 - a);
		puff = (puff * a + mist_col * mix(0.62, 1.0, seen) * m) / max(a + m, 0.001);
		a += m;
	}
	float rest = 1.0 - a;
	ALPHA = 1.0 - rest * (1.0 - dim) * (1.0 - shade);
	ALBEDO = (puff * a + rest * (dim_col * dim + (1.0 - dim) * vec3(0.02, 0.03, 0.06) * shade)) / max(ALPHA, 0.001);
}
