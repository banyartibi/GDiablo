extends SceneTree

# Plan item 33: the Remake main menu and hero screens (scenes/menu/main_menu.gd, scenes/menu/remake/), engine-free
# with a mock bridge: entries and flows, language from the bridge (English by default), the hero list (class
# filter, play / delete / back), hero creation (class filter, name check, create), the 3D backdrop (classes shown,
# focus), and the settings dialog keeping its Visuals row.

const Backdrop = preload("res://scenes/menu/remake/remake_menu_backdrop.gd")
const CreateScreen = preload("res://scenes/menu/remake/remake_character_create.gd")

var _failed := false


class MockBridge extends Node:
	var lang := "en"
	var hellfire := true
	var calls: Array[String] = []
	var deleted: Array[int] = []
	var created: Array = []
	var heroes := [
		{"name": "Aldric", "class_id": 0, "level": 24, "strength": 112, "magic": 15, "dexterity": 60, "vitality": 85, "save_num": 4, "has_saved": true, "saved_difficulty": 0, "open_difficulty": 1},
		{"name": "Brann", "class_id": 5, "level": 9, "strength": 70, "magic": 0, "dexterity": 30, "vitality": 55, "save_num": 7, "has_saved": false, "saved_difficulty": -1, "open_difficulty": 2},
		{"name": "Vesna", "class_id": 1, "level": 17, "strength": 41, "magic": 35, "dexterity": 98, "vitality": 40, "save_num": 2, "has_saved": false, "saved_difficulty": -1, "open_difficulty": 0},
	]
	func is_hellfire() -> bool: return hellfire
	func get_language_code() -> String: return lang
	var extra := {8: true, 9: true, 10: true}      # the engine's switches for the Bard, the Barbarian and the Warlock, by entry id
	func is_class_allowed(c: int) -> bool: return c < 3 or (c == 6 and extra[10]) or (c < 6 and hellfire and (c == 3 or extra[c + 4]))
	func get_settings_categories() -> Array: return [{"id": 3, "name": "Gameplay", "description": ""}]
	func get_settings_entries(_cat: int) -> Array:
		return [{"id": 6, "key": "Run in Town", "name": "Run in Town", "type": 0, "bool_val": false},
			{"id": 8, "key": "Test Bard", "name": "Bárd osztály" if lang == "hu" else "Test Bard", "type": 0, "bool_val": extra[8]},
			{"id": 9, "key": "Test Barbarian", "name": "Barbár osztály" if lang == "hu" else "Test Barbarian", "type": 0, "bool_val": extra[9]},
			{"id": 10, "key": "Warlock Class", "name": "Boszorkánymester osztály" if lang == "hu" else "Warlock class", "type": 0, "bool_val": extra[10]}]
	func set_setting_bool(cat: int, entry: int, on: bool) -> void:
		if cat == 3 and extra.has(entry):
			extra[entry] = on
	var mode := 2                 # 2: the engine waits in the hero choice, 0: a game or a film
	func get_menu_mode() -> int: return mode
	func get_hero_list() -> Array: return heroes.duplicate(true)
	func get_class_base_stats(c: int) -> Dictionary: return {"strength": 10 + c, "magic": 20 + c, "dexterity": 30 + c, "vitality": 40 + c}
	func get_random_hero_name(c: int) -> String: return "Name%d" % c
	func create_hero(n: String, c: int) -> bool:
		created.append([n, c])
		return true
	var taken := []
	func read_hero_file(s: int) -> PackedByteArray: return ("hero %d" % s).to_utf8_buffer()
	func look_at_hero_file(b: PackedByteArray) -> Dictionary:
		return {"problem": "" if not b.is_empty() else "no_hero", "name": "Brann", "level": 12, "class_id": 5}
	func take_hero_file(over: int) -> int:
		taken.append(over)
		heroes.append({"name": "Brann", "class_id": 5, "level": 12, "save_num": 11})
		return 11 if over < 0 else over
	func delete_hero(s: int) -> bool:
		deleted.append(s)
		return true
	func menu_select_single_player() -> void: calls.append("single")
	func menu_select_multiplayer() -> void: calls.append("multi")
	func cancel_hero_select() -> void: calls.append("cancel")


func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true


