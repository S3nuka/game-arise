extends CanvasLayer
## Milestone 6: Glowing Blue "THE SYSTEM" RPG & Gate Terminal Window [P / H / I].
## Releases mouse cursor when opened so the player can allocate STR/AGI/PER/INT/VIT,
## equip 2pc/4pc Set Artifacts, and launch E-Rank through S-Rank Red Gates.

const STAT_DESCRIPTIONS := {
	"STR": "Strength (+3.5% Weapon & Skill ATK)",
	"AGI": "Agility (+1.2% Crit Rate, +2.5% Crit DMG, +SPD)",
	"PER": "Perception (+3.0% Break DMG, +Min DMG Floor)",
	"INT": "Intelligence (-2.2% Skill CD, +4.0% Legion ATK)",
	"VIT": "Vitality (+35 Max HP, +1.2% DMG Reduction)",
}

var gate_manager: Node = null

@onready var root_backdrop: ColorRect = $Backdrop
@onready var header_summary: Label = $Backdrop/MainWindow/Margin/OuterVBox/TopBar/HeaderSummary
@onready var close_btn: Button = $Backdrop/MainWindow/Margin/OuterVBox/TopBar/CloseButton

@onready var points_label: Label = $Backdrop/MainWindow/Margin/OuterVBox/Columns/StatsCol/PointsLabel
@onready var stats_list: VBoxContainer = $Backdrop/MainWindow/Margin/OuterVBox/Columns/StatsCol/StatsList
@onready var derived_label: Label = $Backdrop/MainWindow/Margin/OuterVBox/Columns/StatsCol/DerivedSummary

@onready var equipped_list: VBoxContainer = $Backdrop/MainWindow/Margin/OuterVBox/Columns/GearCol/EquippedList
@onready var set_bonus_label: Label = $Backdrop/MainWindow/Margin/OuterVBox/Columns/GearCol/SetBonusLabel
@onready var equip_best_btn: Button = $Backdrop/MainWindow/Margin/OuterVBox/Columns/GearCol/EquipBestBtn
@onready var bag_list: VBoxContainer = $Backdrop/MainWindow/Margin/OuterVBox/Columns/GearCol/BagScroll/BagList

@onready var gates_list: VBoxContainer = $Backdrop/MainWindow/Margin/OuterVBox/Columns/GatesCol/GatesList

var _stat_val_labels: Dictionary = {}
var _stat_add_buttons: Dictionary = {}


func _ready() -> void:
	visible = false
	close_btn.pressed.connect(close_menu)
	equip_best_btn.pressed.connect(_on_equip_best_pressed)

	HunterSystem.stats_changed.connect(func(_d: Dictionary) -> void: if visible: refresh_all())
	HunterSystem.artifacts_changed.connect(func() -> void: if visible: refresh_all())
	HunterSystem.leveled_up.connect(func(_l: int, _p: int) -> void: if visible: refresh_all())

	_build_stat_rows()
	_build_gate_buttons()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_system_menu"):
		if visible:
			close_menu()
		else:
			open_menu()
		get_viewport().set_input_as_handled()
	elif visible and event.is_action_pressed("toggle_cursor"):
		close_menu()
		get_viewport().set_input_as_handled()


func open_menu() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh_all()


func close_menu() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func refresh_all() -> void:
	var derived := HunterSystem.get_derived_stats()
	var cp: int = int(derived.get("combat_power", 500))
	header_summary.text = "LV. %d   |   EXP: %d / %d   |   COMBAT POWER (CP): %d" % [
		HunterSystem.level,
		HunterSystem.current_exp,
		HunterSystem.exp_to_next,
		cp
	]

	points_label.text = "Available Stat Points: %d" % HunterSystem.unspent_points
	for key in ["STR", "AGI", "PER", "INT", "VIT"]:
		var val_lbl := _stat_val_labels[key] as Label
		val_lbl.text = "%s: %d" % [key, int(HunterSystem.stats[key])]
		var btn := _stat_add_buttons[key] as Button
		btn.disabled = (HunterSystem.unspent_points <= 0)

	derived_label.text = (
		"ATK Mult: x%.2f  |  Max HP: %d  |  DMG Reduc: %d%%\n"
		+ "Crit Bonus: +%d%% (x%.2f)  |  Break Mult: x%.2f\n"
		+ "Skill CDR: -%d%%  |  Legion Summon ATK: x%.2f"
	) % [
		float(derived.get("atk_mult", 1.0)),
		roundi(float(derived.get("max_hp", 500.0))),
		roundi(float(derived.get("dmg_reduction", 0.0)) * 100.0),
		roundi(float(derived.get("crit_rate_bonus", 0.0)) * 100.0),
		float(derived.get("crit_dmg_mult", 1.65)),
		float(derived.get("break_mult", 1.0)),
		roundi((1.0 - float(derived.get("cdr_mult", 1.0))) * 100.0),
		float(derived.get("legion_atk_mult", 1.0)),
	]

	_refresh_artifacts_ui(derived)


