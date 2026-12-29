shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx, shadows_disabled;
#include "map_common.gdshaderinc"

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform float height_scale;
uniform float sea_y;
uniform vec3 color_shallow : source_color = vec3(0.36, 0.68, 0.66);
uniform vec3 color_deep : source_color = vec3(0.06, 0.23, 0.36);
uniform vec3 color_foam : source_color = vec3(0.93, 0.97, 0.95);

varying vec3 world_position;

float wave(vec2 p) {
	return sin(p.x * 0.55 + TIME * 0.9) * 0.020 + sin(p.y * 0.8 - TIME * 1.1 + p.x * 0.3) * 0.018;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wave(world_position.xz);
}

// Mittelt die eckige Dreiecksfläche, damit die Uferlinie rund verläuft.
float smooth_ground(vec2 p) {
	float sum = sample_map(height_map, p) * 2.0;
	sum += sample_map(height_map, p + vec2(0.85, 0.35));
	sum += sample_map(height_map, p + vec2(-0.35, 0.85));
	sum += sample_map(height_map, p + vec2(-0.85, -0.35));
	sum += sample_map(height_map, p + vec2(0.35, -0.85));
	return sum / 6.0 * height_scale;
}

void fragment() {
	vec2 p = world_position.xz;
	float ripple_a = texture(noise_soft, p * 0.055 + TIME * vec2(0.012, 0.007)).r;
	float ripple_b = texture(noise_soft, p * 0.090 - TIME * vec2(0.009, 0.013)).r;
	float ripple = ripple_a * 0.5 + ripple_b * 0.5;
	float ground = smooth_ground(p);
	float depth = max(0.0, sea_y - ground);
	// Das Wasser läuft vor der Geländekante aus; Rauschen löst die Linie auf.
	float reach = smoothstep(0.02, 0.07, sea_y - ground + (ripple_b - 0.5) * 0.10);

	float deep = smoothstep(0.1, 1.9, depth + (ripple - 0.5) * 0.5);
	vec3 color = mix(color_shallow, color_deep, deep);
	color = mix(color, color * 1.28, smoothstep(0.54, 0.66, ripple) * 0.5);

	// Ufersaum: schmale Kante plus Schaumlinien, die auf das Ufer zulaufen.
	float edge = 1.0 - smoothstep(0.05, 0.13, sea_y - ground + (ripple_b - 0.5) * 0.10);
	float phase = depth * 14.0 + TIME * 0.85 + ripple_b * 4.0;
	float lines = smoothstep(0.80, 0.97, sin(phase)) * (1.0 - smoothstep(0.10, 0.62, depth)) * smoothstep(0.46, 0.60, ripple_a);
	float foam = clamp(edge * 0.9 + lines * 0.40, 0.0, 1.0);
	color = mix(color, color_foam, foam);

	vec2 slope = vec2(
		texture(noise_soft, p * 0.055 + vec2(0.012, 0.0) + TIME * vec2(0.012, 0.007)).r - ripple_a,
		texture(noise_soft, p * 0.055 + vec2(0.0, 0.012) + TIME * vec2(0.012, 0.007)).r - ripple_a);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-slope.x * 1.1, 1.0, -slope.y * 1.1)), 0.0)).xyz);

	vec2 fog = fog_factors(p);
	ALBEDO = apply_explored(color, fog.y) * fog.x;
	EMISSION = unknown_color * (1.0 - fog.x);
	ALPHA = mix(1.0, max(foam, mix(0.55, 0.97, smoothstep(0.0, 1.0, depth))) * reach, fog.x);
	ROUGHNESS = mix(0.42, 0.8, foam);
	SPECULAR = 0.16 * fog.x * reach;
}
