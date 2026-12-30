extends SceneTree

# Remake Cathedral Task 7 (docs/superpowers/plans/2026-12-06-remake-cathedral.md): the live 3D dungeon layer.
# A synthetic 10 x 10 room (cells 10..19), walls along its north (NE edges of row 10) and west (NW edges of
# column 10) sides, a column in the corner, everything else void.

const RemakeDungeonLayer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")

const GRID := 112

var _failed := false

func _fail(msg: String) -> void:
	print("FAIL: " + msg)
	_failed = true

func _level() -> Dictionary:
	var cells: Array = []
	cells.resize(GRID * GRID)
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	solidity.fill(1)
	for y in GRID:
		for x in GRID:
			var c := {"floor": &"void", "nw": &"", "ne": &"", "column": false}
			if x >= 10 and x < 20 and y >= 10 and y < 20:
				c["floor"] = &"stone"
				if y == 10 and x > 10:
					c["ne"] = &"wall"
				elif x == 10 and y > 10:
					c["nw"] = &"wall"
				elif x == 10 and y == 10:
					c["column"] = true
				else:
					solidity[y * GRID + x] = 0
			cells[y * GRID + x] = c
	var lights := [
		{"type": 0, "tile_x": 15, "tile_y": 15, "radius": 10.0},   # the hero's own light: the light map's job
		{"type": 1, "tile_x": 11, "tile_y": 11, "radius": 8.0},
		{"type": 1, "tile_x": 18, "tile_y": 11, "radius": 8.0},
		{"type": 1, "tile_x": 11, "tile_y": 18, "radius": 1.0},
		{"type": 1, "tile_x": 18, "tile_y": 18, "radius": 12.0},
		{"type": 1, "tile_x": 14, "tile_y": 11, "radius": 4.0},
		{"type": 2, "tile_x": 16, "tile_y": 16, "radius": 5.0},    # a missile: not a torch
	]
	return {"cells": cells, "solidity": solidity, "seed": 1234, "objects": [], "lights": lights}

# global_shader_parameter_get() is editor-only (null headless, an error on a GPU), so the layer records the
# value it last gave the global.
func _light_enabled() -> float:
	return RemakeDungeonLayer.light_map_enabled_set

func _grid(level: int) -> PackedByteArray:
	var g := PackedByteArray()
	g.resize(GRID * GRID)
	g.fill(level)
	return g

func _hero_count(w: Node3D, layer) -> int:
	var n := 0
	for c in w.get_children():
		if c == layer.hero:
			n += 1
	return n

func _fade_of(layer, cell: Vector2i) -> float:
	var arr: Array = layer.walls.get(cell, [])
	if arr.is_empty():
		return -1.0
	var v = (arr[0] as GeometryInstance3D).get_instance_shader_parameter("fade")
	return 0.0 if v == null else float(v)

# Task 9: a second viewport on the same World3D renders the layer's camera view into a packed depth texture.
func _check_depth_target(layer) -> void:
	var tex: Texture2D = layer.depth_texture()
	if tex == null:
		_fail("depth_texture() should return the depth viewport's texture")
		return
	var dvp: SubViewport = layer.depth_viewport
	if dvp == null or dvp.find_world_3d() != layer.viewport.find_world_3d():
		_fail("the depth viewport must share the layer's World3D")
		return
	if dvp.size != layer.viewport.size:
		_fail("the depth viewport should match the layer's size, %s vs %s" % [str(dvp.size), str(layer.viewport.size)])
	if dvp.msaa_3d != Viewport.MSAA_DISABLED or dvp.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED or dvp.positional_shadow_atlas_size != 0:
		_fail("the depth viewport packs exact bytes: no MSAA, no FXAA, no shadow atlas")
	var dcam: Camera3D = layer.depth_camera
	var quad_bit: int = 1 << (RemakeDungeonLayer.DEPTH_QUAD_LAYER - 1)
	if (layer.camera.cull_mask & quad_bit) != 0:
		_fail("the layer's own camera must not see the depth quad")
	if (dcam.cull_mask & quad_bit) == 0:
		_fail("the depth camera must see the depth quad")
	var prop_bit: int = 1 << (RemakeDungeonLayer.SetPieces.NO_DEPTH_LAYER - 1)
	if (dcam.cull_mask & prop_bit) != 0 or (layer.camera.cull_mask & prop_bit) == 0:
		_fail("big set-piece props are on a layer the main camera sees and the depth camera does not")
	if dcam.environment == null or dcam.environment.tonemap_mode != Environment.TONE_MAPPER_LINEAR or dcam.environment.glow_enabled or dcam.environment.ssao_enabled or dcam.environment.adjustment_enabled:
		_fail("the depth camera's environment must pass colours through (linear, no glow, SSAO or adjustments)")
	# the depth camera follows the layer's camera
	layer.update(0.016, Vector2(120.0, 340.0), 1.5, Vector2i(800, 450), {"pos_x": 15.0, "pos_y": 15.0}, PackedByteArray(), PackedByteArray())
	if not dcam.transform.is_equal_approx(layer.camera.transform) or absf(dcam.size - layer.camera.size) > 0.0001 or dcam.projection != layer.camera.projection:
		_fail("the depth camera should copy the layer camera's transform and projection")
	if dvp.size != Vector2i(800, 450):
		_fail("the depth viewport should follow a view size change, is %s" % str(dvp.size))
	if not _failed:
		print("  PASS: depth target: shared world, own quad layer, pass-through environment, synced camera")

# sprite_plane_depth(): the camera-space depth of the foot point (distance along the view direction).
func _check_sprite_plane_depth() -> void:
	var cam := Camera3D.new()
	RemakeProjection.configure_camera(cam, Vector2i(640, 360), 1.0, Vector3(15.0, 0.0, 15.0))
	var xf := cam.transform
	cam.free()
	for foot: Vector3 in [Vector3(15.0, 0.0, 15.0), Vector3(14.5, 0.0, 16.5), Vector3(30.0, 0.0, 2.0), Vector3(10.0, 1.0, 12.0)]:
		var want := -(xf.affine_inverse() * foot).z
		var got := RemakeDungeonLayer.sprite_plane_depth(foot, xf)
		if absf(got - want) > 0.0001:
			_fail("sprite_plane_depth(%s) should be %f, got %f" % [str(foot), want, got])
	# the focus sits CAMERA_DISTANCE in front of the camera; a cell nearer the camera (+X +Z) is less deep
	if absf(RemakeDungeonLayer.sprite_plane_depth(Vector3(15.0, 0.0, 15.0), xf) - RemakeProjection.CAMERA_DISTANCE) > 0.001:
		_fail("the camera's focus should be CAMERA_DISTANCE deep")
	if RemakeDungeonLayer.sprite_plane_depth(Vector3(16.0, 0.0, 16.0), xf) >= RemakeDungeonLayer.sprite_plane_depth(Vector3(15.0, 0.0, 15.0), xf):
		_fail("a cell nearer the camera should be less deep")
	if not _failed:
		print("  PASS: sprite_plane_depth is the foot point's camera-space depth")

