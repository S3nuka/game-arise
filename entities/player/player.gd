extends CharacterBody3D
## Third-Person 3D Action RPG Controller (Milestones 1–3).
## Coordinates movement, lock-on, soft melee magnetism, 3-charge Dash with i-frames,
## Extreme Evasion slow-motion detection, and the [Q] Shadow Step teleport QTE.

signal lock_target_changed(target_name: String)
signal hp_changed(current_hp: float, max_hp: float)
signal dash_changed(charges: int, max_charges: int, recharge_progress: float)
signal qte_state_changed(available: bool, remaining_sec: float, total_sec: float, skill_name: String)

@export_group("Stats")
@export var max_hp: float = 500.0

@export_group("Movement & Dash")
@export var walk_speed: float = 6.8
@export var sprint_speed: float = 11.2
@export var acceleration: float = 16.0
@export var friction: float = 20.0
@export var jump_velocity: float = 6.8
@export var rotation_speed: float = 14.0
@export var dash_speed: float = 18.5
@export var dash_duration: float = 0.21
@export var iframe_duration: float = 0.28
@export var perfect_dodge_window: float = 0.22
@export var max_dash_charges: int = 3
@export var dash_recharge_time: float = 1.35
@export var qte_window_duration: float = 3.5

@export_group("Camera & Lock-On")
@export var mouse_sensitivity: float = 0.0026
@export var min_pitch_deg: float = -55.0
@export var max_pitch_deg: float = 25.0
@export var lock_on_range: float = 28.0
@export var soft_assist_range: float = 5.2
@export var base_fov: float = 72.0
@export var sprint_fov: float = 79.0

const HUNTER_MODEL := preload("res://assets/models/hunter_hero.glb")

@onready var visual_root: Node3D = $VisualRoot
@onready var character_rig: CharacterRig3D = $VisualRoot/CharacterRig
@onready var aura_particles: GPUParticles3D = $VisualRoot/AuraParticles
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var combat: Node = $PlayerCombat
@onready var player_hurtbox: Hurtbox = $PlayerHurtbox

var current_hp: float = 500.0
var dash_charges: int = 3
var locked_target: Node3D = null

var _soft_combat_target: Node3D = null
var _cam_yaw: float = 0.0
var _cam_pitch: float = deg_to_rad(-14.0)
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * 1.8

var _dash_timer: float = 0.0
var _dash_dir: Vector3 = Vector3.FORWARD
var _dash_recharge_timer: float = 0.0
var _afterimage_spawned_mid: bool = false

var _iframe_timer: float = 0.0
var _perfect_dodge_timer: float = 0.0
var _out_of_combat_regen_delay: float = 0.0
var _atk_buff_mult: float = 1.0
var _atk_buff_timer: float = 0.0

var _qte_target: Node3D = null
var _qte_window_timer: float = 0.0

var _shake_intensity: float = 0.0
var _shake_timer: float = 0.0
var _fov_punch: float = 0.0


