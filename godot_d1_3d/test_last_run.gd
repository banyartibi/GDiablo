extends SceneTree

# Plan item 104: a phone tells after a crash how the last run ended. Engine-free.

const LastRun = preload("res://scripts/platform/last_run.gd")
const Page = preload("res://scripts/ui/touch/touch_crash_note.gd")

var _fails := 0
var _dir := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _write(file: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(_dir.path_join(file).get_base_dir())
	var f := FileAccess.open(_dir.path_join(file), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _begin(reason := {}) -> Dictionary:
	LastRun.ask_android = func() -> Dictionary: return reason
	LastRun.begin(_dir, _dir.path_join("logs"))
	return LastRun.report


func _test_marks() -> void:
	_check(_begin().is_empty(), "the first start has nothing to tell")
	_check(not _begin().is_empty(), "a run that never ended is told of")
	var node := LastRun.new()
	node.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(_begin().is_empty(), "an app that was put away and ended there is not")
	node.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	node.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(not _begin().is_empty(), "one that came back and then crashed is")
	root.add_child(node)
	root.remove_child(node)
	node.free()
	_check(_begin().is_empty(), "the way out through the menu is a good end")
	_check(_begin({"reason": 10}).is_empty(), "so is a player who swept the app away")
	_check(not _begin({"reason": 5, "status": 11}).is_empty(), "a crash is told of")


func _test_words() -> void:
	_write("logs/godot2026-12-24T12.40.00.log", "[load] an older run\n")
	var long := ""
	for i in 40:
		long += "[load] step %d\n" % i
	_write("logs/godot2026-12-24T12.44.00.log", "ERROR: vkCreateGraphicsPipelines failed\n   at: somewhere\nother talk\n" + long)
	_write("logs/godot.log", "[load] this run\n")
	var report := _begin({"reason": 5, "status": 11, "rss_mb": 1200, "description": "crash"})
	var text: String = LastRun.text(report, false)
	_check(text.contains("signal 11") and text.contains("1200 MB"), "the reason, with the signal and the memory")
	_check(text.contains("step 39") and not text.contains("step 2\n"), "the last steps, not all")
	_check(text.contains("vkCreateGraphicsPipelines"), "the error, however early it came")
	_check(not text.contains("older run") and not text.contains("this run"), "of the last run only")
	_check(text.contains(OS.get_model_name()), "the phone's name")
	_check(not text.contains(OS.get_environment("HOME")), "no folder of the player's in it")
	for reason in [3, 6]:
		_check(LastRun.text(_begin({"reason": reason}), true) != LastRun.text(_begin({"reason": 5}), true), "reason %d has its own words" % reason)
	_check(LastRun.text(_begin(), true) != "", "a phone that gives no reason still gets a page")


# What an app may read of Android's log is its own part, the end of its last run included.
func _test_androids_log() -> void:
	var log := """--------- beginning of main
I/godot   ( 9100): [load] an earlier crash
F/libc    ( 9100): Fatal signal 6 (SIGABRT), code -1 in tid 9150 (old)
F/DEBUG   ( 9190): *** *** *** *** *** *** *** ***
F/DEBUG   ( 9190):       #00 pc 0000000000000001  /old/lib.so
E/mali    ( 9200): out of something
F/libc    ( 9200): Fatal signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x18 in tid 9250 (VkThread), pid 9200 (org.d1de.game)
F/DEBUG   ( 9290): *** *** *** *** *** *** *** ***
F/DEBUG   ( 9290): Build fingerprint: 'DOOGEE/V20/V20:11/x/y:user/release-keys'
F/DEBUG   ( 9290):     x0  0000000000000000  x1  0000000000000001
F/DEBUG   ( 9290): backtrace:
F/DEBUG   ( 9290):       #00 pc 00000000012a4b40  /vendor/lib64/egl/mt6833/libGLES_mali.so (BuildId: abc)
F/DEBUG   ( 9290):       #01 pc 0000000002345678  /data/app/~~x==/org.d1de.game-y==/lib/arm64/libgodot_android.so (BuildId: def)
I/godot   ( 9300): this run"""
	var lines := LastRun.crash_lines(log)
	_check(lines.size() == 4 and lines[0].contains("mali") and lines[1].contains("signal 11") and lines[1].contains("VkThread"), "the last crash, with what the driver said before: %s" % [lines])
	_check(lines[2].contains("#00 012a4b40 libGLES_mali.so") and lines[3].contains("#01 02345678 libgodot_android.so"), "and the way there, short")
	# what the first phone sent (2026-12-24): only the driver in the first lines, and who called it far below
	var deep := "E/godot   ( 1): ERROR: first\nE/godot   ( 1): at: second\nF/libc    ( 1): Fatal signal 11 (SIGSEGV), code 1 in tid 9 (VkThread), pid 1 (x)\n"
	for i in 40:
		deep += "F/DEBUG   ( 2):       #%02d pc 0000000000%06x  /vendor/lib64/egl/libGLES_mali.so\n" % [i, i] if i < 30 else "F/DEBUG   ( 2):       #%02d pc 0000000000%06x  /data/app/x==/lib/arm64/libgodot_android.so (BuildId: 1)\n" % [i, i]
	lines = LastRun.crash_lines("E/godot   ( 1): old\nF/libc    ( 1): Fatal signal 6 (SIGABRT), code -1 in tid 3 (old)\nF/DEBUG   ( 2):       #00 pc 0000000000000001  /old/lib.so\n" + deep)
	_check(lines[0].contains("first") and lines[1].contains("second") and lines[2].contains("signal 11"), "all of the last words of this run, none of the run before: %s" % [lines.slice(0, 3)])
	_check(lines[3].contains("#00") and Array(lines).any(func(l): return l.begins_with("#30 ") and l.contains("libgodot_android.so")) and lines.size() <= 3 + LastRun.FRAMES, "and who called the driver: %s" % [lines.slice(3)])
	_check(LastRun.memory_mb("MemTotal") > 1000, "the memory is known: %d MB" % LastRun.memory_mb("MemTotal"))
	_check(LastRun.crash_lines("I/godot   ( 1): all is well").is_empty(), "no crash, no lines")
	var report := {"reason": 5, "crash": lines}
	_check(LastRun.text(report, false).contains("libGLES_mali.so"), "it is in the note")


func _test_page() -> void:
	var page := Page.new()
	page.report = _begin({"reason": 5, "status": 11})
	root.add_child(page)
	var copied := []
	page.put_on_clipboard = func(t: String) -> void: copied.append(t)
	var ended := []
	page.done.connect(func(): ended.append(true))
	for screen: Vector2 in [Vector2(2772, 1280), Vector2(2400, 1080), Vector2(1600, 720)]:
		page.size = screen
		page.place(screen, screen.x / 150.0, Rect2(Vector2.ZERO, screen))
		var glass := Rect2(Vector2.ZERO, screen)
		_check(glass.encloses(page.copy.get_rect()) and glass.encloses(page.go_on.get_rect()), "both buttons are on a screen of %s" % screen)
		_check(page.text_end() <= page.copy.position.y, "the text ends above them")
	var tested := []
	page.test_asked.connect(func(): tested.append(true))
	_check(glass_of(page).encloses(page.try_picture.get_rect()), "the third button is on the screen")
	page.try_picture.pressed.emit()
	_check(tested.size() == 1, "it asks for the picture test")
	page.copy.pressed.emit()
	_check(copied == [LastRun.text(page.report, false)], "Copy takes the whole text")
	page.go_on.pressed.emit()
	_check(ended.size() == 1 and LastRun.report.is_empty(), "Continue goes on, and the note is not shown again")
	page.free()


# 2026-12-27: a player's Windows froze as a whole, and there was nothing to read afterwards. A package on a PC writes where
# it is, what the machine has left and how fast it goes, and each line is in the file at once.
func _test_pc() -> void:
	var was := LastRun.on
	LastRun.on = false
	LastRun.on_pc = false
	_check(not LastRun.speaks(), "started from the project it writes no steps")
	LastRun.on_pc = true
	_check(LastRun.speaks() and LastRun.report.is_empty(), "a package on a PC writes them, and shows no phone's note")
	var line := LastRun.step_text("Town: built")
	_check(line.begins_with(LastRun.STEP) and line.ends_with(": Town: built") and RegEx.create_from_string(" [1-9][0-9]* MB free").search(line) != null, "a step tells the memory left: %s" % line)
	var node := LastRun.new()
	root.add_child(node)
	var clock: Timer = node.get_child(0) if node.get_child_count() == 1 else null
	_check(clock != null and clock.wait_time <= 15.0 and not clock.is_stopped() and not clock.one_shot, "and it goes on writing while he plays")
	_check("FPS" in LastRun.pulse_text(), "with how fast it goes: %s" % LastRun.pulse_text())
	node.free()
	LastRun.on_pc = false
	node = LastRun.new()
	root.add_child(node)
	_check(node.get_child_count() == 0, "not so on the phone, which has its own way")
	node.free()
	LastRun.on = was
	for system in ["windows", "linux"]:
		_check(ProjectSettings.get_setting("application/run/flush_stdout_on_print." + system, false) == true, "on %s each line is written at once" % system)


func glass_of(page: Control) -> Rect2:
	return Rect2(Vector2.ZERO, page.size)


func _init() -> void:
	_dir = OS.get_cache_dir().path_join("d1de_last_run_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_dir.path_join("logs"))
	await process_frame
	_test_marks()
	_test_words()
	_test_androids_log()
	_test_page()
	_test_pc()
	for d in [_dir.path_join("logs"), _dir]:
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
		DirAccess.remove_absolute(d)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)
