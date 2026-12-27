extends SceneTree

## Engine probe (plan item 87, Task 5): the engine side of the paths the Godot main menu uses still works
## after the classic DiabloUI screens were removed: Credits returns to a main menu that still answers,
## Single player reaches hero select, a new hero is created and started into Town. Loading an existing hero is
## the HUD soak's job (SOAK_SAVES).
##
## It writes a new save, so never run it bare: scripts/probe_menu_paths.sh copies the saves and diablo.ini
## into a temp folder (D1DE_SAVE_DIR, D1DE_CONFIG_DIR) and checks afterwards that the player's own files are
## unchanged. Prints PASS/FAIL lines and a [PROBE] result line.
##
## The new hero is created BEFORE any hero-list call: the engine must find the taken save slots itself
## (until 2026-12-22 create_hero took slot 0 then and overwrote that hero).

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const PROBE_NAME = "ProbeMenuTmp"
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var waited := 0
	while waited < max_ms:
		if cond.call():
			return true
		OS.delay_msec(20)
		waited += 20
	return cond.call()


func _init() -> void:
	if not ClassDB.class_exists("DiabloBridge"):
		print("FAIL: DiabloBridge not found")
		quit(1)
		return
	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_check(_wait_until(func(): return bridge.is_engine_ready(), 8000), "engine ready")
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 15000), "main menu reached")

	bridge.menu_show_credits()
	OS.delay_msec(500)
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 5000),
		"credits return to the main menu")

	bridge.menu_select_single_player()
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000),
		"the main menu still answers after credits: single player reaches hero select")

	# The taken slots come from the save folder, not from get_hero_list(): no list call may run before
	# create_hero, or the engine's own slot scan is not what is being tested.
	var save_dir := OS.get_environment("D1DE_SAVE_DIR")
	if save_dir.is_empty():
		print("FAIL: D1DE_SAVE_DIR is not set; run scripts/probe_menu_paths.sh")
		bridge.quit_engine()
		quit(1)
		return
	var taken := {}
	for f in DirAccess.get_files_at(save_dir):
		if f.begins_with("single_") and f.ends_with(".hsv"):
			taken[int(f.trim_prefix("single_").trim_suffix(".hsv"))] = true
	_check(taken.has(0), "the temp save folder has a hero in slot 0 (%d saves)" % taken.size())
	_check(bool(bridge.create_hero(PROBE_NAME, 0)), "create_hero(%s, Warrior) before any hero-list call" % PROBE_NAME)
	var save := -1
	for h in bridge.get_hero_list():
		if String(h["name"]) == PROBE_NAME:
			save = int(h["save_num"])
	_check(save >= 0, "the new hero is in the hero list (save %d)" % save)
	_check(not taken.has(save), "the new hero got a free save slot, not an existing hero's (save %d)" % save)

	if save >= 0:
		bridge.launch_hero_game(save, 0, false)
		_check(_wait_until(func(): return bridge.is_game_running(), 10000), "the new hero's game runs")
		_check(_wait_until(func(): return not bridge.is_level_loading(), 5000), "its first level finished loading")
		_check(int(bridge.get_current_level()) == 0, "the new hero starts in Town (level %d)" % int(bridge.get_current_level()))

	print("[PROBE] menu paths: %s (%d failed)" % ["OK" if _fails == 0 else "FAILED", _fails])
	bridge.quit_engine()
	quit(0 if _fails == 0 else 1)
