extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 154 (owner, 2026-12-30): "Gharbad the Weak attacks before he has said his say". The game of 1996
# asks whether the speech is still heard and lets him fight when it is over; Godot plays the sounds, and the answer was always no.
# The same question stands before Snotspill's, Zhar's, Lazarus's and the Warlord's fight, and before Lachdanan's death.
# Runs on a hero of its own in a temp folder.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const HERO := "Listener"
const GOD := 4
const BRING := 28                 # a monster to the hero's side
const QUEST := 38                 # the quest is there, before its level is made
const SPEAK := 39                 # monster * 1000 + speech: he says it now
const SPEECH := 4                 # D1AudioEvent::STREAM_PLAY
const STANDS := 0
const FIGHTS := [4, 7, 8, 9, 10, 12, 14]    # MonsterMode: any blow, shot or charge; Zhar fades away
# quest, level, whose, his last words
const SPEAKERS := [[2, 4, "Gharbad", 147], [3, 8, "Zhar", 149]]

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
	tmp = OS.get_cache_dir().path_join("d1de_speech_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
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


func _named(name: String) -> Dictionary:
	for m: Dictionary in bridge.get_active_monsters_data():
		if m["name"].contains(name):
			return m
	return {}


func _run() -> void:
	_wait_until(func(): return int(bridge.get_menu_mode()) == 1, 20000)
	bridge.menu_select_single_player()
	_wait_until(func(): return int(bridge.get_menu_mode()) == 2, 5000)
	bridge.create_hero(HERO, 0)
	var his := func() -> Array: return bridge.get_hero_list().filter(func(h): return h["name"] == HERO)
	_wait_until(func(): return not his.call().is_empty(), 5000)
	bridge.launch_hero_game(int(his.call()[0]["save_num"]), 0, false)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading() and _hero() != Vector2i.ZERO, 15000), "the game runs")
	bridge.dev_debug_command(GOD, 0)
	for s: Array in SPEAKERS:
		_speaks_first(s[0], s[1], s[2], s[3])


func _speaks_first(quest: int, level: int, name: String, words: int) -> void:
	bridge.dev_debug_command(QUEST, quest)
	OS.delay_msec(200)
	bridge.dev_warp_to_level(level)
	_wait_until(func(): return not bridge.is_level_loading() and int(bridge.get_current_level()) == level and _hero() != Vector2i.ZERO, 15000)
	OS.delay_msec(400)
	var he := _named(name)
	_check(not he.is_empty(), "%s is on level %d" % [name, level])
	if he.is_empty():
		return
	var id := int(he["id"])
	bridge.dev_debug_command(BRING, id)
	OS.delay_msec(300)
	var mode := func() -> int: return int(_named(name).get("mode", -1))
	_check(mode.call() == STANDS, "%s waits to be spoken to (mode %d)" % [name, mode.call()])
	bridge.poll_audio_events()
	bridge.dev_debug_command(SPEAK, id * 1000 + words)
	var speaks := func() -> bool:
		for e: Dictionary in bridge.poll_audio_events():
			if int(e["type"]) == SPEECH:
				return true
		return false
	_check(_wait_until(speaks, 3000), "%s speaks" % name)
	var from := Time.get_ticks_msec()
	_check(_wait_until(func(): return mode.call() in FIGHTS, 60000), "%s fights in the end" % name)
	var after := Time.get_ticks_msec() - from
	_check(after > 4000, "%s says his say before he does (%d ms)" % [name, after])
