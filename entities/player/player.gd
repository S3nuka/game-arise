extends CharacterBody3D
## Third-Person 3D Action RPG Controller (Milestones 1–2).
## Coordinates camera-relative movement, target lock-on, soft melee magnetism,
## attack lunge impulses, and 3D camera shake / FOV punch feedback.

signal lock_target_changed(target_name: String)

@export_group("Movement")
@export var walk_speed: float = 6.8
@export var sprint_speed: float = 11.2
@export var acceleration: float = 16.0
@export var friction: float = 20.0
@export var jump_velocity: float = 6.8
@export var rotation_speed: float = 14.0

@export_group("Camera & Lock-On")
@export var mouse_sensitivity: float = 0.0026
@export var min_pitch_deg: float = -55.0
@export var max_pitch_deg: float = 25.0
@export var lock_on_range: float = 28.0
@export var soft_assist_range: float = 5.2
@export var base_fov: float = 72.0
@export var sprint_fov: float = 79.0

@onready var visual_root: Node3D = $VisualRoot
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var combat: Node = $PlayerCombat

var locked_target: Node3D = null

var _soft_combat_target: Node3D = null
var _cam_yaw: float = 0.0
var _cam_pitch: float = deg_to_rad(-14.0)
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * 1.8

var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0
var _fov_punch: float = 0.0


func _ready() -> void:
	spring_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)

	CombatJuice.camera_shake_requested.connect(_on_camera_shake_requested)
	CombatJuice.fov_punch_requested.connect(_on_fov_punch_requested)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_cursor"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			# Consume click so refocusing the window doesn't trigger an accidental sword swing
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if locked_target == null:
			_cam_yaw -= event.relative.x * mouse_sensitivity
			_cam_pitch -= event.relative.y * mouse_sensitivity
			_cam_pitch = clampf(_cam_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	if event.is_action_pressed("lock_on"):
		_toggle_lock_on()


func _process(delta: float) -> void:
	# Process screen shake using unscaled delta so hit-stop shake stays responsive
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	if _shake_timer > 0.0:
		_shake_timer -= real_delta
		camera.h_offset = randf_range(-_shake_intensity, _shake_intensity)
		camera.v_offset = randf_range(-_shake_intensity, _shake_intensity)
		_shake_intensity = move_toward(_shake_intensity, 0.0, real_delta * 1.4)
	else:
		camera.h_offset = lerpf(camera.h_offset, 0.0, real_delta * 20.0)
		camera.v_offset = lerpf(camera.v_offset, 0.0, real_delta * 20.0)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump") and not combat.is_attacking():
		velocity.y = jump_velocity

	_update_camera_rig(delta)

	var input_2d := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var move_dir := (cam_basis * Vector3(input_2d.x, 0.0, input_2d.y)).normalized()

	var is_attacking: bool = combat.is_attacking()
	var is_sprinting := (not is_attacking) and Input.is_action_pressed("sprint") and move_dir.length_squared() > 0.01
	var target_speed := sprint_speed if is_sprinting else walk_speed

	if not is_attacking:
		if move_dir.length_squared() > 0.001:
			velocity.x = move_toward(velocity.x, move_dir.x * target_speed, acceleration * delta * 5.0)
			velocity.z = move_toward(velocity.z, move_dir.z * target_speed, acceleration * delta * 5.0)
		else:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta * 5.0)
			velocity.z = move_toward(velocity.z, 0.0, friction * delta * 5.0)

		_update_character_facing(move_dir, is_sprinting, delta)

	move_and_slide()

	_fov_punch = move_toward(_fov_punch, 0.0, delta * 18.0)
	var desired_fov := (sprint_fov if is_sprinting else base_fov) + _fov_punch
	camera.fov = lerpf(camera.fov, desired_fov, delta * 10.0)


## Called by PlayerCombat at the start of each swing to face locked or nearby enemy
func acquire_combat_facing_direction() -> Vector3:
	if locked_target != null and is_instance_valid(locked_target):
		_soft_combat_target = locked_target
		var dir := locked_target.global_position - global_position
		dir.y = 0.0
		if dir.length_squared() > 0.001:
			return dir.normalized()

	# Soft melee assist: look for nearest target within range in front of camera/movement
	var input_2d := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var preferred_dir := (cam_basis * Vector3(input_2d.x, 0.0, input_2d.y)).normalized()
	if preferred_dir.length_squared() < 0.001:
		preferred_dir = -visual_root.global_transform.basis.z
		preferred_dir.y = 0.0
		preferred_dir = preferred_dir.normalized()

	var best_node: Node3D = null
	var best_dist := soft_assist_range
	for candidate in get_tree().get_nodes_in_group("lockable_targets"):
		if not (candidate is Node3D):
			continue
		var node := candidate as Node3D
		var to_enemy := node.global_position - global_position
		to_enemy.y = 0.0
		var dist := to_enemy.length()
		if dist <= best_dist and dist > 0.05:
			if preferred_dir.dot(to_enemy.normalized()) > 0.15 or dist < 2.4:
				best_dist = dist
				best_node = node

	_soft_combat_target = best_node
	if best_node != null:
		var assist_dir := best_node.global_position - global_position
		assist_dir.y = 0.0
		return assist_dir.normalized()

	return preferred_dir if preferred_dir.length_squared() > 0.001 else Vector3.FORWARD


