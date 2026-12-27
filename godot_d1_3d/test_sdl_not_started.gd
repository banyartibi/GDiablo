extends SceneTree

# Engine-driven (run_tests.sh --all). SDL-free core, plan item 87: the game runs without SDL. A test hero
# is loaded into its level, then:
#   - no SDL library is loaded into the process (scripts/check_no_sdl.sh checks the built library itself),
#   - it copies out no picture of the game, also for a player whose file still says the old Legacy mode (plan item 90),
#   - the frame rate stays bounded (SDL's present used to slow the engine loop down; now dx.cpp does),
#   - the settings of the old display modes and of the HD art are gone, from the menu and from the stored file,
#   - so are the settings of the engine's own window; what an original DevilutionX stored for them stays in the file
#     and has no effect: the big map is drawn in the engine's picture size, so 1080 lines would make it tiny.
# Runs on a temp copy of one save and diablo.ini (D1DE_SAVE_DIR, D1DE_CONFIG_DIR); the real ones are only read.
# needs-local: godot_d1_3d/bin

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SAVE := 50 # BitiAutoTest_1, a test-hero clone
const MENU_MAIN := 1
const MENU_HERO_SELECT := 2
const WINDOW_LINES := ["Width=1920", "Height=1080", "Fullscreen=0", "Fit to Screen=0", "Scaling Quality=1", "Integer Scaling=1"]
const MAX_FPS := 600.0 # about 500 with SDL's present and Frame Rate Control = None (measured 2026-12-22)

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(20)
	return cond.call()


func _entry_names(bridge: Object, category := "Definitive Edition") -> Array:
	for cat in bridge.get_settings_categories():
		if str(cat.get("name", "")) == category:
			return bridge.get_settings_entries(int(cat.get("id", 0))).map(func(e: Dictionary) -> String: return str(e.get("name", "")))
	return []


func _init() -> void:
	var save_file := "single_%d.hsv" % SAVE
	var tmp := OS.get_cache_dir().path_join("d1de_sdl_not_started_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join(save_file), tmp.path_join(save_file))
	var ini := FileAccess.get_file_as_string(MPQ_DIR.path_join("diablo.ini"))
	var out := FileAccess.open(tmp.path_join("diablo.ini"), FileAccess.WRITE)
	var gone := ["Mode Switch", "AI Tile Upscaler="]
	var kept := Array(ini.split("\n")).filter(func(l: String) -> bool: return not gone.any(func(g: String) -> bool: return l.begins_with(g)))
	var stored := "\n".join(kept).replace("Display Mode=1", "Display Mode=0")
	for line in WINDOW_LINES:
		stored = RegEx.create_from_string("(?m)^%s=.*$" % line.get_slice("=", 0)).sub(stored, line)
	out.store_string(stored)
	out.close()
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)

	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_MAIN, 20000), "main menu reached")
	var names := _entry_names(bridge)
	for n in ["Display Mode", "Display Mode Switch", "AI Tile Upscale Model"]:
		_check(not names.has(n), "no setting called %s" % n)
	for n in ["Soft Torchlight", "Upscaler", "3D Surface Relief", "Wet Floor", "Definitive Effects"]:
		_check(names.has(n), "%s is still a setting" % n)
	var graphics := _entry_names(bridge, "Graphics")
	for n in ["Resolution", "Fullscreen", "Fit to Screen", "Scaling Quality", "Integer Scaling"]:
		_check(not graphics.has(n), "no setting called %s" % n)
	_check(graphics.has("V-Sync") and graphics.has("Zoom"), "V-Sync and Zoom are still settings")
	bridge.save_settings()
	var saved := FileAccess.get_file_as_string(tmp.path_join("diablo.ini"))
	_check(saved.contains("Surface Relief Mode=") and not gone.any(func(g: String) -> bool: return saved.contains(g)), "the stored file has neither switch key nor tile upscaler")
	_check(WINDOW_LINES.all(func(l: String) -> bool: return saved.contains("\n" + l)), "what the original stored for its window is still in the file")
	for m in ["get_d1de_display_mode", "get_resurrected_display_mode", "get_mode_switch_key", "get_d1de_tile_model", "set_vanilla_hud_hidden"]:
		_check(not bridge.has_method(m), "the bridge has no %s" % m)

	bridge.menu_select_single_player()
	_check(_wait_until(func(): return int(bridge.get_menu_mode()) == MENU_HERO_SELECT, 5000), "hero select reached")
	bridge.launch_hero_game(SAVE, 0, true)
	_check(_wait_until(func(): return bridge.is_game_running() and not bridge.is_level_loading(), 15000), "the game runs")
	OS.delay_msec(1000)
	_check(int(bridge.get_frame_height()) == 480, "the engine's picture has 480 lines, whatever is stored (%d)" % int(bridge.get_frame_height()))

	var first_id := int(bridge.get_frame_id())
	var start := Time.get_ticks_usec()
	OS.delay_msec(3000)
	var fps := float(int(bridge.get_frame_id()) - first_id) * 1e6 / float(Time.get_ticks_usec() - start)
	_check(fps >= 20.0 and fps <= MAX_FPS, "20..%d frames per second (%.0f)" % [int(MAX_FPS), fps])

	var bytes: PackedByteArray = bridge.get_frame_bytes()
	first_id = int(bridge.get_frame_id())
	_check(_wait_until(func(): return int(bridge.get_frame_id()) > first_id + 120, 10000), "120 frames later")
	_check(bridge.get_frame_bytes() == bytes, "the engine copies out no picture of the game")

	var maps := ""
	var maps_file := FileAccess.open("/proc/self/maps", FileAccess.READ) # its length reads as 0: go line by line
	while maps_file != null and not maps_file.eof_reached():
		maps += maps_file.get_line() + "\n"
	_check(maps.contains("libdiablo"), "the process's libraries can be read")
	_check(not maps.contains("libSDL"), "no SDL library is loaded")

	bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("No SDL: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
