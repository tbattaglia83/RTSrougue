// The whole of troop.gdshader and troop_part.gdshader.
#include "res://shaders/troop.gdshaderinc"
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 clip = vec4(0.0, 1.0, 0.0, 30.0);
instance uniform vec4 clip_was = vec4(0.0, 1.0, 0.0, 30.0);
instance uniform int hide = 0;           // bits of the bones that are left out
instance uniform float turn = 0.0;
instance uniform float swap_t = -9.0;    // when `clip` took over from `clip_was`

#ifdef HOLES
instance uniform float cut = 999.0;      // nothing above this height: walls that grow
instance uniform float fade = 0.0;       // 0..1 of the dots are left out
varying vec3 v_at;
#endif

void vertex() {
	ivec4 b = ivec4(CUSTOM0 * 255.0 + 0.5);
	mat4 m = pose(clip, b, CUSTOM1);
	float k = clamp((now - swap_t) / 0.12, 0.0, 1.0);
	if (k < 1.0) m = m * k + pose(clip_was, b, CUSTOM1) * (1.0 - k);
	if (turn != 0.0) m = m * turned(turn * share(b, CUSTOM1, turn_bones));
	if (hide != 0 && share(b, CUSTOM1, hide) > 0.5) m = mat4(0.0);
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = mat3(m) * NORMAL;
	TANGENT = mat3(m) * TANGENT;
	BINORMAL = mat3(m) * BINORMAL;
	v_tint = tint;
	v_flash = flash;
#ifdef HOLES
	v_at = VERTEX;
#endif
}

void fragment() {
#ifdef HOLES
	float top = cut + 0.12 * sin(v_at.x * 7.0 + v_at.z * 5.0) + 0.08 * sin(v_at.x * 17.0 - v_at.z * 13.0);
	if (v_at.y > top) discard;
	if (fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) < fade) discard;
#endif
	surface(VIEW_MATRIX, UV, VIEW, NORMAL, ALBEDO, EMISSION, ROUGHNESS, METALLIC, SPECULAR, AO);
	NORMAL_MAP = texture(nrm_tex, UV).xyz;
	AO_LIGHT_AFFECT = 0.35;
}
