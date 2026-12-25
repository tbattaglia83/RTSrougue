shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;
// Birds and butterflies: wings flap around the body. UV.x = 1 at the tip of a wing.
// flutter = 1: the instance also dances round its place by itself (butterflies).
uniform float beat = 14.0;
uniform float flutter = 0.0;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
varying vec3 col;

void vertex() {
	float id = INSTANCE_CUSTOM.x * 50.0;
	float t = TIME * beat + id;
	float up = sin(t) * (0.55 + 0.45 * sin(TIME * 1.3 + id));
	VERTEX.y += UV.x * abs(VERTEX.x) * up * 0.95;
	VERTEX.x *= 1.0 - UV.x * abs(up) * 0.3;
	if (flutter > 0.0) {
		vec3 root = MODEL_MATRIX[3].xyz;
		float s = TIME * 0.45 + id;
		vec3 off = vec3(sin(s) + 0.5 * sin(s * 2.7), 0.6 + 0.35 * sin(s * 3.1) + 0.12 * sin(TIME * 7.0 + id), cos(s * 0.8) + 0.5 * cos(s * 2.1)) * vec3(1.7, 1.0, 1.7);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
		if (textureLod(fog_tex, root.xz / 128.0, 0.0).r < 0.8) VERTEX = vec3(0.0, -60.0, 0.0);
	}
	col = COLOR.rgb;
}

void fragment() {
	ALBEDO = col * col;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
