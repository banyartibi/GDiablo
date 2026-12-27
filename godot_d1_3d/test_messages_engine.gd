extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 90, stage 2: what the game says reaches Godot. The message queue runs
# out by itself (no frame of the engine draws it), get_messages() hands out the current screen message and the log, and
# a new or loaded game starts a new session.
# Runs on a temp copy of one save and diablo.ini. Needs a _DEBUG core (dev_debug_command 6 and 7).
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone
const SHOW_MESSAGE := 6
const PLAYER_LINE := 7
const EMSG_SHRINE_MYSTERIOUS := 12
const SHRINE_TEXT := "Some are weakened as one grows strong"
const PAUSE_MENU := 1
const SAVE_GAME := 0
const NEW_GAME := 2
const LOAD_GAME := 3
const KEY_ESC := 4194305

var _fails := 0
var _bridge


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(10)
	return cond.call()


# The bridge answers {} while it is not safe to read; a test needs the next real answer.
func _messages(after_id := 0) -> Dictionary:
	var found := {}
	_wait_until(func(): found.merge(_bridge.get_messages(after_id), true); return not found.is_empty(), 5000)
	return found


func _texts(after_id := 0) -> Array:
	return _messages(after_id).get("entries", []).map(func(e): return e["text"])


# The engine's first Esc takes a message away, so the menu waits for an empty screen.
func _open_menu_and_choose(item: int, what: String) -> void:
	_wait_until(func(): return int(_messages()["screen_id"]) == 0, 5000)
	_bridge.send_key_event(KEY_ESC, true)
	_bridge.send_key_event(KEY_ESC, false)
	_check(_wait_until(func(): return int(_bridge.get_modal_type()) == PAUSE_MENU, 5000), "the game menu is open (%s)" % what)
	_bridge.activate_modal_item(item)


func _start_game() -> void:
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 1, 20000)
	_bridge.menu_select_single_player()
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 2, 5000)
	_bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return _bridge.is_game_running() and not _bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(500)


# The 1996 help screen and the engine's chat log are gone, their keys and pad buttons with them.
func _no_help_screen_and_chat_log() -> void:
	var names: Array = []
	for cat in _bridge.get_settings_categories():
		for e in _bridge.get_settings_entries(int(cat["id"])):
			names.append(str(e.get("name", "")))
	_check(names.has("Hide Info Screens") and names.has("Game info"), "the binding lists are read (%d entries)" % names.size())
	_check(not names.has("Help") and not names.has("Chat Log"), "neither Help nor Chat Log can be bound")
	for key in [KEY_F1, KEY_L]:
		_bridge.send_key_event(key, true)
		_bridge.send_key_event(key, false)
		OS.delay_msec(300)
		_check(not _bridge.is_modal_active(), "key %d opens nothing" % key)
		if _bridge.is_modal_active():
			_bridge.send_key_event(KEY_ESC, true)
			_bridge.send_key_event(KEY_ESC, false)
			OS.delay_msec(300)


func _init() -> void:
	var tmp := OS.get_cache_dir().path_join("d1de_messages_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % SAVE), tmp.path_join("single_%d.hsv" % SAVE))
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	OS.set_environment("D1DE_DEV_WARP", "1")
	_bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(_bridge)
	if not _bridge.has_method("get_messages"):
		_check(false, "the bridge has get_messages()")
		quit(1)
		return
	_check(_bridge.get_messages(0).is_empty(), "no game: no answer")
	_bridge.init_engine(MPQ_DIR)
	_start_game()

	_no_help_screen_and_chat_log()

	var first := _messages()
	_check(int(first.get("screen_id", -1)) == 0 and str(first.get("screen_text", "?")) == "", "nothing is said at the start")
	_check(_bridge.dev_debug_command(SHOW_MESSAGE, EMSG_SHRINE_MYSTERIOUS), "a shrine speaks")
	_check(_wait_until(func(): return int(_messages()["screen_id"]) > 0, 1000), "its message is there within a second")
	var shown := _messages()
	var shrine_id := int(shown["screen_id"])
	_check(str(shown["screen_text"]) == SHRINE_TEXT, "with its text (%s)" % shown["screen_text"])
	var left := int(shown["screen_left_ms"])
	_check(left > 0 and left <= 3500, "and the time it stays (%d ms)" % left)
	var entries: Array = shown["entries"]
	_check(entries.size() == 1 and int(entries[0]["id"]) == shrine_id and int(entries[0]["kind"]) == 0
		and str(entries[0]["text"]) == SHRINE_TEXT and int(entries[0]["age_ms"]) < 2000, "the log holds it once")
	_check(_messages(shrine_id)["entries"].is_empty(), "and not for one who knows it")
	OS.delay_msec(left + 200)
	_check(int(_messages()["screen_id"]) == 0, "it is gone when its time is up, with nobody drawing it")
	_check(_texts() == [SHRINE_TEXT], "the log keeps it")

	_check(_bridge.dev_debug_command(PLAYER_LINE, 0), "a line for the player")
	_check(_wait_until(func(): return _texts(shrine_id) == ["test line"], 1000), "comes as a new entry")
	var line: Dictionary = _messages(shrine_id)["entries"][0]
	_check(int(line["kind"]) == 1 and int(line["id"]) > shrine_id, "of its own kind")
	_check(int(_messages()["screen_id"]) == 0, "and not as a screen message")

	_open_menu_and_choose(SAVE_GAME, "save")
	_check(_wait_until(func(): return str(_messages()["screen_text"]) == "Game saved", 10000), "saving says so")
	_check(_texts(int(line["id"])) == ["Game saved"], "the log has it once and no \"Saving\" (%s)" % [_texts(int(line["id"]))])

	var session := int(_messages()["session"])
	var last_id := int(_messages()["entries"][-1]["id"])
	_open_menu_and_choose(LOAD_GAME, "load")
	_check(_wait_until(func(): return int(_messages()["session"]) > session, 15000), "a loaded game is a new session")
	_check(_texts().is_empty(), "with an empty log (%s)" % [_texts()])
	session = int(_messages()["session"])
	_bridge.dev_debug_command(PLAYER_LINE, 0)
	_check(_wait_until(func(): return _texts() == ["test line"], 2000), "that fills again")
	_check(int(_messages()["entries"][0]["id"]) > last_id, "the ids go on rising")

	_open_menu_and_choose(NEW_GAME, "leave")
	_check(_wait_until(func(): return not _bridge.is_game_running(), 15000), "the game is left")
	_check(_bridge.get_messages(0).is_empty(), "no answer outside a game")
	_start_game()
	_check(int(_messages()["session"]) > session and _texts().is_empty(), "the next game is a new session")

	_bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("messages: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
