extends Node
## Milestone 2: 3-Hit Dual-Dagger Melee Combo State Machine.
## Manages WINDUP -> ACTIVE -> RECOVERY phases, input buffering, soft target lunge,
## procedural dual-dagger slash poses, and 3D crescent / X-cross slash VFX.

enum State {
	IDLE,
	WINDUP,
	ACTIVE,
	RECOVERY,
}

const COMBO_DATA := [
	{
		"damage": 44.0,
		"crit_chance": 0.22,
		"windup": 0.045,
		"active": 0.11,
		"recovery": 0.26,
		"chain_after": 0.065,
		"step_speed": 8.0,
		"is_finisher": false,
	},
	{
		"damage": 56.0,
		"crit_chance": 0.25,
		"windup": 0.045,
		"active": 0.11,
		"recovery": 0.28,
		"chain_after": 0.070,
		"step_speed": 8.6,
		"is_finisher": false,
	},
	{
		"damage": 98.0,
		"crit_chance": 0.40,
		"windup": 0.080,
		"active": 0.14,
		"recovery": 0.36,
		"chain_after": 99.0,
		"step_speed": 10.8,
		"is_finisher": true,
	},
]

@onready var player: CharacterBody3D = get_parent()
@onready var visual_root: Node3D = player.get_node("VisualRoot")
@onready var body_mesh: Node3D = player.get_node("VisualRoot/BodyMesh")
@onready var right_dagger: Node3D = player.get_node("VisualRoot/RightDagger")
@onready var left_dagger: Node3D = player.get_node("VisualRoot/LeftDagger")
@onready var slash_origin: Node3D = player.get_node("VisualRoot/SlashOrigin")
@onready var weapon_hitbox: Hitbox = player.get_node("VisualRoot/WeaponHitbox")

var state: State = State.IDLE
var combo_index: int = 0

var _state_timer: float = 0.0
var _state_elapsed: float = 0.0
var _attack_buffered: bool = false
var _attack_dir: Vector3 = Vector3.FORWARD

var _r_rest_pos: Vector3
var _r_rest_rot: Vector3
var _l_rest_pos: Vector3
var _l_rest_rot: Vector3


func _ready() -> void:
	_r_rest_pos = right_dagger.position
	_r_rest_rot = right_dagger.rotation_degrees
	_l_rest_pos = left_dagger.position
	_l_rest_rot = left_dagger.rotation_degrees


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed("attack_light"):
		request_light_attack()


func is_attacking() -> bool:
	return state != State.IDLE


func cancel_attack() -> void:
	weapon_hitbox.deactivate()
	state = State.IDLE
	_attack_buffered = false


func execute_shadow_step_strike(target_enemy: Node3D) -> void:
	cancel_attack()
	combo_index = 2
	state = State.ACTIVE
	_state_timer = 0.16
	_state_elapsed = 0.0

	if target_enemy != null and is_instance_valid(target_enemy):
		var to_enemy := target_enemy.global_position - player.global_position
		to_enemy.y = 0.0
		_attack_dir = to_enemy.normalized() if to_enemy.length_squared() > 0.001 else Vector3.FORWARD
	else:
		_attack_dir = player.acquire_combat_facing_direction()

	player.snap_visual_towards(_attack_dir)

	var packet := DamagePacket.new()
	packet.attacker = player
	packet.amount = 155.0 * 1.65
	packet.is_crit = true
	packet.is_finisher = true
	packet.break_damage = 45.0
	packet.knockback_dir = _attack_dir
	packet.knockback_force = 8.5
	packet.applies_defense_down = true
	packet.defense_down_duration = 8.0
	packet.causes_stagger = true

	weapon_hitbox.scale = Vector3(1.45, 1.25, 1.45)
	weapon_hitbox.activate(packet)

	# Signature Shadow Step deep-violet & electric-cyan twin ambush X-slash
	SlashVFX.spawn_slash(
		slash_origin,
		Vector3(0.0, 0.1, -0.18),
		-32.0,
		1.0,
		1.48,
		Color(0.55, 0.95, 1.0),
		Color(0.52, 0.12, 1.0),
		0.28
	)
	SlashVFX.spawn_slash(
		slash_origin,
		Vector3(0.0, 0.1, -0.18),
		32.0,
		-1.0,
		1.48,
		Color(0.88, 0.42, 1.0),
		Color(0.24, 0.08, 0.65),
		0.28
	)


