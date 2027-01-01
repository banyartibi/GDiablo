extends "res://touch_test_kit.gd"

# Plan item 88, stage 4, task 3: the phone's options, the same screen in the main menu and in the game.

const MapLook = preload("res://scripts/ui/map/map_look.gd")
const ESC_MENU := ["Save Game", "Options", "New Game", "Load Game", "Quit Game"]

var host := Host.new()
var options


class Host extends RefCounted:
	var definitive := true
	var mist := true
	var brightness := 100
	var gamma := 50
	var kept := 0
	func get_graphics_style_label() -> String: return "Definitive Edition" if definitive else "Legacy"
	func toggle_graphics_style() -> String:
		definitive = not definitive
		return get_graphics_style_label()
	func get_floor_mist() -> bool: return mist
	func toggle_floor_mist() -> bool:
		mist = not mist
		return mist
	func get_brightness() -> int: return brightness
	func set_brightness(v: int) -> void: brightness = v
	func get_gamma_pct() -> int: return gamma
	func set_gamma_pct(v: int) -> void: gamma = v
	func save_picture() -> void: kept += 1
	var can := true
	var tests := 0
	func can_test_speed() -> bool: return can
	func start_speed_test() -> void: tests += 1
	var phone := true
	var quality := -1
	func get_quality() -> Vector2i: return Vector2i(quality, 1 if quality < 0 else quality) if phone else Vector2i(-2, -2)
	func set_quality(v: int) -> void: quality = v
	var fps := 0
	func get_fps_line() -> int: return fps
	func set_fps_line(v: int) -> void: fps = v


func _tests() -> void:
	dialogs.set_brightness_host(host)
	options = touch.options
	await _test_opened_from_the_pause_menu()
	await _test_quality()
	await _test_fps_line()
	await _test_speed_test()
	await _test_every_row()
	await _test_sliders()
	await _test_slider_in_a_scrolling_list()
	await _test_choices()
	await _test_fixed_in_game()
	await _test_no_pc_rows()
	await _test_back()
	await _test_game_files()
	await _test_language()
	await _test_class_switch()
	await _test_sizes()


func _row(title: String) -> int:
	return options.list.rows.map(func(r): return str(r["text"])).find(title)


func _seen(title: String) -> Rect2:
	var i := _row(title)
	_check(i >= 0, "there is a row \"%s\"" % title)
	options.list.show_row(maxi(i, 0))
	await _frames()
	return options.list.row_rect(maxi(i, 0))


func _tap_row(title: String) -> void:
	var at: Rect2 = await _seen(title)
	await _tap(at.position + at.size * Vector2(0.2, 0.5))


# Plan item 88, stage 5: how much of the picture a phone draws.
func _test_quality() -> void:
	await _open_in_menu()
	options.show_tab(0)
	options.refresh_values()
	var i := _row("Quality")
	_check(i >= 0 and options.list.rows[i]["value"] == "Automatic (Medium)", "Automatic tells what it took (%s)" % [options.list.rows[i] if i >= 0 else {}])
	await _tap_row("Quality")
	_check(options.list.rows.map(func(r): return r["text"]) == ["Automatic", "High", "Medium", "Low"] and options.list.chosen == 0, "four to choose from")
	await _tap_row("Low")
	_check(host.quality == 2, "Low is taken (%d)" % host.quality)
	i = _row("Quality")
	_check(i >= 0 and options.list.rows[i]["value"] == "Low", "and shown")
	i = _row("Floor Mist")
	_check(i >= 0 and bool(options.list.rows[i].get("off", false)), "Low has no mist: its switch is off")
	host.phone = false
	options.refresh_values()
	_check(_row("Quality") < 0, "not on a PC")
	host.phone = true
	host.quality = -1


func _test_fps_line() -> void:
	_check(options.list.rows[_row("Show FPS")]["value"] == "Off", "Show FPS is off")
	await _tap_row("Show FPS")
	_check(options.list.rows.map(func(r): return r["text"]) == ["Off", "Short", "Long"] and options.list.chosen == 0, "three to choose from")
	await _tap_row("Long")
	_check(host.fps == 2 and options.list.rows[_row("Show FPS")]["value"] == "Long", "Long is taken and shown (%d)" % host.fps)
	host.fps = 0


