shader_type spatial;
// The same soldiers in a MultiMesh: custom data = clip, colour = tint with the flash in alpha.
#define BONES
#include "res://shaders/troop.gdshaderinc"

void vertex() {
	ivec4 b = ivec4(CUSTOM0 * 255.0 + 0.5);
	mat4 m = pose(INSTANCE_CUSTOM, b, CUSTOM1);
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = mat3(m) * NORMAL;
	TANGENT = mat3(m) * TANGENT;
	BINORMAL = mat3(m) * BINORMAL;
	v_tint = vec4(COLOR.rgb, 1.0);
	v_flash = COLOR.a;
}

void fragment() {
	surface(VIEW_MATRIX, UV, VIEW, NORMAL, ALBEDO, EMISSION, ROUGHNESS, METALLIC, SPECULAR, AO);
	NORMAL_MAP = texture(nrm_tex, UV).xyz;
	AO_LIGHT_AFFECT = 0.35;
}