func _build_stat_rows() -> void:
	for key in ["STR", "AGI", "PER", "INT", "VIT"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vbox.add_theme_constant_override("separation", 1)

		var val_lbl := Label.new()
		val_lbl.add_theme_font_size_override("font_size", 14)
		val_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
		vbox.add_child(val_lbl)
		_stat_val_labels[key] = val_lbl

		var desc_lbl := Label.new()
		desc_lbl.text = str(STAT_DESCRIPTIONS[key])
		desc_lbl.add_theme_font_size_override("font_size", 10)
		desc_lbl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.92))
		vbox.add_child(desc_lbl)
		row.add_child(vbox)

		var add_btn := Button.new()
		add_btn.text = " +1 "
		add_btn.custom_minimum_size = Vector2(46, 30)
		var captured_key: String = key
		add_btn.pressed.connect(func() -> void:
			HunterSystem.allocate_stat(captured_key, 1)
			refresh_all()
		)
		row.add_child(add_btn)
		_stat_add_buttons[key] = add_btn

		stats_list.add_child(row)


func _refresh_artifacts_ui(derived: Dictionary) -> void:
	for child in equipped_list.get_children():
		child.queue_free()

	for slot_id in [0, 1, 2, 3]:
		var slot_title: String = str(HunterSystem.SLOT_NAMES[slot_id])
		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 12)
		var item = HunterSystem.equipped_artifacts[slot_id]
		if item == null:
			lbl.text = "%s: [ Empty Slot ]" % slot_title
			lbl.add_theme_color_override("font_color", Color(0.50, 0.56, 0.68))
		else:
			var d: Dictionary = item
			var rar: int = int(d["rarity"])
			lbl.text = "%s: %s (+%d%% ATK, +%d HP)" % [
				slot_title,
				str(d["name"]),
				roundi(float(d["atk_pct"]) * 100.0),
				int(d["hp_flat"]),
			]
			lbl.add_theme_color_override("font_color", HunterSystem.RARITY_COLORS[rar])
		equipped_list.add_child(lbl)

	var set_lines: Array = derived.get("active_set_lines", [])
	if set_lines.is_empty():
		set_bonus_label.text = "Active Set Bonuses: None (Equip 2 or 4 matching pieces)"
	else:
		set_bonus_label.text = "✦ " + "\n✦ ".join(set_lines)

	for child in bag_list.get_children():
		child.queue_free()

	for i in range(HunterSystem.artifact_bag.size()):
		var item: Dictionary = HunterSystem.artifact_bag[i]
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", HunterSystem.RARITY_COLORS[int(item["rarity"])])
		btn.text = "Equip %s (Score %d | +%d%% ATK, +%d%% Crit)" % [
			str(item["name"]),
			int(item["score"]),
			roundi(float(item["atk_pct"]) * 100.0),
			roundi(float(item["crit_pct"]) * 100.0),
		]
		var idx := i
		btn.pressed.connect(func() -> void:
			HunterSystem.equip_from_bag(idx)
			refresh_all()
		)
		bag_list.add_child(btn)


func _build_gate_buttons() -> void:
	var order := ["E", "C", "A", "S"]
	var descs := {
		"E": "E-RANK GATE — Watchman Outpost\nRec. CP: 500  |  +140 EXP  |  2 Common–Rare Artifacts",
		"C": "C-RANK GATE — Iron Sentinel Crypt\nRec. CP: 900  |  +270 EXP  |  2 Rare–Heroic Artifacts",
		"A": "A-RANK GATE — High Citadel\nRec. CP: 1,450  |  +480 EXP  |  3 Heroic–Legendary Artifacts",
		"S": "S-RANK RED GATE — Monarch's Altar\nRec. CP: 2,100  |  +900 EXP  |  3 Guaranteed LEGENDARY Artifacts!",
	}

	for rk in order:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 56)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 12)
		btn.text = str(descs[rk])
		if rk == "S":
			btn.add_theme_color_override("font_color", Color(1.0, 0.42, 0.45))
		elif rk == "A":
			btn.add_theme_color_override("font_color", Color(0.85, 0.60, 1.0))
		else:
			btn.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0))

		var rank_code: String = rk
		btn.pressed.connect(func() -> void:
			if gate_manager != null:
				gate_manager.call("start_gate", rank_code)
			close_menu()
		)
		gates_list.add_child(btn)

	var abort_btn := Button.new()
	abort_btn.custom_minimum_size = Vector2(0, 38)
	abort_btn.text = "Return to Free Training Arena (End Active Gate)"
	abort_btn.pressed.connect(func() -> void:
		if gate_manager != null:
			gate_manager.call("abort_gate")
		close_menu()
	)
	gates_list.add_child(abort_btn)


func _on_equip_best_pressed() -> void:
	HunterSystem.equip_best_artifacts()
	refresh_all()