# Both entity shaders carry the cut behind remake_depth_cut (default false); a sprite with no material gets
# remake_sprite_depth_cut.gdshader.
func _check_depth_cut_shaders() -> void:
	var inc := FileAccess.get_file_as_string("res://shaders/remake/remake_depth_cut.gdshaderinc")
	if not inc.contains("uniform bool remake_depth_cut = false;"):
		_fail("remake_depth_cut.gdshaderinc must declare `uniform bool remake_depth_cut = false;`")
	for u in ["uniform sampler2D depth_tex", "uniform vec3 cam_basis_z", "instance uniform vec3 foot_world", "0.05"]:
		if not inc.contains(u):
			_fail("remake_depth_cut.gdshaderinc should hold `%s`" % u)
	for path in ["res://shaders/entity_lit.gdshader", "res://shaders/entity_hd_upscaler.gdshader", "res://shaders/remake/remake_sprite_depth_cut.gdshader"]:
		var src := FileAccess.get_file_as_string(path)
		if not src.contains("#include \"res://shaders/remake/remake_depth_cut.gdshaderinc\""):
			_fail("%s should include remake_depth_cut.gdshaderinc" % path)
		if not src.contains("remake_depth_cut_discards("):
			_fail("%s should discard through remake_depth_cut_discards()" % path)
	# compiles (the entity shaders are not compiled here: entity_color_step(TEXTURE) logs a dummy-renderer error
	# headless; the GPU capture compiles entity_hd_upscaler.gdshader with the cut on)
	var plain := ShaderMaterial.new()
	plain.shader = load("res://shaders/remake/remake_sprite_depth_cut.gdshader")
	var v = plain.get_shader_parameter("remake_depth_cut")
	if v != null and bool(v):
		_fail("remake_depth_cut must default to false")
	if not _failed:
		print("  PASS: the depth cut include is in both entity shaders and the plain sprite shader, off by default")

func _obj(id: int, type: int, x: int, y: int, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "type": type, "tile_x": x, "tile_y": y}
	d.merge(extra, true)
	return d

func _check_objects() -> void:
	var lvl := _level()
	var layer = RemakeDungeonLayer.new()
	root.add_child(layer)
	(lvl["cells"] as Array)[10 * GRID + 14]["ne"] = &"door"
	lvl["lights"] = [{"type": 1, "tile_x": 12, "tile_y": 15, "radius": 6.0}, {"type": 1, "tile_x": 17, "tile_y": 17, "radius": 6.0}]
	layer.build(lvl, Vector2i(320, 180))
	await _wait_built(layer)
	var objs: Array = [
		_obj(1, 5, 12, 12),                         # chest_small, closed
		_obj(2, 1, 14, 10),                         # door with a leaf
		_obj(3, 1, 16, 16),                         # door without a leaf: not drawn
		_obj(4, 0, 12, 14),                         # brazier: has a Flame
		_obj(5, 999, 13, 13),                       # unmapped type
		_obj(6, 57, 17, 12),                        # barrel
		_obj(7, 44, 15, 10),                        # torch (wall kind), NE wall
		_obj(8, 44, 10, 15),                        # torch on the NW wall
	]
	layer.update_objects(objs)
	var drawn: PackedInt32Array = layer.drawn_object_ids()
	var want := [1, 2, 4, 6, 7, 8]
	var got := Array(drawn)
	got.sort()
	if got != want:
		_fail("drawn_object_ids should be %s, is %s" % [str(want), str(got)])
	else:
		print("  PASS: objects spawn; doors without a leaf and unmapped types are not drawn")
	var chest: Node3D = layer.world.find_child("Obj_1", true, false)
	var chest_at := Vector2(12.5, 12.5) + RemakeDungeonLayer.Objects.shift_of(&"chest_small", 0.0)   # item 94: where the original draws it
	if chest == null or absf(chest.position.x - chest_at.x) > 0.001 or absf(chest.position.z - chest_at.y) > 0.001:
		_fail("chest should stand at its place in the cell (12, 12): %s" % chest_at)
		return
	var b_ne: Node3D = layer.world.find_child("Obj_7", true, false)
	var b_nw: Node3D = layer.world.find_child("Obj_8", true, false)
	if b_ne == null or b_nw == null or absf(b_ne.rotation.y) > 0.001 or absf(b_nw.rotation.y - deg_to_rad(90.0)) > 0.001:
		_fail("a torch goes on the NE edge by default and is turned onto the NW wall where only that has a wall")
	else:
		print("  PASS: placement at the cell centre; wall props pick their wall edge")
	var lid: Node3D = chest.find_child("Lid", true, false)
	var closed_xf: Transform3D = lid.transform if lid != null else Transform3D.IDENTITY
	var opened := objs.duplicate(true)
	opened[0]["anim_frame"] = 2
	layer.update_objects(opened)
	layer.advance_objects(0.15)
	var mid_xf: Transform3D = lid.transform if lid != null else Transform3D.IDENTITY
	layer.advance_objects(0.2)
	var end_xf: Transform3D = lid.transform if lid != null else Transform3D.IDENTITY
	if lid == null or mid_xf.is_equal_approx(closed_xf) or mid_xf.is_equal_approx(end_xf) or end_xf.is_equal_approx(closed_xf):
		_fail("the chest lid should be part-way at 0.15 s and open after 0.35 s")
	else:
		print("  PASS: a state change animates over 0.3 s")
	var leaf: Node3D = (layer.door_leaves[Vector2i(14, 10)] as Array)[0]
	var hinge: Node3D = leaf.get_node("Hinge")
	if absf(hinge.rotation.y) > 0.001:
		_fail("a closed door leaf should not be turned")
	opened[1]["is_open"] = true
	layer.update_objects(opened)
	layer.advance_objects(0.15)
	var half := absf(hinge.rotation.y)
	layer.advance_objects(0.2)
	if half < 0.1 or half > deg_to_rad(89.0) or absf(absf(hinge.rotation.y) - deg_to_rad(90.0)) > 0.001:
		_fail("the door leaf should swing to 90 degrees over 0.3 s (half-way %f, end %f)" % [half, hinge.rotation.y])
	else:
		print("  PASS: door open swings the leaf")
	var flame: OmniLight3D = layer.world.find_child("Flame", true, false)
	if flame == null or not layer.torch_lights().has(flame):
		_fail("the brazier's Flame should be one of the layer's torch lights")
	# owner, 2026-12-24: the bowl right under a flame kept its light off the floor round its foot
	for m: MeshInstance3D in flame.get_parent().find_children("*", "MeshInstance3D", true, false):
		if m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		if (flame.shadow_caster_mask & m.layers) != 0:
			_fail("the brazier's %s stands in its own flame's light" % m.name)
		if (layer.key_light.shadow_caster_mask & m.layers) == 0 or (layer.lantern.shadow_caster_mask & m.layers) == 0:
			_fail("the brazier's %s throws a shadow in the other lights" % m.name)
		if (layer.camera.cull_mask & m.layers) == 0 or (flame.light_cull_mask & m.layers) == 0:
			_fail("the brazier's %s is seen and lit" % m.name)
		if (layer.depth_camera.cull_mask & m.layers) == 0:
			_fail("the depth camera sees the brazier's %s, so that it cuts sprites behind it" % m.name)
	if layer.hero != null:
		for m: MeshInstance3D in layer.hero.find_children("*", "MeshInstance3D", true, false):
			if (flame.shadow_caster_mask & m.layers) == 0:
				_fail("figures throw shadows in a flame's light")
	var near_engine: Node = layer.world.find_child("EngineTorch_12_15", true, false)
	var far_engine: Node = layer.world.find_child("EngineTorch_17_17", true, false)
	if near_engine != null and not near_engine.is_queued_for_deletion():
		_fail("the engine light at (12,15) is within 1 cell of the brazier at (12,14) and should be dropped")
	if far_engine == null:
		_fail("the far engine light should stay")
	layer.add_engine_lights([{"type": 1, "tile_x": 13, "tile_y": 14, "radius": 6.0}])
	if layer.world.find_child("EngineTorch_13_14", true, false) != null:
		_fail("an engine light next to a torch prop must not be added")
	else:
		print("  PASS: torch props are the warm lights; nearby engine lights are not doubled")
	var lights_before: int = layer.torch_lights().size()
	layer.update_objects([objs[1]])
	await process_frame
	if Array(layer.drawn_object_ids()) != [2] or layer.world.find_child("Obj_1", true, false) != null:
		_fail("objects no longer listed should be removed")
	elif layer.torch_lights().size() >= lights_before:
		_fail("a despawned torch's Flame should leave the torch list")
	else:
		print("  PASS: despawn removes the node")
	_breaking(layer)
	_things_behind_walls(layer)
	layer.free()