func _ready() -> void:
	current_hp = max_hp
	dash_charges = max_dash_charges
	character_rig.setup_rig(HUNTER_MODEL, Color(0.35, 0.85, 1.0), 0.015, 1.0)
	if aura_particles != null:
		aura_particles.amount_ratio = clampf(GraphicsManager.particle_multiplier, 0.25, 1.0)
	GraphicsManager.quality_changed.connect(func(_n: String, mult: float) -> void:
		if aura_particles != null:
			aura_particles.amount_ratio = clampf(mult, 0.25, 1.0)
	)
	spring_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)

	CombatJuice.camera_shake_requested.connect(_on_camera_shake_requested)
	CombatJuice.fov_punch_requested.connect(_on_fov_punch_requested)

	if player_hurtbox != null:
		player_hurtbox.hit_landed.connect(_on_player_hit_landed)
		player_hurtbox.perfect_dodge_triggered.connect(_on_perfect_dodge_triggered)

	HunterSystem.stats_changed.connect(_on_hunter_stats_changed)
	HunterSystem.leveled_up.connect(_on_hunter_leveled_up)
	_on_hunter_stats_changed(HunterSystem.get_derived_stats())
	current_hp = max_hp

	hp_changed.emit(current_hp, max_hp)
	dash_changed.emit(dash_charges, max_dash_charges, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	var sys_menu := get_tree().current_scene.get_node_or_null("SystemMenu") as CanvasLayer if get_tree().current_scene != null else null
	if sys_menu != null and sys_menu.visible:
		return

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
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if locked_target == null:
			_cam_yaw -= event.relative.x * mouse_sensitivity
			_cam_pitch -= event.relative.y * mouse_sensitivity
			_cam_pitch = clampf(_cam_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event.is_action_pressed("lock_on"):
		_toggle_lock_on()
	elif event.is_action_pressed("dash"):
		try_dash()
	elif event.is_action_pressed("qte_skill"):
		try_shadow_step_qte()


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)

	# 1. Screen shake
	if _shake_timer > 0.0:
		_shake_timer -= real_delta
		camera.h_offset = randf_range(-_shake_intensity, _shake_intensity)
		camera.v_offset = randf_range(-_shake_intensity, _shake_intensity)
		_shake_intensity = move_toward(_shake_intensity, 0.0, real_delta * 1.4)
	else:
		camera.h_offset = lerpf(camera.h_offset, 0.0, real_delta * 20.0)
		camera.v_offset = lerpf(camera.v_offset, 0.0, real_delta * 20.0)

	# 2. Real-time timers for i-frames, Extreme Evasion window, Dash recharge & QTE window
	_update_realtime_combat_timers(real_delta)


func _physics_process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)

	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump") and not combat.is_attacking() and not is_dashing():
		velocity.y = jump_velocity

	_update_camera_rig(real_delta)

	if is_dashing():
		# Player dashes remain responsive even during Extreme Evasion slow-mo
		_dash_timer -= real_delta
		velocity.x = _dash_dir.x * dash_speed
		velocity.z = _dash_dir.z * dash_speed
		if not _afterimage_spawned_mid and _dash_timer <= dash_duration * 0.5:
			_afterimage_spawned_mid = true
			SlashVFX.spawn_dash_afterimage(get_tree().current_scene, visual_root.global_transform)
		move_and_slide()
		camera.fov = lerpf(camera.fov, sprint_fov + _fov_punch, real_delta * 12.0)
		return

	var input_2d := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var move_dir := (cam_basis * Vector3(input_2d.x, 0.0, input_2d.y)).normalized()

	var is_attacking: bool = combat.is_attacking()
	var is_sprinting := (not is_attacking) and Input.is_action_pressed("sprint") and move_dir.length_squared() > 0.01
	var agi_move_mult: float = float(HunterSystem.get_derived_stats().get("move_mult", 1.0))
	var target_speed := (sprint_speed if is_sprinting else walk_speed) * agi_move_mult

	if not is_attacking:
		if move_dir.length_squared() > 0.001:
			velocity.x = move_toward(velocity.x, move_dir.x * target_speed, acceleration * delta * 5.0)
			velocity.z = move_toward(velocity.z, move_dir.z * target_speed, acceleration * delta * 5.0)
			character_rig.play_locomotion("sprint" if is_sprinting else "run", agi_move_mult)
		else:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta * 5.0)
			velocity.z = move_toward(velocity.z, 0.0, friction * delta * 5.0)
			character_rig.play_locomotion("idle", 1.0)

		_update_character_facing(move_dir, is_sprinting, delta)

	move_and_slide()

	_fov_punch = move_toward(_fov_punch, 0.0, real_delta * 18.0)
	var desired_fov := (sprint_fov if is_sprinting else base_fov) + _fov_punch
	camera.fov = lerpf(camera.fov, desired_fov, real_delta * 10.0)


func is_dashing() -> bool:
	return _dash_timer > 0.0


func is_qte_ready() -> bool:
	return _qte_window_timer > 0.0 and is_instance_valid(_qte_target)


