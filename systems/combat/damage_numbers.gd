class_name DamageNumbers
extends RefCounted
## Spawns crisp, billboarded 3D anime damage popups with critical-hit styling.


static func spawn(
	parent_scene: Node,
	world_pos: Vector3,
	amount: int,
	is_crit: bool = false,
	is_finisher: bool = false
) -> void:
	if parent_scene == null:
		return

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.pixel_size = 0.0055

	if is_crit:
		label.text = "%d!" % amount
		label.font_size = 58 if is_finisher else 50
		label.modulate = Color(1.0, 0.82, 0.22, 1.0)
	elif is_finisher:
		label.text = str(amount)
		label.font_size = 48
		label.modulate = Color(0.58, 0.84, 1.0, 1.0)
	else:
		label.text = str(amount)
		label.font_size = 40
		label.modulate = Color(0.94, 0.97, 1.0, 1.0)

	label.outline_size = 12
	label.outline_modulate = Color(0.03, 0.04, 0.09, 0.95)

	parent_scene.add_child(label)

	var jitter := Vector3(
		randf_range(-0.32, 0.32),
		randf_range(0.15, 0.45),
		randf_range(-0.25, 0.25)
	)
	var start_pos := world_pos + jitter
	label.global_position = start_pos
	label.scale = Vector3.ONE * 0.35

	var peak_scale := 1.28 if (is_crit or is_finisher) else 1.05
	var rise_height := 1.15 if (is_crit or is_finisher) else 0.85

	var tween := parent_scene.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", start_pos + Vector3(jitter.x * 0.6, rise_height, 0.0), 0.55)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector3.ONE * peak_scale, 0.11)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector3.ONE * 0.82, 0.44)\
		.set_delay(0.11)
	tween.tween_property(label, "modulate:a", 0.0, 0.22)\
		.set_delay(0.33)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.22)\
		.set_delay(0.33)

	tween.chain().tween_callback(label.queue_free)


static func spawn_callout(
	parent_scene: Node,
	world_pos: Vector3,
	message: String,
	color: Color = Color(0.45, 0.92, 1.0, 1.0)
) -> void:
	if parent_scene == null:
		return

	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 12
	label.outline_render_priority = 11
	label.pixel_size = 0.0052
	label.font_size = 44
	label.text = message
	label.modulate = color
	label.outline_size = 12
	label.outline_modulate = Color(0.03, 0.04, 0.10, 0.96)

	parent_scene.add_child(label)
	label.global_position = world_pos
	label.scale = Vector3.ONE * 0.4

	var tween := parent_scene.create_tween()
	tween.set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", world_pos + Vector3(0.0, 0.95, 0.0), 0.70)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector3.ONE * 1.15, 0.12)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.25).set_delay(0.45)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.25).set_delay(0.45)
	tween.chain().tween_callback(label.queue_free)
