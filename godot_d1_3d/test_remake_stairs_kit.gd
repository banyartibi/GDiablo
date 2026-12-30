extends SceneTree

# RemakeStairsKit (plan item 83): the stairs set piece covers the engine's stairs footprint and its trigger, the
# level's cells are marked for it, and the build is deterministic. Synthetic megatile grids, no game data: the
# minisets are placed at known blocks with the ids of the engine's source (drlg_l4.cpp, drlg_l1.cpp, drlg_l3.cpp).

const Stairs = preload("res://scripts/remake/dungeon/stairs_kit.gd")
const Builder = preload("res://scripts/remake/dungeon/cathedral_level_builder.gd")
const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const Terrain = preload("res://scripts/remake/dungeon/caves_terrain.gd")
const GRID := 112
const MEGA := 40

var _failed := false

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failed = true

# Places a miniset's replace table (rows of ids, 0 = keep) at megatile block (bx, by) of a grid of `fill` ids.
func _place(mt: PackedInt32Array, bx: int, by: int, rows: Array) -> void:
	for y in rows.size():
		for x in (rows[y] as Array).size():
			var v: int = rows[y][x]
			if v != 0:
				mt[(by + y) * MEGA + bx + x] = v

func _grid(fill: int) -> PackedInt32Array:
	var mt := PackedInt32Array()
	mt.resize(MEGA * MEGA)
	mt.fill(fill)
	return mt

func _cell_of(bx: int, by: int, local: Vector2i) -> Vector2i:
	return Vector2i(16 + 2 * bx, 16 + 2 * by) + local

func _signature(n: Node) -> String:
	var out := ""
	for c in n.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			out += "%s:%d:%s;" % [mi.name, mi.mesh.surface_get_array_len(0) if mi.mesh.get_surface_count() > 0 else 0, str(aabb)]
		out += _signature(c)
	return out

