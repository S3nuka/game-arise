extends CharacterBody3D
## Milestones 4–7 Elite Raid Boss: Crimson Commander Valen.
## Uses the cel-shaded 3D Dread-Knight .glb rig + hand-socketed Royal Greatsword
## with 3D ribbon weapon trails, Super Armor Break Gauge, and 360° AoE Nova Slams.

signal boss_hud_updated(data: Dictionary)
signal enemy_defeated(enemy_node: Node3D)

enum AIState {
	IDLE,
	APPROACH,
	TELEGRAPH_CLEAVE,
	STRIKE_CLEAVE,
	TELEGRAPH_NOVA,
	STRIKE_NOVA,
	RECOVERY,
	BROKEN,
	EXTRACTABLE,
}

const BOSS_GLB := preload("res://assets/models/crimson_commander.glb")
const GREATSWORD_GLB := preload("res://assets/models/weapon_titanbreaker_greatsword.glb")

@export var display_name: String = "Crimson Commander Valen [ELITE BOSS]"
@export var max_hp: float = 4500.0
@export var max_break: float = 300.0
@export var move_speed: float = 4.1
@export var aggro_range: float = 15.0
@export var attack_range: float = 2.9
@export var cleave_damage: float = 56.0
@export var nova_damage: float = 84.0
@export var broken_duration: float = 6.0
@export var is_gate_spawn: bool = false
@export var exp_reward: int = 140

@onready var visual_pivot: Node3D = $VisualPivot
@onready var character_rig: CharacterRig3D = $VisualPivot/CharacterRig
@onready var slash_origin: Node3D = $VisualPivot/SlashOrigin
@onready var telegraph_mesh: MeshInstance3D = $VisualPivot/TelegraphZone
@onready var cone_hitbox: Hitbox = $VisualPivot/ConeHitbox
@onready var nova_hitbox: Hitbox = $VisualPivot/NovaHitbox
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var lock_point: Marker3D = $LockPoint
@onready var lock_ring: MeshInstance3D = $LockRing
@onready var hp_bar_mesh: MeshInstance3D = $HPBar3D
@onready var hp_label: Label3D = $HPLabel3D
@onready var status_label: Label3D = $StatusLabel3D

var current_hp: float = 4500.0
var current_break: float = 300.0
var is_broken: bool = false
var ai_state: AIState = AIState.IDLE

var _player: Node3D = null
var _state_timer: float = 0.0
var _broken_timer: float = 0.0
var _attack_cooldown: float = 0.9
var _defense_down_timer: float = 0.0
var _frost_timer: float = 0.0
var _extract_timer: float = 0.0
var _pattern_index: int = 0
var _is_engaged: bool = false
var _is_targeted: bool = false

var _trail_ratio: float = 1.0
var _jolt_offset: Vector3 = Vector3.ZERO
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
	current_break = max_break
	_spawn_pos = global_position
	visual_pivot.rotation.y = PI
	add_to_group("lockable_targets")
	add_to_group("extractable_enemies")
	set_targeted(false)

	character_rig.setup_rig(BOSS_GLB, Color(1.0, 0.35, 0.22), 0.017, 1.35)
	var mounted := character_rig.mount_weapon_glb(
		"HandR",
		GREATSWORD_GLB,
		1.58,
		Color(1.0, 0.38, 0.22),
		Color(0.85, 0.08, 0.20),
		Vector3(-76.0, 0.0, 0.0)
	)
	if mounted.has("trail"):
		_blade_trail = mounted["trail"] as WeaponTrail3D

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(1.0, 0.94, 0.85, 1.0)

	_remnant_mat = StandardMaterial3D.new()
	_remnant_mat.albedo_color = Color(0.05, 0.02, 0.11, 1.0)
	_remnant_mat.emission_enabled = true
	_remnant_mat.emission = Color(0.62, 0.22, 1.0, 1.0)
	_remnant_mat.emission_energy_multiplier = 2.8

	if hp_bar_mesh != null and hp_bar_mesh.mesh != null:
		_hp_shader_mat = hp_bar_mesh.mesh.surface_get_material(0) as ShaderMaterial
		if _hp_shader_mat != null:
			_hp_shader_mat.set_shader_parameter("has_break_bar", 1.0)
			_hp_shader_mat.set_shader_parameter("break_ratio", 1.0)
			_hp_shader_mat.set_shader_parameter("is_broken", 0.0)

	if telegraph_mesh != null and telegraph_mesh.mesh != null:
		_telegraph_mat = telegraph_mesh.mesh.surface_get_material(0) as ShaderMaterial
		telegraph_mesh.visible = false

	if status_label != null:
		status_label.visible = false

	if hurtbox != null:
		hurtbox.hit_landed.connect(_on_hurtbox_hit_landed)

	_update_overhead_labels()


