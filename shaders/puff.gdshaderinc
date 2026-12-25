#include "res://shaders/paint.gdshaderinc"
uniform float now = 0.0;
varying float age;
varying float hard;
varying vec2 up;          // screen up, seen from the turned drawing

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
		up = vec2(-sin(spin), -cos(spin));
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
	// a drawn cloud: a few round lobes, light above and darker below, that breaks up at the end
	float a = atan(q.y, q.x);
	float lobes = 0.74 + 0.13 * abs(sin(a * 2.5 + 0.7)) + 0.09 * abs(sin(a * 3.5 + 2.0));
	float soft = smoothstep(lobes, lobes - 0.22 - 0.25 * age, d + 0.2 * age * sin(q.x * 9.0) * sin(q.y * 8.0));
	if (hard <= 0.0) ALBEDO *= 0.98 + 0.42 * clamp(dot(q, up) + 0.25 * sin(a * 5.0) * d, -0.8, 0.8);
	ALPHA = (hard > 0.0 ? step(d, 1.0) : soft * min(1.0, fade * 1.7) * smoothstep(0.0, 0.06, age)) * COLOR.a;
#else
	float glow = hard > 0.0 ? smoothstep(1.0, 0.3, d) : pow(max(0.0, 1.0 - d), 1.8) * 1.6;
	ALPHA = clamp(glow * fade * COLOR.a, 0.0, 1.0);
#endif
}
