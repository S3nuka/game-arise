extends Node
## Milestones 2–7: Data-Driven Dual-Weapon Combat, Active Skills & 3D Rig Animator.
## Mounts sculpted 3D .glb weapons + live 3D Mesh-Ribbon WeaponTrail3D instances
## directly onto the Hunter's animated right & left hand sockets.

signal loadout_updated(info: Dictionary)

enum State {
	IDLE,
	WINDUP,
	ACTIVE,
	RECOVERY,
	SKILL_CAST,
}

const DAGGER_GLB := preload("res://assets/models/weapon_nightfang_dagger.glb")
const GREATSWORD_GLB := preload("res://assets/models/weapon_titanbreaker_greatsword.glb")

const ACTIVE_BREAK_SKILL_NAME := "Death's Dance (Break)"
const ACTIVE_BREAK_SKILL_CD := 7.0
const ACTIVE_BREAK_SKILL_DMG := 168.0
const ACTIVE_BREAK_SKILL_BREAK := 115.0

@export var equipped_weapons: Array[WeaponData] = []

@onready var player: CharacterBody3D = get_parent()
@onready var character_rig: CharacterRig3D = player.get_node("VisualRoot/CharacterRig")
@onready var slash_origin: Node3D = player.get_node("VisualRoot/SlashOrigin")
@onready var weapon_hitbox: Hitbox = player.get_node("VisualRoot/WeaponHitbox")

var state: State = State.IDLE
var active_slot: int = 0
var combo_index: int = 0

var _weapon_skill_cds: Array[float] = [0.0, 0.0]
var _active_skill_cd: float = 0.0
var _swap_cd: float = 0.0

var _state_timer: float = 0.0
var _state_elapsed: float = 0.0
var _attack_buffered: bool = false
var _attack_dir: Vector3 = Vector3.FORWARD
var _skill_action_id: int = 0

var _dagger_r_mount: Node3D = null
var _dagger_l_mount: Node3D = null
var _greatsword_mount: Node3D = null
var _dagger_trails: Array[WeaponTrail3D] = []
var _greatsword_trail: WeaponTrail3D = null


func _ready() -> void:
	if equipped_weapons.is_empty():
		equipped_weapons = [
			preload("res://systems/weapons/nightfang_daggers.tres"),
			preload("res://systems/weapons/titanbreaker_greatsword.tres"),
		]

	# Defer hand-socket mounting by 1 call so Player._ready() builds CharacterRig first
	call_deferred("_mount_hand_weapons")
	_emit_loadout_state()


func _mount_hand_weapons() -> void:
	var dr := character_rig.mount_weapon_glb(
		"HandR",
		DAGGER_GLB,
		0.76,
		Color(0.42, 0.90, 1.0),
		Color(0.50, 0.20, 1.0),
		Vector3(-72.0, 0.0, 0.0)
	)
	var dl := character_rig.mount_weapon_glb(
		"HandL",
		DAGGER_GLB,
		0.76,
		Color(0.55, 0.85, 1.0),
		Color(0.62, 0.20, 1.0),
		Vector3(-72.0, 0.0, 0.0)
	)
	var gs := character_rig.mount_weapon_glb(
		"HandR",
		GREATSWORD_GLB,
		1.58,
		Color(1.0, 0.82, 0.28),
		Color(0.96, 0.30, 0.12),
		Vector3(-78.0, 0.0, 0.0)
	)

	if dr.has("holder"):
		_dagger_r_mount = dr["holder"] as Node3D
		_dagger_trails.append(dr["trail"] as WeaponTrail3D)
	if dl.has("holder"):
		_dagger_l_mount = dl["holder"] as Node3D
		_dagger_trails.append(dl["trail"] as WeaponTrail3D)
	if gs.has("holder"):
		_greatsword_mount = gs["holder"] as Node3D
		_greatsword_trail = gs["trail"] as WeaponTrail3D

	_apply_weapon_visuals()


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed("weapon_swap"):
		try_swap_weapon()
	elif event.is_action_pressed("weapon_skill"):
		try_weapon_skill()
	elif event.is_action_pressed("active_skill"):
		try_active_break_skill()
	elif event.is_action_pressed("attack_light"):
		request_light_attack()


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	var changed := false

	for i in range(_weapon_skill_cds.size()):
		if _weapon_skill_cds[i] > 0.0:
			_weapon_skill_cds[i] = maxf(0.0, _weapon_skill_cds[i] - real_delta)
			changed = true

	if _active_skill_cd > 0.0:
		_active_skill_cd = maxf(0.0, _active_skill_cd - real_delta)
		changed = true

	if _swap_cd > 0.0:
		_swap_cd = maxf(0.0, _swap_cd - real_delta)

	if changed:
		_emit_loadout_state()


