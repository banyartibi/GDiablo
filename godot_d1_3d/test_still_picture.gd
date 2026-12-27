extends SceneTree

# Plan item 88, stage 5, Task 4: the still picture of the phone's Low level (scripts/remake/dungeon/still_picture.gd): what
# never moves is drawn once, a piece of the screen at a time. Engine-free and without a picture: which pieces there are, what
# is drawn live instead, and when. The pictures themselves are compared by scripts/probe_still.sh.

const Layer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const Level = preload("res://scripts/platform/quality_level.gd")
const Proj = preload("res://scripts/remake/remake_projection.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const GRID := 112
const VIEW := Vector2i(1200, 540)
const ZOOM := 0.8

var _fails := 0
var _mask := PackedByteArray()
var _light := PackedByteArray()


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	await process_frame
	Level.phone = true
	_mask.resize(GRID * GRID)
	_light.resize(GRID * GRID)
	Level.forced = Level.LOW
	await _test_low_only()
	await _test_pieces()
	await _test_fading(&"cathedral")
	await _test_fading(&"hell")
	await _test_see_through()
	await _test_liquid()
	await _test_light()
	Level.forced = -1
	Level.phone = false
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails else 0)


# 40 x 40 cells of floor, walls through the middle, a door in one, and two cells of `liquid`.
func _build(theme: StringName, liquid := &"") -> Node:
	var cells := []
	var solid := PackedByteArray()
	for i in GRID * GRID:
		var x := i % GRID - 10
		var y := i / GRID - 10
		var inside := x >= 0 and x < 40 and y >= 0 and y < 40
		var c := {"floor": &"stone" if inside else &"void", "nw": &"", "ne": &"", "column": false}
		if inside and y == 20:
			c["ne"] = &"door" if x == 5 else &"wall"
		if liquid != &"" and y == 10 and x in [10, 11]:
			c["floor"] = liquid
		cells.append(c)
		solid.append(0 if inside and c["ne"] != &"wall" and c["floor"] == &"stone" else 1)
	var layer = Layer.new()
	layer.budget_us = 1 << 40
	root.add_child(layer)
	layer.build({"theme": theme, "cells": cells, "solidity": solid, "seed": 7, "objects": []}, VIEW)
	while layer.building:
		await process_frame
	return layer


func _step(layer, cell: Vector2, times := 1) -> void:
	for i in times:
		layer.update(0.05, Proj.world_to_view2d(Vector3(cell.x, 0.0, cell.y)), ZOOM, VIEW, {"pos_x": cell.x, "pos_y": cell.y}, _light, _mask)


func _stones(layer) -> Array:
	return layer.level_root.find_children("*", "GeometryInstance3D", true, false)


func _seen(layer, n: VisualInstance3D) -> bool:
	return (layer.camera.cull_mask & n.layers) != 0


func _test_low_only() -> void:
	Level.forced = Level.HIGH
	var layer = await _build(&"cathedral")
	_step(layer, Vector2(30, 30))
	var before: Array = _stones(layer).map(func(n): return n.layers)
	var mask: int = layer.camera.cull_mask
	_check(layer.still == null, "High and Medium draw the level itself")
	Level.forced = Level.LOW
	_step(layer, Vector2(30, 30), 40)
	_check(layer.still != null and layer.still.whole, "Low its still picture")
	var floors: Array = _stones(layer).filter(func(n): return n.name.begins_with("Floor_"))
	_check(not floors.is_empty() and floors.all(func(n): return not _seen(layer, n)), "and not one of the %d floors" % floors.size())
	var leaf: Node3D = (layer.door_leaves.values()[0] as Array)[0]
	var wood: Array = [leaf] + leaf.find_children("*", "GeometryInstance3D", true, false)
	_check(wood.filter(func(n): return n is GeometryInstance3D).all(func(n): return _seen(layer, n)), "a door is drawn live")
	Level.forced = Level.HIGH
	_step(layer, Vector2(30, 30))
	_check(layer.still == null and layer.camera.cull_mask == mask and _stones(layer).map(func(n): return n.layers) == before, "back at High everything is as it was")
	Level.forced = Level.LOW
	_step(layer, Vector2(30, 30))
	layer.dispose()
	await process_frame


