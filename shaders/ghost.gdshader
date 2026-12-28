shader_type spatial;
render_mode cull_back, shadows_disabled, specular_disabled;

#include "color_space.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.4, 0.9, 0.4);

void fragment() {
	ALBEDO = mix(from_srgb(COLOR.rgb), tint, 0.55);
	EMISSION = tint * (0.18 + 0.07 * sin(TIME * 3.0));
	ALPHA = 0.72;
	ROUGHNESS = 1.0;
}