func _case(theme: StringName, kind: String, rows: Array, bx: int, by: int, size: Vector2i, msg: int = -1, row0 := 0) -> void:   # row0: the design frame's first row in the miniset
	var mt := _grid(6)
	_place(mt, bx, by, rows)
	var tl: Vector2i = ((Stairs.DESIGNS[theme] as Dictionary)[kind] as Array)[1]
	var trig := _cell_of(bx, by, tl + Vector2i(0, row0))
	# as the bridge gives it: target_level 0, the direction in msg (0 WM_DIABNEXTLVL down, 1 WM_DIABPREVLVL up)
	var sets := Stairs.find_sets(mt, [{"x": trig.x, "y": trig.y, "msg": msg if msg >= 0 else (0 if kind == "down" else 1), "target_level": 0}], theme, 13)
	var tag := "%s %s" % [theme, kind]
	_check(sets.size() == 1, tag + ": one stairs set from the trigger")
	if sets.is_empty():
		return
	var s: Dictionary = sets[0]
	var cells: Array = s["cells"]
	_check(s["kind"] == kind, tag + ": kind from the target level")
	_check(cells.has(trig), tag + ": the footprint covers the trigger cell")
	_check(s["size"] == size, tag + ": footprint size %s (want %s)" % [str(s["size"]), str(size)])
	var ids: Array = (Stairs.STAIR_MEGATILES[theme] as Dictionary)[kind]
	var want := 0
	for r in rows:
		for v in r:
			if v != 0 and v in ids:
				want += 4
	_check(cells.size() == want, tag + ": every stairs megatile's 4 cells and nothing else (%d, want %d)" % [cells.size(), want])
	_check(Stairs.design_origin(s) == trig - tl, tag + ": the design is placed by its trigger")
	# mark: every footprint cell is a neutral stairs floor with no walls; the first carries the set
	var lc: Array = []
	lc.resize(GRID * GRID)
	for i in lc.size():
		lc[i] = {"nw": &"wall", "ne": &"wall", "column": true, "floor": &"stone"}
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	solid.fill(1)
	solid[trig.y * GRID + trig.x] = 0
	Stairs.mark(lc, sets)
	var ok := true
	for p: Vector2i in cells:
		var d: Dictionary = lc[p.y * GRID + p.x]
		if not d.has("stair_part") or d["nw"] != &"" or d["ne"] != &"" or bool(d["column"]) or not str(d["floor"]).begins_with("stairs"):
			ok = false
	_check(ok, tag + ": footprint cells are stairs floors without walls or columns")
	var open_cells: Array = Stairs.opening_cells(s)
	_check(cells.all(func(p: Vector2i) -> bool: return bool((lc[p.y * GRID + p.x] as Dictionary)["stair_floor"]) != (p in open_cells)),
		tag + ": every footprint cell but the opening keeps the level's floor (item 92: black squares beside the stairs)")
	_check((lc[(cells[0] as Vector2i).y * GRID + (cells[0] as Vector2i).x] as Dictionary).has("stair_set"), tag + ": the first cell carries the set")
	_check(Builder.verify_walkability(lc, solid).filter(func(v: Vector2i) -> bool: return v in cells).is_empty(), tag + ": no walkability mismatch on the footprint")
	var outside: Dictionary = lc[(trig.y + 12) * GRID + trig.x]
	_check(not outside.has("stair_part"), tag + ": cells outside the footprint are untouched")
	# build: deterministic, inside a sane box round the footprint, nothing far below the pit
	Kit.set_theme(theme)
	var a := Stairs.build(s, 1234)
	var b := Stairs.build(s, 1234)
	_check(_signature(a) == _signature(b) and _signature(a) != "", tag + ": the same set and seed give the same mesh")
	var o := Stairs.design_origin(s)
	_check(a.position == Vector3(o.x, 0.0, o.y), tag + ": the set piece stands at its design origin")
	var box := AABB()
	var first := true
	for c in a.get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			var bb := mi.mesh.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
	_check(box.position.y >= -2.2 and box.end.y <= 4.5, tag + ": height range %.2f..%.2f" % [box.position.y, box.end.y])
	# Plan item 86 round 6: every design stays inside its reach (reach_of: the footprint bbox grown by a cell; the Hell
	# stairs: the original's measured outline, which spreads past the footprint as the original's ribcage does).
	var reach: Rect2 = Stairs.reach_of(Stairs.design_of(s)[0], s)
	_check(reach.grow(0.01).encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)),
		tag + ": the set piece stays inside its reach (%s in %s)" % [str(box), str(reach)])
	if theme == &"hell":
		_check(box.position.y >= -1.85 and box.end.y <= 2.95, tag + ": hell heights %.2f..%.2f, the original's horns stand 2.8 high" % [box.position.y, box.end.y])
		# the mouth: where the hero stands on the trigger no cage bone hangs at hero height (the flight may start there).
		# Points along every triangle edge, not the vertices alone: a long bone has vertices only at its ends.
		var tc := Vector2(tl) + Vector2(0.5, 0.5)
		var blocking := 0
		var bones_mi := a.get_node_or_null("Bones") as MeshInstance3D
		_check(bones_mi != null and bones_mi.mesh != null, tag + ": the cage is the \"Bones\" part")
		if bones_mi != null and bones_mi.mesh != null:
			for v: Vector3 in Stairs.surface_points(bones_mi.mesh):
				if v.y > 0.3 and Vector2(v.x, v.z).distance_to(tc) < 0.6:
					blocking += 1
		_check(blocking == 0, tag + ": no cage bone over the trigger at hero height (%d points)" % blocking)
		# the footprint's floor patch is the level's own floor (owner 2026-12-20, item86h: the dark-stone patch read as
		# black boxes round the stairs); the level builder floors every cell with Kit.floor_material(0.0)
		var apron := a.get_node_or_null("Apron") as MeshInstance3D
		_check(apron != null and apron.material_override == Kit.floor_material(0.0), tag + ": the floor patch uses the level's floor material")
		if kind == "down":
			# the pit stays open (item 86 round 6): only the pit's own dark walls and the ribs along them go down into the hole, and
			# no cage bone stands over it (a rib foot inside the rim would hang in the air)
			var below := 0
			var over_hole := 0
			for c1 in a.get_children():
				var mi3 := c1 as MeshInstance3D
				if mi3 == null or mi3.mesh == null:
					continue
				var nm := String(mi3.name)
				for v: Vector3 in Stairs.surface_points(mi3.mesh):
					var q := Vector2(v.x, v.z)
					# a foot planted in the solid floor may sink into it; over the hole nothing may drop
					if v.y < -0.05 and nm != "Lining" and nm != "Dark" and Stairs.in_hell_pit(q, 0.1):
						below += 1
					if nm == "Bones" and v.y < 0.15 and Stairs.in_hell_pit(q, -0.05):
						over_hole += 1
			_check(below == 0, tag + ": nothing but the pit walls goes down into the hole (%d points)" % below)
			_check(over_hole == 0, tag + ": no cage bone stands over the pit's hole (%d points)" % over_hole)
	a.free()
	b.free()

