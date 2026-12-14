class_name GateManager
extends Node
## Milestone 6: E-Rank to S-Rank Timed Dungeon Gate Encounter Controller.
## Suspends free-training enemies during an active Gate Run, spawns 3 escalating
## waves (Vanguard -> Elites -> Gate Boss), tracks the Gate Break countdown timer,
## and awards EXP + randomized 2pc/4pc Set Artifacts upon victory.

signal gate_hud_updated(info: Dictionary)
signal gate_completed(rank_key: String, exp_gained: int, drops: Array)

const STRIKER_SCENE := preload("res://entities/enemies/gate_striker.tscn")
const BOSS_SCENE := preload("res://entities/enemies/commander_boss.tscn")

const GATE_TIERS := {
	"E": {
		"title": "E-RANK GATE: Watchman Outpost",
		"rec_cp": 500,
		"time_limit": 110.0,
		"hp_mult": 0.85,
		"atk_mult": 0.85,
		"clear_exp": 140,
		"drop_count": 2,
		"min_rarity": 1,
		"max_rarity": 2,
		"is_red": false,
	},
	"C": {
		"title": "C-RANK GATE: Iron Sentinel Crypt",
		"rec_cp": 900,
		"time_limit": 115.0,
		"hp_mult": 1.30,
		"atk_mult": 1.20,
		"clear_exp": 270,
		"drop_count": 2,
		"min_rarity": 2,
		"max_rarity": 3,
		"is_red": false,
	},
	"A": {
		"title": "A-RANK GATE: High Citadel",
		"rec_cp": 1450,
		"time_limit": 120.0,
		"hp_mult": 1.85,
		"atk_mult": 1.55,
		"clear_exp": 480,
		"drop_count": 3,
		"min_rarity": 3,
		"max_rarity": 4,
		"is_red": false,
	},
	"S": {
		"title": "S-RANK RED GATE: Monarch's Altar",
		"rec_cp": 2100,
		"time_limit": 135.0,
		"hp_mult": 2.55,
		"atk_mult": 1.90,
		"clear_exp": 900,
		"drop_count": 3,
		"min_rarity": 4,
		"max_rarity": 4,
		"is_red": true,
	},
}

var is_gate_active: bool = false
var current_rank: String = ""
var current_wave: int = 0
var remaining_time: float = 0.0

var _arena: Node3D = null
var _player: CharacterBody3D = null
var _hud: CanvasLayer = null
var _free_mode_enemies: Array[Node3D] = []
var _wave_enemies: Array[Node3D] = []
var _remaining_in_wave: int = 0


func setup(arena_root: Node3D, player_node: CharacterBody3D, hud_node: CanvasLayer, free_enemies: Array[Node3D]) -> void:
	_arena = arena_root
	_player = player_node
	_hud = hud_node
	_free_mode_enemies = free_enemies
	_emit_gate_hud()


func _process(delta: float) -> void:
	if not is_gate_active:
		return

	remaining_time = maxf(0.0, remaining_time - delta)
	_emit_gate_hud()

	if remaining_time <= 0.0:
		abort_gate("⚠ DUNGEON BREAK — TIME EXPIRED!")


func start_gate(rank_key: String) -> bool:
	if not GATE_TIERS.has(rank_key) or _arena == null:
		return false

	_cleanup_wave_spawns()
	_set_free_enemies_suspended(true)

	current_rank = rank_key
	var cfg: Dictionary = GATE_TIERS[rank_key]
	is_gate_active = true
	current_wave = 1
	remaining_time = float(cfg["time_limit"])

	_apply_portal_atmosphere(bool(cfg["is_red"]))

	# Reposition player at Gate entrance facing North
	if _player != null:
		_player.global_position = Vector3(0.0, 0.15, 9.0)
		_player.call("heal", 9999.0)

	DamageNumbers.spawn_callout(
		_arena,
		_player.global_position + Vector3(0.0, 2.5, 0.0),
		"⚔ ENTERING %s! ⚔" % str(cfg["title"]),
		Color(1.0, 0.32, 0.36) if bool(cfg["is_red"]) else Color(0.45, 0.88, 1.0)
	)

	_spawn_current_wave()
	_emit_gate_hud()
	return true


func abort_gate(reason_callout: String = "GATE RUN ENDED — FREE TRAINING RESTORED") -> void:
	if not is_gate_active:
		return

	is_gate_active = false
	current_wave = 0
	_cleanup_wave_spawns()
	_apply_portal_atmosphere(false)
	_set_free_enemies_suspended(false)

	if _hud != null:
		_hud.call("update_boss_hud", {"visible": false})

	if _arena != null and _player != null and not reason_callout.is_empty():
		DamageNumbers.spawn_callout(
			_arena,
			_player.global_position + Vector3(0.0, 2.4, 0.0),
			reason_callout,
			Color(1.0, 0.62, 0.35)
		)

	_emit_gate_hud()