func active_weapon() -> WeaponData:
	return equipped_weapons[active_slot]


func secondary_weapon() -> WeaponData:
	return equipped_weapons[(active_slot + 1) % equipped_weapons.size()]


func is_attacking() -> bool:
	return state != State.IDLE


func cancel_attack() -> void:
	_skill_action_id += 1
	weapon_hitbox.deactivate()
	_set_trails_emitting(false)
	character_rig.clear_action_lock()
	state = State.IDLE
	_attack_buffered = false


func try_swap_weapon() -> bool:
	if equipped_weapons.size() < 2 or _swap_cd > 0.0 or player.is_dashing():
		return false

	_swap_cd = 0.35
	cancel_attack()
	active_slot = (active_slot + 1) % equipped_weapons.size()
	combo_index = 0
	_apply_weapon_visuals()

	var w := active_weapon()
	var scene_root := get_tree().current_scene
	SlashVFX.spawn_shockwave_ring(scene_root, player.global_position, w.edge_color, 2.3, 0.24)
	DamageNumbers.spawn_callout(
		scene_root,
		player.global_position + Vector3(0.0, 2.15, 0.0),
		"⚔ %s" % w.display_name.to_upper(),
		w.edge_color
	)
	_emit_loadout_state()
	return true


func try_weapon_skill() -> bool:
	if player.is_dashing() or _weapon_skill_cds[active_slot] > 0.0:
		return false

	var w := active_weapon()
	var cdr: float = float(HunterSystem.get_derived_stats().get("cdr_mult", 1.0))
	_weapon_skill_cds[active_slot] = w.skill_cooldown * cdr
	_emit_loadout_state()

	if w.style == WeaponData.Style.DUAL_DAGGERS:
		_cast_phantom_flurry(w)
	else:
		_cast_earthshatter_slam(w)
	return true


func try_active_break_skill() -> bool:
	if player.is_dashing() or _active_skill_cd > 0.0:
		return false

	var cdr: float = float(HunterSystem.get_derived_stats().get("cdr_mult", 1.0))
	_active_skill_cd = ACTIVE_BREAK_SKILL_CD * cdr
	_emit_loadout_state()
	_cast_deaths_dance_break()
	return true


func request_light_attack() -> void:
	if player.is_dashing():
		return
	if state == State.SKILL_CAST:
		if _state_timer <= 0.22:
			cancel_attack()
			combo_index = 0
			_begin_windup()
		return
	if state == State.IDLE:
		combo_index = 0
		_begin_windup()
	elif combo_index < 2:
		_attack_buffered = true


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
	character_rig.play_action("slash_3", 0.34, 0.04, 1.15)
	_set_trails_emitting(true)

	var derived := HunterSystem.get_derived_stats()
	var atk_mult: float = float(player.call("get_atk_multiplier"))
	var crit_mult: float = float(derived.get("crit_dmg_mult", 1.65))
	var brk_mult: float = float(derived.get("break_mult", 1.0))
	var packet := DamagePacket.new()
	packet.attacker = player
	packet.amount = 160.0 * crit_mult * atk_mult
	packet.is_crit = true
	packet.is_finisher = true
	packet.break_damage = 55.0 * brk_mult
	packet.knockback_dir = _attack_dir
	packet.knockback_force = 8.5
	packet.applies_defense_down = true
	packet.defense_down_duration = 8.0
	packet.causes_stagger = true

	weapon_hitbox.scale = Vector3(1.45, 1.25, 1.45)
	weapon_hitbox.activate(packet)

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


func _physics_process(delta: float) -> void:
	if state == State.IDLE:
		return

	if state == State.SKILL_CAST:
		_state_timer -= delta
		if _state_timer <= 0.0:
			weapon_hitbox.deactivate()
			_set_trails_emitting(false)
			state = State.IDLE
		return

	_state_timer -= delta
	_state_elapsed += delta
	var w := active_weapon()
	var step_spd: float = w.combo_step_speeds[combo_index]

	match state:
		State.WINDUP:
			_apply_forward_lunge(step_spd * 0.55)
			if _state_timer <= 0.0:
				_begin_active_swing()

		State.ACTIVE:
			_apply_forward_lunge(step_spd)
			if _state_timer <= 0.0:
				_begin_recovery()

		State.RECOVERY:
			player.damp_combat_velocity(delta)
			var chain_window: float = w.combo_recoveries[combo_index] * 0.28
			if _attack_buffered and combo_index < 2 and _state_elapsed >= chain_window:
				_attack_buffered = false
				combo_index += 1
				_begin_windup()
				return

			if _state_timer <= 0.0:
				_reset_to_idle()