# Item 92: Hell's stairs after the original, bone by bone. Up is a hull: a keel that rises from the ground by the trigger to
# a horn at the back, ribs on both sides that curl up, and a horseshoe beam above them with a pair of horns at each end.
# Down is a cage over a pit: ribs arch from one side of a ring of bone to the other, the ring carries teeth.
func _hell_bones_case() -> void:
	var up: Array = Stairs.hell_bones("up")
	var of := func(bones: Array, kind: String) -> Array: return bones.filter(func(b: Dictionary) -> bool: return b["kind"] == kind)
	var keel: Array = of.call(up, "keel")
	_check(keel.size() == 1, "hell up: one keel")
	if keel.size() == 1:
		var k: Array = keel[0]["pts"]
		_check((k[0] as Vector3).y < 0.05 and Vector2(k[0].x, k[0].z).distance_to(Vector2(5.5, 4.5)) < 0.9, "hell up: the keel starts on the ground by the trigger")
		var rises := true
		for i in k.size() - 1:
			rises = rises and k[i + 1].y > k[i].y and k[i + 1].z < k[i].z
		_check(rises and k[-1].y > 2.2, "hell up: it rises to the back and ends in a horn")
	var ribs: Array = of.call(up, "rib")
	_check(ribs.size() == 12, "hell up: six ribs a side (%d)" % ribs.size())
	_check(ribs.all(func(b: Dictionary) -> bool: return (b["pts"][-1] as Vector3).y > (b["pts"][2] as Vector3).y), "hell up: the ribs curl up at the end")
	var beam: Array = of.call(up, "beam")
	_check(beam.size() == 1 and (beam[0]["pts"] as Array).all(func(q: Vector3) -> bool: return q.y > 1.3 and q.y < 1.6), "hell up: the beam lies level above the ribs")
	var horns: Array = of.call(up, "horn")
	_check(horns.size() == 4 and horns.filter(func(b: Dictionary) -> bool: return b["pts"][-1].y > b["pts"][0].y).size() == 2, "hell up: a horn up and a horn down at both ends of the beam")
	var down: Array = Stairs.hell_bones("down")
	var arches: Array = of.call(down, "arch")
	_check(arches.size() == 7, "hell down: seven ribs (%d)" % arches.size())
	for a: Dictionary in arches:
		var pts: Array = a["pts"]
		var top := 0.0
		for q: Vector3 in pts:
			top = maxf(top, q.y)
		_check(pts[0].y < 0.1 and pts[-1].y < 0.1 and pts[0].z - pts[-1].z > 1.4 and top > 1.0 and top < 2.3, "hell down: a rib stands on both sides of the pit (%s .. %s, top %.2f)" % [pts[0], pts[-1], top])
		for foot: Vector3 in [pts[0], pts[-1]]:
			_check(not Stairs.in_hell_pit(Vector2(foot.x, foot.z)), "hell down: its foot %s stands beside the pit" % foot)
	_check((of.call(down, "tooth") as Array).size() >= 6, "hell down: teeth on the ring")
	# gaps show between the ribs (capture item86g: thicker ones merged into a hood)
	for i in arches.size() - 1:
		var gap: float = arches[i]["pts"][0].distance_to(arches[i + 1]["pts"][0])
		_check(float(arches[i]["r"][1]) * 2.0 < 0.5 * gap, "hell down: gap %d shows" % i)
	_check(Stairs.in_hell_pit(Vector2(3.0, 3.1)) and not Stairs.in_hell_pit(Vector2(4.9, 3.5)), "hell down: the pit lies under the ribs")

