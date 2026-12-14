extends CharacterBody3D
## Autonomous Allied AI Shadow Warrior (Milestone 5).
## Uses collision_layer = 0 / collision_mask = 1 so summons stand on the arena floor
## without ever body-blocking the Player during combat maneuvers.

enum State {
	SPAWNING,
	CHASE,
	WINDUP,
	STRIKE,
	COOLDOWN,
}

var unit_title: String = "Shade Vanguard"
var attack_damage: float = 38.0
var break_damage: float = 12.0
var move_speed: float = 8.4
var lifetime: float = 14.0
var formation_angle: float = 0.0
var visual_scale: float = 1.0
var is_commander_tier: bool = false

@onready var visual_pivot: Node3D = $VisualPivot
@onready var blade_mesh: Node3D = $VisualPivot/ShadowBlade
@onready var mantle_mesh: MeshInstance3D = $VisualPivot/CommanderMantle
@onready var slash_origin: Node3D = $VisualPivot/SlashOrigin
@onready var summon_hitbox: Hitbox = $VisualPivot/SummonHitbox
@onready var name_label: Label3D = $NameLabel3D
@onready var aura_particles: GPUParticles3D = $AuraParticles

var _owner_player: Node3D = null
var _state: State = State.SPAWNING
var _state_timer: float = 0.25
var _life_timer: float = 14.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * 1.8
var _blade_rest_pos: Vector3
var _blade_rest_rot: Vector3


func configure(
	owner_node: Node3D,
	data: Dictionary,
	slot_index: int,
	total_slots: int
) -> void:
	_owner_player = owner_node
	unit_title = str(data.get("title", "Shade Vanguard"))
	var rank: int = int(data.get("rank", 1))
	var rank_mult: float = 1.0 + float(rank - 1) * 0.25

	attack_damage = float(data.get("damage", 38.0)) * rank_mult
	break_damage = float(data.get("break_damage", 12.0)) * rank_mult
	visual_scale = float(data.get("scale", 1.0))
	is_commander_tier = bool(data.get("is_commander", false))
	lifetime = float(data.get("duration", 14.0))
	_life_timer = lifetime

	# Spread summons around the enemy so they flank instead of stacking in one spot
	formation_angle = (TAU / maxf(float(total_slots), 1.0)) * float(slot_index) + 0.4


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1

	_blade_rest_pos = blade_mesh.position
	_blade_rest_rot = blade_mesh.rotation_degrees

	visual_pivot.scale = Vector3.ONE * visual_scale
	mantle_mesh.visible = is_commander_tier
	name_label.position.y = 2.25 * visual_scale
	name_label.text = "✦ %s" % unit_title

	if aura_particles != null:
		aura_particles.amount_ratio = clampf(GraphicsManager.particle_multiplier, 0.25, 1.0)

	# Rise from shadow portal animation
	visual_pivot.scale = Vector3(visual_scale * 0.3, 0.05, visual_scale * 0.3)
	var tw := create_tween()
	tw.tween_property(visual_pivot, "scale", Vector3.ONE * visual_scale, 0.24)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	_life_timer -= delta
	if _life_timer <= 0.0:
		_despawn_into_shadows()
		return

	var target := _acquire_target()

	match _state:
		State.SPAWNING:
			_state_timer -= delta
			velocity.x = 0.0
			velocity.z = 0.0
			if _state_timer <= 0.0:
				_state = State.CHASE

		State.CHASE:
			_blend_blade(delta)
			if target == null:
				_follow_owner(delta)
			else:
				var flank_offset := Vector3(cos(formation_angle), 0.0, sin(formation_angle)) * 1.45
				var desired_spot := target.global_position + flank_offset
				var to_spot := desired_spot - global_position
				to_spot.y = 0.0

				var to_enemy := target.global_position - global_position
				to_enemy.y = 0.0
				var dist_to_enemy := to_enemy.length()

				_face_direction(to_enemy, delta * 12.0)

				if dist_to_enemy <= 2.35:
					velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
					velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
					_state = State.WINDUP
					_state_timer = 0.16
				else:
					var dir := to_spot.normalized() if to_spot.length_squared() > 0.05 else to_enemy.normalized()
					velocity.x = move_toward(velocity.x, dir.x * move_speed, 20.0 * delta)
					velocity.z = move_toward(velocity.z, dir.z * move_speed, 20.0 * delta)

		State.WINDUP:
			_state_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			if target != null:
				var to_enemy := target.global_position - global_position
				to_enemy.y = 0.0
				_face_direction(to_enemy, delta * 14.0)
			blade_mesh.position = blade_mesh.position.lerp(Vector3(0.62, 1.32, 0.2), delta * 18.0)
			blade_mesh.rotation_degrees = blade_mesh.rotation_degrees.lerp(Vector3(12.0, -64.0, -22.0), delta * 18.0)
			if _state_timer <= 0.0:
				_execute_summon_slash()

		State.STRIKE:
			_state_timer -= delta
			var fwd := -visual_pivot.global_transform.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			velocity.x = fwd.x * 3.5
			velocity.z = fwd.z * 3.5
			blade_mesh.position = blade_mesh.position.lerp(Vector3(-0.48, 0.88, -0.68), delta * 30.0)
			blade_mesh.rotation_degrees = blade_mesh.rotation_degrees.lerp(Vector3(0.0, 72.0, -16.0), delta * 30.0)
			if _state_timer <= 0.0:
				summon_hitbox.deactivate()
				_state = State.COOLDOWN
				_state_timer = randf_range(0.62, 0.88)

		State.COOLDOWN:
			_state_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
			_blend_blade(delta)
			if _state_timer <= 0.0:
				_state = State.CHASE

	move_and_slide()


