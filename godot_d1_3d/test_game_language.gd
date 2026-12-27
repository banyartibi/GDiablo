extends SceneTree

# The language of what this project writes itself (plan item 116). Owner, 2026-12-27: with English chosen there were Hungarian
# parts, with Hungarian English ones. Everything shown has a Hungarian, and the language is the game's, never the system's.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Texts = preload("res://scripts/ui/hungarian_texts.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const Tooltip = preload("res://scripts/ui/components/ui_item_tooltip.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")
const QuestPanel = preload("res://scripts/ui/panels/quest_panel.gd")
const CharacterPanel = preload("res://scripts/ui/panels/character_panel.gd")
const Dialog = preload("res://scenes/menu/settings_dialog.tscn")

## MISMATCH stands only in the log.
const SAME := ["Diablo: Definitive Edition", "MISMATCH", "Legacy", "Definitive Edition", "DIABLO", "HELLFIRE", "Gamma", "Tristram", "Diablo", "OK", "FPS"]
## Names of pictures, not words (touch_sheet.gd).
const PICTURES := ["bag", "hero", "book", "scroll"]
## These carry both languages themselves ([English, Hungarian] and the like).
const PAIRS := ["touch_options", "touch_first_start", "touch_heroes", "touch_new_hero", "touch_main_menu", "touch_speed_test", "touch_picture_test", "touch_crash_note",
	"touch_menus", "touch_video", "hungarian_texts"]
## How a text gets on the screen in these sources.
const SHOWN := ["\\b(?:tr|say)\\(\"((?:[^\"\\\\]|\\\\.)+)\"", "\\b(?:text|title|hint|message|placeholder_text) = \"((?:[^\"\\\\]|\\\\.)+)\"", "_add_pair\\(\\w+, \"([^\"]+)\"",
	"_row\\(vbox, \"([^\"]+)\"", "\\bwrite\\(\"([^\"]+)\"", "\\[&\"\\w+\", \"([^\"]+)\"", "_label\\(\"([^\"]+)\"", "show_osd\\(\"([^\"]+)\"", " else \"([A-Z][^\"]+)\""]

var _fails := 0


class Bridge extends Node:
	var code := "en"
	func get_language_code() -> String: return code
	func set_setting_list(_c: int, _i: int, at: int) -> void: code = ["en", "hu"][at]
	func get_settings_categories() -> Array:
		return [{"id": 0, "key": "GameMode", "name": "Spielmodus", "description": ""}, {"id": 1, "key": "Language", "name": "Nyelv" if code == "hu" else "Language", "description": ""},
			{"id": 2, "key": "Definitive Edition", "name": "Something else", "description": ""}]
	func get_settings_entries(c: int) -> Array:
		return [{"id": 0, "key": "Code" if c == 1 else "Wet Floor", "name": "Tongue", "type": 1, "list_options": ["English", "Magyar"], "list_index": 1 if code == "hu" else 0}]


func check(what: String, ok: bool) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_table()
	_switch()
	_start()
	_items()
	await _dialog()
	GameLanguage.use("en")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _sources(dir: String) -> Array:
	var out := []
	for sub in DirAccess.get_directories_at(dir):
		out += _sources(dir.path_join(sub))
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and file.get_basename() not in PAIRS:
			out.append(dir.path_join(file))
	return out


func _table() -> void:
	var forms := RegEx.create_from_string("%[sd%]")
	var off := Texts.TEXTS.keys().filter(func(t): return forms.search_all(t).map(func(m): return m.get_string()) != forms.search_all(Texts.TEXTS[t]).map(func(m): return m.get_string()))
	check("each %%s and %%d stands in the same order in both: %s" % [off], off.is_empty())
	var shown := {}
	for file: String in _sources("res://scripts/ui") + ["res://scripts/bridge_receiver.gd", "res://scenes/menu/settings_dialog.gd"]:
		for line in FileAccess.get_file_as_string(file).split("\n"):
			if line.strip_edges().begins_with("#") or "is_hungarian" in line:
				continue
			for how in SHOWN:
				for m in RegEx.create_from_string(how).search_all(line):
					shown[m.get_string(1).c_unescape()] = file.get_file()
	for row in KeyMap.ACTIONS:
		shown[row[2]] = "key_map.gd"
	for quest in QuestPanel.QUEST_LORE.values():
		shown[quest["desc"]] = "quest_panel.gd"
		shown[quest["depth"]] = "quest_panel.gd"
	for list in [CharacterPanel.STAT_NAMES, Tooltip.ABOUT.values(), Card.NEEDS.values(), load("res://scripts/ui/touch/touch_shop.gd").WORDS.values(), load("res://scripts/ui/touch/touch_shop.gd").ANSWERS.values(),
			load("res://scripts/ui/touch/touch_bag.gd").ANSWERS.values(), load("res://scripts/ui/touch/touch_bag.gd").ASKS.values(), load("res://scripts/ui/touch/touch_bag.gd").WASTED.values(),
			load("res://scripts/ui/touch/touch_target.gd").ASKS.values(), load("res://scripts/ui/components/ui_durability.gd").NAMES]:
		for text in list:
			shown[text] = "a list"
	var letters := RegEx.create_from_string("[A-Za-z]{3}")
	var missing := shown.keys().filter(func(t): return letters.search(t) != null and t not in SAME and t not in PICTURES and not Texts.TEXTS.has(t) and not Texts.CLASSES.has(t))
	check("%d texts are shown" % shown.size(), shown.size() > 250)
	check("each has a Hungarian; without one: %s" % [missing.map(func(t): return "%s (%s)" % [t, shown[t]])], missing.is_empty())


