// Gemeinsame Kartenabfragen. Knotenwerte liegen je Knoten in einem Texel;
// ungerade Reihen sind um eine halbe Kante versetzt, daher wird von Hand
// zwischen zwei Reihen interpoliert.
#include "color_space.gdshaderinc"

const float EDGE = 2.0;
const float ROW = 1.7320508;

uniform sampler2D fog_map : filter_nearest, repeat_disable;
uniform sampler2D noise_soft : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_fine : filter_linear_mipmap, repeat_enable;
uniform vec3 unknown_color : source_color = vec3(0.055, 0.05, 0.065);

float sample_row(sampler2D map, float row, float x, ivec2 size) {
	int r = clamp(int(row), 0, size.y - 1);
	float column = clamp(x / EDGE - 0.5 * float(r & 1), 0.0, float(size.x - 1));
	int c = int(column);
	float left = texelFetch(map, ivec2(c, r), 0).r;
	float right = texelFetch(map, ivec2(min(c + 1, size.x - 1), r), 0).r;
	return mix(left, right, fract(column));
}

float sample_map(sampler2D map, vec2 xz) {
	ivec2 size = textureSize(map, 0);
	float row = clamp(xz.y / ROW, 0.0, float(size.y - 1));
	return mix(sample_row(map, floor(row), xz.x, size), sample_row(map, floor(row) + 1.0, xz.x, size), fract(row));
}

// x: Sichtbarkeit (0 = unentdeckt), y: Helligkeit (erkundet gedämpft)
vec2 fog_factors(vec2 xz) {
	float cloud = texture(noise_soft, xz * 0.02 + TIME * vec2(0.004, 0.002)).r - 0.5;
	float fog = sample_map(fog_map, xz);
	fog = clamp(fog + cloud * 0.35 * (1.0 - abs(fog * 2.0 - 1.0)), 0.0, 1.0);
	return vec2(smoothstep(0.05, 0.42, fog), smoothstep(0.55, 0.95, fog));
}

vec3 apply_explored(vec3 color, float brightness) {
	float grey = dot(color, vec3(0.3, 0.59, 0.11));
	return mix(mix(color, vec3(grey) * vec3(0.92, 0.96, 1.08), 0.55) * 0.5, color, brightness);
}
