extends CanvasLayer
## Clean top-left status & controls overlay for Milestone 1.
## Shows live FPS, active Graphics Preset, and current Lock-On target.

@onready var status_label: Label = $PanelContainer/MarginContainer/VBoxContainer/StatusLabel
@onready var target_label: Label = $PanelContainer/MarginContainer/VBoxContainer/TargetLabel

var _locked_target_name: String = "None (Free Orbit)"


func _ready() -> void:
	GraphicsManager.quality_changed.connect(_on_quality_changed)
	_refresh_labels()


func _process(_delta: float) -> void:
	_refresh_labels()


func set_locked_target_name(target_name: String) -> void:
	_locked_target_name = target_name if not target_name.is_empty() else "None (Free Orbit)"


func _on_quality_changed(_tier_name: String, _particle_mult: float) -> void:
	_refresh_labels()


func _refresh_labels() -> void:
	var fps := Engine.get_frames_per_second()
	status_label.text = "FPS: %d  |  Graphics [F4]: %s" % [fps, GraphicsManager.get_tier_name()]
	target_label.text = "Lock-On [Tab / MMB]: %s" % _locked_target_name
