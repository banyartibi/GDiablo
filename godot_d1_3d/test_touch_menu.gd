extends SceneTree

# The phone's menus (plan item 88, stage 4): the main menu, hero choice and hero creation, with fingers as the phone makes
# them, on a mock bridge. The flow is main_menu.gd's; the panes are touch_menus.gd's.

const Menus = preload("res://scripts/ui/touch/touch_menus.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const TouchButton = preload("res://scripts/ui/touch/touch_button.gd")

# px and inches of scripts/capture_touch.sh
const SHAPES := {"phone": [Vector2(2772, 1280), 6.83], "small": [Vector2(1280, 720), 5.0], "wide": [Vector2(2520, 1080), 6.8], "tablet": [Vector2(2048, 1536), 11.0]}

var _fails := 0
var bridge: MockBridge
var menu
var menus
var px_mm := 17.6


class MockBridge extends Node:
	var calls := []
	var heroes := []
	var lang := "en"
	var hellfire := true
	var off := []                 # switched-off classes
	var makes := true             # the engine agrees to a new hero
	var dice := 0
	var copies := []              # save numbers with an own save from before the app was left
	func has_leave_copy(s: int) -> bool: return copies.has(s)
	func take_back_leave_copy(s: int) -> bool:
		calls.append(["back", s])
		copies.erase(s)
		return true
	func is_hellfire() -> bool: return hellfire
	func get_language_code() -> String: return lang
	func is_class_allowed(c: int) -> bool: return (c < 3 or c == 6 or hellfire) and not off.has(c)
	var mode := 2                 # 2: the engine waits in the hero choice, 0: a game or a film
	func get_menu_mode() -> int: return mode
	func get_hero_list() -> Array: return heroes.duplicate(true)
	func get_class_base_stats(c: int) -> Dictionary: return {"strength": 10 + c, "magic": 20 + c, "dexterity": 30 + c, "vitality": 40 + c}
	func get_random_hero_name(c: int) -> String:
		dice += 1
		return "Name%d%d" % [c, dice]
	func create_hero(n: String, c: int) -> bool:
		calls.append(["create", n, c])
		if makes:
			heroes.append(hero(n, c, 1, 90 + heroes.size()))
		return makes
	func read_hero_file(s: int) -> PackedByteArray: return ("hero %d" % s).to_utf8_buffer()
	func look_at_hero_file(b: PackedByteArray) -> Dictionary:
		return {"problem": "" if not b.is_empty() else "no_hero", "name": "Brann", "level": 12, "class_id": 5}
	func take_hero_file(over: int) -> int:
		calls.append(["take", over])
		if over < 0:
			heroes.append(hero("Brann", 5, 12, 11))
		return 11 if over < 0 else over
	func delete_hero(s: int) -> bool:
		calls.append(["delete", s])
		heroes = heroes.filter(func(h): return h["save_num"] != s)
		return true
	func menu_select_single_player() -> void: calls.append(["single"])
	func menu_select_multiplayer() -> void: calls.append(["multi"])
	func cancel_hero_select() -> void: calls.append(["cancel"])
	func launch_hero_game(s: int, d: int, l: bool) -> void: calls.append(["play", s, d, l])
	func menu_exit_game() -> void: calls.append(["exit"])
	static func hero(n: String, c: int, level: int, save: int) -> Dictionary:
		return {"name": n, "class_id": c, "level": level, "strength": 30, "magic": 10, "dexterity": 20, "vitality": 25, "save_num": save, "has_saved": true, "saved_difficulty": 0, "open_difficulty": 0}


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	create_timer(80.0).timeout.connect(func(): print("FAIL: it hangs"); quit(1))
	_run.call_deferred()


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _mouse(at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.device = InputEvent.DEVICE_ID_EMULATION
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.position = at
	e.global_position = at
	e.pressed = pressed
	root.push_input(e, true)


func _tap(at: Vector2) -> void:
	_mouse(at, true)
	_mouse(at, false)
	await _frames()


func _pull(from: Vector2, to: Vector2) -> void:
	_mouse(from, true)
	for i in 10:
		var e := InputEventMouseMotion.new()
		e.device = InputEvent.DEVICE_ID_EMULATION
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		e.position = from.lerp(to, (i + 1) / 10.0)
		e.global_position = e.position
		root.push_input(e, true)
	_mouse(to, false)
	await _frames()


func _glass(shape: String) -> Vector2:
	var screen: Vector2 = SHAPES[shape][0]
	px_mm = Layout.px_per_mm(screen, roundi(screen.length() / SHAPES[shape][1]))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(screen)
	menus.place(screen, px_mm, Rect2())
	return screen


func _buttons() -> Array:
	return menu.find_children("*", "", true, false).filter(func(n): return n is TouchButton and n.is_visible_in_tree())


func _button(text: String) -> TouchButton:
	for b: TouchButton in _buttons():
		if b.text.to_lower() == text.to_lower():
			return b
	return null


func _press(text: String) -> void:
	var b := _button(text)
	_check(b != null, "there is a button \"%s\"" % text)
	if b != null:
		await _tap(b.get_global_rect().get_center())


func _took() -> Array:
	var out := bridge.calls
	bridge.calls = []
	return out


func _run() -> void:
	bridge = MockBridge.new()
	root.add_child(bridge)
	bridge.heroes = [bridge.hero("Aidan", 0, 24, 4), bridge.hero("Brann", 5, 9, 7), bridge.hero("Vesna", 1, 17, 2)]
	menu = load("res://scenes/menu/main_menu.tscn").instantiate()
	menus = Menus.new()
	menus.give(menu)
	root.add_child(menu)
	menu.set_bridge(bridge)
	_glass("phone")
	await _frames()
	await test_entries()
	await test_choose_and_play()
	await test_difficulties()
	await test_after_a_game()
	await test_own_save()
	await test_files()
	await test_delete_asks()
	await test_twenty_heroes()
	await test_no_hero()
	await test_classes()
	await test_name_given()
	await test_keyboard()
	await test_bad_name()
	await test_back()
	await test_credits()
	await test_language()
	await test_words()
	await test_sizes()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func test_entries() -> void:
	print("-- entries")
	var texts := _buttons().map(func(b): return b.text.to_lower())
	_check(texts == ["single player", "settings", "credits", "exit"], "four entries, no multiplayer: %s" % [texts])
	_check(not menu.main_buttons_panel.is_visible_in_tree(), "the PC's entries are not there")
	await _press("Settings")
	_check(menus.options.visible and not menu.settings_dialog.visible, "Settings opens the phone's options")
	menu.back()
	_check(not menus.options.visible, "Back closes them")
	for from_choices in [false, true]:                # his friend's phone: the X did nothing, only Back did
		await _press("Settings")
		if from_choices:
			menus.options.show_tab(3)
			menus.options.show_tab(0)
		var x: Vector2 = menus.options.close.get_global_rect().get_center()
		await _tap(x)
		_check(not menus.options.visible and menu.is_visible_in_tree(), "so does the X, at %s" % x)
	_check(menus.main.is_visible_in_tree(), "and the four entries are there again")


func test_choose_and_play() -> void:
	print("-- choose and play")
	await _press("Single Player")
	_check(_took() == [["single"]], "the engine waits for a hero")
	var heroes = menu.character_select
	_check(heroes.list.rows.map(func(r): return r["text"]) == ["Aidan", "Brann", "Vesna"], "all three are listed")
	_check(menu.backdrop.focused == 0, "the first stands at the fire")
	await _tap(heroes.list.row_rect(1).get_center())
	_check(heroes.selected_index == 1 and menu.backdrop.focused == 5 and _took() == [], "a tap only chooses")
	await _press("Continue: Normal")
	_check(_took() == [["play", 7, 0, true]], "he goes on with his game")
	menu.show()


# Plan item 153: they open one after the other, and he keeps what he has.
func test_difficulties() -> void:
	print("-- the difficulties")
	var heroes = menu.character_select
	heroes.select_hero(0)
	await _frames()
	_check(heroes.levels.map(func(b): return b.locked) == [false, true, true], "only Normal is open")
	await _press("Hell")
	_check(menus.question.visible and " ".join(menus.question.lines) == "Defeat Diablo on Nightmare first." and not menus.question.no.visible, "Hell says why not: %s" % [menus.question.lines])
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(not menus.question.visible and _took() == [], "and nothing starts")
	bridge.heroes[0].merge({"open_difficulty": 1}, true)          # he has won
	bridge.heroes[2].merge({"open_difficulty": 1, "has_saved": false, "saved_difficulty": -1}, true)
	await heroes.refresh_hero_list()
	heroes.select_hero(0)
	await _frames()
	_check(heroes.levels.map(func(b): return b.locked) == [false, false, true] and heroes.levels[0].lit and not heroes.levels[1].lit, "Nightmare is open, his game is Normal's")
	await _press("Nightmare")
	_check(_took() == [] and menus.question.visible and " ".join(menus.question.lines).contains("Aidan") and " ".join(menus.question.lines).contains("Nightmare"), "a new round asks first: %s" % [menus.question.lines])
	await _tap(menus.question.no.get_global_rect().get_center())
	_check(_took() == [] and heroes.levels[0].lit, "No: nothing happens")
	await _press("Nightmare")
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(_took() == [["play", 4, 1, false]], "Yes: he starts there anew")
	menu.show()
	heroes.select_hero(2)
	await _frames()
	_check(_button("Continue: Normal") == null and heroes.levels[1].lit, "without a game the highest open one is chosen")
	await _press("Normal")
	_check(not menus.question.visible and heroes.levels[0].lit and _took() == [], "a tap chooses another")
	await _press("Play")
	_check(_took() == [["play", 2, 0, false]], "and Play starts him there")
	menu.show()
	bridge.heroes[0].merge({"open_difficulty": 0}, true)
	bridge.heroes[2].merge({"open_difficulty": 0, "has_saved": true, "saved_difficulty": 0}, true)
	await heroes.refresh_hero_list()


# Plan item 153: the choice comes back after a game as it was left. What happened there has to be read again.
func test_after_a_game() -> void:
	print("-- after a game")
	var heroes = menu.character_select
	heroes.select_hero(2)
	await _frames()
	await _press("Continue: Normal")
	bridge.mode = 0
	bridge.heroes[2].merge({"level": 31, "open_difficulty": 1}, true)      # he has won
	await _frames()
	menu.show()                   # the films run: the engine is not back yet
	await _frames()
	_check(heroes.levels[1].locked, "while the engine is away nothing is read")
	bridge.mode = 2
	await _frames()
	_check(heroes.selected_index == 2 and not heroes.levels[1].locked and heroes.hero_list[2]["level"] == 31, "back in the choice Nightmare is open to him")
	_took()
	bridge.heroes[2].merge({"open_difficulty": 0}, true)
	await heroes.refresh_hero_list()


func test_own_save() -> void:
	print("-- his own save, after the app was left")
	var heroes = menu.character_select
	_check(_button("Back to My Save") == null, "nobody has one, nothing is offered")
	bridge.copies = [7]
	heroes.select_hero(0)
	await _frames()
	_check(_button("Back to My Save") == null, "not for another hero")
	heroes.select_hero(1)
	await _frames()
	var b := _button("Back to My Save")
	_check(b != null and not b.get_global_rect().intersects(heroes.list.get_global_rect()), "for the one who has")
	await _press("Back to My Save")
	_check(_took() == [] and menus.question.visible and " ".join(menus.question.lines).contains("Brann"), "it asks: %s" % [menus.question.lines])
	menus.back()
	await _press("Back to My Save")
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(_took() == [["back", 7]] and _button("Back to My Save") == null, "put back, and used up")
	_check(heroes.selected_index == 1, "he is still the chosen one")


# Plan item 143; what happens to the file is test_hero_files.gd's.
func test_files() -> void:
	print("-- a hero out as a file and in again")
	var heroes = menu.character_select
	var path := OS.get_cache_dir().path_join("d1de_touch_hero_%d.hsv" % OS.get_process_id())
	heroes.files.choose = func(_save: bool, _title: String, _file: String, done: Callable) -> int:
		done.call(true, PackedStringArray([path]), 0)
		return OK
	await _tap(heroes.list.row_rect(1).get_center())
	await _press("Export Hero")
	await _frames()
	_check(FileAccess.get_file_as_string(path) == "hero 7", "Export writes the chosen one")
	_check(menus.question.visible and " ".join(menus.question.lines).contains("Brann") and not menus.question.no.visible, "and says so: %s" % [menus.question.lines])
	await _tap(menus.question.yes.get_global_rect().get_center())
	await _press("Import Hero")
	await _frames()
	_check(menus.question.visible and menus.question.no.visible and _took() == [], "Import asks when there is one like him: %s" % [menus.question.lines])
	menus.back()
	await _frames()
	_check(not menus.question.visible and _took() == [] and heroes.list.rows.size() == 3, "Back: nothing happens")
	await _press("Import Hero")
	await _frames()
	await _tap(menus.question.no.get_global_rect().get_center())
	await _frames()
	_check(_took() == [["take", -1]] and heroes.list.rows.size() == 4 and heroes.hero_list[heroes.selected_index]["save_num"] == 11, "Keep Both: he is in the list, and chosen")
	await _tap(menus.question.yes.get_global_rect().get_center())
	bridge.heroes.pop_back()
	heroes.refresh_hero_list()
	await _frames()
	heroes.select_hero(0)
	await _press("Import Hero")
	await _frames()
	await _tap(menus.question.yes.get_global_rect().get_center())
	await _frames()
	_check(_took() == [["take", 7]] and heroes.list.rows.size() == 3 and heroes.selected_index == 1, "Replace: in his place, and chosen")
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(not menus.question.visible, "the last word is said")
	DirAccess.remove_absolute(path)


func test_delete_asks() -> void:
	print("-- delete")
	var heroes = menu.character_select
	await _tap(heroes.list.row_rect(2).get_center())
	var play := _button("Continue: Normal").get_global_rect()
	var delete_at := _button("Delete").get_global_rect().get_center()
	await _press("Delete")
	_check(_took() == [] and menus.question.visible, "Delete asks first")
	_check(" ".join(menus.question.lines).contains("Vesna"), "and names the hero: %s" % [menus.question.lines])
	var yes: Rect2 = menus.question.yes.get_global_rect()
	_check(not yes.intersects(play) and not yes.has_point(delete_at), "Yes is not where Play or Delete was")
	await _tap(play.get_center())
	_check(_took() == [], "nothing behind the question can be pressed")
	await _tap(menus.question.no.get_global_rect().get_center())
	_check(not menus.question.visible and _took() == [], "No leaves him alone")
	await _press("Delete")
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(_took() == [["delete", 2]] and heroes.list.rows.size() == 2, "Yes deletes him")


func test_twenty_heroes() -> void:
	print("-- twenty heroes")
	var heroes = menu.character_select
	bridge.heroes = range(20).map(func(i): return bridge.hero("Hero%d" % i, i % 6, i + 1, i))
	heroes.refresh_hero_list()
	await _frames()
	var box: Rect2 = heroes.list.get_global_rect()
	heroes.select_hero(0)
	heroes.list.show_row(0)
	await _pull(box.get_center(), box.get_center() - Vector2(0, box.size.y * 0.4))
	_check(heroes.list.scrolled > 0.0 and heroes.selected_index == 0, "the finger scrolls and chooses nothing")
	heroes.list.set_process(false)
	var last: int = floori((heroes.list.scrolled + box.size.y * 0.5) / (heroes.list.row_mm * heroes.list.mm))
	await _tap(heroes.list.row_rect(last).get_center())
	_check(heroes.selected_index == last, "a tap takes the row under it (%d, %d)" % [heroes.selected_index, last])


func test_no_hero() -> void:
	print("-- no hero")
	var heroes = menu.character_select
	bridge.heroes = [bridge.hero("Aidan", 0, 24, 4)]
	heroes.refresh_hero_list()
	await _frames()
	await _press("Delete")
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(_took() == [["delete", 4]] and heroes.list.rows.is_empty(), "the last one deleted is gone at once")
	_check(not _button("Play").enabled and not _button("Delete").enabled, "nothing to play or delete")
	_check(_button("New Hero").enabled and _button("New Hero").lit, "a new hero can be made at once, and is what it points to")
	await _press("Play")
	_check(_took() == [], "Play does nothing")


func test_classes() -> void:
	print("-- classes")
	await _press("New Hero")
	var create = menu.character_create
	_check(create.is_visible_in_tree() and not menu.character_select.is_visible_in_tree(), "the new hero's screen")
	_check(create.classes.size() == 7 and _button("Barbarian") != null and _button("Warlock") != null, "seven classes")
	bridge.off = [4, 5, 6]
	create.update_available_classes()
	await _frames()
	_check(create.classes.size() == 4 and _button("Bard") == null and _button("Monk") != null, "a switched-off class is not there")
	bridge.hellfire = false
	create.update_available_classes()
	await _frames()
	_check(create.classes.size() == 3 and _button("Monk") == null, "three without Hellfire")
	bridge.hellfire = true
	bridge.off = []
	create.update_available_classes()
	await _frames()
	await _press("Sorcerer")
	_check(create.selected_class == 2 and menu.backdrop.focused == 2 and _button("Sorcerer").lit, "the chosen one steps forward")


func test_name_given() -> void:
	print("-- a name")
	var create = menu.character_create
	var first: String = create.name_input.text
	_check(first.begins_with("Name2"), "a name is there from the start: %s" % first)
	await _press("Another")
	_check(create.name_input.text != first and create.name_input.text.begins_with("Name2"), "the button gives another")
	var given: String = create.name_input.text
	await _press("Create")
	_check(_took() == [["create", given, 2]], "Create works without typing")
	_check(menu.character_select.is_visible_in_tree() and menu.character_select.list.rows.size() == 1, "he is in the list")


func test_keyboard() -> void:
	print("-- the phone's keyboard")
	for shape: String in SHAPES:
		var screen := _glass(shape)
		await _press("New Hero")
		var create = menu.character_create
		var before: Rect2 = create.name_input.get_global_rect()
		var up := screen.y * 0.45
		create.keyboard = func() -> int: return roundi(up)
		await _frames()
		var field: Rect2 = create.name_input.get_global_rect()
		var make := _button("Create").get_global_rect()
		_check(field.end.y <= screen.y - up and make.end.y <= screen.y - up and field.position.y >= 0.0, "%s: name %s and Create %s stand above it" % [shape, field, make])
		_check(not field.intersects(make) and make.size.y >= 8.9 * px_mm, "%s: both in full size" % shape)
		var others := _buttons().filter(func(b): return b.text != "Create" and b.get_global_rect().intersects(field.merge(make)) and not field.merge(make).encloses(b.get_global_rect()))
		_check(others.is_empty(), "%s: nothing else under them: %s" % [shape, others.map(func(b): return b.text)])
		create.keyboard = func() -> int: return 0
		await _frames()
		_check(create.name_input.get_global_rect() == before, "%s: back in its place afterwards" % shape)
		menu.back()
		await _frames()
	_glass("phone")


func test_bad_name() -> void:
	print("-- a bad name")
	await _press("New Hero")
	var create = menu.character_create
	create.name_input.text = "   "
	await _press("Create")
	_check(_took() == [] and create.error != "", "an empty name: %s" % create.error)
	create.name_input.max_length = 0
	create.name_input.text = "ABCDEFGHIJKLMNOP"
	await _press("Create")
	_check(_took() == [] and create.error.contains("15"), "sixteen letters: %s" % create.error)
	create.name_input.text = "Ilsa"
	bridge.makes = false
	await _press("Create")
	_check(_took().size() == 1 and create.error != "" and create.is_visible_in_tree(), "the engine says no: %s" % create.error)
	bridge.makes = true
	await _press("Create")
	_check(_took().size() == 1 and create.error == "" and menu.character_select.is_visible_in_tree(), "then yes")
	_check(menu.character_select.list.rows[menu.character_select.selected_index]["text"] == "Ilsa", "the new one is chosen in the list")


func test_back() -> void:
	print("-- Back")
	await _press("New Hero")
	_check(menus.back() and menu.character_select.is_visible_in_tree(), "from the new hero to the choice")
	await _press("Delete")
	_check(menus.back() and not menus.question.visible and menu.character_select.is_visible_in_tree(), "closes a question, no more")
	_took()
	_check(menus.back() and menu.current_state == menu.MenuState.MAIN_MENU and _took() == [["cancel"]], "from the choice to the main menu")
	_check(menus.back() and menus.question.visible and _took() == [], "there it asks before it leaves")
	_check(menus.back() and not menus.question.visible and _took() == [], "a second Back stays")
	menu.hide()
	_check(not menus.back(), "in the game it is not the menu's")
	menu.show()


func test_credits() -> void:
	print("-- credits")
	await _press("Credits")
	_check(menus.question.visible and " ".join(menus.question.lines).contains("DevilutionX"), "the credits")
	_check(not menus.question.no.visible, "one button is enough")
	await _tap(menus.question.yes.get_global_rect().get_center())
	_check(not menus.question.visible and _took() == [], "it closes them")


func test_language() -> void:
	print("-- Hungarian")
	bridge.lang = "hu"
	menu._on_settings_saved()
	await _frames()
	_check(_button("Egyjátékos") != null and _button("Beállítások") != null, "the main menu")
	await _press("Egyjátékos")
	_check(_button("Folytatás: Normál") != null and _button("Új hős") != null and _button("Rémálom") != null, "the hero choice")
	await _press("Új hős")
	_check(_button("Mágus") != null, "the classes, by the names the game gives them")
	menu.back()
	menu.back()
	bridge.lang = "en"
	menu._on_settings_saved()
	await _frames()


# Plan item 137: a longer word gets smaller letters to fit its button; it must stay large enough to read, on the smallest phone too.
func test_words() -> void:
	print("-- the words of every language")
	_glass("small")
	var worst := {}
	for code: String in GameLanguage.CODES:
		bridge.lang = code
		menu._on_settings_saved()
		for page in ["main", "heroes", "new"]:
			if page == "heroes":
				await _press(GameLanguage.say("Single Player"))
			elif page == "new":
				await _press(GameLanguage.say("New Hero"))
			await _frames()
			for b in _buttons():
				if b.text != "":
					var high: float = b.text_px(b.text, b.text_mm, b.size.x - 1.6 * b.mm) / b.mm
					if high < worst.get(code, [9.0])[0]:
						worst[code] = [snappedf(high, 0.01), page, b.text]
		menu.back()
		menu.back()
		await _frames()
		_check(worst[code][0] >= 1.5, "%s: the smallest letters on a button are %.2f mm high %s" % [code, worst[code][0], worst[code]])
	bridge.lang = "en"
	menu._on_settings_saved()
	await _frames()


# Owner, 2026-12-27: the panels took more than half of the screen, and the Warlock stood under one.
func _in_sight(shape: String, page: String, screen: Vector2) -> void:
	var pane = {"main": menus.main, "heroes": menu.character_select, "new": menu.character_create}[page]
	_check(pane.panel.size.x < screen.x * 0.5, "%s, %s: the panel takes less than half of the screen (%d %%)" % [shape, page, roundi(pane.panel.size.x / screen.x * 100.0)])
	var shade: Vector2 = pane.shade()              # from, to
	menu.backdrop.snap_camera()
	var picture: Vector2 = menu.backdrop.viewport.size
	var hidden := []
	for c in 7:
		var feet: Vector3 = menu.backdrop.hero_position(c)
		for side in [-0.55, 0.55]:                 # his body, and the ring round the chosen one
			var x: float = menu.backdrop.camera.unproject_position(feet + menu.backdrop.SCREEN_RIGHT * side).x / picture.x * screen.x
			if x < 0.0 or x > screen.x or (x > shade.x and x < shade.y):
				hidden.append([c, roundi(x)])
	_check(hidden.is_empty(), "%s, %s: all seven heroes stand beside it (dark from %d to %d) %s" % [shape, page, shade.x, shade.y, hidden])


# Owner, 2026-12-28: the phone says too which GDiablo it is, with the PC's words.
func _version_line(shape: String, screen: Vector2) -> void:
	var line: Rect2 = menus.main.version_place()
	_check(menus.main.version == menu.footer_text() and menus.main.version.begins_with("GDiablo "), "%s: '%s'" % [shape, menus.main.version])
	_check(line.size.y >= 1.5 * px_mm and line.position.x >= menus.main.panel.position.x and line.end.x <= menus.main.panel.end.x and line.end.y <= screen.y,
		"%s: large enough to read and on the glass %s" % [shape, line])
	_check(_buttons().filter(func(b): return b.get_global_rect().intersects(line)).is_empty(), "%s: under the buttons, on none of them" % shape)


func test_sizes() -> void:
	print("-- sizes")
	for shape: String in SHAPES:
		var screen := _glass(shape)
		for page in ["main", "heroes", "new", "question"]:
			match page:
				"heroes":
					bridge.copies = [bridge.heroes[0]["save_num"]]
					await _press("Single Player")
				"new": await _press("New Hero")
				"question":
					menus.back()
					await _press("Delete")
			await _frames()
			var least := 10.9 if page == "main" else 6.9
			var seen := _buttons()
			var bad := seen.filter(func(b): return minf(b.size.x, b.size.y) < least * px_mm or not Rect2(Vector2.ZERO, screen).encloses(b.get_global_rect()))
			_check(bad.is_empty() and seen.size() > 1, "%s, %s: every button large enough and on the glass %s" % [shape, page, bad.map(func(b): return [b.text, b.get_global_rect()])])
			for a in seen:
				for b in seen:
					var under: bool = page == "question" and (a.get_parent() == menus.question) != (b.get_parent() == menus.question)
					if a != b and not under and a.get_global_rect().intersects(b.get_global_rect()):
						_check(false, "%s, %s: %s lies on %s" % [shape, page, a.text, b.text])
			if page == "main":
				_version_line(shape, screen)
			if page != "question":
				_in_sight(shape, page, screen)
			if page == "heroes":
				var list = menu.character_select.list
				_check(list.row_mm >= 9.0 and list.mm == px_mm and list.size.y >= 2.5 * 9.0 * px_mm, "%s: at least two and a half rows of 9 mm" % shape)
				_check(seen.filter(func(b): return b.get_global_rect().intersects(list.get_global_rect())).is_empty(), "%s: no button on the list" % shape)
		menus.back()
		menus.back()
		await _frames()
		_check(menus.main.is_visible_in_tree() and not menus.question.visible, "%s: back at the start" % shape)
