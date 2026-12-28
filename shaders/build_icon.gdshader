shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// Immer zur Kamera gedrehte Bauplatzsymbole. INSTANCE_CUSTOM.x = Feld im
// Atlas, INSTANCE_CUSTOM.y = Deckkraft.

uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float cells = 6.0;

varying flat vec2 cell;

void vertex() {
	cell = INSTANCE_CUSTOM.xy;
	vec4 center = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	// Aus der Ferne wachsen die Symbole leicht mit, bleiben also lesbar.
	float grow = clamp(-center.z / 38.0, 1.0, 1.7);
	POSITION = PROJECTION_MATRIX * (center + vec4(VERTEX.xy * grow, 0.0, 0.0) + vec4(0.0, 0.0, 0.8, 0.0));
}

void fragment() {
	vec4 texel = texture(atlas, vec2((UV.x + cell.x) / cells, UV.y));
	ALBEDO = texel.rgb;
	ALPHA = texel.a * cell.y;
}
