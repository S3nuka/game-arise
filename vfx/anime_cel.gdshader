shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec4 albedo_color : source_color = vec4(0.14, 0.16, 0.24, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.06, 0.06, 0.14, 1.0);
uniform vec4 rim_color : source_color = vec4(0.35, 0.78, 1.0, 1.0);
uniform float rim_power : hint_range(1.0, 8.0) = 3.2;
uniform float rim_intensity : hint_range(0.0, 3.0) = 0.85;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 8.0) = 0.0;

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 0.45;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	EMISSION = emission_color.rgb * emission_energy + rim_color.rgb * (fresnel * rim_intensity);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT) * ATTENUATION;
	// Crisp 2-step anime cel band with stylized cool shadow floor
	float lit_band = smoothstep(-0.04, 0.04, ndotl);
	float high_band = smoothstep(0.52, 0.58, ndotl);

	vec3 shaded = mix(shadow_tint.rgb, ALBEDO, lit_band);
	shaded = mix(shaded, ALBEDO * 1.16, high_band * 0.45);
	DIFFUSE_LIGHT += shaded * LIGHT_COLOR * 0.55;

	// Sharp anime specular highlight spot
	vec3 half_vec = normalize(VIEW + LIGHT);
	float spec = smoothstep(0.90, 0.94, max(dot(NORMAL, half_vec), 0.0)) * lit_band;
	SPECULAR_LIGHT += LIGHT_COLOR * spec * 0.35;
}
