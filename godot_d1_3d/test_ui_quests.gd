extends SceneTree

# R-5 new HUD: quest log side panel (left 2), keys J and L (plan 2026-12-06-r5-new-hud.md, Task 10). Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class MockBridge extends RefCounted:
	var calls: Array = []
	var engine_panels := Vector2i(0, 0)
	var hashes := PackedInt64Array([1, 2, 3, 4, 5, 6])
	func _c(n: String, a: Array = []) -> void: calls.append([n, a])
	func called(n: String) -> Array:
		return calls.filter(func(c): return c[0] == n)
	func is_game_running() -> bool: return true
	func is_engine_ready() -> bool: return true
	func is_text_input_active() -> bool: return false
	func set_ui_panels(l: int, r: int) -> void:
		_c("set_ui_panels", [l, r])
		engine_panels = Vector2i(l, r)
	func get_ui_panels() -> Vector2i: return engine_panels
	func get_hud_state_hashes() -> PackedInt64Array: return hashes
	func get_last_action_seq() -> int: return 1
	func get_inventory_version() -> int: return 1
	func get_quests_info() -> Array:
		_c("get_quests_info")
		return [
			{"id": 6, "idx": 6, "name": "The Butcher", "level": 2, "state": 2, "is_finished": false},
			{"id": 12, "idx": 12, "name": "King Leoric's Curse", "level": 3, "state": 2, "is_finished": false},
			{"id": 13, "idx": 13, "name": "Poisoned Water Supply", "level": 2, "state": 3, "is_finished": true},
		]
	func select_quest(i: int) -> void: _c("select_quest", [i])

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
	var ql = hud.quest_panel

	check("quest log hidden and not fetched at start", not ql.visible and mb.called("get_quests_info").is_empty())
	_key(hud, KEY_J)
	check("J opens the quest log left", _last_panels(mb) == [2, 0] and ql.visible)
	hud.model.poll()
	check("fetched once when shown", mb.called("get_quests_info").size() == 1)
	check("three rows shown", ql.rows[0].visible and ql.rows[2].visible and not ql.rows[3].visible)
	check("row title and level", ql.titles[0].text.contains("The Butcher") and ql.subs[0].text.contains("Level 2"))
	check("lore description shown", ql.descs[0].text.contains("slaughterhouse"))
	check("finished quest dimmed", ql.rows[2].modulate.a < 0.9 and ql.statuses[2].text == "Completed")
	check("active quest not dimmed", ql.rows[0].modulate.a > 0.99 and ql.statuses[0].text == "Active")
	hud.model.poll()
	check("no refetch while hash unchanged", mb.called("get_quests_info").size() == 1)
	ql.rows[1].pressed.emit()
	check("click selects quest by idx", mb.called("select_quest") == [["select_quest", [12]]])
	_key(hud, KEY_L)
	check("L toggles it closed", _last_panels(mb) == [0, 0] and not ql.visible)
	_key(hud, KEY_L)
	check("L opens it too", _last_panels(mb) == [2, 0] and ql.visible)
	_key(hud, KEY_J)
	check("J closes", _last_panels(mb) == [0, 0])

	hud.queue_free()
	print("test_ui_quests: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
