extends Node

## How the last run on this phone ended (plan item 104). A phone that is not at hand cannot be asked by cable, so the game
## itself keeps what is needed: a mark that stands while the game is in front, and Godot's log (project.godot: on for
## Android, every line written at once). A mark that is still there at the next start means a crash, and the start then
## shows touch_crash_note.gd with Android's own reason and the last steps from the log.
## A package on a PC (on_pc) only writes the steps, and every PULSE seconds how it goes: a player's whole Windows froze
## (2026-12-27), and the log held nothing. It is in the player's folder of the game, logs/.

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")

const BUILD := "res://build_id.txt"    # written by scripts/build_android.sh
const MARK := "running.txt"
const STEP := "[load] "
const LAST_STEPS := 8
const LAST_ERRORS := 4
const LONGEST_LINE := 150
const LOG_LINES := 4000               # of Android's log
const FRAMES := 14                    # of the way to a crash
const DRIVER_FRAMES := 5              # of these in the library it fell in: who called it says more
const DRIVER_LINES := 4               # what the graphics driver said before it
## Android's ApplicationExitInfo.REASON_*: these are no faults, whatever the mark says.
const GOOD_ENDS := [1, 10, 11, 16]    # left by itself, ended by the player, the user of the phone changed, updated

const PULSE := 15.0                   # seconds

static var on := false
static var on_pc := false
static var report := {}               # empty: the last run ended well
static var ask_android := android_reason
static var read_androids_log := androids_log
static var folder := ""              # where the mark stands
static var _mark := ""


static func begin(dir: String, logs: String) -> void:
	on = true
	report = {}
	folder = dir
	_mark = dir.path_join(MARK)
	var fell := FileAccess.file_exists(_mark)
	set_mark(true)
	if not fell:
		return
	var why: Dictionary = ask_android.call()
	if int(why.get("reason", 0)) in GOOD_ENDS:
		return
	report = why
	report["log"] = last_log(logs)
	report["crash"] = crash_lines(read_androids_log.call())


static func set_mark(running: bool) -> void:
	if _mark == "":
		return
	if not running:
		DirAccess.remove_absolute(_mark)
		return
	var f := FileAccess.open(_mark, FileAccess.WRITE)
	if f != null:
		f.store_string("the game is in front")
		f.close()


## Where the game is, for the case that it gets no further. With the memory, because a phone ends an app that takes too much.
static func step(what: String) -> void:
	if speaks():
		print(step_text(what))


static func speaks() -> bool:
	return on or on_pc


static func step_text(what: String) -> String:
	var free: int = int(OS.get_memory_info()["available"]) >> 20 if on_pc else memory_mb("MemAvailable")
	return "%s%.1f s, frame %d, %d MB free, graphics %d MB: %s" % [STEP, Time.get_ticks_msec() / 1000.0, Engine.get_frames_drawn(),
		free, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) >> 20, what]


static func pulse_text() -> String:
	return "%d FPS, %d nodes" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]


func _ready() -> void:
	if not on_pc:
		return
	step("%s, driver %s, %s" % [RenderingServer.get_video_adapter_name(), " ".join(OS.get_video_adapter_driver_info()), OS.get_processor_name()])
	var clock := Timer.new()
	clock.wait_time = PULSE
	clock.autostart = true
	clock.process_mode = Node.PROCESS_MODE_ALWAYS
	clock.timeout.connect(func(): step(pulse_text()))
	add_child(clock)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE:
			set_mark(false)
		NOTIFICATION_APPLICATION_RESUMED:
			set_mark(true)


## Godot starts a new godot.log each time and gives the one before it the time as a name.
static func last_log(dir: String) -> PackedStringArray:
	var old := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".log") and f != "godot.log")
	old.sort()
	return FileAccess.get_file_as_string(dir.path_join(old.back())).split("\n", false) if not old.is_empty() else PackedStringArray()


## Android's log, of which an app sees its own part; the end of its last run is still in it at the next start.
static func androids_log() -> String:
	var out := []
	if OS.has_feature("android"):
		OS.execute("/system/bin/logcat", ["-d", "-v", "brief", "-b", "main,crash", "-t", str(LOG_LINES)], out)
	return "".join(PackedStringArray(out))


