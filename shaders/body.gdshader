shader_type spatial;
// Vertex-coloured models, with a rim light so units read against the ground.
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	ROUGHNESS = 0.62;
	METALLIC = 0.0;
	SPECULAR = 0.35;
	RIM = 0.35;
	RIM_TINT = 0.6;
	EMISSION = vec3(1.0, 0.85, 0.8) * flash * 0.6;
}