# Owner, 2026-12-30: barrels, chests, books and whatever else he could use cannot be seen behind a wall. As long as the engine says that
# there is something to do with them they show through it, in a quiet grey.
func _things_behind_walls(layer) -> void:
	var cover := PackedByteArray()
	cover.resize(GRID * GRID)
	cover[14 * GRID + 13] = 255              # in front of the cell (13, 13)
	var shapes := func(id: int) -> Array:
		var node: Node3D = layer.world.find_child("Obj_%d" % id, true, false)
		return node.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.material_overlay != null) if node != null else []
	var use := {"selectable": true}
	# chests, barrel, trapped chest, sign, pod, urn, sarcophagi, bookcase, books, racks, shrine, fountain, lever
	for type: int in [5, 6, 7, 57, 58, 70, 97, 99, 101, 48, 108, 55, 41, 86, 56, 77, 59, 81, 4]:
		var here := 1000 + type            # a dropped one keeps its name until the frame ends
		var thing := _obj(here, type, 13, 13, use)
		layer.update_objects([thing, _obj(here + 500, type, 16, 13, use)], cover)
		var seen: Array = shapes.call(here)
		if seen.is_empty() or seen.any(func(m): return m.material_overlay != RemakeSilhouette.of(RemakeSilhouette.THING)):
			_fail("an object of type %d that can be used shows through the wall in front of it" % type)
		if not shapes.call(here + 500).is_empty():
			_fail("one of type %d with nothing in front of it has no shape" % type)
		thing["selectable"] = false
		layer.update_objects([thing], cover)
		if not shapes.call(here).is_empty():
			_fail("an object of type %d that is used up shows no more" % type)
	layer.update_objects([])
	layer.update_objects([_obj(70, 57, 13, 13, use), _obj(72, 0, 13, 13), _obj(73, 20, 13, 13, use)])
	if not shapes.call(70).is_empty():
		_fail("before the walls are known nothing shows")
	layer.update_objects([_obj(70, 57, 13, 13, use), _obj(72, 0, 13, 13), _obj(73, 20, 13, 13, use)], cover)
	if shapes.call(70).is_empty() or not shapes.call(72).is_empty() or not shapes.call(73).is_empty():
		_fail("once they are the barrel shows; a brazier and a cross, that hold nothing, never do")
	var grey: Color = RemakeSilhouette.THING
	if maxf(maxf(absf(grey.r - grey.g), absf(grey.g - grey.b)), absf(grey.r - grey.b)) > 0.06 or grey.get_luminance() * grey.a >= 0.2:
		_fail("their colour is a dark grey (the owner chose the darkest of three): %s" % grey)
	for c: Color in [RemakeSilhouette.THING, RemakeSilhouette.LOOT]:
		if not bool(RemakeSilhouette.of(c).get_shader_parameter("only_in_light")):
			_fail("a thing shows only where light falls, or every dark room would tell what is in it")
	if bool(RemakeSilhouette.of(RemakeSilhouette.ENEMY).get_shader_parameter("only_in_light")):
		_fail("an enemy's shape is as it was")
	layer.update_objects([])
	print("  PASS: what can be used shows through a wall")

