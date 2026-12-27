extends SceneTree

# The project's own HUD is the only one (R-5; since plan item 90 in both looks), and an open menu panel owns the
# keyboard. Engine-free: the receiver outside the tree, and its source text.

const Receiver = preload("res://scripts/bridge_receiver.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

func _initialize() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/bridge_receiver.gd")
	var key_h := RegEx.create_from_string("KEY_H\\b")
	check("old gothic HUD no longer instanced", not src.contains("scenes/" + "hud/") and not src.contains("modern_hud"))
	check("one in-game view: no display modes left", not src.contains("DisplayMode") and not src.contains("display_mode"))
	check("H switch retired (no KEY_H)", key_h.search(src) == null)
	check("modern_hud_enabled retired", not src.contains("modern_hud_enabled"))
	check("new HUD root instanced", src.contains("res://scenes/ui/hud_root.tscn"))

	# R-5b final review (C1/C2): while a panel of ours is up it owns the keyboard. Raw keys must not reach the engine:
	# its hidden game menu and gold dialog would handle the same keys a second time (arrows + Enter behind the options
	# panel could activate the engine's "Quit Game"). The deliberate game-menu ESC forward is a bridge action.
	var receiver: Node3D = Receiver.new()
	check("gate: no panel yet -> keys flow to the engine", not receiver.modal_panel_owns_keyboard())
	receiver.modal_root = Control.new()
	check("gate: a panel showing -> the panel owns the keyboard", receiver.modal_panel_owns_keyboard())
	receiver.modal_root.visible = false
	check("gate: panel closed -> keys flow to the engine", not receiver.modal_panel_owns_keyboard())
	receiver.modal_root.free()
	receiver.free()

	# Plan item 13 (2026-12-09): the row menu (shop) consumes only navigation keys, so G reaches _unhandled_input while a
	# panel is open; the look must not switch behind it, and no key may go on to the engine.
	var g_at := src.find("KeyMap.action_for(event) == \"look\"")
	var g_region := src.substr(g_at, 600) if g_at >= 0 else ""
	check("G is gated by the panel", g_region.contains("modal_panel_owns_keyboard()") and g_region.contains("toggle_graphics_style"))
	check("the raw key forward is gated by the panel", src.contains("if event is InputEventKey and modal_panel_owns_keyboard():"))

	print("test_ui_hud_mode: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
