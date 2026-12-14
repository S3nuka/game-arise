shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec3 edge_color : source_color = vec3(0.45, 0.88, 1.0);
uniform vec3 wake_color : source_color = vec3(0.48, 0.20, 1.0);
uniform float emission_boost = 3.2;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float direction = 1.0;
uniform float arc_span = 1.45;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);

	// 0.0 rad is straight forward (-Z), positive is right (+X), negative is left (-X)
	float angle = atan(p.x, -p.y);
	float norm_angle = (angle * direction) / max(arc_span, 0.01);

	float head = mix(-0.85, 1.12, smoothstep(0.0, 0.62, progress));
	float tail = mix(-1.12, 0.96, smoothstep(0.16, 1.0, progress));

	float arc_window = step(tail, norm_angle) * step(norm_angle, head) * step(abs(norm_angle), 1.08);
	float along = clamp((norm_angle - tail) / max(head - tail, 0.001), 0.0, 1.0);

	// Crescent silhouette: tapered points at tip & tail, wider energy wake in the center
	float crescent_curve = sin(along * 3.14159265);
	float outer_r = 0.96;
	float inner_r = mix(0.88, 0.44, crescent_curve);

	float radial_mask = smoothstep(inner_r - 0.04, inner_r + 0.07, r)
		* (1.0 - smoothstep(outer_r - 0.05, outer_r, r));

	// Razor-hot outer rim + leading edge flash
	float outer_rim = smoothstep(0.78, 0.94, r);
	float leading_flash = pow(along, 1.6);
	float intensity = radial_mask * arc_window * (0.55 + 0.95 * leading_flash + 0.85 * outer_rim);

	float end_fade = 1.0 - smoothstep(0.70, 1.0, progress);
	float alpha = clamp(intensity * end_fade, 0.0, 1.0);

	vec3 col = mix(wake_color, edge_color, clamp(outer_rim * 0.75 + leading_flash * 0.55, 0.0, 1.0));
	col += vec3(0.85, 0.95, 1.0) * pow(outer_rim * leading_flash, 2.0) * 1.4;

	ALBEDO = col * emission_boost;
	ALPHA = alpha;
}