# Item 92: the gate from level 15 to 16 (drlg_l4.cpp L4PENTA shut, L4PENTA2 open) is a pentagram in the floor. Shut, it has
# no trigger, so it is found by its megatiles; it was not drawn at all before 2026-12-23.
func _gate_case() -> void:
	for open: bool in [false, true]:
		var tag := "hell gate %s" % ("open" if open else "shut")
		var a := 107 if open else 98
		var mt := _grid(6)
		_place(mt, 9, 4, [[a, a + 2, a + 5], [a + 1, a + 4, a + 7], [a + 3, a + 6, a + 8]])
		var trig := _cell_of(9, 4, Vector2i(3, 3))
		var sets := Stairs.find_sets(mt, [{"x": trig.x, "y": trig.y, "msg": 0}] if open else [], &"hell", 15)
		_check(sets.size() == 1, tag + ": found once")
		if sets.is_empty():
			continue
		var s: Dictionary = sets[0]
		_check(s["kind"] == ("gate_open" if open else "gate") and (s["cells"] as Array).size() == 36, tag + ": 3 x 3 megatiles")
		_check(Stairs.design_origin(s) == _cell_of(9, 4, Vector2i.ZERO), tag + ": it lies where the engine put it")
		_check(Stairs.opening_cells(s).is_empty(), tag + ": the floor stays under it")
		Kit.set_theme(&"hell")
		var root := Stairs.build(s, 5)
		var far := 0.0
		var high := 0.0
		var inner := 0
		var names := []
		for c in root.get_children():
			names.append(str(c.name))
			var mi := c as MeshInstance3D
			if mi == null:
				continue
			for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var r := Vector2(v.x - 3.0, v.z - 3.0).length()
				far = maxf(far, r)
				high = maxf(high, v.y)
				if r < 1.6:
					inner += 1
		_check(far > 2.7 and far < 2.95, tag + ": a ring 2.8 cells out (%.2f)" % far)
		_check(high > 0.0 and high < 0.15, tag + ": flat in the floor (%.2f)" % high)
		_check(inner > 0, tag + ": with a star inside")
		_check(("Dark" in names) == open and ("StairsGlow" in names) == open, tag + ": only the open one glows round a dark pit")
		root.free()
	_check(Stairs.find_sets(_grid(6), [], &"hell", 15).is_empty(), "hell gate: none where the engine has none")
	var other := _grid(6)
	_place(other, 9, 4, [[98, 100, 103], [99, 102, 105], [101, 104, 106]])
	_check(Stairs.find_sets(other, [], &"cathedral", 1).is_empty(), "hell gate: only in Hell")

# Item 92 (the owner, 2026-12-22: "rossz oldalra van rakva"): L3DOWN replaces a stretch of wall that runs along y with
# the floor on its +x side (drlg_l3.cpp: megatiles 8, 9, 7), so the exit is a hole in that wall and looks to +x. L3UP
# replaces a wall along x with the floor on +y, and its stairs climb through it.
func _caves_case() -> void:
	for theme: StringName in [&"caves", &"hive"]:
		var low := 0.2 if theme == &"caves" else 0.55   # the Hive's tubes run out over the floor
		var down := _rock_level(theme, "down")
		var dark := down.filter(func(q: Array) -> bool: return q[1] == "Dark")
		_check(dark.size() > 0 and dark.all(func(q: Array) -> bool: return q[0].x < 0.4 and q[0].z > 0.8 and q[0].z < 2.3), "%s down: the dark end lies in the trigger's row, deep in the wall" % theme)
		var solid := down.map(func(q: Array) -> Vector3: return q[0])
		for z in [0, 2, 3]:
			_check(_some(solid, Vector3(-1.0, 1.6, z), Vector3(0.95, 2.4, z + 1)), "%s down: the wall stands in row %d of the set" % [theme, z])
		_check(not _some(solid, Vector3(1.25, low, -2.0), Vector3(4.0, 3.0, 6.0)), "%s down: nothing stands on the floor before the wall" % theme)
		_check(not _some(solid, Vector3(0.0, 0.3, 1.35), Vector3(0.9, 1.1, 1.65)), "%s down: the way in is open" % theme)
		_check(_some(solid, Vector3(-1.5, 1.25, 1.2), Vector3(0.5, 2.2, 1.8)), "%s down: and has a roof" % theme)
		_check(_some(solid, Vector3(-1.0, -1.5, 1.2), Vector3(0.9, -0.25, 1.8)), "%s down: it leads down" % theme)
		if theme == &"caves":   # the original's doorway is about a cell and a half wide, with a post on its right only
			_check(not _some(solid, Vector3(0.0, 0.3, 1.0), Vector3(0.9, 1.1, 2.05)), "caves down: a wide doorway")
			var posts := down.filter(func(q: Array) -> bool: return q[1] == "Timber" and q[0].y < 1.0).map(func(q: Array) -> Vector3: return q[0])
			_check(not posts.is_empty() and posts.all(func(v: Vector3) -> bool: return v.z < 1.0), "caves down: one post, on the right")
		var up := _rock_level(theme, "up")
		solid = up.map(func(q: Array) -> Vector3: return q[0])
		for x in [0, 3]:
			_check(_some(solid, Vector3(x, 1.5, 1.6), Vector3(x + 1, 2.4, 2.9)), "%s up: the wall stands in column %d of the set" % [theme, x])
		_check(not _some(solid, Vector3(-3.0, low, 3.15), Vector3(7.0, 3.0, 8.0)), "%s up: nothing stands on the floor before the wall" % theme)
		_check(_some(solid, Vector3(0.6, 0.05, 1.3), Vector3(1.4, 0.7, 2.1)) and _some(solid, Vector3(0.6, 1.4, -0.7), Vector3(1.4, 2.1, 0.0)), "%s up: it climbs to the back, up to the rock's top" % theme)
		# the Caves' stairs lie open; the Hive's go under the mass behind a low mouth, with a net where they come out
		var open_from := Vector3(0.6, 0.9, 1.0) if theme == &"caves" else Vector3(0.6, 1.2, 1.45)
		_check(not _some(solid, open_from, Vector3(1.4, 3.0, 2.5)), "%s up: and lies open over the first steps" % theme)
		if theme == &"hive":
			var web := up.filter(func(q: Array) -> bool: return q[1] == "Web").map(func(q: Array) -> Vector3: return q[0])
			_check(not web.is_empty() and web.all(func(v: Vector3) -> bool: return v.y > 1.6 and v.z < 0.8), "hive up: the net lies on the mass, behind")
			_check(not web.any(func(v: Vector3) -> bool: return v.x < 0.45 and v.z < -0.55), "hive up: the net has no square corners")
			_check(_some(solid, Vector3(0.6, 0.9, 1.05), Vector3(1.4, 1.9, 1.40)), "hive up: the mass comes down over the climb")
	# the Dark Passage (a quest's level) is left through the same doorway, though its trigger leads back up (plan item 158)
	var mt := _grid(6)
	_place(mt, 7, 33, [[46], [47]])
	var back := Stairs.find_sets(mt, [{"x": 30, "y": 83, "msg": 2, "target_level": 0}], &"caves", 0)
	_check(back.size() == 1 and Stairs.design_of(back[0])[0] == &"caves_down" and Stairs.design_origin(back[0]) == Vector2i(30, 82), "caves: a way back laid with the doorway is one (%s)" % [back])
	_check(Vector2i(40, 41) in Stairs.opening_cells({"theme": &"caves", "kind": "down", "trigger": Vector2i(40, 41), "origin": Vector2i(40, 40), "cells": [Vector2i(40, 41)]}),
		"caves down: the floor is open under the steps")

