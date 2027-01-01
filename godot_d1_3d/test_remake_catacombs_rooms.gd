extends SceneTree
# Plan item 118: what the owner missed in the Chamber of Bone and at its entrance beside the original: the arcades from column to
# column, the floor of bones, the frames in the floor, stairs that have no trigger, things in a room that is not open yet, and a map
# that changes while he stands in it. Engine-free: the pieces are numbers, their data is made up here.

const PS = preload("res://scripts/remake/dungeon/piece_structure.gd")
const Dressing = preload("res://scripts/remake/dungeon/piece_dressing.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Stairs = preload("res://scripts/remake/dungeon/stairs_kit.gd")
const Layer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const View = preload("res://scripts/native_25d_view.gd")
const Silhouette = preload("res://scripts/remake/silhouette.gd")
const GRID := 112
var _failed := false

func _check(ok: bool, what: String) -> void:
	print("  %s: %s" % ["PASS" if ok else "FAIL", what])
	_failed = _failed or not ok

func _initialize() -> void:
	_test_arcades()
	_test_arcade_shape()
	_test_columns()
	_test_floors()
	_test_fallen()
	_test_open_doors()
	_test_stairs()
	_test_map_changed()
	_test_buried()
	await _test_rebuild()
	await _test_view()
	await _test_watch()
	_test_behind()
	print("FAIL: test_remake_catacombs_rooms" if _failed else "ALL PASS")
	quit(1 if _failed else 0)

func _grid(fill: int) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(GRID * GRID)
	g.fill(fill)
	return g

func _box(root: Node3D) -> AABB:
	var box := AABB()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var b := mi.transform * mi.mesh.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	return box

func _points(root: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				out.append(mi.transform * v)
	return out

func _triangles(root: Node3D) -> int:
	var n := 0
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(s)
			n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n

# heights and flags for 560 pieces: 8 is floor, 130 / 133 / 137 a column, 131 / 134 / 138 the arch's foot beside it
func _data() -> Array:
	var h := PackedByteArray()
	h.resize(560 * 2)
	var sol := PackedByteArray()
	sol.resize(560)
	for p in [130, 133, 137]:
		h[p * 2] = 4
		h[p * 2 + 1] = 4
		sol[p] = 7
	h[131 * 2] = 4
	h[134 * 2 + 1] = 4
	h[138 * 2 + 1] = 4
	return [h, sol]

func _test_arcades() -> void:
	var d := _data()
	var g := _grid(8)
	g[20 * GRID + 20] = 137                       # a column with an arch each way, and the two it reaches
	g[21 * GRID + 20] = 131
	g[20 * GRID + 21] = 138
	g[24 * GRID + 20] = 133
	g[20 * GRID + 24] = 130
	var cells := PS.cell_structure(g, d[0], d[1], {}, true, true)
	var at := func(x: int, y: int) -> Dictionary: return cells[y * GRID + x]
	var down := range(21, 24).map(func(y): return at.call(20, y).get("arcade_nw", -1))
	var along := range(21, 24).map(func(x): return at.call(x, 20).get("arcade_ne", -1))
	_check(down == [0, 1, 2] and along == [0, 1, 2], "an arcade reaches over three cells from its column to the next one (%s, %s)" % [down, along])
	_check(cells.filter(func(c): return c.has("arcade_nw") or c.has("arcade_ne")).size() == 6, "and nowhere else")
	_check(at.call(20, 20)["column"] and at.call(20, 24)["column"] and at.call(24, 20)["column"], "its columns stand")
	_check(range(21, 24).all(func(y): return at.call(20, y)["nw"] == &"" and at.call(20, y)["floor"] == &"stone"), "one walks under it: no other arch in its cells")
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	for i in g.size():
		solid[i] = 1 if PS.is_solid(d[1], g[i]) else 0
	_check(Builder.verify_walkability(cells, solid).is_empty(), "the walkability gate passes")
	var other := PS.cell_structure(g, d[0], d[1], {}, true, false, &"lava")
	_check(other.all(func(c): return not c.has("arcade_nw") and not c.has("arcade_ne")), "the same numbers are other pieces in the Caves")

func _test_arcade_shape() -> void:
	Kit.set_theme(Kit.THEME_CATACOMBS)
	for edge in [Kit.Edge.NW, Kit.Edge.NE]:
		var low := []
		var box := AABB()
		for part in 3:
			var n := Kit.build_arcade(edge, part, 7)
			var b := _box(n)
			b.position += Vector3(0, 0, part) if edge == Kit.Edge.NW else Vector3(part, 0, 0)
			low.append(b.position.y)
			box = b if part == 0 else box.merge(b)
			n.free()
		var run := box.size.z if edge == Kit.Edge.NW else box.size.x
		var start := box.position.z if edge == Kit.Edge.NW else box.position.x
		var deep := box.size.x if edge == Kit.Edge.NW else box.size.z
		_check(absf(box.end.y - Kit.WALL_HEIGHT) < 0.05, "an arcade is as high as the walls (%.2f)" % box.end.y)
		_check(run > 3.6 and start < -0.6 and absf(start + run - 3.0) < 0.1, "from the wall or column before it to the one after it (%.2f, %.2f long)" % [start, run])
		_check(deep < Kit.WALL_THICKNESS + 0.15, "as thick as a wall (%.2f)" % deep)
		_check(low[1] > 1.75 and low[0] < low[1] - 0.2 and low[2] < low[1] - 0.2, "an arch: high in the middle, lower at its feet %s" % [low])

func _test_columns() -> void:
	Kit.set_theme(Kit.THEME_CATACOMBS)
	var alone := Kit.build_column(5)
	var end := Kit.build_wall_cap(5)
	var a := _box(alone)
	var b := _box(end)
	_check(a.size.x > 0.95 and a.size.x < 1.3, "a column on its own is thick (%.2f)" % a.size.x)
	_check(b.size.x < 0.85, "a wall's end is not (%.2f)" % b.size.x)
	_check(a.get_center().x > 0.1 and a.end.x < 1.0 and a.end.z < 1.0, "it stands on its own cell more than on its neighbours (%.2f to %.2f)" % [a.position.x, a.end.x])
	alone.free()
	end.free()

func _test_floors() -> void:
	var d := _data()
	var g := _grid(8)
	var frame := [[330, 331, 346, 347], [332, 333, 348, 349], [322, 323, 338, 339], [324, 325, 340, 341]]
	for y in 4:
		for x in 4:
			g[(30 + y) * GRID + 30 + x] = frame[y][x]
	g[40 * GRID + 40] = 205
	g[40 * GRID + 41] = 170
	var cells := PS.cell_structure(g, d[0], d[1], {}, true, true)
	Dressing.dress(cells, g, &"catacombs")
	var at := func(x: int, y: int) -> Dictionary: return cells[y * GRID + x]
	_check(int(at.call(40, 40).get("bones", 0)) >= 8 and int(at.call(41, 40).get("bones", 0)) >= 1 and not at.call(42, 40).has("bones"), "bones lie where the original has them")
	var places := []
	for y in 4:
		for x in 4:
			places.append(at.call(30 + x, 30 + y).get("inlay", Vector2i(-1, -1)))
	_check(places == range(16).map(func(i): return Vector2i(i % 4, i / 4)), "sixteen pieces make one frame %s" % [places])
	Kit.set_theme(Kit.THEME_CATACOMBS)
	var few := Kit.build_bones(3, 2)
	var many := Kit.build_bones(3, 10)
	var b := _box(many)
	_check(b.position.x > -0.2 and b.end.x < 1.2 and b.position.z > -0.2 and b.end.z < 1.2 and b.end.y < 0.25, "they lie on their cell, and low %s" % [b])
	var quarters := [0, 0, 0, 0]
	for v in _points(many):
		quarters[(1 if v.x > 0.5 else 0) + (2 if v.z > 0.5 else 0)] += 1
	_check(quarters.min() * 3 > quarters.max(), "all over it, not in a heap %s" % [quarters])
	_check(_triangles(many) > 2 * _triangles(few) and _triangles(many) < 1600, "more of them is more bones (%d, %d triangles)" % [_triangles(few), _triangles(many)])
	few.free()
	many.free()
	# the frame's lines: round the outside, and a second square 0.85 cells in
	var line := func(cell: Vector2i, x: float, y: float) -> bool:
		var n := Kit.build_inlay(cell, 1)
		var pts := _points(n)
		n.free()
		var top := _box_top(pts)
		return Array(pts).any(func(p: Vector3): return p.y > top - 0.004 and absf(p.x - x) < 0.10 and absf(p.z - y) < 0.10)
	_check(line.call(Vector2i(0, 0), 0.06, 0.06) and line.call(Vector2i(0, 0), 0.88, 0.88) and line.call(Vector2i(3, 3), 0.94, 0.94) and line.call(Vector2i(3, 3), 0.30, 0.30), "the frame's outer line and its inner square, in the corners")
	_check(not line.call(Vector2i(1, 1), 0.5, 0.5) and not line.call(Vector2i(2, 1), 0.06, 0.06), "nothing in its middle")
	var flat := Kit.build_inlay(Vector2i(0, 0), 1)
	_check(_box(flat).end.y < 0.08, "one walks over it (%.2f)" % _box(flat).end.y)
	flat.free()

func _box_top(pts: PackedVector3Array) -> float:
	var top := 0.0
	for p in pts:
		top = maxf(top, p.y)
	return maxf(top, 0.03)

# A wall that fell over two cells and more is one hole, not one slit a cell.
func _test_fallen() -> void:
	Kit.set_theme(Kit.THEME_CATACOMBS)
	var cells := []
	cells.resize(GRID * GRID)
	cells.fill({"floor": &"stone", "nw": &"", "ne": &"", "column": false})
	for x in [20, 21, 22, 30]:
		cells[20 * GRID + x] = {"floor": &"stone", "nw": &"", "ne": &"wall", "column": false, "wall_variant": &"collapsed"}
	var kinds := [20, 21, 22, 30].map(func(x): return Builder._fallen(cells, x, 20, false))
	_check(kinds == [&"collapsed_1", &"collapsed_01", &"collapsed_0", &"collapsed"], "fallen walls side by side know of each other %s" % [kinds])
	for edge in [Kit.Edge.NW, Kit.Edge.NE]:
		var stone := func(variant: StringName, along: float) -> bool:      # does the wall's face stand there, at half its height?
			var n := Kit.build_wall(edge, 7, false, variant)
			var out := false
			for v in _points(n):
				var a := v.z if edge == Kit.Edge.NW else v.x
				var d := v.x if edge == Kit.Edge.NW else v.z
				out = out or (v.y > 1.2 and v.y < 1.9 and d > Kit.WALL_THICKNESS - 0.02 and absf(a - along) < 0.04)
			n.free()
			return out
		_check(stone.call(&"collapsed", 0.02) and stone.call(&"collapsed", 0.98) and not stone.call(&"collapsed", 0.5), "one alone has its two sides")
		_check(not stone.call(&"collapsed_01", 0.02) and not stone.call(&"collapsed_01", 0.98), "one between two others has none")

# Two doors beside each other (Arkaine's Valor): an open door is a gap in the pieces. A map built while they stand open, after a load or
# a change of the look, is the same as one built while they are shut: the wall between them is a wall and no pair of columns.
func _test_open_doors() -> void:
	const FLOOR := 8; const WALL_NW := 26; const WALL_NE := 17
	const SHUT := {"nw": 537, "ne": 539}
	const OPEN := {"nw": 12, "ne": 16}
	var h := PackedByteArray()
	h.resize(560 * 2)
	var sol := PackedByteArray()
	sol.resize(560)
	for p in [WALL_NW, 537]:
		h[p * 2] = 4
	for p in [WALL_NE, 539]:
		h[p * 2 + 1] = 4
	for p in [WALL_NW, WALL_NE, 537, 539]:
		sol[p] = 7
	for key: String in SHUT:
		var step := GRID if key == "nw" else 1
		var g := _grid(FLOOR)
		for k in 9:
			g[20 * GRID + 20 + k * step] = WALL_NW if key == "nw" else WALL_NE
		var doors := {}
		for k in [3, 5]:
			doors[Vector2i(20, 20 + k) if key == "nw" else Vector2i(20 + k, 20)] = StringName(key)
		var maps := []
		for piece: int in [SHUT[key], OPEN[key]]:
			for c: Vector2i in doors:
				g[c.y * GRID + c.x] = piece
			maps.append(PS.cell_structure(g, h, sol, {}, true, true, &"", false, false, {}, doors))
		var other := range(GRID * GRID).filter(func(i): return maps[0][i] != maps[1][i])
		_check(other.is_empty(), "%s: built with the doors open or shut, it is the same (%d cells differ, first %s)" % [key, other.size(), maps[1][other[0]] if not other.is_empty() else ""])
		_check(doors.keys().all(func(c): return maps[1][c.y * GRID + c.x][key] == &"door"), "%s: the doors are doors" % key)
		_check(maps[1].filter(func(c): return bool(c.get("cap", false))).size() == 2, "%s: columns only at the wall's two ends" % key)

func _test_stairs() -> void:
	var mega := PackedInt32Array()
	mega.resize(40 * 40)
	mega.fill(3)
	mega[10 * 40 + 10] = 72
	mega[10 * 40 + 11] = 77
	mega[11 * 40 + 10] = 76
	var sets := Stairs.find_sets(mega, [], &"catacombs", 6)
	_check(sets.size() == 1 and sets[0]["kind"] == "up", "stairs without a trigger are stairs: a quest's own (%d)" % sets.size())
	var trigger := {"x": 38, "y": 37, "msg": 1}
	var with := Stairs.find_sets(mega, [trigger], &"catacombs", 6)
	_check(with.size() == 1 and sets.size() == 1 and with[0]["trigger"] == sets[0]["trigger"] and with[0]["cells"] == sets[0]["cells"], "with one they are the same, and once")
	mega[20 * 40 + 20] = 71
	mega[21 * 40 + 20] = 78
	var both := Stairs.find_sets(mega, [trigger], &"catacombs", 6)
	_check(both.size() == 2 and both[1]["kind"] == "down", "a way down too")

func _test_map_changed() -> void:
	var before := _grid(8)
	var after := before.duplicate()
	var doors := {Vector2i(30, 30): &"nw"}
	_check(not View.remake_map_changed(before, after, doors), "the same map is the same")
	after[30 * GRID + 30] = 538
	after[30 * GRID + 31] = 540
	_check(not View.remake_map_changed(before, after, doors), "a door and the stones beside it are no other map")
	after[50 * GRID + 50] = 130
	_check(View.remake_map_changed(before, after, doors), "a wall that falls is")
	_check(not View.remake_map_changed(PackedInt32Array(), after, doors), "no map before: nothing to compare")

func _room(wall_x: int) -> Dictionary:
	var cells: Array = []
	cells.resize(GRID * GRID)
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	for y in GRID:
		for x in GRID:
			var inside := x >= 10 and x < 24 and y >= 10 and y < 24
			var c := {"floor": &"stone" if inside else &"void", "nw": &"wall" if inside and x == wall_x else &"", "ne": &"", "column": false}
			cells[y * GRID + x] = c
			solid[y * GRID + x] = 1 if not inside or x == wall_x else 0
	return {"theme": &"catacombs", "cells": cells, "solidity": solid, "blocked": solid, "seed": 5, "objects": [], "lights": [{"type": 1, "tile_x": 20, "tile_y": 20, "radius": 8.0}], "pieces": _grid(8)}

func _object(id: int, type: int, x: int, y: int) -> Dictionary:
	return {"id": id, "type": type, "tile_x": x, "tile_y": y, "is_open": false, "is_broken": false, "anim_frame": 1}

const CHEST := 5

func _test_buried() -> void:
	var layer = Layer.new()
	layer.build(_room(15), Vector2i(320, 180))
	layer.update_objects([_object(1, CHEST, 12, 12), _object(2, CHEST, 60, 60), _object(3, CHEST, 15, 14)])
	var made: Array = layer._object_root.get_children().map(func(n): return String(n.name))
	_check("Obj_1" in made and "Obj_3" in made and not "Obj_2" in made, "a chest in the rock, in a room that is not open yet, is not seen %s" % [made])
	_check(2 in layer.drawn_object_ids(), "nor is its sprite")
	layer.dispose()

func _test_rebuild() -> void:
	await process_frame
	var layer = Layer.new()
	root.add_child(layer)
	layer.build(_room(15), Vector2i(320, 180))
	while layer.building:
		await process_frame
	var chest := [_object(1, CHEST, 12, 12)]
	layer.update_objects(chest)
	var node: Node = layer._object_root.get_child(0)
	var old_root: Node3D = layer.level_root
	var lights: int = layer.torch_lights().size()
	var hero: Node3D = layer.hero
	layer.budget_us = 200
	var done := [0]
	layer.rebuilt.connect(func(): done[0] += 1)
	layer.rebuild(_room(18))
	_check(not layer.building and layer.level_root == old_root and layer.walls.has(Vector2i(15, 14)), "the old map stays on the screen while the new one is built")
	layer.rebuild(_room(20))                       # and once more before it is done
	var frames := 0
	while done[0] == 0 and frames < 4000:
		await process_frame
		frames += 1
	_check(frames > 2 and layer.walls.has(Vector2i(20, 14)) and not layer.walls.has(Vector2i(15, 14)) and not layer.walls.has(Vector2i(18, 14)), "then the last one takes its place (%d frames)" % frames)
	await process_frame
	_check(not is_instance_valid(old_root) and layer.world.find_children("CathedralLevel*", "Node3D", false, false).size() == 1, "and the old one is gone")
	_check(is_instance_valid(node) and node.is_inside_tree() and layer.hero == hero and layer.torch_lights().size() == lights, "what stands on it, the hero and the lights stay")
	_check(layer.world.find_children("Mist*", "", false, false).size() == 1, "there is one mist")
	layer.rebuild(_room(15))
	await process_frame
	layer.dispose()                                # in the middle of it
	for i in 5:
		await process_frame
	_check(true, "a layer that goes in the middle of it goes quietly")

# the view with a bridge of our own: the level's pieces are the made up ones of _data()
class Bridge extends RefCounted:
	var objects := []
	var rng := 1
	func get_active_objects() -> Array: return objects
	func get_active_lights() -> Array: return []
	func get_level_triggers() -> Array: return []
	func get_current_level() -> int: return 6
	func get_rng_seed() -> int:
		rng += 1
		return rng

func _test_view() -> void:
	var d := _data()
	d[1][9] = 1                                    # a wall's piece
	d[0][9 * 2] = 4
	var view = View.new()
	root.add_child(view)
	var bridge := Bridge.new()
	view.diablo_bridge = bridge
	view._has_active_lights = true
	view._remake_piece_heights[&"catacombs"] = d[0]
	view._remake_piece_sol[&"catacombs"] = d[1]
	view._remake_piece_til[&"catacombs"] = PackedInt32Array([8, 8, 8, 8])
	var grid := _grid(8)
	for i in GRID:
		grid[i] = 0                                # the margin round a level
	for y in range(30, 40):
		grid[y * GRID + 30] = 9
	var solid := func(g: PackedInt32Array) -> PackedByteArray:
		var s := PackedByteArray()
		s.resize(g.size())
		for i in g.size():
			s[i] = 2 if d[1][g[i]] & 1 else 1
		return s
	view._sync_remake_piece_layer(grid, solid.call(grid), &"catacombs")
	var layer = view.remake_dungeon_layer
	while layer != null and layer.building:
		await process_frame
	var walls: bool = layer != null and layer.walls.has(Vector2i(30, 35))
	var fallen := grid.duplicate()
	for y in range(30, 40):
		fallen[y * GRID + 30] = 8
	fallen[50 * GRID + 50] = 130
	var done := [0]
	if layer != null:
		layer.rebuilt.connect(func(): done[0] += 1)
	var seed: int = view._remake_built_seed
	view._sync_remake_piece_layer(fallen, solid.call(fallen), &"catacombs")
	var frames := 0
	while done[0] == 0 and frames < 3000:
		await process_frame
		frames += 1
	_check(walls and view.remake_dungeon_layer == layer and not layer.walls.has(Vector2i(30, 35)) and layer.walls.has(Vector2i(50, 50)), "walls that fall while one stands there fall in this look too, in the layer that is there")
	_check(view._remake_built_seed == seed, "and the rest of the level looks as it did")
	view._sync_remake_piece_layer(fallen, solid.call(fallen), &"catacombs")
	await process_frame
	_check(not layer._rebuilding, "the same map again: nothing to do")
	var elsewhere := _grid(9)                       # another hero's level 6: a dungeon of its own
	for y in range(30, 60):
		for x in range(30, 60):
			elsewhere[y * GRID + x] = 8
	view._sync_remake_piece_layer(elsewhere, solid.call(elsewhere), &"catacombs")
	_check(view.remake_dungeon_layer != layer and layer.is_queued_for_deletion(), "another dungeon on the same level: a layer of its own")
	view.queue_free()
	await process_frame

## The engine's map while a hero stands on the level, and only what the view asks for it.
class MapBridge extends Bridge:
	var grid := PackedInt32Array()
	var sol := PackedByteArray()
	var asked := 0
	func get_dungeon_grid() -> PackedInt32Array:
		asked += 1
		return grid.duplicate()
	func get_dungeon_solidity_grid() -> PackedByteArray:
		var s := PackedByteArray()
		s.resize(grid.size())
		for i in grid.size():
			s[i] = 2 if sol[grid[i]] & 1 else 1
		return s
	func get_dungeon_tile(x: int, y: int) -> int: return grid[y * GRID + x]
	func get_dungeon_trans_mask() -> PackedByteArray:      # the pieces that may turn see-through: the walls
		var m := PackedByteArray()
		for piece in grid:
			m.append(1 if piece == 9 else 0)
		return m
	func get_dungeon_trans_grid() -> PackedByteArray:
		var m := PackedByteArray()
		m.resize(grid.size())
		m.fill(1)
		return m
	func get_trans_list() -> PackedByteArray:
		var m := PackedByteArray()
		m.resize(256)
		m[1] = 1
		return m
	func get_dungeon_piece_lit_texture(piece: int) -> Texture2D:
		return ImageTexture.create_from_image(Image.create_empty(64, 128 if piece == 9 else 32, false, Image.FORMAT_RGBA8))

# Arkaine's three stones (owner, 2026-12-27: "the wall goes away after the last stone, but only if I switch the look and back"): the view
# read the map when the level began and then only at its doors. Nothing told it that a room had opened, in either look.
func _test_watch() -> void:
	var d := _data()
	d[1][9] = 1
	d[0][9 * 2] = 4
	for definitive in [true, false]:
		var look := "Definitive" if definitive else "Legacy"
		var view = View.new()
		root.add_child(view)
		var bridge := MapBridge.new()
		bridge.sol = d[1]
		bridge.grid = _grid(8)
		for i in GRID:
			bridge.grid[i] = 0
		for y in range(30, 40):
			bridge.grid[y * GRID + 30] = 9
		view.setup_scene_hierarchy()
		view.diablo_bridge = bridge
		view._init_bridge_caps()
		view.is_active = true
		view.art_style = view.ArtStyle.DEFINITIVE if definitive else view.ArtStyle.LEGACY
		view._remake_piece_heights[&"catacombs"] = d[0]
		view._remake_piece_sol[&"catacombs"] = d[1]
		view._remake_piece_til[&"catacombs"] = PackedInt32Array([8, 8, 8, 8])
		view.rebuild_dungeon_tiles()
		var layer = view.remake_dungeon_layer
		while layer != null and layer.building:
			await process_frame
		_check((layer != null) == definitive and view.wall_sprites.has(Vector2i(30, 35)), "%s: a wall stands" % look)
		var done := [0]
		if layer != null:
			layer.rebuilt.connect(func(): done[0] += 1)
		view._watch_map(1.0)
		await process_frame
		_check(layer == null or not layer._rebuilding, "%s: nothing changed, nothing to do" % look)
		if definitive:                                     # owner, 2026-12-27: "why are there see-through walls, and at random?"
			for i in 6:
				view._update_remake_dungeon_layer(0.1, {"pos_x": 33.0, "pos_y": 35.0})
			_check(layer._fade_now.is_empty() and layer._fade_target.is_empty(), "%s: no wall turns see-through, though the engine marks them" % look)
		for y in range(30, 40):
			bridge.grid[y * GRID + 30] = 8
		bridge.asked = 0
		for i in 60:                                  # a second of play
			view._watch_map(1.0 / 60.0)
		_check(bridge.asked >= 1 and bridge.asked <= 4, "%s: it looks a few times a second, not at every frame (%d)" % [look, bridge.asked])
		_check(not view.wall_sprites.has(Vector2i(30, 35)) and view.tile_sprites.has(Vector2i(30, 35)), "%s: the original's wall is floor now" % look)
		if definitive:
			var frames := 0
			while done[0] == 0 and frames < 3000:
				await process_frame
				frames += 1
			_check(done[0] == 1 and view.remake_dungeon_layer == layer and not layer.walls.has(Vector2i(30, 35)), "%s: and it fell here too, without a change of the look" % look)
		view.queue_free()
		await process_frame
	var source := FileAccess.get_file_as_string("res://scripts/native_25d_view.gd")
	_check(source.get_slice("func _process(delta: float):", 1).get_slice("\nfunc ", 0).contains("\t_watch_map(delta)\n"), "the view does so while it plays")

# Who stands behind a wall shows through it. The camera looks from the south, so the walls that may hide somebody are up to three cells
# down the picture; beside or behind him they hide nothing, and two figures in the open never show through each other.
func _test_behind() -> void:
	var floor_ := PackedByteArray()
	floor_.resize(GRID * GRID)
	floor_.fill(1)
	var at := Vector2i(40, 40)
	var open: PackedByteArray = Silhouette.cover_of(floor_, {})
	_check(open.size() == GRID * GRID and open.count(0) == open.size(), "an open floor covers nobody")
	_check(not Silhouette.may_hide(at, open), "in the open nobody is behind anything")
	for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3)]:
		var s := floor_.duplicate()
		s[(at.y + d.y) * GRID + at.x + d.x] = 2
		_check(Silhouette.may_hide(at, Silhouette.cover_of(s, {})), "a wall at %s may hide him" % d)
		_check(Silhouette.may_hide(at, Silhouette.cover_of(floor_, {at + d: []})), "one that stands on a floor cell at %s too" % d)
	for d: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(3, -3), Vector2i(5, 5)]:
		var s := floor_.duplicate()
		s[(at.y + d.y) * GRID + at.x + d.x] = 2
		_check(not Silhouette.may_hide(at, Silhouette.cover_of(s, {})), "one at %s does not" % d)
	_check(not Silhouette.may_hide(Vector2i(111, 111), open), "at the map's edge nothing is asked beyond it")
	Silhouette.walls_are(Silhouette.cover_of(floor_, {at: []}))
	var map := Silhouette.of(Silhouette.ENEMY).get_shader_parameter("walls_map") as Texture2D
	_check(map != null and map.get_size() == Vector2(GRID, GRID) and map == Silhouette.of(Silhouette.OWN).get_shader_parameter("walls_map"), "the shapes share one map of the walls")
	# a fence of the Caves is rails with air between them: it hides nobody
	var fence := floor_.duplicate()
	fence[(at.y + 1) * GRID + at.x] = 2
	_check(not Silhouette.may_hide(at, Silhouette.cover_of(fence, {at + Vector2i(0, 1): []}, [at + Vector2i(0, 1)])), "a fence in front of him hides nobody")
	var layer := Layer.new()
	var cells := []
	for i in GRID * GRID:
		cells.append({"nw": &"", "ne": &"", "floor": &"stone"})
	cells[5 * GRID + 4]["rail"] = 3
	cells[5 * GRID + 5]["ne"] = &"door"
	layer._cells = cells
	layer._level_theme = &"caves"
	_check(layer.see_through() == [Vector2i(4, 5), Vector2i(5, 5)], "a fence and the gate in it: %s" % str(layer.see_through()))
	layer._level_theme = &"catacombs"
	_check(layer.see_through() == [Vector2i(4, 5)], "a door of wood hides who is behind it")
	layer.free()
	# plan item 142 (owner: in Town his own axe lay on him in blue; leaves and twigs should not count either): houses and walls only
	var town := Silhouette.of(Silhouette.OWN, true).get_shader_parameter("walls_map") as Texture2D
	_check(town != null and town != map, "the Town has a map of its own")
	var img := Silhouette.town_image([Vector2i(20, 30)] as Array[Vector2i])
	_check(img.get_size() == Vector2i(town.get_size()), "and it is drawn in its size")
	var lit := func(x: float, y: float) -> bool: return img.get_pixel(int(x * img.get_width() / GRID), int(y * img.get_width() / GRID)).r > 0.5
	_check(lit.call(20.5, 30.5) and lit.call(19.7, 30.5) and lit.call(21.3, 31.3), "a house hides, its eaves too")
	_check(not lit.call(19.2, 30.5) and not lit.call(20.5, 31.8), "a step beside it nothing does")
