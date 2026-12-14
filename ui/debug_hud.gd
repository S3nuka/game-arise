extends CanvasLayer
## Milestone 3 Action-RPG HUD:
## - Top-Left: FPS, Graphics Preset [F4], Lock-On Target & Controls
## - Top-Right: Live Combo Hit & Total Damage Counter
## - Bottom-Left: Hunter HP Bar & 3-Charge Dash Stamina Gauge
## - Center-Right: Pulsing [Q] SHADOW STEP QTE Banner + Countdown Bar
## - Full-Screen: Non-blocking impact / Extreme Evasion screen flash

@onready var screen_flash: ColorRect = $ScreenFlash
@onready var status_label: Label = $PanelContainer/MarginContainer/VBoxContainer/StatusLabel
@onready var target_label: Label = $PanelContainer/MarginContainer/VBoxContainer/TargetLabel

@onready var combo_box: VBoxContainer = $ComboContainer
@onready var combo_hits_label: Label = $ComboContainer/ComboHitsLabel
@onready var combo_dmg_label: Label = $ComboContainer/ComboDamageLabel

@onready var hp_bar: ProgressBar = $PlayerVitalsPanel/MarginContainer/VBoxContainer/HPBar
@onready var hp_text: Label = $PlayerVitalsPanel/MarginContainer/VBoxContainer/HPBar/HPText
@onready var dash_bars: Array[ProgressBar] = [
	$PlayerVitalsPanel/MarginContainer/VBoxContainer/DashRow/Dash1,
	$PlayerVitalsPanel/MarginContainer/VBoxContainer/DashRow/Dash2,
	$PlayerVitalsPanel/MarginContainer/VBoxContainer/DashRow/Dash3,
]

@onready var qte_panel: PanelContainer = $QTEPanel
@onready var qte_title: Label = $QTEPanel/MarginContainer/VBoxContainer/QTELabel
@onready var qte_timer_bar: ProgressBar = $QTEPanel/MarginContainer/VBoxContainer/QTETimerBar

var _locked_target_name: String = "None (Free Orbit)"
var _flash_alpha: float = 0.0
var _flash_fade_speed: float = 2.0
var _qte_pulse: float = 0.0


func _ready() -> void:
	GraphicsManager.quality_changed.connect(_on_quality_changed)
	CombatJuice.combo_updated.connect(_on_combo_updated)
	CombatJuice.screen_flash_requested.connect(_on_screen_flash_requested)
	combo_box.visible = false
	qte_panel.visible = false
	screen_flash.color.a = 0.0
	_refresh_labels()


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_refresh_labels()

	if combo_box.visible:
		combo_box.scale = combo_box.scale.lerp(Vector2.ONE, clampf(real_delta * 12.0, 0.0, 1.0))

	if _flash_alpha > 0.0:
		_flash_alpha = move_toward(_flash_alpha, 0.0, real_delta * _flash_fade_speed)
		screen_flash.color.a = _flash_alpha

	if qte_panel.visible:
		_qte_pulse += real_delta * 9.0
		var pulse_scale := 1.0 + sin(_qte_pulse) * 0.045
		qte_panel.pivot_offset = qte_panel.size * 0.5
		qte_panel.scale = Vector2(pulse_scale, pulse_scale)


func set_locked_target_name(target_name: String) -> void:
	_locked_target_name = target_name if not target_name.is_empty() else "None (Free Orbit)"


func update_player_hp(current_hp: float, max_hp: float) -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = current_hp
	hp_text.text = "HP  %d / %d" % [roundi(current_hp), roundi(max_hp)]


func update_player_dash(charges: int, _max_charges: int, recharge_progress: float) -> void:
	for i in range(dash_bars.size()):
		if i < charges:
			dash_bars[i].value = 1.0
		elif i == charges:
			dash_bars[i].value = clampf(recharge_progress, 0.0, 1.0)
		else:
			dash_bars[i].value = 0.0


func update_qte_state(available: bool, remaining_sec: float, total_sec: float, skill_name: String) -> void:
	if not available:
		qte_panel.visible = false
		return

	if not qte_panel.visible:
		_qte_pulse = 0.0
	qte_panel.visible = true
	qte_title.text = "[ Q ]  %s — QTE READY!" % skill_name
	qte_timer_bar.max_value = maxf(total_sec, 0.01)
	qte_timer_bar.value = remaining_sec


func _on_screen_flash_requested(color: Color, duration: float) -> void:
	screen_flash.color = color
	_flash_alpha = color.a
	_flash_fade_speed = color.a / maxf(duration, 0.05)


func _on_quality_changed(_tier_name: String, _particle_mult: float) -> void:
	_refresh_labels()


func _on_combo_updated(hit_count: int, total_damage: int) -> void:
	if hit_count <= 0:
		combo_box.visible = false
		return

	combo_box.visible = true
	combo_hits_label.text = "%d HIT%s" % [hit_count, "S" if hit_count > 1 else ""]
	combo_dmg_label.text = "TOTAL DMG: %d" % total_damage
	combo_box.pivot_offset = combo_box.size * 0.5
	combo_box.scale = Vector2(1.22, 1.22)


func _refresh_labels() -> void:
	var fps := Engine.get_frames_per_second()
	status_label.text = "FPS: %d  |  Graphics [F4]: %s" % [fps, GraphicsManager.get_tier_name()]
	target_label.text = "Lock-On [Tab / MMB]: %s" % _locked_target_name
