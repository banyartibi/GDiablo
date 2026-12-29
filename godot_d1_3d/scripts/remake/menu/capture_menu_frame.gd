extends SceneTree

# Plan item 33 style frame: the Remake main menu, hero select and hero create, rendered off-screen without the
# engine (a mock bridge with made-up heroes; nothing from the game's data). Run through
# scripts/capture_remake_menu_frame.sh. Output: CAPTURE_OUT/menu_main.png, menu_select.png, menu_create.png.

const VIEW := Vector2i(1920, 1080)


class MockBridge extends Node:
	var lang := OS.get_environment("CAPTURE_LANG") if OS.get_environment("CAPTURE_LANG") != "" else "en"
	var heroes := [
		{"name": "Aldric", "class_id": 0, "level": 24, "strength": 112, "magic": 15, "dexterity": 60, "vitality": 85, "save_num": 0, "has_saved": true, "saved_difficulty": 0, "open_difficulty": 1},
		{"name": "Vesna", "class_id": 1, "level": 17, "strength": 41, "magic": 35, "dexterity": 98, "vitality": 40, "save_num": 1, "has_saved": false, "saved_difficulty": -1, "open_difficulty": 0},
		{"name": "Mordecai", "class_id": 2, "level": 30, "strength": 30, "magic": 160, "dexterity": 45, "vitality": 38, "save_num": 2, "has_saved": true, "saved_difficulty": 2, "open_difficulty": 2},
		{"name": "Tomas", "class_id": 5, "level": 9, "strength": 70, "magic": 0, "dexterity": 30, "vitality": 55, "save_num": 3, "has_saved": false, "saved_difficulty": -1, "open_difficulty": 0},
	]
	func is_hellfire() -> bool: return true
	func get_language_code() -> String: return lang
	func is_class_allowed(_c: int) -> bool: return true
	func get_menu_mode() -> int: return 2
	func get_hero_list() -> Array: return heroes
	func get_class_base_stats(c: int) -> Dictionary:
		var t := [[30, 10, 20, 25], [20, 15, 30, 20], [15, 35, 15, 20], [25, 15, 25, 20], [20, 20, 25, 20], [40, 0, 20, 25]]
		return {"strength": t[c][0], "magic": t[c][1], "dexterity": t[c][2], "vitality": t[c][3]}
	func get_random_hero_name(_c: int) -> String: return "Ilsabet"
	func menu_select_single_player() -> void: pass


var out_dir := ""


func _initialize() -> void:
	out_dir = OS.get_environment("CAPTURE_OUT")
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(VIEW)
	_run.call_deferred()


func _shot(name: String, settle: int) -> void:
	for i in settle:
		await process_frame
	var img: Image = root.get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("[MENU] saved %s %s" % [path, str(img.get_size())])


func _run() -> void:
	root.size = VIEW
	var bridge := MockBridge.new()
	root.add_child(bridge)
	var menu = load("res://scenes/menu/main_menu.tscn").instantiate()
	root.add_child(menu)
	menu.set_bridge(bridge)
	await process_frame
	menu.backdrop.snap_camera()
	await _shot("menu_main", 90)
	menu._on_single_player_pressed()
	menu.character_select.select_hero(2)
	await _shot("menu_select", 70)
	menu._on_create_hero_requested()
	menu.character_create.select_class(0)
	await _shot("menu_create", 70)
	quit(0)