## Can be triggered by player input or automated headless tests
func try_dash(forced_direction: Vector3 = Vector3.ZERO) -> bool:
	if dash_charges <= 0 or is_dashing():
		return false

	# Dash immediately cancels any melee swing for reactive combat
	combat.cancel_attack()

	dash_charges -= 1
	_dash_timer = dash_duration
	_afterimage_spawned_mid = false

	_iframe_timer = maxf(_iframe_timer, iframe_duration)
	_perfect_dodge_timer = perfect_dodge_window
	if player_hurtbox != null:
		player_hurtbox.is_invulnerable = true
		player_hurtbox.perfect_dodge_active = true

	if forced_direction.length_squared() > 0.001:
		_dash_dir = forced_direction.normalized()
	else:
		var input_2d := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var cam_basis := Basis(Vector3.UP, _cam_yaw)
		var move_dir := (cam_basis * Vector3(input_2d.x, 0.0, input_2d.y)).normalized()
		if move_dir.length_squared() > 0.001:
			_dash_dir = move_dir
			snap_visual_towards(_dash_dir)
		else:
			# Neutral backstep evade when no WASD key is held
			var back_dir := visual_root.global_transform.basis.z
			back_dir.y = 0.0
			_dash_dir = back_dir.normalized() if back_dir.length_squared() > 0.001 else Vector3.BACK

	SlashVFX.spawn_dash_afterimage(get_tree().current_scene, visual_root.global_transform)
	character_rig.play_action("dash", dash_duration, 0.04, 1.1)
	dash_changed.emit(dash_charges, max_dash_charges, _dash_recharge_timer / dash_recharge_time)
	return true


func try_shadow_step_qte() -> bool:
	if not is_qte_ready():
		return false

	var target := _qte_target
	_qte_window_timer = 0.0
	_qte_target = null
	qte_state_changed.emit(false, 0.0, qte_window_duration, "SHADOW STEP")

	# End dash & slow-mo cleanly and grant ambush i-frames
	_dash_timer = 0.0
	_iframe_timer = maxf(_iframe_timer, 0.45)
	if player_hurtbox != null:
		player_hurtbox.is_invulnerable = true
		player_hurtbox.perfect_dodge_active = false
	CombatJuice.trigger_slow_motion(1.0, 0.01)

	var scene_root := get_tree().current_scene
	SlashVFX.spawn_dash_afterimage(
		scene_root,
		visual_root.global_transform,
		Color(0.55, 0.22, 1.0, 0.72)
	)
	SlashVFX.spawn_shockwave_ring(scene_root, global_position, Color(0.58, 0.25, 1.0), 2.4, 0.25)

	# Teleport directly behind the enemy's back
	var enemy_forward := -target.global_transform.basis.z
	if target.has_method("get_facing_forward"):
		enemy_forward = target.call("get_facing_forward")
	enemy_forward.y = 0.0
	enemy_forward = enemy_forward.normalized() if enemy_forward.length_squared() > 0.001 else Vector3.FORWARD

	var ambush_pos := target.global_position - enemy_forward * 1.55
	ambush_pos.y = maxf(0.1, target.global_position.y + 0.05)
	global_position = ambush_pos
	velocity = Vector3.ZERO

	# Snap player & camera to face the enemy's back
	var to_target := (target.global_position - global_position)
	to_target.y = 0.0
	if to_target.length_squared() > 0.001:
		var ambush_yaw := atan2(-to_target.x, -to_target.z)
		visual_root.rotation.y = ambush_yaw
		_cam_yaw = ambush_yaw
		camera_pivot.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)

	# Auto-lock onto the ambushed target if not locked onto anyone yet
	if locked_target == null:
		_set_lock_target(target)

	SlashVFX.spawn_shockwave_ring(scene_root, global_position, Color(0.45, 0.90, 1.0), 3.0, 0.30)
	DamageNumbers.spawn_callout(
		scene_root,
		global_position + Vector3(0.0, 2.2, 0.0),
		"SHADOW STEP!",
		Color(0.75, 0.52, 1.0, 1.0)
	)
	CombatJuice.request_screen_flash(Color(0.48, 0.20, 1.0, 0.36), 0.28)

	combat.execute_shadow_step_strike(target)
	return true


