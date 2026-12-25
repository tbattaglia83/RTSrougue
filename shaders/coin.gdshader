shader_type spatial;
render_mode cull_disabled;
// Coins that fly, bounce once and lie there for a moment. Each instance of the MultiMesh holds the way it
// was thrown, when, and for how long, packed into its transform (see Coins.spill).
uniform float now = 0.0;
varying float shine;

void vertex() {
	vec3 v = MODEL_MATRIX[0].xyz;
	float size = MODEL_MATRIX[1].x;
	float life = MODEL_MATRIX[1].y;
	float seed = MODEL_MATRIX[1].z;
	float t = now - MODEL_MATRIX[2].x;
	vec3 at = MODEL_MATRIX[3].xyz;
	const float G = 17.0;
	float down = (v.y + sqrt(max(0.0, v.y * v.y + 2.0 * G * (at.y - 0.06)))) / G;
	float hop = 0.28 * (G * down - v.y);                 // speed after the bounce
	float t2 = clamp(t - down, 0.0, 2.0 * hop / G);
	float t1 = clamp(t, 0.0, down);
	vec3 p = at + vec3(v.x, 0.0, v.z) * (t1 + 0.35 * t2);
	p.y = t < down ? at.y + v.y * t1 - 0.5 * G * t1 * t1 : 0.06 + hop * t2 - 0.5 * G * t2 * t2;
	float still = smoothstep(down, down + 2.0 * hop / G + 0.01, t);
	float turn = (t1 + t2) * (9.0 + 9.0 * seed) * (1.0 - still);
	float lie = 0.25 * (seed - 0.5);
	float c = cos(turn + lie), s = sin(turn + lie);
	float a = seed * 37.0;
	mat3 R = mat3(vec3(cos(a), 0, sin(a)), vec3(0, 1, 0), vec3(-sin(a), 0, cos(a))) * mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c));
	size *= step(0.0, t) * step(t, life) * smoothstep(life, life - 0.35, t);
	VERTEX = (VIEW_MATRIX * vec4(p + R * VERTEX * size, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(R * NORMAL, 0.0)).xyz);
	shine = seed;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float glint = pow(max(0.0, dot(normalize(NORMAL), normalize(vec3(-0.3, 0.75, 0.6)))), 8.0);
	ALBEDO = mix(vec3(0.62, 0.27, 0.03), vec3(0.95, 0.58, 0.1), shine);
	EMISSION = ALBEDO * 0.22 + vec3(1.0, 0.75, 0.3) * glint * 0.7;
	ROUGHNESS = 0.45;
}
