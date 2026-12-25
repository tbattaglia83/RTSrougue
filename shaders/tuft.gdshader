shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Grass and heather: small bent blades in a MultiMesh. Vertex colour is the paint, UV.y the height.
#include "res://shaders/paint.gdshaderinc"

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float k = UV.y * UV.y;
	VERTEX.xz += k * 0.09 * vec2(sin(TIME * 1.6 + at.x * 0.6 + at.z * 0.4), cos(TIME * 1.2 + at.z * 0.7));
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.25));       // lit like the ground it stands on
	COLOR.rgb = paint(COLOR.rgb);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
	BACKLIGHT = COLOR.rgb * 0.35;
}
