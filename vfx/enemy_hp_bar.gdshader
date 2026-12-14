shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled;

uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float trail_ratio : hint_range(0.0, 1.0) = 1.0;
uniform vec3 fill_color : source_color = vec3(0.96, 0.22, 0.34);
uniform vec3 trail_color : source_color = vec3(1.0, 0.88, 0.55);
uniform vec3 bg_color : source_color = vec3(0.05, 0.06, 0.11);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
}

void fragment() {
	// Thin dark border around the bar
	float border_x = step(0.015, UV.x) * step(UV.x, 0.985);
	float border_y = step(0.14, UV.y) * step(UV.y, 0.86);
	float inside = border_x * border_y;

	float inner_x = clamp((UV.x - 0.015) / 0.97, 0.0, 1.0);

	vec3 col = bg_color;
	if (inner_x <= hp_ratio) {
		// Subtle vertical highlight for crisp anime bar look
		float sheen = mix(0.82, 1.18, 1.0 - UV.y);
		col = fill_color * sheen;
	} else if (inner_x <= trail_ratio) {
		col = trail_color;
	}

	vec3 border_col = vec3(0.24, 0.36, 0.62);
	ALBEDO = mix(border_col, col, inside);
	ALPHA = 0.92;
}
