shader_type spatial;
// The dark line around a soldier, so that he stands out in a crowd: the back of a slightly fatter copy.
// Same instance settings as troop.gdshader, or Godot mixes them up.
render_mode cull_front, unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;
#define BONES
#include "res://shaders/troop.gdshaderinc"
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 clip = vec4(0.0, 1.0, 0.0, 30.0);
instance uniform vec4 clip_was = vec4(0.0, 1.0, 0.0, 30.0);
instance uniform int hide = 0;
instance uniform float turn = 0.0;
instance uniform float swap_t = -9.0;
uniform vec3 ink : source_color = vec3(0.02, 0.03, 0.10);

void vertex() {
	ivec4 b = ivec4(CUSTOM0 * 255.0 + 0.5);
	mat4 m = pose(clip, b, CUSTOM1);
	float k = clamp((now - swap_t) / 0.12, 0.0, 1.0);
	if (k < 1.0) m = m * k + pose(clip_was, b, CUSTOM1) * (1.0 - k);
	if (turn != 0.0) m = m * turned(turn * share(b, CUSTOM1, turn_bones));
	if (hide != 0 && share(b, CUSTOM1, hide) > 0.5) m = mat4(0.0);
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = mat3(m) * NORMAL;
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz + normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * clamp(length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) * 0.0011, 0.02, 0.075);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	v_tint = tint;
	v_flash = flash;
}

void fragment() {
	ALBEDO = ink;
}
