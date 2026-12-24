#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
varying float age;
varying float hard;

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 shape = MODEL_MATRIX[1].xyz;   // start size, end size, gravity
	vec3 life = MODEL_MATRIX[2].xyz;    // lifetime, birth, stretch (sparks) or 0 (soft puffs)
	float t = now - life.y;
	age = t / max(life.x, 0.001);
	hard = life.z;
	float size = (t < 0.0 || age >= 1.0) ? 0.0 : mix(shape.x, shape.y, sqrt(max(age, 0.0)));
	vec3 drift = hard > 0.0 ? vel * t : vel * life.x * (1.0 - exp(-3.0 * max(age, 0.0))) * 0.35;
	vec3 at = MODEL_MATRIX[3].xyz + drift - vec3(0.0, 0.5 * shape.z * t * t, 0.0);
	at.y = max(at.y, 0.05);
	vec4 v = VIEW_MATRIX * vec4(at, 1.0);
	vec2 q = UV * 2.0 - 1.0;
	if (hard > 0.0) {
		vec3 dir = mat3(VIEW_MATRIX) * (vel - vec3(0.0, shape.z * t, 0.0));
		vec2 along = length(dir.xy) > 0.01 ? normalize(dir.xy) : vec2(1.0, 0.0);
		v.xy += (along * q.x * (1.0 + hard) + vec2(-along.y, along.x) * q.y) * size;
	} else {
		float spin = life.y * 40.0 + age * 0.8;
		v.xy += mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * q * size;
		v.z += size * 0.5;
	}
	VERTEX = v.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float fade = 1.0 - age;
	ALBEDO = paint(COLOR.rgb);
#ifdef SMOKE
	float lumps = 0.12 * sin(q.x * 5.0 + 1.0) * sin(q.y * 6.0) + 0.06 * sin(atan(q.y, q.x) * 5.0);
	float soft = smoothstep(1.0, 0.45 + 0.3 * age, d + lumps);
	ALPHA = (hard > 0.0 ? step(d, 1.0) : soft * fade * smoothstep(0.0, 0.08, age)) * COLOR.a;
#else
	float glow = hard > 0.0 ? smoothstep(1.0, 0.3, d) : pow(max(0.0, 1.0 - d), 1.8) * 1.6;
	ALPHA = clamp(glow * fade * COLOR.a, 0.0, 1.0);
#endif
}
