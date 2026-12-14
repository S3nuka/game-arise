extends Node
## Global combat feedback manager ("Juice"):
## - Frame-accurate Hit-Stop using real-time timers (safe with future slow-mo)
## - Camera shake & FOV punch signals
## - Live combo hit counter for the HUD

signal camera_shake_requested(intensity: float, duration: float)
signal fov_punch_requested(amount_deg: float)
signal combo_updated(hit_count: int, total_damage: int)

const COMBO_RESET_TIME := 2.2

var base_time_scale: float = 1.0
var combo_hits: int = 0
var combo_damage: int = 0

var _hitstop_id: int = 0
var _combo_timer: float = 0.0


func _process(delta: float) -> void:
	if combo_hits > 0:
		# Use unscaled delta so slow-mo/hitstop doesn't prematurely expire or freeze UI timers weirdly
		var real_delta := delta / maxf(Engine.time_scale, 0.001)
		_combo_timer -= real_delta
		if _combo_timer <= 0.0:
			combo_hits = 0
			combo_damage = 0
			combo_updated.emit(0, 0)


func trigger_hit_stop(duration_sec: float = 0.045, freeze_scale: float = 0.05) -> void:
	_hitstop_id += 1
	var current_id := _hitstop_id
	Engine.time_scale = freeze_scale

	# 4th parameter (ignore_time_scale = true) ensures real wall-clock milliseconds
	await get_tree().create_timer(duration_sec, true, false, true).timeout
	if current_id == _hitstop_id:
		Engine.time_scale = base_time_scale


func request_camera_shake(intensity: float = 0.14, duration: float = 0.12) -> void:
	camera_shake_requested.emit(intensity, duration)


func request_fov_punch(amount_deg: float = 2.5) -> void:
	fov_punch_requested.emit(amount_deg)


func register_landed_hit(damage_dealt: int, is_finisher: bool = false) -> void:
	combo_hits += 1
	combo_damage += damage_dealt
	_combo_timer = COMBO_RESET_TIME
	combo_updated.emit(combo_hits, combo_damage)

	if is_finisher:
		trigger_hit_stop(0.085, 0.04)
		request_camera_shake(0.26, 0.18)
		request_fov_punch(4.2)
	else:
		trigger_hit_stop(0.045, 0.06)
		request_camera_shake(0.12, 0.10)
