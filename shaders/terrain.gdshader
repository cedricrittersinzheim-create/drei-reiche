shader_type spatial;
render_mode specular_schlick_ggx;
#include "map_common.gdshaderinc"

uniform vec3 color_meadow : source_color;
uniform vec3 color_forest : source_color;
uniform vec3 color_mountain : source_color;
uniform vec3 color_sand : source_color;
uniform vec3 color_swamp : source_color;
uniform vec3 color_snow : source_color;
uniform float sea_y;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D road_map : filter_nearest, repeat_disable;

varying vec3 world_position;
varying vec3 world_normal;
varying vec4 weights_a; // Wiese, Wald, Berg, Sand
varying vec4 weights_b; // Sumpf, Wasser, Schnee

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	weights_a = COLOR;
	weights_b = vec4(UV, UV2);
}

float grid_line(float coordinate) {
	float width = fwidth(coordinate);
	float away = abs(fract(coordinate - 0.5) - 0.5);
	return 1.0 - smoothstep(width * 0.6, width * 1.7, away);
}

int road_bits(ivec2 axial) {
	ivec2 size = textureSize(road_map, 0);
	int row = clamp(axial.y, 0, size.y - 1);
	int column = clamp(axial.x + (row >> 1), 0, size.x - 1);
	return int(texelFetch(road_map, ivec2(column, row), 0).r * 255.0 + 0.5);
}

vec2 axial_place(ivec2 axial) {
	return vec2((float(axial.x) + 0.5 * float(axial.y)) * EDGE, float(axial.y) * ROW);
}

float line_distance(vec2 p, vec2 a, vec2 b) {
	vec2 along = b - a;
	return distance(p, a + along * clamp(dot(p - a, along) / dot(along, along), 0.0, 1.0));
}

// Abstand zur nächsten Straße im Dreieck unter dem Punkt.
float road_distance(vec2 p) {
	float row = p.y / ROW;
	vec2 axial = vec2(p.x / EDGE - 0.5 * row, row);
	ivec2 a = ivec2(floor(axial));
	vec2 part = fract(axial);
	ivec2 b = a + ivec2(1, 0);
	ivec2 c = a + ivec2(0, 1);
	bool upper = part.x + part.y < 1.0;
	ivec2 d = upper ? a : a + ivec2(1, 1);
	int bits_b = road_bits(b);
	int bits_c = road_bits(c);
	int bits_d = road_bits(d);
	if ((bits_b | bits_c | bits_d) == 0) {
		return 9.0;
	}
	vec2 pb = axial_place(b);
	vec2 pc = axial_place(c);
	vec2 pd = axial_place(d);
	float away = 9.0;
	if ((bits_b & 8) != 0) { away = min(away, distance(p, pb)); }
	if ((bits_c & 8) != 0) { away = min(away, distance(p, pc)); }
	if ((bits_d & 8) != 0) { away = min(away, distance(p, pd)); }
	if ((bits_b & 4) != 0) { away = min(away, line_distance(p, pb, pc)); }
	bool to_b = upper ? (bits_d & 1) != 0 : (bits_b & 2) != 0;
	bool to_c = upper ? (bits_d & 2) != 0 : (bits_c & 1) != 0;
	if (to_b) { away = min(away, line_distance(p, pb, pd)); }
	if (to_c) { away = min(away, line_distance(p, pc, pd)); }
	return away;
}

