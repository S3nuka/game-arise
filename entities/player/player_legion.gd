extends Node
## Milestone 5: Shade Extraction [G], AI Army Summon [T], & Off-Field Support Assists [C / V].
## Manages the Hunter's 4-slot Shadow Legion Deck and 2 Support Hunter cooldown skills.

signal legion_hud_updated(state: Dictionary)
signal extraction_prompt_changed(available: bool, remnant_name: String)

const SHADOW_SUMMON_SCENE := preload("res://entities/summons/shadow_summon.tscn")

const MAX_DECK_SLOTS := 4
const EXTRACT_RANGE := 16.0
const LEGION_COOLDOWN := 16.0
const LEGION_DURATION := 14.0
const ARIA_COOLDOWN := 12.0
const KAELEN_COOLDOWN := 13.0

@onready var player: CharacterBody3D = get_parent()

var legion_deck: Array[Dictionary] = []

var _legion_cd: float = 0.0
var _legion_active_timer: float = 0.0
var _aria_cd: float = 0.0
var _kaelen_cd: float = 0.0
var _active_summons: Array[Node3D] = []
var _nearby_remnant: Node3D = null


func _ready() -> void:
	# Start with 2 loyal Shade Vanguards so [T] Summon Legion works right away;
	# defeating & extracting Elites/Bosses expands the deck up to 4 powerful Shades!
	legion_deck = [
		{
			"id": "shade_vanguard_a",
			"title": "Shade Vanguard",
			"damage": 36.0,
			"break_damage": 10.0,
			"scale": 1.0,
			"is_commander": false,
			"rank": 1,
		},
		{
			"id": "shade_vanguard_b",
			"title": "Shade Vanguard",
			"damage": 36.0,
			"break_damage": 10.0,
			"scale": 1.0,
			"is_commander": false,
			"rank": 1,
		},
	]
	_emit_hud_state()


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed("extract_shade"):
		try_extract_shade()
	elif event.is_action_pressed("summon_legion"):
		try_summon_legion()
	elif event.is_action_pressed("support_1"):
		try_support_aria()
	elif event.is_action_pressed("support_2"):
		try_support_kaelen()


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	var changed := false

	if _legion_cd > 0.0:
		_legion_cd = maxf(0.0, _legion_cd - real_delta)
		changed = true
	if _legion_active_timer > 0.0:
		_legion_active_timer = maxf(0.0, _legion_active_timer - real_delta)
		changed = true
	if _aria_cd > 0.0:
		_aria_cd = maxf(0.0, _aria_cd - real_delta)
		changed = true
	if _kaelen_cd > 0.0:
		_kaelen_cd = maxf(0.0, _kaelen_cd - real_delta)
		changed = true

	_scan_for_extractable_remnants()

	if changed:
		_emit_hud_state()


func try_extract_shade() -> bool:
	_scan_for_extractable_remnants()
	if _nearby_remnant == null or not is_instance_valid(_nearby_remnant):
		return false

	var profile: Dictionary = _nearby_remnant.call("get_extraction_profile")
	var remnant_pos := _nearby_remnant.global_position
	_nearby_remnant.call("consume_extraction")
	_nearby_remnant = null
	extraction_prompt_changed.emit(false, "")

	var unit_id: String = str(profile.get("id", "shade_soldier"))
	var base_title: String = str(profile.get("title", "Extracted Shade"))
	var announcement := ""

	# Check if already extracted -> Rank Up (+25% Summon ATK/Break per rank!)
	var existing_idx := -1
	for i in range(legion_deck.size()):
		if str(legion_deck[i].get("id", "")) == unit_id:
			existing_idx = i
			break

	if existing_idx >= 0:
		var new_rank := mini(3, int(legion_deck[existing_idx].get("rank", 1)) + 1)
		legion_deck[existing_idx]["rank"] = new_rank
		legion_deck[existing_idx]["title"] = "%s ★%d" % [base_title, new_rank]
		announcement = "✦ SHADE RANK UP: %s! ✦" % str(legion_deck[existing_idx]["title"]).to_upper()
	else:
		var new_entry := profile.duplicate()
		new_entry["rank"] = 1
		if legion_deck.size() < MAX_DECK_SLOTS:
			legion_deck.append(new_entry)
		else:
			# Replace a starter vanguard if deck is full
			legion_deck[0] = new_entry
		announcement = "✦ ARISE! EXTRACTED: %s! ✦" % base_title.to_upper()

	var scene_root := get_tree().current_scene
	CombatJuice.request_screen_flash(Color(0.55, 0.20, 1.0, 0.42), 0.40)
	CombatJuice.request_camera_shake(0.26, 0.22)
	SlashVFX.spawn_shockwave_ring(scene_root, remnant_pos, Color(0.68, 0.28, 1.0), 4.6, 0.42)
	DamageNumbers.spawn_callout(
		scene_root,
		remnant_pos + Vector3(0.0, 2.5, 0.0),
		announcement,
		Color(0.84, 0.56, 1.0, 1.0)
	)

	_emit_hud_state()
	return true


