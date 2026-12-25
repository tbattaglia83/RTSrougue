shader_type spatial;
render_mode specular_schlick_ggx;
// The ground: turf, roads, fields, burnt earth, forest floor, shores and bare rock, painted with
// the brushwork of paint.png. The mesh is flat; hills and river beds come from height_tex.
#include "res://shaders/land.gdshaderinc"
uniform sampler2D paint_tex : repeat_enable, filter_linear_mipmap_anisotropic;    // see tools/make_land_tex.py
uniform vec3 dirt_a : source_color;
uniform vec3 dirt_b : source_color;
uniform vec3 field_col : source_color;
uniform vec3 litter : source_color;
uniform vec3 sand : source_color;
uniform vec3 rock_a : source_color;
uniform vec3 rock_b : source_color;
uniform vec3 ash : source_color = vec3(0.09, 0.08, 0.08);
uniform vec3 crack_glow : source_color = vec3(0.0);
uniform float cracks = 0.0;
uniform float shine = 0.0;               // wet ground
uniform vec3 shore_glow : source_color = vec3(0.0);           // lava lights up its banks
uniform float ice_on = 0.0;              // 1: "field" of the map means a frozen lake
uniform vec3 creep_a : source_color = vec3(0.16, 0.09, 0.07);
uniform vec3 creep_b : source_color = vec3(0.34, 0.16, 0.1);
uniform vec4 creep[14];                  // xy = centre, z = radius: earth stamped flat by the horde
uniform int creep_count = 0;
uniform float sink = 0.0;                // the coarse copy that throws the shadow lies a bit lower
varying vec3 wp;
varying vec3 wn;
varying float foot;                      // 1 close under a rock face

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp.y = land_h(wp.xz);
	VERTEX.y = wp.y - sink;
	float e = 0.5;
	wn = normalize(vec3(land_h(wp.xz - vec2(e, 0.0)) - land_h(wp.xz + vec2(e, 0.0)), 2.0 * e, land_h(wp.xz - vec2(0.0, e)) - land_h(wp.xz + vec2(0.0, e))));
	NORMAL = wn;
	float o = 1.3;
	float hi = max(max(land_h(wp.xz + vec2(o, 0.0)), land_h(wp.xz - vec2(o, 0.0))), max(land_h(wp.xz + vec2(0.0, o * 0.6)), land_h(wp.xz - vec2(0.0, o))));
	foot = smoothstep(0.2, 2.6, hi - max(wp.y, 0.0));
}

