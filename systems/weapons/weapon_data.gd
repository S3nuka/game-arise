class_name WeaponData
extends Resource
## Data-driven weapon definition (Milestone 4+).
## Adding a new weapon to the game only requires creating a new .tres file!

enum Style {
	DUAL_DAGGERS = 0,
	GREATSWORD = 1,
}

@export var weapon_id: String = "nightfang_daggers"
@export var display_name: String = "Nightfang Twin Daggers"
@export var style: Style = Style.DUAL_DAGGERS
@export var edge_color: Color = Color(0.42, 0.88, 1.0)
@export var wake_color: Color = Color(0.48, 0.20, 1.0)

@export_group("3-Hit Basic Combo")
@export var combo_damages: PackedFloat32Array = PackedFloat32Array([44.0, 56.0, 98.0])
@export var combo_break_damages: PackedFloat32Array = PackedFloat32Array([8.0, 10.0, 22.0])
@export var combo_windups: PackedFloat32Array = PackedFloat32Array([0.045, 0.045, 0.080])
@export var combo_actives: PackedFloat32Array = PackedFloat32Array([0.11, 0.11, 0.14])
@export var combo_recoveries: PackedFloat32Array = PackedFloat32Array([0.24, 0.26, 0.34])
@export var combo_step_speeds: PackedFloat32Array = PackedFloat32Array([8.2, 8.8, 10.8])
@export var base_crit_chance: float = 0.26
@export var finisher_crit_chance: float = 0.44
@export var slash_radius_scale: float = 1.0
@export var hitbox_scale: Vector3 = Vector3.ONE

@export_group("Weapon Skill [E]")
@export var skill_name: String = "Phantom Flurry"
@export var skill_cooldown: float = 6.0
@export var skill_damage: float = 165.0
@export var skill_break_damage: float = 35.0
