@tool
extends SceneTree

# needs-local: godot_d1_3d/bin/libdiablo.linux.template_debug.x86_64.so
# (the main scene only creates its views when the engine library is built; scripts/run_tests.sh skips this suite without it)

# Remake Phase 1 Task 6 (docs/superpowers/plans/2026-12-03-remake-p1-town-playable.md): the Remake art style
# in the Definitive Edition view. G cycles HD 2x -> Enhanced 1x -> Remake; Remake uses the Enhanced 1x path
# for everything it has not redrawn; the 3D Town layer exists only in Town while a game runs.

const RemakeCathedralReader = preload("res://scripts/remake/dungeon/cathedral_reader.gd")
const RemakeCathedralLevelBuilder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")

# A bridge with just what the Remake Cathedral wiring reads.
class StubBridge extends RefCounted:
	var til_bytes := PackedByteArray()
	var level := 1
	var til_reads := 0
	var dungeon_type := 1
	func get_dungeon_type() -> int:
		return dungeon_type
	func get_asset_bytes(_path: String) -> PackedByteArray:
		til_reads += 1
		return til_bytes
	func get_current_level() -> int:
		return level
	func get_rng_seed() -> int:
		return 77
	func get_active_lights() -> Array:
		return []
	func get_dungeon_light_grid() -> PackedByteArray:
		var g := PackedByteArray()
		g.resize(112 * 112)
		return g
	# plan item 59: a door's doorway piece, as _sync_door_tile_if_changed reads it
	var door_piece := -1
	func get_dungeon_tile(_x: int, _y: int) -> int:
		return door_piece
	func get_dungeon_piece_lit_texture(pid: int) -> Texture2D:
		return get_dungeon_piece_texture(pid)

	func get_dungeon_piece_texture(_pid: int) -> Texture2D:
		var img := Image.create(64, 160, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.5, 0.5, 0.5, 1.0))
		return ImageTexture.create_from_image(img)
	func get_dungeon_special_grid() -> PackedInt32Array:
		var g := PackedInt32Array()
		g.resize(112 * 112)
		return g
	func get_dungeon_trans_mask() -> PackedByteArray:
		var g := PackedByteArray()
		g.resize(112 * 112)
		return g

class QuestStub extends RefCounted:
	var asset_reads := 0
	var quest_calls := 0
	func get_asset_bytes(_p: String) -> PackedByteArray:
		asset_reads += 1
		return PackedByteArray()
	func get_quests_info() -> Array:
		quest_calls += 1
		return []

class SetLevelStub extends RefCounted:
	var value := 0
	func get_set_level_num() -> int:
		return value

# l1.til with two megatiles: id 1 = pieces (1,2,3,4), id 2 = pieces (5,6,7,8)
func _til_bytes() -> PackedByteArray:
	var b := PackedByteArray()
	for v in [1, 2, 3, 4, 5, 6, 7, 8]:
		b.append(v)
		b.append(0)
	return b

# a piece grid whose megatile blocks (i, j) in 10..29 decode to `id`; blocks listed in `odd` hold unmatched pieces
func _piece_grid(id: int, odd: Array = []) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(112 * 112)
	var quad: Array = [1, 2, 3, 4] if id == 1 else [5, 6, 7, 8]
	for j in range(10, 30):
		for i in range(10, 30):
			var base := (16 + 2 * j) * 112 + 16 + 2 * i
			var q: Array = [90, 91, 92, 93] if Vector2i(i, j) in odd else quad
			g[base] = q[0]
			g[base + 1] = q[1]
			g[base + 112] = q[2]
			g[base + 113] = q[3]
	return g

# the engine's solidity for a piece grid: 1 where the structure blocks (what a real level reports)
func _solid_for(grid: PackedInt32Array) -> PackedByteArray:
	var til := RemakeCathedralReader.parse_til(_til_bytes())
	var cells: Array = RemakeCathedralReader.cell_structure(RemakeCathedralReader.decode_megatiles(grid, til))
	var out := PackedByteArray()
	out.resize(112 * 112)
	# The bridge's classes: 0 void, 1 floor, 2 solid (3 doorway is not needed by these stubs).
	for i in out.size():
		var c: Dictionary = cells[i]
		if c.get("floor", &"") == &"void":
			out[i] = 0
		else:
			out[i] = 2 if RemakeCathedralLevelBuilder.blocks(c) else 1
	return out

