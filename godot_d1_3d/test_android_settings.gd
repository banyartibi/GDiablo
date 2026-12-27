extends SceneTree

# What the project sets for the phone alone. A setting with ".android" behind its name wins there, on the PC the plain one stays.
#
# The screen reader's bridge (AccessKit) is off on the phone: Android's own thread asks it for the picture's description while the
# game's thread rewrites it, without a lock, and the game ends with SIGSEGV in accesskit_android_adapter_create_accessibility_node_info
# (owner's phone, 0.1.0, 2026-12-27). "accessibility_support" does not help: Godot reads it after the bridge was made.

const DRIVER := &"accessibility/general/accessibility_driver"

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _on(features: Array) -> String:
	return str(ProjectSettings.get_setting_with_override_and_custom_features(DRIVER, PackedStringArray(features)))


func _init() -> void:
	_check(_on(["android", "mobile"]) == "dummy", "no screen reader bridge on the phone (%s)" % _on(["android", "mobile"]))
	for pc in [["linux", "linuxbsd", "pc"], ["windows", "pc"]]:
		_check(_on(pc) == "accesskit", "the PC keeps it: %s (%s)" % [pc[0], _on(pc)])
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