func _switch() -> void:
	check("English until told otherwise, whatever the system speaks", GameLanguage.say("Inventory") == "Inventory" and not GameLanguage.hungarian())
	var label := Label.new()
	label.text = "Inventory"
	root.add_child(label)
	var before := KeyMap.revision
	GameLanguage.use("hu")
	check("Hungarian", GameLanguage.say("Inventory") == "Eszköztár" and label.atr(label.text) == "Eszköztár" and KeyMap.title("belt_3") == "3. hely az övben")
	check("the bar writes its keys again", KeyMap.revision > before)
	check("a hero named Warlock keeps his name, his class has its word", GameLanguage.say("Warlock") == "Warlock" and GameLanguage.of_class("Warlock") == "boszorkánymester")
	GameLanguage.follow(Node.new())
	check("a bridge that does not say its language changes nothing", GameLanguage.hungarian())
	GameLanguage.use("en")
	check("and back", GameLanguage.say("Inventory") == "Inventory")
	GameLanguage.use("de")
	check("a language we have no texts in: English", GameLanguage.say("Inventory") == "Inventory")
	label.queue_free()


func _start() -> void:
	check("diablo.ini says it before the engine runs", GameLanguage.stored("[Hellfire]\nCode=xx\n[Language]\r\nCode=hu\r\n") == "hu" and GameLanguage.stored("[Language]\nCode = en\n") == "en")
	check("without a word there the system's, as the engine does", GameLanguage.stored("[Audio]\n") == OS.get_locale_language())


func _items() -> void:
	GameLanguage.use("hu")
	check("an item's lines", GameLanguage.line("Damage: 2-6") == "Sebzés: 2-6" and GameLanguage.line("Not Identified") == "Azonosítatlan" and GameLanguage.line("Required Strength: 18") == "Szükséges erősség: 18"
		and GameLanguage.line("Tűz ellenállás: +5%") == "Tűz ellenállás: +5%")
	var tip := Tooltip.new()
	root.add_child(tip)
	tip.show_item({"name": "Íj", "quality": 1, "stats": "Damage: 1-4  Dur: 18/30\ngyors támadás", "powers": ["gyors támadás"], "can_use": true}, Vector2.ZERO)
	check("in the PC's tip: %s" % [tip.stats_text().split("\n")], tip.stats_text() == "Sebzés: 1-4\nÁllapot: 18/30\ngyors támadás")
	check("the power is blue there too", tip.stat_labels[2].get_theme_color("font_color") == tip.COLOR_MAGIC and tip.stat_labels[0].get_theme_color("font_color") != tip.COLOR_MAGIC)
	check("on the phone's card", Card.said("Required: 18 str, 20 dex") == "Szükséges: 18 erő, 20 ügy" and Card.said("Durability: 3/12") == "Állapot: 3/12")
	check("a potion says what it does by what it is, not by its English name", "életerő" in GameLanguage.say(Tooltip.default_stats({"name": "Gyógyító fiola", "misc_id": 3}).split("\n")[0]))
	tip.queue_free()
	GameLanguage.use("en")


func _dialog() -> void:
	var b := Bridge.new()
	root.add_child(b)
	var dlg = Dialog.instantiate()
	root.add_child(dlg)
	await process_frame
	dlg.set_bridge(b)
	dlg._select_category(1, dlg.category_vbox.get_child(1))
	await process_frame
	var words := func() -> String: return " ".join(dlg.find_children("*", "Label", true, false).map(func(l): return l.text)) + " " + " ".join(dlg.find_children("*", "Button", true, false).map(func(x): return x.text))
	check("in English nothing is Hungarian: %s" % words.call(), "GAME SETTINGS" in words.call() and RegEx.create_from_string("[áéíóöőúüűÁÉÍÓÖŐÚÜŰ]").search(words.call()) == null)
	var list: OptionButton = dlg.entries_vbox.find_children("*", "OptionButton", true, false)[0]
	list.item_selected.emit(1)
	await process_frame
	check("another language changes the window at once: %s" % words.call(), "JÁTÉK BEÁLLÍTÁSOK" in words.call() and "MENTÉS" in words.call() and "GAME" not in words.call() and "Settings" not in words.call())
	check("and stays on its page", dlg.current_category_id == 1 and dlg.category_vbox.get_child_count() == 3 and dlg.active_cat_btn == dlg.category_vbox.get_child(1))
	dlg._select_category(2, dlg.category_vbox.get_child(2))
	check("our own page is known by its key, not by its name", dlg.find_child("VisualsRow", true, false) != null and dlg.find_child("FloorMistRow", true, false) != null)
	var wide: float = dlg.main_panel.size.x
	dlg.fit(Vector2(2560, 1440))
	await process_frame
	check("the window grows with the screen (%.0f, %.0f)" % [wide, dlg.main_panel.size.x], dlg.main_panel.size.x > 1500.0 and dlg.main_panel.size.y < 1440.0)
	check("and all in it", dlg.entries_vbox.find_children("*", "Label", true, false)[0].get_theme_font_size("font_size") >= 20)
	dlg.queue_free()
	b.queue_free()
	await process_frame
