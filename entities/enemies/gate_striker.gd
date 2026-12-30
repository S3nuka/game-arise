extends CharacterBody3D
## Milestones 3–7 Active Combat Opponent: Gate Sentinel Striker.
## Uses the cel-shaded 3D Gate Sentinel .glb rig + hand-socketed Crimson Greatsword
## with 3D ribbon trails, ground cone telegraphs, and Extraction Remnant state.

signal enemy_defeated(enemy_node: Node3D)

enum AIState {
	IDLE,
	APPROACH,
	TELEGRAPH,
	STRIKE,
	RECOVERY,
	STAGGERED,
	EXTRACTABLE,
}

const SENTINEL_GLB := preload("res://assets/models/gate_sentinel.glb")
const GREATSWORD_GLB := preload("res://assets/models/weapon_titanbreaker_greatsword.glb")

@export var display_name: String = "Gate Sentinel Striker"
@export var max_hp: float = 1500.0
@export var move_speed: float = 3.8
@export var aggro_range: float = 14.0
@export var attack_range: float = 2.65
@export var telegraph_duration: float = 0.78
@export var strike_damage: float = 48.0
@export var is_gate_spawn: bool = false
@export var exp_reward: int = 45

@onready var visual_pivot: Node3D = $VisualPivot
@onready var character_rig: CharacterRig3D = $VisualPivot/CharacterRig
@onready var slash_origin: Node3D = $VisualPivot/SlashOrigin
@onready var telegraph_mesh: MeshInstance3D = $VisualPivot/TelegraphZone
@onready var enemy_hitbox: Hitbox = $VisualPivot/EnemyHitbox
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var lock_point: Marker3D = $LockPoint
@onready var lock_ring: MeshInstance3D = $LockRing
@onready var hp_bar_mesh: MeshInstance3D = $HPBar3D
@onready var hp_label: Label3D = $HPLabel3D
@onready var status_label: Label3D = $StatusLabel3D

var current_hp: float = 1500.0
var ai_state: AIState = AIState.IDLE

var _player: Node3D = null
var _state_timer: float = 0.0
var _attack_cooldown: float = 0.8
var _defense_down_timer: float = 0.0
var _frost_timer: float = 0.0
var _extract_timer: float = 0.0
var _trail_ratio: float = 1.0
var _jolt_offset: Vector3 = Vector3.ZERO
var _is_targeted: bool = false
var _pulse_time: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * 1.8

var _blade_trail: WeaponTrail3D = null
var _flash_mat: StandardMaterial3D
var _remnant_mat: StandardMaterial3D
var _hp_shader_mat: ShaderMaterial
var _telegraph_mat: ShaderMaterial
var _flash_id: int = 0
var _spawn_pos: Vector3


func _ready() -> void:
	current_hp = max_hp
	_spawn_pos = global_position
	visual_pivot.rotation.y = PI
	add_to_group("lockable_targets")
	add_to_group("extractable_enemies")
	set_targeted(false)

	character_rig.setup_rig(SENTINEL_GLB, Color(1.0, 0.28, 0.36), 0.016, 1.12)
	var mounted := character_rig.mount_weapon_glb(
		"HandR",
		GREATSWORD_GLB,
		1.42,
		Color(1.0, 0.32, 0.28),
		Color(0.75, 0.06, 0.20),
		Vector3(-75.0, 0.0, 0.0)
	)
	if mounted.has("holder"):
		(mounted["holder"] as Node3D).scale = Vector3.ONE * 0.85
		_blade_trail = mounted["trail"] as WeaponTrail3D

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.92, 0.95, 1.0)

	_remnant_mat = StandardMaterial3D.new()
	_remnant_mat.albedo_color = Color(0.05, 0.02, 0.10, 1.0)
	_remnant_mat.emission_enabled = true
	_remnant_mat.emission = Color(0.55, 0.18, 1.0, 1.0)
	_remnant_mat.emission_energy_multiplier = 2.6

	if hp_bar_mesh != null and hp_bar_mesh.mesh != null:
		_hp_shader_mat = hp_bar_mesh.mesh.surface_get_material(0) as ShaderMaterial

	if telegraph_mesh != null and telegraph_mesh.mesh != null:
		_telegraph_mat = telegraph_mesh.mesh.surface_get_material(0) as ShaderMaterial
		telegraph_mesh.visible = false

	if status_label != null:
		status_label.visible = false

	if hurtbox != null:
		hurtbox.hit_landed.connect(_on_hurtbox_hit_landed)

	_update_hp_display()


