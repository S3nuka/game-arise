class_name DamagePacket
extends RefCounted
## Data payload sent from a weapon/skill Hitbox into a target Hurtbox.

var attacker: Node3D
var amount: float = 25.0
var is_crit: bool = false
var is_finisher: bool = false
var break_damage: float = 10.0
var knockback_dir: Vector3 = Vector3.ZERO
var knockback_force: float = 3.5
var hit_position: Vector3 = Vector3.ZERO