# A level of solid rock with the set at (40, 40) and floor before it, built as the game builds it: [[point in the set's
# frame, the part's name]].
func _rock_level(theme: StringName, kind: String) -> Array:
	Kit.set_theme(theme)
	var cells: Array = []
	var solid := PackedByteArray()
	solid.resize(GRID * GRID)
	var trig := Vector2i(40, 40) + (((Stairs.DESIGNS[theme] as Dictionary)[kind] as Array)[1] as Vector2i)
	for y in GRID:
		for x in GRID:
			var open := Vector2i(x, y) == trig or (x > 40 and x < 50 and y > 30 and y < 50 if kind == "down" else y > 42 and y < 50 and x > 30 and x < 50)
			solid[y * GRID + x] = 0 if open else 1
			cells.append({"nw": &"", "ne": &"", "column": false, "floor": &"stone" if absi(x - 42) < 12 and absi(y - 42) < 12 else &"void"})
	var size := Vector2i(2, 4) if kind == "down" else Vector2i(4, 4)
	var own: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			own.append(Vector2i(40 + x, 40 + y))
	Stairs.mark(cells, [{"theme": theme, "kind": kind, "trigger": trig, "origin": Vector2i(40, 40), "size": size, "cells": own}])
	Terrain.mark(cells, solid, PackedInt32Array(), theme)
	_check(Builder.verify_walkability(cells, solid).is_empty(), "%s %s: rock and stairs block what the engine blocks" % [theme, kind])
	var root: Node3D = Builder.build(cells, solid, 5)["root"]
	var out := []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xf := mi.transform
		var n := mi.get_parent() as Node3D
		while n != null and n != root:
			xf = n.transform * xf
			n = n.get_parent() as Node3D
		for q in Stairs.surface_points(mi.mesh, 0.2):
			var at: Vector3 = xf * q - Vector3(40, 0, 40)
			if absf(at.x - 2.0) < 6.0 and absf(at.z - 2.0) < 6.0:
				out.append([at, String(mi.name)])
	root.free()
	return out