# Plan item 116: a barrel, an urn or a pod that breaks flies apart, and the explosive ones burst into fire. In the original both
# are in the object's own pictures.
func _breaking(layer) -> void:
	const FX = RemakeDungeonLayer.FxHost.MissileFx
	layer.fx_host.focus = Vector3(13, 0, 13)
	for row: Array in [[57, [FX.GFX_BREAK_BARREL]], [58, [FX.GFX_BREAK_BARREL, FX.GFX_POWDER_BLAST]], [99, [FX.GFX_BREAK_POD]],
			[100, [FX.GFX_BREAK_POD, FX.GFX_POWDER_BLAST]], [101, [FX.GFX_BREAK_URN]], [102, [FX.GFX_BREAK_URN, FX.GFX_POWDER_BLAST]]]:
		layer.update_objects([])
		layer.fx_host.clear()
		var thing := _obj(60, row[0], 13, 13)
		layer.update_objects([thing])
		var before: int = layer.fx_host.effects.size()
		thing["anim_frame"] = 2
		layer.update_objects([thing])
		thing["anim_frame"] = 3
		layer.update_objects([thing])
		var played: Array = layer.fx_host.effects.values().map(func(f): return f.graphic)
		played.sort()
		var want: Array = row[1].duplicate()
		want.sort()
		if before != 0 or played != want:
			_fail("breaking object type %d plays %s once, not %s" % [row[0], want, played])
		layer.update_objects([])
		layer.fx_host.clear()
		layer.update_objects([thing])
		if not layer.fx_host.effects.is_empty():
			_fail("object type %d was broken before we came: nothing plays" % row[0])
	layer.update_objects([])
	layer.fx_host.clear()
	print("  PASS: barrels, urns and pods fly apart, the explosive ones in fire")

