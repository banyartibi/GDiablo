extends Node

## The measuring part of the phone test (plan item 88, stage 1). bridge_receiver.gd adds it when phone_test.cfg in the
## data folder has a [probe] section; scripts/phone.sh writes that file and starts the app once for each place.
##
##   [probe]
##   place="L10"        name of the results: results/<renderer>_<place>.csv and .png
##   slot=59            the test hero, saved on that level; new_game=true starts him in Town instead
##   scales=[1.0, 0.5]  resolutions of the 3D picture; seconds=8 for each, standing and walking
##   heat=15            minutes of walking at the first scale instead, one line per minute
##   chooser=true       try Android's file chooser instead of a game

const FrameClock = preload("res://scripts/platform/frame_clock.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")
const Forwarder = preload("res://scripts/input/joypad_forwarder.gd")

const DEVICE := 91
const WALK := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
const HEAD := "place,renderer,screen,hz,scale,scenario,seconds,frames,avg_ms,p99_ms,max_ms,over16_pct,over33_pct,gpu_ms,gpu_3d_ms,gpu_depth_ms,cpu_ms,memory_mb,video_mb,load_ms,alive"

var game = null          # bridge_receiver.gd
var settings := {}
var _forwarder := Forwarder.new()
var _views: Array[Viewport] = []
var _load_ms := 0
var _out: FileAccess = null


static func summary(frames: PackedFloat64Array) -> Dictionary:
	var n := frames.size()
	if n == 0:
		return {"frames": 0, "avg_ms": 0.0, "p99_ms": 0.0, "max_ms": 0.0, "over16_pct": 0.0, "over33_pct": 0.0}
	var sorted := frames.duplicate()
	sorted.sort()
	var sum := 0.0
	var over16 := 0
	var over33 := 0
	for v in sorted:
		sum += v
		over16 += int(v > 16.7)
		over33 += int(v > 33.3)
	return {"frames": n, "avg_ms": sum / n, "p99_ms": sorted[mini(n - 1, int(n * 0.99))], "max_ms": sorted[n - 1],
		"over16_pct": 100.0 * over16 / n, "over33_pct": 100.0 * over33 / n}


func _ready() -> void:
	if bool(settings.get("chooser", false)):
		_try_chooser()
		return
	_run()


func _run() -> void:
	var bridge = game.diablo_bridge
	var place := str(settings.get("place", "Town"))
	var renderer := RenderingServer.get_current_rendering_method()
	var base := GamePaths.data_dir().path_join("results/%s_%s" % [renderer, place])
	DirAccess.make_dir_recursive_absolute(base.get_base_dir())
	if not await _until(func(): return bridge.is_engine_ready(), 60.0):
		return _fail("the engine did not get ready")
	# a phone may have no picture without V-Sync; Mailbox lets the game draw on while the screen takes only the newest
	for mode in [DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_MAILBOX]:
		DisplayServer.window_set_vsync_mode(mode)
		await _wait(0.5)
		if DisplayServer.window_get_vsync_mode() == mode:
			break
	print("[PHONE] vsync mode %d" % DisplayServer.window_get_vsync_mode())
	FrameClock.unlimited = true
	Engine.max_fps = 0
	var start := Time.get_ticks_msec()
	bridge.menu_select_single_player()
	await _wait(1.0)
	bridge.launch_hero_game(int(settings.get("slot", 50)), 0, not bool(settings.get("new_game", false)))
	if not await _until(func(): return bridge.is_game_running() and game.native_25d_instance != null, 60.0):
		return _fail("the game did not start")
	var view = game.native_25d_instance
	if not await _until(func(): return _layer(view) != null, 90.0):
		return _fail("no Definitive picture came")
	_load_ms = Time.get_ticks_msec() - start
	await _wait(5.0)
	_out = FileAccess.open(base + ".csv", FileAccess.WRITE)
	_out.store_line(HEAD)
	_collect_views()
	var scales: Array = settings.get("scales", [1.0, 0.8, 0.65, 0.5])
	var heat := float(settings.get("heat", 0))
	_forwarder.on_joy_connection_changed(DEVICE, true, bridge)
	if heat > 0.0:
		_layer(view).set_render_scale(float(scales[0]))
		for minute in int(heat):
			await _measure(place, renderer, view, float(scales[0]), "minute%02d" % (minute + 1), 60.0, true)
	else:
		for s in scales:
			_layer(view).set_render_scale(float(s))
			await _wait(1.0)
			await _measure(place, renderer, view, float(s), "stand", float(settings.get("seconds", 8)), false)
			if s == scales[0]:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(base + ".png")
				await _wait(2.5)  # writing the picture stalls the game, and TIME_PROCESS keeps the worst frame of a second
			await _measure(place, renderer, view, float(s), "walk", float(settings.get("seconds", 8)), true)
	_out.close()
	print("[PHONE] done %s" % base)
	get_tree().quit()


