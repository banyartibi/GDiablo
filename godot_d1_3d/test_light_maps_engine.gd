extends SceneTree

# Engine-driven (run_tests.sh --all). Plan item 90, stage 3: the bridge hands out every wall and floor piece with its
# slope and gloss worked out from its own pixels, and the game view uses exactly that: no light map comes from a file.
# Runs on a temp copy of one save and diablo.ini. D1DE_TEST_SAVE=<n> takes another save, to time another level.
# needs-local: godot_d1_3d/bin

const View = preload("res://scripts/native_25d_view.gd")
static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
const FIRST_CATHEDRAL_SAVE := 50 # BitiAutoTest_1, a test-hero clone
const MAX_COST_US := 50000 # what the maps may add to entering a level

var _fails := 0
var _bridge


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _wait_until(cond: Callable, max_ms: int) -> bool:
	var end := Time.get_ticks_msec() + max_ms
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		OS.delay_msec(10)
	return cond.call()


func _start_game(save: int) -> bool:
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 1, 20000)
	_bridge.menu_select_single_player()
	_wait_until(func(): return int(_bridge.get_menu_mode()) == 2, 5000)
	_bridge.launch_hero_game(save, 0, true)
	var runs := _wait_until(func(): return _bridge.is_game_running() and not _bridge.is_level_loading(), 15000)
	_check(runs, "the game runs")
	OS.delay_msec(500)
	return runs


func _ids(grid: PackedInt32Array, from: int) -> Array:
	var seen := {}
	for id in grid:
		if id >= from:
			seen[id] = true
	return seen.keys()


func _is_flat(normal: Image) -> bool:
	for y in normal.get_height():
		for x in normal.get_width():
			var c := normal.get_pixel(x, y)
			if c.a > 0.5 and (absf(c.r - 0.5) > 0.02 or absf(c.g - 0.5) > 0.02):
				return false
	return true


func _check_lit(lit, plain: Texture2D, what: String) -> void:
	_check(lit is CanvasTexture and lit.diffuse_texture == plain, "%s is the engine's own picture" % what)
	if not lit is CanvasTexture:
		return
	var size := plain.get_size()
	_check(lit.normal_texture != null and lit.normal_texture.get_size() == size
		and lit.specular_texture != null and lit.specular_texture.get_size() == size, "%s has both maps in its own size" % what)
	_check(lit.normal_texture != null and not _is_flat(lit.normal_texture.get_image()), "%s has a relief" % what)


func _check_view(piece: int, archway: int) -> void:
	var view = View.new()
	view.diablo_bridge = _bridge
	view._has_piece_texture = true
	view._has_special_cel = true
	view.last_level_idx = 1
	_check(view.get_piece_texture(piece) == _bridge.get_dungeon_piece_lit_texture(piece), "the view draws the piece the bridge lit")
	_check(view.get_special_texture(archway) == _bridge.get_special_cel_lit_texture(archway), "and the archway")
	view.last_level_idx = 5
	_check(view.get_special_texture(archway) == null, "only Cathedral levels have archways")
	view.free()