# Plan item 143: a hero out as a file and in again; what happens to the file is test_hero_files.gd's.
func _test_hero_files(sel, bridge) -> void:
	var path := OS.get_cache_dir().path_join("d1de_menu_hero_%d.hsv" % OS.get_process_id())
	var asked := []
	sel.files.choose = func(save: bool, _title: String, file: String, done: Callable) -> int:
		asked.append([save, file])
		done.call(true, PackedStringArray([path]), 0)
		return OK
	sel.select_hero(1)
	sel.export_button.pressed.emit()
	await process_frame
	await process_frame
	_check(asked == [[true, "Brann_9.hsv"]] and FileAccess.get_file_as_string(path) == "hero 7", "Export writes the chosen hero; got %s" % [asked])
	_check(sel.note_dialog.visible and sel.note_dialog.dialog_text.contains("Brann"), "and says so: %s" % sel.note_dialog.dialog_text)
	sel.note_dialog.hide()
	sel.import_button.pressed.emit()
	await process_frame
	await process_frame
	_check(sel.twin_dialog.visible and bridge.taken.is_empty() and sel.twin_dialog.dialog_text.contains("12"), "Import asks when there is one like him: %s" % sel.twin_dialog.dialog_text)
	sel.twin_dialog.hide()
	_check(bridge.taken.is_empty() and sel.hero_list.size() == 3, "closed: nothing happens")
	sel.import_button.pressed.emit()
	await process_frame
	await process_frame
	sel.twin_dialog.custom_action.emit("both")
	await process_frame
	_check(bridge.taken == [-1] and not sel.twin_dialog.visible, "Keep Both: a place of his own; got %s" % [bridge.taken])
	_check(sel.hero_list.size() == 4 and sel.hero_list[sel.selected_index]["save_num"] == 11, "he is in the list, and chosen")
	sel.note_dialog.hide()
	bridge.heroes.pop_back()
	sel.import_button.pressed.emit()
	await process_frame
	await process_frame
	sel.twin_dialog.confirmed.emit()
	await process_frame
	_check(bridge.taken == [-1, 7], "Replace: in his place; got %s" % [bridge.taken])
	sel.note_dialog.hide()
	sel.set_heroes([])
	_check(sel.export_button.disabled and not sel.import_button.disabled, "with no hero there is only Import")
	DirAccess.remove_absolute(path)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail(msg)