func _initialize() -> void:
	var layer = RemakeDungeonLayer.new()
	root.add_child(layer)
	var level := _level()
	layer.build(level, Vector2i(640, 360))
	await process_frame
	while layer.building:      # a slow machine takes more than one frame for it
		await process_frame
	var w: Node3D = layer.world
	if w == null:
		_fail("build() made no world")
		quit(1)
		return
	if w.get_node_or_null("CathedralLevel") == null:
		_fail("the world should hold the builder's root CathedralLevel")
	if layer.hero == null or layer.hero.get_parent() != w:
		_fail("the world should hold a default hero")
	if layer.camera == null or not layer.camera.current or layer.viewport == null or not layer.viewport.own_world_3d:
		_fail("the layer needs its own SubViewport world and a current camera")
	if absf(_light_enabled() - 1.0) > 0.0001:
		_fail("remake_light_map_enabled should be 1 while the layer lives, is %s" % str(_light_enabled()))
	if not _failed:
		print("  PASS: build makes the world, the root, the hero and enables the light map")

	# hero hook: one hero child, the default one freed, a caller's node kept
	var default_hero: Node3D = layer.hero
	var mine := Node3D.new()
	layer.set_hero_node(mine)
	await process_frame
	if layer.hero != mine or mine.get_parent() != w or _hero_count(w, layer) != 1:
		_fail("set_hero_node should make the new node the one hero in the world")
	if is_instance_valid(default_hero):
		_fail("the default hero, created by the layer, should be freed when replaced")
	var other := Node3D.new()
	layer.set_hero_node(other)
	await process_frame
	if not is_instance_valid(mine) or mine.get_parent() != null:
		_fail("a caller's hero node is detached, never freed, when replaced")
	var heroes := 0
	for c in w.get_children():
		if c == mine or c == other or c == default_hero:
			heroes += 1
	if heroes != 1:
		_fail("exactly one hero child, got %d" % heroes)
	layer.update(0.016, RemakeProjection.world_to_view2d(Vector3(15.5, 0, 15.5)), 1.0, Vector2i(640, 360),
		{"pos_x": 15.0, "pos_y": 15.0, "dir": 0, "moving": false, "visible": false}, _grid(5), PackedByteArray())
	if other.visible:
		_fail("hero_state visible = false should hide the hero")
	if not other.position.is_equal_approx(RemakeProjection.hero_world(15.0, 15.0)):
		_fail("a hero without drive() should still be placed, got %s" % str(other.position))
	mine.free()
	# 0.2.5: the walls stay solid, so the hero this view hands over must show through them too (he did not, from the host seam on)
	var seen := RemakeCharacter.new(0)
	layer.set_hero_node(seen)
	var over := seen._skin.next_pass as ShaderMaterial
	if over == null or over.shader != RemakeSilhouette.SHADER or over.get_shader_parameter("xray_color") != RemakeSilhouette.OWN or over != RemakeSilhouette.of(RemakeSilhouette.OWN):
		_fail("a caller's hero has no blue shape behind a wall")
	# the shape reads the picture's depth, which costs a phone something: no pass where no wall may hide him
	layer.set_hero_covered(false)
	if seen._skin.next_pass != null:
		_fail("in the open the hero needs no second pass")
	layer.set_hero_covered(true)
	if seen._skin.next_pass != over:
		_fail("and behind the next wall he has it again")
	layer.set_hero_node(other)
	seen.free()
	if not _failed:
		print("  PASS: set_hero_node replaces the hero; visible hides it")

	# light map: re-uploaded only when the grid changes
	var uploads: int = layer.light_uploads
	var state := {"pos_x": 15.0, "pos_y": 15.0, "dir": 0, "moving": false, "visible": true}
	var cam := RemakeProjection.world_to_view2d(Vector3(15.5, 0, 15.5))
	layer.update(0.016, cam, 1.0, Vector2i(640, 360), state, _grid(5), PackedByteArray())
	layer.update(0.016, cam, 1.0, Vector2i(640, 360), state, _grid(5), PackedByteArray())
	if layer.light_uploads != uploads:
		_fail("an unchanged light grid must not re-upload (%d -> %d)" % [uploads, layer.light_uploads])
	var g2 := _grid(5)
	g2[15 * GRID + 15] = 0
	layer.update(0.016, cam, 1.0, Vector2i(640, 360), state, g2, PackedByteArray())
	if layer.light_uploads != uploads + 1:
		_fail("a changed light grid should upload once (%d -> %d)" % [uploads, layer.light_uploads])
	var img: Image = layer.light_texture().get_image() if layer.light_texture() != null else null
	if img != null and (img.get_width() != GRID or img.get_format() != Image.FORMAT_R8):
		_fail("the light map should be 112 x 112 R8")
	if not _failed:
		print("  PASS: light map uploads only on change")

	# wall fade: exactly the masked wall cells, never the column
	var mask := PackedByteArray()
	mask.resize(GRID * GRID)
	mask[10 * GRID + 12] = 1   # north wall
	mask[13 * GRID + 10] = 1   # west wall
	mask[10 * GRID + 10] = 1   # the column: never fades
	mask[15 * GRID + 15] = 1   # a floor cell: no wall to fade
	layer.update(0.075, cam, 1.0, Vector2i(640, 360), state, g2, mask)
	var half := _fade_of(layer, Vector2i(12, 10))
	if half < 0.3 or half > 0.7:
		_fail("the fade lerps over 0.15 s: half way after 0.075 s, got %f" % half)
	for i in 3:
		layer.update(0.1, cam, 1.0, Vector2i(640, 360), state, g2, mask)
	var faded: Array[Vector2i] = []
	for cell in layer.walls:
		if _fade_of(layer, cell) > 0.001:
			faded.append(cell)
	faded.sort()
	await process_frame   # draw the fading twin once (on a GPU run this compiles it)
	if faded != [Vector2i(10, 13), Vector2i(12, 10)]:
		_fail("exactly the masked wall cells fade, got %s" % str(faded))
	if absf(_fade_of(layer, Vector2i(12, 10)) - 1.0) > 0.001:
		_fail("a masked wall reaches fade 1, got %f" % _fade_of(layer, Vector2i(12, 10)))
	var fmi := (layer.walls[Vector2i(12, 10)] as Array)[0] as MeshInstance3D
	var fsm := fmi.get_surface_override_material(0) as ShaderMaterial
	if fsm == null or fsm.shader != RemakeDungeonLayer.stone_fade_shader() or fsm.shader.code.find("blend_mix") < 0:
		_fail("a fading wall wears the blend_mix stone twin")
	var omi := (layer.walls[Vector2i(14, 10)] as Array)[0] as MeshInstance3D
	if omi.get_surface_override_material(0) != null:
		_fail("an unmasked wall keeps its opaque material")
	if absf(float(fsm.get_shader_parameter("fade_alpha")) - RemakeDungeonLayer.FADE_ALPHA) > 0.0001:
		_fail("the fade twin reaches fade_alpha %f" % RemakeDungeonLayer.FADE_ALPHA)
	# the mask clears: back to 0 and to the opaque material
	for i in 3:
		layer.update(0.1, cam, 1.0, Vector2i(640, 360), state, g2, PackedByteArray())
	if _fade_of(layer, Vector2i(12, 10)) > 0.001 or fmi.get_surface_override_material(0) != null:
		_fail("an unmasked wall fades back and returns to the opaque material")
	if not _failed:
		print("  PASS: wall fade, masked cells only, 0.15 s lerp, opaque again after")

	# torches: one per static engine light (type 1), range = radius clamped 2..8, shadows on <= 4 nearest
	var torches: Array = layer.torch_lights()
	if torches.size() != 5:
		_fail("5 engine torch lights (type 1) should make 5 OmniLight3D, got %d" % torches.size())
	var shadowed := 0
	for l in torches:
		var ol := l as OmniLight3D
		if ol.shadow_enabled:
			shadowed += 1
		if ol.omni_range < 2.0 or ol.omni_range > 8.0:
			_fail("torch range %f outside 2..8" % ol.omni_range)
	if shadowed > 4 or shadowed == 0:
		_fail("at most 4 (and some) torches cast shadows, got %d" % shadowed)
	var far := w.find_child("EngineTorch_18_18", true, false) as OmniLight3D
	if far == null or not is_equal_approx(far.omni_range, 8.0):
		_fail("radius 12 clamps to range 8")
	elif torches.size() == 5:
		# hero at the far corner: the torch nearest the other corner (11, 11) loses its shadow
		layer.update(0.3, cam, 1.0, Vector2i(640, 360), {"pos_x": 18.0, "pos_y": 18.0, "dir": 0, "moving": false}, g2, PackedByteArray())
		var near_far := w.find_child("EngineTorch_11_11", true, false) as OmniLight3D
		if near_far == null or near_far.shadow_enabled or not far.shadow_enabled:
			_fail("shadows go to the 4 torches nearest the hero")
	if not _failed:
		print("  PASS: engine torches, range clamp, nearest-4 shadows")

	_check_lantern(layer, w, cam, g2)

	# Rule #4: gamma once on the display, the crypt materials keep palette_gamma 1.0
	for e in [0.30, 1.30]:
		layer.set_palette_gamma(e)
		if layer.display_mat == null or absf(float(layer.display_mat.get_shader_parameter("gamma_exponent")) - e) > 0.0001:
			_fail("set_palette_gamma(%f) should reach the display material's gamma_exponent" % e)
	if layer.display_mat != null and str(layer.display_mat.shader.resource_path) != "res://shaders/remake/remake_layer_display.gdshader":
		_fail("the display uses remake_layer_display.gdshader")
	var stone := Kit.stone_material(0.0)
	var pg = stone.get_shader_parameter("palette_gamma")
	if pg != null and absf(float(pg) - 1.0) > 0.0001:
		_fail("the crypt stone keeps palette_gamma 1.0 (gamma only on the display), has %s" % str(pg))
	if not _failed:
		print("  PASS: palette gamma on the display only")

	# Task 9: the depth target the 2D sprites are cut by
	_check_depth_target(layer)
	_check_sprite_plane_depth()
	_check_depth_cut_shaders()

	layer.dispose()
	await process_frame
	await process_frame
	if is_instance_valid(layer):
		_fail("dispose() should free the layer")
	if absf(_light_enabled()) > 0.0001:
		_fail("remake_light_map_enabled should be 0 after dispose(), is %s" % str(_light_enabled()))
	if not is_instance_valid(other) or other.get_parent() != null:
		_fail("dispose() hands a caller's hero back detached, not freed")
	else:
		other.free()
	if not _failed:
		print("  PASS: dispose frees the layer and disables the light map")

	# set_hero_node(current hero) is a no-op (it used to remove and re-add, or free, the hero)
	var l2 = RemakeDungeonLayer.new()
	root.add_child(l2)
	l2.build(_level(), Vector2i(320, 180))
	var own_hero: Node3D = l2.hero
	l2.set_hero_node(own_hero)
	if l2.hero != own_hero or not is_instance_valid(own_hero) or own_hero.is_queued_for_deletion() or own_hero.get_parent() != l2.world:
		_fail("set_hero_node(the current hero) should change nothing")
	else:
		print("  PASS: set_hero_node with the current hero is a no-op")

	# a layer freed without dispose() switches the light map off; a newer layer keeps it on
	l2.free()
	if absf(_light_enabled()) > 0.0001:
		_fail("a layer freed without dispose() should reset remake_light_map_enabled, is %s" % str(_light_enabled()))
	var old_l = RemakeDungeonLayer.new()
	root.add_child(old_l)
	old_l.build(_level(), Vector2i(320, 180))
	old_l.dispose()   # queue_free: still in the tree until the frame ends
	var new_l = RemakeDungeonLayer.new()
	root.add_child(new_l)
	new_l.build(_level(), Vector2i(320, 180))
	await process_frame
	await process_frame
	if absf(_light_enabled() - 1.0) > 0.0001:
		_fail("the old layer leaving the tree must not switch off the new layer's light map, is %s" % str(_light_enabled()))
	new_l.free()
	if absf(_light_enabled()) > 0.0001:
		_fail("freeing the live layer should reset the light map")
	if not _failed:
		print("  PASS: _exit_tree resets the light map without dispose(); a newer layer keeps it")

	await _check_objects()
	_test_furniture()
	_test_wall_things()
	_test_scaffolds()
	await _test_async_build()
	await _test_hell_cell_fade()

	if _failed:
		quit(1)
	else:
		print("ALL PASS: test_remake_dungeon_layer")
		quit(0)