func _all_blocks() -> Array:
	var a: Array = []
	for j in range(10, 30):
		for i in range(10, 30):
			a.append(Vector2i(i, j))
	return a

func _zero_grid() -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(112 * 112)
	return g

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	quit(1)

# Plan item 2: in a live tree the layer's build is sliced across frames; wait it out before asserting
# on what the finished build leaves behind (the depth cut, the walls).
func _wait_dungeon_built(view) -> void:
	var guard := 0
	while view.remake_dungeon_layer != null and is_instance_valid(view.remake_dungeon_layer) \
			and view.remake_dungeon_layer.building and guard < 4000:
		await process_frame
		guard += 1

func _depth_cut_materials(view) -> Array:
	return [view.char_lit_material, view.entity_hd_material, view.remake_sprite_cut_material]

func _depth_cut_on(view, layer) -> bool:
	for m: ShaderMaterial in _depth_cut_materials(view):
		if m.get_shader_parameter("remake_depth_cut") != true:
			_fail("%s should cut by the Cathedral depth while the layer lives" % str(m.shader.resource_path))
			return false
		if m.get_shader_parameter("depth_tex") != layer.depth_texture():
			_fail("%s should sample the layer's depth texture" % str(m.shader.resource_path))
			return false
		var bz = m.get_shader_parameter("cam_basis_z")
		if not (bz is Vector3) or not (bz as Vector3).is_equal_approx(layer.camera_basis_z()):
			_fail("%s should get the layer camera's basis z, has %s" % [str(m.shader.resource_path), str(bz)])
			return false
	if view._remake_plain_sprite_material() != view.remake_sprite_cut_material:
		_fail("objects and missiles without a material get the depth-cut sprite material while the layer lives")
		return false
	var spr := Sprite2D.new()
	view._remake_foot(spr, Vector3(12.5, 0.0, 14.5))
	var f = spr.get_instance_shader_parameter("foot_world")
	spr.free()
	if not (f is Vector3) or not (f as Vector3).is_equal_approx(Vector3(12.5, 0.0, 14.5)):
		_fail("_remake_foot should set the sprite's foot_world while the layer lives, got %s" % str(f))
		return false
	print("  PASS: Remake Cathedral depth cut on while the layer lives (materials, plain sprites, feet)")
	return true

func _depth_cut_off(view) -> bool:
	for m: ShaderMaterial in _depth_cut_materials(view):
		var v = m.get_shader_parameter("remake_depth_cut")
		if v != null and bool(v):
			_fail("%s must not cut without a Cathedral layer" % str(m.shader.resource_path))
			return false
	if view._remake_plain_sprite_material() != null:
		_fail("without a layer objects and missiles keep no material")
		return false
	var spr := Sprite2D.new()
	view._remake_foot(spr, Vector3(12.5, 0.0, 14.5))
	var f = spr.get_instance_shader_parameter("foot_world")
	spr.free()
	if f != null:
		_fail("_remake_foot must not touch sprites without a layer")
		return false
	print("  PASS: Remake Cathedral depth cut off without a layer")
	return true

