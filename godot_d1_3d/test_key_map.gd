extends SceneTree

# Engine-free. The player's own keys (plan item 116, scripts/platform/key_map.gd): one list for the HUD, the letters on its
# slots and the Keymapping page of the settings, where nothing could be changed before.

const KeyMap = preload("res://scripts/platform/key_map.gd")
const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const Dialog = preload("res://scenes/menu/settings_dialog.tscn")
const SAVED := "user://test_key_map.cfg"

var _fails := 0


class Bridge extends Node:
	var calls: Array = []
	var modal := false
	func is_game_running() -> bool: return true
	func is_text_input_active() -> bool: return false
	func is_modal_active() -> bool: return modal
	func use_smart_potion(kind: int) -> void: calls.append(["potion", kind])
	func quick_cast_hotkey(slot: int) -> void: calls.append(["cast", slot])
	func set_ui_panels(l: int, r: int) -> void: calls.append(["panels", l, r])
	func run_key_action(key: String, pressed: bool) -> bool: calls.append([key, pressed]); return true
	func set_host_keys(on: bool) -> void: calls.append(["host keys", on])
	func get_language_code() -> String: return "en"
	func get_settings_categories() -> Array:
		return [{"id": 0, "key": "Keymapping", "name": "Tastenbelegung", "description": ""}]
	func get_settings_entries(_c: int) -> Array:
		return [{"id": 0, "key": "Inventory", "name": "Inventory", "type": 2, "value_str": "I"}]
	func take() -> Array:
		var out := calls
		calls = []
		return out


func check(what: String, ok: bool) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _event(kc: int, pressed := true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = kc
	ev.pressed = pressed
	return ev


func _initialize() -> void:
	KeyMap.path = SAVED
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVED))
	KeyMap.load_keys()
	_list()
	await _hud()
	await _page()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVED))
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _list() -> void:
	var seen := {}
	var twice := []
	for row in KeyMap.ACTIONS:
		for k in row[1]:
			if seen.has(k):
				twice.append(row[0])
			seen[k] = true
	check("no key does two things from the start %s" % [twice], twice.is_empty())
	check("I opens the bag", KeyMap.action_for(_event(KEY_I)) == "inventory" and KeyMap.short("inventory") == "I")
	check("J and L both open the quests", KeyMap.text("quests") == "J / L")
	check("a new key takes the old one's place", KeyMap.set_key("inventory", KEY_K) == "" and KeyMap.action_for(_event(KEY_K)) == "inventory"
		and KeyMap.action_for(_event(KEY_I)) == "")
	check("a key taken from another says whose it was", KeyMap.set_key("character", KEY_K) == "inventory" and KeyMap.text("inventory") == "")
	check("Esc, Enter, Shift and Ctrl cannot be given away", [KEY_ESCAPE, KEY_ENTER, KEY_SHIFT, KEY_CTRL].all(func(k):
		KeyMap.set_key("inventory", k)
		return KeyMap.text("inventory") == ""))
	KeyMap.load_keys()
	check("the choice is there after a restart", KeyMap.text("character") == "K" and KeyMap.text("inventory") == "" and KeyMap.text("spellbook") == "B")
	KeyMap.reset()
	KeyMap.load_keys()
	check("and all are back after a reset", KeyMap.text("character") == "C" and KeyMap.text("inventory") == "I")


	for pair in [[KEY_KP_7, "N7"], [KEY_PAGEDOWN, "PDn"], [KEY_F12, "F12"], [KEY_Q, "Q"]]:
		KeyMap.set_key("potion_life", pair[0])
		check("on a small plate: %s" % KeyMap.on_plate("potion_life"), KeyMap.on_plate("potion_life") == pair[1])
	KeyMap.reset()


func _hud() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var b := Bridge.new()
	root.add_child(b)
	hud.set_bridge(b)
	await process_frame
	check("the engine's own key list rests under the HUD", ["host keys", true] in b.take())
	KeyMap.set_key("potion_life", KEY_X)
	KeyMap.set_key("inventory", KEY_Q)
	hud._handle_key(_event(KEY_X))
	check("the new key drinks", b.take() == [["potion", 0]])
	hud._handle_key(_event(KEY_Q))
	check("the old one does what it was given", b.take() == [["panels", 0, 1]])
	hud._handle_key(_event(KEY_I))
	check("a key without a job does nothing", b.take().is_empty())
	hud._process(0.0)
	check("the slot shows the new key", hud.bar.places[&"potion_life"].key_label.text == "X" and "[X]" in _tip(hud, &"potion_life"))
	hud._handle_key(_event(KEY_TAB))
	hud._handle_key(_event(KEY_TAB, false))
	check("the map is asked of the engine by name", b.take() == [["Toggle Automap", true], ["Toggle Automap", false]])
	hud._handle_key(_event(KEY_ALT))
	hud._handle_key(_event(KEY_ALT))
	hud._handle_key(_event(KEY_ALT, false))
	check("the names stay as long as Alt is held", b.take() == [["Item Highlighting", true], ["Item Highlighting", false]])
	hud._handle_key(_event(KEY_ALT))
	hud.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check("and go when the window loses the keyboard", b.take() == [["Item Highlighting", true], ["Item Highlighting", false]])
	check("G is left to the view", not hud._handle_key(_event(KEY_G)))
	hud.panels.toggle_right(1)
	b.take()
	check("Space closes the panels and what the engine shows", hud._handle_key(_event(KEY_SPACE)) and not hud.panels.any_open()
		and ["Hide Info Screens", true] in b.take())
	b.modal = true
	check("but belongs to a dialog that is open", not hud._handle_key(_event(KEY_SPACE)))
	KeyMap.reset()
	hud.queue_free()
	b.queue_free()
	await process_frame


func _tip(hud, slot: StringName) -> String:
	hud.bar.apply_quick({}, {})
	return hud.bar.places[slot].tooltip_text


func _page() -> void:
	var b := Bridge.new()
	root.add_child(b)
	var dlg = Dialog.instantiate()
	root.add_child(dlg)
	dlg.set_bridge(b)
	await process_frame
	var button := dlg.find_child("Key_inventory", true, false) as Button
	check("the page lists the game's own keys, in any language", button != null and button.text == "I")
	check("and all of them", KeyMap.ACTIONS.all(func(row): return dlg.find_child("Key_" + row[0], true, false) != null))
	if button == null:
		return
	button.pressed.emit()
	check("a press asks for the key", button.text != "I")
	dlg._input(_event(KEY_K))
	check("the next key is the new one", button.text == "K" and KeyMap.text("inventory") == "K")
	button.pressed.emit()
	dlg._input(_event(KEY_ESCAPE))
	check("Esc leaves it as it was", button.text == "K")
	button.pressed.emit()
	dlg._input(_event(KEY_SHIFT))
	check("Shift is refused", KeyMap.text("inventory") == "K")
	dlg._input(_event(KEY_C))
	check("a key taken from another is seen there too", button.text == "C"
		and (dlg.find_child("Key_character", true, false) as Button).text == "-" and "C" in dlg.status_label.text)
	button.pressed.emit()
	dlg._input(_event(KEY_DELETE))
	check("Delete leaves it without a key", button.text == "-")
	(dlg.find_child("KeysReset", true, false) as Button).pressed.emit()
	check("one button puts all back", button.text == "I" and KeyMap.text("character") == "C")
	button.pressed.emit()
	dlg.hide()
	check("a closed window waits for nothing", not dlg._takes_key())
	dlg.queue_free()
	b.queue_free()
	await process_frame