func _process(delta: float) -> void:
	if _is_targeted and lock_ring != null:
		_pulse_time += delta * 4.0
		var s := 1.0 + sin(_pulse_time) * 0.08
		lock_ring.scale = Vector3(s, 1.0, s)
		lock_ring.rotate_y(delta * 1.8)

	_jolt_offset = _jolt_offset.lerp(Vector3.ZERO, delta * 18.0)
	visual_pivot.position = _jolt_offset

	var hp_ratio := clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if _trail_ratio > hp_ratio:
		_trail_ratio = move_toward(_trail_ratio, hp_ratio, delta * 0.45)
	else:
		_trail_ratio = hp_ratio

	var break_ratio := clampf(current_break / maxf(max_break, 1.0), 0.0, 1.0)
	if _hp_shader_mat != null:
		_hp_shader_mat.set_shader_parameter("hp_ratio", hp_ratio)
		_hp_shader_mat.set_shader_parameter("trail_ratio", _trail_ratio)
		_hp_shader_mat.set_shader_parameter("break_ratio", break_ratio)
		_hp_shader_mat.set_shader_parameter("is_broken", 1.0 if is_broken else 0.0)

	var status_changed := false
	if _defense_down_timer > 0.0:
		_defense_down_timer = maxf(0.0, _defense_down_timer - delta)
		status_changed = true
	if _frost_timer > 0.0:
		_frost_timer = maxf(0.0, _frost_timer - delta)
		status_changed = true
	if is_broken or ai_state == AIState.EXTRACTABLE:
		status_changed = true

	if status_changed:
		_update_overhead_labels()
		_emit_boss_hud()


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if ai_state == AIState.EXTRACTABLE:
		_extract_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if _extract_timer <= 0.0:
			_finish_boss_respawn()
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
				_set_engaged(true)
				ai_state = AIState.APPROACH

		AIState.APPROACH:
			if _player == null:
				ai_state = AIState.IDLE
			else:
				var to_p := _player.global_position - global_position
				to_p.y = 0.0
				var dist := to_p.length()
				if dist > aggro_range * 1.35:
					_set_engaged(false)
					ai_state = AIState.IDLE
				else:
					_set_engaged(true)
					_rotate_towards(to_p, delta * 7.0)
					if dist > attack_range:
						var dir := to_p.normalized()
						velocity.x = move_toward(velocity.x, dir.x * move_speed * speed_mult, 14.0 * delta)
						velocity.z = move_toward(velocity.z, dir.z * move_speed * speed_mult, 14.0 * delta)
						character_rig.play_locomotion("run", speed_mult)
					else:
						velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
						velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
						character_rig.play_locomotion("idle", speed_mult)
						if _attack_cooldown <= 0.0:
							_choose_next_attack()

		AIState.TELEGRAPH_CLEAVE:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			_state_timer += ai_delta
			var prog := clampf(_state_timer / 0.80, 0.0, 1.0)
			if prog < 0.50 and _player != null:
				var to_p := _player.global_position - global_position
				to_p.y = 0.0
				_rotate_towards(to_p, delta * 6.0)
			if _telegraph_mat != null:
				_telegraph_mat.set_shader_parameter("fill_progress", prog)
			if _state_timer >= 0.80:
				_execute_cleave()

		AIState.STRIKE_CLEAVE:
			_state_timer -= delta
			var fwd := get_facing_forward()
			velocity.x = fwd.x * 5.2
			velocity.z = fwd.z * 5.2
			if _state_timer <= 0.0:
				_begin_recovery(1.0)

		AIState.TELEGRAPH_NOVA:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			_state_timer += ai_delta
			var prog := clampf(_state_timer / 1.15, 0.0, 1.0)
			if _telegraph_mat != null:
				_telegraph_mat.set_shader_parameter("fill_progress", prog)
			if _state_timer >= 1.15:
				_execute_nova_slam()

		AIState.STRIKE_NOVA:
			_state_timer -= delta
			velocity.x = 0.0
			velocity.z = 0.0
			if _state_timer <= 0.0:
				_begin_recovery(1.35)

		AIState.RECOVERY:
			_state_timer -= ai_delta
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			character_rig.play_locomotion("idle", speed_mult)
			if _state_timer <= 0.0:
				ai_state = AIState.APPROACH

		AIState.BROKEN:
			_broken_timer -= delta
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			if _broken_timer <= 0.0:
				_recover_from_break()

	move_and_slide()


