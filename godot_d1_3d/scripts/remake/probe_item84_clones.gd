extends SceneTree

# Item 84 probe (2026-12-16): the owner's exact clone-load path, live, off-screen.
# The owner reported the 24 test heroes "did not work" and guessed the saves were made "for a Normal game not
# hellfire". diablo.ini says [GameMode] Game=2 (Diablo) while the bridge always starts the engine with --hellfire
# (render_bridge.cpp), so this probe measures what the owner's session actually does:
#   1. boot: log is_hellfire() and the menu mode;
#   2. wait for the engine's main menu (mode 1), press SINGLE PLAYER, time how long CharacterSelect (mode 2)
#      takes - the Remake UI (remake_character_select.refresh_hero_list) allows only 300 ms before falling back
#      to the cached (initially empty) hero list;
#   3. dump the clone rows of the hero list, especially has_saved - _on_play_requested passes it as load_saved,
#      and load_saved=false makes the engine start a NEW DUNGEON instead of continuing the clone's save;
#   4. launch_hero_game(62, 0, has_saved) - slot 62 = BitiAutoTest_13, level 13 (Hell) - and log where the hero
#      ends up (expect level 13 at the arrival cell, not a fresh Town);
#   5. dev_load_save_slot(66) - slot 66 = BitiAutoTest_17, Hive, a Hellfire-only level (the app_fatal candidate
#      if the session were really in Diablo mode).
# Run it only through scripts/probe_item84_clones.sh: it backs up the save dir and restores it afterwards,
# because the engine rewrites the loaded slots on exit.

var ctrl = null
var bridge = null
var started := false


func _initialize() -> void:
	ctrl = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(ctrl)


func _process(_delta: float) -> bool:
	if started or ctrl == null or not is_instance_valid(ctrl):
		return false
	if ctrl.diablo_bridge == null or not ctrl.diablo_bridge.is_engine_ready():
		return false
	started = true
	_run.call_deferred()
	return false


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _run() -> void:
	bridge = ctrl.diablo_bridge
	await _wait(3.0)
	print("[PROBE] is_hellfire=", bridge.is_hellfire(), " menu_mode=", bridge.get_menu_mode())

	# The engine's main-menu dialog (mode 1). GodotBridgeMainMenuDialog clears the pending result on entry, so a
	# SINGLE PLAYER pressed before it opens is lost: wait for the menu, then press.
	var t0 := Time.get_ticks_msec()
	var mode: int = bridge.get_menu_mode()
	while mode != 1 and Time.get_ticks_msec() - t0 < 30000:
		await _wait(0.25)
		mode = bridge.get_menu_mode()
	print("[PROBE] ms_to_main_menu=", Time.get_ticks_msec() - t0, " mode=", mode)
	if mode != 1:
		print("[PROBE] FAIL: engine never reached the main menu")
		quit(1)
		return

	# SINGLE PLAYER, like the owner's click; time until the character-select dialog opens (UI budget: 300 ms).
	t0 = Time.get_ticks_msec()
	bridge.menu_select_single_player()
	mode = bridge.get_menu_mode()
	var ui_ready_at := -1
	while Time.get_ticks_msec() - t0 < 20000:
		await _wait(0.05)
		mode = bridge.get_menu_mode()
		if mode == 2:
			ui_ready_at = Time.get_ticks_msec() - t0
			break
	print("[PROBE] ms_to_character_select=", ui_ready_at, " mode=", mode)
	if mode != 2:
		print("[PROBE] FAIL: character select never opened")
		quit(1)
		return

	# The hero list exactly as refresh_hero_list() fetches it (menu mode 2, scan-safe).
	var heroes: Array = bridge.get_hero_list()
	print("[PROBE] heroes_listed=", heroes.size())
	var target := {}
	for h in heroes:
		var slot: int = int(h.get("save_num", -1))
		if slot in [4, 50, 62, 66, 73]:
			print("[PROBE] hero slot=%d name=%s class=%s level=%d has_saved=%s" % [slot, str(h.get("name", "?")),
				str(h.get("class_name", "?")), int(h.get("level", -1)), str(h.get("has_saved"))])
		if slot == 62:
			target = h
	if target.is_empty():
		print("[PROBE] FAIL: slot 62 (BitiAutoTest_13) not in the hero list")
		quit(1)
		return

	# The owner's exact call from _on_play_requested: (save_num, difficulty, has_saved).
	var has_saved := bool(target.get("has_saved", false))
	print("[PROBE] launch slot=62 difficulty=0 has_saved=", has_saved)
	bridge.launch_hero_game(62, 0, has_saved)
	var settled := false
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await _wait(0.25)
		if bridge.is_game_running() and not bridge.is_level_loading():
			settled = true
			break
	var p: Dictionary = bridge.get_player_continuous_pos()
	print("[PROBE] after_launch running=", bridge.is_game_running(), " level=", bridge.get_current_level(),
		" settled=", settled, " hero=(%.1f,%.1f)" % [float(p.get("pos_x", 0.0)), float(p.get("pos_y", 0.0))],
		" hp=", bridge.get_player_hp(), " char_level=", bridge.get_player_level())

	# A Hellfire-only level through the in-game load path (the one clone_verify used, 24/24 OK on Dec 16).
	bridge.dev_load_save_slot(66)
	var settled2 := false
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await _wait(0.25)
		if bridge.get_current_level() == 17 and not bridge.is_level_loading():
			settled2 = true
			break
	print("[PROBE] after_hive_load level=", bridge.get_current_level(), " settled=", settled2)
	print("[PROBE] done")
	quit(0)