func request_light_attack() -> void:
	if player.is_dashing():
		return
	if state == State.IDLE:
		combo_index = 0
		_begin_windup()
	elif combo_index < COMBO_DATA.size() - 1:
		# Buffer the next hit while mid-swing or in recovery
		_attack_buffered = true


func _physics_process(delta: float) -> void:
	if state == State.IDLE:
		_blend_to_rest_pose(delta)
		return

	_state_timer -= delta
	_state_elapsed += delta
	var stage: Dictionary = COMBO_DATA[combo_index]

	match state:
		State.WINDUP:
			_apply_forward_lunge(float(stage["step_speed"]) * 0.55)
			_animate_windup_pose(delta)
			if _state_timer <= 0.0:
				_begin_active_swing()

		State.ACTIVE:
			_apply_forward_lunge(float(stage["step_speed"]))
			_animate_active_pose(delta)
			if _state_timer <= 0.0:
				_begin_recovery()

		State.RECOVERY:
			player.damp_combat_velocity(delta)
			_blend_to_rest_pose(delta * 0.85)

			# Snappy cancel window into next combo stage if input was buffered
			if _attack_buffered and combo_index < COMBO_DATA.size() - 1 and _state_elapsed >= float(stage["chain_after"]):
				_attack_buffered = false
				combo_index += 1
				_begin_windup()
				return

			if _state_timer <= 0.0:
				_reset_to_idle()


func _begin_windup() -> void:
	var stage: Dictionary = COMBO_DATA[combo_index]
	state = State.WINDUP
	_state_timer = float(stage["windup"])
	_state_elapsed = 0.0
	_attack_buffered = false

	# Snap character orientation toward locked target or soft-magnetized nearby target
	_attack_dir = player.acquire_combat_facing_direction()
	player.snap_visual_towards(_attack_dir)


func _begin_active_swing() -> void:
	var stage: Dictionary = COMBO_DATA[combo_index]
	state = State.ACTIVE
	_state_timer = float(stage["active"])
	_state_elapsed = 0.0

	# Build DamagePacket with crit roll
	var is_crit := randf() < float(stage["crit_chance"])
	var base_dmg := float(stage["damage"])
	var final_dmg := base_dmg * (1.65 if is_crit else 1.0) * randf_range(0.95, 1.06)

	var packet := DamagePacket.new()
	packet.attacker = player
	packet.amount = final_dmg
	packet.is_crit = is_crit
	packet.is_finisher = bool(stage["is_finisher"])
	packet.break_damage = 24.0 if packet.is_finisher else 10.0
	packet.knockback_dir = _attack_dir
	packet.knockback_force = 6.5 if packet.is_finisher else 3.2

	# Expand hitbox slightly on the 3rd-hit X-Cross Finisher
	weapon_hitbox.scale = Vector3(1.25, 1.15, 1.2) if packet.is_finisher else Vector3.ONE
	weapon_hitbox.activate(packet)

	_spawn_stage_slash_vfx()


func _begin_recovery() -> void:
	var stage: Dictionary = COMBO_DATA[combo_index]
	state = State.RECOVERY
	_state_timer = float(stage["recovery"])
	_state_elapsed = 0.0
	weapon_hitbox.deactivate()


func _reset_to_idle() -> void:
	weapon_hitbox.deactivate()
	state = State.IDLE
	combo_index = 0
	_attack_buffered = false


func _apply_forward_lunge(speed: float) -> void:
	# Stop forward lunge early if already right in an enemy's face so we don't push past them
	var dist: float = player.get_distance_to_combat_target()
	var effective_speed := speed if dist > 1.65 else 0.0
	player.set_combat_step_velocity(_attack_dir * effective_speed)


