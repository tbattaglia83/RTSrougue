shader_type spatial;
render_mode unshaded;
instance uniform float flash = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb * 1.35 + vec3(flash * 0.4);
}
