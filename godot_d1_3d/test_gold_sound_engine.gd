extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 154 (owner, 2026-12-30): "with auto gold pickup there is no sound; a small thing, but it
# does no harm to be told that you took it". Gold taken up in passing chinks, whatever the option "Item Pickup Sound" says.
# Runs on a hero of its own in a temp folder.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const HERO := "Miser"
const BAG := 1
const GOLD := [16, 17, 18]        # the cursor numbers of its three pictures
const WANTED := {"Auto Gold Pickup": 1, "Auto Pickup in Town": 1, "Item Pickup Sound": 0}

var _fails := 0
var bridge
var tmp := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(5)
	return cond.call()


func _init() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_gold_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	var lines: Array = Array(FileAccess.get_file_as_string(MPQ_DIR.path_join("diablo.ini")).split("\n"))
	for i in lines.size():
		for option: String in WANTED:
			if lines[i].begins_with(option + "="):
				lines[i] = "%s=%d" % [option, WANTED[option]]
	FileAccess.open(tmp.path_join("diablo.ini"), FileAccess.WRITE).store_string("\n".join(lines))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_run()
	bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	quit(1 if _fails > 0 else 0)


func _hero() -> Vector2i:
	return bridge.get_player_tile_pos()


func _gold() -> Dictionary:
	for i: Dictionary in bridge.get_player_backpack():
		if int(i["curs_id"]) in GOLD:
			return i
	return {}


func _heard() -> Array:
	return bridge.poll_audio_events().map(func(e): return String(e["path"]).replace("\\", "/").to_lower())


func _run() -> void:
	_wait_until(func(): return int(bridge.get_menu_mode()) == 1, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == 2, 5000)
	bridge.create_hero(HERO, 0)
	var his := func() -> Array: return bridge.get_hero_list().filter(func(h): return h["name"] == HERO)
	_wait_until(func(): return not his.call().is_empty(), 5000)
	bridge.launch_hero_game(int(his.call()[0]["save_num"]), 0, false)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and _hero() != Vector2i.ZERO, 15000), "the game runs")
	OS.delay_msec(400)
	var gold := _gold()
	_check(not gold.is_empty(), "a new hero has some gold")
	if gold.is_empty():
		return
	bridge.drop_item(BAG, int(gold["cell_y"]) * 10 + int(gold["cell_x"]))
	_check(_wait_until(func(): return _gold().is_empty() and not bridge.get_active_items().is_empty(), 3000), "it lies on the floor")
	OS.delay_msec(1200)            # it falls, and chinks as it does
	_heard()
	var from := _hero()
	var lies: Dictionary = bridge.get_active_items()[0]
	var heard := []
	for to: Vector2i in [Vector2i(lies["tile_x"], lies["tile_y"]), from]:
		bridge.walk_to_tile(to.x, to.y)
		if _wait_until(func(): heard.append_array(_heard()); return not _gold().is_empty(), 3000):
			break
	OS.delay_msec(300)
	heard.append_array(_heard())
	_check(not _gold().is_empty(), "he took it up in passing")
	_check(heard.has("sfx/items/gold.wav"), "and it chinks (heard: %s)" % [heard])
	_check(not heard.has("sfx/items/invgrab.wav"), "once, not with the bag's sound too")
