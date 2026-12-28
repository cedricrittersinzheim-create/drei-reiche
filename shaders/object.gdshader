shader_type spatial;
render_mode specular_disabled;
#include "map_common.gdshaderinc"
// Vertexfarbe: Grundfarbe in sRGB, Alpha = Nachgiebigkeit im Wind.
// UV.x > 0.5: Fläche trägt die Spielerfarbe aus INSTANCE_CUSTOM.rgb.
// INSTANCE_CUSTOM.a: Farbabweichung des einzelnen Objekts.

varying flat vec3 instance_tint;
varying flat vec2 instance_fog;
varying float shade;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sway = COLOR.a;
	if (sway > 0.0) {
		float phase = TIME * 1.5 + origin.x * 0.35 + origin.z * 0.22;
		float gust = sin(phase) * 0.6 + sin(phase * 2.3 + VERTEX.y * 2.0) * 0.4;
		vec3 push = vec3(0.085, 0.0, 0.05) * gust * sway;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	}
	float variation = INSTANCE_CUSTOM.a - 0.5;
	instance_tint = mix(vec3(1.0 + variation * 0.34, 1.0 + variation * 0.22, 1.0 - variation * 0.12), from_srgb(INSTANCE_CUSTOM.rgb), step(0.5, UV.x));
	instance_fog = fog_factors(origin.xz);
	shade = clamp(VERTEX.y * 0.35 + 0.72, 0.72, 1.0);
}

void fragment() {
	vec3 color = from_srgb(COLOR.rgb) * instance_tint * shade;
	ALBEDO = apply_explored(color, instance_fog.y) * instance_fog.x;
	EMISSION = unknown_color * (1.0 - instance_fog.x);
	ROUGHNESS = 0.95;
	BACKLIGHT = ALBEDO * 0.25 * step(0.01, COLOR.a);
}