func _test_pieces() -> void:
	var layer = await _build(&"cathedral")
	_step(layer, Vector2(20, 20))
	var stone: VisualInstance3D = _stones(layer).filter(func(n): return n.name.begins_with("Floor_"))[0]
	_check(not layer.still.whole and _seen(layer, stone), "until the pieces on the screen are there the level is drawn live")
	var most := 0
	var n := 0
	while not layer.still.whole and n < 60:
		var made: int = layer.still.made
		_step(layer, Vector2(20, 20))
		most = maxi(most, layer.still.made - made)
		n += 1
	_check(layer.still.whole and most == 1 and not _seen(layer, stone), "they come one a frame, %d frames" % n)
	_step(layer, Vector2(20, 20), 40)
	var rest: int = layer.still.made
	_step(layer, Vector2(20, 20), 10)
	_check(layer.still.made == rest and not layer.still.busy, "standing still nothing more is drawn")
	var holes := 0
	for i in 200:   # 20 cells at a walk, 10 frames a second
		_step(layer, Vector2(20, 20) + Vector2.ONE * i * 0.1)
		holes += 0 if layer.still.whole else 1
	_check(holes == 0 and layer.still.made > rest, "a walk never meets a missing one (%d new)" % (layer.still.made - rest))
	_check(layer.still.count() < 60, "and those left behind are used again: %d" % layer.still.count())
	_step(layer, Vector2(45, 12))
	_check(not layer.still.whole and _seen(layer, stone), "a jump: live at once")
	_step(layer, Vector2(45, 12), 40)
	_check(layer.still.whole and not _seen(layer, stone), "and still again soon")
	layer.dispose()
	await process_frame


func _test_fading(theme: StringName) -> void:
	var layer = await _build(theme)
	var cell := Vector2i(30, 30)
	_step(layer, Vector2(30, 34), 60)
	var wall: VisualInstance3D = layer.walls[cell][0] if layer.walls.has(cell) else layer.level_root.find_child("Struct_3_3", true, false)
	_check(wall != null and layer.still.holds(wall) and not _seen(layer, wall), "%s: a wall is in the picture" % theme)
	var made: int = layer.still.made
	_mask[cell.y * GRID + cell.x] = 1
	_step(layer, Vector2(30, 34))
	_check(not layer.still.holds(wall) and _seen(layer, wall), "%s: it turns see-through: out of it, drawn live" % theme)
	_step(layer, Vector2(30, 34), 30)
	var again: int = layer.still.made - made
	_check(layer.still.whole and again >= 1 and again <= 12, "%s: only the pieces it was in are drawn again: %d" % [theme, again])
	_mask[cell.y * GRID + cell.x] = 0
	_step(layer, Vector2(30, 34), 4)
	_check(layer.still.holds(wall) and _seen(layer, wall), "%s: whole again it stays live until they have it" % theme)
	_step(layer, Vector2(30, 34), 30)
	_check(not _seen(layer, wall), "%s: then no longer" % theme)
	layer.dispose()
	await process_frame


