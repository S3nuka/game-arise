extends Node
## Registers clean, readable default keybindings at startup so controls work
## out of the box across every machine without fragile binary serialized blobs.


func _ready() -> void:
	_register_key_action("move_forward", [KEY_W, KEY_UP])
	_register_key_action("move_back", [KEY_S, KEY_DOWN])
	_register_key_action("move_left", [KEY_A, KEY_LEFT])
	_register_key_action("move_right", [KEY_D, KEY_RIGHT])
	_register_key_action("sprint", [KEY_SHIFT])
	_register_key_action("jump", [KEY_SPACE])
	_register_key_action("cycle_graphics", [KEY_F4])
	_register_key_action("toggle_cursor", [KEY_ESCAPE])

	# Lock-on supports both Tab and Middle Mouse Click
	_register_key_action("lock_on", [KEY_TAB])
	_add_mouse_button("lock_on", MOUSE_BUTTON_MIDDLE)

	# Light melee combo supports both Left-Click and J (handy on laptop trackpads)
	_register_key_action("attack_light", [KEY_J])
	_add_mouse_button("attack_light", MOUSE_BUTTON_LEFT)

	# Dash / Extreme Evasion supports both Right-Click and K
	_register_key_action("dash", [KEY_K])
	_add_mouse_button("dash", MOUSE_BUTTON_RIGHT)

	# Conditional QTE counter skill (Shadow Step)
	_register_key_action("qte_skill", [KEY_Q])

	# Milestone 4: Dual-Weapon Swap & Cooldown Skills
	_register_key_action("weapon_swap", [KEY_F, KEY_3])
	_add_mouse_button("weapon_swap", MOUSE_BUTTON_WHEEL_UP)
	_add_mouse_button("weapon_swap", MOUSE_BUTTON_WHEEL_DOWN)

	_register_key_action("weapon_skill", [KEY_E, KEY_1])
	_register_key_action("active_skill", [KEY_R, KEY_2])

	# Milestone 5: Shade Extraction, Army Summon & Off-Field Support Assists
	_register_key_action("extract_shade", [KEY_G])
	_register_key_action("summon_legion", [KEY_T])
	_register_key_action("support_1", [KEY_C, KEY_4])
	_register_key_action("support_2", [KEY_V, KEY_5])

	# Milestone 6: "The System" RPG Window (Stats, Artifacts & E-to-S Rank Gates)
	_register_key_action("toggle_system_menu", [KEY_P, KEY_H, KEY_I])


func _register_key_action(action_name: String, keys: Array[Key]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key_code in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key_code
		InputMap.action_add_event(action_name, ev)


func _add_mouse_button(action_name: String, button: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action_name, ev)
