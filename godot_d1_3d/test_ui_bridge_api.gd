extends SceneTree

# R-5 bridge API (plan 2026-12-06-r5-new-hud.md, Task 6): the three methods the new HUD needs exist on the
# compiled DiabloBridge. Needs the locally built extension, so CI skips it.
# needs-local: godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _initialize() -> void:
	check("DiabloBridge class loaded", ClassDB.class_exists("DiabloBridge"))
	for m in ["set_ui_panels", "get_ui_panels", "get_hud_state_hashes"]:
		check("DiabloBridge has %s" % m, ClassDB.class_has_method("DiabloBridge", m))
	print("test_ui_bridge_api: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
