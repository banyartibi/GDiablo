extends "res://test_touch_town_play_engine.gd"

# Engine-driven (run_tests.sh --all). Plan item 88, stage 4, task 7: from the main menu with fingers only - an option, a new
# hero, play, the phone takes the app away, back again, the way to the menu, the same hero once more, put his own save
# back, delete him.
# needs-local: godot_d1_3d/bin (DiabloBridge)

const CAP := 48
const HERO := "Zoltan"


func _play() -> void:
	await process_frame
	await process_frame
	bridge = game.diablo_bridge
	touch = game.touch_hud
	_check(await _until(func(): return int(bridge.get_menu_mode()) == 1 and touch.menus.main.is_visible_in_tree(), 25.0), "the main menu")
	process_frame.connect(_watch_loads)
	await _wait(0.5)
	await _option()
	await _new_hero()
	await _away()
	await _to_the_menu()
	await _once_more()
	await _own_save()
	await _delete()
	_end()


func _check(ok: bool, what: String) -> void:
	super(ok, "%s  (%.1f s)" % [what, Time.get_ticks_msec() / 1000.0])


# Plan item 100: while the engine starts a game, the loading screen covers the menu, with the picture of the level.
var _covered := {}      # picture -> frames it was seen on
var _uncovered := 0     # frames of a load without the loading screen


func _watch_loads() -> void:
	if game.loading_layer.visible and game.loading_image.visible:
		_covered[game._ld_path.get_file()] = _covered.get(game._ld_path.get_file(), 0) + 1
	elif bridge.get_loading_level().x != -1 and not game.loading_layer.visible:
		_uncovered += 1


func _loads_shown(what: String) -> void:
	_check(_covered.keys() == ["town.png"] and _uncovered <= 1, "%s: Tristram's picture on the way (%s, %d frames without)" % [what, _covered, _uncovered])
	_covered.clear()
	_uncovered = 0


func _menu() -> Node:
	return game.main_menu_instance


func _back() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _wait(0.3)


func _option() -> void:
	print("-- an option")
	await _press(_menu(), "Settings")
	await _wait(0.2)
	var options = touch.menus.options
	_check(options.is_visible_in_tree(), "the settings open")
	await _press(options, "Game")
	var i: int = options.list.rows.find_custom(func(r): return r["text"] == "Run in Town")
	options.list.show_row(i)          # this glass is smaller than a finger's way
	var now: bool = options.list.rows[i]["value"]
	await _tap(options.list.row_rect(i).get_center())
	await _wait(0.15)
	_check(options.list.rows[i]["value"] != now, "a switch turns with a tap")
	await _tap_row(options.list, i)
	await _back()
	_check(not options.is_visible_in_tree() and touch.menus.main.is_visible_in_tree(), "Back: the main menu")
	await _press(_menu(), "Settings")
	await _wait(0.2)
	await _touch(options.close)
	await _wait(0.3)
	_check(not options.is_visible_in_tree() and touch.menus.main.is_visible_in_tree(), "so does the X")


func _choice_ready() -> bool:
	return await _until(func(): return int(bridge.get_menu_mode()) == 2 and touch.menus.heroes.is_visible_in_tree(), 15.0)


func _new_hero() -> void:
	print("-- a new hero")
	await _press(_menu(), "Single Player")
	_check(await _choice_ready(), "the heroes")
	await _wait(0.5)
	await _press(_menu(), "New Hero")
	await _press(_menu(), "Rogue")
	_check(touch.menus.new_hero.name_input.text != "", "a rogue, with a name to start with")
	touch.menus.new_hero.name_input.text = HERO       # the phone's keyboard
	await _press(_menu(), "Create")
	_check(await _until(func(): return touch.menus.heroes.hero_list.any(func(h): return h["name"] == HERO), 12.0), "she is in the list")
	await _row(touch.menus.heroes.list, HERO)
	_check(await _press(_menu(), "Play"), "Play")
	_check(await _until(_plays, 20.0), "and in Town")
	_loads_shown("a new game")
	await _wait(0.5)
	await _pause_row("Options")
	_check(await _until(func(): return touch.options.is_visible_in_tree(), 3.0), "the options in the game")
	await _wait(0.3)
	await _touch(touch.options.close)
	_check(await _until(func(): return not touch.options.is_visible_in_tree(), 2.0), "their X closes them")
	await _back()
	await _wait(0.3)


func _plays() -> bool:
	return bridge.is_game_running() and not bridge.is_level_loading() and bridge.get_read_gate_state().get("safe", false) and touch.main.is_visible_in_tree()


func _pause_row(word: String) -> void:
	if not touch.rows.is_visible_in_tree():
		await _touch_part(touch.menu)
	_check(await _until(func(): return touch.rows.is_visible_in_tree(), 3.0), "the game menu")
	await _wait(0.2)
	await _press_row(word)


func _touch_part(part: Control) -> void:
	await _tap(part.at)
	await _wait(0.2)


func _press_row(word: String) -> void:
	_check(await _row(touch.rows.list, word) >= 0, "its row \"%s\"" % word)


# The first save is her own; then she finds a cap and the phone rings.
func _away() -> void:
	print("-- the phone takes the app away")
	await _pause_row("Save Game")
	await _wait(1.5)
	bridge.dev_debug_command(GIVE, CAP)
	_check(await _until(func(): return "Cap" in _names(), 3.0), "a cap found")
	var file := _save_dir.path_join("single_0.hsv")
	var before := FileAccess.get_md5(file)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(FileAccess.get_md5(file) != before and FileAccess.file_exists(_save_dir.path_join("before_leave/single_0.hsv")), "saved before Android goes on")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(await _until(func(): return touch.rows.is_visible_in_tree(), 3.0), "back: the game stands still in its menu")
	await _back()
	_check(await _until(func(): return touch.main.is_visible_in_tree() and not touch.rows.is_visible_in_tree(), 3.0), "Back: and it goes on")


func _to_the_menu() -> void:
	print("-- to the menu")
	await _pause_row("New Game")
	_check(await _choice_ready(), "the heroes again")
	await _wait(0.5)


func _once_more() -> void:
	print("-- the same hero again")
	await _row(touch.menus.heroes.list, HERO)
	_check(await _press(_menu(), "Continue: Normal"), "her game goes on")
	_check(await _until(_plays, 20.0) and "Cap" in _names(), "she still has the cap")
	_loads_shown("a saved game")
	await _wait(0.3)
	await _to_the_menu()


func _own_save() -> void:
	print("-- her own save")
	await _row(touch.menus.heroes.list, HERO)
	_check(await _press(_menu(), "Back to My Save"), "it is offered")
	_check(await _press(touch.menus.question, "Yes"), "after a question")
	_check(await _press(_menu(), "Continue: Normal"), "her game goes on")
	_check(await _until(_plays, 20.0) and not "Cap" in _names(), "the cap is not found yet")
	await _wait(0.3)
	await _to_the_menu()


func _delete() -> void:
	print("-- delete")
	await _row(touch.menus.heroes.list, HERO)
	await _press(_menu(), "Delete")
	_check(await _press(touch.menus.question, "Yes"), "asked first")
	_check(await _until(func(): return not FileAccess.file_exists(_save_dir.path_join("single_0.hsv")), 3.0) and FileAccess.file_exists(_save_dir.path_join("single_50.hsv")), "she is gone, the other hero is not")
	await _back()
	_check(await _until(func(): return touch.menus.main.is_visible_in_tree(), 5.0), "Back: the main menu")
