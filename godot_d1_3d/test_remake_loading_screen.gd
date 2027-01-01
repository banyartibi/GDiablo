extends SceneTree

# Plan items 71 and 100: the loading screens. Engine-free: every theme has its picture, the engine's word on where a load is
# heading picks it (Definitive only), and the receiver shows it on every load: between levels, and while a game is being started,
# when the engine does not call it a running game yet (until 2026-12-24 the main menu stood there, frozen).

const L = preload("res://scripts/remake/loading/remake_loading_screen.gd")
const NONE := Vector2i(-1, 0)
const NOT_YET := Vector2i(-2, 0)

var _failed := false

class MockBridge extends Node:
	var running := false
	var loading := false
	var heading := Vector2i(-1, 0)
	var held := false
	func is_game_running() -> bool: return running
	func is_level_loading() -> bool: return loading
	func get_loading_level() -> Vector2i: return heading
	func set_game_logic_hold(on: bool) -> void: held = on

class MockView extends Node:
	enum ArtStyle { LEGACY, DEFINITIVE }
	var art_style := ArtStyle.DEFINITIVE
	var is_active := true
	var pending := false
	var remake_loading_hold := false
	func remake_build_pending() -> bool: return pending
	func set_remake_loading_hold(on: bool) -> void: remake_loading_hold = on

func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   " + what)
	else:
		print("  FAIL " + what)
		_failed = true

func _initialize() -> void:
	print("test_remake_loading_screen")
	_test_pictures()
	_test_between_levels()
	_test_starting_a_game()
	_test_legacy()
	print("RESULT: " + ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)

func _picture(t: String) -> String:
	return L.DIR + t + ".png"

func _test_pictures() -> void:
	var want := {Vector2i(0, 0): "town", Vector2i(1, 0): "cathedral", Vector2i(2, 0): "catacombs", Vector2i(3, 0): "caves",
		Vector2i(4, 0): "hell", Vector2i(5, 0): "hive", Vector2i(6, 0): "crypt",
		Vector2i(1, 1): "skeleton_king", Vector2i(2, 2): "catacombs", Vector2i(3, 4): "caves", Vector2i(1, 5): "cathedral",
		Vector2i(99, 0): "cathedral"}
	for to: Vector2i in want:
		var p := L.image_path(true, to)
		check(p == _picture(want[to]), "type %d, quest level %d: %s" % [to.x, to.y, want[to]])
		var tex: Texture2D = load(p) if ResourceLoader.exists(p) else null
		check(tex != null and tex.get_size() == Vector2(2560, 1200), "  and there is such a picture")
		check(L.image_path(false, to) == "", "  Legacy: the black screen")
	check(L.image_path(true, NONE) == "" and L.image_path(true, NOT_YET) == "", "not known (yet): none")

func _receiver(mb: MockBridge, mv: MockView) -> Node3D:
	var r := Node3D.new()
	r.set_script(load("res://scripts/bridge_receiver.gd"))
	r.setup_loading_screen()
	r.diablo_bridge = mb
	r.native_25d_instance = mv
	return r

func _shows(r: Node3D, t: String) -> bool:
	return r.loading_layer.visible and r.loading_image.visible and r._ld_path == _picture(t)

