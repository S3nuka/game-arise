extends Node
## Hardware-scalable graphics preset manager.
## Defaults to INTEGRATED for smooth 60 FPS on integrated GPUs, and scales up
## to ULTRA (SDFGI, SSR, Volumetric Fog, 4K shadows, 4x MSAA + TAA) for RTX 4070.
## Stores per-machine preference in user://graphics_settings.cfg (outside Git).

signal quality_changed(tier_name: String, particle_multiplier: float)

enum Tier {
	INTEGRATED = 0,
	BALANCED = 1,
	ULTRA = 2,
}

const SAVE_PATH := "user://graphics_settings.cfg"
const TIER_NAMES := {
	Tier.INTEGRATED: "Integrated (60 FPS Focus)",
	Tier.BALANCED: "Balanced",
	Tier.ULTRA: "Ultra (RTX 4070)",
}

var current_tier: Tier = Tier.INTEGRATED
var particle_multiplier: float = 0.30

var _environment: Environment
var _sun_light: DirectionalLight3D
var _accent_lights: Array[Light3D] = []


func _ready() -> void:
	_load_saved_tier()
	apply_tier(current_tier)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle_graphics"):
		cycle_tier()


func cycle_tier() -> void:
	var next_index := (int(current_tier) + 1) % 3
	apply_tier(next_index as Tier)
	_save_tier()


func register_scene_lighting(
	env: Environment,
	sun: DirectionalLight3D,
	accent_lights: Array[Light3D] = []
) -> void:
	_environment = env
	_sun_light = sun
	_accent_lights = accent_lights
	apply_tier(current_tier)


func get_tier_name() -> String:
	return TIER_NAMES.get(current_tier, "Integrated")


func apply_tier(tier: Tier) -> void:
	current_tier = tier
	var vp := get_viewport()

	match tier:
		Tier.INTEGRATED:
			particle_multiplier = 0.30
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.use_taa = false
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
			)
			_apply_environment_preset(false, false, false, false, 0.55, 0.05)
			_set_accent_shadows(false)

		Tier.BALANCED:
			particle_multiplier = 0.65
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.use_taa = false
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			)
			_apply_environment_preset(true, false, false, false, 0.85, 0.12)
			_set_accent_shadows(false)

		Tier.ULTRA:
			particle_multiplier = 1.00
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.use_taa = true
			RenderingServer.directional_shadow_atlas_set_size(4096, false)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			)
			_apply_environment_preset(true, true, true, true, 1.15, 0.22)
			_set_accent_shadows(true)

	quality_changed.emit(get_tier_name(), particle_multiplier)


func _apply_environment_preset(
	ssao: bool,
	ssr: bool,
	sdfgi: bool,
	volumetric_fog: bool,
	glow_power: float,
	bloom: float
) -> void:
	if _environment == null:
		return

	_environment.glow_enabled = true
	_environment.glow_intensity = glow_power
	_environment.glow_bloom = bloom
	_environment.ssao_enabled = ssao
	_environment.ssr_enabled = ssr
	_environment.sdfgi_enabled = sdfgi
	_environment.volumetric_fog_enabled = volumetric_fog
	if volumetric_fog:
		_environment.volumetric_fog_density = 0.016
		_environment.volumetric_fog_albedo = Color(0.24, 0.34, 0.68)


func _set_accent_shadows(enabled: bool) -> void:
	if _sun_light != null:
		_sun_light.shadow_enabled = true
	for light in _accent_lights:
		if is_instance_valid(light):
			light.shadow_enabled = enabled


func _load_saved_tier() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		var saved := int(cfg.get_value("graphics", "tier", int(Tier.INTEGRATED)))
		current_tier = clampi(saved, 0, 2) as Tier


func _save_tier() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "tier", int(current_tier))
	cfg.save(SAVE_PATH)
