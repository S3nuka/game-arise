extends CanvasLayer
## Milestone 4 Action-RPG Raid HUD:
## - Top-Left: FPS, Graphics Preset [F4], Lock-On Target
## - Top-Center: Elite Boss Raid Bar (HP + Golden Break Gauge + Debuffs)
## - Top-Right: Live Combo Hit & Total Damage Counter
## - Bottom-Left: Hunter HP Bar & 3-Charge Dash Gauge
## - Bottom-Center: Pulsing [Q] SHADOW STEP QTE Banner
## - Bottom-Right: Dual-Weapon Loadout [F] + Cooldown Skill Slots [E] & [R]

@onready var screen_flash: ColorRect = $ScreenFlash
@onready var status_label: Label = $PanelContainer/MarginContainer/VBoxContainer/StatusLabel
@onready var target_label: Label = $PanelContainer/MarginContainer/VBoxContainer/TargetLabel

@onready var boss_panel: PanelContainer = $BossRaidPanel
@onready var boss_name_label: Label = $BossRaidPanel/MarginContainer/VBoxContainer/BossNameLabel
@onready var boss_hp_bar: ProgressBar = $BossRaidPanel/MarginContainer/VBoxContainer/BossHPBar
@onready var boss_hp_text: Label = $BossRaidPanel/MarginContainer/VBoxContainer/BossHPBar/BossHPText
@onready var boss_break_bar: ProgressBar = $BossRaidPanel/MarginContainer/VBoxContainer/BossBreakBar
@onready var boss_break_text: Label = $BossRaidPanel/MarginContainer/VBoxContainer/BossBreakBar/BossBreakText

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

@onready var active_weapon_label: Label = $LoadoutPanel/MarginContainer/VBoxContainer/ActiveWeaponLabel
@onready var swap_weapon_label: Label = $LoadoutPanel/MarginContainer/VBoxContainer/SwapWeaponLabel
@onready var wskill_label: Label = $LoadoutPanel/MarginContainer/VBoxContainer/SkillsRow/WeaponSkillBox/WSkillLabel
@onready var wskill_bar: ProgressBar = $LoadoutPanel/MarginContainer/VBoxContainer/SkillsRow/WeaponSkillBox/WSkillBar
@onready var askill_label: Label = $LoadoutPanel/MarginContainer/VBoxContainer/SkillsRow/ActiveSkillBox/ASkillLabel
@onready var askill_bar: ProgressBar = $LoadoutPanel/MarginContainer/VBoxContainer/SkillsRow/ActiveSkillBox/ASkillBar

@onready var legion_header: Label = $LegionPanel/MarginContainer/VBoxContainer/LegionHeader
@onready var legion_roster: Label = $LegionPanel/MarginContainer/VBoxContainer/LegionRoster
@onready var legion_btn_label: Label = $LegionPanel/MarginContainer/VBoxContainer/LegionBtnLabel
@onready var aria_label: Label = $LegionPanel/MarginContainer/VBoxContainer/SupportsRow/AriaLabel
@onready var kaelen_label: Label = $LegionPanel/MarginContainer/VBoxContainer/SupportsRow/KaelenLabel
@onready var extract_panel: PanelContainer = $ExtractPanel
@onready var extract_label: Label = $ExtractPanel/MarginContainer/ExtractLabel
@onready var hunter_rpg_label: Label = $PanelContainer/MarginContainer/VBoxContainer/HunterRPGLabel
@onready var gate_tracker_panel: PanelContainer = $GateTrackerPanel
@onready var gate_tracker_label: Label = $GateTrackerPanel/MarginContainer/GateTrackerLabel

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
	boss_panel.visible = false
	extract_panel.visible = false
	gate_tracker_panel.visible = false
	screen_flash.color.a = 0.0
	HunterSystem.stats_changed.connect(func(_d: Dictionary) -> void: _refresh_labels())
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

	if extract_panel.visible:
		_qte_pulse += real_delta * 8.0
		var ex_scale := 1.0 + sin(_qte_pulse) * 0.04
		extract_panel.pivot_offset = extract_panel.size * 0.5
		extract_panel.scale = Vector2(ex_scale, ex_scale)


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


func update_loadout(info: Dictionary) -> void:
	var accent: Color = info.get("accent_color", Color(0.45, 0.88, 1.0))
	active_weapon_label.text = "⚔ %s" % str(info.get("active_weapon", ""))
	active_weapon_label.add_theme_color_override("font_color", accent)
	swap_weapon_label.text = "[F / Scroll] Swap -> %s" % str(info.get("secondary_weapon", ""))

	var w_cd: float = float(info.get("weapon_skill_cd", 0.0))
	var w_max: float = maxf(float(info.get("weapon_skill_max_cd", 1.0)), 0.01)
	var w_name: String = str(info.get("weapon_skill_name", "Skill"))
	if w_cd <= 0.01:
		wskill_label.text = "[E] %s (READY)" % w_name
		wskill_bar.value = 1.0
	else:
		wskill_label.text = "[E] %s (%.1fs)" % [w_name, w_cd]
		wskill_bar.value = 1.0 - clampf(w_cd / w_max, 0.0, 1.0)

	var a_cd: float = float(info.get("active_skill_cd", 0.0))
	var a_max: float = maxf(float(info.get("active_skill_max_cd", 1.0)), 0.01)
	var a_name: String = str(info.get("active_skill_name", "Break Skill"))
	if a_cd <= 0.01:
		askill_label.text = "[R] %s (READY)" % a_name
		askill_bar.value = 1.0
	else:
		askill_label.text = "[R] %s (%.1fs)" % [a_name, a_cd]
		askill_bar.value = 1.0 - clampf(a_cd / a_max, 0.0, 1.0)


