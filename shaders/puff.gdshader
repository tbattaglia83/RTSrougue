shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Particles that move by themselves: each instance of the MultiMesh stores where, when
// and how fast it started, packed into its transform (see Fx.puff). Glows and sparks add
// light; puff_smoke.gdshader is the same with normal blending.
#include "res://shaders/puff.gdshaderinc"