func try_summon_legion() -> bool:
	if _legion_cd > 0.0 or legion_deck.is_empty():
		return false

	# Clean up any leftover summons before deploying fresh squad
	for s in _active_summons:
		if is_instance_valid(s):
			s.queue_free()
	_active_summons.clear()

	var derived := HunterSystem.get_derived_stats()
	_legion_cd = LEGION_COOLDOWN * float(derived.get("legion_cd_mult", 1.0))
	_legion_active_timer = LEGION_DURATION

	var scene_root := get_tree().current_scene
	var total := legion_deck.size()
	var legion_atk_mult: float = float(derived.get("legion_atk_mult", 1.0))

	for i in range(total):
		var summon := SHADOW_SUMMON_SCENE.instantiate() as CharacterBody3D
		var entry: Dictionary = legion_deck[i].duplicate()
		entry["duration"] = LEGION_DURATION
		entry["damage"] = float(entry.get("damage", 36.0)) * legion_atk_mult

		var angle := (TAU / float(total)) * float(i) + 0.35
		var spawn_offset := Vector3(cos(angle) * 2.1, 0.1, sin(angle) * 2.1)

		scene_root.add_child(summon)
		summon.global_position = player.global_position + spawn_offset
		summon.call("configure", player, entry, i, total)
		_active_summons.append(summon)
		SlashVFX.spawn_shockwave_ring(scene_root, summon.global_position, Color(0.60, 0.22, 1.0), 2.0, 0.28)

	CombatJuice.request_screen_flash(Color(0.48, 0.16, 0.95, 0.34), 0.32)
	CombatJuice.request_camera_shake(0.22, 0.18)
	SlashVFX.spawn_shockwave_ring(scene_root, player.global_position, Color(0.72, 0.36, 1.0), 4.8, 0.40)
	DamageNumbers.spawn_callout(
		scene_root,
		player.global_position + Vector3(0.0, 2.35, 0.0),
		"✦ LEGION ARISE! (%d SHADES) ✦" % total,
		Color(0.82, 0.54, 1.0, 1.0)
	)

	_emit_hud_state()
	return true


func try_support_aria() -> bool:
	if _aria_cd > 0.0:
		return false

	var cdr: float = float(HunterSystem.get_derived_stats().get("cdr_mult", 1.0))
	_aria_cd = ARIA_COOLDOWN * cdr
	var scene_root := get_tree().current_scene
	var right_dir := player.global_transform.basis.x
	var spawn_pos := player.global_position + right_dir * 1.6

	SupportAssistActor.spawn_hunter_cameo(
		scene_root,
		spawn_pos,
		-player.get_node("VisualRoot").global_transform.basis.z,
		"Aria Vance",
		Color(0.30, 0.96, 0.68)
	)

	player.call("heal", 160.0)
	player.call("apply_atk_buff", 1.30, 10.0)

	CombatJuice.request_screen_flash(Color(0.28, 0.95, 0.65, 0.26), 0.28)
	DamageNumbers.spawn_callout(
		scene_root,
		player.global_position + Vector3(0.0, 2.35, 0.0),
		"▲ ARIA: +160 HP & +30% ATK (10s)!",
		Color(0.38, 1.0, 0.72, 1.0)
	)

	_emit_hud_state()
	return true


