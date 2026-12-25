shader_type spatial;
// Buildings, trees and rocks with baked textures (and soldiers on a real skeleton, for comparison).
#include "res://shaders/troop.gdshaderinc"
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
uniform float sway = 0.0;

void vertex() {
	v_tint = tint;
	v_flash = flash;
	VERTEX.x += sway * VERTEX.y * VERTEX.y * sin(TIME * 1.3 + MODEL_MATRIX[3].x) * 0.01;
}

void fragment() {
	surface(VIEW_MATRIX, UV, VIEW, NORMAL, ALBEDO, EMISSION, ROUGHNESS, METALLIC, SPECULAR, AO);
	NORMAL_MAP = texture(nrm_tex, UV).xyz;
	AO_LIGHT_AFFECT = 0.35;
}
