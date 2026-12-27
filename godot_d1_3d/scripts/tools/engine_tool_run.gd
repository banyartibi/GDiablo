extends SceneTree

## Runs one headless engine tool (--remaster-assets, --remaster-monster <prefix>, ...) inside
## Godot and exits with the engine's status. It replaces the standalone devilutionx program (plan item 87).
## Use scripts/lib/engine_tool_run.sh, which sets the library paths:
##   godot --headless --path godot_d1_3d -s res://scripts/tools/engine_tool_run.gd -- [--data-dir <dir>] <engine args>

const POLL_FPS := 20 ## a headless main loop has no vsync and would otherwise spin a whole core

var _bridge: Object


func _init() -> void:
	Engine.max_fps = POLL_FPS
	var args := OS.get_cmdline_user_args()
	var data_dir := ""
	if args.size() >= 2 and args[0] == "--data-dir":
		data_dir = args[1]
		args = args.slice(2)
	if args.is_empty():
		printerr("[engine_tool_run] no engine arguments")
		quit(2)
		return
	if not ClassDB.class_exists("DiabloBridge"):
		printerr("[engine_tool_run] the DiabloBridge extension did not load; run ./build_gdextension.sh")
		quit(2)
		return
	_bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(_bridge)
	if not _bridge.start_tool_run(data_dir, args):
		printerr("[engine_tool_run] the engine did not start")
		quit(2)


func _process(_delta: float) -> bool:
	if _bridge != null and not _bridge.is_engine_running():
		quit(int(_bridge.get_engine_exit_status()))
	return false