# Plan item 88, stage 5: only over a level in the new look, for that is what it measures.
func _test_speed_test() -> void:
	await _open_in_menu()
	_check(_row("Speed Test") < 0, "not in the main menu")
	await _open_in_game()
	options.show_tab(0)
	host.can = false
	options.refresh_values()
	var i := _row("Speed Test")
	_check(i >= 0 and bool(options.list.rows[i].get("off", false)), "off in Legacy")
	host.can = true
	options.refresh_values()
	await _tap_row("Speed Test")
	_check(host.tests == 1, "a tap starts it (%d)" % host.tests)
	await _frames()
	_check(not options.is_visible_in_tree(), "and the options are closed")
	bridge.modal = false
	bridge.rows = []
	await _frames()


func _changed() -> Array:
	return bridge.take().filter(func(c): return c[0] in ["setting", "gamma"])


func _open_in_menu() -> void:
	bridge.in_game = false
	options.in_game = false
	options.refresh_values()
	options.visible = true
	dialogs.visible = true
	await _frames()
	bridge.take()
	bridge.saves = 0


func _open_in_game() -> void:
	bridge.in_game = true
	options.in_game = true
	bridge.modal = true
	bridge.modal_type = 1
	bridge.rows = ESC_MENU.map(func(t): return {"text": t, "enabled": true, "selectable": true, "price": 0})
	await _frames()
	await _tap(touch.rows.list.row_rect(1).get_center())


func _test_opened_from_the_pause_menu() -> void:
	await _open_in_game()
	_check(options.is_visible_in_tree() and not touch.rows.is_visible_in_tree(), "Options in the pause menu opens them")
	_check(options.in_game, "they know that a game runs")
	await _tap(options.close.get_global_rect().get_center())
	_check(not options.is_visible_in_tree() and touch.rows.is_visible_in_tree(), "the cross goes back to the pause menu")
	_check(bridge.saves > 0 and host.kept > 0, "and keeps what was set")
	bridge.modal = false
	bridge.rows = []
	await _frames()


func _test_every_row() -> void:
	await _open_in_menu()
	await _press(options, "Picture")
	await _tap_row("Visuals")
	_check(not host.definitive and options.list.rows[_row("Visuals")]["value"] == "Legacy", "Visuals: Legacy")
	await _tap_row("Visuals")
	_check(host.definitive, "and back")
	var titles_now := func() -> Array: return options.list.rows.map(func(r): return r["text"])
	_check("Floor Mist" in titles_now.call() and not "Wet Floor" in titles_now.call(), "Definitive Edition: the mist, no wet floor: %s" % [titles_now.call()])
	await _tap_row("Floor Mist")
	_check(not host.mist and options.list.rows[_row("Floor Mist")]["value"] == false, "the mist goes off")
	_check(_changed() == [], "the engine knows nothing of those two")
	await _tap_row("Visuals")
	_check("Wet Floor" in titles_now.call() and not "Floor Mist" in titles_now.call(), "Legacy: the wet floor, no mist: %s" % [titles_now.call()])
	for t in [["Picture", "Wet Floor", "Wet Floor", false], ["Picture", "Definitive Effects", "Definitive Effects", false], ["Sound", "Walking Sound", "Walking Sound", false],
			["Game", "Bard class", "Test Bard", true], ["Game", "Barbarian class", "Test Barbarian", true], ["Game", "Warlock class", "Warlock Class", true], ["Game", "Item Labels", "Show Item Labels", false], ["Game", "Run in Town", "Run in Town", true], ["Game", "Auto Gold Pickup", "Auto Gold Pickup", true]]:
		await _press(options, t[0])
		bridge.saves = 0
		await _tap_row(t[1])
		_check(_changed() == [["setting", t[2], t[3]]] and bridge.saves == 1, "%s: changed and kept once" % t[1])
		_check(options.list.rows[_row(t[1])]["value"] == t[3], "%s: the row shows it" % t[1])
	await _press(options, "Picture")
	_check(not "Wet Floor" in titles_now.call(), "the wet floor goes with the Definitive Effects: %s" % [titles_now.call()])
	await _tap_row("Definitive Effects")
	_check("Wet Floor" in titles_now.call(), "and comes back with them")
	await _tap_row("Visuals")
	bridge.take()
	await _press(options, "Game")
	var titles: Array = options.list.rows.map(func(r): return r["text"])
	_check(titles.slice(0, 5) == ["Bard class", "Barbarian class", "Warlock class", "Item Labels", "Speed"], "the ones that matter come first: %s" % [titles])


