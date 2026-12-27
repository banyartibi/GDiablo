extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 88, stage 4: a phone that takes the app away. The game saves itself, the
# player's own last save is kept beside it and can be put back. Runs on temp copies of two test heroes.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1: a level 50 sorcerer
const OTHER := 51
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const GOD := 4
const LAZARUS_SCENE := 5
const TALK := 8
const GIVE := 10
const CHANGE_HP := 15
const HEALING := 77
const CAP := 48
const BAG := 1
const STASH := 3
const KEY_ESC := 4194305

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


func _do(action: Callable) -> void:
	var before: int = bridge.get_last_action_seq()
	action.call()
	_wait_until(func(): return bridge.get_last_action_seq() > before, 1000)
	OS.delay_msec(60)


func _leave(max_ms := 1500) -> String:
	var seq: int = bridge.save_on_leave()
	var start := Time.get_ticks_msec()
	if not _wait_until(func(): return int(bridge.get_leave_save()["seq"]) >= seq, max_ms):
		return "no answer"
	print("  left in %d ms: %s" % [Time.get_ticks_msec() - start, bridge.get_leave_save()["answer"]])
	return bridge.get_leave_save()["answer"]


func _file(save := SAVE) -> String:
	return tmp.path_join("single_%d.hsv" % save)


func _copy(save := SAVE) -> String:
	return tmp.path_join("before_leave/single_%d.hsv" % save)


# "New Game" leads straight to the hero choice.
func _to_heroes() -> void:
	_wait_until(func(): return int(bridge.get_menu_mode()) in [MENU_MAIN, MENU_HERO_SELECT], 20000)
	if int(bridge.get_menu_mode()) == MENU_MAIN:
		bridge.menu_select_single_player()
		_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000)


func _play(save := SAVE) -> void:
	_to_heroes()
	bridge.launch_hero_game(save, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and bridge.get_read_gate_state().get("safe", false), 15000), "the game runs")
	bridge.dev_debug_command(GOD, 0)
	OS.delay_msec(300)


func _pause_row(text: String) -> void:
	for i in 3:                    # the first one may close the stash
		if int(bridge.get_modal_type()) != 1:
			_esc()
	_wait_until(func(): return bridge.get_current_menu_items().any(func(r): return r["text"] == text), 2000)
	var rows: Array = bridge.get_current_menu_items().map(func(r): return r["text"])
	_do(func(): bridge.activate_modal_item(rows.find(text)))


# The speed is only there to tell when the key has been seen: it goes through the queue, the key does not.
func _esc() -> void:
	_do(func(): bridge.send_key_event(KEY_ESC, true); bridge.send_key_event(KEY_ESC, false); bridge.set_speed(20))
	OS.delay_msec(100)


func _to_town() -> void:
	if bridge.get_current_level() != 0:
		bridge.dev_warp_to_level(0)
		_wait_until(func(): return bridge.get_current_level() == 0 and bridge.get_read_gate_state().get("safe", false), 10000)
		OS.delay_msec(300)


func _open_stash() -> void:
	_to_town()
	bridge.dev_debug_command(TALK, 4)
	_wait_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items().map(func(r): return r["text"])
	bridge.activate_modal_item(rows.find(rows.filter(func(t): return "torage" in t or "tash" in t)[0]))
	_check(_wait_until(bridge.is_stash_open, 1500), "the stash is open")
	OS.delay_msec(200)


func _cell(item: String) -> int:
	for i in bridge.get_player_backpack():
		if i["name"] == item:
			return int(i["cell_y"]) * 10 + int(i["cell_x"])
	return -1


func _to_menu() -> void:
	_pause_row("New Game")
	if not _wait_until(func(): return not bridge.is_game_running() and int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 8000):
		_check(false, "back in the hero choice (mode %d)" % bridge.get_menu_mode())


# What the player would miss.
func _state() -> Array:
	var names := func(list): 
		var out: Array = list.map(func(i): return "%s %s" % [i["name"], i.get("durability", 0)])
		out.sort()
		return out
	return [bridge.get_current_level(), bridge.get_player_tile_pos(), bridge.get_player_hp(), bridge.get_player_gold(), names.call(bridge.get_player_backpack()), names.call(bridge.get_player_equipment())]


func _potions() -> int:
	return bridge.get_player_backpack().filter(func(i): return i["name"] == "Potion of Healing").size()


