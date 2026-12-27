extends SceneTree

# Renders the Remake Cathedral style frame (docs/superpowers/plans/2026-12-06-remake-cathedral.md, Task 4) in
# its two shots (the hero under a torch; the hero at the edge of the dark) and saves both to scratch/remake/
# (gitignored) for the owner's look review. Needs a display: under --headless it exits 2 with a message
# instead of hanging or writing black images. A frame whose mean luminance is under 0.02 counts as black and
# fails (exit 1).

const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const RemakeCathedralStyleFrame = preload("res://scripts/remake/cathedral_style_frame.gd")

const VIEW := Vector2i(1600, 900)
const TEXEL_SCALE := 2.0
const SETTLE_FRAMES := 30
const FIRST_SETTLE_FRAMES := 90   # the first frames also compile every shader pipeline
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
		print("remake cathedral style frame needs a display (run without --headless)")
		quit(2)
		return
	# Render into a fixed-size offscreen viewport (the project's 4x MSAA + FXAA); the window stays small.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(640, 360))
	var sv := SubViewport.new()
	sv.size = VIEW
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_4X
	sv.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	root.add_child(sv)
	# STYLE_THEME=catacombs renders the same patch with the Catacombs kit (spec 2026-12-13-remake-catacombs-design.md)
	var theme := OS.get_environment("STYLE_THEME")
	RemakeCathedralKit.set_theme(StringName(theme) if theme != "" else RemakeCathedralKit.THEME_CATHEDRAL)
	var prefix := "cathedral" if RemakeCathedralKit.theme == RemakeCathedralKit.THEME_CATHEDRAL else str(RemakeCathedralKit.theme)
	var frame = RemakeCathedralStyleFrame.new()
	sv.add_child(frame)
	var cam := Camera3D.new()
	frame.add_child(cam)
	cam.current = true

	var out_dir := ProjectSettings.globalize_path("res://").path_join("../scratch/remake").simplify_path()
	DirAccess.make_dir_recursive_absolute(out_dir)
	var first := true
	for shot in ["torch", "dark"]:
		frame.set_shot(shot)
		RemakeProjection.configure_camera(cam, VIEW, TEXEL_SCALE, frame.focus)
		for i in (FIRST_SETTLE_FRAMES if first else SETTLE_FRAMES):
			await process_frame
			# a window the compositor hides (the Wayland fallback when xvfb cannot present) stops drawing;
			# the offscreen viewport still has to render every frame
			RenderingServer.force_draw(false)
		first = false
		var img := sv.get_texture().get_image()
		if img.get_size() != VIEW:
			print("FAIL: %s frame is %s, want %s (%s texels per world px)" % [shot, str(img.get_size()), str(VIEW), str(TEXEL_SCALE)])
			quit(1)
			return
		var lum := _mean_luminance(img)
		var path := out_dir.path_join("%s_frame_%s.png" % [prefix, shot])
		img.save_png(path)
		print("saved %s (mean luminance %.3f)" % [path, lum])
		if lum < MIN_LUMINANCE:
			print("FAIL: %s frame is black" % shot)
			quit(1)
			return
	quit(0)
