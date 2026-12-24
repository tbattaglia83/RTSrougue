shader_type spatial;
// Vertex-coloured models. Vertex alpha 0 marks a glowing face. The rim keeps every
// silhouette readable: cool white for the player, pink for the hive.
#include "res://shaders/paint.gdshaderinc"
uniform vec3 rim_col : source_color = vec3(0.75, 0.85, 1.0);
uniform float rim_amount = 0.25;
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
uniform float seams = 0.25;               // darkness of the joints between armour plates
uniform float wear = 0.2;                // dust, streaks and rubbed paint
varying vec3 lp;
varying float beat;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137) + 0.13);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	lp = VERTEX;
	beat = sin(TIME * 2.2 + MODEL_MATRIX[3].x * 1.7);
}

void fragment() {
	float lit = COLOR.a;
	vec3 raw = COLOR.rgb;
	float top = max(raw.r, max(raw.g, raw.b));
	float low = min(raw.r, min(raw.g, raw.b));
	vec3 c = paint(raw) * tint.rgb;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// white hulls in full sun would burn out to a flat patch, so the brightest colours give a little
	c *= mix(1.0, 0.84, smoothstep(0.55, 0.95, low) * lit);
	// armour plates: every face is split into panels, laid like bricks, each a little lighter or darker
	vec3 n = abs(normalize(cross(dFdx(lp), dFdy(lp))));
	vec2 q = n.y > max(n.x, n.z) ? lp.xz : n.x > n.z ? lp.zy : lp.xy;
	vec2 cell = q / vec2(0.62, 0.46);
	float row = floor(cell.y);
	cell.x += hash(vec2(row, 3.0)) * 0.9;
	vec2 at = fract(cell);
	vec2 gap = min(at, 1.0 - at) * vec2(0.62, 0.46);
	float wide = max(fwidth(q.x), fwidth(q.y));
	float line = 1.0 - smoothstep(0.012, 0.018 + wide, min(gap.x, gap.y));
	line *= 1.0 - smoothstep(0.03, 0.09, wide);       // too far away to draw cleanly
	float painted = smoothstep(0.3, 0.5, top);
	float tone = hash(vec2(floor(cell.x), row) + 7.0) - 0.5;
	float dirt = noise(q * vec2(5.0, 1.8) + 11.0) * 0.6 + noise(q * 9.0) * 0.4;
	float low_down = 1.0 - smoothstep(0.0, 1.3, lp.y);
	c *= 1.0 + painted * tone * seams * 0.64;
	c *= 1.0 - painted * wear * smoothstep(0.42, 0.78, dirt + low_down * 0.22);
	c *= 1.0 - painted * seams * line;
	ALBEDO = c * lit;
	// bare grey metal shines, paint has a soft sheen, dark rubber and skin stay dull
	float grey = 1.0 - smoothstep(0.08, 0.35, (top - low) / max(top, 0.01));
	float metal = grey * smoothstep(0.12, 0.3, top) * (1.0 - smoothstep(0.55, 0.75, top));
	ROUGHNESS = clamp(mix(0.5, 0.34, metal) + (dirt - 0.5) * 0.35, 0.2, 1.0);
	SPECULAR = mix(0.42, 0.8, metal) * lit;
	EMISSION = c * (1.0 - lit) * LAMP * (1.0 + 0.12 * beat) + rim_col * edge * edge * edge * rim_amount * RIM * lit + vec3(1.0, 0.8, 0.7) * flash * 0.22;
}
