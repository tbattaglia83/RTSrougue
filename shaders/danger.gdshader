shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;
// Here something heavy is about to come down: a ring of teeth smeared on the ground with war paint.
// The dark middle grows and reaches the teeth at the moment of the blow (fill 0.12 .. 0.52, see Fx.telegraph).
#include "res://shaders/paint.gdshaderinc"
instance uniform vec4 color : source_color = vec4(1.0, 0.25, 0.15, 1.0);
instance uniform float width = 0.1;
instance uniform float fill = 0.12;
varying flat float wide;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wide = length(MODEL_MATRIX[0].xyz) * 0.5;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p) * wide;
	float a = atan(p.y, p.x) / TAU;
	float smear = noise(p * wide * 1.7) * 0.7 + noise(p * wide * 6.0) * 0.3;
	float w = 0.13 + 0.02 * wide;                                    // metres
	float rim = wide - 0.12 - 0.12 * noise(vec2(a * 40.0, wide));
	float n = max(6.0, floor(wide * 4.0 + 0.5));
	float saw = 1.0 - abs(fract(a * n) - 0.5) * 2.0;
	float edge = max(smoothstep(rim + 0.05, rim, r) * smoothstep(rim - w - 0.05, rim - w, r), smoothstep(rim + 0.03, rim, r) * smoothstep(-0.02, 0.05, r - (rim - w - saw * (0.25 + 0.09 * wide))));
	float k = clamp((fill - 0.12) / 0.4, 0.0, 1.0);
	float near = rim * k;
	float mid = smoothstep(near + 0.06, near - 0.06, r + 0.25 * (smear - 0.5));
	float lip = mid * smoothstep(near - 0.5, near, r);
	vec3 c = paint(mix(color.rgb, vec3(0.62, 0.13, 0.06), 0.65));
	ALBEDO = mix(c * 0.45, c * (1.0 + 0.6 * k), max(edge, lip * 0.8));
	ALPHA = clamp(max(edge * (0.35 + 0.6 * smoothstep(0.25, 0.6, smear)), max(mid * 0.3, lip * 0.6) * (0.6 + 0.6 * smear)) + 0.08 * step(r, rim), 0.0, 1.0) * color.a;
}