# Item 92 (the owner, 2026-12-22: "az összes térképen az összes lépcsőt nézd már át"): the shapes below are read off the
# original with the level's cells laid over it. All in the set's frame, x along world x, z along world z.
func _piece(theme: StringName, kind: String) -> Node3D:
	Kit.set_theme(theme)
	var tl: Vector2i = ((Stairs.DESIGNS[theme] as Dictionary)[kind] as Array)[1]
	return Stairs.build({"theme": theme, "kind": kind, "trigger": Vector2i(40, 40) + tl, "origin": Vector2i(40, 40), "size": Vector2i(6, 6), "cells": []}, 7)

func _some(pts: Array, lo: Vector3, hi: Vector3) -> bool:
	return pts.any(func(p: Vector3) -> bool: return p.x >= lo.x and p.y >= lo.y and p.z >= lo.z and p.x <= hi.x and p.y <= hi.y and p.z <= hi.z)

func _wells_case() -> void:
	# STAIRSDOWN: walls on the left, at the back and on the right, open at the front (+z); the steps go down to the back
	for q in [[&"cathedral", 2.45, 4.5, 0.45, 1.6], [&"crypt", 2.1, 4.3, -2.25, 1.6]]:
		var tag := "%s down" % q[0]
		var root := _piece(q[0], "down")
		var all := _part_points(root, "")
		_check(_some(all, Vector3(q[1] - 0.4, 1.0, 1.0), Vector3(q[1] + 0.4, q[4], 2.0)), tag + ": a wall on the left")
		_check(_some(all, Vector3(q[2] - 0.4, 1.0, 1.0), Vector3(q[2] + 0.4, q[4], 2.0)), tag + ": a wall on the right")
		_check(_some(all, Vector3(3.0, 1.0, q[3] - 0.4), Vector3(3.6, 2.6, q[3] + 0.4)), tag + ": a wall at the back")
		_check(not _some(all, Vector3(2.9, 0.1, 1.0), Vector3(3.8, 3.0, 4.5)), tag + ": open at the front and above the steps")
		var steps := _part_points(root, "Steps")
		_check(_some(steps, Vector3(2.8, -0.35, 2.2), Vector3(3.9, 0.02, 2.7)), tag + ": the first step at the front")
		_check(not _some(steps, Vector3(2.8, -0.9, q[3]), Vector3(3.9, 0.1, q[3] + 0.7)) and _some(steps, Vector3(2.8, -2.2, q[3]), Vector3(3.9, -0.9, q[3] + 1.2)), tag + ": the steps go down to the back")
		root.free()

func _flights_case() -> void:
	# STAIRSUP: a gap in a wall along x at z = 2; between two side walls the steps climb to the back, a fan of round steps
	# at the foot; the wall goes on at both sides
	for q in [[&"cathedral", 0.1], [&"crypt", -1.9]]:
		var tag := "%s up" % q[0]
		var root := _piece(q[0], "up")
		var all := _part_points(root, "")
		for x in [0, 1, 4, 5]:
			_check(_some(all, Vector3(x + 0.2, 2.0, 1.9), Vector3(x + 0.8, 2.6, 2.7)), tag + ": the wall stands in column %d" % x)
		_check(_some(all, Vector3(1.6, 2.0, 0.6), Vector3(2.4, 2.6, 1.4)) and _some(all, Vector3(3.8, 2.0, 0.6), Vector3(4.7, 2.6, 1.4)), tag + ": side walls along the steps")
		_check(not all.any(func(p: Vector3) -> bool: return p.z > 2.75 and p.y > 0.62 and p.x > 2.0 and p.x < 4.3), tag + ": nothing stands before the steps")
		var steps := _part_points(root, "Steps")
		var top := 0.0
		for p: Vector3 in steps:
			if p.z < q[1] + 0.9:
				top = maxf(top, p.y)
		_check(top > 1.9 and top < 2.45, tag + ": the steps climb to the back, up to the wall's top (%.2f)" % top)
		_check(_some(steps, Vector3(2.6, 0.02, 3.8), Vector3(3.6, 0.2, 4.4)), tag + ": the fan reaches into the room")
		_check(_darkest(root.get_node("Steps") as MeshInstance3D) < 0.6, tag + ": the risers are darker than the treads")
		if q[0] == &"cathedral":   # the original's flight ends on a landing as high as the wall's top
			_check(_some(steps, Vector3(2.4, 2.25, 0.35), Vector3(3.8, 2.5, 0.95)), tag + ": a landing at the top")
			_check(not _some(steps, Vector3(2.4, 2.0, 1.3), Vector3(3.8, 2.5, 2.3)), tag + ": and the steps before it")
		_check(root.find_child("Dark*", true, false) == null, tag + ": no black doors")
		root.free()

