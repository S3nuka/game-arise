shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform float fill_progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 danger_color : source_color = vec3(1.0, 0.18, 0.28);
uniform float cone_half_angle = 1.15;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);

	// Forward (-Z) is p.y < 0 -> angle 0.0 straight ahead
	float angle = abs(atan(p.x, -p.y));
	float in_cone = (1.0 - smoothstep(cone_half_angle - 0.06, cone_half_angle, angle))
		* step(r, 0.98) * step(0.14, r);

	// Crisp outer boundary + side edges of the attack cone
	float outer_rim = smoothstep(0.91, 0.96, r) * (1.0 - smoothstep(0.97, 0.99, r));
	float side_edge = smoothstep(cone_half_angle - 0.08, cone_half_angle - 0.02, angle)
		* step(angle, cone_half_angle);

	// Expanding inner timing wave: reaches outer_rim right at fill_progress == 1.0!
	float fill_r = mix(0.14, 0.96, fill_progress);
	float inner_fill = step(r, fill_r) * 0.28;
	float wave_edge = smoothstep(fill_r - 0.08, fill_r, r) * step(r, fill_r) * 0.65;

	// Urgent flash in the final 18% of windup ("DODGE NOW!")
	float imminent_flash = smoothstep(0.82, 1.0, fill_progress) * 0.55;

	float intensity = in_cone * (0.20 + outer_rim * 1.1 + side_edge * 0.8 + inner_fill + wave_edge + imminent_flash);
	ALBEDO = danger_color * (1.4 + imminent_flash * 1.6);
	ALPHA = clamp(intensity, 0.0, 0.92);
}
