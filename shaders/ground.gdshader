shader_type spatial;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform vec3 col_c : source_color;
uniform vec4 creep[14]; // xy = centre, z = radius
uniform int creep_count = 0;
varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float big = texture(noise_tex, wp * 0.011).r;
	float mid = texture(noise_tex, wp * 0.047 + 0.3).r;
	float fine = texture(noise_tex, wp * 0.21).r;
	float n = big * 0.6 + mid * 0.4;
	vec3 c = mix(col_a, col_b, smoothstep(0.32, 0.52, n));
	c = mix(c, col_c, smoothstep(0.54, 0.72, n + (fine - 0.5) * 0.25) * 0.5);
	c *= 0.62 + fine * 0.3;
	// thin cracks
	float crack = abs(mid - 0.5);
	c *= mix(0.72, 1.0, smoothstep(0.0, 0.02, crack));
	// hive growth around enemy buildings
	float cr = 0.0;
	for (int i = 0; i < creep_count; i++) {
		float d = distance(wp, creep[i].xy) + (mid - 0.5) * 7.0 + (fine - 0.5) * 1.5;
		cr = max(cr, 1.0 - smoothstep(creep[i].z - 1.2, creep[i].z, d));
	}
	vec3 creep_col = mix(vec3(0.075, 0.025, 0.09), vec3(0.24, 0.06, 0.2), fine * fine * 1.5);
	c = mix(c, creep_col, cr * 0.94);
	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.45, cr);
	SPECULAR = mix(0.15, 0.4, cr);
}
