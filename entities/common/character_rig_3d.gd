class_name CharacterRig3D
extends Node3D
## Milestone 7 Reusable 3D Character Rig & Cel-Shader Controller.
## Loads any articulated/skeletal .glb character scene, upgrades its surfaces to
## AnimeCelShader + Inverted-Hull Ink Outlines, manages crossfaded locomotion and
## combat animations, and mounts 3D weapons + WeaponTrail3D ribbons to hand sockets.

const CEL_SHADER := preload("res://vfx/anime_cel.gdshader")
const OUTLINE_SHADER := preload("res://vfx/anime_outline.gdshader")

var model_instance: Node3D = null
var anim_player: AnimationPlayer = null

var _meshes: Array[MeshInstance3D] = []
var _outline_mat: ShaderMaterial
var _action_lock_timer: float = 0.0
var _current_loco: String = ""


func setup_rig(
	glb_scene: PackedScene,
	rim_color: Color = Color(0.38, 0.82, 1.0),
	outline_width: float = 0.016,
	rig_scale: float = 1.0
) -> void:
	if glb_scene == null:
		return

	for c in get_children():
		c.queue_free()
	_meshes.clear()

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = OUTLINE_SHADER
	_outline_mat.set_shader_parameter("outline_width", outline_width)
	_outline_mat.set_shader_parameter("outline_color", Color(0.02, 0.02, 0.06, 1.0))

	model_instance = glb_scene.instantiate() as Node3D
	add_child(model_instance)
	model_instance.scale = Vector3.ONE * rig_scale

	_convert_Hierarchy_to_anime_cel(model_instance, rim_color)

	anim_player = _find_anim_player(model_instance)
	if anim_player != null:
		_configure_loop_modes()
		play_locomotion("idle", 1.0)


func _process(delta: float) -> void:
	if _action_lock_timer > 0.0:
		_action_lock_timer = maxf(0.0, _action_lock_timer - delta)


func play_locomotion(anim_name: String, speed_scale: float = 1.0) -> void:
	if anim_player == null or _action_lock_timer > 0.0:
		return
	if not anim_player.has_animation(anim_name):
		return
	if _current_loco != anim_name or not anim_player.is_playing():
		_current_loco = anim_name
		anim_player.play(anim_name, 0.14, speed_scale)
	else:
		anim_player.speed_scale = speed_scale


func play_action(
	anim_name: String,
	lock_duration: float = 0.30,
	blend_sec: float = 0.06,
	speed_scale: float = 1.0
) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	_action_lock_timer = maxf(_action_lock_timer, lock_duration)
	_current_loco = ""
	anim_player.stop()
	anim_player.play(anim_name, blend_sec, speed_scale)


func clear_action_lock() -> void:
	_action_lock_timer = 0.0
	_current_loco = ""


func find_socket(socket_name: String) -> Node3D:
	if model_instance == null:
		return null
	var found := model_instance.find_child(socket_name, true, false) as Node3D
	if found != null:
		return found
	# Fallback for Mixamo-imported .glb rigs if swapped in later
	if socket_name == "HandR":
		return model_instance.find_child("*RightHand*", true, false) as Node3D
	if socket_name == "HandL":
		return model_instance.find_child("*LeftHand*", true, false) as Node3D
	return null


func mount_weapon_glb(
	socket_name: String,
	weapon_glb: PackedScene,
	blade_length: float,
	trail_tip_col: Color,
	trail_wake_col: Color,
	grip_rot_deg: Vector3 = Vector3(-75.0, 0.0, 0.0)
) -> Dictionary:
	var socket := find_socket(socket_name)
	if socket == null or weapon_glb == null:
		return {}

	var holder := Node3D.new()
	holder.name = "MountedWeapon_" + socket_name
	socket.add_child(holder)
	holder.rotation_degrees = grip_rot_deg

	var w_inst := weapon_glb.instantiate() as Node3D
	holder.add_child(w_inst)
	_convert_Hierarchy_to_anime_cel(w_inst, trail_tip_col)

	var base_m := Marker3D.new()
	base_m.position = Vector3(0.0, 0.0, -0.06)
	holder.add_child(base_m)

	var tip_m := Marker3D.new()
	tip_m.position = Vector3(0.0, 0.0, -blade_length)
	holder.add_child(tip_m)

	var trail := WeaponTrail3D.new()
	holder.add_child(trail)
	trail.base_marker = base_m
	trail.tip_marker = tip_m
	trail.set_colors(trail_tip_col, trail_wake_col, 3.0)

	return {
		"holder": holder,
		"trail": trail,
	}


func set_material_override_all(mat: Material) -> void:
	for m in _meshes:
		if is_instance_valid(m):
			m.material_override = mat


func _convert_Hierarchy_to_anime_cel(node: Node, rim_col: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_meshes.append(mi)
		if mi.mesh != null:
			for s_idx in range(mi.mesh.get_surface_count()):
				var orig := mi.get_active_material(s_idx)
				if orig is StandardMaterial3D:
					var std := orig as StandardMaterial3D
					if std.emission_enabled or std.resource_name == "mat_glow":
						var glow_mat := StandardMaterial3D.new()
						glow_mat.albedo_color = std.albedo_color
						glow_mat.emission_enabled = true
						glow_mat.emission = std.emission if std.emission_enabled else std.albedo_color
						glow_mat.emission_energy_multiplier = 2.8
						mi.set_surface_override_material(s_idx, glow_mat)
					else:
						var cel := ShaderMaterial.new()
						cel.shader = CEL_SHADER
						cel.set_shader_parameter("albedo_color", std.albedo_color)
						cel.set_shader_parameter("shadow_tint", std.albedo_color.darkened(0.58))
						cel.set_shader_parameter("rim_color", rim_col)
						cel.set_shader_parameter("rim_intensity", 0.75)
						cel.next_pass = _outline_mat
						mi.set_surface_override_material(s_idx, cel)

	for child in node.get_children():
		_convert_Hierarchy_to_anime_cel(child, rim_col)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var res := _find_anim_player(c)
		if res != null:
			return res
	return null


func _configure_loop_modes() -> void:
	for anim_name in anim_player.get_animation_list():
		var anim := anim_player.get_animation(anim_name)
		if anim == null:
			continue
		if anim_name.ends_with("idle") or anim_name.ends_with("run") or anim_name.ends_with("sprint"):
			anim.loop_mode = Animation.LOOP_LINEAR
		else:
			anim.loop_mode = Animation.LOOP_NONE
