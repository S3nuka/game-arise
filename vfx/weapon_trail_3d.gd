class_name WeaponTrail3D
extends MeshInstance3D
## Dynamic 3D Mesh-Ribbon Weapon Trail (Milestone 7).
## Samples world-space positions of a weapon's Base & Tip markers each frame while
## emitting, building a smooth glowing triangle-strip ribbon behind moving 3D blades.

const TRAIL_SHADER := preload("res://vfx/weapon_trail.gdshader")

@export var trail_lifetime: float = 0.17
@export var min_sample_distance: float = 0.03
@export var emitting: bool = false

var base_marker: Node3D = null
var tip_marker: Node3D = null

var _imm_mesh: ImmediateMesh
var _mat: ShaderMaterial
var _points: Array[Dictionary] = []
var _age_clock: float = 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_imm_mesh = ImmediateMesh.new()
	_mat = ShaderMaterial.new()
	_mat.shader = TRAIL_SHADER
	material_override = _mat
	mesh = _imm_mesh


func set_colors(tip_col: Color, wake_col: Color, boost: float = 2.8) -> void:
	if _mat != null:
		_mat.set_shader_parameter("tip_color", Vector3(tip_col.r, tip_col.g, tip_col.b))
		_mat.set_shader_parameter("base_color", Vector3(wake_col.r, wake_col.g, wake_col.b))
		_mat.set_shader_parameter("emission_strength", boost)


func clear_trail() -> void:
	_points.clear()
	if _imm_mesh != null:
		_imm_mesh.clear_surfaces()


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_age_clock += real_delta

	if emitting and is_instance_valid(base_marker) and is_instance_valid(tip_marker) and is_visible_in_tree():
		var b_pos := base_marker.global_position
		var t_pos := tip_marker.global_position
		var should_add := _points.is_empty()
		if not should_add:
			var last_tip: Vector3 = _points[0]["tip"]
			should_add = last_tip.distance_to(t_pos) >= min_sample_distance

		if should_add:
			# Subdivide fast swings with an interpolated midpoint for silky curved arcs
			if not _points.is_empty():
				var prev: Dictionary = _points[0]
				var prev_tip: Vector3 = prev["tip"]
				if prev_tip.distance_to(t_pos) > 0.22:
					_points.push_front({
						"base": (prev["base"] as Vector3).lerp(b_pos, 0.5),
						"tip": prev_tip.lerp(t_pos, 0.5),
						"time": lerpf(float(prev["time"]), _age_clock, 0.5),
					})
			_points.push_front({
				"base": b_pos,
				"tip": t_pos,
				"time": _age_clock,
			})

	# Prune expired ribbon segments
	while not _points.is_empty() and (_age_clock - float(_points[_points.size() - 1]["time"])) > trail_lifetime:
		_points.pop_back()

	_rebuild_ribbon()


func _rebuild_ribbon() -> void:
	_imm_mesh.clear_surfaces()
	if _points.size() < 2:
		return

	_imm_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(_points.size()):
		var pt: Dictionary = _points[i]
		var age_ratio := clampf((_age_clock - float(pt["time"])) / maxf(trail_lifetime, 0.01), 0.0, 1.0)
		var b: Vector3 = pt["base"]
		var t: Vector3 = pt["tip"]

		_imm_mesh.surface_set_uv(Vector2(age_ratio, 0.0))
		_imm_mesh.surface_add_vertex(b)

		_imm_mesh.surface_set_uv(Vector2(age_ratio, 1.0))
		_imm_mesh.surface_add_vertex(t)

	_imm_mesh.surface_end()
