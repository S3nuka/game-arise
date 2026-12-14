extends Node3D
## Milestones 1–4: 3D Training Gate Arena.
## Connects lighting to GraphicsManager and wires Player, Weapon Loadout, and
## Elite Boss Raid signals to the HUD.

@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var portal_light: OmniLight3D = $GatePortal/PortalLight
@onready var player: CharacterBody3D = $Player
@onready var commander_boss: CharacterBody3D = $CommanderBoss
@onready var gate_striker: CharacterBody3D = $GateStriker
@onready var gate_manager: Node = $GateManager
@onready var system_menu: CanvasLayer = $SystemMenu
@onready var debug_hud: CanvasLayer = $DebugHUD
@onready var portal_ring: MeshInstance3D = $GatePortal/OuterRing


func _ready() -> void:
	var accent_lights: Array[Light3D] = [portal_light]
	GraphicsManager.register_scene_lighting(
		world_environment.environment,
		sun_light,
		accent_lights
	)
	player.lock_target_changed.connect(debug_hud.set_locked_target_name)
	player.hp_changed.connect(debug_hud.update_player_hp)
	player.dash_changed.connect(debug_hud.update_player_dash)
	player.qte_state_changed.connect(debug_hud.update_qte_state)

	var player_combat := player.get_node("PlayerCombat")
	player_combat.connect("loadout_updated", debug_hud.update_loadout)
	player_combat.call("_emit_loadout_state")

	var player_legion := player.get_node("PlayerLegion")
	player_legion.connect("legion_hud_updated", debug_hud.update_legion_hud)
	player_legion.connect("extraction_prompt_changed", debug_hud.update_extraction_prompt)
	player_legion.call("_emit_hud_state")

	if commander_boss != null:
		commander_boss.connect("boss_hud_updated", debug_hud.update_boss_hud)

	var free_enemies: Array[Node3D] = [commander_boss, gate_striker]
	gate_manager.call("setup", self, player, debug_hud, free_enemies)
	gate_manager.connect("gate_hud_updated", debug_hud.update_gate_hud)
	system_menu.set("gate_manager", gate_manager)

	debug_hud.update_player_hp(player.current_hp, player.max_hp)
	debug_hud.update_player_dash(player.dash_charges, player.max_dash_charges, 0.0)
	_spawn_arena_pillars()


func _process(delta: float) -> void:
	if portal_ring != null:
		portal_ring.rotate_z(delta * 0.45)


func _spawn_arena_pillars() -> void:
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.08, 0.09, 0.15)
	pillar_mat.roughness = 0.4
	pillar_mat.metallic = 0.35

	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.25, 0.55, 1.0)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.20, 0.48, 1.0)
	crystal_mat.emission_energy_multiplier = 2.0

	var pillar_mesh := BoxMesh.new()
	pillar_mesh.size = Vector3(1.6, 7.0, 1.6)
	pillar_mesh.material = pillar_mat

	var strip_mesh := BoxMesh.new()
	strip_mesh.size = Vector3(0.28, 4.8, 1.66)
	strip_mesh.material = crystal_mat

	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(1.6, 7.0, 1.6)

	var radius := 22.0
	for i in range(8):
		var angle := (TAU / 8.0) * float(i) + (PI / 8.0)
		var pos := Vector3(cos(angle) * radius, 3.5, sin(angle) * radius)

		var body := StaticBody3D.new()
		body.name = "MonolithPillar_%d" % i
		add_child(body)
		body.global_position = pos
		body.look_at(Vector3(0.0, 3.5, 0.0), Vector3.UP)

		var col := CollisionShape3D.new()
		col.shape = col_shape
		body.add_child(col)

		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = pillar_mesh
		body.add_child(mesh_inst)

		var glow_strip := MeshInstance3D.new()
		glow_strip.mesh = strip_mesh
		body.add_child(glow_strip)
