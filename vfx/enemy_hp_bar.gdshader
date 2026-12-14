shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled;

uniform float hp_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float trail_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float has_break_bar : hint_range(0.0, 1.0) = 0.0;
uniform float break_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float is_broken : hint_range(0.0, 1.0) = 0.0;

uniform vec3 fill_color : source_color = vec3(0.96, 0.22, 0.34);
uniform vec3 trail_color : source_color = vec3(1.0, 0.88, 0.55);
uniform vec3 break_color : source_color = vec3(1.0, 0.78, 0.22);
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
	float border_x = step(0.015, UV.x) * step(UV.x, 0.985);
	float inner_x = clamp((UV.x - 0.015) / 0.97, 0.0, 1.0);
	vec3 border_col = vec3(0.24, 0.36, 0.62);

	if (has_break_bar < 0.5) {
		float border_y = step(0.14, UV.y) * step(UV.y, 0.86);
		float inside = border_x * border_y;
		vec3 col = bg_color;
		if (inner_x <= hp_ratio) {
			col = fill_color * mix(0.82, 1.18, 1.0 - UV.y);
		} else if (inner_x <= trail_ratio) {
			col = trail_color;
		}
		ALBEDO = mix(border_col, col, inside);
		ALPHA = 0.92;
	} else {
		// Top 58%: Red HP bar; Bottom 30%: Golden Break Gauge
		bool in_hp_band = (UV.y >= 0.08 && UV.y <= 0.58);
		bool in_break_band = (UV.y >= 0.68 && UV.y <= 0.94);

		if (in_hp_band && border_x > 0.5) {
			vec3 col = bg_color;
			if (inner_x <= hp_ratio) {
				col = fill_color * mix(0.85, 1.18, (0.58 - UV.y) / 0.5);
			} else if (inner_x <= trail_ratio) {
				col = trail_color;
			}
			ALBEDO = col;
			ALPHA = 0.94;
		} else if (in_break_band && border_x > 0.5) {
			vec3 col = bg_color;
			if (is_broken > 0.5) {
				// Flashing shattered state
				col = vec3(0.55, 0.25, 0.85) * (0.6 + 0.4 * sin(TIME * 14.0));
			} else if (inner_x <= break_ratio) {
				col = break_color * 1.15;
			}
			ALBEDO = col;
			ALPHA = 0.94;
		} else {
			ALBEDO = border_col * 0.65;
			ALPHA = 0.72;
		}
	}
}