func _update_realtime_combat_timers(real_delta: float) -> void:
	if _perfect_dodge_timer > 0.0:
		_perfect_dodge_timer = maxf(0.0, _perfect_dodge_timer - real_delta)
		if _perfect_dodge_timer <= 0.0 and player_hurtbox != null:
			player_hurtbox.perfect_dodge_active = false

	if _iframe_timer > 0.0:
		_iframe_timer = maxf(0.0, _iframe_timer - real_delta)
		if _iframe_timer <= 0.0 and player_hurtbox != null:
			player_hurtbox.is_invulnerable = false

	if dash_charges < max_dash_charges:
		_dash_recharge_timer += real_delta
		if _dash_recharge_timer >= dash_recharge_time:
			_dash_recharge_timer -= dash_recharge_time
			dash_charges += 1
			if dash_charges >= max_dash_charges:
				_dash_recharge_timer = 0.0
		dash_changed.emit(dash_charges, max_dash_charges, _dash_recharge_timer / dash_recharge_time)

	if _qte_window_timer > 0.0:
		_qte_window_timer = maxf(0.0, _qte_window_timer - real_delta)
		if _qte_window_timer <= 0.0 or not is_instance_valid(_qte_target):
			_qte_window_timer = 0.0
			_qte_target = null
			qte_state_changed.emit(false, 0.0, qte_window_duration, "SHADOW STEP")
		else:
			qte_state_changed.emit(true, _qte_window_timer, qte_window_duration, "SHADOW STEP")

	if current_hp < max_hp:
		_out_of_combat_regen_delay -= real_delta
		if _out_of_combat_regen_delay <= 0.0:
			current_hp = minf(max_hp, current_hp + 65.0 * real_delta)
			hp_changed.emit(current_hp, max_hp)

	if _atk_buff_timer > 0.0:
		_atk_buff_timer = maxf(0.0, _atk_buff_timer - real_delta)
		if _atk_buff_timer <= 0.0:
			_atk_buff_mult = 1.0


func heal(amount: float) -> void:
	current_hp = clampf(current_hp + amount, 0.0, max_hp)
	hp_changed.emit(current_hp, max_hp)


func apply_atk_buff(multiplier: float, duration_sec: float) -> void:
	_atk_buff_mult = maxf(_atk_buff_mult, multiplier)
	_atk_buff_timer = maxf(_atk_buff_timer, duration_sec)


func get_atk_multiplier() -> float:
	var buff := _atk_buff_mult if _atk_buff_timer > 0.0 else 1.0
	var rpg_atk: float = float(HunterSystem.get_derived_stats().get("atk_mult", 1.0))
	return buff * rpg_atk


func _on_hunter_stats_changed(derived: Dictionary) -> void:
	var new_max: float = float(derived.get("max_hp", 500.0))
	var diff := new_max - max_hp
	max_hp = new_max
	if diff > 0.0:
		current_hp = minf(max_hp, current_hp + diff)
	else:
		current_hp = minf(max_hp, current_hp)
	hp_changed.emit(current_hp, max_hp)


func _on_hunter_leveled_up(new_level: int, free_pts: int) -> void:
	current_hp = max_hp
	hp_changed.emit(current_hp, max_hp)
	var scene_root := get_tree().current_scene
	SlashVFX.spawn_shockwave_ring(scene_root, global_position, Color(1.0, 0.84, 0.28), 4.2, 0.40)
	DamageNumbers.spawn_callout(
		scene_root,
		global_position + Vector3(0.0, 2.45, 0.0),
		"★ LEVEL UP! LV.%d (+%d PTS — PRESS [P]) ★" % [new_level, free_pts],
		Color(1.0, 0.88, 0.30, 1.0)
	)