# A room's walls that stay see-through are a second picture over the first.
func _test_see_through() -> void:
	var layer = await _build(&"cathedral")
	var room: Array = range(24, 34).map(func(x): return Vector2i(x, 30))
	var walls: Array = room.map(func(c): return layer.walls[c][0])
	var other: Node3D = layer.walls[Vector2i(40, 30)][0]        # shares pieces with nobody of the room
	var near_other: Node3D = layer.walls[Vector2i(36, 30)][0]
	var row := func(on: int) -> void:
		for c: Vector2i in room:
			_mask[c.y * GRID + c.x] = on
	var live := func(of: Array) -> int:
		return of.filter(func(n): return _seen(layer, n)).size()
	_step(layer, Vector2(30, 34), 60)
	_check(layer.still.veils().is_empty() and layer.still.veils_whole, "no wall is see-through: no second picture")
	_mask[30 * GRID + 40] = 1
	_mask[30 * GRID + 36] = 1
	_step(layer, Vector2(30, 34), 2)
	_check(live.call([other, near_other]) == 2, "while they fade they are drawn live")
	_step(layer, Vector2(30, 34), 40)
	_check(live.call([other, near_other]) == 0 and layer.still.veils_whole and not layer.still.veils().is_empty(), "then they are in the second picture")
	var first: Array = layer.still.veils()
	# the hero comes into a room
	row.call(1)
	var flashes := 0
	var parts := 0
	var holes := 0
	var frames := 0
	while frames < 60 and (frames < 6 or layer.still.busy):
		_step(layer, Vector2(30, 34))
		frames += 1
		flashes += live.call([other, near_other])
		var n: int = live.call(walls)
		parts += 1 if n > 0 and n < walls.size() else 0
		holes += 1 if not layer.still.veils().all(func(q): return q.is_visible_in_tree()) or layer.still.veils().size() < first.size() else 0
	var veils: Array = layer.still.veils()
	_check(live.call(walls) == 0 and layer.still.veils_whole and veils.size() > first.size(), "a room's %d walls join them, %d pieces, in %d frames" % [walls.size(), veils.size(), frames])
	_check(flashes == 0, "those that were there before are never drawn live again (%d)" % flashes)
	_check(holes == 0, "their pieces stay on the screen until the new ones are ready (%d)" % holes)
	_check(parts == 0, "and the new ones change over all in one frame (%d)" % parts)
	_check(veils.all(func(q): return (layer.camera.cull_mask & q.layers) != 0 and (layer.depth_camera.cull_mask & q.layers) == 0), "in the game's camera, not in the one that cuts sprites")
	_check(veils.size() < layer.still.count() / 2, "only where there are some (%d of %d)" % [veils.size(), layer.still.count()])
	var area := 0.0
	for q: MeshInstance3D in veils:
		var part: Vector4 = q.material_override.get_shader_parameter("part")
		area += part.z * part.w
	_check(area > 0.0 and area < veils.size() * 0.75, "a piece is no bigger than its walls need (%.1f of %d)" % [area, veils.size()])
	var code: String = veils[0].material_override.shader.code
	_check(code.contains("#define STILL_VEIL") and not code.contains("blend_mix") and not code.contains("ALPHA"), "solid, with holes: a Mali-G57 shows no blended quad that has its own depth")
	var sun: Light3D = layer.still.find_children("*", "DirectionalLight3D", true, false)[0]
	_check(layer.still.veils().size() > 0 and (layer.still._eyes[0].cull_mask & sun.layers) != 0, "the studio's light falls on both pictures")
	var made: int = layer.still.made
	_step(layer, Vector2(30, 34), 20)
	_check(layer.still.made == made, "and nothing more is drawn")
	# and leaves it
	row.call(0)
	_step(layer, Vector2(30, 34))
	_check(live.call(walls) == walls.size(), "the hero leaves: they are live in the same frame")
	flashes = 0
	for i in 40:
		_step(layer, Vector2(30, 34))
		flashes += live.call([other, near_other])
	_check(flashes == 0, "those that stay see-through are not (%d)" % flashes)
	_check(walls.all(func(n): return layer.still.holds(n) and not _seen(layer, n)), "whole again they are in the first picture")
	var left: Array = layer.still._pieces.keys().filter(func(at): return at.z != 0)
	var boxes: Array = [other, near_other].map(func(n): return layer.still._in[n]["box"])
	_check(layer.still.veils_whole and not left.is_empty() and left.all(func(at): return boxes.any(func(box): return box.has_point(Vector2i(at.x, at.y)))), "and the second has only pieces with the two others")
	# a walk
	var bad := 0
	for i in 160:
		_step(layer, Vector2(30, 34) + Vector2(1, -1).normalized() * i * 0.1)
		bad += live.call([other, near_other])
	_check(bad == 0, "nor does a walk bring them back (%d)" % bad)
	_step(layer, Vector2(95, 95), 30)
	_step(layer, Vector2(38, 32))
	_check(live.call([other, near_other]) == 2 and not layer.still.veils_whole, "a jump: live at once, there is no hole")
	_step(layer, Vector2(38, 32), 40)
	_check(live.call([other, near_other]) == 0 and layer.still.veils_whole, "and in the picture again soon")
	Level.forced = Level.HIGH
	_step(layer, Vector2(38, 32))
	_check(layer.still == null and _seen(layer, other) and other.layers == 1, "at High it is drawn live")
	Level.forced = Level.LOW
	_step(layer, Vector2(38, 32), 60)
	_check(layer.still.veils().size() >= 1 and not _seen(layer, other), "and back at Low in the picture, though it was see-through before that was made")
	_mask[30 * GRID + 40] = 0
	_mask[30 * GRID + 36] = 0
	_step(layer, Vector2(38, 32), 60)
	_check(layer.still.veils().is_empty() and not layer.still.busy, "the last one gone, the second picture is")
	layer.dispose()
	await process_frame


