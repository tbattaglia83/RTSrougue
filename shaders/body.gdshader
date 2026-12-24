shader_type spatial;
// Vertex-coloured models. Vertex alpha 0 marks a glowing face. The rim keeps every
// silhouette readable: cool white for the player, pink for the hive.
#include "res://shaders/paint.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define LAMP 1.15
#define RIM 1.0
#else
#define LAMP 1.55
#define RIM 0.4
#endif
uniform vec3 rim_col : source_color = vec3(0.75, 0.85, 1.0);
uniform float rim_amount = 0.25;
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	float lit = COLOR.a;
	vec3 raw = COLOR.rgb;
	float top = max(raw.r, max(raw.g, raw.b));
	float low = min(raw.r, min(raw.g, raw.b));
	vec3 c = paint(raw) * tint.rgb;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// white hulls in full sun would burn out to a flat patch, so the brightest colours give a little
	c *= mix(1.0, 0.84, smoothstep(0.55, 0.95, low) * lit);
	ALBEDO = c * lit;
	// bare grey metal shines, paint has a soft sheen, dark rubber and skin stay dull
	float grey = 1.0 - smoothstep(0.08, 0.35, (top - low) / max(top, 0.01));
	float metal = grey * smoothstep(0.12, 0.3, top) * (1.0 - smoothstep(0.55, 0.75, top));
	ROUGHNESS = mix(0.62, 0.38, metal);
	SPECULAR = mix(0.3, 0.75, metal) * lit;
	EMISSION = c * (1.0 - lit) * LAMP + rim_col * edge * edge * edge * rim_amount * RIM * lit + vec3(1.0, 0.8, 0.7) * flash * 0.22;
}