void fragment() {
	vec2 p = wp.xz;
	vec4 mid = texture(detail_tex, p.yx * 0.047 + 0.37);
	vec4 near = texture(detail_tex, p * 0.19);
	vec4 brush = texture(paint_tex, p * 0.105);
	vec4 brush2 = texture(paint_tex, p.yx * 0.043 + 0.21);
	vec2 q = p + (vec2(mid.r, mid.a) - 0.5) * 1.8;
	vec4 a = texture(splat_a, q / MAP);
	vec4 b = texture(splat_b, q / MAP);
	float ragged = (mid.r - 0.5) * 0.5 + (near.r - 0.5) * 0.3 + (brush.r - 0.5) * 0.25;

	// turf
	vec3 c = turf(p) * mix(0.55, 1.3, brush.r * 0.75 + brush2.r * 0.25);
	float bump = brush.r * 0.05;
	float rough = 0.95;
	// forest floor
	float wood = smoothstep(0.3, 0.6, a.a + ragged * 0.6);
	c = mix(c, litter * mix(0.5, 1.4, brush.a), wood * 0.85);
	// earth: roads and trampled places
	vec3 earth = mix(dirt_a, dirt_b, smoothstep(0.2, 0.8, brush.g * 0.7 + mid.r * 0.3)) * mix(0.72, 1.18, brush.g);
	float road = smoothstep(0.38, 0.56, a.r + ragged * 0.55);
	float worn = smoothstep(0.42, 0.72, b.a + ragged * 1.1) * 0.8;
	float bare = max(road, worn);
	c = mix(c, earth, bare);
	bump = mix(bump, brush.g * 0.06, bare);
	// ploughed fields
	float ang = b.b * 3.14159;
	float row = dot(p, vec2(-sin(ang), cos(ang))) * 6.28318 / 0.8 + (near.r - 0.5) * 1.6;
	float field = smoothstep(0.45, 0.6, a.g + ragged * 0.12) * (1.0 - ice_on);
	c = mix(c, field_col * (0.78 + 0.3 * sin(row)) * mix(0.75, 1.2, brush.g), field);
	bump = mix(bump, sin(row) * 0.06, field);
	// a frozen lake: smooth pale blue, dark in the middle, white cracks, snow blown over it in streaks
	float ice = 0.0;
	if (ice_on > 0.5) {
		ice = smoothstep(0.46, 0.56, a.g + ragged * 0.18);
		vec4 plate = texture(detail_tex, p * 0.041 + 0.17);
		float crack = 1.0 - smoothstep(0.008, 0.045, plate.g);
		float fine = 1.0 - smoothstep(0.01, 0.08, texture(detail_tex, p * 0.115).g);
		vec3 sheet = mix(vec3(0.07, 0.24, 0.34), vec3(0.24, 0.5, 0.6), smoothstep(0.3, 0.75, plate.r * 0.7 + mid.a * 0.3));
		sheet = mix(sheet, vec3(0.62, 0.8, 0.86), clamp(crack * 0.75 + fine * 0.22, 0.0, 1.0));
		float drift = smoothstep(0.6, 0.78, texture(detail_tex, vec2(p.x * 0.018 + p.y * 0.03, p.y * 0.085 - p.x * 0.05)).r + (brush.a - 0.5) * 0.2);
		drift = max(drift, smoothstep(0.75, 0.5, a.g));
		sheet = mix(sheet, grass_b * mix(0.8, 1.2, brush.r), drift * 0.9);
		c = mix(c, sheet, ice);
		bump *= 1.0 - ice * (1.0 - drift);
		rough = mix(rough, mix(0.16, 0.9, drift), ice);
	}
	// shore
	float shore = smoothstep(0.25, 0.6, b.r + ragged * 0.5) * (1.0 - road * 0.7);
	c = mix(c, sand * mix(0.7, 1.15, brush.g), shore);
	float wet = smoothstep(-0.1, -0.55, wp.y);
	c *= 1.0 - 0.45 * wet;
	// burnt
	float burnt = smoothstep(0.3, 0.75, a.b + ragged * 0.8);
	c = mix(c, mix(ash, ash * 2.6, brush.a * brush.g), burnt * 0.88);
	// cracks, glowing in the burning lands
	float line = (1.0 - smoothstep(0.012, 0.07, mid.g)) * smoothstep(0.35, 0.65, mid.r) * (1.0 - field);
	c *= 1.0 - line * cracks;
	vec3 glow = crack_glow * line * (1.0 - smoothstep(0.0, 0.035, mid.g)) * (0.6 + 0.4 * sin(TIME * 0.9 + mid.a * 12.0));
	// bare rock on slopes, with turf hanging over the edge
	float steep = smoothstep(0.74, 0.5, wn.y + (brush.r - 0.5) * 0.14) * smoothstep(0.05, 0.4, wp.y);
	vec2 side = vec2(wp.x * 0.8 + wp.z * 0.6, wp.y * 1.2) * 0.14;
	float stone = texture(paint_tex, side).b;
	c = mix(c, mix(rock_a, rock_b, stone) * mix(0.6, 1.25, stone), steep);
	bump = mix(bump, stone * 0.12, steep);
	// where the horde lives: earth stamped flat, red with paint and rust
	float cr = 0.0;
	for (int i = 0; i < creep_count; i++) {
		float d = distance(p, creep[i].xy) + (mid.r - 0.5) * 7.0 + (near.r - 0.5) * 2.2;
		cr = max(cr, 1.0 - smoothstep(creep[i].z - 2.2, creep[i].z, d));
	}
	vec3 mud = mix(creep_a, creep_b, smoothstep(0.3, 0.75, brush.g * 0.6 + mid.a * 0.4)) * mix(0.7, 1.2, brush.g);
	c = mix(c, mud, cr * (1.0 - steep) * 0.93);
	bump = mix(bump, brush.g * 0.07, cr);
	rough = mix(rough, 0.45, shine * smoothstep(0.55, 0.75, mid.a) * (1.0 - road));

	ALBEDO = c * (1.0 - 0.5 * foot);
	EMISSION = glow * (1.0 - cr) + shore_glow * c * b.r * b.r * (1.6 + 0.25 * sin(TIME * 1.3 + mid.a * 9.0));
	ROUGHNESS = mix(rough, 0.4, wet);
	SPECULAR = 0.25;
	// light picks out soft swells in the open ground, and the strokes of the brush
	float s0 = textureLod(detail_tex, p * 0.0217 + 0.6, 1.0).r;
	vec2 swell = vec2(textureLod(detail_tex, (p + vec2(1.2, 0.0)) * 0.0217 + 0.6, 1.0).r, textureLod(detail_tex, (p + vec2(0.0, 1.2)) * 0.0217 + 0.6, 1.0).r) - s0;
	vec3 n = normalize(wn + vec3(-swell.x, 0.0, -swell.y) * 2.6 * smoothstep(0.7, 0.95, wn.y) * (1.0 - ice));
	vec3 dx = dFdx(wp);
	vec3 dy = dFdy(wp);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
	n = normalize(abs(det) * n - grad * 1.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
