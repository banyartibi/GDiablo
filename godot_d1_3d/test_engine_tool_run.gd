@tool
extends SceneTree

# Engine-driven (run_tests.sh --all). SDL-free core, plan item 87, Task 6: the sprite exporter and the other
# headless engine tools run inside Godot (DiabloBridge.start_tool_run), not in a standalone devilutionx program.
# needs-local: godot_d1_3d/bin
# needs-local: scratch/raw_sprites
#
# 1. scripts/lib/engine_tool_run.sh hands the engine's own exit status on (64 = a flag without its argument).
# 2. start_tool_run("--remaster-assets") exports into a temporary D1DE_REPO_ROOT. The exporter skips every sheet
#    folder that is not empty, so the temporary root holds a placeholder for all sheets but three, and only those
#    three are written. The folder names come from the real scratch/raw_sprites, which is only listed.

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const SHEETS: Array[String] = ["towners_animals_cow", "towners_drunk_twndrunk", "towners_butch_deadguy"]
const RUN_TIMEOUT_MS := 60000

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _pngs(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".png"):
			out.append(f)
	out.sort()
	return out


func _remove_tree(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _init() -> void:
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()

	var out: Array = []
	var status := OS.execute(repo.path_join("scripts/lib/engine_tool_run.sh"),
		["--data-dir", MPQ_DIR, "--", "--remaster-monster"], out, true)
	_check(status == 64, "engine_tool_run.sh exits with the engine's status (64 expected, got %d)" % status)

	var real_raw := repo.path_join("scratch/raw_sprites")
	var tmp_root := OS.get_cache_dir().path_join("d1de_tool_run_%d" % OS.get_process_id())
	var tmp_raw := tmp_root.path_join("scratch/raw_sprites")
	for sheet in DirAccess.get_directories_at(real_raw):
		if SHEETS.has(sheet):
			continue
		DirAccess.make_dir_recursive_absolute(tmp_raw.path_join(sheet))
		FileAccess.open(tmp_raw.path_join(sheet).path_join("placeholder"), FileAccess.WRITE).close()
	OS.set_environment("D1DE_REPO_ROOT", tmp_root)

	var bridge: Object = ClassDB.instantiate("DiabloBridge")
	if not bridge.has_method("start_tool_run"):
		_check(false, "DiabloBridge.start_tool_run exists")
	else:
		root.add_child(bridge)
		var args := PackedStringArray(["--remaster-assets"])
		_check(bridge.start_tool_run(MPQ_DIR, args), "start_tool_run starts the engine")
		_check(not bridge.start_tool_run(MPQ_DIR, args), "a second start_tool_run is refused")
		var waited := 0
		while bridge.is_engine_running() and waited < RUN_TIMEOUT_MS:
			OS.delay_msec(50)
			waited += 50
		_check(not bridge.is_engine_running(), "the run ends by itself (%d ms)" % waited)
		_check(int(bridge.get_engine_exit_status()) == 0, "exit status 0 (got %d)" % int(bridge.get_engine_exit_status()))
		for sheet in SHEETS:
			var want := _pngs(real_raw.path_join(sheet))
			_check(want.size() > 0 and _pngs(tmp_raw.path_join(sheet)) == want,
				"%s: the %d expected frames were written" % [sheet, want.size()])
		_check(DirAccess.get_directories_at(tmp_root.path_join("scratch")) == PackedStringArray(["raw_sprites"]),
			"the export writes the game's own sprites only, no second folder")
		bridge.quit_engine()

	_remove_tree(tmp_root)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(0 if _fails == 0 else 1)
