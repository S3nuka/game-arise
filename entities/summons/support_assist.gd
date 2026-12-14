class_name SupportAssistActor
extends RefCounted
## Spawns a brief 3D Off-Field Support Hunter appearance onto the battlefield,
## executes their signature buff/heal or Break/Frostbite strike, and warps out.


static func spawn_hunter_cameo(
	scene_root: Node,
	world_pos: Vector3,
	facing_dir: Vector3,
	hunter_name: String,
	accent_color: Color
) -> void:
	if scene_root == null:
		return

	var root := Node3D.new()
	scene_root.add_child(root)
	root.global_position = world_pos
	if facing_dir.length_squared() > 0.001:
		root.rotation.y = atan2(-facing_dir.x, -facing_dir.z)

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.39
	cap.height = 1.80
	var mat := StandardMaterial3D.new()
	mat.albedo_color = accent_color.darkened(0.45)
	mat.emission_enabled = true
	mat.emission = accent_color
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cap.material = mat
	body.mesh = cap
	body.position = Vector3(0.0, 0.9, 0.0)
	root.add_child(body)

	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.pixel_size = 0.0044
	tag.font_size = 30
	tag.outline_size = 9
	tag.modulate = accent_color.lightened(0.3)
	tag.text = "★ SUPPORT: %s" % hunter_name
	tag.position = Vector3(0.0, 2.25, 0.0)
	root.add_child(tag)

	SlashVFX.spawn_shockwave_ring(scene_root, world_pos, accent_color, 3.6, 0.34)

	root.scale = Vector3(0.3, 1.3, 0.3)
	var tw := scene_root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.65)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.parallel().tween_property(root, "scale", Vector3(0.2, 1.4, 0.2), 0.22)
	tw.tween_callback(root.queue_free)