## The last crash in it: the driver's last words, the signal with its thread, and the way there.
static func crash_lines(log: String) -> PackedStringArray:
	var form := RegEx.create_from_string("^([A-Z])/(\\S+)\\s*\\(\\s*(\\d+)\\):\\s*(.*)$")
	var frame := RegEx.create_from_string("^(#\\d+) pc 0*([0-9a-f]+)\\s+(?:\\S*/)?(\\S+)(.*)$")
	var said := PackedStringArray()
	var later := PackedStringArray()   # words after a crash; they count if another crash follows
	var signal_line := ""
	var way := PackedStringArray()
	var ended := false                 # the crash was told to its end: what comes now is of the next run
	for line in log.split("\n", false):
		var m := form.search(line)
		if m == null:
			continue
		var tag := m.get_string(2)
		var words := m.get_string(4)
		if tag == "libc" and words.begins_with("Fatal signal"):
			if ended:
				said.clear()
			said.append_array(later)
			later.clear()
			signal_line = words
			way.clear()
			ended = false
			continue
		var f := frame.search(words) if tag == "DEBUG" and signal_line != "" else null
		if f != null:
			way.append("%s %s %s%s" % [f.get_string(1), f.get_string(2).lpad(8, "0"), f.get_string(3), f.get_string(4).get_slice("(BuildId", 0).rstrip(" ")])
		elif m.get_string(1) in ["E", "F"] and tag != "DEBUG":
			if signal_line == "":
				said.append("%s: %s" % [tag, words])
			elif way.size() > 0:
				ended = true
				later.append("%s: %s" % [tag, words])
	if signal_line == "":
		return PackedStringArray()
	return said.slice(-DRIVER_LINES) + PackedStringArray([signal_line]) + short_way(way)


## Its first steps, and after them only those outside the library it fell in.
static func short_way(way: PackedStringArray) -> PackedStringArray:
	var fell_in := way[0].get_slice(" ", 2) if not way.is_empty() else ""
	var out := way.slice(0, DRIVER_FRAMES)
	for f in way.slice(DRIVER_FRAMES):
		if out.size() < FRAMES and f.get_slice(" ", 2) != fell_in:
			out.append(f)
	return out


## What Android says about it (since Android 11). Empty where it says nothing.
static func android_reason() -> Dictionary:
	var runtime: Object = Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
	var activity: Variant = runtime.getActivity() if runtime != null else null
	if activity == null or OS.get_version().to_int() < 11:
		return {}
	var manager: Variant = activity.getSystemService("activity")
	var ends: Variant = manager.getHistoricalProcessExitReasons(activity.getPackageName(), 0, 1) if manager != null else null
	if ends == null or int(ends.size()) == 0:
		return {"description": "no list" if ends == null else "an empty list"}
	var last: Variant = ends.get(0)
	if last == null:
		return {"description": "no entry"}
	return {"reason": int(last.getReason()), "status": int(last.getStatus()), "rss_mb": int(last.getRss()) >> 10, "description": str(last.getDescription())}


static func reason_words(r: Dictionary, hungarian: bool) -> String:
	var both: Array = {
		2: ["Android ended the game", "Az Android leállította a játékot"],
		3: ["The phone ran out of memory", "Elfogyott a telefon memóriája"],
		4: ["The game crashed (Java)", "A játék összeomlott (Java)"],
		5: ["The game crashed", "A játék összeomlott"],
		6: ["The game did not answer for too long", "A játék túl sokáig nem válaszolt"],
		9: ["Android found that the game took too much", "Az Android szerint a játék túl sokat fogyasztott"],
	}.get(int(r.get("reason", 0)), ["The game ended without a reason given", "A játék ok megjelölése nélkül állt le"])
	var out: String = both[1 if hungarian else 0]
	if int(r.get("status", 0)) != 0:
		out += ", signal %d" % r["status"]
	if int(r.get("rss_mb", 0)) != 0:
		out += ", %d MB" % r["rss_mb"]
	var told := str(r.get("description", ""))
	return out + (" (%s)" % told.left(LONGEST_LINE) if told not in ["", "<null>", "crash"] else "")


## Godot has no answer to this on Android, and does not open the file there (2026-12-24: 0 MB on the first phone).
static func memory_mb(which: String) -> int:
	var out := []
	OS.execute("cat", ["/proc/meminfo"], out)
	for line: String in "".join(PackedStringArray(out)).split("\n"):
		if line.begins_with(which + ":"):
			return line.get_slice(":", 1).strip_edges().to_int() >> 10
	return 0


## Which package this is.
static func build_id() -> String:
	return FileAccess.get_file_as_string(BUILD).strip_edges() if FileAccess.file_exists(BUILD) else "?"


## The phone, its graphics chip and its screen.
static func phone_text() -> String:
	return "\n".join(PackedStringArray([
		"%s, %s %s, package %s" % [OS.get_model_name(), OS.get_name(), OS.get_version(), build_id()],
		"%s, Vulkan %s, %d MB" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), memory_mb("MemTotal")],
		"screen %s, free %s, Android's buttons %s px" % [DisplayServer.window_get_size(), DisplayServer.get_display_safe_area(), Layout.android_bars()]]))


## The whole note, to be read from a photo or sent as a message.
static func text(r: Dictionary, hungarian: bool) -> String:
	var out := PackedStringArray([reason_words(r, hungarian)]) + phone_text().split("\n")
	for line: String in r.get("crash", PackedStringArray()):
		out.append(line.left(LONGEST_LINE))
	var log: Array = Array(r.get("log", PackedStringArray()))
	var errors := log.filter(func(l): return l.contains("ERROR"))
	var steps := log.filter(func(l): return l.begins_with(STEP) or l.begins_with("[quality]"))
	for line: String in errors.slice(0, LAST_ERRORS) + steps.slice(-LAST_STEPS):
		out.append(line.left(LONGEST_LINE))
	return "\n".join(out)