func get_lock_position() -> Vector3:
	if lock_point != null:
		return lock_point.global_position
	return global_position + Vector3(0.0, 1.5, 0.0)


func get_facing_forward() -> Vector3:
	var f := -visual_pivot.global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.001 else Vector3.FORWARD


func set_targeted(targeted: bool) -> void:
	_is_targeted = targeted
	if lock_ring != null:
		lock_ring.visible = targeted
	if targeted:
		_set_engaged(true)


func configure_for_gate(hp_mult: float, atk_mult: float, rank_tag: String, exp_val: int) -> void:
	is_gate_spawn = true
	display_name = "[%s BOSS] Commander Valen" % rank_tag
	max_hp = roundf(4500.0 * hp_mult)
	current_hp = max_hp
	max_break = roundf(300.0 * sqrt(hp_mult))
	current_break = max_break
	cleave_damage = roundf(56.0 * atk_mult)
	nova_damage = roundf(84.0 * atk_mult)
	exp_reward = exp_val
	_trail_ratio = 1.0
	_update_overhead_labels()
	_emit_boss_hud()


func can_be_extracted() -> bool:
	return ai_state == AIState.EXTRACTABLE


func get_extraction_profile() -> Dictionary:
	return {
		"id": "shade_commander_valen",
		"title": "Shade Commander Valen",
		"damage": 86.0,
		"break_damage": 35.0,
		"scale": 1.32,
		"is_commander": true,
	}


func force_enter_extractable() -> void:
	_respawn_boss()


func consume_extraction() -> void:
	_finish_boss_respawn()


func force_start_nova_telegraph() -> void:
	_set_engaged(true)
	_begin_nova_telegraph()


func _choose_next_attack() -> void:
	_pattern_index += 1
	if _pattern_index % 2 == 0:
		_begin_nova_telegraph()
	else:
		_begin_cleave_telegraph()


func _begin_cleave_telegraph() -> void:
	ai_state = AIState.TELEGRAPH_CLEAVE
	_state_timer = 0.0
	cone_hitbox.deactivate()
	nova_hitbox.deactivate()
	character_rig.play_action("slash_1", 0.35, 0.10, 0.22)
	if telegraph_mesh != null:
		telegraph_mesh.scale = Vector3.ONE
		telegraph_mesh.visible = true
	if _telegraph_mat != null:
		_telegraph_mat.set_shader_parameter("cone_half_angle", 1.15)
		_telegraph_mat.set_shader_parameter("fill_progress", 0.0)


func _execute_cleave() -> void:
	ai_state = AIState.STRIKE_CLEAVE
	_state_timer = 0.16
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	character_rig.play_action("slash_1", 0.34, 0.03, 1.35)
	if _blade_trail != null:
		_blade_trail.emitting = true

	var pkt := DamagePacket.new()
	pkt.attacker = self
	pkt.amount = cleave_damage
	pkt.knockback_dir = get_facing_forward()
	pkt.knockback_force = 7.5
	cone_hitbox.activate(pkt)

	SlashVFX.spawn_slash(
		slash_origin,
		Vector3.ZERO,
		-8.0,
		1.0,
		1.55,
		Color(1.0, 0.42, 0.22),
		Color(0.88, 0.06, 0.20),
		0.24
	)


func _begin_nova_telegraph() -> void:
	ai_state = AIState.TELEGRAPH_NOVA
	_state_timer = 0.0
	cone_hitbox.deactivate()
	nova_hitbox.deactivate()
	character_rig.play_action("slam", 0.40, 0.10, 0.20)
	if telegraph_mesh != null:
		telegraph_mesh.scale = Vector3(1.48, 1.0, 1.48)
		telegraph_mesh.visible = true
	if _telegraph_mat != null:
		_telegraph_mat.set_shader_parameter("cone_half_angle", 3.5)
		_telegraph_mat.set_shader_parameter("fill_progress", 0.0)

	DamageNumbers.spawn_callout(
		get_tree().current_scene,
		global_position + Vector3(0.0, 3.3, 0.0),
		"⚠ CRIMSON NOVA!",
		Color(1.0, 0.32, 0.36, 1.0)
	)