func _init() -> void:
	var other := OS.get_environment("D1DE_TEST_SAVE")
	var save := int(other) if other != "" else FIRST_CATHEDRAL_SAVE
	var tmp := OS.get_cache_dir().path_join("d1de_light_maps_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	DirAccess.copy_absolute(MPQ_DIR.path_join("single_%d.hsv" % save), tmp.path_join("single_%d.hsv" % save))
	DirAccess.copy_absolute(MPQ_DIR.path_join("diablo.ini"), tmp.path_join("diablo.ini"))
	OS.set_environment("D1DE_SAVE_DIR", tmp)
	OS.set_environment("D1DE_CONFIG_DIR", tmp)
	_bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(_bridge)
	if not _bridge.has_method("get_dungeon_piece_lit_texture"):
		_check(false, "the bridge has get_dungeon_piece_lit_texture()")
		_finish(tmp)
		return
	_bridge.init_engine(MPQ_DIR)
	if not _start_game(save):
		_finish(tmp)
		return

	# owner, 2026-12-24 (41 frames a second in a crowd): the floor's light is worked out anew with every step of a burning
	# fight, 12,544 cells of it; by the engine's own code, with the script's answer
	if _bridge.has_method("lit_bytes"):
		var levels: PackedByteArray = _bridge.get_dungeon_light_grid()
		levels[5] = 15
		levels[6] = 200
		var lut := PackedByteArray([255, 243, 230, 217, 203, 189, 174, 158, 142, 124, 105, 84, 62, 38, 14, 0])
		var shown := PackedByteArray()
		shown.resize(levels.size())
		for i in shown.size():
			shown[i] = i % 3
		_check(levels.size() == 112 * 112 and _bridge.lit_bytes(levels, lut, PackedByteArray()) == View.lit_bytes(levels, lut, PackedByteArray()), "the floor's light, every cell")
		_check(_bridge.lit_bytes(levels, lut, shown) == View.lit_bytes(levels, lut, shown), "and without the solid ones")
		_check(_bridge.lit_bytes(levels, lut, PackedByteArray([1, 0])).size() == levels.size(), "a short mask is no harm")
		var since := Time.get_ticks_usec()
		_bridge.lit_bytes(levels, lut, shown)
		_check(Time.get_ticks_usec() - since < 300, "in under 0.3 ms")
	else:
		_check(false, "the bridge has lit_bytes()")

	_bridge.clear_dungeon_piece_cache()
	_check(_bridge.get_light_map_cost_us() == 0, "nothing is worked out before it is asked for")
	var pieces := _ids(_bridge.get_dungeon_grid(), 0)
	var archways := _ids(_bridge.get_dungeon_special_grid(), 1)
	var wall := -1
	for id in pieces:
		var lit = _bridge.get_dungeon_piece_lit_texture(id)
		if wall < 0 and lit != null and lit.get_height() >= 128:
			wall = id
	for id in archways:
		_bridge.get_special_cel_lit_texture(id)
	var cost := int(_bridge.get_light_map_cost_us())
	print("light maps of level %d: %d pieces, %d archways, %d us" % [_bridge.get_current_level(), pieces.size(), archways.size(), cost])
	if save == FIRST_CATHEDRAL_SAVE:
		_check(cost > 0 and cost <= MAX_COST_US, "they cost at most %d us" % MAX_COST_US)
		_check(wall >= 0 and not archways.is_empty(), "the level has a wall piece and an archway")
		_check_lit(_bridge.get_dungeon_piece_lit_texture(wall), _bridge.get_dungeon_piece_texture(wall), "wall piece %d" % wall)
		_check_lit(_bridge.get_special_cel_lit_texture(archways[0]), _bridge.get_special_cel_texture(archways[0]), "archway %d" % archways[0])
		var lit = _bridge.get_dungeon_piece_lit_texture(wall)
		_check(lit == _bridge.get_dungeon_piece_lit_texture(wall) and int(_bridge.get_light_map_cost_us()) == cost, "a piece is worked out once")
		_check(_bridge.get_dungeon_piece_lit_texture(-1) == null and _bridge.get_dungeon_piece_lit_texture(999999) == null
			and _bridge.get_special_cel_lit_texture(0) == null and _bridge.get_special_cel_lit_texture(999999) == null, "a missing piece has no picture")
		_check_view(wall, archways[0])
		_bridge.clear_dungeon_piece_cache()
		_check(int(_bridge.get_light_map_cost_us()) == 0 and _bridge.get_dungeon_piece_lit_texture(wall) != lit, "a new level starts empty")
	_finish(tmp)


func _finish(tmp: String) -> void:
	_bridge.quit_engine()
	for f in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(f))
	DirAccess.remove_absolute(tmp)
	print("ALL PASS: test_light_maps_engine" if _fails == 0 else "test_light_maps_engine FAILED (%d)" % _fails)
	quit(1 if _fails else 0)
