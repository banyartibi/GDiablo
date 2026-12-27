extends SceneTree

# Renders the monster style frame (plan 2026-12-13-remake-cathedral-monsters-spells.md, Task 3) into scratch/
# remake_monsters/ (gitignored): MONSTER_SHOT=lineup | closeup | crowd30 | fire | spells (plan item 54: the spell effects) (default: lineup and closeup). crowd30 runs
# 600 frames of 30 animated figures at 2560x1440 and prints frame / CPU / GPU p99. Needs a display (the private
# headless weston of scripts/lib/offscreen_run.sh): under --headless it exits 2. A black frame fails (exit 1).

const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const Frame = preload("res://scripts/remake/monster_style_frame.gd")

const SETTLE_FRAMES := 30
const FIRST_SETTLE_FRAMES := 90
const MIN_LUMINANCE := 0.02
const CROWD_FRAMES := 600

func _mean_luminance(img: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 9):
		for x in range(0, img.get_width(), 9):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

static func p99(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return float(s[mini(int(ceil(0.99 * s.size())) - 1, s.size() - 1)])

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("monster style frame needs a display (run without --headless)")
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(640, 360))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var shots := OS.get_environment("MONSTER_SHOT")
	var list: Array = ["lineup", "closeup"] if shots == "" else Array(shots.split(","))
	var out_dir := ProjectSettings.globalize_path("res://").path_join("../scratch/remake_monsters").simplify_path()
	DirAccess.make_dir_recursive_absolute(out_dir)
	# MONSTER_BAND=catacombs | caves (plan item 10): that band's families in its kit room, saved as <band>_<shot>.png
	var band := OS.get_environment("MONSTER_BAND")
	RemakeCathedralKit.set_theme(RemakeCathedralKit.THEME_CATACOMBS if band == "catacombs" else (RemakeCathedralKit.THEME_CAVES if band == "caves" else (RemakeCathedralKit.THEME_HELL if band == "hell" else (RemakeCathedralKit.THEME_HIVE if band == "hive" else (RemakeCathedralKit.THEME_CRYPT if band in ["crypt", "spells"] else RemakeCathedralKit.THEME_CATHEDRAL)))))
	var first := true
	for shot: String in list:
		var view := Vector2i(2560, 1440) if shot == "crowd30" else Vector2i(1920, 1080)
		var texel := 3.6 if shot == "closeup" else (1.5 if shot == "crowd30" else 1.9)
		var sv := SubViewport.new()
		sv.size = view
		sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		sv.msaa_3d = Viewport.MSAA_4X
		sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		root.add_child(sv)
		var frame = Frame.new()
		sv.add_child(frame)
		if shot == "crowd30":
			frame.make_crowd(30)
		frame.set_monster_shot(shot)
		var cam := Camera3D.new()
		frame.add_child(cam)
		cam.current = true
		RemakeProjection.configure_camera(cam, view, texel, frame.focus)
		for i in (FIRST_SETTLE_FRAMES if first else SETTLE_FRAMES):
			await process_frame
			RenderingServer.force_draw(false)
		first = false
		if shot == "crowd30":
			RenderingServer.viewport_set_measure_render_time(sv.get_viewport_rid(), true)
			var frame_ms: Array = []
			var cpu_ms: Array = []
			var gpu_ms: Array = []
			var last := Time.get_ticks_usec()
			for i in CROWD_FRAMES:
				await process_frame
				var now := Time.get_ticks_usec()
				frame_ms.append(float(now - last) / 1000.0)
				last = now
				cpu_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 + RenderingServer.viewport_get_measured_render_time_cpu(sv.get_viewport_rid()))
				gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(sv.get_viewport_rid()))
			print("[MONSTER] crowd30 frames=%d frame_p99_ms=%.2f cpu_p99_ms=%.2f gpu_p99_ms=%.2f figures=%d view=%s" % [CROWD_FRAMES,
				p99(frame_ms), p99(cpu_ms), p99(gpu_ms), frame.monsters.size(), str(view)])
		var img := sv.get_texture().get_image()
		var lum := _mean_luminance(img)
		var path := out_dir.path_join((band + "_%s.png" if band in ["catacombs", "caves", "hell", "summons", "hive", "crypt", "spells"] else "%s.png") % shot)
		img.save_png(path)
		print("saved %s (mean luminance %.3f)" % [path, lum])
		if lum < MIN_LUMINANCE:
			print("FAIL: %s frame is black" % shot)
			quit(1)
			return
		sv.queue_free()
		await process_frame
	quit(0)