func update_boss_hud(data: Dictionary) -> void:
	var show_boss: bool = bool(data.get("visible", false))
	boss_panel.visible = show_boss
	if not show_boss:
		return

	var b_name: String = str(data.get("name", "Boss"))
	var def_down: float = float(data.get("def_down_timer", 0.0))
	if def_down > 0.0:
		boss_name_label.text = "%s   [▼ DEF DOWN %.1fs]" % [b_name, def_down]
	else:
		boss_name_label.text = b_name

	var hp: float = float(data.get("hp", 0.0))
	var max_hp: float = maxf(float(data.get("max_hp", 1.0)), 1.0)
	boss_hp_bar.max_value = max_hp
	boss_hp_bar.value = hp
	boss_hp_text.text = "%d / %d" % [roundi(hp), roundi(max_hp)]

	var is_broken: bool = bool(data.get("is_broken", false))
	var brk: float = float(data.get("break_val", 0.0))
	var max_brk: float = maxf(float(data.get("max_break", 1.0)), 1.0)
	boss_break_bar.max_value = max_brk
	if is_broken:
		boss_break_bar.value = 0.0
		boss_break_text.text = "★ BROKEN — +60%% DAMAGE (%.1fs) ★" % float(data.get("broken_timer", 0.0))
	else:
		boss_break_bar.value = brk
		boss_break_text.text = "BREAK GAUGE  %d / %d  (ARMORED)" % [roundi(brk), roundi(max_brk)]


func update_legion_hud(state: Dictionary) -> void:
	var count: int = int(state.get("deck_count", 0))
	var max_d: int = int(state.get("max_deck", 4))
	legion_header.text = "✦ SHADOW LEGION DECK (%d / %d)" % [count, max_d]

	var names: Array = state.get("deck_names", [])
	legion_roster.text = ", ".join(names)

	var active_t: float = float(state.get("legion_active", 0.0))
	var l_cd: float = float(state.get("legion_cd", 0.0))
	if active_t > 0.05:
		legion_btn_label.text = "[T] LEGION DEPLOYED (%.1fs) | CD %.1fs" % [active_t, l_cd]
	elif l_cd > 0.05:
		legion_btn_label.text = "[T] Summon Legion (CD %.1fs)" % l_cd
	else:
		legion_btn_label.text = "[T] Summon Legion (READY)"

	var a_cd: float = float(state.get("aria_cd", 0.0))
	aria_label.text = "[C] Aria: READY" if a_cd <= 0.05 else "[C] Aria: %.1fs" % a_cd

	var k_cd: float = float(state.get("kaelen_cd", 0.0))
	kaelen_label.text = "[V] Kaelen: READY" if k_cd <= 0.05 else "[V] Kaelen: %.1fs" % k_cd


func update_extraction_prompt(available: bool, remnant_name: String) -> void:
	extract_panel.visible = available
	if available:
		extract_label.text = "✦ [ G ]  EXTRACT SHADE: %s! ✦" % remnant_name.to_upper()


func update_gate_hud(info: Dictionary) -> void:
	var active: bool = bool(info.get("active", false))
	gate_tracker_panel.visible = active
	if not active:
		return

	var t_sec := maxi(0, roundi(float(info.get("time_left", 0.0))))
	var mins := t_sec / 60
	var secs := t_sec % 60
	gate_tracker_label.text = "⚔ %s\nWAVE %d / %d   |   ⏱ %02d:%02d" % [
		str(info.get("title", "GATE")),
		int(info.get("wave", 1)),
		int(info.get("max_waves", 3)),
		mins,
		secs,
	]
	var col := Color(1.0, 0.45, 0.48) if bool(info.get("is_red", false)) else Color(0.55, 0.90, 1.0)
	gate_tracker_label.add_theme_color_override("font_color", col)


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
	status_label.text = "FPS: %d  |  [F4] %s" % [fps, GraphicsManager.get_tier_name()]
	target_label.text = "Lock-On [Tab]: %s" % _locked_target_name
	var cp: int = int(HunterSystem.get_derived_stats().get("combat_power", 500))
	var pts_tag := " (+%d PTS!)" % HunterSystem.unspent_points if HunterSystem.unspent_points > 0 else ""
	hunter_rpg_label.text = "Lv.%d  |  CP: %d  |  [P] SYSTEM, GEAR & GATES%s" % [HunterSystem.level, cp, pts_tag]
