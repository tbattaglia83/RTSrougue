// Vertex and particle colours are stored as sRGB. Compatibility uses them as they are;
// Forward+ and Mobile calculate in linear light, so there they have to be converted.
vec3 paint(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
#endif
}

// strength of glowing faces, and of the coloured rim, for the same look in both
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define LAMP 1.15
#define RIM 1.0
#else
#define LAMP 1.55
#define RIM 0.4
#endif
