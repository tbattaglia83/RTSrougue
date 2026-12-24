shader_type spatial;
// Vertex-coloured models. Vertex alpha 0 marks a glowing face. The rim keeps every
// silhouette readable: cool white for the player, pink for the hive.
uniform vec3 rim_col : source_color = vec3(0.75, 0.85, 1.0);
uniform float rim_amount = 0.25;
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	float lit = COLOR.a;
	vec3 c = COLOR.rgb * tint.rgb;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// white hulls in full sun would burn out to a flat patch, so the brightest colours give a little
	c *= mix(1.0, 0.84, smoothstep(0.55, 0.95, min(c.r, min(c.g, c.b))) * lit);
	ALBEDO = c * lit;
	ROUGHNESS = 0.7;
	SPECULAR = 0.3 * lit;
	EMISSION = c * (1.0 - lit) * 1.15 + rim_col * edge * edge * edge * rim_amount * lit + vec3(1.0, 0.8, 0.7) * flash * 0.22;
}