func _process(delta: float) -> void:
	if _is_targeted and lock_ring != null:
		_pulse_time += delta * 4.0
		var s := 1.0 + sin(_pulse_time) * 0.08
		lock_ring.scale = Vector3(s, 1.0, s)
		lock_ring.rotate_y(delta * 1.8)

	_jolt_offset = _jolt_offset.lerp(Vector3.ZERO, delta * 18.0)
	visual_pivot.position = _jolt_offset

	var target_ratio := clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if _trail_ratio > target_ratio:
		_trail_ratio = move_toward(_trail_ratio, target_ratio, delta * 0.55)
	else:
		_trail_ratio = target_ratio

	if _hp_shader_mat != null:
		_hp_shader_mat.set_shader_parameter("hp_ratio", target_ratio)
		_hp_shader_mat.set_shader_parameter("trail_ratio", _trail_ratio)

	if _defense_down_timer > 0.0:
		_defense_down_timer = maxf(0.0, _defense_down_timer - delta)
	if _frost_timer > 0.0:
		_frost_timer = maxf(0.0, _frost_timer - delta)

	if ai_state == AIState.EXTRACTABLE:
		if status_label != null:
			status_label.visible = true
			status_label.modulate = Color(0.78, 0.48, 1.0, 1.0)
			status_label.text = "✦ [ G ] EXTRACT SHADE (%.1fs) ✦" % _extract_timer
	elif status_label != null:
		var tags: Array[String] = []
		if _defense_down_timer > 0.0:
			tags.append("▼ DEF DOWN (%.1fs)" % _defense_down_timer)
		if _frost_timer > 0.0:
			tags.append("❄ FROSTBITE (%.1fs)" % _frost_timer)
		status_label.visible = not tags.is_empty()
		status_label.modulate = Color(0.82, 0.56, 1.0, 1.0)
		status_label.text = " | ".join(tags)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if ai_state == AIState.EXTRACTABLE:
		_extract_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if _extract_timer <= 0.0:
			_finish_respawn()
		return

	var speed_mult := 0.55 if _frost_timer > 0.0 else 1.0
	var ai_delta := delta * speed_mult

	if _player == null or not is_instance_valid(_player):
		_player = get_tree().current_scene.get_node_or_null("Player") as Node3D

	if _attack_cooldown > 0.0:
		_attack_cooldown -= ai_delta

	match ai_state:
		AIState.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			character_rig.play_locomotion("idle", speed_mult)
			if _player != null and global_position.distance_to(_player.global_position) <= aggro_range:
				ai_state = AIState.APPROACH

		AIState.APPROACH:
			if _player == null:
				ai_state = AIState.IDLE
			else:
				var to_player := _player.global_position - global_position
				to_player.y = 0.0
				var dist := to_player.length()

				if dist > aggro_range * 1.25:
					ai_state = AIState.IDLE
				else:
					_rotate_towards(to_player, delta * 7.5)
					if dist > attack_range:
						var move_dir := to_player.normalized()
						velocity.x = move_toward(velocity.x, move_dir.x * move_speed * speed_mult, 14.0 * delta)
						velocity.z = move_toward(velocity.z, move_dir.z * move_speed * speed_mult, 14.0 * delta)
						character_rig.play_locomotion("run", speed_mult)
					else:
						velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
						velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
						character_rig.play_locomotion("idle", speed_mult)
						if _attack_cooldown <= 0.0:
							_begin_telegraph()

		AIState.TELEGRAPH:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			_state_timer += ai_delta
			var progress := clampf(_state_timer / maxf(telegraph_duration, 0.1), 0.0, 1.0)
			if progress < 0.55 and _player != null:
				var to_p := _player.global_position - global_position
				to_p.y = 0.0
				_rotate_towards(to_p, delta * 6.0)
			if _telegraph_mat != null:
				_telegraph_mat.set_shader_parameter("fill_progress", progress)
			if _state_timer >= telegraph_duration:
				_execute_strike()

		AIState.STRIKE:
			_state_timer -= delta
			var forward := get_facing_forward()
			velocity.x = forward.x * 4.5
			velocity.z = forward.z * 4.5
			if _state_timer <= 0.0:
				_begin_recovery()

		AIState.RECOVERY:
			_state_timer -= ai_delta
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			character_rig.play_locomotion("idle", speed_mult)
			if _state_timer <= 0.0:
				ai_state = AIState.APPROACH

		AIState.STAGGERED:
			_state_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			if _state_timer <= 0.0:
				character_rig.clear_action_lock()
				_attack_cooldown = 0.85
				ai_state = AIState.APPROACH

	move_and_slide()


