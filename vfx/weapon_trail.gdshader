shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec3 tip_color : source_color = vec3(0.45, 0.90, 1.0);
uniform vec3 base_color : source_color = vec3(0.52, 0.20, 1.0);
uniform float emission_strength = 2.8;

void fragment() {
	// UV.x: 0.0 = newest blade edge, 1.0 = oldest fading tail
	// UV.y: 0.0 = blade base (hilt), 1.0 = blade tip
	float age_fade = pow(1.0 - clamp(UV.x, 0.0, 1.0), 1.65);
	float tip_bias = smoothstep(0.08, 0.98, UV.y);
	float hot_rim = smoothstep(0.78, 1.0, UV.y) * (1.0 - smoothstep(0.0, 0.35, UV.x));

	vec3 col = mix(base_color, tip_color, tip_bias);
	col += vec3(0.9, 0.96, 1.0) * hot_rim * 1.2;

	ALBEDO = col * emission_strength;
	ALPHA = clamp(age_fade * (0.28 + 0.72 * tip_bias), 0.0, 0.95);
}
