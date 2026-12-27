extends SceneTree

# Plan item 55 (exit-time leaks): a Remake play session builds dungeon layers and fills them with monster figures,
# corpses, spell effects and gold piles. Every node it makes must be freed when the layer goes away; a node that
# is in no tree is never reached by the scene's own teardown and shows up at exit as leaked RIDs ("scene instances",
# vertex arrays, materials) and "Leaked instance dependency". Builds a synthetic level, drives every drawable monster
# family, corpse, missile graphic and gold tier through it for a few frames, churns them, disposes the layer and
# checks the orphan-node count and the node count are back where they started.

const RemakeDungeonLayer = preload("res://scripts/remake/dungeon/remake_dungeon_layer.gd")
const RemakeProjection = preload("res://scripts/remake/remake_projection.gd")
const MonsterHost = preload("res://scripts/remake/monster/monster_host.gd")
const MissileFx = preload("res://scripts/remake/fx/missile_fx.gd")
const GoldPile = preload("res://scripts/remake/items/gold_pile.gd")
const FigureStore = preload("res://scripts/remake/figures/figure_store.gd")

const GRID := 112
const HERO := Vector2(15.0, 15.0)

var failed := false

func _check(label: String, cond: bool) -> void:
	print("%s %s" % ["PASS" if cond else "FAIL", label])
	if not cond:
		failed = true

func _level() -> Dictionary:
	var cells: Array = []
	cells.resize(GRID * GRID)
	var solidity := PackedByteArray()
	solidity.resize(GRID * GRID)
	solidity.fill(1)
	for y in GRID:
		for x in GRID:
			var c := {"floor": &"void", "nw": &"", "ne": &"", "column": false}
			if x >= 8 and x < 24 and y >= 8 and y < 24:
				c["floor"] = &"stone"
				if y == 8 and x > 8:
					c["ne"] = &"wall"
				elif x == 8 and y > 8:
					c["nw"] = &"wall"
				else:
					solidity[y * GRID + x] = 0
			cells[y * GRID + x] = c
	# a door leaf and a few props, so the object path runs as well
	(cells[12 * GRID + 9] as Dictionary)["nw"] = &"door"
	var objects := [{"id": 1, "type": 1, "tile_x": 9, "tile_y": 12, "is_open": 0},
		{"id": 2, "type": 5, "tile_x": 14, "tile_y": 10}, {"id": 3, "type": 21, "tile_x": 16, "tile_y": 9}]
	return {"cells": cells, "solidity": solidity, "seed": 99, "objects": objects,
		"lights": [{"type": 1, "tile_x": 12, "tile_y": 12, "radius": 8.0}], "blocked": solidity}

func _world(x: float, y: float) -> Vector3:
	return RemakeProjection.hero_world(x, y)

func _monster_types() -> Array[int]:
	var out: Array[int] = []
	for t in 200:
		if MonsterHost.drawable(t):
			out.append(t)
	return out

func _graphics() -> Array[int]:
	var out: Array[int] = []
	for g in 120:
		if MissileFx.SUPPORTED.has(g):
			out.append(g)
	return out

func _frame(layer, delta: float, monsters: Array, missiles: Array, corpses: Array, items: Array) -> void:
	var cam := Vector2((HERO.x - HERO.y) * 32.0, (HERO.x + HERO.y) * 16.0)
	layer.update(delta, cam, 1.0, Vector2i(640, 360), {"pos_x": HERO.x, "pos_y": HERO.y, "dir": 0, "visible": true},
		PackedByteArray(), PackedByteArray())
	layer.update_monsters(delta, monsters)
	layer.update_missiles(delta, missiles)
	layer.update_corpses(corpses)
	layer.update_items(items)

func _initialize() -> void:
	_run.call_deferred()

func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))

func _figures_loading() -> bool:
	for id: String in FigureStore._state:
		if int(FigureStore._state[id]) == 1 and not FigureStore._data.has(id):
			return true
	return false