func get_lock_position() -> Vector3:
	if lock_point != null:
		return lock_point.global_position
	return global_position + Vector3(0.0, 1.35, 0.0)


func get_facing_forward() -> Vector3:
	var f := -visual_pivot.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.001 else Vector3.FORWARD


func set_targeted(targeted: bool) -> void:
	_is_targeted = targeted
	if lock_ring != null:
		lock_ring.visible = targeted


func force_start_telegraph() -> void:
	_begin_telegraph()


func configure_for_gate(hp_mult: float, atk_mult: float, rank_tag: String, exp_val: int) -> void:
	is_gate_spawn = true
	display_name = "[%s] Gate Sentinel" % rank_tag
	max_hp = roundf(1500.0 * hp_mult)
	current_hp = max_hp
	strike_damage = roundf(48.0 * atk_mult)
	exp_reward = exp_val
	_trail_ratio = 1.0
	_update_hp_display()


func can_be_extracted() -> bool:
	return ai_state == AIState.EXTRACTABLE


func get_extraction_profile() -> Dictionary:
	return {
		"id": "shade_striker",
		"title": "Shade Striker",
		"damage": 54.0,
		"break_damage": 18.0,
		"scale": 1.12,
		"is_commander": false,
	}


func force_enter_extractable() -> void:
	_respawn_sentinel()


func consume_extraction() -> void:
	_finish_respawn()


func _begin_telegraph() -> void:
	ai_state = AIState.TELEGRAPH
	_state_timer = 0.0
	enemy_hitbox.deactivate()
	character_rig.play_action("slash_1", 0.35, 0.10, 0.22)
	if telegraph_mesh != null:
		telegraph_mesh.visible = true
	if _telegraph_mat != null:
		_telegraph_mat.set_shader_parameter("fill_progress", 0.0)


func _execute_strike() -> void:
	ai_state = AIState.STRIKE
	_state_timer = 0.16
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	character_rig.play_action("slash_1", 0.32, 0.03, 1.35)
	if _blade_trail != null:
		_blade_trail.emitting = true

	var forward := get_facing_forward()
	var packet := DamagePacket.new()
	packet.attacker = self
	packet.amount = strike_damage
	packet.knockback_dir = forward
	packet.knockback_force = 6.0
	enemy_hitbox.activate(packet)

	SlashVFX.spawn_slash(
		slash_origin,
		Vector3.ZERO,
		-10.0,
		1.0,
		1.35,
		Color(1.0, 0.35, 0.25),
		Color(0.85, 0.06, 0.22),
		0.22
	)


func _begin_recovery() -> void:
	enemy_hitbox.deactivate()
	if _blade_trail != null:
		_blade_trail.emitting = false
	ai_state = AIState.RECOVERY
	_state_timer = 0.95
	_attack_cooldown = 1.35


func _interrupt_into_stagger(duration: float = 1.25) -> void:
	enemy_hitbox.deactivate()
	if _blade_trail != null:
		_blade_trail.emitting = false
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	ai_state = AIState.STAGGERED
	_state_timer = duration
	character_rig.play_action("stagger", duration, 0.05, 1.0)


func _rotate_towards(dir: Vector3, step: float) -> void:
	if dir.length_squared() > 0.001:
		var yaw := atan2(-dir.x, -dir.z)
		visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, yaw, clampf(step, 0.0, 1.0))


