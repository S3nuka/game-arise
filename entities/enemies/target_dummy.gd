extends StaticBody3D
## Combat-ready Training Gate Sentinel Dummy (Milestone 2).
## Features a Hurtbox, white impact flash, springy knockback jolt, floating damage
## popups, GPU hit sparks, and a 3D billboarded HP bar with trailing chip damage.

@export var display_name: String = "Ancient Gate Sentinel (Dummy)"
@export var max_hp: float = 1000.0

@onready var visual_pivot: Node3D = $VisualPivot
@onready var body_mesh: MeshInstance3D = $VisualPivot/BodyMesh
@onready var lock_point: Marker3D = $LockPoint
@onready var lock_ring: MeshInstance3D = $LockRing
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var hp_bar_mesh: MeshInstance3D = $HPBar3D
@onready var hp_label: Label3D = $HPLabel3D

var current_hp: float = 1000.0

var _is_targeted: bool = false
var _pulse_time: float = 0.0
var _jolt_offset: Vector3 = Vector3.ZERO
var _trail_ratio: float = 1.0
var _regen_delay: float = 0.0
var _defense_down_timer: float = 0.0
var _flash_mat: StandardMaterial3D
var _hp_shader_mat: ShaderMaterial
var _flash_id: int = 0


func _ready() -> void:
	current_hp = max_hp
	add_to_group("lockable_targets")
	set_targeted(false)

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.albedo_color = Color(0.85, 0.96, 1.0, 1.0)

	if hp_bar_mesh != null and hp_bar_mesh.mesh != null:
		_hp_shader_mat = hp_bar_mesh.get_surface_override_material(0) as ShaderMaterial
		if _hp_shader_mat == null:
			_hp_shader_mat = hp_bar_mesh.mesh.surface_get_material(0) as ShaderMaterial

	if hurtbox != null:
		hurtbox.hit_landed.connect(_on_hurtbox_hit_landed)

	_update_hp_display()


func _process(delta: float) -> void:
	if _is_targeted and lock_ring != null:
		_pulse_time += delta * 4.0
		var scale_factor := 1.0 + sin(_pulse_time) * 0.08
		lock_ring.scale = Vector3(scale_factor, 1.0, scale_factor)
		lock_ring.rotate_y(delta * 1.8)

	# Spring visual body back from hit recoil
	if visual_pivot != null:
		_jolt_offset = _jolt_offset.lerp(Vector3.ZERO, delta * 18.0)
		visual_pivot.position = _jolt_offset
		visual_pivot.rotation.x = lerpf(visual_pivot.rotation.x, 0.0, delta * 16.0)
		visual_pivot.rotation.z = lerpf(visual_pivot.rotation.z, 0.0, delta * 16.0)

	# Smoothly drain the yellow/gold trailing damage bar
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

	# Auto-refill dummy HP after 3.5s out of combat so you can practice combos infinitely
	if current_hp < max_hp:
		_regen_delay -= delta
		if _regen_delay <= 0.0:
			current_hp = max_hp
			_trail_ratio = 1.0
			_update_hp_display()


func get_lock_position() -> Vector3:
	if lock_point != null:
		return lock_point.global_position
	return global_position + Vector3(0.0, 1.2, 0.0)


func set_targeted(targeted: bool) -> void:
	_is_targeted = targeted
	if lock_ring != null:
		lock_ring.visible = targeted


func _on_hurtbox_hit_landed(packet: DamagePacket) -> void:
	var mult := 1.35 if _defense_down_timer > 0.0 else 1.0
	var dmg_int := maxi(1, roundi(packet.amount * mult))
	if packet.applies_defense_down:
		_defense_down_timer = maxf(_defense_down_timer, packet.defense_down_duration)
		DamageNumbers.spawn_callout(
			get_tree().current_scene,
			global_position + Vector3(0.0, 2.9, 0.0),
			"▼ DEFENSE DOWN!",
			Color(0.76, 0.46, 1.0, 1.0)
		)
	current_hp = maxf(0.0, current_hp - float(dmg_int))
	_regen_delay = 3.5

	# If reduced to 0 HP, instantly reset to full after showing the finisher blow
	if current_hp <= 0.0:
		_regen_delay = 0.9

	_update_hp_display()

	# Physical recoil jolt & tilt away from the strike
	var push_dir := packet.knockback_dir
	push_dir.y = 0.0
	if push_dir.length_squared() < 0.001:
		push_dir = Vector3.BACK
	else:
		push_dir = push_dir.normalized()

	var recoil_dist := 0.28 if packet.is_finisher else 0.14
	_jolt_offset = push_dir * recoil_dist
	if visual_pivot != null:
		visual_pivot.rotation.x = push_dir.z * 0.14
		visual_pivot.rotation.z = -push_dir.x * 0.14

	_trigger_hit_flash()

	var scene_root := get_tree().current_scene
	DamageNumbers.spawn(
		scene_root,
		packet.hit_position + Vector3(0.0, 0.35, 0.0),
		dmg_int,
		packet.is_crit,
		packet.is_finisher
	)
	SlashVFX.spawn_hit_sparks(scene_root, packet.hit_position, packet.is_finisher)
	CombatJuice.register_landed_hit(dmg_int, packet.is_finisher)


func _trigger_hit_flash() -> void:
	if body_mesh == null:
		return
	_flash_id += 1
	var my_id := _flash_id
	body_mesh.material_override = _flash_mat
	await get_tree().create_timer(0.065, true, false, true).timeout
	if my_id == _flash_id and is_instance_valid(body_mesh):
		body_mesh.material_override = null


func _update_hp_display() -> void:
	if hp_label != null:
		hp_label.text = "%d / %d" % [roundi(current_hp), roundi(max_hp)]
