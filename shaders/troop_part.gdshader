shader_type spatial;
// troop.gdshader with holes: things half built or fading away. Slower, so only those use it.
render_mode cull_disabled;
#define BONES
#define HOLES
#include "res://shaders/troop_body.gdshaderinc"