func _begin_windup() -> void:
	var w := active_weapon()
	state = State.WINDUP
	_state_timer = w.combo_windups[combo_index]
	_state_elapsed = 0.0
	_attack_buffered = false

	_attack_dir = player.acquire_combat_facing_direction()
	player.snap_visual_towards(_attack_dir)

	var anim_names := ["slash_1", "slash_2", "slash_3"]
	var spd := 0.85 if w.style == WeaponData.Style.GREATSWORD else 1.15
	var total_dur := w.combo_windups[combo_index] + w.combo_actives[combo_index] + w.combo_recoveries[combo_index] * 0.6
	character_rig.play_action(anim_names[combo_index], total_dur, 0.05, spd)
	_set_trails_emitting(true)


func _begin_active_swing() -> void:
	var w := active_weapon()
	state = State.ACTIVE
	_state_timer = w.combo_actives[combo_index]
	_state_elapsed = 0.0

	var derived := HunterSystem.get_derived_stats()
	var is_finisher := (combo_index == 2)
	var crit_rate := (w.finisher_crit_chance if is_finisher else w.base_crit_chance) + float(derived.get("crit_rate_bonus", 0.0))
	var is_crit := randf() < clampf(crit_rate, 0.0, 0.95)
	var crit_mult: float = float(derived.get("crit_dmg_mult", 1.65))
	var min_floor: float = float(derived.get("min_dmg_floor", 0.92))
	var brk_mult: float = float(derived.get("break_mult", 1.0))
	var atk_mult: float = float(player.call("get_atk_multiplier"))
	var base_dmg: float = w.combo_damages[combo_index] * atk_mult
	var final_dmg := base_dmg * (crit_mult if is_crit else 1.0) * randf_range(min_floor, 1.06)

	var packet := DamagePacket.new()
	packet.attacker = player
	packet.amount = final_dmg
	packet.is_crit = is_crit
	packet.is_finisher = is_finisher
	packet.break_damage = w.combo_break_damages[combo_index] * brk_mult
	packet.knockback_dir = _attack_dir
	packet.knockback_force = 7.2 if is_finisher else 3.5

	var fin_mult := 1.25 if is_finisher else 1.0
	weapon_hitbox.scale = w.hitbox_scale * fin_mult
	weapon_hitbox.activate(packet)

	_spawn_stage_slash_vfx(w)


func _begin_recovery() -> void:
	var w := active_weapon()
	state = State.RECOVERY
	_state_timer = w.combo_recoveries[combo_index]
	_state_elapsed = 0.0
	weapon_hitbox.deactivate()
	_set_trails_emitting(false)


func _reset_to_idle() -> void:
	weapon_hitbox.deactivate()
	_set_trails_emitting(false)
	state = State.IDLE
	combo_index = 0
	_attack_buffered = false


func _cast_phantom_flurry(w: WeaponData) -> void:
	cancel_attack()
	_skill_action_id += 1
	var my_id := _skill_action_id
	state = State.SKILL_CAST
	_state_timer = 0.48

	_attack_dir = player.acquire_combat_facing_direction()
	player.snap_visual_towards(_attack_dir)
	_set_trails_emitting(true)

	DamageNumbers.spawn_callout(
		get_tree().current_scene,
		player.global_position + Vector3(0.0, 2.2, 0.0),
		"PHANTOM FLURRY!",
		w.edge_color
	)

	var tilts: Array[float] = [-24.0, 24.0, 0.0]
	var dirs: Array[float] = [1.0, -1.0, 1.0]
	var anims: Array[String] = ["slash_1", "slash_2", "slash_3"]
	for hit_idx in range(3):
		if my_id != _skill_action_id:
			return
		character_rig.play_action(anims[hit_idx], 0.16, 0.03, 1.8)
		_apply_forward_lunge(11.5)
		var derived := HunterSystem.get_derived_stats()
		var is_last := (hit_idx == 2)
		var is_crit := randf() < clampf(0.45 + float(derived.get("crit_rate_bonus", 0.0)), 0.0, 0.95)
		var crit_mult: float = float(derived.get("crit_dmg_mult", 1.65))
		var brk_mult: float = float(derived.get("break_mult", 1.0))
		var atk_mult: float = float(player.call("get_atk_multiplier"))
		var pkt := DamagePacket.new()
		pkt.attacker = player
		pkt.amount = (w.skill_damage / 3.0) * atk_mult * (crit_mult if is_crit else 1.0) * (1.25 if is_last else 1.0)
		pkt.is_crit = is_crit
		pkt.is_finisher = is_last
		pkt.break_damage = (w.skill_break_damage / 3.0) * brk_mult
		pkt.knockback_dir = _attack_dir
		pkt.knockback_force = 6.5 if is_last else 2.2

		weapon_hitbox.scale = Vector3(1.3, 1.15, 1.35)
		weapon_hitbox.activate(pkt)
		SlashVFX.spawn_slash(
			slash_origin,
			Vector3(0.0, 0.05 * float(hit_idx), -0.15),
			tilts[hit_idx],
			dirs[hit_idx],
			1.24,
			w.edge_color,
			w.wake_color,
			0.18
		)
		await get_tree().create_timer(0.11).timeout
		if my_id != _skill_action_id:
			return
		weapon_hitbox.deactivate()
		player.damp_combat_velocity(0.08)

	_set_trails_emitting(false)