# Item 76 (owner 2026-12-15): Hell's merged structure fades like the Cathedral's walls: the same masked cells, the same
# 0.15 s lerp, the column never; the fade goes into the builder's cell fade map instead of a per-cell material swap.
func _test_hell_cell_fade() -> void:
	var was_failed := _failed
	_failed = false
	const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
	var layer = RemakeDungeonLayer.new()
	root.add_child(layer)
	var level := _level()
	level["theme"] = &"hell"
	var state := {"pos_x": 15.0, "pos_y": 15.0, "dir": 0, "moving": false, "visible": true}
	var cam := RemakeProjection.world_to_view2d(Vector3(15.5, 0, 15.5))
	var mask := PackedByteArray()
	mask.resize(GRID * GRID)
	mask[10 * GRID + 12] = 1   # north wall
	mask[13 * GRID + 10] = 1   # west wall
	mask[10 * GRID + 10] = 1   # the column: never fades
	layer.build(level, Vector2i(320, 180))
	# the view updates the layer while its build is still sliced, with the mask it will keep passing afterwards: that
	# must not latch an empty fade (the 2026-12-15 capture: no wall ever faded in the live game)
	if layer.building:
		layer.update(0.016, cam, 1.0, Vector2i(320, 180), state, _grid(5), mask)
	else:
		_fail("Hell: the build in a live tree should still be running after build() returns")
	await _wait_built(layer)
	if not layer.walls.is_empty() or layer.fade_cells.size() != 19:
		_fail("Hell: %d cell meshes and %d fade cells, want 0 and the room's 18 wall cells + the totem" % [layer.walls.size(), layer.fade_cells.size()])
	layer.update(0.075, cam, 1.0, Vector2i(320, 180), state, _grid(5), mask)
	var half: float = layer.cell_fade(Vector2i(12, 10))
	if half < 0.3 or half > 0.7:
		_fail("Hell: the fade lerps over 0.15 s: half way after 0.075 s, got %f" % half)
	for i in 3:
		layer.update(0.1, cam, 1.0, Vector2i(320, 180), state, _grid(5), mask)
	# item 92: the engine marks only some pieces of a run see-through; one opaque cell between two fading ones made stripes
	mask[10 * GRID + 14] = 1
	for i in 3:
		layer.update(0.1, cam, 1.0, Vector2i(320, 180), state, _grid(5), mask)
	if layer.cell_fade(Vector2i(13, 10)) < 0.99 or layer.cell_fade(Vector2i(15, 10)) > 0.001:
		_fail("Hell: a wall cell between two fading ones fades with them, the next one does not")
	mask[10 * GRID + 14] = 0
	for i in 3:
		layer.update(0.1, cam, 1.0, Vector2i(320, 180), state, _grid(5), mask)
	var bytes: PackedByteArray = layer._cell_fade_bytes
	if bytes[10 * GRID + 12] != 255 or bytes[13 * GRID + 10] != 255:
		_fail("Hell: masked wall cells reach 255 in the cell fade map, got %d, %d" % [bytes[10 * GRID + 12], bytes[13 * GRID + 10]])
	if bytes[10 * GRID + 10] != 0 or bytes[10 * GRID + 14] != 0:
		_fail("Hell: the column and unmasked walls stay 0 in the cell fade map")
	var img: Image = Builder._cell_fade_img   # the headless dummy texture reads back blank: check what was uploaded
	if img == null or img.get_pixel(12, 10).r < 0.99:
		_fail("Hell: the cell fade texture was not updated (%s)" % str(img.get_pixel(12, 10)))
	for i in 3:
		layer.update(0.1, cam, 1.0, Vector2i(320, 180), state, _grid(5), PackedByteArray())
	if layer._cell_fade_bytes[10 * GRID + 12] != 0 or layer.cell_fade(Vector2i(12, 10)) > 0.001:
		_fail("Hell: an unmasked wall fades back to 0")
	layer.free()
	if not _failed:
		print("  PASS: Hell cell fade: masked cells only, 0.15 s lerp, back to opaque, through the cell fade map")
	_failed = _failed or was_failed

