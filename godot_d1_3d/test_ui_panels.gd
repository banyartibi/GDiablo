extends SceneTree

# R-5 new HUD: panel manager, character panel, keys C / I / Esc, held item on close (plan
# 2026-12-06-r5-new-hud.md, Task 8). Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const CharacterPanel = preload("res://scripts/ui/panels/character_panel.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

## Plan item 116: "where are my little demon's stats?" A Warlock's sheet has them, below his own.
func _demons(hud, mb) -> void:
	var box: Control = hud.character_panel.demon_box
	hud.model.poll()
	check("no demon on a Warrior's sheet", not box.visible)
	mb.pact = {"held_life": 9, "full_max_life": 90, "limit": 2, "bound": [4], "bindable": [], "demon_id": 0, "demon_stage": 0, "demon_hp": 15, "demon_max_hp": 20,
		"fury": 0, "demon_name": "Hellspawn", "demon_alive": true, "demon_to_hit": 51, "demon_dmg_min": 2, "demon_dmg_max": 6, "demon_armor": 6,
		"bound_ones": [{"name": "Fallen One", "hp": 3, "max_hp": 4}]}
	hud.model.poll()
	var text := _texts(box)
	check("a Warlock's has it: %s" % [text], box.visible and ["Hellspawn", "15 / 20", "2 - 6", "51%", "6", "Fallen One", "3 / 4", "1 / 2"].all(func(t): return t in text))
	mb.pact["demon_hp"] = 7
	hud.model.poll()
	check("its life goes along", "7 / 20" in _texts(box))
	mb.pact["demon_alive"] = false
	mb.pact["demon_id"] = -1
	hud.model.poll()
	check("a dead one says how it comes back", not "7 / 20" in _texts(box) and _texts(box).any(func(t): return "Bind" in t))
	mb.pact = {}
	hud.model.poll()
	check("and it is gone with the hero", not box.visible)


func _texts(box: Control) -> Array:
	return box.find_children("*", "Label", true, false).filter(func(l): return l.visible and l.get_parent().visible and l.text != "").map(func(l): return l.text)   # the tree does not run yet


class MockBridge extends RefCounted:
	var calls: Array = []
	var held := false
	var running := true
	var engine_panels := Vector2i(0, 0)
	var cursor := 1
	var info := {"name": "Aidan", "class": 0, "level": 7, "gold": 1500, "exp": 9000, "next_exp": 12000, "stat_pts": 0,
		"str_base": 40, "str_now": 45, "str_max": 250, "mag_base": 10, "mag_now": 10, "mag_max": 50,
		"dex_base": 20, "dex_now": 20, "dex_max": 60, "vit_base": 30, "vit_now": 30, "vit_max": 100,
		"dmg_min": 4, "dmg_max": 12, "to_hit": 70, "armor": 25, "res_magic": 0, "res_fire": 10, "res_lightning": 0,
		"hp": 80, "max_hp": 90, "mana": 5, "max_mana": 10}
	var hashes := PackedInt64Array([1, 2, 3, 4, 5, 6])
	var pact := {}
	func get_pact_state() -> Dictionary: return pact.duplicate(true)
	func _c(n: String, a: Array = []) -> void: calls.append([n, a])
	func called(n: String) -> Array:
		return calls.filter(func(c): return c[0] == n)
	func is_game_running() -> bool: return running
	func is_engine_ready() -> bool: return true
	func is_text_input_active() -> bool: return false
	func has_held_item() -> bool: return held
	func drop_held_item() -> void: _c("drop_held_item")
	func set_ui_panels(l: int, r: int) -> void:
		_c("set_ui_panels", [l, r])
		engine_panels = Vector2i(l, r)
	func get_ui_panels() -> Vector2i: return engine_panels
	func get_hud_state_hashes() -> PackedInt64Array: return hashes
	func get_character_info() -> Dictionary: return info.duplicate()
	func add_attribute_point(i: int) -> void: _c("add_attribute_point", [i])
	func get_player_backpack() -> Array:
		_c("get_player_backpack")
		return []
	func get_player_equipment() -> Array: return []
	func get_player_gold() -> int: return 1500
	func get_cursor_id() -> int: return cursor
	func get_player_hp() -> int: return 80
	func get_player_max_hp() -> int: return 90
	func get_player_mana() -> int: return 5
	func get_player_max_mana() -> int: return 10
	func get_last_action_seq() -> int: return 1
	func get_inventory_version() -> int: return 1