func _cast_earthshatter_slam(w: WeaponData) -> void:
	cancel_attack()
	_skill_action_id += 1
	var my_id := _skill_action_id
	state = State.SKILL_CAST
	_state_timer = 0.56

	_attack_dir = player.acquire_combat_facing_direction()
	player.snap_visual_towards(_attack_dir)
	character_rig.play_action("slam", 0.52, 0.05, 1.05)
	_set_trails_emitting(true)

	var scene_root := get_tree().current_scene
	DamageNumbers.spawn_callout(
		scene_root,
		player.global_position + Vector3(0.0, 2.3, 0.0),
		"EARTHSHATTER SLAM! (ALMIGHTY BREAK)",
		w.edge_color
	)

	_apply_forward_lunge(9.5)
	await get_tree().create_timer(0.16).timeout
	if my_id != _skill_action_id:
		return

	player.set_combat_step_velocity(Vector3.ZERO)

	var derived := HunterSystem.get_derived_stats()
	var atk_mult: float = float(player.call("get_atk_multiplier"))
	var is_crit := randf() < clampf(0.38 + float(derived.get("crit_rate_bonus", 0.0)), 0.0, 0.95)
	var crit_mult: float = float(derived.get("crit_dmg_mult", 1.65))
	var brk_mult: float = float(derived.get("break_mult", 1.0))
	var pkt := DamagePacket.new()
	pkt.attacker = player
	pkt.amount = w.skill_damage * atk_mult * (crit_mult if is_crit else 1.0)
	pkt.is_crit = is_crit
	pkt.is_finisher = true
	pkt.break_damage = w.skill_break_damage * brk_mult
	pkt.knockback_dir = _attack_dir
	pkt.knockback_force = 10.5
	pkt.causes_stagger = true

	weapon_hitbox.scale = Vector3(1.85, 1.4, 1.85)
	weapon_hitbox.activate(pkt)

	SlashVFX.spawn_slash(
		slash_origin,
		Vector3(0.0, 0.12, -0.25),
		78.0,
		1.0,
		1.62,
		w.edge_color,
		w.wake_color,
		0.28
	)
	SlashVFX.spawn_shockwave_ring(
		scene_root,
		player.global_position + _attack_dir * 1.35,
		w.edge_color,
		4.2,
		0.36
	)
	CombatJuice.request_camera_shake(0.28, 0.22)

	await get_tree().create_timer(0.16).timeout
	if my_id == _skill_action_id:
		weapon_hitbox.deactivate()
		_set_trails_emitting(false)