func _execute_nova_slam() -> void:
	ai_state = AIState.STRIKE_NOVA
	_state_timer = 0.18
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	character_rig.play_action("slam", 0.42, 0.03, 1.35)
	if _blade_trail != null:
		_blade_trail.emitting = true

	var dir_to_player := Vector3.BACK
	if _player != null:
		dir_to_player = (_player.global_position - global_position)
		dir_to_player.y = 0.0
		dir_to_player = dir_to_player.normalized() if dir_to_player.length_squared() > 0.001 else Vector3.BACK

	var pkt := DamagePacket.new()
	pkt.attacker = self
	pkt.amount = nova_damage
	pkt.knockback_dir = dir_to_player
	pkt.knockback_force = 11.0
	nova_hitbox.activate(pkt)

	var scene_root := get_tree().current_scene
	SlashVFX.spawn_shockwave_ring(scene_root, global_position, Color(1.0, 0.22, 0.30), 5.2, 0.38)
	SlashVFX.spawn_hit_sparks(scene_root, global_position + Vector3(0.0, 0.4, 0.0), true)
	CombatJuice.request_camera_shake(0.28, 0.22)


func _begin_recovery(dur: float) -> void:
	cone_hitbox.deactivate()
	nova_hitbox.deactivate()
	if _blade_trail != null:
		_blade_trail.emitting = false
	ai_state = AIState.RECOVERY
	_state_timer = dur
	_attack_cooldown = 1.25


func _trigger_break_shatter() -> void:
	is_broken = true
	current_break = 0.0
	_broken_timer = broken_duration

	cone_hitbox.deactivate()
	nova_hitbox.deactivate()
	if _blade_trail != null:
		_blade_trail.emitting = false
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	ai_state = AIState.BROKEN
	character_rig.play_action("stagger", broken_duration, 0.06, 1.0)

	var scene_root := get_tree().current_scene
	CombatJuice.trigger_hit_stop(0.11, 0.03)
	CombatJuice.request_camera_shake(0.36, 0.28)
	CombatJuice.request_screen_flash(Color(1.0, 0.82, 0.25, 0.42), 0.40)
	SlashVFX.spawn_shockwave_ring(scene_root, global_position, Color(1.0, 0.82, 0.22), 5.4, 0.46)
	DamageNumbers.spawn_callout(
		scene_root,
		global_position + Vector3(0.0, 3.25, 0.0),
		"★ BREAK SHATTERED! (+60% DMG) ★",
		Color(1.0, 0.86, 0.26, 1.0)
	)
	_update_overhead_labels()
	_emit_boss_hud()


func _recover_from_break() -> void:
	is_broken = false
	current_break = max_break
	character_rig.clear_action_lock()
	_attack_cooldown = 0.9
	ai_state = AIState.APPROACH
	SlashVFX.spawn_shockwave_ring(get_tree().current_scene, global_position, Color(1.0, 0.65, 0.25), 3.4, 0.28)
	_update_overhead_labels()
	_emit_boss_hud()


func _on_hurtbox_hit_landed(packet: DamagePacket) -> void:
	_set_engaged(true)
	var scene_root := get_tree().current_scene

	if packet.applies_defense_down:
		_defense_down_timer = maxf(_defense_down_timer, packet.defense_down_duration)
		DamageNumbers.spawn_callout(
			scene_root,
			global_position + Vector3(0.0, 3.4, 0.0),
			"▼ DEFENSE DOWN!",
			Color(0.76, 0.46, 1.0, 1.0)
		)

	if packet.applies_frostbite:
		_frost_timer = maxf(_frost_timer, packet.frostbite_duration)
		DamageNumbers.spawn_callout(
			scene_root,
			global_position + Vector3(0.0, 3.6, 0.0),
			"❄ FROSTBITE SLOW!",
			Color(0.45, 0.94, 1.0, 1.0)
		)

	var destroyer_bonus: float = float(HunterSystem.get_derived_stats().get("broken_bonus", 0.0)) if (is_broken or _defense_down_timer > 0.0) else 0.0
	var armor_mult := (1.60 + destroyer_bonus) if is_broken else 0.75
	var def_down_mult := (1.35 + (destroyer_bonus if not is_broken else 0.0)) if _defense_down_timer > 0.0 else 1.0
	var dmg_int := maxi(1, roundi(packet.amount * armor_mult * def_down_mult))
	current_hp = maxf(0.0, current_hp - float(dmg_int))

	var just_shattered := false
	if not is_broken and packet.break_damage > 0.0:
		current_break = maxf(0.0, current_break - packet.break_damage)
		if current_break <= 0.0:
			just_shattered = true
			_trigger_break_shatter()

	var push_dir := packet.knockback_dir
	push_dir.y = 0.0
	push_dir = push_dir.normalized() if push_dir.length_squared() > 0.001 else Vector3.BACK
	_jolt_offset = push_dir * (0.32 if (is_broken or packet.is_finisher) else 0.10)

	_trigger_hit_flash()
	_update_overhead_labels()
	_emit_boss_hud()

	DamageNumbers.spawn(
		scene_root,
		packet.hit_position + Vector3(0.0, 0.4, 0.0),
		dmg_int,
		packet.is_crit or is_broken,
		packet.is_finisher or just_shattered
	)
	SlashVFX.spawn_hit_sparks(scene_root, packet.hit_position, packet.is_finisher or just_shattered)
	CombatJuice.register_landed_hit(dmg_int, packet.is_finisher)

	if current_hp <= 0.0:
		_respawn_boss()