func _init() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_leave_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	for f in ["single_%d.hsv" % SAVE, "single_%d.hsv" % OTHER, "diablo.ini"]:
		DirAccess.copy_absolute(MPQ_DIR.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	for m in ["save_on_leave", "get_leave_save", "has_leave_copy", "take_back_leave_copy"]:
		_check(bridge.has_method(m), "the bridge has %s" % m)
	if _fails == 0:
		bridge.init_engine(MPQ_DIR)
		_test_in_the_menu()
		_test_saved_and_same()
		_test_twice()
		_test_own_save_ends_it()
		_test_copy_back()
		_test_item_in_hand()
		_test_in_a_shop()
		_test_stash()
		_test_while_loading()
		_test_during_a_video()
		_test_dead()
		bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for dir in [tmp.path_join("before_leave"), tmp]:
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)
	quit(1 if _fails > 0 else 0)


func _test_in_the_menu() -> void:
	print("-- in the menu")
	_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000)
	var before := FileAccess.get_md5(_file())
	_check(_leave() == "no game", "nothing to save in the menu, and it says so at once")
	_check(FileAccess.get_md5(_file()) == before and not FileAccess.file_exists(_copy()), "nothing is written")


func _test_saved_and_same() -> void:
	print("-- saved, and the same after loading")
	_play()
	_do(func(): bridge.dev_debug_command(GIVE, HEALING))
	var state := _state()
	var own := FileAccess.get_md5(_file())
	_check(_leave() == "saved", "the game is saved")
	_check(FileAccess.get_md5(_file()) != own and FileAccess.get_md5(_copy()) == own, "his own save lies beside it")
	_check(DirAccess.get_files_at(tmp).size() == 3 + int(FileAccess.file_exists(tmp.path_join("stash.hsv"))), "nothing unfinished lies about: %s" % [DirAccess.get_files_at(tmp)])
	_check(int(bridge.get_modal_type()) == 1, "the game menu is open: the game stands still")
	_do(func(): bridge.dev_debug_command(GIVE, HEALING))
	_to_menu()
	_play()
	_check(_state() == state, "loaded: the same place, life, gold and things\n  %s\n  %s" % [state, _state()])


func _test_twice() -> void:
	print("-- twice")
	var own := FileAccess.get_md5(_copy())
	_do(func(): bridge.dev_debug_command(GIVE, HEALING))
	var potions := _potions()
	_check(_leave() == "saved" and _leave() == "saved", "saved again, also with the game menu open")
	_check(FileAccess.get_md5(_copy()) == own, "the copy is still the player's own save")
	_to_menu()
	_play()
	_check(_potions() == potions, "and the last state is what loads")


func _test_own_save_ends_it() -> void:
	print("-- his own save")
	_pause_row("Save Game")
	_check(_wait_until(func(): return not bridge.has_leave_copy(SAVE), 3000) and not FileAccess.file_exists(_copy()), "after his own save the older one is not kept")


func _test_copy_back() -> void:
	print("-- put back")
	OS.delay_msec(300)
	var state := _state()
	_do(func(): bridge.dev_debug_command(GIVE, CAP))
	_check(_leave() == "saved", "left with a new cap")
	_check(not bridge.take_back_leave_copy(SAVE), "in the game it cannot be put back")
	_to_menu()
	_to_heroes()
	_check(bridge.has_leave_copy(SAVE) and not bridge.has_leave_copy(OTHER), "the hero has one, the other has none")
	_check(bridge.take_back_leave_copy(SAVE) and not bridge.has_leave_copy(SAVE), "put back, and it is used up")
	bridge.launch_hero_game(SAVE, 0, true)
	_wait_until(func(): return bridge.is_game_running() and bridge.get_read_gate_state().get("safe", false), 15000)
	OS.delay_msec(300)
	bridge.dev_debug_command(GOD, 0)
	_check(_state() == state, "everything is as in his own save\n  %s\n  %s" % [state, _state()])


func _test_item_in_hand() -> void:
	print("-- something in the hand")
	_do(func(): bridge.dev_debug_command(GIVE, CAP))
	var caps := func(): return bridge.get_player_backpack().filter(func(i): return i["name"] == "Cap").size()
	var had: int = caps.call()
	var cell := _cell("Cap")
	_do(func(): bridge.click_inventory_slot(BAG, cell, false, false))
	_check(bridge.has_held_item() and caps.call() == had - 1, "the cap is in the hand")
	_check(_leave() == "saved" and not bridge.has_held_item() and caps.call() == had, "it is put away and saved")
	_to_menu()
	_play()
	_check(caps.call() == had and not bridge.has_held_item(), "and is there after loading, once")