func _spawn_stage_slash_vfx() -> void:
	match combo_index:
		0:
			# Hit 1: Right-to-left diagonal cyan/violet blade wave
			SlashVFX.spawn_slash(
				slash_origin,
				Vector3.ZERO,
				-18.0,
				1.0,
				1.0,
				Color(0.40, 0.88, 1.0),
				Color(0.45, 0.22, 1.0),
				0.19
			)
		1:
			# Hit 2: Left-to-right upward reverse slash
			SlashVFX.spawn_slash(
				slash_origin,
				Vector3(0.0, 0.06, 0.0),
				22.0,
				-1.0,
				1.08,
				Color(0.50, 0.82, 1.0),
				Color(0.62, 0.20, 1.0),
				0.19
			)
		2:
			# Hit 3 (Finisher): Twin-Dagger X-Cross Energy Slash!
			SlashVFX.spawn_slash(
				slash_origin,
				Vector3(0.0, 0.08, -0.12),
				-28.0,
				1.0,
				1.30,
				Color(0.62, 0.94, 1.0),
				Color(0.68, 0.24, 1.0),
				0.26
			)
			SlashVFX.spawn_slash(
				slash_origin,
				Vector3(0.0, 0.08, -0.12),
				28.0,
				-1.0,
				1.30,
				Color(0.84, 0.56, 1.0),
				Color(0.32, 0.58, 1.0),
				0.26
			)


func _animate_windup_pose(delta: float) -> void:
	var rate := delta * 28.0
	match combo_index:
		0:
			body_mesh.rotation_degrees.y = lerpf(body_mesh.rotation_degrees.y, -26.0, rate)
			right_dagger.position = right_dagger.position.lerp(Vector3(0.62, 1.06, 0.15), rate)
			right_dagger.rotation_degrees = right_dagger.rotation_degrees.lerp(Vector3(0.0, -55.0, -20.0), rate)
		1:
			body_mesh.rotation_degrees.y = lerpf(body_mesh.rotation_degrees.y, 26.0, rate)
			left_dagger.position = left_dagger.position.lerp(Vector3(-0.62, 0.82, 0.15), rate)
			left_dagger.rotation_degrees = left_dagger.rotation_degrees.lerp(Vector3(0.0, 55.0, 22.0), rate)
		2:
			body_mesh.rotation_degrees.x = lerpf(body_mesh.rotation_degrees.x, -12.0, rate)
			right_dagger.position = right_dagger.position.lerp(Vector3(0.66, 1.18, 0.18), rate)
			left_dagger.position = left_dagger.position.lerp(Vector3(-0.66, 1.18, 0.18), rate)


func _animate_active_pose(delta: float) -> void:
	var rate := delta * 34.0
	match combo_index:
		0:
			body_mesh.rotation_degrees.y = lerpf(body_mesh.rotation_degrees.y, 32.0, rate)
			right_dagger.position = right_dagger.position.lerp(Vector3(-0.42, 0.85, -0.58), rate)
			right_dagger.rotation_degrees = right_dagger.rotation_degrees.lerp(Vector3(0.0, 68.0, -18.0), rate)
		1:
			body_mesh.rotation_degrees.y = lerpf(body_mesh.rotation_degrees.y, -32.0, rate)
			left_dagger.position = left_dagger.position.lerp(Vector3(0.42, 1.08, -0.58), rate)
			left_dagger.rotation_degrees = left_dagger.rotation_degrees.lerp(Vector3(0.0, -68.0, 22.0), rate)
		2:
			body_mesh.rotation_degrees.x = lerpf(body_mesh.rotation_degrees.x, 14.0, rate)
			body_mesh.rotation_degrees.y = lerpf(body_mesh.rotation_degrees.y, 0.0, rate)
			right_dagger.position = right_dagger.position.lerp(Vector3(-0.46, 0.82, -0.66), rate)
			right_dagger.rotation_degrees = right_dagger.rotation_degrees.lerp(Vector3(0.0, 74.0, -28.0), rate)
			left_dagger.position = left_dagger.position.lerp(Vector3(0.46, 0.82, -0.66), rate)
			left_dagger.rotation_degrees = left_dagger.rotation_degrees.lerp(Vector3(0.0, -74.0, 28.0), rate)


func _blend_to_rest_pose(delta: float) -> void:
	var rate := clampf(delta * 14.0, 0.0, 1.0)
	body_mesh.rotation_degrees = body_mesh.rotation_degrees.lerp(Vector3.ZERO, rate)
	right_dagger.position = right_dagger.position.lerp(_r_rest_pos, rate)
	right_dagger.rotation_degrees = right_dagger.rotation_degrees.lerp(_r_rest_rot, rate)
	left_dagger.position = left_dagger.position.lerp(_l_rest_pos, rate)
	left_dagger.rotation_degrees = left_dagger.rotation_degrees.lerp(_l_rest_rot, rate)