func _drag(title: String, to: float) -> void:
	await _seen(title)
	var i := _row(title)
	var track: Rect2 = options.list.track(i)
	var from: Vector2 = options.list.knob(i)
	await _pull(from, Vector2(track.position.x + track.size.x * to, from.y + 1.2 * PX_MM))


func _test_sliders() -> void:
	for t in [["Picture", "Brightness", 1.0, func(): return host.brightness, 150], ["Picture", "Gamma", 0.0, func(): return host.gamma, 30], ["Picture", "Map Transparency", 1.0, func(): return MapLook.clear, 100], ["Sound", "Music", 1.0, func(): return bridge.music, 0], ["Sound", "Sound", 0.5, func(): return bridge.sound, -800], ["Game", "Speed", 1.0, func(): return bridge.speed, 50]]:
		await _press(options, t[0])
		bridge.saves = 0
		await _drag(t[1], t[2])
		_check(absi(t[3].call() - t[4]) <= 16, "%s follows the finger while it is down: %s" % [t[1], t[3].call()])
		_check(bridge.saves == 0, "%s: not written at every step" % t[1])
		_finger(options.list.knob(_row(t[1])), false)
		await _frames()
	bridge.take()
	MapLook.clear = 50
	await _press(options, "Picture")
	await _seen("Gamma")
	var track: Rect2 = options.list.track(_row("Gamma"))
	await _tap(track.get_center())
	_check(host.gamma == 65 and _changed() == [["gamma", 65]], "a tap on the track goes there; picture and engine both get the gamma")
	_check(options.list.rows[_row("Gamma")]["value"] == 65, "the row shows it")


func _test_slider_in_a_scrolling_list() -> void:
	await _press(options, "Game")
	await _seen("Speed")
	options.list.show_row(0)
	var before: int = bridge.speed
	var knob: Vector2 = options.list.knob(_row("Speed"))
	await _pull(knob, knob - Vector2(1.0, 14.0) * PX_MM)
	_check(options.list.scrolled > 0.0 and bridge.speed == before, "up from a slider scrolls the list and changes nothing")
	_finger(knob - Vector2(1.0, 14.0) * PX_MM, false)
	await _frames()
	options.list.show_row(0)
	await _frames()


func _test_choices() -> void:
	await _press(options, "Picture")
	await _tap_row("Color Profile")
	_check(options.list.rows.map(func(r): return r["text"]) == ["OFF", "Dark", "Red", "Cyan", "Noir"] and options.list.chosen == 1, "its choices, the present one lit")
	_check(_changed() == [], "nothing changed yet")
	bridge.saves = 0
	await _tap(options.list.row_rect(3).get_center())
	_check(_changed() == [["setting", "Color Profile", 3]] and bridge.saves == 1, "a tap takes one")
	_check(_row("Color Profile") >= 0 and options.list.rows[_row("Color Profile")]["value"] == "Cyan", "and shows the rows again")


func _test_fixed_in_game() -> void:
	options.in_game = true
	options.refresh_values()
	await _press(options, "Game")
	await _tap_row("Bard class")
	await _tap_row("Randomize Quests")
	_check(_changed() == [], "in the game some cannot be changed")
	_check(str(options.list.rows[_row("Bard class")]["note"]).contains("main menu"), "and the row says where: %s" % options.list.rows[_row("Bard class")]["note"])
	await _tap_row("Run in Town")
	_check(_changed().size() == 1, "the others can")
	await _press(options, "Language")
	_check(str(options.list.rows[0]["text"]).contains("main menu"), "the language says it too")
	await _tap(options.list.row_rect(1).get_center())
	_check(_changed() == [], "and stays")
	options.in_game = false
	options.refresh_values()


func _test_no_pc_rows() -> void:
	var all := []
	for tab in ["Picture", "Sound", "Game"]:
		await _press(options, tab)
		all.append_array(options.list.rows.map(func(r): return r["text"]))
	for title in ["V-Sync", "Upscaler", "3D Quality", "Zoom", "Quick Cast", "Friendly Fire", "Grab Input", "Inventory"]:
		_check(not title in all, "no %s on a phone" % title)


func _test_back() -> void:
	await _press(options, "Picture")
	await _tap_row("Atmospheric Fog")
	options.back()
	_check(options.visible and _row("Atmospheric Fog") >= 0 and _changed() == [], "Back leaves the choices, and changes nothing")
	var asked := [0]
	var count := func(): asked[0] += 1
	options.close_requested.connect(count)
	options.back()
	_check(asked[0] == 1, "then the options")
	options.close_requested.disconnect(count)