# Plan item 2 (async layer builds): same contract as the Town layer's — in a live tree build() returns
# while still building, yields between generator calls, fires build_finished once, and a build outside
# the tree stays synchronous with the same world. The room here is 40x40 so the builder's work is far
# over one frame's budget and the sliced build has to yield.
# What stands or hangs in a wall's niche (the builder's "wall_things") is a model that belongs to its wall: on the wall's edge, in the
# middle of the arch, part of the still picture, and it turns see-through with the wall.
func _test_wall_things() -> void:
	var layer = RemakeDungeonLayer.new()
	var level := _big_room_level()
	var cells: Array = (level["cells"] as Array).duplicate()
	var free := func(c: Vector2i, key: String) -> bool:
		var d: Dictionary = cells[c.y * 112 + c.x]
		return d.get(key, &"") == &"wall" and d.get("nw" if key == "ne" else "ne", &"") == &"" and not d.get("column", false)
	var put := {}
	for i in cells.size():
		var c := Vector2i(i % 112, i / 112)
		if c.x % 2 != 0 or c.y % 2 != 0 or c.x > 108 or c.y > 108:
			continue
		if not put.has("ne") and free.call(c, "ne") and free.call(c + Vector2i(1, 0), "ne"):
			put["ne"] = c
			cells[i] = RemakeCathedralTiles.CELL[108][0]
			cells[i + 1] = RemakeCathedralTiles.CELL[108][1]
		elif not put.has("nw") and free.call(c, "nw") and free.call(c + Vector2i(0, 1), "nw"):
			put["nw"] = c
			cells[i] = RemakeCathedralTiles.CELL[94][0]
			cells[i + 112] = RemakeCathedralTiles.CELL[94][2]
	level["cells"] = cells
	layer.build(level, Vector2i(640, 360))
	if put.size() != 2:
		_fail("wall things: the test's room has no wall for them (%s)" % str(put))
		layer.dispose()
		return
	for key: String in put:
		var cell: Vector2i = put[key]
		var things := (layer.world as Node3D).find_children("ObjectStoneCross*" if key == "ne" else "ObjectBurialSlabs*", "", true, false)
		if things.size() != 1:
			_fail("wall things: %d stand at the %s wall, want 1" % [things.size(), key])
			continue
		var n := things[0] as Node3D
		var off := n.position - Vector3(cell.x, 0, cell.y)
		var along := off.x if key == "ne" else off.z
		var out := off.z if key == "ne" else off.x
		if absf(along - 1.0) > 0.001 or out < 0.1 or out > 0.6:
			_fail("wall things: at the %s wall it stands %s from the cell's corner" % [key, off])
		var front := n.transform.basis * Vector3(0, 0, 1)
		if not front.is_equal_approx(Vector3(0, 0, 1) if key == "ne" else Vector3(1, 0, 0)):
			_fail("wall things: at the %s wall it looks to %s" % [key, front])
		if layer.set_piece_root == null or not (layer.set_piece_root as Node3D).is_ancestor_of(n):
			_fail("wall things: no part of the set pieces, the still picture of weak phones leaves it out")
		var mask := PackedByteArray()
		mask.resize(GRID * GRID)
		mask[cell.y * GRID + cell.x] = 1
		var lg := PackedByteArray()
		lg.resize(GRID * GRID)
		var meshes := n.find_children("*", "MeshInstance3D", true, false)
		for on: bool in [true, false]:
			for i in 4:
				layer._update_fade(0.1, mask if on else PackedByteArray())
			for mi: MeshInstance3D in meshes:
				var m := mi.material_override as ShaderMaterial
				var f: Variant = mi.get_instance_shader_parameter("fade")
				if on and (m == null or m.shader.code.find("blend_mix") < 0 or f == null or float(f) < 0.999 or not is_equal_approx(m.get_shader_parameter("fade_alpha"), RemakeDungeonLayer.FADE_ALPHA)):
					_fail("wall things: at the %s wall it stays solid when its wall turns see-through" % key)
				elif not on and (m != RemakeObjectStore.material() or float(f) > 0.001):
					_fail("wall things: at the %s wall it does not come back with its wall" % key)
	layer.dispose()
	if not _failed:
		print("  PASS: what stands in a niche belongs to its wall")

# Plan item 112: a scaffold of the Catacombs stands before four wall cells, over the three cells its feet block, a step from the wall.
func _test_scaffolds() -> void:
	var layer = RemakeDungeonLayer.new()
	var level := _big_room_level()
	var cells: Array = (level["cells"] as Array).duplicate()
	var put := {}
	for i in range(0, cells.size() - 4 * 112):
		for key in ["ne", "nw"]:
			var step := 1 if key == "ne" else 112
			if not put.has(key) and i % 112 < 108 and range(4).all(func(k): return cells[i + k * step].get(key, &"") == &"wall" and cells[i + k * step].get("nw" if key == "ne" else "ne", &"") == &""):
				put[key] = Vector2i(i % 112, i / 112)
				cells[i + step] = cells[i + step].duplicate()
				cells[i + step]["wall_thing"] = &"scaffold" if key == "ne" else &"broken_scaffold"
	level["cells"] = cells
	layer.build(level, Vector2i(640, 360))
	if put.size() != 2:
		_fail("scaffolds: the test's room has no wall for them (%s)" % str(put))
	for key: String in put:
		var things := (layer.world as Node3D).find_children("ObjectScaffold*" if key == "ne" else "ObjectBrokenScaffold*", "", true, false)
		if things.size() != 1:
			_fail("scaffolds: %d at the %s wall, want 1" % [things.size(), key])
			continue
		var n := things[0] as Node3D
		var box := AABB()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = n.transform * mi.transform * mi.mesh.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		var from := box.position - Vector3(put[key].x, 0, put[key].y)
		var to := from + box.size
		var along := Vector2(from.x, to.x) if key == "ne" else Vector2(from.z, to.z)
		var out := Vector2(from.z, to.z) if key == "ne" else Vector2(from.x, to.x)
		if along.x < 0.9 or along.y > 4.1 or out.x < 0.45 or out.y > 2.15 or to.y < 1.3 or to.y > 1.8:
			_fail("scaffolds: at the %s wall it reaches %s along the wall, %s from it, %.2f high" % [key, along, out, to.y])
	layer.dispose()
	if not _failed:
		print("  PASS: a scaffold stands before its wall")

# What stands in a level's own pieces (the builder's "furniture") becomes a model in the middle of its cell.
func _test_furniture() -> void:
	var layer = RemakeDungeonLayer.new()   # outside the tree: straight through
	var level := _big_room_level()
	var cells: Array = (level["cells"] as Array).duplicate()
	var solid: PackedByteArray = (level["solidity"] as PackedByteArray).duplicate()
	var at := Vector2i(-1, -1)
	for i in cells.size():
		if at.x < 0 and cells[i].get("floor", &"") == &"stone" and solid[i] == 0 and cells[i + 112].get("floor", &"") == &"stone" and solid[i + 112] == 0:
			at = Vector2i(i % 112, i / 112)
	for q: int in [0, 2]:
		cells[(at.y + q / 2) * 112 + at.x] = RemakeCathedralTiles.CELL[131][q]
		solid[(at.y + q / 2) * 112 + at.x] = 1
	level["cells"] = cells
	level["solidity"] = solid
	layer.build(level, Vector2i(640, 360))
	var tombs := (layer.world as Node3D).find_children("ObjectSealedSarcophagus*", "", true, false)
	if tombs.size() != 1 or (tombs[0] as Node3D).position != Vector3(at.x + 0.5, 0.0, at.y + 1.5):
		_fail("one closed sarcophagus should stand at %s: %s" % [at + Vector2i(0, 1), str(tombs.map(func(n: Node3D) -> Vector3: return n.position))])
	elif tombs[0].find_children("*", "MeshInstance3D", true, false).is_empty():
		_fail("the closed sarcophagus is empty")
	elif layer.set_piece_root == null or not (layer.set_piece_root as Node3D).is_ancestor_of(tombs[0]):
		_fail("the closed sarcophagus is no part of the set pieces: the still picture of weak phones leaves it out")
	layer.dispose()
	if not _failed:
		print("  PASS: what stands in the level's pieces becomes a model on its cell")