func _measure(place: String, renderer: String, view, scale: float, scenario: String, seconds: float, walk: bool) -> void:
	var bridge = game.diablo_bridge
	var frames := PackedFloat64Array()
	var gpu := 0.0
	var gpu_3d := 0.0
	var gpu_depth := 0.0
	var cpu := 0.0
	var begin := Time.get_ticks_usec()
	var last := begin
	var leg := -1
	while Time.get_ticks_usec() - begin < seconds * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		if walk and int((now - begin) / 2e6) != leg:
			leg = int((now - begin) / 2e6)
			_steer(WALK[leg % WALK.size()])
		cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		for v in _views:
			var ms := RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())
			gpu += ms
			if v.name in [&"RemakeDungeonViewport", &"RemakeTownViewport"]:
				gpu_3d += ms
			elif v.name == &"RemakeDepthViewport":
				gpu_depth += ms
	if walk:
		_steer(Vector2.ZERO)
	var s := summary(frames)
	var n := maxf(1.0, s["frames"])
	var size := DisplayServer.window_get_size()
	var line := "%s,%s,%dx%d,%.0f,%.2f,%s,%.0f,%d,%.2f,%.2f,%.2f,%.1f,%.1f,%.2f,%.2f,%.2f,%.2f,%.0f,%.0f,%d,%d" % [place, renderer, size.x, size.y,
		DisplayServer.screen_get_refresh_rate(), scale, scenario, seconds, s["frames"], s["avg_ms"], s["p99_ms"], s["max_ms"], s["over16_pct"], s["over33_pct"],
		gpu / n, gpu_3d / n, gpu_depth / n, cpu / n, OS.get_static_memory_usage() / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, _load_ms, int(not bridge.is_player_dead())]
	_out.store_line(line)
	_out.flush()
	print("[PHONE] ", line)


## The level's 3D layer once it is complete.
func _layer(view) -> Node:
	for key in ["remake_dungeon_layer", "remake_layer"]:
		var layer = view.get(key)
		if layer != null and is_instance_valid(layer) and layer.get("building") != true and layer.viewport != null:
			return layer
	return null


func _collect_views() -> void:
	_views = [get_tree().root]
	for v in get_tree().root.find_children("*", "SubViewport", true, false):
		_views.append(v)
	for v in _views:
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)


func _steer(dir: Vector2) -> void:
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var e := InputEventJoypadMotion.new()
		e.device = DEVICE
		e.axis = axis
		e.axis_value = dir.x if axis == JOY_AXIS_LEFT_X else dir.y
		_forwarder.forward(e, game.diablo_bridge, false)


## The spec wants this proven before stage 4 builds on it: a picked file is a content:// address, not a path.
func _try_chooser() -> void:
	var err := DisplayServer.file_dialog_show("DIABDAT.MPQ", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(),
		func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
			print("[PHONE] chooser ok=%s paths=%s" % [ok, paths])
			if ok and not paths.is_empty():
				_copy_picked(paths[0]))
	print("[PHONE] chooser shown: %s" % error_string(err))


func _copy_picked(from: String) -> void:
	var start := Time.get_ticks_msec()
	var target := OS.get_user_data_dir().path_join("chooser_copy")
	var src := FileAccess.open(from, FileAccess.READ)
	if src == null:
		return _fail("the picked file could not be opened: %s" % error_string(FileAccess.get_open_error()))
	var dst := FileAccess.open(target, FileAccess.WRITE)
	var head := PackedByteArray()
	var size := src.get_length()
	while src.get_position() < size:
		var part := src.get_buffer(mini(4 << 20, size - src.get_position()))
		if part.is_empty():
			break
		if head.is_empty():
			head = part.slice(0, 4)
		dst.store_buffer(part)
	var copied := dst.get_length()
	dst.close()
	DirAccess.remove_absolute(target)
	print("[PHONE] done chooser: size=%d copied=%d head=%s seconds=%.1f" % [size, copied, head.hex_encode(), (Time.get_ticks_msec() - start) / 1000.0])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(what: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not what.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


func _fail(why: String) -> void:
	print("[PHONE] FAIL ", why)
	get_tree().quit(1)