func _initialize() -> void:
	var main_node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_node)
	await process_frame
	var view = main_node.native_25d_instance
	if view == null:
		_fail("no Definitive Edition view")
		return

	if view.get_art_style() != view.ArtStyle.DEFINITIVE:
		_fail("the view should start in Definitive")
		return
	# no game running: not Town, no layer
	if view._remake_town_active() or (view.remake_layer != null and is_instance_valid(view.remake_layer)):
		_fail("without a running game there must be no Remake Town layer")
		return
	print("  PASS: Remake style in the G cycle, Enhanced 1x fallback, no layer outside Town")

	# Final review finding 1: in Remake Town with no layer (after deactivate -> activate, which skips the tile
	# rebuild when the grid is unchanged), the view must ask for a rebuild and must NOT hide the tiles or the
	# 2D hero (that left NPCs over a black screen).
	var was_active: bool = view.is_active
	var was_level: int = view.last_level_idx
	view.is_active = true
	view.last_level_idx = 0
	view.pending_dungeon_rebuild = false
	view._dispose_remake_layer()
	if not view._remake_town_active():
		_fail("test setup: Remake Town should be active")
		return
	if view._remake_layer_live():
		_fail("test setup: no layer expected")
		return
	view._update_remake_layer(0.016, {})
	if not view.pending_dungeon_rebuild:
		_fail("Remake Town without a layer must request a rebuild")
		return
	if view._hero_in_layer({"player_class": 0}):
		_fail("without a layer the 2D hero must stay visible")
		return
	# Final review finding 3: a short solidity grid (unsafe-read window) must not build or crash
	var grid := PackedInt32Array()
	grid.resize(112 * 112)
	view._sync_remake_layer(grid, PackedByteArray())
	if view._remake_layer_live():
		_fail("a short solidity grid must not build a layer")
		return
	# Town NPCs in 3D (docs/superpowers/plans/2026-12-04-remake-town-npcs.md): an NPC goes to the layer, and its
	# 2D node hides, only while a layer is live; otherwise it stays 2D
	if view._remake_npc_key("Griswold the Blacksmith") != "":
		_fail("without a layer Griswold must stay 2D")
		return
	var lay = load("res://scripts/remake/town/remake_town_layer.gd").new()
	view.add_child(lay)
	var ground := PackedByteArray()
	ground.resize(112 * 112)
	lay.build({"ground": ground}, Vector2i(320, 180))
	view.remake_layer = lay
	if view._remake_npc_key("Griswold the Blacksmith") != "griswold":
		_fail("with a live layer in Town Griswold should be drawn in 3D")
		return
	if view._remake_npc_key("Fallen One") != "":
		_fail("a non-Town name must stay 2D")
		return
	view._dispose_remake_layer()
	view.is_active = was_active
	view.last_level_idx = was_level
	view.pending_dungeon_rebuild = false
	print("  PASS: Remake Town recovers a missing layer; short grids build nothing; NPCs go 3D only with a layer")

	# Remake Cathedral (docs/superpowers/plans/2026-12-06-remake-cathedral.md Task 8): the 3D crypt in levels 1-4
	var real_bridge = view.diablo_bridge
	var stub := StubBridge.new()
	stub.til_bytes = _til_bytes()
	view.diablo_bridge = stub
	view._init_bridge_caps()
	if not _depth_cut_off(view):
		return
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	view.is_active = true
	view.pending_dungeon_rebuild = false
	var lvl_expect := {-1: false, 0: false, 1: true, 2: true, 3: true, 4: true, 5: false, 9: false, 17: false}
	for lvl in lvl_expect:
		view.last_level_idx = lvl
		if view._remake_dungeon_active() != lvl_expect[lvl]:
			_fail("_remake_dungeon_active() on level %d should be %s" % [lvl, str(lvl_expect[lvl])])
			return
	# Final review I-1: a quest set level reads as level 1-4 but its dungeon type is not the Cathedral's
	view.last_level_idx = 1
	stub.dungeon_type = 2
	if view._remake_dungeon_active():
		_fail("dungeon type 2 on level 1 (a set level) must not be a Remake Cathedral")
		return
	stub.dungeon_type = 1
	if not view._remake_dungeon_active():
		_fail("dungeon type 1 on level 1 is the Remake Cathedral")
		return
	view.set_art_style(view.ArtStyle.LEGACY)
	if view._remake_dungeon_active():
		_fail("the Cathedral layer is Remake only")
		return
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	view.is_active = false
	if view._remake_dungeon_active():
		_fail("an inactive view (Legacy) has no Cathedral layer")
		return
	view.is_active = true
	# level 1 builds once; the same grid again keeps it
	view.remake_til = PackedInt32Array()
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	await _wait_dungeon_built(view)   # plan item 2: the build is sliced; the depth cut lands with it
	# The wait frames let the controller's one-shot "engine connected" re-acquire the real bridge; put the
	# stub back before anything asserts against the stubbed level.
	view.diablo_bridge = stub
	var first = view.remake_dungeon_layer
	if first == null or not is_instance_valid(first) or not view._remake_dungeon_layer_live():
		_fail("level 1 in Remake should build the Cathedral layer")
		return
	# plan item 59: a door opening swaps its doorway piece; under the live layer the new 2D wall sprite stays hidden
	var had_tile: bool = view._has_dungeon_tile
	view._has_dungeon_tile = true
	stub.door_piece = 7
	view._sync_door_tile_if_changed(20, 20)
	var door_spr = view.wall_sprites.get(Vector2i(20, 20), null)
	if door_spr == null or door_spr.visible:
		_fail("a doorway piece swapped under the live Remake layer must stay hidden (got %s)" % str(door_spr))
	else:
		print("  PASS: a swapped doorway piece stays hidden under the Remake layer")
	view._has_dungeon_tile = had_tile
	stub.door_piece = -1
	# Task 9: while the layer lives, the 2D sprite materials cut by its depth, and per-sprite feet are set
	if not _depth_cut_on(view, first):
		return
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	if view.remake_dungeon_layer != first or first.is_queued_for_deletion():
		_fail("an unchanged grid must keep the layer")
		return
	# a door opened: a few blocks change, the same level keeps its layer (re-decoded, not rebuilt)
	view._sync_remake_dungeon_layer(_piece_grid(1, [Vector2i(12, 12), Vector2i(13, 12)]), _solid_for(_piece_grid(1, [Vector2i(12, 12), Vector2i(13, 12)])))
	if view.remake_dungeon_layer != first or first.is_queued_for_deletion():
		_fail("a grid change on the same level (a door) must not rebuild the layer")
		return
	# Final review I-1: a lever moves walls without the structure following (the solidity now disagrees almost
	# everywhere, the grid keeps most blocks): not the fast path, rebuilt once, and the gate then falls back
	var lever_grid := _piece_grid(1, [Vector2i(14, 14), Vector2i(15, 14)])
	var lever_solid := PackedByteArray()
	lever_solid.resize(112 * 112)
	lever_solid.fill(1)
	view._sync_remake_dungeon_layer(lever_grid, lever_solid)
	if view.remake_dungeon_layer == first and not first.is_queued_for_deletion():
		_fail("a same-level grid change that breaks walkability must not take the fast path")
		return
	if view.remake_dungeon_layer != null or view._remake_dungeon_failed_level != 1:
		_fail("a rebuild that still exceeds the walkability gate must fall back to Enhanced 1x")
		return
	view._remake_dungeon_failed_level = -1
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	first = view.remake_dungeon_layer
	if first == null or not view._remake_dungeon_layer_live():
		_fail("test setup: the layer should be back after the failed lever rebuild")
		return
	if stub.til_reads != 1:
		_fail("l1.til should be read once per session, was read %d times" % stub.til_reads)
		return
	# the hero is drawn by the layer (every class since the heroes merge), the tiles are hidden
	if not view._hero_in_layer({"player_class": 0}) or not view._hero_in_layer({"player_class": 1}):
		_fail("every class is hidden from the 2D view while the Cathedral layer lives")
		return
	# a new level: the old layer is disposed once, a new one built once
	stub.level = 2
	view.last_level_idx = 2
	view._sync_remake_dungeon_layer(_piece_grid(2), _solid_for(_piece_grid(2)))
	var second = view.remake_dungeon_layer
	if second == first or not first.is_queued_for_deletion() or second == null or second.is_queued_for_deletion():
		_fail("a level change should dispose the old layer and build one new one")
		return
	# more than 30% of the blocks changing on the same level is a different dungeon: rebuilt
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	if view.remake_dungeon_layer == second or not second.is_queued_for_deletion():
		_fail("a grid that changes most blocks should rebuild the layer")
		return
	# leaving Remake, Town or level 5 disposes it
	var third = view.remake_dungeon_layer
	view.set_art_style(view.ArtStyle.LEGACY)
	view._update_remake_dungeon_layer(0.016, {})
	if view.remake_dungeon_layer != null or not third.is_queued_for_deletion():
		_fail("switching the art style away should dispose the Cathedral layer")
		return
	if not _depth_cut_off(view):
		return
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	var fourth = view.remake_dungeon_layer
	view.last_level_idx = 5
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	if view.remake_dungeon_layer != null or not fourth.is_queued_for_deletion():
		_fail("level 5 should have no Cathedral layer")
		return
	# a failing build (no l1.til): no layer, the Enhanced 1x tiles stay, no rebuild loop
	view.last_level_idx = 3
	view.remake_til = PackedInt32Array()
	stub.til_bytes = PackedByteArray()
	view._sync_remake_dungeon_layer(_piece_grid(1), _solid_for(_piece_grid(1)))
	if view.remake_dungeon_layer != null:
		_fail("a failed build must leave no layer")
		return
	if view._hero_in_layer({"player_class": 0}):
		_fail("without a layer the 2D hero stays visible")
		return
	view.pending_dungeon_rebuild = false
	view._update_remake_dungeon_layer(2.0, {})
	if view.pending_dungeon_rebuild:
		_fail("a failed Cathedral level must not request rebuilds in a loop")
		return
	# a til that does not fit the grid (no block decodes): failed, tiles stay; G (a style change) clears the failure
	view.last_level_idx = 2
	stub.til_bytes = _til_bytes()
	view.remake_til = PackedInt32Array()
	# the engine reports a real level's floors (an all-void grid means "not loaded yet", plan item 53)
	view._sync_remake_dungeon_layer(_piece_grid(1, _all_blocks()), _solid_for(_piece_grid(1)))
	if view.remake_dungeon_layer != null or view._remake_dungeon_failed_level != 2:
		_fail("a grid that decodes to no megatile must fail the build")
		return
	view.set_art_style(view.ArtStyle.LEGACY)
	view.set_art_style(view.ArtStyle.DEFINITIVE)
	if view._remake_dungeon_failed_level != -1:
		_fail("a style change should clear the failed level so G can retry")
		return
	# an empty piece grid has no blocks at all: failed
	# (plan item 53) with nothing walkable yet the engine has not filled the level: not built, not failed, retried
	view._sync_remake_dungeon_layer(PackedInt32Array(_zero_grid()), _solid_for(PackedInt32Array(_zero_grid())))
	if view.remake_dungeon_layer != null or view._remake_dungeon_failed_level != -1:
		_fail("an unfilled level must not be marked failed (plan item 53)")
		return
	view._sync_remake_dungeon_layer(PackedInt32Array(_zero_grid()), _solid_for(_piece_grid(1)))
	if view.remake_dungeon_layer != null or view._remake_dungeon_failed_level != 2:
		_fail("a grid with no blocks must fail the build")
		return
	view._remake_dungeon_failed_level = -1
	# decodes fine but the structure contradicts the engine's solidity almost everywhere: failed
	var all_floor := PackedByteArray()   # bridge class 1 everywhere: every wall cell disagrees
	all_floor.resize(112 * 112)
	all_floor.fill(1)
	var bad_solid := all_floor
	view._sync_remake_dungeon_layer(_piece_grid(1), bad_solid)
	var mism_failed: bool = view.remake_dungeon_layer == null and view._remake_dungeon_failed_level == 2
	view._remake_dungeon_failed_level = -1
	view.deactivate()
	if view._remake_dungeon_failed_level != -1:
		_fail("deactivate() should clear the failed level")
		return
	view.is_active = true
	if not mism_failed:
		_fail("a build with mismatches over 10%% of the walkable cells must fail")
		return
	view._dispose_remake_dungeon_layer()
	view.diablo_bridge = real_bridge
	view.is_active = was_active
	view.last_level_idx = was_level
	view.pending_dungeon_rebuild = false
	print("  PASS: Remake Cathedral layer: levels 1-4 only, built once, door keeps it, level change rebuilds once, failure falls back")

	# RC-3: a quest set level (the bridge's get_set_level_num > 0) gets its own level key; 0 and -1 (not readable)
	# keep the plain level number; a bridge without the getter too.
	var sl_bridge := SetLevelStub.new()
	var keep_bridge = view.diablo_bridge
	var keep_has: bool = view._has_set_level_num
	var keep_level: int = view.last_level_idx
	view.diablo_bridge = sl_bridge
	view._has_set_level_num = true
	view.last_level_idx = 1
	var keys := []
	for v in [0, -1, 1, 3]:
		sl_bridge.value = v
		keys.append(view._remake_level_key())
	view._has_set_level_num = false
	sl_bridge.value = 1
	keys.append(view._remake_level_key())
	view.diablo_bridge = keep_bridge
	view._has_set_level_num = keep_has
	view.last_level_idx = keep_level
	var want := [1, 1, view.SET_LEVEL_KEY_BASE + 1, view.SET_LEVEL_KEY_BASE + 3, 1]
	if keys != want:
		_fail("set-level keys: want %s, got %s" % [str(want), str(keys)])
		return
	if not RemakeCathedralSetPieces.pieces_for(view.SET_LEVEL_KEY_BASE + 1, null).is_empty():
		_fail("no regular-level set piece may be searched for in a quest set level")
		return
	print("  PASS: quest set levels get their own Remake level key and no regular set pieces")

	# Plan item 44: with match_all the quest list is not consulted (it omits quests not met yet) and the level's set
	# pieces are still looked for: the Butcher room's .dun is read on level 2 even with an empty quest list.
	var qs := QuestStub.new()
	var keep_b = view.diablo_bridge
	view.diablo_bridge = qs
	view._remake_locate_set_pieces(2, null, PackedInt32Array(), true)
	var all_reads := qs.asset_reads
	var all_quests := qs.quest_calls
	qs.asset_reads = 0
	view._remake_locate_set_pieces(2)
	view.diablo_bridge = keep_b
	if all_quests != 0 or all_reads != 1 or qs.quest_calls != 1 or qs.asset_reads != 0:
		_fail("match_all: quests %d reads %d; filtered: quests %d reads %d" % [all_quests, all_reads, qs.quest_calls, qs.asset_reads])
		return
	print("  PASS: set pieces are found by tile match even before the player meets the quest")

	# Plan item 47: the piece bands' door edges come from the engine's door objects; a door listed after the build
	# (the list was short at level entry) must be noticed, a door already built or a non-door must not.
	var built_doors: Dictionary = view.remake_door_cells([{"type": 42, "tile_x": 20, "tile_y": 30}, {"type": 5, "tile_x": 1, "tile_y": 1}])
	if built_doors.size() != 1 or built_doors.get(Vector2i(20, 30), &"") != &"nw":
		_fail("door cells: %s" % str(built_doors))
		return
	var later: Dictionary = view.remake_door_cells([{"type": 42, "tile_x": 20, "tile_y": 30}, {"type": 43, "tile_x": 40, "tile_y": 41}])
	if view.remake_doors_missing(built_doors, built_doors) or not view.remake_doors_missing(built_doors, later) \
			or later.get(Vector2i(40, 41), &"") != &"ne" or view.remake_doors_missing(later, built_doors):
		_fail("a door listed after the build must trigger the rebuild, nothing else")
		return
	print("  PASS: a door object listed after the piece layer's build is noticed (plan item 47)")

	# Plan item 53: a game loaded straight into a dungeon activates the view before the engine's solidity grid is
	# filled (all 0, "3075 mismatches over 0 walkable cells"); that is not a failed level, the build waits for it.
	var empty := PackedByteArray()
	empty.resize(112 * 112)
	var ready := empty.duplicate()
	ready[50 * 112 + 50] = 1
	var door_only := empty.duplicate()
	door_only[60 * 112 + 60] = 3
	if view.remake_solidity_ready(empty) or view.remake_solidity_ready(PackedByteArray()) \
			or not view.remake_solidity_ready(ready) or not view.remake_solidity_ready(door_only):
		_fail("a solidity grid without a walkable cell is not readable yet; one with a floor or doorway cell is")
		return
	print("  PASS: an unfilled solidity grid is not a failed Remake build (plan item 53)")

	print("ALL PASS: test_remake_style")
	quit(0)