func _test_liquid() -> void:
	var layer = await _build(&"hell", &"lava")
	_step(layer, Vector2(20, 20), 60)
	var moving := _stones(layer).filter(func(n): return n is MeshInstance3D and range(n.mesh.get_surface_count()).any(func(s): return n.get_active_material(s) is ShaderMaterial and n.get_active_material(s).shader == Kit.SH_LAVA))
	_check(not moving.is_empty() and moving.all(func(n): return _seen(layer, n) and not layer.still.holds(n)), "lava flows: drawn live")
	_check(moving.all(func(n): return n.mesh.get_surface_count() == 1), "alone, without the ground round it")
	_check(_stones(layer).any(func(n): return n.name.begins_with("Floor_") and layer.still.holds(n)), "which is in the picture")
	layer.dispose()
	await process_frame


# Every pixel of a piece used to work out every lamp near the piece and the shadows of figures: 15 of 45 ms on a Doogee V20.
# What stands still gives its light to the picture itself, and only where a figure's shadow or a spell's light can fall is
# it drawn with Godot's lights: tile by tile, 8 x 8 a piece.
func _test_light() -> void:
	var layer = await _build(&"cathedral")
	var lamp := OmniLight3D.new()
	lamp.light_energy = 2.4
	lamp.omni_range = 4.0
	lamp.position = Vector3(31.5, 1.5, 33.5)
	layer.world.add_child(lamp)
	layer.add_torch_light(lamp)
	_step(layer, Vector2(30, 34), 60)
	var still = layer.still
	var pieces := func(z: int) -> Array:
		return still._pieces.keys().filter(func(at): return at.z == z).map(func(at): return still._pieces[at])
	var quads: Array = pieces.call(0).map(func(p): return p["node"]) + still.veils()
	var copies: Array = still.find_children("*", "OmniLight3D", true, false)
	_check(copies.size() == 1 and copies[0].global_position == lamp.global_position and is_equal_approx(copies[0].light_energy, 2.4), "the torch stands in the studio too, at its middle strength")
	_check(quads.all(func(q): return (lamp.light_cull_mask & q.layers) == 0 and (layer.lantern.light_cull_mask & q.layers) == 0 and (layer.key_light.light_cull_mask & q.layers) != 0), "neither it nor the lantern lights the pieces as a Godot light")
	_check((lamp.light_cull_mask & layer.hero.find_children("*", "MeshInstance3D", true, false)[0].layers) != 0, "but figures it does")
	var eyes: Array = still._eyes
	var sun: Light3D = still.find_children("*", "DirectionalLight3D", true, false)[0]
	_check((eyes[0].cull_mask & sun.layers) != 0 and (eyes[0].cull_mask & copies[0].layers) == 0 and (eyes[2].cull_mask & sun.layers) == 0 and (eyes[2].cull_mask & copies[0].layers) != 0, "the light from above and the lamps are two pictures")
	# the tiles
	var lit := func() -> int:
		var n := 0
		for p: Dictionary in still._pieces.values():
			var a: Vector2i = p["mat"].get_shader_parameter("tiles")
			var b: Vector2i = p["lit_mat"].get_shader_parameter("tiles")
			if a.x != ~b.x or a.y != ~b.y or p["lit"].visible != (b != Vector2i.ZERO):
				return -1
			for k in 64:
				n += ((b.x if k < 32 else b.y) >> (k & 31)) & 1
		return n
	var alone: int = lit.call()
	_check(alone >= 4 and alone <= 24, "Godot's lights only where the hero's shadow falls: %d tiles of %d" % [alone, still._pieces.size() * 64])
	var code: String = pieces.call(0)[0]["mat"].shader.code
	var lit_code: String = pieces.call(0)[0]["lit_mat"].shader.code
	_check(code.contains("unshaded") and not lit_code.contains("unshaded"), "the others know no Godot light")
	# where the shadow falls: along the light, from the foot away from it
	var foot := Vector3(30.0, 0.0, 34.0)
	var reach: Rect2 = still.shadow_of(foot, 0.5, 2.0)
	var tip: Vector3 = foot + Vector3.UP * 2.0 + layer.KEY_DIRECTION * (2.0 / -layer.KEY_DIRECTION.y)
	for v: Vector3 in [foot, foot + Vector3.UP * 2.0, tip]:
		_check(reach.has_point(Vector2(v.dot(still._right), v.dot(still._up))), "a shadow's reach holds %s" % v)
	_check(reach.size.x < 3.0 and reach.size.y < 6.0, "and not much more: %s" % reach.size)
	# a spell
	var fx := OmniLight3D.new()
	fx.omni_range = 3.5            # 7 x 7 units
	fx.position = Vector3(36, 0.5, 30)
	layer.world.add_child(fx)
	still.update(Vector2(layer.viewport.size), [still.light_of(fx.position, fx.omni_range)] as Array[Rect2])
	var spell: int = lit.call()
	_check(spell >= 49 and spell <= 81, "a spell's light: %d tiles" % spell)
	still.update(Vector2(layer.viewport.size), [] as Array[Rect2])
	_check(lit.call() == 0, "nothing there, none")
	fx.free()
	# a torch comes and goes
	var made: int = still.made
	var second: OmniLight3D = lamp.duplicate()
	second.position = Vector3(27.5, 1.5, 36.5)
	layer.world.add_child(second)
	layer.add_torch_light(second)
	_step(layer, Vector2(30, 34), 40)
	var again: int = still.made - made
	_check(again >= 1 and again <= 9 and still.whole and still.find_children("*", "OmniLight3D", true, false).size() == 2, "a new torch: the pieces it reaches are drawn again: %d" % again)
	_step(layer, Vector2(30, 34), 10)
	_check(still.made == made + again, "and no more")
	layer._torches.erase(second)
	layer._lamps_changed = true
	second.free()
	_step(layer, Vector2(30, 34), 40)
	_check(still.made > made + again and still.find_children("*", "OmniLight3D", true, false).size() == 1, "gone: again")
	# one that comes while a piece it reaches is in the making: that piece has been drawn without it
	_step(layer, Vector2(95, 95), 30)
	_step(layer, Vector2(30, 34), 2)
	var making: Vector3i = still._drawing
	var middle: Vector2 = (Vector2(making.x, making.y) + Vector2.ONE * 0.5) * still.SIDE
	var third: OmniLight3D = lamp.duplicate()
	third.position = still._right * middle.x + still._up * middle.y
	layer.world.add_child(third)
	layer.add_torch_light(third)
	_step(layer, Vector2(30, 34))
	_check(still._drawing != making and still._pieces[making]["stale"], "a torch that comes while its piece is made: drawn again")
	Level.forced = Level.HIGH
	_step(layer, Vector2(30, 34))
	_check(lamp.light_cull_mask == 0xFFFFFFFF and layer.lantern.light_cull_mask == 0xFFFFFFFF, "at High lamps light the stone itself")
	Level.forced = Level.LOW
	layer.dispose()
	await process_frame