void fragment() {
	vec2 p = world_position.xz;
	float large = texture(noise_soft, p * 0.011).r;
	float medium = texture(noise_soft, p * 0.047 + 0.3).r;
	float fine = texture(noise_fine, p * 0.13).r;
	float stroke = texture(noise_fine, vec2(p.x * 0.09 + p.y * 0.05, p.y * 0.31 - p.x * 0.12)).r;

	float patchy = smoothstep(0.25, 0.75, medium);
	float detail = smoothstep(0.25, 0.75, fine);

	// Rauschen verschiebt die Übergänge, damit keine Dreieckskanten sichtbar sind.
	vec4 a = weights_a * (0.25 + 1.5 * vec4(patchy, 1.0 - patchy, detail, 1.0 - detail));
	vec4 b = weights_b * (0.25 + 1.5 * vec4(detail, patchy, 1.0 - detail, 0.0));
	a = pow(a, vec4(4.0));
	b = pow(b, vec4(4.0));
	float total = dot(a, vec4(1.0)) + b.x + b.y + b.z + 0.00001;
	a /= total;
	b /= total;

	vec3 meadow = color_meadow * mix(0.80, 1.14, large);
	meadow = mix(meadow, meadow * vec3(1.22, 1.02, 0.78), smoothstep(0.5, 0.78, medium) * 0.75);
	meadow *= mix(0.86, 1.10, smoothstep(0.3, 0.7, stroke));
	vec3 forest = color_forest * mix(0.78, 1.15, medium);
	forest = mix(forest, from_linear(vec3(0.17, 0.10, 0.045)), smoothstep(0.52, 0.72, fine) * 0.45);
	forest *= mix(0.86, 1.1, stroke);
	float strata = texture(noise_soft, vec2(world_position.y * 0.22 + medium * 0.10, p.x * 0.006 + p.y * 0.005)).r;
	vec3 mountain = color_mountain * mix(0.66, 1.28, smoothstep(0.3, 0.7, strata)) * mix(0.82, 1.14, fine);
	mountain = mix(mountain, mountain * vec3(1.16, 0.99, 0.82), smoothstep(0.45, 0.7, large) * 0.6);
	vec3 sand = color_sand * mix(0.90, 1.07, medium) * mix(0.94, 1.05, stroke);
	vec3 swamp = color_swamp * mix(0.72, 1.12, medium);
	float puddle = smoothstep(0.50, 0.60, fine) * b.x;
	swamp = mix(swamp, from_linear(vec3(0.055, 0.075, 0.06)), smoothstep(0.50, 0.60, fine));
	vec3 sea_bed = color_sand * vec3(0.62, 0.68, 0.60) * mix(0.85, 1.1, medium);
	vec3 snow = color_snow * mix(0.86, 1.02, medium);

	vec3 color = meadow * a.x + forest * a.y + mountain * a.z + sand * a.w + swamp * b.x + sea_bed * b.y + snow * b.z;

	// Steile Hänge zeigen Erde und Fels.
	float slope = 1.0 - normalize(world_normal).y;
	float bare = smoothstep(0.10, 0.24, slope + (fine - 0.5) * 0.08) * (a.x + a.y);
	color = mix(color, from_linear(vec3(0.30, 0.20, 0.11)) * mix(0.75, 1.25, strata), bare * 0.75);
	// Ausgetretene Wege mit unregelmäßigem Rand.
	float road = road_distance(p) + (fine - 0.5) * 0.22 + (medium - 0.5) * 0.12;
	vec3 path_color = from_linear(vec3(0.43, 0.30, 0.17)) * mix(0.80, 1.18, stroke) * mix(1.12, 0.92, smoothstep(0.0, 0.3, road));
	color = mix(color, color * 0.72, 1.0 - smoothstep(0.34, 0.56, road));
	color = mix(color, path_color, 1.0 - smoothstep(0.27, 0.38, road));
	// Feuchter Saum am Ufer.
	color *= mix(0.68, 1.0, smoothstep(sea_y - 0.05, sea_y + 0.24, world_position.y + (medium - 0.5) * 0.12));

	if (grid_strength > 0.0) {
		float row = p.y / ROW;
		float column = p.x / EDGE;
		float line = max(grid_line(row), max(grid_line(column - 0.5 * row), grid_line(column + 0.5 * row)));
		float fade = 1.0 - smoothstep(45.0, 90.0, length(VERTEX));
		color = mix(color, vec3(1.0, 0.95, 0.78), line * grid_strength * fade * 0.34);
	}

	vec2 fog = fog_factors(p);
	ALBEDO = apply_explored(color, fog.y) * fog.x;
	EMISSION = unknown_color * (1.0 - fog.x);
	ROUGHNESS = mix(0.95, 0.45, puddle);
	SPECULAR = mix(0.10, 0.22, puddle) * fog.x;
}
