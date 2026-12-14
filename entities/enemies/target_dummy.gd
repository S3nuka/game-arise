extends StaticBody3D
## Lock-on target dummy for Milestone 1–2 combat & camera testing.
## Added to group "lockable_targets" so the player's Lock-On system discovers it automatically.

@export var display_name: String = "Ancient Gate Sentinel (Dummy)"

@onready var lock_point: Marker3D = $LockPoint
@onready var lock_ring: MeshInstance3D = $LockRing

var _is_targeted: bool = false
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group("lockable_targets")
	set_targeted(false)


func _process(delta: float) -> void:
	if _is_targeted and lock_ring != null:
		_pulse_time += delta * 4.0
		var scale_factor := 1.0 + sin(_pulse_time) * 0.08
		lock_ring.scale = Vector3(scale_factor, 1.0, scale_factor)
		lock_ring.rotate_y(delta * 1.8)


func get_lock_position() -> Vector3:
	if lock_point != null:
		return lock_point.global_position
	return global_position + Vector3(0.0, 1.2, 0.0)


func set_targeted(targeted: bool) -> void:
	_is_targeted = targeted
	if lock_ring != null:
		lock_ring.visible = targeted