func _test_in_a_shop() -> void:
	print("-- in a shop")
	_to_town()
	_do(func(): bridge.dev_debug_command(TALK, 0))
	_check(_wait_until(func(): return int(bridge.get_modal_type()) == 2, 2000), "Griswold talks")
	_check(_leave() == "saved" and int(bridge.get_modal_type()) == 2, "saved, and he still talks: nothing happens to a hero in Town")
	_esc()
	_wait_until(func(): return int(bridge.get_modal_type()) == 0, 2000)


# The chest is shared by all heroes. Things carried into it must be neither lost nor doubled by putting a save back.
func _test_stash() -> void:
	print("-- the stash")
	var things := func(): return bridge.get_player_backpack().size() + bridge.get_stash_items().size()
	_do(func(): bridge.dev_debug_command(GIVE, CAP))
	_pause_row("Save Game")
	OS.delay_msec(1500)
	var had: int = things.call()
	var stashed: int = bridge.get_stash_items().size()
	_open_stash()
	_do(func(): bridge.move_item(BAG, _cell("Cap"), STASH, -1))
	_check(bridge.get_stash_items().size() == stashed + 1 and things.call() == had, "the cap went into the stash")
	_check(_leave() == "saved" and FileAccess.file_exists(tmp.path_join("stash.hsv")), "left: hero and stash are saved")
	_to_menu()
	_to_heroes()
	_check(bridge.take_back_leave_copy(SAVE), "his own save is put back")
	bridge.launch_hero_game(SAVE, 0, true)
	_wait_until(func(): return bridge.is_game_running() and bridge.get_read_gate_state().get("safe", false), 15000)
	bridge.dev_debug_command(GOD, 0)
	OS.delay_msec(300)
	_check(things.call() == had and bridge.get_stash_items().size() == stashed, "the cap is in the bag and only there (%d of %d, %d in the stash)" % [things.call(), had, bridge.get_stash_items().size()])
	# left with the cap in the stash, then another hero uses the stash: now it cannot go back
	_open_stash()
	_do(func(): bridge.move_item(BAG, _cell("Cap"), STASH, -1))
	_check(_leave() == "saved" and bridge.has_leave_copy(SAVE), "left once more")
	_to_menu()
	_play(OTHER)
	_do(func(): bridge.dev_debug_command(GIVE, CAP))
	_open_stash()
	_do(func(): bridge.move_item(BAG, _cell("Cap"), STASH, -1))
	_pause_row("Save Game")
	OS.delay_msec(1500)
	_check(not bridge.has_leave_copy(SAVE), "another hero has used the stash since: the old save is not offered any more")
	_to_menu()
	_play()


func _test_while_loading() -> void:
	print("-- while a level loads")
	bridge.dev_warp_to_level(3)
	var early := _leave(8000)
	_check(early in ["loading", "saved"], "asked on the way to another level: %s" % early)
	_wait_until(func(): return bridge.get_current_level() == 3 and bridge.get_read_gate_state().get("safe", false), 15000)
	OS.delay_msec(300)
	_check(_leave() == "saved", "and there it saves")
	var state := _state()
	_to_menu()
	_play()
	_check(_state() == state, "loaded on the third level")


func _test_during_a_video() -> void:
	print("-- during a scene")
	bridge.dev_debug_command(LAZARUS_SCENE, 0)
	_wait_until(bridge.is_video_playing, 5000)
	OS.delay_msec(300)
	var before := FileAccess.get_md5(_file())
	_check(_leave() == "video" and FileAccess.get_md5(_file()) == before, "a scene is no place to save")
	bridge.send_key_event(KEY_ESC, true)
	bridge.send_key_event(KEY_ESC, false)
	_wait_until(func(): return not bridge.is_video_playing() and bridge.get_read_gate_state().get("safe", false), 5000)
	OS.delay_msec(500)
	_check(_leave() == "saved", "after it, it works")


func _test_dead() -> void:
	print("-- dead")
	if int(bridge.get_modal_type()) == 1:
		_esc()
	_do(func(): bridge.dev_debug_command(GOD, 0))
	_do(func(): bridge.dev_debug_command(CHANGE_HP, -100000))
	_check(_wait_until(func(): return bridge.is_player_dead(), 3000), "the hero is dead")
	var before := FileAccess.get_md5(_file())
	_check(_leave() == "dead" and FileAccess.get_md5(_file()) == before, "a dead hero is not saved over the living one")
