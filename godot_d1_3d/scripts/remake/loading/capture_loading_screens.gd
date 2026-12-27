extends SceneTree

# Plan items 71 and 100: renders one loading picture (LOADING_THEME: town or a name in loading_portrait_scene.gd's SHOT) at
# 2560 x 1200 into LOADING_OUT/<theme>.png. Run through scripts/render_remake_loading_screens.sh, which runs one Godot per
# picture on a private headless compositor (never the desktop). Without the engine; everything shown is drawn by code, so
# the PNGs hold no game art (Rule #12) and are committed.
# A frame whose mean luminance is under 0.02 counts as black and fails (exit 1).

const Portrait = preload("res://scripts/remake/loading/loading_portrait_scene.gd")
const LoadingTown = preload("res://scripts/remake/loading/loading_town_scene.gd")

const VIEW := Vector2i(2560, 1200)   # as wide as a phone; a 16:9 screen shows the middle of it
const SETTLE_FRAMES := 120   # the first frames also compile every shader pipeline
const MIN_LUMINANCE := 0.02

func _mean_luminance(img: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 9):
		for x in range(0, img.get_width(), 9):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("[LOADING] needs a display (run through scripts/render_remake_loading_screens.sh)")
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(640, 360))
	_run.call_deferred()

func _run() -> void:
	var theme := StringName(OS.get_environment("LOADING_THEME"))
	var out_dir := OS.get_environment("LOADING_OUT")
	if theme == &"" or out_dir == "":
		print("[LOADING] FAIL: set LOADING_THEME and LOADING_OUT")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out_dir)
	var sv := SubViewport.new()
	sv.size = VIEW
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_4X
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	root.add_child(sv)
	var scene: Node3D
	if theme == &"town":
		scene = LoadingTown.new()
	elif Portrait.SHOT.has(theme):
		RemakeCathedralKit.set_theme(Portrait.SHOT[theme]["theme"])
		scene = Portrait.new(theme)
	else:
		print("[LOADING] FAIL: unknown picture %s" % theme)
		quit(2)
		return
	sv.add_child(scene)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	cam.fov = scene.lens
	cam.near = 0.1
	cam.look_at_from_position(scene.eye, scene.look)
	for i in SETTLE_FRAMES:
		await process_frame
		RenderingServer.force_draw(false)
	var img := sv.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var lum := _mean_luminance(img)
	var path := out_dir.path_join("%s.png" % theme)
	img.save_png(path)
	print("[LOADING] saved %s %s (mean luminance %.3f)" % [path, str(img.get_size()), lum])
	if lum < MIN_LUMINANCE:
		print("[LOADING] FAIL: %s is black" % theme)
		quit(1)
		return
	quit(0)
