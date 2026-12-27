extends SceneTree

# Plan item 88: "Show FPS" is Off, Short ("60 FPS") or Long (where a frame's time goes). Whether it shows is the engine's own
# setting, as before; how much it says is kept in user://d1de_view.cfg.

const FpsLine := preload("res://scripts/platform/fps_line.gd")
const FrameClock := preload("res://scripts/platform/frame_clock.gd")
const FILE := "user://test_fps_line.cfg"

var _failed := false


func _check(ok: bool, what: String) -> void:
	print(("  PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_failed = true


class Host extends Node:
	var line := 0
	func get_fps_line() -> int: return line
	func set_fps_line(v: int) -> void: line = v


func _initialize() -> void:
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	FpsLine.path = FILE
	FpsLine.load_choice()
	_check(not FpsLine.long, "short, until the player wants more")
	var cfg := ConfigFile.new()
	cfg.set_value("view", "look", 1)
	cfg.save(FILE)
	FpsLine.choose(FpsLine.LONG)
	FpsLine.long = false
	FpsLine.load_choice()
	cfg.load(FILE)
	_check(FpsLine.long and cfg.get_value("view", "look") == 1, "the choice is kept beside the others")
	FpsLine.choose(FpsLine.OFF)
	_check(FpsLine.long, "switched off, it knows which one it was")

	var sum := FrameClock.Sum.new()
	for ms: float in [16.0, 41.6, 17.0]:
		sum.add(ms / 1000.0, FrameClock.shared())
	_check(FpsLine.text(60, sum).contains("60 FPS | script ") and FpsLine.text(60, sum).contains("longest 42 ms"), "long: %s" % FpsLine.text(60, sum).replace("\n", " / "))
	FpsLine.choose(FpsLine.SHORT)
	_check(FpsLine.text(60, sum) == "60 FPS", "short: %s" % FpsLine.text(60, sum))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))

	# the PC's Esc -> Options
	var panel = load("res://scripts/ui/panels/options_panel.gd").new()
	var host := Host.new()
	root.add_child(host)
	panel.brightness_host = host
	panel.bridge = Node.new()
	host.add_child(panel.bridge)
	root.add_child(panel)
	await process_frame
	panel.refresh_values()
	var shown: Array = [panel._opt_show_fps_button.text]
	for i in 3:
		panel._opt_show_fps_button.pressed.emit()
		shown.append(panel._opt_show_fps_button.text)
	_check(shown == ["Off", "Short", "Long", "Off"], "a press goes on to the next: %s" % [shown])
	panel.queue_free()
	host.queue_free()
	await process_frame
	print("FAILED: test_fps_line" if _failed else "ALL PASS: test_fps_line")
	quit(1 if _failed else 0)
