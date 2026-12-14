extends CanvasLayer
## Clean top-left status & controls overlay + live right-side Anime Combo Counter.

@onready var status_label: Label = $PanelContainer/MarginContainer/VBoxContainer/StatusLabel
@onready var target_label: Label = $PanelContainer/MarginContainer/VBoxContainer/TargetLabel
@onready var combo_box: VBoxContainer = $ComboContainer
@onready var combo_hits_label: Label = $ComboContainer/ComboHitsLabel
@onready var combo_dmg_label: Label = $ComboContainer/ComboDamageLabel

var _locked_target_name: String = "None (Free Orbit)"


func _ready() -> void:
	GraphicsManager.quality_changed.connect(_on_quality_changed)
	CombatJuice.combo_updated.connect(_on_combo_updated)
	combo_box.visible = false
	_refresh_labels()


func _process(_delta: float) -> void:
	_refresh_labels()
	if combo_box.visible:
		combo_box.scale = combo_box.scale.lerp(Vector2.ONE, 0.18)


func set_locked_target_name(target_name: String) -> void:
	_locked_target_name = target_name if not target_name.is_empty() else "None (Free Orbit)"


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