# The lowest tone (UV.y of the dressed stone) in a mesh.
func _darkest(mi: MeshInstance3D) -> float:
	var low := 9.0
	for v: Vector2 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
		if v.x >= 100.0:
			low = minf(low, v.y)
	return low

func _towers_case() -> void:
	# DSTAIRS: a round tower with a wider foot; a hole beside it (from +x to -z) with steps that go down round it.
	# USTAIRS: broad solid steps climb round the tower from the trigger's side (+z) by -x to the back.
	var down := _piece(&"catacombs", "down")
	var all := _part_points(down, "")
	var at := func(p: Vector3, c: Vector2) -> Vector2: return Vector2(p.x, p.z) - c
	var c1 := Vector2(2.5, 2.5)
	_check(not all.any(func(p: Vector3) -> bool: return p.y > 0.05 and (at.call(p, c1) as Vector2).length() > 0.85), "catacombs down: nothing but the tower stands on the floor")
	_check(all.any(func(p: Vector3) -> bool: return p.y > 2.1 and p.y < 2.6), "catacombs down: the tower is as tall as a wall")
	var steps := _part_points(down, "Steps")
	_check(steps.size() > 0 and steps.all(func(p: Vector3) -> bool:
		var d: Vector2 = at.call(p, c1)
		return p.y < 0.03 and d.y < 0.75), "catacombs down: the steps lie in the hole right of the tower and behind it")
	var low := steps.filter(func(p: Vector3) -> bool: return (at.call(p, c1) as Vector2).y < -1.0 and (at.call(p, c1) as Vector2).x < 0.4)
	_check(low.size() > 0 and low.all(func(p: Vector3) -> bool: return p.y < -0.6), "catacombs down: deepest behind the tower")
	down.free()
	var up := _piece(&"catacombs", "up")
	steps = _part_points(up, "Steps")
	var c2 := Vector2(2.5, 0.5)
	_check(steps.size() > 0 and not steps.any(func(p: Vector3) -> bool: return (at.call(p, c2) as Vector2).x > 0.5), "catacombs up: no steps on the tower's right")
	_check(steps.any(func(p: Vector3) -> bool: return p.y < 0.35 and (at.call(p, c2) as Vector2).y > 1.0), "catacombs up: the steps begin at the trigger")
	_check(steps.any(func(p: Vector3) -> bool: return p.y > 1.8 and (at.call(p, c2) as Vector2).y < -0.4), "catacombs up: and end high behind the tower")
	_check(_part_points(up, "Tower").all(func(p: Vector3) -> bool: return (at.call(p, c2) as Vector2).length() < 0.85), "catacombs up: no posts round the steps")
	up.free()

# The decoded walls inside a set end in a round column (piece_structure's cap). mark() clears those walls; the column on
# the set's border has to go with them (item 92: a thin column beside the Catacombs' hole).
func _caps_case() -> void:
	var lc: Array = []
	for i in GRID * GRID:
		lc.append({"nw": &"", "ne": &"", "column": false, "floor": &"stone"})
	var set_cells: Array[Vector2i] = []
	for y in 4:
		for x in 4:
			set_cells.append(Vector2i(40 + x, 40 + y))
	(lc[42 * GRID + 43] as Dictionary)["ne"] = &"wall"
	(lc[42 * GRID + 44] as Dictionary)["cap"] = true    # the end of that wall
	(lc[44 * GRID + 40] as Dictionary).merge({"cap": true, "nw": &"wall"}, true)   # a wall that begins at the border
	var shared := {"nw": &"", "ne": &"", "column": false, "floor": &"stone"}
	shared.make_read_only()
	lc[41 * GRID + 44] = shared   # the Cathedral's reader hands out one read-only cell for every plain floor
	Stairs.mark(lc, [{"theme": &"catacombs", "kind": "down", "trigger": Vector2i(42, 43), "origin": Vector2i(40, 40), "size": Vector2i(4, 4), "cells": set_cells}])
	_check(not bool((lc[42 * GRID + 44] as Dictionary).get("cap", false)), "mark: no column is left where a cleared wall ended")
	_check(bool((lc[44 * GRID + 40] as Dictionary).get("cap", false)), "mark: a wall that begins at the set keeps its column")
	_check((lc[40 * GRID + 40] as Dictionary).has("stair_set"), "mark: the set is written beside shared read-only cells")