func _execute_summon_slash() -> void:
	_state = State.STRIKE
	_state_timer = 0.13

	var fwd := -visual_pivot.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.001 else Vector3.FORWARD

	var is_crit := randf() < (0.35 if is_commander_tier else 0.22)
	var pkt := DamagePacket.new()
	pkt.attacker = self
	pkt.amount = attack_damage * (1.55 if is_crit else 1.0)
	pkt.is_crit = is_crit
	pkt.is_finisher = is_commander_tier
	pkt.break_damage = break_damage
	pkt.knockback_dir = fwd
	pkt.knockback_force = 3.5 if is_commander_tier else 1.8

	summon_hitbox.activate(pkt)

	SlashVFX.spawn_slash(
		slash_origin,
		Vector3.ZERO,
		randf_range(-24.0, 24.0),
		1.0 if randf() > 0.5 else -1.0,
		1.15 * visual_scale,
		Color(0.72, 0.38, 1.0),
		Color(0.26, 0.06, 0.58),
		0.19
	)


func _acquire_target() -> Node3D:
	# 1. Prioritize whoever the Hunter is currently locked onto (if alive/not extractable remnant)
	if _owner_player != null and is_instance_valid(_owner_player):
		var locked: Node3D = _owner_player.get("locked_target") as Node3D
		if locked != null and is_instance_valid(locked) and not _is_remnant(locked):
			return locked

	# 2. Otherwise prioritize active combat enemies (Boss / Striker) within 22m
	var best: Node3D = null
	var best_score := INF
	var ref_pos := _owner_player.global_position if (_owner_player != null and is_instance_valid(_owner_player)) else global_position

	for candidate in get_tree().get_nodes_in_group("lockable_targets"):
		if not (candidate is Node3D):
			continue
		var node := candidate as Node3D
		if _is_remnant(node):
			continue
		var d := ref_pos.distance_to(node.global_position)
		if d > 22.0:
			continue
		# Prefer real CharacterBody3D enemies over static TargetDummy unless dummy is the only option
		var dummy_penalty := 12.0 if (node is StaticBody3D) else 0.0
		if d + dummy_penalty < best_score:
			best_score = d + dummy_penalty
			best = node

	return best


func _is_remnant(node: Node3D) -> bool:
	if node.has_method("can_be_extracted"):
		return bool(node.call("can_be_extracted"))
	return false


func _follow_owner(delta: float) -> void:
	if _owner_player == null or not is_instance_valid(_owner_player):
		return
	var guard_spot := _owner_player.global_position + Vector3(cos(formation_angle), 0.0, sin(formation_angle)) * 2.4
	var to_guard := guard_spot - global_position
	to_guard.y = 0.0
	if to_guard.length() > 0.8:
		var dir := to_guard.normalized()
		velocity.x = move_toward(velocity.x, dir.x * move_speed * 0.85, 16.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * move_speed * 0.85, 16.0 * delta)
		_face_direction(dir, delta * 10.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)


func _face_direction(dir: Vector3, step: float) -> void:
	if dir.length_squared() > 0.001:
		var yaw := atan2(-dir.x, -dir.z)
		visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, yaw, clampf(step, 0.0, 1.0))


func _blend_blade(delta: float) -> void:
	var r := clampf(delta * 12.0, 0.0, 1.0)
	blade_mesh.position = blade_mesh.position.lerp(_blade_rest_pos, r)
	blade_mesh.rotation_degrees = blade_mesh.rotation_degrees.lerp(_blade_rest_rot, r)


func _despawn_into_shadows() -> void:
	set_physics_process(false)
	summon_hitbox.deactivate()
	SlashVFX.spawn_shockwave_ring(get_tree().current_scene, global_position, Color(0.55, 0.22, 1.0), 1.8, 0.24)
	queue_free()