func _key(hud, kc: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = kc
	hud._handle_key(ev)

func _last_panels(mb) -> Array:
	var c: Array = mb.called("set_ui_panels")
	return c[c.size() - 1][1] if not c.is_empty() else []

func _initialize() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var mb := MockBridge.new()
	hud.set_bridge(mb)
	hud.model.poll()

	check("manager constants", PanelManager.LEFT_CHARACTER == 1 and PanelManager.LEFT_QUESTS == 2 and PanelManager.LEFT_SPELLBOOK == 3 and PanelManager.LEFT_STASH == 4 and PanelManager.RIGHT_INVENTORY == 1)
	check("panels start closed", not hud.character_panel.visible and not hud.inventory_panel.visible)

	_key(hud, KEY_C)
	_key(hud, KEY_I)
	check("C then I opens both", _last_panels(mb) == [1, 1] and hud.character_panel.visible and hud.inventory_panel.visible)
	hud.model.poll()
	check("engine echo keeps both open", hud.panels.left == 1 and hud.panels.right == 1)
	_key(hud, KEY_C)
	check("C twice closes left only", _last_panels(mb) == [0, 1] and not hud.character_panel.visible and hud.inventory_panel.visible)
	_key(hud, KEY_C)
	mb.calls.clear()
	_key(hud, KEY_ESCAPE)
	check("Esc closes all", _last_panels(mb) == [0, 0] and not hud.character_panel.visible and not hud.inventory_panel.visible)
	mb.calls.clear()
	_key(hud, KEY_ESCAPE)
	check("Esc with nothing open pushes nothing", mb.called("set_ui_panels").is_empty())

	# stale engine state right after a push must not undo the local change
	mb.calls.clear()
	_key(hud, KEY_I)
	mb.engine_panels = Vector2i(0, 0)   # the engine has not drained the action yet
	hud.model.poll()
	check("stale engine state ignored while the push is pending", hud.panels.right == 1 and hud.inventory_panel.visible)
	mb.engine_panels = Vector2i(0, 1)
	hud.model.poll()
	# the engine closing the inventory itself (e.g. a level change) is adopted
	mb.engine_panels = Vector2i(0, 0)
	hud.model.poll()
	check("engine-side close is adopted", hud.panels.right == 0 and not hud.inventory_panel.visible)

	# Review Focus 1: closing the inventory with a held item
	_key(hud, KEY_I)
	mb.engine_panels = Vector2i(0, 1)
	hud.model.poll()
	mb.held = true
	mb.calls.clear()
	var applies: int = hud.inventory_panel.apply_count
	_key(hud, KEY_I)
	check("closing inventory with held item calls set_ui_panels once", mb.called("set_ui_panels").size() == 1 and _last_panels(mb) == [0, 0])
	check("no drop_held_item from GDScript (the engine drops it)", mb.called("drop_held_item").is_empty())
	check("inventory apply not called by the close", hud.inventory_panel.apply_count == applies)
	mb.held = false

	# targeting cursor (identify scroll) opens the inventory
	mb.cursor = 2
	hud._process(0.016)
	check("targeting cursor opens the inventory", hud.panels.right == 1)
	mb.cursor = 1

	# character panel follows the model
	var cp = hud.character_panel
	_key(hud, KEY_C)
	hud.model.poll()
	check("character panel shows level and class", cp.class_label.text.contains("7") and cp.class_label.text.contains("Warrior"))
	check("strength now/base", cp.stat_labels[0].text == "45 (40)")
	check("plus buttons hidden without stat points", not cp.plus_buttons[0].visible)
	mb.info["stat_pts"] = 2
	mb.hashes[2] = 99
	hud.model.poll()
	check("character plus buttons follow stat points", cp.plus_buttons[0].visible and cp.plus_buttons[3].visible)
	mb.calls.clear()
	cp.plus_buttons[1].pressed.emit()
	check("plus button adds the attribute point", mb.called("add_attribute_point") == [["add_attribute_point", [1]]])
	mb.info["mag_base"] = 50
	mb.hashes[2] = 100
	hud.model.poll()
	check("plus hidden at the stat maximum", not cp.plus_buttons[1].visible)

	_demons(hud, mb)

	# level-up button opens the character sheet (closed first)
	_key(hud, KEY_C)
	hud.bar.level_up_pressed.emit()
	check("level-up button opens the character panel", hud.panels.left == 1)

	# leaving the game (main menu) hides the panels; coming back with the same engine state shows them again
	mb.engine_panels = Vector2i(hud.panels.left, hud.panels.right)
	hud.model.poll()
	var was_left: int = hud.panels.left
	mb.running = false
	hud._process(0.016)
	check("panels hidden while not in game", not hud.character_panel.visible)
	mb.running = true
	hud._process(0.016)
	check("panels re-shown on return when the engine kept them", was_left == 1 and hud.character_panel.visible)

	hud.queue_free()
	print("test_ui_panels: %d failure(s)" % failures)
	# A pause has no menu of its own; without a word on the screen the game looked frozen (final review of plan item 90)
	var sign: Label = hud.pause_label
	check("no pause sign while the game runs", not sign.visible)
	for c in [["a pause", [], false, true], ["the game menu", [{"text": "Save Game"}], false, false], ["the hero's death", [], true, false]]:
		hud.model.modal_changed.emit(hud.model.MODAL_ROUTE_ROW_MENU, {"mtype": 1, "items": c[1], "dead": c[2]})
		check("%s: sign %s" % [c[0], "on" if c[3] else "off"], sign.visible == c[3])
	hud.model.modal_changed.emit(hud.model.MODAL_ROUTE_ROW_MENU, {"mtype": 1, "items": [], "dead": false})
	hud.model.modal_changed.emit(hud.model.MODAL_ROUTE_NONE, {})
	check("it goes with the pause", not sign.visible and sign.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	quit(1 if failures > 0 else 0)