func _respawn_boss() -> void:
	cone_hitbox.deactivate()
	nova_hitbox.deactivate()
	if _blade_trail != null:
		_blade_trail.emitting = false
	if telegraph_mesh != null:
		telegraph_mesh.visible = false
	ai_state = AIState.EXTRACTABLE
	_extract_timer = 5.5 if is_gate_spawn else 8.0
	current_hp = 0.0
	is_broken = false
	if hurtbox != null:
		hurtbox.is_invulnerable = true
	character_rig.play_action("stagger", 8.0, 0.06, 1.0)
	character_rig.set_material_override_all(_remnant_mat)

	HunterSystem.grant_exp(exp_reward)
	enemy_defeated.emit(self)

	SlashVFX.spawn_shockwave_ring(get_tree().current_scene, global_position, Color(0.66, 0.24, 1.0), 4.8, 0.44)
	DamageNumbers.spawn_callout(
		get_tree().current_scene,
		global_position + Vector3(0.0, 3.2, 0.0),
		"✦ COMMANDER REMNANT — PRESS [G] TO EXTRACT! ✦",
		Color(0.84, 0.52, 1.0, 1.0)
	)
	_update_overhead_labels()
	_emit_boss_hud()


func _finish_boss_respawn() -> void:
	if is_gate_spawn:
		_set_engaged(false)
		queue_free()
		return
	if hurtbox != null:
		hurtbox.is_invulnerable = false
	character_rig.set_material_override_all(null)
	character_rig.clear_action_lock()
	current_hp = max_hp
	current_break = max_break
	is_broken = false
	_defense_down_timer = 0.0
	_frost_timer = 0.0
	_trail_ratio = 1.0
	global_position = _spawn_pos
	ai_state = AIState.RECOVERY
	_state_timer = 1.4
	_update_overhead_labels()
	_emit_boss_hud()


func _set_engaged(engaged: bool) -> void:
	if _is_engaged != engaged:
		_is_engaged = engaged
		_emit_boss_hud()


func _emit_boss_hud() -> void:
	boss_hud_updated.emit({
		"visible": _is_engaged or _is_targeted,
		"name": display_name,
		"hp": current_hp,
		"max_hp": max_hp,
		"break_val": current_break,
		"max_break": max_break,
		"is_broken": is_broken,
		"broken_timer": _broken_timer,
		"def_down_timer": _defense_down_timer,
	})


func _rotate_towards(dir: Vector3, step: float) -> void:
	if dir.length_squared() > 0.001:
		var yaw := atan2(-dir.x, -dir.z)
		visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, yaw, clampf(step, 0.0, 1.0))


func _trigger_hit_flash() -> void:
	if ai_state == AIState.EXTRACTABLE:
		return
	_flash_id += 1
	var my_id := _flash_id
	character_rig.set_material_override_all(_flash_mat)
	await get_tree().create_timer(0.065, true, false, true).timeout
	if my_id == _flash_id and is_instance_valid(character_rig) and ai_state != AIState.EXTRACTABLE:
		character_rig.set_material_override_all(null)


func _update_overhead_labels() -> void:
	if hp_label != null:
		hp_label.text = "BOSS  %d / %d" % [roundi(current_hp), roundi(max_hp)]
	if status_label != null:
		if ai_state == AIState.EXTRACTABLE:
			status_label.visible = true
			status_label.text = "✦ [ G ] EXTRACT COMMANDER SHADE (%.1fs) ✦" % _extract_timer
			return
		var tags: Array[String] = []
		if is_broken:
			tags.append("★ BROKEN +60%% DMG (%.1fs)" % _broken_timer)
		if _defense_down_timer > 0.0:
			tags.append("▼ DEF DOWN (%.1fs)" % _defense_down_timer)
		if _frost_timer > 0.0:
			tags.append("❄ FROSTBITE (%.1fs)" % _frost_timer)
		status_label.visible = not tags.is_empty()
		status_label.text = "  |  ".join(tags)
