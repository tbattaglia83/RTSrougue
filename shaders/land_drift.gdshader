shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, blend_mix, unshaded, skip_vertex_transform;
// Things that float in the air around the camera: leaves, snow, embers, wisps. They wrap round in a
// box that follows the camera, so a few hundred are enough for the whole land.
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform vec3 middle = vec3(0.0);
uniform vec3 box = vec3(60.0, 12.0, 44.0);
uniform vec3 speed = vec3(1.0, -0.6, 0.4);
uniform float sway = 1.0;
uniform float size = 0.12;
uniform vec4 col_a : source_color = vec4(1.0);
uniform vec4 col_b : source_color = vec4(1.0);
uniform float flat_ = 0.0;       // 1: a tumbling leaf, 0: a soft dot
uniform float bright = 1.0;
uniform float pulse = 0.0;
uniform float streak = 1.0;      // rain: that much longer than wide
varying vec4 col;

void vertex() {
	vec4 r = INSTANCE_CUSTOM;
	float t = TIME;
	vec3 p = r.xyz * box + speed * t * (0.6 + 0.8 * r.w);
	p += vec3(sin(t * (0.7 + r.w) + r.x * 40.0), sin(t * 0.9 + r.y * 30.0) * 0.4, cos(t * (0.6 + r.z) + r.y * 40.0)) * sway;
	vec3 lo = middle - box * 0.5;
	p = lo + mod(p - lo, box);
	vec3 edge = min(p - lo, lo + box - p);
	float fade = smoothstep(0.0, 3.0, min(edge.x, edge.z)) * smoothstep(0.0, 1.2, edge.y);
	float seen = textureLod(fog_tex, p.xz / 128.0, 0.0).r;
	fade *= smoothstep(0.3, 0.8, seen);
	float s = size * (0.6 + 0.8 * r.w);
	if (flat_ > 0.5) {
		float a = t * (1.5 + r.x * 2.0) + r.y * 6.28;
		float b = t * (1.1 + r.z * 2.0) + r.w * 6.28;
		vec3 x = vec3(cos(a), sin(a) * 0.6, sin(b) * 0.7);
		vec3 y = normalize(cross(x, vec3(sin(b), 0.8, cos(a))));
		VERTEX = (VIEW_MATRIX * vec4(p + (x * VERTEX.x + y * VERTEX.y * 0.6) * s, 1.0)).xyz;
	} else {
		vec4 v = VIEW_MATRIX * vec4(p, 1.0);
		vec2 along = normalize((VIEW_MATRIX * vec4(speed, 0.0)).xy);
		v.xy += streak > 1.0 ? (vec2(along.y, -along.x) * VERTEX.x + along * VERTEX.y * streak) * s : VERTEX.xy * s;
		VERTEX = v.xyz;
	}
	col = mix(col_a, col_b, r.w);
	col.a *= fade * (1.0 - pulse + pulse * (0.5 + 0.5 * sin(t * (1.2 + r.x * 2.0) + r.y * 20.0)));
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = flat_ > 0.5 ? step(abs(UV.x * 2.0 - 1.0) + abs(UV.y * 2.0 - 1.0), 1.0) : pow(max(0.0, 1.0 - d), 1.5);
	ALBEDO = col.rgb * bright;
	ALPHA = a * col.a;
}
