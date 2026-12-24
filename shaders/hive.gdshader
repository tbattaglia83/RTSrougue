shader_type spatial;
// Living things, crystals and chests. Like body.gdshader, but shells shine and carry a fine
// pattern, and glowing parts look like something bright behind a skin: hot in the middle,
// deep at the edge, with dark shapes drifting inside, and a slow pulse.
#include "res://shaders/paint.gdshaderinc"
uniform vec3 rim_col : source_color = vec3(1.0, 0.6, 0.85);
uniform float rim_amount = 0.4;
uniform float pattern = 0.26;
uniform float pattern_size = 9.0;
uniform float gloss = 0.5;
uniform float embryo = 0.38;             // dark shapes inside glowing parts
uniform float pulse = 0.16;
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
varying vec3 lp;
varying float beat;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	beat = sin(TIME * 2.6 + MODEL_MATRIX[3].x);
}

void fragment() {
	float lit = COLOR.a;
	vec3 raw = COLOR.rgb;
	vec3 c = paint(raw) * tint.rgb;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = 1.0 - facing;
	// fine growth lines on coloured shell; bone and wings stay clean
	float hi = max(raw.r, max(raw.g, raw.b));
	float colourful = smoothstep(0.35, 0.7, (hi - min(raw.r, min(raw.g, raw.b))) / max(hi, 0.01));
	float spots = noise(lp * pattern_size * vec3(1.0, 1.0, 2.6) + 20.0) * 0.6 + noise(lp * pattern_size * 2.7) * 0.4;
	colourful *= 1.0 - 0.75 * smoothstep(0.12, 0.32, min(raw.r, raw.g) - raw.b);     // gold is polished
	float shade = 1.0 - pattern * colourful * smoothstep(0.68, 0.28, spots);
	ALBEDO = c * lit * shade;
	ROUGHNESS = mix(0.8, 0.38, gloss);
	SPECULAR = gloss * lit;
	float drift = noise(lp * 4.5 + vec3(0.0, TIME * 0.35, 0.0));
	float eye = step(0.85, raw.r) * step(0.6, raw.g);
	float inner = mix(0.7, 1.45, facing) * (1.0 - embryo * (1.0 - eye) * smoothstep(0.6, 0.25, drift) * facing);
	EMISSION = c * (1.0 - lit) * inner * LAMP / 1.15 * (1.0 + pulse * beat)
		+ rim_col * edge * edge * edge * rim_amount * RIM * lit + vec3(1.0, 0.8, 0.7) * flash * 0.22;
}
