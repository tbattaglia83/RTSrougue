// Sculpted models with baked textures. Soldiers are moved by a texture that holds every frame of every
// clip as three rows of a matrix per bone (scripts/look.gd makes it), so hundreds cost no skeletons.
//   col: rgb painted colour, a = 1 - glow    orm: occlusion, roughness, metal    nrm: normal map
#include "res://shaders/paint.gdshaderinc"
uniform sampler2D col_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : filter_linear_mipmap, hint_default_white;
uniform sampler2D nrm_tex : hint_normal, filter_linear_mipmap;
uniform float lift = 0.17;                 // colour that stays in the shade
uniform float glow = 2.2;
uniform vec3 rim_col : source_color = vec3(0.8, 0.9, 1.0);
uniform float rim_amount = 0.5;
uniform float snow = 0.0;                 // on roofs, see Look.weather
uniform float sharp = -0.6;              // texture sharpness when small
varying flat vec4 v_tint;
varying flat float v_flash;

#ifdef BONES
uniform sampler2D bone_tex : filter_nearest, repeat_disable;
uniform float now = 0.0;                 // game time, so that a pause stops everybody
uniform int turn_bones = 0;              // bits of the bones that turn about the upright axis through turn_at
uniform vec3 turn_at = vec3(0.0);

mat4 bone_at(int bone, int row) {
	vec4 a = texelFetch(bone_tex, ivec2(bone * 3, row), 0);
	vec4 b = texelFetch(bone_tex, ivec2(bone * 3 + 1, row), 0);
	vec4 c = texelFetch(bone_tex, ivec2(bone * 3 + 2, row), 0);
	return transpose(mat4(a, b, c, vec4(0.0, 0.0, 0.0, 1.0)));
}

mat4 skin_at(ivec4 b, vec4 w, int row) {
	mat4 m = bone_at(b.x, row) * w.x;
	if (w.y > 0.004) m += bone_at(b.y, row) * w.y;
	if (w.z > 0.004) m += bone_at(b.z, row) * w.z;
	return m;
}

// clip: first row, frames (minus = plays once and stays), start time, frames a second
mat4 pose(vec4 clip, ivec4 b, vec4 w) {
	float n = abs(clip.y);
	float f = max(0.0, (now - clip.z) * clip.w);
	f = clip.y > 0.0 ? mod(f, n) : min(f, n - 1.001);
	if (clip.w < 0.0) f = max(0.0, n - 1.001 + (now - clip.z) * clip.w);      // backwards from the end
	float i = floor(f);
	float j = clip.y > 0.0 ? mod(i + 1.0, n) : min(i + 1.0, n - 1.0);
	return skin_at(b, w, int(clip.x + i)) * (1.0 - (f - i)) + skin_at(b, w, int(clip.x + j)) * (f - i);
}

float share(ivec4 b, vec4 w, int bits) {
	return dot(vec3(ivec3((bits >> b.x) & 1, (bits >> b.y) & 1, (bits >> b.z) & 1)), w.xyz);
}

mat4 turned(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat4(vec4(c, 0.0, -s, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(s, 0.0, c, 0.0), vec4(turn_at - vec3(c * turn_at.x + s * turn_at.z, turn_at.y, -s * turn_at.x + c * turn_at.z), 1.0));
}
#endif

void surface(mat4 to_view, vec2 uv, vec3 view, vec3 normal, out vec3 albedo, out vec3 emission, out float rough, out float metal, out float spec, out float occ) {
	vec4 c = texture(col_tex, uv, sharp);
	vec3 orm = texture(orm_tex, uv).rgb;
	float lit = c.a;
	float edge = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	vec3 up = normalize((to_view * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	if (snow > 0.0) c.rgb = mix(c.rgb, vec3(0.62, 0.72, 0.84), snow * lit * (1.0 - smoothstep(0.3, 0.5, c.r - c.b)) * smoothstep(0.55, 0.9, dot(normal, up) + (orm.r - 0.7) * 0.3 + (c.g - 0.2) * 0.5));
	albedo = c.rgb * v_tint.rgb * lit;
	emission = c.rgb * (1.0 - lit) * glow + albedo * lift + rim_col * (edge * edge * edge * orm.r * (0.25 + c.rgb) + smoothstep(0.6, 0.84, edge) * 0.42) * rim_amount * RIM * lit + (albedo * 0.6 + vec3(0.07, 0.05, 0.03)) * v_flash;
	// metal has no sky to mirror: a bright band where it would catch one
	float sky = dot(reflect(-view, normal), up);
	emission += albedo * smoothstep(0.06, 0.3, orm.b) * (smoothstep(0.55, 0.95, sky) * 0.55 + smoothstep(-0.2, -0.7, sky) * 0.1);
	rough = orm.g;
	metal = orm.b;
	spec = 0.45;
	occ = orm.r;
}