func get_distance_to_combat_target() -> float:
	var active_target := locked_target if is_instance_valid(locked_target) else _soft_combat_target
	if active_target != null and is_instance_valid(active_target):
		var flat_delta := active_target.global_position - global_position
		flat_delta.y = 0.0
		return flat_delta.length()
	return INF


func snap_visual_towards(dir: Vector3) -> void:
	if dir.length_squared() > 0.001:
		visual_root.rotation.y = atan2(-dir.x, -dir.z)


func set_combat_step_velocity(step_vel: Vector3) -> void:
	velocity.x = step_vel.x
	velocity.z = step_vel.z


func damp_combat_velocity(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, friction * delta * 6.5)
	velocity.z = move_toward(velocity.z, 0.0, friction * delta * 6.5)


func _on_camera_shake_requested(intensity: float, duration: float) -> void:
	_shake_intensity = maxf(_shake_intensity, intensity)
	_shake_timer = maxf(_shake_timer, duration)


func _on_fov_punch_requested(amount_deg: float) -> void:
	_fov_punch = maxf(_fov_punch, amount_deg)


func _update_character_facing(move_dir: Vector3, is_sprinting: bool, delta: float) -> void:
	if locked_target != null and not is_sprinting:
		var to_target := locked_target.global_position - global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.01:
			var target_yaw := atan2(-to_target.x, -to_target.z)
			visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, rotation_speed * delta)
		return

	if move_dir.length_squared() > 0.001:
		var target_yaw := atan2(-move_dir.x, -move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_yaw, rotation_speed * delta)


func _update_camera_rig(delta: float) -> void:
	if locked_target != null:
		if not is_instance_valid(locked_target) or global_position.distance_to(locked_target.global_position) > lock_on_range * 1.25:
			_clear_lock_on()
		else:
			var target_pos := locked_target.global_position + Vector3(0.0, 1.3, 0.0)
			if locked_target.has_method("get_lock_position"):
				target_pos = locked_target.call("get_lock_position")

			var pivot_pos := camera_pivot.global_position
			var dir := target_pos - pivot_pos
			var horiz_dist := Vector2(dir.x, dir.z).length()

			var desired_yaw := atan2(-dir.x, -dir.z)
			var desired_pitch := clampf(
				atan2(dir.y, maxf(horiz_dist, 0.01)) - deg_to_rad(8.0),
				deg_to_rad(min_pitch_deg),
				deg_to_rad(max_pitch_deg)
			)

			_cam_yaw = lerp_angle(_cam_yaw, desired_yaw, delta * 10.0)
			_cam_pitch = lerpf(_cam_pitch, desired_pitch, delta * 10.0)

	camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)


func _toggle_lock_on() -> void:
	if locked_target != null:
		_clear_lock_on()
		return

	var best_target: Node3D = null
	var best_score: float = INF
	var cam_forward := -camera.global_transform.basis.z

	for candidate in get_tree().get_nodes_in_group("lockable_targets"):
		if not (candidate is Node3D):
			continue
		var node := candidate as Node3D
		var dist := global_position.distance_to(node.global_position)
		if dist > lock_on_range:
			continue

		var dir_to := (node.global_position - camera.global_position).normalized()
		var angle_penalty := (1.0 - cam_forward.dot(dir_to)) * 12.0
		var score := dist + angle_penalty
		if score < best_score:
			best_score = score
			best_target = node

	if best_target != null:
		locked_target = best_target
		if locked_target.has_method("set_targeted"):
			locked_target.call("set_targeted", true)
		var t_name := locked_target.name
		if "display_name" in locked_target:
			t_name = str(locked_target.get("display_name"))
		lock_target_changed.emit(t_name)


func _clear_lock_on() -> void:
	if locked_target != null and is_instance_valid(locked_target):
		if locked_target.has_method("set_targeted"):
			locked_target.call("set_targeted", false)
	locked_target = null
	lock_target_changed.emit("")
