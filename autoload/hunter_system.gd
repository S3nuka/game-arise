extends Node
## Milestone 6 RPG Progression Core ("The System"):
## - Hunter Level, EXP curve, and +5 manual Stat Points per level (STR/AGI/PER/INT/VIT)
## - Randomized Artifact Gear Generator (4 slots, 4 rarities, 3 signature sets)
## - Live 2-Piece & 4-Piece Set Bonus & Derived Combat Math calculator

signal stats_changed(derived: Dictionary)
signal leveled_up(new_level: int, unspent_points: int)
signal artifacts_changed()

enum Slot {
	HELM = 0,
	ARMOR = 1,
	GLOVES = 2,
	RING = 3,
}

enum Rarity {
	COMMON = 1,
	RARE = 2,
	HEROIC = 3,
	LEGENDARY = 4,
}

const SLOT_NAMES := {
	Slot.HELM: "Helm",
	Slot.ARMOR: "Armor",
	Slot.GLOVES: "Gloves",
	Slot.RING: "Ring",
}

const RARITY_NAMES := {
	Rarity.COMMON: "Common",
	Rarity.RARE: "Rare",
	Rarity.HEROIC: "Heroic",
	Rarity.LEGENDARY: "Legendary",
}

const RARITY_COLORS := {
	Rarity.COMMON: Color(0.75, 0.78, 0.84),
	Rarity.RARE: Color(0.38, 0.74, 1.0),
	Rarity.HEROIC: Color(0.76, 0.44, 1.0),
	Rarity.LEGENDARY: Color(1.0, 0.80, 0.24),
}

const SET_DEFINITIONS := {
	"shadow_monarch": {
		"name": "Shadow Monarch",
		"bonuses_2pc": "+18% Weapon & Skill DMG",
		"bonuses_4pc": "+35% Legion ATK & -20% Legion CD",
	},
	"destroyer": {
		"name": "Destroyer's Colossus",
		"bonuses_2pc": "+25% Break Efficiency",
		"bonuses_4pc": "+30% DMG vs Broken / Def-Down",
	},
	"executioner": {
		"name": "Executioner's Fang",
		"bonuses_2pc": "+12% Crit Rate",
		"bonuses_4pc": "+40% Crit Damage",
	},
}

var level: int = 1
var current_exp: int = 0
var exp_to_next: int = 120
var unspent_points: int = 5

var stats: Dictionary = {
	"STR": 10,
	"AGI": 10,
	"PER": 10,
	"INT": 10,
	"VIT": 10,
}

var equipped_artifacts: Dictionary = {
	Slot.HELM: null,
	Slot.ARMOR: null,
	Slot.GLOVES: null,
	Slot.RING: null,
}

var artifact_bag: Array[Dictionary] = []
var _next_uid: int = 1
var _cached_derived: Dictionary = {}


func _ready() -> void:
	# Provide 2 starter Artifacts in the bag so the player can test equipping right away
	artifact_bag.append(_create_artifact(Slot.HELM, "shadow_monarch", Rarity.RARE))
	artifact_bag.append(_create_artifact(Slot.GLOVES, "executioner", Rarity.COMMON))
	_recalculate_derived()


func allocate_stat(stat_key: String, amount: int = 1) -> bool:
	if not stats.has(stat_key) or unspent_points < amount or amount <= 0:
		return false
	stats[stat_key] = int(stats[stat_key]) + amount
	unspent_points -= amount
	_recalculate_derived()
	return true


func grant_exp(amount: int) -> int:
	if amount <= 0:
		return 0
	current_exp += amount
	var levels_gained := 0
	while current_exp >= exp_to_next:
		current_exp -= exp_to_next
		level += 1
		levels_gained += 1
		unspent_points += 5
		exp_to_next = roundi(float(exp_to_next) * 1.35)

	_recalculate_derived()
	if levels_gained > 0:
		leveled_up.emit(level, unspent_points)
	return levels_gained


func roll_gate_artifact_drops(count: int, min_rarity: int, max_rarity: int) -> Array[Dictionary]:
	var set_keys: Array = SET_DEFINITIONS.keys()
	var dropped: Array[Dictionary] = []

	for i in range(count):
		var slot_id: int = randi() % 4
		var set_id: String = str(set_keys[randi() % set_keys.size()])
		var rar: int = clampi(randi_range(min_rarity, max_rarity), 1, 4)
		var item := _create_artifact(slot_id, set_id, rar)
		artifact_bag.push_front(item)
		dropped.append(item)

	# Keep bag tidy (max 24 recent items)
	if artifact_bag.size() > 24:
		artifact_bag.resize(24)

	artifacts_changed.emit()
	return dropped


func equip_from_bag(bag_index: int) -> bool:
	if bag_index < 0 or bag_index >= artifact_bag.size():
		return false

	var item: Dictionary = artifact_bag[bag_index]
	artifact_bag.remove_at(bag_index)

	var slot_id: int = int(item["slot"])
	if equipped_artifacts[slot_id] != null:
		artifact_bag.push_front(equipped_artifacts[slot_id])

	equipped_artifacts[slot_id] = item
	_recalculate_derived()
	artifacts_changed.emit()
	return true


func equip_best_artifacts() -> void:
	for slot_id in [Slot.HELM, Slot.ARMOR, Slot.GLOVES, Slot.RING]:
		var current_score := 0
		if equipped_artifacts[slot_id] != null:
			current_score = int((equipped_artifacts[slot_id] as Dictionary).get("score", 0))

		var best_idx := -1
		var best_score := current_score
		for i in range(artifact_bag.size()):
			var candidate: Dictionary = artifact_bag[i]
			if int(candidate["slot"]) == slot_id and int(candidate["score"]) > best_score:
				best_score = int(candidate["score"])
				best_idx = i

		if best_idx >= 0:
			equip_from_bag(best_idx)


