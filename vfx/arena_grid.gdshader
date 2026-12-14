shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.05, 0.06, 0.10);
uniform vec3 grid_color : source_color = vec3(0.18, 0.40, 0.85);
uniform float grid_scale = 2.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 coord = world_pos.xz / grid_scale;
	vec2 grid = abs(fract(coord - 0.5) - 0.5) / fwidth(coord);
	float minor_mask = 1.0 - min(min(grid.x, grid.y), 1.0);

	vec2 major_coord = world_pos.xz / (grid_scale * 5.0);
	vec2 major_grid = abs(fract(major_coord - 0.5) - 0.5) / fwidth(major_coord);
	float major_mask = 1.0 - min(min(major_grid.x, major_grid.y), 1.0);

	float dist_fade = clamp(1.0 - length(world_pos.xz) / 42.0, 0.08, 1.0);
	float glow = (minor_mask * 0.30 + major_mask * 0.85) * dist_fade;

	ALBEDO = mix(base_color, grid_color, clamp(glow, 0.0, 1.0));
	EMISSION = grid_color * glow * 0.85;
	ROUGHNESS = 0.24;
	METALLIC = 0.22;
}
