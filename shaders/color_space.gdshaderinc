// Der Browser-Renderer (Compatibility) rechnet in sRGB, Forward+ linear.
// Alle Farben laufen durch diese Funktionen, damit beide gleich aussehen.
vec3 from_srgb(vec3 color) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return color;
#else
	return mix(pow((color + 0.055) / 1.055, vec3(2.4)), color / 12.92, lessThan(color, vec3(0.04045)));
#endif
}

vec3 from_linear(vec3 color) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return pow(color, vec3(1.0 / 2.2));
#else
	return color;
#endif
}
