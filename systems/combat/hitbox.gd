class_name Hitbox
extends Area3D
## Active weapon/skill strike volume. Tracks hit targets per swing so a multi-frame
## slash hits each enemy at most once per activation.

signal target_struck(hurtbox: Hurtbox, packet: DamagePacket)

@export var target_team: Hurtbox.Team = Hurtbox.Team.ENEMY

var _active_packet: DamagePacket = null
var _already_hit: Array[Hurtbox] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 4 if target_team == Hurtbox.Team.PLAYER else 8
	monitorable = false
	monitoring = false
	area_entered.connect(_on_area_entered)


func _physics_process(_delta: float) -> void:
	if not monitoring or _active_packet == null:
		return
	for area in get_overlapping_areas():
		_try_hit_area(area)


func activate(packet: DamagePacket) -> void:
	_active_packet = packet
	_already_hit.clear()
	monitoring = true


func deactivate() -> void:
	monitoring = false
	_active_packet = null
	_already_hit.clear()


func _on_area_entered(area: Area3D) -> void:
	if monitoring and _active_packet != null:
		_try_hit_area(area)


func _try_hit_area(area: Area3D) -> void:
	if not (area is Hurtbox):
		return
	var hurtbox := area as Hurtbox
	if hurtbox in _already_hit:
		return

	_already_hit.append(hurtbox)

	# Clone hit position per target so multi-enemy cleaves spawn numbers on each enemy
	var packet_copy := DamagePacket.new()
	packet_copy.attacker = _active_packet.attacker
	packet_copy.amount = _active_packet.amount
	packet_copy.is_crit = _active_packet.is_crit
	packet_copy.is_finisher = _active_packet.is_finisher
	packet_copy.break_damage = _active_packet.break_damage
	packet_copy.knockback_dir = _active_packet.knockback_dir
	packet_copy.knockback_force = _active_packet.knockback_force
	packet_copy.applies_defense_down = _active_packet.applies_defense_down
	packet_copy.defense_down_duration = _active_packet.defense_down_duration
	packet_copy.causes_stagger = _active_packet.causes_stagger
	packet_copy.applies_frostbite = _active_packet.applies_frostbite
	packet_copy.frostbite_duration = _active_packet.frostbite_duration
	packet_copy.hit_position = hurtbox.global_position.lerp(global_position, 0.35)

	if hurtbox.receive_hit(packet_copy):
		target_struck.emit(hurtbox, packet_copy)
