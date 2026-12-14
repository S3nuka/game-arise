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

# Status & QTE counter modifiers (Milestone 3+)
var applies_defense_down: bool = false
var defense_down_duration: float = 8.0
var causes_stagger: bool = false
var applies_frostbite: bool = false
var frostbite_duration: float = 6.0
