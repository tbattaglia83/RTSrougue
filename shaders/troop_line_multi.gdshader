shader_type spatial;
// troop_line.gdshader for soldiers in a MultiMesh.
render_mode cull_front, unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;
#define BONES
#include "res://shaders/troop.gdshaderinc"
uniform vec3 ink : source_color = vec3(0.02, 0.03, 0.10);

void vertex() {
	mat4 m = pose(INSTANCE_CUSTOM, ivec4(CUSTOM0 * 255.0 + 0.5), CUSTOM1);
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = mat3(m) * NORMAL;
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * clamp(length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) * 0.0011, 0.02, 0.075);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	v_tint = vec4(COLOR.rgb, 1.0);
	v_flash = COLOR.a;
}

void fragment() {
	ALBEDO = ink;
}