# Surface points of every part whose name begins with `part`, in the set's frame.
func _part_points(root: Node3D, part: String) -> Array:
	var out := []
	for mi: MeshInstance3D in root.find_children(part + "*", "MeshInstance3D", true, false):
		var xf := mi.transform
		var n := mi.get_parent() as Node3D
		while n != null and n != root:
			xf = n.transform * xf
			n = n.get_parent() as Node3D
		for p in Stairs.surface_points(mi.mesh):
			out.append(xf * p)
	return out

func _initialize() -> void:
	_caves_case()
	_gate_case()
	_wells_case()
	_flights_case()
	_towers_case()
	_caps_case()
	_hell_bones_case()
	# Hell (drlg_l4.cpp): L4USTAIRS rows 1..3, L4DSTAIRS rows 1..3 / cols 1..3
	_case(&"hell", "up", [[36, 38, 35, 0], [37, 34, 33, 32], [0, 0, 31, 0]], 10, 8, Vector2i(8, 6))
	_case(&"hell", "down", [[0, 45, 41], [44, 43, 40], [46, 42, 39]], 20, 22, Vector2i(6, 6))
	# the L13 town warp (msg 6, WM_DIABTWARPUP) draws the up design: the engine places it from its own miniset, L4TWARP
	# (the L4USTAIRS layout with ids 129..136), so the case uses those ids, not L4USTAIRS' (final review of item 86)
	_case(&"hell", "up", [[134, 136, 133, 0], [135, 132, 131, 130], [0, 0, 129, 0]], 10, 8, Vector2i(8, 6), 6)
	# Cathedral (drlg_l1.cpp): STAIRSUP, STAIRSDOWN
	_case(&"cathedral", "up", [[0, 66, 6, 0], [63, 64, 65, 0], [0, 67, 68, 0]], 5, 5, Vector2i(6, 6))
	_case(&"cathedral", "down", [[62, 57, 58], [61, 59, 60]], 12, 30, Vector2i(6, 4))
	# Caves (drlg_l3.cpp): L3UP, L3DOWN
	_case(&"caves", "up", [[51, 50], [48, 49]], 3, 3, Vector2i(4, 4))
	_case(&"caves", "up", [[156, 155], [153, 154]], 3, 3, Vector2i(4, 4), 6)   # to Town: FixL3Warp's own four megatiles
	_case(&"caves", "down", [[47], [46]], 30, 6, Vector2i(2, 4))
	_check(Stairs.trigger_kind({"msg": 6, "target_level": 0}, 13) == "up", "the town warp (msg 6) goes up")
	_check(Stairs.trigger_kind({"msg": 0, "target_level": 0}, 13) == "down", "msg 0 goes down although target_level is 0")
	_check(Stairs.trigger_kind({"target_level": 14}, 13) == "down", "without msg the target level decides")
	# Catacombs (drlg_l2.cpp USTAIRS / DSTAIRS), Crypt (crypt.cpp L5STAIRSUPHF / L5STAIRSDOWN), Hive (drlg_l3.cpp L6UP / L6DOWN)
	_case(&"catacombs", "up", [[72, 77], [76, 0]], 8, 9, Vector2i(4, 4))
	_case(&"catacombs", "down", [[48, 71], [50, 78]], 25, 9, Vector2i(4, 4))
	_case(&"crypt", "up", [[0, 54, 23, 0], [0, 53, 18, 0], [55, 56, 57, 0], [58, 59, 60, 0]], 4, 20, Vector2i(6, 8), -1, 2)
	_case(&"crypt", "down", [[0, 0, 52], [0, 48, 51], [0, 47, 50], [45, 46, 49]], 30, 30, Vector2i(6, 8), -1, 4)
	_case(&"hive", "up", [[20, 19], [17, 18]], 15, 15, Vector2i(4, 4))
	_case(&"hive", "down", [[16], [15]], 33, 3, Vector2i(2, 4))
	# no stairs megatile near the trigger: no set (the level keeps its per-cell fallback)
	var none := Stairs.find_sets(_grid(6), [{"x": 40, "y": 40, "target_level": 14}], &"hell", 13)
	_check(none.is_empty(), "a trigger without stairs megatiles makes no set")
	_check(Stairs.find_sets(_grid(6), [{"x": 40, "y": 40, "target_level": 14}], &"town", 0).is_empty(), "a theme without a table makes no set")
	print("ALL PASS" if not _failed else "SOME FAILED")
	quit(1 if _failed else 0)
