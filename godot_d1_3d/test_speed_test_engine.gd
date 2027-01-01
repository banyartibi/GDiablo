extends "res://test_touch_play_engine.gd"

const FpsLine := preload("res://scripts/platform/fps_line.gd")

# Engine-driven (run_tests.sh --all). Plan item 88, stage 5: the speed test in a real level, opened with a finger through
# Esc -> Options, and the frame-rate line of a phone. On a temp copy of one test hero.


func _tap_button(b: Control) -> void:
	await _tap(b.get_global_rect().get_center())
	await _wait(0.3)


func _play() -> void:
	await _start(true)
	var view = game.native_25d_instance
	_check(await _until(func(): return view.definitive_layer() != null, 60.0), "the level is there in the new look")
	touch.back()
	_check(await _until(func(): return bridge.is_modal_active() and touch.rows.is_visible_in_tree(), 5.0), "the pause menu is open")
	game.modal_root._open_options()
	await _wait(0.3)
	var options = touch.options
	options.show_tab(0)
	var i: int = options.list.rows.map(func(r): return str(r.get("id", ""))).find("measure")
	_check(i >= 0 and not bool(options.list.rows[i].get("off", false)), "the options offer the speed test")
	options.list.show_row(i)
	await _wait(0.2)
	await _tap(options.list.row_rect(i).get_center())
	_check(await _until(func(): return game.has_node("SpeedTest"), 3.0), "a tap opens its page")
	var page = game.get_node("SpeedTest").get_child(0)
	page.test.part_s = 0.5
	page.test.warm_s = 0.1
	_check(await _until(func(): return not bridge.is_modal_active(), 5.0) and not options.is_visible_in_tree(), "the pause menu closes for it")
	_check(await _until(func(): return page.copy.visible, 40.0), "it comes to its end")
	var text: String = page.test.text()
	print(text)
	_check(not text.contains("not measured") and text.contains("level 2"), "every part is measured")
	_check(touch.visible and view.definitive_layer().viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS and game.game_view.use_hdr_2d, "the game is as it was")
	await _tap_button(page.go_on)
	_check(not game.has_node("SpeedTest"), "Continue goes on with the game")
	FpsLine.path = "user://test_fps_line_engine.cfg"        # not the player's file
	var line: Label = game.fps_label
	game.set_fps_line(FpsLine.OFF)                          # the copied settings may have it on
	await _wait(0.5)
	_check(game.get_fps_line() == FpsLine.OFF and not line.visible, "no frame-rate line")
	game.set_fps_line(FpsLine.LONG)
	await _wait(2.5)
	print("line: ", line.text)
	_check(game.get_fps_line() == FpsLine.LONG and line.visible and line.text.contains("longest"), "the long line tells where the time goes")
	var layout: Dictionary = touch.layout
	var buttons := Rect2(layout["menu"]["at"], Vector2.ZERO).expand(layout["hero"]["at"]).grow(layout["hero"]["r"])
	_check(line.position.y >= buttons.end.y and absf(line.position.x - buttons.position.x) < 1.0, "below the buttons in the corner, not over the enemy's health (%s)" % line.get_rect())
	game.set_fps_line(FpsLine.SHORT)
	await _wait(0.5)
	_check(line.visible and line.text.ends_with(" FPS") and not line.text.contains("|"), "the short one only how many (%s)" % line.text)
	game.set_fps_line(FpsLine.OFF)
	await _wait(0.5)
	_check(not line.visible, "and off again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FpsLine.path))
	_end()