func _on_perfect_dodge_triggered(packet: DamagePacket) -> void:
	_perfect_dodge_timer = 0.0
	_iframe_timer = maxf(_iframe_timer, 0.55)
	if player_hurtbox != null:
		player_hurtbox.perfect_dodge_active = false
		player_hurtbox.is_invulnerable = true

	# Refund 1 Dash charge on Extreme Evasion
	dash_charges = mini(max_dash_charges, dash_charges + 1)
	dash_changed.emit(dash_charges, max_dash_charges, _dash_recharge_timer / dash_recharge_time)

	# Trigger signature Solo Leveling: Arise bullet-time slow-mo + focus flash
	CombatJuice.trigger_slow_motion(0.20, 0.95)
	CombatJuice.request_screen_flash(Color(0.35, 0.85, 1.0, 0.42), 0.42)
	CombatJuice.request_fov_punch(-4.5)
	CombatJuice.request_camera_shake(0.16, 0.14)

	var scene_root := get_tree().current_scene
	SlashVFX.spawn_shockwave_ring(scene_root, global_position, Color(0.40, 0.92, 1.0), 3.5, 0.38)
	DamageNumbers.spawn_callout(
		scene_root,
		global_position + Vector3(0.0, 2.15, 0.0),
		"EXTREME EVASION!",
		Color(0.45, 0.96, 1.0, 1.0)
	)

	# Unlock [Q] Shadow Step targeting the attacker
	if packet.attacker != null and is_instance_valid(packet.attacker):
		_qte_target = packet.attacker
	elif locked_target != null and is_instance_valid(locked_target):
		_qte_target = locked_target
	else:
		_qte_target = _find_nearest_lockable()

	if _qte_target != null:
		_qte_window_timer = qte_window_duration
		qte_state_changed.emit(true, _qte_window_timer, qte_window_duration, "SHADOW STEP")


func _on_player_hit_landed(packet: DamagePacket) -> void:
	var vit_dr: float = float(HunterSystem.get_derived_stats().get("dmg_reduction", 0.0))
	var dmg := maxi(1, roundi(packet.amount * (1.0 - vit_dr)))
	current_hp = maxf(0.0, current_hp - float(dmg))
	_out_of_combat_regen_delay = 4.0

	# Brief mercy i-frames + interrupt current swing
	combat.cancel_attack()
	_iframe_timer = maxf(_iframe_timer, 0.35)
	if player_hurtbox != null:
		player_hurtbox.is_invulnerable = true

	var push := packet.knockback_dir
	push.y = 0.0
	if push.length_squared() > 0.001:
		velocity += push.normalized() * packet.knockback_force

	CombatJuice.request_screen_flash(Color(1.0, 0.16, 0.24, 0.38), 0.28)
	CombatJuice.request_camera_shake(0.24, 0.18)

	var scene_root := get_tree().current_scene
	DamageNumbers.spawn_callout(
		scene_root,
		global_position + Vector3(0.0, 2.0, 0.0),
		"-%d" % dmg,
		Color(1.0, 0.32, 0.38, 1.0)
	)

	if current_hp <= 0.0:
		current_hp = max_hp
		DamageNumbers.spawn_callout(
			scene_root,
			global_position + Vector3(0.0, 2.4, 0.0),
			"SECOND WIND — HP RESTORED",
			Color(0.45, 0.90, 1.0, 1.0)
		)

	hp_changed.emit(current_hp, max_hp)


func acquire_combat_facing_direction() -> Vector3:
	if locked_target != null and is_instance_valid(locked_target):
		_soft_combat_target = locked_target
		var dir := locked_target.global_position - global_position
		dir.y = 0.0
		if dir.length_squared() > 0.001:
			return dir.normalized()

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
	_fov_punch = amount_deg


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


func _find_nearest_lockable() -> Node3D:
	var best: Node3D = null
	var best_dist := lock_on_range
	for candidate in get_tree().get_nodes_in_group("lockable_targets"):
		if candidate is Node3D:
			var d := global_position.distance_to((candidate as Node3D).global_position)
			if d < best_dist:
				best_dist = d
				best = candidate as Node3D
	return best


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
		_set_lock_target(best_target)


func _set_lock_target(target: Node3D) -> void:
	_clear_lock_on()
	locked_target = target
	if locked_target != null and locked_target.has_method("set_targeted"):
		locked_target.call("set_targeted", true)
	var t_name: String = str(locked_target.name) if locked_target != null else ""
	if locked_target != null and "display_name" in locked_target:
		t_name = str(locked_target.get("display_name"))
	lock_target_changed.emit(t_name)


func _clear_lock_on() -> void:
	if locked_target != null and is_instance_valid(locked_target):
		if locked_target.has_method("set_targeted"):
			locked_target.call("set_targeted", false)
	locked_target = null
	lock_target_changed.emit("")
