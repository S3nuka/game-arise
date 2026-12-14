class_name Hurtbox
extends Area3D
## Receives attacks on dedicated combat collision layers (separate from physics bodies):
## - Layer 3 (bit value 4): Player Hurtbox
## - Layer 4 (bit value 8): Enemy Hurtbox
## Also handles split-second Extreme Evasion detection on the exact same collision volume.

signal hit_landed(packet: DamagePacket)
signal perfect_dodge_triggered(packet: DamagePacket)

enum Team {
	PLAYER = 0,
	ENEMY = 1,
}

@export var team: Team = Team.ENEMY
var is_invulnerable: bool = false
var perfect_dodge_active: bool = false


func _ready() -> void:
	collision_mask = 0
	collision_layer = 4 if team == Team.PLAYER else 8
	monitoring = false
	monitorable = true


func receive_hit(packet: DamagePacket) -> bool:
	if perfect_dodge_active:
		perfect_dodge_triggered.emit(packet)
		return false
	if is_invulnerable:
		return false
	hit_landed.emit(packet)
	return true