func _test_game_files() -> void:
	print("-- the game's own files")
	var before: bool = options.in_game
	options.in_game = true
	await _press(options, "Game")
	_check(_row("Game Files") < 0, "no such row on a PC")
	const PhoneSetup = preload("res://scripts/platform/phone_setup.gd")
	PhoneSetup.active = true
	OS.set_environment("D1DE_DATA_DIR", OS.get_cache_dir().path_join("d1de_no_such_folder"))
	await _press(options, "Game")
	var row: Dictionary = options.list.rows[_row("Game Files")]
	_check(row.get("off", false) and row["value"] == "Diablo", "in the game it can only be read: %s" % row)
	options.in_game = false
	await _press(options, "Game")
	await _tap_row("Game Files")
	_check(options.files != null and options.files.is_visible_in_tree() and options.files.get_global_rect().has_point(SCREEN / 2), "in the menu it opens the screen of the first start")
	var asked := [0]
	options.exit_requested.connect(func(): asked[0] += 1)
	options.files.exit_requested.emit()
	_check(asked[0] == 1, "its Exit is the menu's")
	options.back()
	await _frames()
	_check(options.files == null and options.visible and _row("Game Files") >= 0, "Back leads to the options")
	options.in_game = before
	PhoneSetup.active = false
	OS.unset_environment("D1DE_DATA_DIR")
	options.refresh_values()
	await _frames()


func _test_language() -> void:
	var told := [0]
	options.language_changed.connect(func(): told[0] += 1)
	await _press(options, "Language")
	_check(options.list.rows.map(func(r): return r["text"]) == ["Deutsch", "English", "Magyar"] and options.list.chosen == 1, "the engine's languages")
	await _tap(options.list.row_rect(2).get_center())
	_check(bridge.lang == "hu" and told[0] == 1, "a tap changes it, the menu hears of it")
	_check(_button(options, "Kép") != null and options.title == "Beállítások", "all words follow at once")
	await _press(options, "Játék")
	_check(options.list.rows.slice(0, 5).map(func(r): return r["text"]) == ["Bárd osztály", "Barbár osztály", "Boszorkánymester osztály", "Tárgyak nevei", "Sebesség"], "the rows too: %s" % [options.list.rows.slice(0, 5).map(func(r): return r["text"])])
	bridge.take()
	await _tap_row("Futás a városban")
	await _tap_row("Tárgyak nevei")
	_check(_changed().map(func(c): return c[1]) == ["Run in Town", "Show Item Labels"], "in Hungarian they still change what they say")
	await _press(options, "Kép")
	await _tap_row("Látványeffektek")
	_check(_changed().map(func(c): return c[1]) == ["Definitive Effects"], "the picture's too")
	await _press(options, "Nyelv")
	await _tap(options.list.row_rect(1).get_center())


func _test_class_switch() -> void:
	await _press(options, "Game")
	var before := bridge.is_class_allowed(4)
	await _tap_row("Bard class")
	_check(bridge.is_class_allowed(4) != before, "the class comes and goes with its switch")


func _test_sizes() -> void:
	for shape in [["phone", SCREEN, PX_MM], ["small", Vector2(1280, 720), 11.56], ["wide", Vector2(2520, 1080), 15.87], ["tablet", Vector2(2048, 1536), 9.16]]:
		var safe := Rect2(4.0 * shape[2], 0, shape[1].x - 6.0 * shape[2], shape[1].y)
		await _glass(shape[1], shape[2], safe)
		options.visible = true
		dialogs.visible = true
		await _frames()
		var parts := _buttons(options).map(func(b): return b.get_global_rect()) + [options.list.get_global_rect()]
		_check(parts.size() == 6 and parts.all(func(r): return safe.encloses(r)), "%s: four tabs, a cross and a list, all beside the camera's hole" % shape[0])
		_check(_buttons(options).all(func(b): return minf(b.size.x, b.size.y) >= 6.9 * shape[2]) and options.list.row_mm >= 9.0 and is_equal_approx(options.list.mm, shape[2]), "%s: large enough" % shape[0])
		for i in parts.size():
			for j in i:
				_check(not parts[i].intersects(parts[j]), "%s: parts %d and %d apart" % [shape[0], i, j])
	await _glass(SCREEN, PX_MM)
