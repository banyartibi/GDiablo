extends SceneTree

# Plan item 88, stage 5: at a phone's Low level the game view has half of the screen's lines, and the brightness pass runs at
# that size too; the screen only enlarges what comes out. The names lie on the screen itself, sharp at every level. Engine-free.

const Level = preload("res://scripts/platform/quality_level.gd")
const Quality = preload("res://scripts/platform/render_quality.gd")
const ScreenNames = preload("res://scripts/ui/touch/screen_names.gd")

const SCREEN := Vector2i(2400, 1081)

var _fails := 0


class Look:
	extends Node2D
	var layer: Node = null
	func definitive_layer() -> Node:
		return layer


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	await process_frame
	Level.path = "user://test_game_picture.cfg"
	DirAccess.remove_absolute(Level.path)
	_test_picture()
	_test_names()
	Level.phone = false
	Level.forced = -1
	DirAccess.remove_absolute(Level.path)
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)


func _test_picture() -> void:
	var receiver := Node3D.new()
	receiver.set_script(load("res://scripts/bridge_receiver.gd"))
	var view := SubViewport.new()
	view.use_hdr_2d = true
	receiver.game_view = view
	var look := Look.new()
	look.layer = Node.new()
	view.add_child(look)
	receiver.native_25d_instance = look
	receiver.composite_rect = TextureRect.new()
	receiver.composite_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED      # as _setup_game_view() makes it
	receiver.brightness_material = ShaderMaterial.new()
	receiver.brightness_material.shader = load("res://shaders/view_brightness.gdshader")
	receiver.composite_rect.material = receiver.brightness_material
	receiver.composite_rect.texture = view.get_texture()
	var layer: Node = look.layer
	Level.phone = true
	var half := Vector2i(1200, 541)
	#            level, a 3D picture, the game view's size
	for c: Array in [[Level.HIGH, true, SCREEN], [Level.LOW, true, half], [Level.LOW, true, half], [Level.LOW, false, SCREEN],
			[Level.LOW, true, half], [Level.MEDIUM, true, SCREEN]]:
		Level.forced = c[0]
		look.layer = layer if c[1] else null
		receiver._size_game_view(SCREEN)
		var what := "%s, %s" % [Level.NAMES[c[0] + 1], "the new look" if c[1] else "Legacy"]
		_check(view.size == c[2] and view.get_visible_rect().size == Vector2(SCREEN), "%s: the game view has %s pixels, counted as %s" % [what, view.size, view.get_visible_rect().size])
		var on_screen: TextureRect = receiver.composite_rect
		var small := receiver.find_children("*", "SubViewport", true, false).filter(func(v): return v != view and not v.is_queued_for_deletion())
		if c[2] == SCREEN:
			_check(on_screen.material == receiver.brightness_material and _of(on_screen, view) and small.is_empty(), "%s: the brightness pass is the screen's" % what)
			continue
		_check(small.size() == 1 and small[0].size == half and small[0].disable_3d and not small[0].use_hdr_2d, "%s: a picture of that size takes the brightness" % what)
		if small.size() != 1:
			continue
		var inner: Array = small[0].find_children("*", "TextureRect", true, false)
		_check(inner.size() == 1 and inner[0].material == receiver.brightness_material and _of(inner[0], view) and inner[0].size == Vector2(half),
				"%s: from the game view, pixel for pixel" % what)
		_check(on_screen.material == null and _of(on_screen, small[0]), "%s: the screen only enlarges it" % what)
		_check(on_screen.stretch_mode == TextureRect.STRETCH_SCALE, "%s: to all of the screen, an odd number of lines too" % what)
	receiver.composite_rect.free()
	layer.free()
	receiver.free()
	view.free()


func _of(rect: TextureRect, view: SubViewport) -> bool:
	return rect.texture != null and rect.texture.get_rid() == view.get_texture().get_rid()


# The names take the brightness the picture under them gets.
func _test_names() -> void:
	var names := ScreenNames.new()
	root.add_child(names)
	_check(names.layer > 0 and names.layer < 100, "over the game's picture, under the controls")
	var label := Label.new()
	names.take(label)
	_check(names.is_ancestor_of(label) and label.material == names.material, "a name lies on it")
	_check((label.get_parent() as CanvasItem).y_sort_enabled, "the nearer of two over the farther one")
	var from := ShaderMaterial.new()
	from.shader = load("res://shaders/view_brightness.gdshader")
	for v: Array in [["brightness", 1.7], ["gamma", 1.9], ["color_profile", 2], ["is_town", true]]:
		from.set_shader_parameter(v[0], v[1])
	names.follow(from)
	_check(["brightness", "gamma", "color_profile", "is_town"].all(func(p): return names.material.get_shader_parameter(p) == from.get_shader_parameter(p)), "as bright as the picture")
	names.free()