# --- the Bard, the Barbarian and the Warlock are switched in the settings (owner 2026-12-23), first in their list and by a clear name
func _test_extra_classes(menu, bridge) -> void:
	var dialog = menu.settings_dialog
	bridge.lang = "en"
	menu.btn_settings.pressed.emit()
	dialog.set_bridge(bridge)
	await process_frame
	var names := func() -> Array: return dialog.entries_vbox.get_children().map(func(row): return row.find_children("*", "Label", true, false)[0].text)
	_check(names.call() == ["Bard class", "Barbarian class", "Warlock class", "Run in Town"], "the three classes come first; got %s" % [names.call()])
	var switch_of := func(i: int) -> CheckBox: return dialog.entries_vbox.get_child(i).find_children("*", "CheckBox", true, false)[0]
	_check(switch_of.call(1).button_pressed, "the Barbarian is on")
	switch_of.call(1).button_pressed = false
	dialog._on_close_pressed()
	_check(menu.character_create.available_classes == [0, 1, 2, 3, 4, 6], "switched off: no new Barbarian; got %s" % [menu.character_create.available_classes])
	switch_of.call(0).button_pressed = false
	dialog._on_close_pressed()
	_check(menu.character_create.available_classes == [0, 1, 2, 3, 6], "nor a Bard")
	switch_of.call(2).button_pressed = false
	dialog._on_close_pressed()
	_check(menu.character_create.available_classes == [0, 1, 2, 3], "nor a Warlock")
	for i in 3:
		switch_of.call(i).button_pressed = true
	dialog._on_close_pressed()
	_check(menu.character_create.available_classes == [0, 1, 2, 3, 4, 5, 6], "switched on: all seven")
	bridge.lang = "hu"
	dialog.set_bridge(bridge)
	await process_frame
	_check(names.call().slice(0, 3) == ["Bárd osztály", "Barbár osztály", "Boszorkánymester osztály"], "in Hungarian the game's own words; got %s" % [names.call()])
	bridge.lang = "en"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bridge := MockBridge.new()
	root.add_child(bridge)
	var menu = load("res://scenes/menu/main_menu.tscn").instantiate()
	root.add_child(menu)
	await process_frame

	# --- defaults before a bridge: English
	_check(menu.btn_single_player.text == "SINGLE PLAYER", "English is the default (got %s)" % menu.btn_single_player.text)
	menu.set_bridge(bridge)
	var entries: Array = menu.menu_entries()
	_check(entries.size() == 5, "five main-menu entries")
	var texts := []
	for b in entries:
		texts.append(b.text)
	_check(texts == ["SINGLE PLAYER", "MULTIPLAYER", "SETTINGS", "CREDITS", "EXIT"], "English entries, got %s" % str(texts))
	_check(menu.subtitle_label.text.begins_with("HELLFIRE"), "Hellfire subtitle")
	_check(menu.character_select.diff_buttons[1].text == "Nightmare", "difficulty in English")
	_check(menu.backdrop.focused == -1, "no hero in focus on the main menu")

	# --- the language follows the bridge (the game's Language option)
	bridge.lang = "hu"
	menu._on_settings_saved()
	_check(menu.btn_settings.text == "BEÁLLÍTÁSOK", "Hungarian when the game language is Hungarian")
	_check(menu.character_select.diff_buttons[1].text == "Rémálom", "hero select follows the language")
	bridge.lang = "de"
	menu._on_settings_saved()
	_check(menu.btn_settings.text == "EINSTELLUNGEN" and menu.character_select.diff_buttons[1].text == "Alptraum", "and German; got %s" % menu.btn_settings.text)
	bridge.lang = "xx"
	menu._on_settings_saved()
	_check(menu.btn_settings.text == "SETTINGS", "one we have no texts in falls back to English")

	# --- single player -> hero select
	menu.btn_single_player.pressed.emit()
	_check(bridge.calls == ["single"], "single player calls the bridge")
	_check(menu.current_state == menu.MenuState.CHARACTER_SELECT, "hero select shown")
	_check(menu.character_select.visible and not menu.main_buttons_panel.visible, "only the hero select is visible")
	var sel = menu.character_select
	_check(sel.hero_list.size() == 3, "three heroes listed")
	_check(sel.selected_index == 0 and sel.caption_name.text == "Aldric", "first hero selected")
	_check(menu.backdrop.focused == 0, "the Warrior steps forward")
	sel.select_hero(1)
	_check(menu.backdrop.focused == 5, "the Barbarian steps forward")
	_check(sel.stat_values[0].text == "70", "attributes of the selected hero")

	var got := []
	sel.play_requested.connect(func(s: int, d: int, l: bool) -> void: got.append([s, d, l]))
	sel._set_difficulty(2)
	sel._on_play_pressed()
	_check(got.size() == 1 and got[0] == [7, 2, false], "play sends save, difficulty, load flag; got %s" % str(got))

	# --- the difficulties open one after the other, and a hero with a game goes on with it (plan item 153)
	got.clear()
	menu.show()
	_check(sel.play_button.text == "PLAY" and sel.difficulty_title.text == "DIFFICULTY", "a hero without a game chooses and plays")
	sel.select_hero(2)
	_check(sel.selected_difficulty == 0, "the next hero does not keep Hell")
	sel.diff_buttons[1].pressed.emit()
	_check(sel.selected_difficulty == 0 and sel.diff_buttons[0].button_pressed and not sel.diff_buttons[1].button_pressed, "Nightmare is closed to a new hero")
	_check(sel.note_dialog.visible and sel.note_dialog.dialog_text == "Defeat Diablo on Normal first.", "and it says why: %s" % sel.note_dialog.dialog_text)
	sel.note_dialog.hide()
	sel.diff_buttons[2].pressed.emit()
	_check(sel.note_dialog.dialog_text == "Defeat Diablo on Nightmare first.", "for Hell it is Nightmare")
	sel.note_dialog.hide()
	sel.select_hero(0)
	_check(sel.play_button.text == "Continue: Normal" and sel.difficulty_title.text == "NEW ROUND", "a hero with a game goes on; got %s" % sel.play_button.text)
	_check(not sel.round_dialog.visible and sel.diff_buttons[0].button_pressed, "his difficulty is lit")
	sel._on_play_pressed()
	_check(got == [[4, 0, true]], "that loads his game; got %s" % str(got))
	menu.show()
	sel.select_hero(2)
	sel._on_play_pressed()
	bridge.mode = 0
	await process_frame
	await process_frame
	bridge.heroes[2]["open_difficulty"] = 1
	bridge.mode = 2
	await process_frame
	await process_frame
	_check(sel.selected_index == 2 and sel.hero_list[2]["open_difficulty"] == 1, "after a game the heroes are read again, and he who played stays chosen")
	bridge.heroes[2]["open_difficulty"] = 0
	await sel.refresh_hero_list(4)
	got.clear()
	menu.show()
	sel.diff_buttons[1].pressed.emit()
	_check(sel.round_dialog.visible and sel.round_dialog.dialog_text.contains("Aldric") and sel.round_dialog.dialog_text.contains("Nightmare") and got.is_empty(), "a new round asks first: %s" % sel.round_dialog.dialog_text)
	_check(sel.diff_buttons[0].button_pressed and not sel.diff_buttons[1].button_pressed, "until then nothing is chosen")
	sel.round_dialog.confirmed.emit()
	sel.round_dialog.hide()
	_check(got == [[4, 1, false]], "then he starts there anew; got %s" % str(got))
	sel.select_hero(1)

	sel._on_delete_confirmed()
	_check(bridge.deleted == [7], "delete deletes the selected save")

	# --- Hellfire classes hidden when not allowed
	bridge.hellfire = false
	sel.refresh_hero_list()
	_check(sel.hero_list.size() == 2, "Barbarian save hidden without Hellfire")
	menu.backdrop.set_available_classes(menu._available_classes())
	_check(not menu.backdrop.heroes[5].visible and menu.backdrop.heroes[2].visible and menu.backdrop.heroes[6].visible, "only allowed classes at the fire")
	menu.backdrop.set_hero_class(4)
	_check(menu.backdrop.focused == -1, "a hidden class cannot take the focus")
	bridge.hellfire = true

	# --- new hero
	sel.create_hero_requested.emit()
	_check(menu.current_state == menu.MenuState.CHARACTER_CREATE, "hero create shown")
	var cr = menu.character_create
	_check(cr.class_grid.get_child_count() == 7, "seven classes with Hellfire")
	cr.select_class(2)
	_check(menu.backdrop.focused == 2, "the picked class steps forward")
	_check(cr.name_input.text == "Name2", "a generated name per class")
	_check(cr.stat_values[1].text == "22", "the class's starting attributes")
	cr.select_class(3)
	_check(cr.name_input.text == "Name3", "a generated name follows the class")
	cr.name_input.text = "Typed"
	cr.select_class(1)
	_check(cr.name_input.text == "Typed", "a typed name is kept")
	cr.name_input.text = "   "
	cr._on_create_pressed()
	_check(bridge.created.is_empty() and cr.error_label.text != "", "an empty name is refused")
	_check(CreateScreen.validate_name("ABCDEFGHIJKLMNOP") != "", "16 characters are too long")
	_check(CreateScreen.validate_name("ABCDEFGHIJKLMNO") == "", "15 characters are fine")
	cr.name_input.text = "Ilsa"
	cr._on_create_pressed()
	_check(bridge.created == [["Ilsa", 1]], "create sends name and class; got %s" % str(bridge.created))
	_check(menu.current_state == menu.MenuState.CHARACTER_SELECT, "back to hero select after creating")

	# --- back to the main menu
	sel.back_requested.emit()
	_check(bridge.calls.has("cancel"), "back cancels the engine's hero select")
	_check(menu.current_state == menu.MenuState.MAIN_MENU and menu.main_buttons_panel.visible, "main menu again")
	_check(menu.backdrop.focused == -1, "focus cleared on the main menu")

	# --- multiplayer goes to hero select too
	menu.btn_multiplayer.pressed.emit()
	_check(bridge.calls.has("multi") and menu.current_state == menu.MenuState.CHARACTER_SELECT, "multiplayer -> hero select")
	menu.show()                # Play has hidden it
	await _test_hero_files(sel, bridge)

	# --- settings: the options dialog with its Definitive Edition Visuals row
	menu._apply_state(menu.MenuState.MAIN_MENU)
	menu.btn_settings.pressed.emit()
	_check(menu.settings_dialog.visible, "settings opens the options dialog")
	_check(menu.settings_dialog.has_method("_add_visuals_row"), "the options dialog keeps the Visuals row")
	menu.settings_dialog._add_visuals_row()
	_check(menu.settings_dialog.find_child("VisualsOption", true, false) != null, "Visuals row builds under the menu theme")
	menu.settings_dialog.hide()
	await _test_extra_classes(menu, bridge)

	# --- credits
	_check(menu.credits_text().contains("DevilutionX"), "credits text")

	# --- the line at the bottom left: which GDiablo this is, on which Godot
	var number := str(ProjectSettings.get_setting("application/config/version", ""))
	var engine := Engine.get_version_info()
	# Three numbers for a public version, a fourth (internal) one while the build is internal-only.
	_check(RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+(\\.\\d+)?$").search(number) != null, "the game knows its version; got '%s'" % number)
	_check(menu.footer_label.text == "GDiablo %s | Godot %d.%d" % [number, engine.major, engine.minor], "the footer says it; got '%s'" % menu.footer_label.text)

	# --- backdrop: hidden menu = no rendering
	menu.visible = false
	await process_frame
	_check(menu.backdrop.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "no backdrop rendering in game")
	menu.visible = true
	await process_frame
	_check(menu.backdrop.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "backdrop renders on the menu")

	# --- the ring: every class on the far side of the fire, apart from each other
	for c in 7:
		var p: Vector3 = Backdrop.ring_place(c)
		_check((p - Backdrop.FIRE).dot(Backdrop.TOWARD_CAMERA) < -1.0, "class %d stands behind the fire" % c)
		if c > 0:
			_check(p.distance_to(Backdrop.ring_place(c - 1)) > 0.9, "classes %d and %d do not overlap" % [c - 1, c])

	menu.queue_free()
	bridge.queue_free()
	await process_frame
	if _failed:
		quit(1)
		return
	print("ALL PASS: test_remake_menu")
	quit(0)