func _test_between_levels() -> void:
	print("-- between two levels")
	var mb := MockBridge.new()
	var mv := MockView.new()
	var r := _receiver(mb, mv)
	mb.running = true
	r._update_loading_screen(0.016)
	check(not r.loading_layer.visible, "playing: no loading screen")
	mb.loading = true   # the hero stands on the stairs; ShowProgress has not begun
	r._update_loading_screen(0.016)
	check(r.loading_layer.visible, "the load begins")
	mb.heading = Vector2i(2, 0)
	r._update_loading_screen(0.016)
	check(_shows(r, "catacombs"), "the Catacombs as soon as the engine says so")
	check(r.loading_label.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM and r.loading_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT, "Loading... in the lower right corner")
	check(r.loading_label.get_theme_color("font_color").get_luminance() > 0.6 and r.loading_label.get_theme_constant("outline_size") > 0, "light, with a dark edge: to be read on a red picture")
	r._update_loading_screen(1.0)
	check(r.loading_image.modulate.a == 1.0, "faded in")
	mb.loading = false   # the engine is done, the level is still being built in Godot
	mb.heading = NONE
	mv.pending = true
	r._update_loading_screen(0.5)
	check(_shows(r, "catacombs") and mb.held and r.loading_image.modulate.a == 1.0, "the picture stays while the level is built, the game waits")
	mv.pending = false
	r._update_loading_screen(0.016)
	check(not r.loading_layer.visible and not mb.held, "then the game")
	mb.loading = true
	mb.heading = Vector2i(0, 0)
	r._update_loading_screen(0.016)
	check(_shows(r, "town") and r.loading_image.modulate.a < 0.5, "the next load: its own picture, faded in anew")
	r.free()
	mb.free()
	mv.free()

func _test_starting_a_game() -> void:
	print("-- starting a game")
	var mb := MockBridge.new()
	var mv := MockView.new()
	mv.is_active = false   # the view wakes when the game runs
	var r := _receiver(mb, mv)
	r._update_loading_screen(0.016)
	check(not r.loading_layer.visible, "the main menu: no loading screen")
	mb.loading = true   # a flag left over from a game that was left on the stairs must not hide the menu
	r._update_loading_screen(0.016)
	check(not r.loading_layer.visible, "nothing is being loaded: the menu stays")
	mb.heading = NOT_YET
	r._update_loading_screen(0.016)
	check(r.loading_layer.visible and not r.loading_image.visible, "a saved game is opened: the menu is covered")
	mb.heading = Vector2i(3, 0)
	r._update_loading_screen(0.016)
	check(_shows(r, "caves"), "the save was in the Caves")
	mb.loading = false
	mb.heading = NONE
	r._update_loading_screen(0.016)
	check(_shows(r, "caves"), "loaded, the game about to run: the menu does not flash up")
	mb.running = true
	mb.loading = true   # until the engine has faded the level in
	mv.is_active = true
	r._update_loading_screen(0.016)
	check(_shows(r, "caves"), "it runs, not faded in yet: still the picture")
	mb.loading = false
	r._update_loading_screen(0.016)
	r._update_loading_screen(0.3)
	check(not r.loading_layer.visible, "then the game")
	mb.running = false   # a start that comes to nothing
	mb.loading = true
	mb.heading = Vector2i(0, 0)
	r._update_loading_screen(0.016)
	mb.loading = false
	mb.heading = NONE
	r._update_loading_screen(0.2)
	r._update_loading_screen(0.2)
	check(not r.loading_layer.visible, "a start that fails gives the menu back")
	r.free()
	mb.free()
	mv.free()

func _test_legacy() -> void:
	print("-- Legacy")
	var mb := MockBridge.new()
	var mv := MockView.new()
	mv.art_style = MockView.ArtStyle.LEGACY
	var r := _receiver(mb, mv)
	mb.running = true
	mb.loading = true
	mb.heading = Vector2i(4, 0)
	r._update_loading_screen(0.016)
	check(r.loading_layer.visible and not r.loading_image.visible and r._ld_path == "", "the classic screen, no picture")
	check(r.loading_label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER and r.loading_label.get_theme_font_size("font_size") == 44, "Loading... large, in the middle")
	check(r.loading_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and r.loading_label.get_theme_color("font_color").is_equal_approx(Color(0.851, 0.149, 0.102)), "in the old red")
	check(r.loading_rect.color == Color(0, 0, 0, 1), "on black")
	mb.loading = false
	mb.heading = NONE
	r._update_loading_screen(0.016)
	check(not r.loading_layer.visible, "gone on the first frame after the load")
	r.free()
	mb.free()
	mv.free()