func _run() -> void:
	await process_frame
	var orphans0 := _orphans()
	var nodes0 := _nodes()
	var types := _monster_types()
	var graphics := _graphics()
	print("drawable monster types %d, missile graphics %d" % [types.size(), graphics.size()])

	var layer = RemakeDungeonLayer.new()
	root.add_child(layer)
	layer.build(_level(), Vector2i(640, 360))
	while layer.building:
		await process_frame
	var actions := ["STAND", "WALK", "ATTACK", "GOTHIT", "DEATH", "SPECIAL"]
	for round in 3:
		var monsters: Array = []
		var corpses: Array = []
		for i in types.size():
			var t: int = types[i]
			# round 1 swaps every id to another type (rebuild path), round 2 drops half of them (free path)
			var ty: int = types[(i + round) % types.size()] if round == 1 else t
			if round == 2 and i % 2 == 0:
				continue
			monsters.append({"id": i, "type": ty, "world": _world(HERO.x + float(i % 5) - 2.0, HERO.y + float(i / 5 % 5) - 2.0),
				"dir": i % 8, "action": actions[(i + round) % actions.size()], "anim_frame": 1 + round, "is_visible": true,
				"name": ""})
			corpses.append({"tile_x": 10 + i % 12, "tile_y": 10 + (i / 12) % 12, "dir": (i + round) % 8, "monster_type": ty,
				"monster_name": ""})
		var missiles: Array = []
		for k in graphics.size():
			if round == 2 and k % 2 == 1:
				continue
			missiles.append({"id": k, "type": graphics[(k + round) % graphics.size()] if round == 1 else graphics[k],
				"world": _world(HERO.x + float(k % 4) * 0.5, HERO.y + float(k / 4 % 4) * 0.5), "anim_frame": 1 + round})
		var items: Array = []
		for k in 3:
			items.append({"id": 100 + k, "curs_id": [GoldPile.CURS_SMALL, GoldPile.CURS_MEDIUM, GoldPile.CURS_LARGE][(k + round) % 3],
				"tile_x": 12 + k, "tile_y": 14 + round})
		for f in 4:
			_frame(layer, 0.05, monsters, missiles, corpses, items)
			await process_frame
		var until := Time.get_ticks_msec() + 40000   # the figures load in the background: the next rounds swap and free real ones
		while _figures_loading() and Time.get_ticks_msec() < until:
			_frame(layer, 0.05, monsters, missiles, corpses, items)
			await process_frame
	var figures: int = (layer.monster_host.figures as Dictionary).size()
	var effects: int = (layer.fx_host.effects as Dictionary).size()
	_check("the layer drew monsters (%d), corpses, effects (%d)" % [figures, effects], figures > 0 and effects > 0)
	var held_orphans := _orphans() - orphans0
	print("orphan nodes while the layer lives: %d" % held_orphans)

	layer.dispose()
	for i in 4:
		await process_frame
	_check("dispose frees the layer", not is_instance_valid(layer))
	var left_orphans := _orphans() - orphans0
	var left_nodes := _nodes() - nodes0
	if left_orphans != 0 or left_nodes != 0:
		Node.print_orphan_nodes()
	_check("no orphan nodes after dispose (%d)" % left_orphans, left_orphans == 0)
	_check("node count back to the start (%+d)" % left_nodes, left_nodes == 0)

	# Every theme's walls, fences, arches and columns. RemakeCathedralKit.build_wall() made its Cathedral root before
	# returning the Caves / Hive / Hell wall, one bare Node3D per wall edge: ~930 leaked at exit after one Hell level.
	for theme in [&"cathedral", &"catacombs", &"caves", &"hive", &"crypt", &"hell"]:
		var o2 := _orphans()
		var lvl := _level()
		lvl["theme"] = theme
		var cells: Array = lvl["cells"]
		for x in range(12, 20):
			(cells[16 * GRID + x] as Dictionary)["ne"] = &"fence"
		(cells[18 * GRID + 18] as Dictionary)["column"] = true
		(cells[20 * GRID + 9] as Dictionary)["nw"] = &"arch"
		var tl = RemakeDungeonLayer.new()
		root.add_child(tl)
		tl.build(lvl, Vector2i(320, 180))
		while tl.building:
			await process_frame
		tl.dispose()
		for i in 3:
			await process_frame
		var to := _orphans() - o2
		if to != 0:
			Node.print_orphan_nodes()
		_check("%s walls, fences, arches, columns: no orphan nodes (%d)" % [theme, to], to == 0)

	# A layer that goes away while its sliced build is still running: dispose() (level change, G) and its parent
	# being freed (quit under the Loading screen). The half-built level root is in no tree yet; before the fix it
	# stayed behind with every cell mesh built so far.
	for how in ["dispose", "parent freed"]:
		var o1 := _orphans()
		var n1 := _nodes()
		var parent := Node.new()
		root.add_child(parent)
		var mid = RemakeDungeonLayer.new()
		mid.budget_us = 50   # a slice per row or so: the build is certainly still running after one frame
		parent.add_child(mid)
		mid.build(_level(), Vector2i(320, 180))
		await process_frame
		_check("%s: the build is still running after a frame" % how, mid.building)
		if how == "dispose":
			mid.dispose()
			for i in 3:
				await process_frame
			parent.free()
		else:
			parent.free()
		for i in 3:
			await process_frame
		var lo := _orphans() - o1
		var ln := _nodes() - n1
		if lo != 0 or ln != 0:
			Node.print_orphan_nodes()
		_check("%s mid-build: no orphan nodes (%d), node count back (%+d)" % [how, lo, ln], lo == 0 and ln == 0)
		# Engine outlives the RenderingServer: a light map left in its metadata leaked at exit
		_check("%s: Engine keeps no light map of a freed layer" % how, not Engine.has_meta(&"remake_light_map"))

	print("RESULT: %s" % ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)