func _spawn_current_wave() -> void:
	var cfg: Dictionary = GATE_TIERS[current_rank]
	var hp_m: float = float(cfg["hp_mult"])
	var atk_m: float = float(cfg["atk_mult"])
	var tag := "%s-RANK" % current_rank

	_wave_enemies.clear()
	_remaining_in_wave = 0

	if current_wave == 1:
		_spawn_striker(Vector3(-3.2, 0.08, -2.5), hp_m * 0.85, atk_m, tag, 35)
		_spawn_striker(Vector3(3.2, 0.08, -2.5), hp_m * 0.85, atk_m, tag, 35)
	elif current_wave == 2:
		_spawn_striker(Vector3(-4.2, 0.08, -5.0), hp_m * 1.1, atk_m * 1.08, tag + " ELITE", 55)
		_spawn_striker(Vector3(4.2, 0.08, -5.0), hp_m * 1.1, atk_m * 1.08, tag + " ELITE", 55)
	elif current_wave == 3:
		var boss := BOSS_SCENE.instantiate() as CharacterBody3D
		_arena.add_child(boss)
		boss.global_position = Vector3(0.0, 0.08, -8.0)
		boss.call("configure_for_gate", hp_m, atk_m, tag, roundi(140.0 * hp_m))
		if _hud != null:
			boss.connect("boss_hud_updated", Callable(_hud, "update_boss_hud"))
		boss.connect("enemy_defeated", _on_wave_enemy_defeated)
		_wave_enemies.append(boss)
		_remaining_in_wave += 1

		SlashVFX.spawn_shockwave_ring(_arena, boss.global_position, Color(1.0, 0.25, 0.30), 5.0, 0.44)
		DamageNumbers.spawn_callout(
			_arena,
			boss.global_position + Vector3(0.0, 3.4, 0.0),
			"⚠ %s DUNGEON BOSS APPEARED! ⚠" % tag,
			Color(1.0, 0.78, 0.26)
		)


func _spawn_striker(pos: Vector3, hp_m: float, atk_m: float, tag: String, exp_val: int) -> void:
	var s := STRIKER_SCENE.instantiate() as CharacterBody3D
	_arena.add_child(s)
	s.global_position = pos
	s.call("configure_for_gate", hp_m, atk_m, tag, exp_val)
	s.connect("enemy_defeated", _on_wave_enemy_defeated)
	_wave_enemies.append(s)
	_remaining_in_wave += 1
	SlashVFX.spawn_shockwave_ring(_arena, pos, Color(0.45, 0.80, 1.0), 2.5, 0.30)


func _on_wave_enemy_defeated(_enemy: Node3D) -> void:
	if not is_gate_active:
		return

	_remaining_in_wave = maxi(0, _remaining_in_wave - 1)
	if _remaining_in_wave > 0:
		return

	if current_wave < 3:
		current_wave += 1
		DamageNumbers.spawn_callout(
			_arena,
			_player.global_position + Vector3(0.0, 2.35, 0.0),
			"✦ WAVE %d / 3 INCOMING! ✦" % current_wave,
			Color(0.55, 0.90, 1.0)
		)
		_spawn_current_wave()
		_emit_gate_hud()
	else:
		_complete_gate_victory()


func _complete_gate_victory() -> void:
	var cfg: Dictionary = GATE_TIERS[current_rank]
	var clear_exp: int = int(cfg["clear_exp"])
	var drop_count: int = int(cfg["drop_count"])
	var min_rar: int = int(cfg["min_rarity"])
	var max_rar: int = int(cfg["max_rarity"])
	var finished_rank := current_rank

	is_gate_active = false
	current_wave = 0

	HunterSystem.grant_exp(clear_exp)
	var drops := HunterSystem.roll_gate_artifact_drops(drop_count, min_rar, max_rar)

	CombatJuice.request_screen_flash(Color(1.0, 0.85, 0.28, 0.38), 0.45)
	SlashVFX.spawn_shockwave_ring(_arena, _player.global_position, Color(1.0, 0.84, 0.24), 5.5, 0.50)
	DamageNumbers.spawn_callout(
		_arena,
		_player.global_position + Vector3(0.0, 2.75, 0.0),
		"★ %s-RANK GATE CLEARED! +%d EXP & %d ARTIFACTS ([P]) ★" % [finished_rank, clear_exp, drops.size()],
		Color(1.0, 0.88, 0.28)
	)

	gate_completed.emit(finished_rank, clear_exp, drops)
	_apply_portal_atmosphere(false)
	_set_free_enemies_suspended(false)
	if _hud != null:
		_hud.call("update_boss_hud", {"visible": false})
	_emit_gate_hud()


func _cleanup_wave_spawns() -> void:
	for e in _wave_enemies:
		if is_instance_valid(e):
			e.queue_free()
	_wave_enemies.clear()
	_remaining_in_wave = 0


func _set_free_enemies_suspended(suspended: bool) -> void:
	for e in _free_mode_enemies:
		if not is_instance_valid(e):
			continue
		e.visible = not suspended
		e.process_mode = Node.PROCESS_MODE_DISABLED if suspended else Node.PROCESS_MODE_INHERIT
		if suspended:
			if e.is_in_group("lockable_targets"):
				e.remove_from_group("lockable_targets")
		else:
			if not e.is_in_group("lockable_targets"):
				e.add_to_group("lockable_targets")
		var hb := e.get_node_or_null("Hurtbox") as Hurtbox
		if hb != null:
			hb.is_invulnerable = suspended


func _apply_portal_atmosphere(is_red_gate: bool) -> void:
	if _arena == null:
		return
	var light := _arena.get_node_or_null("GatePortal/PortalLight") as OmniLight3D
	var ring := _arena.get_node_or_null("GatePortal/OuterRing") as MeshInstance3D
	var col := Color(1.0, 0.16, 0.24) if is_red_gate else Color(0.32, 0.56, 1.0)
	if light != null:
		light.light_color = col
		light.light_energy = 6.2 if is_red_gate else 4.5
	if ring != null and ring.mesh != null:
		var mat := ring.mesh.surface_get_material(0) as StandardMaterial3D
		if mat != null:
			mat.albedo_color = col
			mat.emission = col


func _emit_gate_hud() -> void:
	if not is_gate_active:
		gate_hud_updated.emit({"active": false})
		return
	var cfg: Dictionary = GATE_TIERS[current_rank]
	gate_hud_updated.emit({
		"active": true,
		"title": str(cfg["title"]),
		"wave": current_wave,
		"max_waves": 3,
		"time_left": remaining_time,
		"is_red": bool(cfg["is_red"]),
	})
