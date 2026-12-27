extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 124: the Black Mushroom's patch on level 9 gives it once. A mushroom that is
# nowhere any more (the owner's save, 2026-12-27) must not end the quest: then the patch gives another. On a temp copy of
# one test hero.

const HOME := ".local/share/diasurgical/devilution"
const SAVE := 51                # BitiAutoTest_2, a level 50 sorcerer
const PATCH := 94               # OBJ_MUSHPATCH
const TELEPORT := 23
const KEY_ESC := 4194305
# dev commands
const QUEST := 2
const RESTART := 3
const GOD := 4
const TALK := 8                 # with 2, to Adria
const STRIP := 11
const FILL := 17
const SPELLS := 18
const KILL := 20
const LEVEL_SEED := 26

var bridge
var tmp := ""
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _until(cond: Callable, ms: int) -> bool:
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(15)
	return cond.call()


func _dev(command: int, arg := 0) -> void:
	bridge.dev_debug_command(command, arg)
	OS.delay_msec(150)


func _safe() -> bool:
	return bridge.is_game_running() and not bridge.is_level_loading() and bridge.get_read_gate_state().get("safe", false)


func _go(level: int) -> void:
	bridge.dev_warp_to_level(level)
	_check(_until(func(): return bridge.get_current_level() == level and _safe(), 15000), "on level %d" % level)
	OS.delay_msec(300)
	_peace()


# Nobody strikes him on the way: a blow stops his step.
func _peace() -> void:
	for m in bridge.get_active_monsters_data():
		if m["is_alive"]:
			bridge.dev_debug_command(KILL, int(m["id"]) * 10000)
	OS.delay_msec(300)


func _patch() -> Dictionary:
	for o in bridge.get_active_objects():
		if o["type"] == PATCH:
			return o
	return {}


func _full() -> bool:
	return _patch().get("selectable", false)


func _mushrooms(things: Array) -> Array:
	return things.filter(func(i): return i["name"] == "Black Mushroom")


func _on_floor() -> int:
	return _mushrooms(bridge.get_active_items()).size()


func _in_bag() -> int:
	return _mushrooms(bridge.get_player_backpack()).size()


# To the patch by Teleport.
func _near() -> void:
	var patch := _patch()
	_dev(FILL)
	for i in 6:
		var at: Vector2i = bridge.get_player_tile_pos()
		if maxi(absi(at.x - patch["tile_x"]), absi(at.y - patch["tile_y"])) < 6:
			break
		bridge.cast_at_cell(0, Vector2i(patch["tile_x"] + 1, patch["tile_y"] + 1))
		OS.delay_msec(1300)
	print("  at %s, the patch at (%d, %d), mana %d, life %d" % [bridge.get_player_tile_pos(), patch["tile_x"], patch["tile_y"], bridge.get_player_mana(), bridge.get_player_hp()])


func _open() -> void:
	_near()
	var patch := _patch()
	_until(func():
		bridge.interact_with_object(patch["id"], patch["tile_x"], patch["tile_y"])
		OS.delay_msec(700)
		return not _full(), 12000)
	_until(func(): return _on_floor() > 0, 1500)
	OS.delay_msec(500)              # it falls


func _take() -> void:
	_until(func():
		var on := _mushrooms(bridge.get_active_items())
		if on.is_empty():
			return true
		bridge.interact_with_item(on[0]["id"], on[0]["tile_x"], on[0]["tile_y"])
		OS.delay_msec(700)
		return false, 9000)


# The app goes away and the hero comes back from his save.
func _leave_and_load() -> void:
	var seq: int = bridge.save_on_leave()
	_until(func(): return int(bridge.get_leave_save()["seq"]) >= seq, 3000)
	_check(bridge.get_leave_save()["answer"] == "saved", "saved")
	_until(func(): return bridge.get_current_menu_items().any(func(r): return r["text"] == "New Game"), 3000)
	bridge.activate_modal_item(bridge.get_current_menu_items().map(func(r): return r["text"]).find("New Game"))
	_until(func(): return not bridge.is_game_running() and int(bridge.get_menu_mode()) == 2, 9000)
	bridge.launch_hero_game(SAVE, 0, true)
	OS.delay_msec(500)
	_check(_until(_safe, 20000), "loaded")
	OS.delay_msec(300)
	_peace()


func _init() -> void:
	tmp = OS.get_cache_dir().path_join("d1de_mushroom_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	var home := OS.get_environment("HOME").path_join(HOME)
	for f in ["single_%d.hsv" % SAVE, "diablo.ini"]:
		DirAccess.copy_absolute(home.path_join(f), tmp.path_join(f))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(home)
	_test()
	bridge.quit_engine()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	for dir in [tmp.path_join("before_leave"), tmp]:
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)
	quit(1 if _fails > 0 else 0)


func _test() -> void:
	_until(func(): return int(bridge.get_menu_mode()) in [1, 2], 20000)
	if int(bridge.get_menu_mode()) == 1:
		bridge.menu_select_single_player()
		_until(func(): return int(bridge.get_menu_mode()) == 2, 5000)
	bridge.launch_hero_game(SAVE, 0, false)
	_until(_safe, 20000)
	_dev(GOD)
	_dev(SPELLS)
	bridge.bind_spell_hotkey(TELEPORT, 1, 0)
	_dev(QUEST, 1)
	_dev(LEVEL_SEED, 7 * 100 + 9)        # the same Caves every time
	_dev(RESTART, 9)
	_go(9)
	_check(_full(), "a fresh patch")
	_open()
	_check(not _full() and _on_floor() == 1, "it gives the mushroom, once")
	_go(0)
	_go(9)
	_check(not _full() and _on_floor() == 1, "left lying there: it lies there still, and the patch gives no second one")
	_near()
	_take()
	_check(_in_bag() == 1, "taken")
	_go(0)
	_go(9)
	_check(not _full() and _in_bag() == 1, "in the bag: no second one")
	_dev(STRIP)
	_check(_in_bag() == 0 and not _full(), "it is lost")
	_leave_and_load()
	_check(_full(), "a save without it: the patch has one again")
	_open()
	_check(not _full() and _on_floor() == 1, "and gives it")
	_take()
	_dev(STRIP)
	_go(0)
	_go(9)
	_check(_full(), "lost again, away and back: the same")
	_open()
	_take()
	_go(0)
	_dev(TALK, 2)
	_check(_until(func(): return _in_bag() == 0, 3000), "Adria has it")
	for i in 3:
		bridge.send_key_event(KEY_ESC, true)
		bridge.send_key_event(KEY_ESC, false)
		OS.delay_msec(200)
	_go(9)
	_check(not _full() and _on_floor() == 0, "she needs no other")
