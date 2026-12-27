extends SceneTree

# Engine-driven (run_tests.sh --all). SDL-free core, plan item 87, Task 10: without DIABDAT.MPQ the engine reports
# why it stops through take_fatal_error() and then asks to quit. (It used to open an SDL message box.)
# needs-local: godot_d1_3d/bin

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	# An empty game folder, and no other folder the engine would search for its archives.
	var dir := OS.get_environment("HOME") + "/.cache/d1de_missing_mpq_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	for env in ["D1DE_SAVE_DIR", "D1DE_CONFIG_DIR", "XDG_DATA_DIRS"]:
		OS.set_environment(env, dir)

	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(dir)
	var waited := 0
	while not bridge.is_quit_requested() and waited < 500:
		OS.delay_msec(20)
		waited += 1

	_check(bridge.is_quit_requested(), "the engine asks to quit")
	var text: String = bridge.take_fatal_error()
	print("message: " + text.replace("\n", " | "))
	# The words follow the system's language; the file name does not.
	_check(text.to_lower().contains("diabdat.mpq"), "the message names the missing archive")
	_check(bridge.take_fatal_error() == "", "it is handed out once")
	_check(bridge.get_engine_exit_status() == 1, "exit status 1")

	bridge.quit_engine()
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)
	print("missing mpq error: %s" % ("OK" if _fails == 0 else "%d failed" % _fails))
	quit(1 if _fails > 0 else 0)