func get_derived_stats() -> Dictionary:
	if _cached_derived.is_empty():
		_recalculate_derived()
	return _cached_derived


func _create_artifact(slot_id: int, set_id: String, rarity_val: int) -> Dictionary:
	var uid := _next_uid
	_next_uid += 1

	var mult := float(rarity_val)
	var atk_pct := snappedf(randf_range(0.03, 0.055) * mult, 0.005)
	var hp_flat := roundi(randf_range(30.0, 55.0) * mult)
	var crit_pct := snappedf(randf_range(0.015, 0.032) * mult, 0.005)
	var score := roundi(atk_pct * 1200.0 + float(hp_flat) * 0.6 + crit_pct * 1500.0 + mult * 40.0)

	var set_title: String = str(SET_DEFINITIONS[set_id]["name"])
	var slot_title: String = str(SLOT_NAMES[slot_id])
	var rar_title: String = str(RARITY_NAMES[rarity_val])

	return {
		"uid": uid,
		"slot": slot_id,
		"set_id": set_id,
		"rarity": rarity_val,
		"name": "[%s] %s %s" % [rar_title, set_title, slot_title],
		"atk_pct": atk_pct,
		"hp_flat": hp_flat,
		"crit_pct": crit_pct,
		"score": score,
	}


func _recalculate_derived() -> void:
	var str_pts: int = int(stats["STR"]) - 10
	var agi_pts: int = int(stats["AGI"]) - 10
	var per_pts: int = int(stats["PER"]) - 10
	var int_pts: int = int(stats["INT"]) - 10
	var vit_pts: int = int(stats["VIT"]) - 10

	var gear_atk_pct := 0.0
	var gear_hp_flat := 0.0
	var gear_crit_pct := 0.0
	var gear_score := 0
	var set_counts: Dictionary = {}

	for slot_id in equipped_artifacts.keys():
		if equipped_artifacts[slot_id] != null:
			var item: Dictionary = equipped_artifacts[slot_id]
			gear_atk_pct += float(item["atk_pct"])
			gear_hp_flat += float(item["hp_flat"])
			gear_crit_pct += float(item["crit_pct"])
			gear_score += int(item["score"])
			var s_id: String = str(item["set_id"])
			set_counts[s_id] = int(set_counts.get(s_id, 0)) + 1

	var sm_count: int = int(set_counts.get("shadow_monarch", 0))
	var ds_count: int = int(set_counts.get("destroyer", 0))
	var ex_count: int = int(set_counts.get("executioner", 0))

	var active_set_lines: Array[String] = []
	if sm_count >= 2:
		active_set_lines.append("Shadow Monarch (2pc): +18% DMG")
	if sm_count >= 4:
		active_set_lines.append("Shadow Monarch (4pc): +35% Legion ATK & -20% CD")
	if ds_count >= 2:
		active_set_lines.append("Destroyer (2pc): +25% Break DMG")
	if ds_count >= 4:
		active_set_lines.append("Destroyer (4pc): +30% vs Broken/DefDown")
	if ex_count >= 2:
		active_set_lines.append("Executioner (2pc): +12% Crit Rate")
	if ex_count >= 4:
		active_set_lines.append("Executioner (4pc): +40% Crit DMG")

	var atk_mult := 1.0 + float(str_pts) * 0.035 + gear_atk_pct + (0.18 if sm_count >= 2 else 0.0)
	var crit_rate_bonus := float(agi_pts) * 0.012 + gear_crit_pct + (0.12 if ex_count >= 2 else 0.0)
	var crit_dmg_mult := 1.65 + float(agi_pts) * 0.025 + (0.40 if ex_count >= 4 else 0.0)
	var move_mult := 1.0 + clampf(float(agi_pts) * 0.008, 0.0, 0.25)
	var min_dmg_floor := clampf(0.88 + float(per_pts) * 0.012, 0.88, 1.0)
	var break_mult := 1.0 + float(per_pts) * 0.03 + (0.25 if ds_count >= 2 else 0.0)
	var cdr_mult := clampf(1.0 - float(int_pts) * 0.022, 0.55, 1.0)
	var legion_atk_mult := 1.0 + float(int_pts) * 0.04 + (0.35 if sm_count >= 4 else 0.0)
	var legion_cd_mult := cdr_mult * (0.80 if sm_count >= 4 else 1.0)
	var max_hp := 500.0 + float(vit_pts) * 35.0 + gear_hp_flat + float(level - 1) * 25.0
	var dmg_reduction := clampf(float(vit_pts) * 0.012, 0.0, 0.45)
	var broken_bonus := 0.30 if ds_count >= 4 else 0.0

	var total_stat_pts := str_pts + agi_pts + per_pts + int_pts + vit_pts
	var combat_power := 500 + level * 65 + total_stat_pts * 28 + gear_score + active_set_lines.size() * 95

	_cached_derived = {
		"atk_mult": atk_mult,
		"crit_rate_bonus": crit_rate_bonus,
		"crit_dmg_mult": crit_dmg_mult,
		"move_mult": move_mult,
		"min_dmg_floor": min_dmg_floor,
		"break_mult": break_mult,
		"cdr_mult": cdr_mult,
		"legion_atk_mult": legion_atk_mult,
		"legion_cd_mult": legion_cd_mult,
		"max_hp": max_hp,
		"dmg_reduction": dmg_reduction,
		"broken_bonus": broken_bonus,
		"combat_power": combat_power,
		"active_set_lines": active_set_lines,
	}
	stats_changed.emit(_cached_derived)
