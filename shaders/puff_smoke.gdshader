shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
// Particles that move by themselves: each instance of the MultiMesh stores where, when
// and how fast it started, packed into its transform (see Fx.puff). Glows and sparks add
// light in puff.gdshader; this one blends normally, for smoke, dust and debris.
#define SMOKE
#include "res://shaders/puff.gdshaderinc"
