extends Node

## The main scene of a test export (preset "Windows test", feature "suites", plan item 22). An exported game does not take
## Godot's "-s res://test_x.gd": this hands the running SceneTree over to that script, as "-s" does in the editor's program.
## Behind "--" it takes D1DE_NAME=value: a suite that starts a second process cannot give it an environment of its own there.


func _ready() -> void:
	_hand_over.call_deferred(get_tree(), OS.get_cmdline_args())


static func suite_in(args: PackedStringArray) -> String:
	var at := maxi(args.find("-s"), args.find("--script"))
	if at < 0 or at + 1 >= args.size():
		return ""
	return args[at + 1] if args[at + 1].begins_with("res://") else "res://" + args[at + 1]


static func _hand_over(tree: SceneTree, args: PackedStringArray) -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("D1DE_") and word.contains("="):
			OS.set_environment(word.get_slice("=", 0), word.substr(word.find("=") + 1))
	var suite := suite_in(args)
	if suite == "" or not ResourceLoader.exists(suite):
		printerr("FAIL: no suite: ", suite)
		tree.quit(2)
		return
	tree.unload_current_scene()
	var script: Script = load(suite)
	tree.set_script(script)            # runs its _init(), where many suites do all their work
	if script.get_script_method_list().any(func(m): return m["name"] == "_initialize"):
		tree.call(&"_initialize")