func try_support_kaelen() -> bool:
	if _kaelen_cd > 0.0:
		return false

	var target := _find_best_support_target()
	if target == null:
		return false

	var cdr: float = float(HunterSystem.get_derived_stats().get("cdr_mult", 1.0))
	_kaelen_cd = KAELEN_COOLDOWN * cdr
	var scene_root := get_tree().current_scene

	var to_target := target.global_position - player.global_position
	to_target.y = 0.0
	var dir := to_target.normalized() if to_target.length_squared() > 0.001 else Vector3.FORWARD
	var cameo_pos := target.global_position - dir * 1.8
	cameo_pos.y = maxf(0.05, target.global_position.y)

	SupportAssistActor.spawn_hunter_cameo(
		scene_root,
		cameo_pos,
		dir,
		"Kaelen Frost",
		Color(0.36, 0.88, 1.0)
	)

	# Deliver Glacial Lance impact + 95 Heavy Break + 6s Frostbite Slow!
	var hurtbox := target.get_node_or_null("Hurtbox") as Hurtbox
	if hurtbox != null:
		var pkt := DamagePacket.new()
		pkt.attacker = player
		pkt.amount = 215.0 * float(player.call("get_atk_multiplier"))
		pkt.is_crit = true
		pkt.is_finisher = true
		pkt.break_damage = 95.0
		pkt.knockback_dir = dir
		pkt.knockback_force = 6.5
		pkt.causes_stagger = true
		pkt.applies_frostbite = true
		pkt.frostbite_duration = 6.0
		pkt.hit_position = target.global_position + Vector3(0.0, 1.2, 0.0)
		hurtbox.receive_hit(pkt)

	SlashVFX.spawn_shockwave_ring(scene_root, target.global_position, Color(0.38, 0.92, 1.0), 4.0, 0.34)
	_emit_hud_state()
	return true


func get_active_summon_count() -> int:
	var count := 0
	for s in _active_summons:
		if is_instance_valid(s):
			count += 1
	return count


func _scan_for_extractable_remnants() -> void:
	var best: Node3D = null
	var best_dist := EXTRACT_RANGE

	for candidate in get_tree().get_nodes_in_group("extractable_enemies"):
		if not (candidate is Node3D):
			continue
		var node := candidate as Node3D
		if node.has_method("can_be_extracted") and bool(node.call("can_be_extracted")):
			var d := player.global_position.distance_to(node.global_position)
			if d <= best_dist:
				best_dist = d
				best = node

	if best != _nearby_remnant:
		_nearby_remnant = best
		if _nearby_remnant != null:
			var prof: Dictionary = _nearby_remnant.call("get_extraction_profile")
			extraction_prompt_changed.emit(true, str(prof.get("title", "Shade")))
		else:
			extraction_prompt_changed.emit(false, "")


func _find_best_support_target() -> Node3D:
	var locked: Node3D = player.get("locked_target") as Node3D
	if locked != null and is_instance_valid(locked):
		if not (locked.has_method("can_be_extracted") and bool(locked.call("can_be_extracted"))):
			return locked

	var best: Node3D = null
	var best_score := INF
	for candidate in get_tree().get_nodes_in_group("lockable_targets"):
		if not (candidate is Node3D):
			continue
		var node := candidate as Node3D
		if node.has_method("can_be_extracted") and bool(node.call("can_be_extracted")):
			continue
		var d := player.global_position.distance_to(node.global_position)
		if d <= 22.0:
			var penalty := 10.0 if (node is StaticBody3D) else 0.0
			if d + penalty < best_score:
				best_score = d + penalty
				best = node
	return best


func _emit_hud_state() -> void:
	var unit_names: Array[String] = []
	for entry in legion_deck:
		unit_names.append(str(entry.get("title", "Shade")))

	legion_hud_updated.emit({
		"deck_count": legion_deck.size(),
		"max_deck": MAX_DECK_SLOTS,
		"deck_names": unit_names,
		"legion_cd": _legion_cd,
		"legion_max_cd": LEGION_COOLDOWN,
		"legion_active": _legion_active_timer,
		"aria_cd": _aria_cd,
		"aria_max_cd": ARIA_COOLDOWN,
		"kaelen_cd": _kaelen_cd,
		"kaelen_max_cd": KAELEN_COOLDOWN,
	})