func _test_async_build() -> void:
	await process_frame   # the tree is live from here
	var layer = RemakeDungeonLayer.new()
	root.add_child(layer)
	if layer.get("building") == null:
		_fail("the layer should expose a building flag")
		return
	var level := _big_room_level()
	var wall0 := Time.get_ticks_usec()
	layer.build(level, Vector2i(640, 360))
	if not bool(layer.building):
		_fail("build() in a live tree returned with the build already done")
		return
	var finished := [0]
	layer.build_finished.connect(func() -> void: finished[0] += 1)
	var frames := 0
	while bool(layer.building) and frames < 4000:
		await process_frame
		frames += 1
	if bool(layer.building):
		_fail("the build never finished in %d frames" % frames)
		return
	if finished[0] != 1:
		_fail("build_finished should fire exactly once, fired %d times" % finished[0])
	if frames < 5:
		_fail("the build finished in %d frames: it never yielded" % frames)
	if float(layer.build_ms) <= 0.0:
		_fail("build_ms should report the build time")
	# the wall clock of the sliced build, not of its last slice
	var wall_us := float(Time.get_ticks_usec() - wall0)
	if float(layer.build_ms) * 1000.0 < wall_us * 0.5:
		_fail("build_ms %f does not cover the %d us the sliced build took" % [float(layer.build_ms), int(wall_us)])
	var w: Node3D = layer.world
	if w.get_node_or_null("CathedralLevel") == null or layer.walls.is_empty():
		_fail("the async build should place the builder's level and walls")
		return
	var sync_layer = RemakeDungeonLayer.new()   # outside the tree: no frames, straight through
	sync_layer.build(level, Vector2i(640, 360))
	if bool(sync_layer.get("building")):
		_fail("a build outside the tree should not wait for frames")
	if _world_names(sync_layer.world) != _world_names(layer.world):
		_fail("the synchronous and the async build of one level made different worlds")
		return
	layer.dispose()
	sync_layer.dispose()
	await process_frame
	await process_frame
	if not _failed:
		print("  PASS: the async dungeon build yields, finishes once and matches the synchronous build")

# In a live tree build() slices its content (plan item 2); wait out the sliced build before asserting.
func _wait_built(layer) -> void:
	var guard := 0
	while bool(layer.building) and guard < 4000:
		await process_frame
		guard += 1

func _world_names(w: Node3D) -> Array:
	var names := []
	if w == null:
		return names
	for c in w.get_children():
		# the engine's auto-names carry the global instance id, which differs between two layers built
		# one after another; the named content is what the two builds must match on
		if str(c.name).begins_with("@"):
			continue
		names.append(str(c.name))
	names.sort()
	return names

# _level()'s room at 40x40: enough builder work that one frame cannot finish it.
func _big_room_level() -> Dictionary:
	var lvl := _level()
	var cells: Array = lvl["cells"]
	var solidity: PackedByteArray = lvl["solidity"]
	for y in GRID:
		for x in GRID:
			var c := {"floor": &"void", "nw": &"", "ne": &"", "column": false}
			if x >= 10 and x < 50 and y >= 10 and y < 50:
				c["floor"] = &"stone"
				if y == 10 and x > 10:
					c["ne"] = &"wall"
				elif x == 10 and y > 10:
					c["nw"] = &"wall"
				elif x == 10 and y == 10:
					c["column"] = true
				else:
					solidity[y * GRID + x] = 0
			cells[y * GRID + x] = c
	return lvl

# Plan item 92: the hero carries a light. It goes with the hero, reaches as far as the engine's own light radius says,
# takes one of the shadow places, and is out where the engine says the hero stands in the dark. Walls take the light of
# the cell they look into, so a lit room has lit walls.
func _check_lantern(layer: Node, w: Node, cam: Vector2, lit: PackedByteArray) -> void:
	var at := {"pos_x": 15.0, "pos_y": 15.0, "dir": 0, "moving": false, "visible": true}
	layer.update(0.3, cam, 1.0, Vector2i(640, 360), at, lit, PackedByteArray())
	var lantern := w.find_child("Lantern", true, false) as OmniLight3D
	if lantern == null:
		_fail("the layer has a Lantern")
		return
	var flat := Vector2(lantern.position.x, lantern.position.z)
	if flat.distance_to(Vector2(15.5, 15.5)) > 1.0 or lantern.position.y < 1.0:
		_fail("the lantern hangs over the hero, is at %s" % str(lantern.position))
	at["pos_x"] = 18.0
	layer.update(0.3, cam, 1.0, Vector2i(640, 360), at, lit, PackedByteArray())
	if absf(lantern.position.x - flat.x - 3.0) > 0.01:
		_fail("the lantern goes with the hero")
	layer.add_engine_lights([{"type": 0, "radius": 4.0, "tile_x": 18, "tile_y": 15}])
	layer.update(0.3, cam, 1.0, Vector2i(640, 360), at, lit, PackedByteArray())
	var near: float = lantern.omni_range
	layer.add_engine_lights([{"type": 0, "radius": 10.0, "tile_x": 18, "tile_y": 15}])
	layer.update(0.3, cam, 1.0, Vector2i(640, 360), at, lit, PackedByteArray())
	if lantern.omni_range <= near * 1.5:
		_fail("a larger light radius of the hero reaches farther (%f -> %f)" % [near, lantern.omni_range])
	if layer.torch_lights().size() != 5:
		_fail("the hero's light is not a torch")
	var shadowed := 1 if lantern.shadow_enabled else 0
	for l: OmniLight3D in layer.torch_lights():
		shadowed += 1 if l.shadow_enabled else 0
	if not lantern.shadow_enabled or shadowed > RemakeDungeonLayer.TORCH_SHADOWS:
		_fail("the lantern casts shadows and takes a torch's place (%d with shadows)" % shadowed)
	layer.update(0.3, cam, 1.0, Vector2i(640, 360), at, _grid(15), PackedByteArray())
	if lantern.visible:
		_fail("the lantern is out where the engine says the hero stands in the dark")
	layer.update(0.3, cam, 1.0, Vector2i(640, 360), at, lit, PackedByteArray())
	if not lantern.visible:
		_fail("the lantern is lit again in the light")
	for sh in ["remake_crypt_stone", "remake_crypt_prop"]:
		var code := FileAccess.get_file_as_string("res://shaders/remake/%s.gdshader" % sh)
		if not code.contains("remake_light_sample_wall("):
			_fail("%s lights upright faces by the cell in front of them" % sh)
	if not _failed:
		print("  PASS: the hero's lantern: place, reach, shadow place, darkness; walls lit from their front")
