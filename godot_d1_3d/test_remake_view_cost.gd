extends SceneTree
# What the dungeon's materials may skip (plan item 97): the pattern of a surface is worked out only where a picture
# shows it. Two places do not: the depth view (only distances are read from it) and the engine's full dark.
# Source and camera checks, no picture is drawn: the pictures are compared by hand (STATUS_UPDATE.md).

const Layer := preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const View := preload("res://scripts/native_25d_view.gd")
const RenderQuality := preload("res://scripts/platform/render_quality.gd")
const StepShare := preload("res://scripts/perf/step_share.gd")
const NoiseMaps := preload("res://scripts/remake/remake_noise_maps.gd")
const RawImage := preload("res://scripts/platform/raw_image.gd")
const DIR := "res://shaders/remake/"
const VIEW_INC := DIR + "remake_view.gdshaderinc"
const LIGHT_INC := DIR + "remake_lightmap.gdshaderinc"
# the materials that cover the screen in a dungeon
const DEPTH_CHEAP := ["remake_ring_floor", "remake_crypt_stone", "remake_crypt_floor", "remake_solid_rock", "remake_water", "remake_lava"]
const DARK_CHEAP := ["remake_ring_floor", "remake_crypt_stone", "remake_crypt_floor", "remake_solid_rock", "remake_water"]

var _fails := 0

func _ok(cond: bool, what: String) -> void:
	print(("  PASS: " if cond else "  FAIL: ") + what)
	if not cond:
		_fails += 1

func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func _number(src: String, name: String) -> float:
	var re := RegEx.create_from_string(name + "\\s*=\\s*([0-9.]+)")
	var m := re.search(src)
	return m.get_string(1).to_float() if m != null else -1.0

func _initialize() -> void:
	await process_frame   # from here on the root is in the tree
	_dark()
	_depth_view()
	_depth_on_demand()
	_step_share()
	_phone_noise()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)

# a room of 6 x 6 floor cells
func _level() -> Dictionary:
	var cells: Array = []
	var solidity := PackedByteArray()
	for i in 112 * 112:
		var room := i % 112 >= 10 and i % 112 < 16 and i / 112 >= 10 and i / 112 < 16
		cells.append({"floor": &"stone" if room else &"void", "nw": &"", "ne": &"", "column": false})
		solidity.append(0 if room else 1)
	return {"cells": cells, "solidity": solidity, "seed": 7}

func _dark() -> void:
	var inc := _text(LIGHT_INC)
	var floor_v := _number(inc, "REMAKE_LIGHT_FLOOR")
	var dark := _number(inc, "REMAKE_LIGHT_DARK")
	_ok(floor_v > 0.0 and dark > floor_v and dark < floor_v * 1.2,
		"the dark limit %.4f lies just above the least light the map gives, %.4f" % [dark, floor_v])
	var literal := RegEx.create_from_string("\\blight\\s*>\\s*0\\.\\d+")
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gdshader") and literal.search(_text(DIR + f)) != null:
			_ok(false, f + " compares the light with a number of its own, not with REMAKE_LIGHT_DARK")
	for n in DARK_CHEAP:
		_ok(_text(DIR + n + ".gdshader").contains("> REMAKE_LIGHT_DARK"), n + " works out no pattern in full dark")

func _depth_view() -> void:
	var inc := _text(VIEW_INC)
	var on := int(_number(inc, "REMAKE_DEPTH_QUAD_LAYER"))
	var off := int(_number(inc, "REMAKE_NO_DEPTH_LAYER"))
	_ok(on == Layer.DEPTH_QUAD_LAYER and off == Layer.SetPieces.NO_DEPTH_LAYER, "the include knows the layers, %d and %d" % [on, off])
	var layer = Layer.new()
	root.add_child(layer)
	layer.build(_level(), Vector2i(320, 180))
	var plain := Camera3D.new()
	var is_depth := func(mask: int) -> bool: return (mask & (1 << (on - 1))) != 0 and (mask & (1 << (off - 1))) == 0
	_ok(on > 0 and off > 0 and is_depth.call(layer.depth_camera.cull_mask), "the depth camera is known by its layers")
	_ok(not is_depth.call(layer.camera.cull_mask), "the dungeon's camera is not taken for it")
	_ok(not is_depth.call(plain.cull_mask), "nor is a plain camera (Town, the loading screen, the tools)")
	plain.free()
	layer.free()
	for n in DEPTH_CHEAP:
		var src := _text(DIR + n + ".gdshader")
		var body := src.substr(maxi(src.find("void fragment()"), 0))
		_ok(body.contains("remake_depth_view(CAMERA_VISIBLE_LAYERS)"), n + " works out no pattern for the depth view")
		if n == "remake_crypt_stone":
			_ok(body.find("cell_fade_drop") < body.find("remake_depth_view("), n + " still drops the faded grains there")