func _on_hurtbox_hit_landed(packet: DamagePacket) -> void:
	var destroyer_bonus: float = float(HunterSystem.get_derived_stats().get("broken_bonus", 0.0)) if _defense_down_timer > 0.0 else 0.0
	var mult := (1.35 + destroyer_bonus) if _defense_down_timer > 0.0 else 1.0
	var dmg_int := maxi(1, roundi(packet.amount * mult))
	current_hp = maxf(0.0, current_hp - float(dmg_int))

	var scene_root := get_tree().current_scene

	if packet.applies_defense_down:
		_defense_down_timer = maxf(_defense_down_timer, packet.defense_down_duration)
		DamageNumbers.spawn_callout(
			scene_root,
			global_position + Vector3(0.0, 2.9, 0.0),
			"▼ DEFENSE DOWN!",
			Color(0.76, 0.46, 1.0, 1.0)
		)

	if packet.applies_frostbite:
		_frost_timer = maxf(_frost_timer, packet.frostbite_duration)
		DamageNumbers.spawn_callout(
			scene_root,
			global_position + Vector3(0.0, 3.1, 0.0),
			"❄ FROSTBITE SLOW!",
			Color(0.45, 0.94, 1.0, 1.0)
		)

	if packet.causes_stagger:
		_interrupt_into_stagger(1.30)

	var push_dir := packet.knockback_dir
	push_dir.y = 0.0
	push_dir = push_dir.normalized() if push_dir.length_squared() > 0.001 else Vector3.BACK

	_jolt_offset = push_dir * (0.30 if packet.is_finisher else 0.14)
	velocity.x += push_dir.x * packet.knockback_force * 0.45
	velocity.z += push_dir.z * packet.knockback_force * 0.45

	_trigger_hit_flash()
	_update_hp_display()

	DamageNumbers.spawn(
		scene_root,
		packet.hit_position + Vector3(0.0, 0.35, 0.0),
		dmg_int,
		packet.is_crit,
		packet.is_finisher
	)
	SlashVFX.spawn_hit_sparks(scene_root, packet.hit_position, packet.is_finisher)
	CombatJuice.register_landed_hit(dmg_int, packet.is_finisher)

	if current_hp <= 0.0:
		_respawn_sentinel()


func _respawn_sentinel() -> void:
	enemy_hitbox.deactivate()
	if _blade_trail != null:
		_blade_trail.emitting = false
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	ai_state = AIState.EXTRACTABLE
	_extract_timer = 5.0 if is_gate_spawn else 7.5
	current_hp = 0.0
	if hurtbox != null:
		hurtbox.is_invulnerable = true
	character_rig.play_action("stagger", 7.5, 0.06, 1.0)
	character_rig.set_material_override_all(_remnant_mat)

	HunterSystem.grant_exp(exp_reward)
	enemy_defeated.emit(self)

	SlashVFX.spawn_shockwave_ring(get_tree().current_scene, global_position, Color(0.62, 0.24, 1.0), 3.2, 0.35)
	DamageNumbers.spawn_callout(
		get_tree().current_scene,
		global_position + Vector3(0.0, 2.5, 0.0),
		"✦ SHADE REMNANT — PRESS [G] TO EXTRACT! ✦",
		Color(0.78, 0.48, 1.0, 1.0)
	)
	_update_hp_display()


func _finish_respawn() -> void:
	if is_gate_spawn:
		queue_free()
		return
	if hurtbox != null:
		hurtbox.is_invulnerable = false
	character_rig.set_material_override_all(null)
	character_rig.clear_action_lock()
	_defense_down_timer = 0.0
	_frost_timer = 0.0
	current_hp = max_hp
	_trail_ratio = 1.0
	global_position = _spawn_pos
	ai_state = AIState.RECOVERY
	_state_timer = 1.1
	_update_hp_display()


func _trigger_hit_flash() -> void:
	if ai_state == AIState.EXTRACTABLE:
		return
	_flash_id += 1
	var my_id := _flash_id
	character_rig.set_material_override_all(_flash_mat)
	await get_tree().create_timer(0.065, true, false, true).timeout
	if my_id == _flash_id and is_instance_valid(character_rig) and ai_state != AIState.EXTRACTABLE:
		character_rig.set_material_override_all(null)


func _update_hp_display() -> void:
	if hp_label != null:
		hp_label.text = "%s  %d / %d" % [display_name, roundi(current_hp), roundi(max_hp)]
