class_name SlashVFX
extends RefCounted
## Spawns procedural 3D glowing crescent blade waves and hardware-scaled GPU hit sparks.

const SLASH_SHADER := preload("res://vfx/slash_arc.gdshader")


static func spawn_slash(
	parent_node: Node3D,
	local_offset: Vector3,
	tilt_deg: float,
	direction: float,
	radius_scale: float = 1.0,
	edge_col: Color = Color(0.42, 0.86, 1.0),
	wake_col: Color = Color(0.48, 0.22, 1.0),
	duration: float = 0.20
) -> void:
	if parent_node == null:
		return

	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	var diameter := 3.3 * radius_scale
	plane.size = Vector2(diameter, diameter)

	var mat := ShaderMaterial.new()
	mat.shader = SLASH_SHADER
	mat.set_shader_parameter("direction", direction)
	mat.set_shader_parameter("edge_color", Vector3(edge_col.r, edge_col.g, edge_col.b))
	mat.set_shader_parameter("wake_color", Vector3(wake_col.r, wake_col.g, wake_col.b))
	mat.set_shader_parameter("progress", 0.0)
	plane.material = mat

	mesh_inst.mesh = plane
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent_node.add_child(mesh_inst)
	mesh_inst.position = local_offset
	mesh_inst.rotation_degrees = Vector3(0.0, 0.0, tilt_deg)

	var tween := parent_node.create_tween()
	tween.tween_method(
		func(val: float) -> void: mat.set_shader_parameter("progress", val),
		0.0,
		1.0,
		duration
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(mesh_inst.queue_free)


static func spawn_hit_sparks(
	scene_root: Node,
	world_pos: Vector3,
	is_finisher: bool = false
) -> void:
	if scene_root == null:
		return

	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = 28 if is_finisher else 16
	particles.amount_ratio = clampf(GraphicsManager.particle_multiplier, 0.25, 1.0)
	particles.lifetime = 0.28 if is_finisher else 0.20
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var proc := ParticleProcessMaterial.new()
	proc.direction = Vector3(0.0, 0.4, 0.0)
	proc.spread = 180.0
	proc.initial_velocity_min = 4.5
	proc.initial_velocity_max = 10.5 if is_finisher else 7.8
	proc.gravity = Vector3(0.0, -14.0, 0.0)
	proc.damping_min = 6.0
	proc.damping_max = 10.0
	proc.scale_min = 0.6
	proc.scale_max = 1.3 if is_finisher else 1.0
	particles.process_material = proc

	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var col := Color(0.55, 0.92, 1.0) if not is_finisher else Color(0.78, 0.58, 1.0)
	spark_mat.albedo_color = col

	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	quad.material = spark_mat
	particles.draw_pass_1 = quad

	scene_root.add_child(particles)
	particles.global_position = world_pos
	particles.emitting = true

	var cleanup := scene_root.get_tree().create_timer(0.5)
	cleanup.timeout.connect(particles.queue_free)