# Plan item 88: the depth view costs a phone a fixed 6 ms a frame, and only the 2D sprites read it.
func _depth_on_demand() -> void:
	_ok(Layer.depth_size(Vector2i(2772, 1281), false) == Vector2i(2772, 1281), "the PC's depth picture is as large as the view")
	_ok(Layer.depth_size(Vector2i(2772, 1281), true) == Vector2i(1386, 641), "the phone's is half as wide and high, rounded up")
	_ok(RenderQuality.picture_scale(false) == 1.0 and RenderQuality.picture_scale(true) == 0.7, "a phone draws half of the 3D picture's pixels, the PC all")
	var layer = Layer.new()
	root.add_child(layer)
	layer.build(_level(), Vector2i(64, 64))
	_ok(layer.viewport.scaling_3d_scale == 1.0, "here, on the PC, the layer keeps the full resolution")
	layer.set_depth_wanted(false)
	_ok(layer.depth_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "no depth picture when nothing reads it")
	layer.set_depth_wanted(true)
	_ok(layer.depth_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "a depth picture when a sprite reads it")
	layer.free()

	var view = View.new()
	var seen := Sprite2D.new()
	var hidden := Sprite2D.new()
	var blank := Sprite2D.new()
	var tex := PlaceholderTexture2D.new()
	tex.size = Vector2(64, 64)
	seen.texture = tex
	hidden.texture = tex
	hidden.visible = false
	for s: Sprite2D in [seen, hidden, blank]:
		root.add_child(s)
	var screen := Rect2(-100, -100, 200, 200)
	_ok(not view.needs_depth([], screen), "no sprite: no depth")
	_ok(not view.needs_depth([hidden, blank], screen), "a hidden sprite and one without a picture need no depth")
	_ok(view.needs_depth([hidden, seen], screen), "a sprite on the screen needs it")
	seen.position = Vector2(100 + 40, 0)
	_ok(not view.needs_depth([seen], screen), "a sprite beside the screen does not")
	seen.position = Vector2(100 + 30, 0)
	_ok(view.needs_depth([seen], screen), "one that reaches into it does")
	for s: Sprite2D in [seen, hidden, blank]:
		s.free()
	view.free()

# Plan item 88: what a step of the engine brings is not all done in the frame that sees it.
func _step_share() -> void:
	var s := StepShare.new([&"objects", &"items"])
	var run := func(steps: Array) -> Array: return steps.map(func(st): return s.frame(st, false))
	_ok(s.frame(true, true) == [&"objects", &"items"], "a new level: everything at once")
	_ok(run.call([false, true, false, false]) == [[], [], [&"objects"], [&"items"]], "60 frames a second: the frame with the step has none of it, the two after it one each")
	_ok(run.call([true, false, false, false, false]) == [[], [&"objects"], [&"items"], [], []], "and at 120 nothing twice")
	_ok(run.call([true, false, true, false]) == [[], [&"objects"], [&"items"], [&"objects"]], "what is left when the next step comes is done in its frame")
	_ok(run.call([true, true, true]) == [[&"items"], [&"objects", &"items"], [&"objects", &"items"]], "frames as long as the steps: everything in each")

# Plan item 88: on a phone the noise of the materials comes from pictures (scripts/remake/remake_noise_maps.gd).
func _phone_noise() -> void:
	var src := _text(DIR + "remake_noise.gdshaderinc")
	_ok(src.contains("#if CURRENT_RENDERER == RENDERER_MOBILE"), "the pictures are for the Mobile renderer only")
	for key: String in NoiseMaps.MAPS:
		_ok(ProjectSettings.has_setting("shader_globals/" + key) and src.contains("global uniform sampler2D " + key), key + " is known to the project and the shader")
		var img: Image = RawImage.load_image(NoiseMaps.DIR + NoiseMaps.MAPS[key])
		_ok(img != null and not img.is_compressed(), key + " has a picture, not compressed")
	var cells: Image = RawImage.load_image(NoiseMaps.DIR + "cells.png")
	var gap := 0.0   # it repeats: the two edges of the distance fit together (a step of the inside is 1 / 32 unit)
	for y in range(0, cells.get_height(), 7):
		gap = maxf(gap, absf(cells.get_pixel(0, y).r - cells.get_pixel(cells.get_width() - 1, y).r))
	_ok(gap < 0.06, "the cells run on over the picture's edge (largest step %.3f)" % gap)