func _cast_deaths_dance_break() -> void:
	cancel_attack()
	_skill_action_id += 1
	var my_id := _skill_action_id
	state = State.SKILL_CAST
	_state_timer = 0.44

	_attack_dir = player.acquire_combat_facing_direction()
	player.snap_visual_towards(_attack_dir)
	character_rig.play_action("slash_3", 0.42, 0.04, 1.15)
	_set_trails_emitting(true)
	_apply_forward_lunge(12.0)

	var scene_root := get_tree().current_scene
	DamageNumbers.spawn_callout(
		scene_root,
		player.global_position + Vector3(0.0, 2.25, 0.0),
		"DEATH'S DANCE! (HEAVY BREAK)",
		Color(1.0, 0.78, 0.35, 1.0)
	)

	await get_tree().create_timer(0.08).timeout
	if my_id != _skill_action_id:
		return

	player.set_combat_step_velocity(Vector3.ZERO)
	var derived := HunterSystem.get_derived_stats()
	var atk_mult: float = float(player.call("get_atk_multiplier"))
	var is_crit := randf() < clampf(0.45 + float(derived.get("crit_rate_bonus", 0.0)), 0.0, 0.95)
	var crit_mult: float = float(derived.get("crit_dmg_mult", 1.65))
	var brk_mult: float = float(derived.get("break_mult", 1.0))
	var pkt := DamagePacket.new()
	pkt.attacker = player
	pkt.amount = ACTIVE_BREAK_SKILL_DMG * atk_mult * (crit_mult if is_crit else 1.0)
	pkt.is_crit = is_crit
	pkt.is_finisher = true
	pkt.break_damage = ACTIVE_BREAK_SKILL_BREAK * brk_mult
	pkt.knockback_dir = _attack_dir
	pkt.knockback_force = 8.0
	pkt.causes_stagger = true

	weapon_hitbox.scale = Vector3(1.6, 1.3, 1.6)
	weapon_hitbox.activate(pkt)

	SlashVFX.spawn_slash(
		slash_origin,
		Vector3(0.0, 0.1, -0.2),
		-42.0,
		1.0,
		1.45,
		Color(1.0, 0.84, 0.32),
		Color(0.62, 0.22, 1.0),
		0.26
	)
	SlashVFX.spawn_slash(
		slash_origin,
		Vector3(0.0, 0.1, -0.2),
		42.0,
		-1.0,
		1.45,
		Color(0.75, 0.45, 1.0),
		Color(1.0, 0.58, 0.16),
		0.26
	)

	await get_tree().create_timer(0.15).timeout
	if my_id == _skill_action_id:
		weapon_hitbox.deactivate()
		_set_trails_emitting(false)


func _apply_weapon_visuals() -> void:
	var is_daggers := active_weapon().style == WeaponData.Style.DUAL_DAGGERS
	if _dagger_r_mount != null:
		_dagger_r_mount.visible = is_daggers
	if _dagger_l_mount != null:
		_dagger_l_mount.visible = is_daggers
	if _greatsword_mount != null:
		_greatsword_mount.visible = not is_daggers
	_clear_all_trails()


func _set_trails_emitting(active: bool) -> void:
	var is_daggers := active_weapon().style == WeaponData.Style.DUAL_DAGGERS
	for tr in _dagger_trails:
		if is_instance_valid(tr):
			tr.emitting = active and is_daggers
	if is_instance_valid(_greatsword_trail):
		_greatsword_trail.emitting = active and (not is_daggers)


func _clear_all_trails() -> void:
	for tr in _dagger_trails:
		if is_instance_valid(tr):
			tr.emitting = false
			tr.clear_trail()
	if is_instance_valid(_greatsword_trail):
		_greatsword_trail.emitting = false
		_greatsword_trail.clear_trail()


func _emit_loadout_state() -> void:
	var w_active := active_weapon()
	var w_sec := secondary_weapon()
	loadout_updated.emit({
		"active_weapon": w_active.display_name,
		"secondary_weapon": w_sec.display_name,
		"accent_color": w_active.edge_color,
		"weapon_skill_name": w_active.skill_name,
		"weapon_skill_cd": _weapon_skill_cds[active_slot],
		"weapon_skill_max_cd": w_active.skill_cooldown,
		"active_skill_name": ACTIVE_BREAK_SKILL_NAME,
		"active_skill_cd": _active_skill_cd,
		"active_skill_max_cd": ACTIVE_BREAK_SKILL_CD,
	})


func _apply_forward_lunge(speed: float) -> void:
	var dist: float = player.get_distance_to_combat_target()
	var effective_speed := speed if dist > 1.65 else 0.0
	player.set_combat_step_velocity(_attack_dir * effective_speed)


func _spawn_stage_slash_vfx(w: WeaponData) -> void:
	var rad := w.slash_radius_scale
	match combo_index:
		0:
			SlashVFX.spawn_slash(slash_origin, Vector3.ZERO, -18.0, 1.0, rad, w.edge_color, w.wake_color, 0.20)
		1:
			SlashVFX.spawn_slash(slash_origin, Vector3(0.0, 0.06, 0.0), 22.0, -1.0, rad * 1.06, w.edge_color, w.wake_color, 0.20)
		2:
			SlashVFX.spawn_slash(slash_origin, Vector3(0.0, 0.08, -0.14), -28.0, 1.0, rad * 1.28, w.edge_color, w.wake_color, 0.26)
			SlashVFX.spawn_slash(slash_origin, Vector3(0.0, 0.08, -0.14), 28.0, -1.0, rad * 1.28, w.edge_color.lightened(0.2), w.wake_color, 0.26)
