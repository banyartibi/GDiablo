class_name RemakeStairsKit
extends RefCounted

# Remake stairs between levels (plan item 83, owner 2026-12-16: "the stairs are iconic, each theme's must resemble the
# original's"). Until now the Remake drew each stairs cell as its own little six-step flight, so a stairs set read as a
# knot of cell-sized steps among the walls that piece_structure made of the set's solid pieces.
#
# Now one code-drawn set piece per stairs, built over the whole footprint the engine gave it:
# - Footprint: the engine places every stairs as a miniset of megatiles (drlg_l1.cpp STAIRSUP/STAIRSDOWN, drlg_l2.cpp
#   USTAIRS/DSTAIRS/WARPSTAIRS, drlg_l3.cpp L3UP/L3DOWN/L3HOLDWARP/L6*, drlg_l4.cpp L4USTAIRS/L4DSTAIRS/L4TWARP,
#   crypt.cpp L5STAIRS*). The megatile ids below are those minisets' replace ids (numbers from the engine's source, no
#   art: Rule #12). footprint() floods from the trigger's megatile over the set's ids, so the set piece covers exactly
#   the engine's stairs, wherever the generator put them.
# - Orientation: minisets are never rotated, so each theme's stairs always face the same way and the footprint's
#   bounding box fixes the layout; the trigger cell (get_level_triggers) is where the flight ends.
# - Walkability stays with the engine (Rule #8): the footprint cells become stairs floors, which the walkability gate
#   treats as neutral, and the set piece draws nothing on a cell the engine lets the hero walk on that sits higher than
#   the treads around it.
#
# Every builder returns a detached Node3D whose origin is the footprint's north corner (world (x0, 0, y0)), x along
# world +x and z along world +z, 1 unit = 1 cell. The same input always gives the same mesh.

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")
const Terrain = preload("res://scripts/remake/dungeon/caves_terrain.gd")

const GRID := 112
const MEGA := 40
const ORIGIN := 16          # the 40 x 40 megatile block starts at cell (16, 16)
const MAX_BLOCKS := 12      # a stairs miniset has at most 8 megatiles; a flood past this is not a stairs

# theme -> {"up": ids, "down": ids}: the minisets' replace megatile ids. Generic room ids the minisets also write
# (plain floor 6 and wall 23 in the Cathedral / Crypt up stairs, wall 18 in the Crypt) are left out.
const STAIR_MEGATILES := {
	&"cathedral": {"up": [63, 64, 65, 66, 67, 68], "down": [57, 58, 59, 60, 61, 62]},
	&"catacombs": {"up": [72, 76, 77, 158, 159, 160], "down": [48, 50, 71, 78]},
	&"caves": {"up": [48, 49, 50, 51, 125, 153, 154, 155, 156], "down": [46, 47]},   # 153..156: up to Town (FixL3Warp)
	&"hell": {"up": [31, 32, 33, 34, 35, 36, 37, 38, 129, 130, 131, 132, 133, 134, 135, 136], "down": [39, 40, 41, 42, 43, 44, 45, 46]},
	&"hive": {"up": [17, 18, 19, 20, 21, 22, 23, 24], "down": [15, 16]},
	&"crypt": {"up": [53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68], "down": [45, 46, 47, 48, 49, 50, 51, 52]},
}

# The gate from level 15 to 16 (drlg_l4.cpp): 3 x 3 megatiles, first id of the shut (L4PENTA) and the open one (L4PENTA2).
const HELL_GATE := {"gate": 98, "gate_open": 107}
const HELL_GATE_ORDER := [[0, 2, 5], [1, 4, 7], [3, 6, 8]]

static func megatile_of(cell: Vector2i) -> Vector2i:
	return Vector2i((cell.x - ORIGIN) >> 1, (cell.y - ORIGIN) >> 1)

static func _block_ok(megatiles: PackedInt32Array, b: Vector2i, ids: Array) -> bool:
	return b.x >= 0 and b.y >= 0 and b.x < MEGA and b.y < MEGA and megatiles.size() >= MEGA * MEGA and megatiles[b.y * MEGA + b.x] in ids

# The cells of the stairs whose trigger is `trigger`: the 4-connected megatiles of the theme's set for `kind`
# ("up" / "down") from the trigger's own megatile (or a neighbour of it, if the trigger's megatile decoded as another
# id), two by two cells each, sorted by row then column. Empty when the theme has no table or nothing matches.
static func footprint(megatiles: PackedInt32Array, trigger: Vector2i, theme: StringName, kind: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not STAIR_MEGATILES.has(theme):
		return out
	var ids: Array = (STAIR_MEGATILES[theme] as Dictionary).get(kind, [])
	var start := megatile_of(trigger)
	if not _block_ok(megatiles, start, ids):
		var found := false
		for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			if _block_ok(megatiles, start + d, ids):
				start += d
				found = true
				break
		if not found:
			return out
	var seen := {start: true}
	var todo: Array[Vector2i] = [start]
	var blocks: Array[Vector2i] = []
	while not todo.is_empty() and blocks.size() <= MAX_BLOCKS:
		var b: Vector2i = todo.pop_front()
		blocks.append(b)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = b + d
			if not seen.has(n) and _block_ok(megatiles, n, ids):
				seen[n] = true
				todo.append(n)
	if blocks.size() > MAX_BLOCKS:
		return out
	for b in blocks:
		for dy in 2:
			for dx in 2:
				out.append(Vector2i(ORIGIN + 2 * b.x + dx, ORIGIN + 2 * b.y + dy))
	out.sort_custom(func(a: Vector2i, c: Vector2i) -> bool: return a.y < c.y or (a.y == c.y and a.x < c.x))
	return out

# "down" or "up" for a get_level_triggers() entry. Its msg is the engine's interface_mode (interfac.h): 0
# WM_DIABNEXTLVL goes down; WM_DIABPREVLVL (1) and the town warp WM_DIABTWARPUP (6) go up. The bridge's
# target_level is 0 for every stairs trigger, so it decides only where no msg is given.
const WM_DIABNEXTLVL := 0
static func trigger_kind(t: Dictionary, current_level: int) -> String:
	if t.has("msg"):
		return "down" if int(t["msg"]) == WM_DIABNEXTLVL else "up"
	return "down" if int(t.get("target_level", 0)) > current_level else "up"

# The stairs of a level: one entry per trigger whose footprint was found, {"kind", "trigger", "cells", "origin",
# "size"}. triggers: get_level_triggers() dicts (trigger_kind() says up or down).
static func find_sets(megatiles: PackedInt32Array, triggers: Array, theme: StringName, current_level: int) -> Array:
	var sets: Array = []
	var taken := {}
	for t: Dictionary in triggers + _untriggered(megatiles, theme):
		var c := Vector2i(int(t.get("x", -1)), int(t.get("y", -1)))
		if c.x < 0 or c.y < 0 or c.x >= GRID or c.y >= GRID:
			continue
		var kind := trigger_kind(t, current_level)
		var cells := footprint(megatiles, c, theme, kind)
		if cells.is_empty() or taken.has(cells[0]):
			continue
		taken[cells[0]] = true
		var lo := cells[0]
		var hi := cells[0]
		for p in cells:
			lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
			hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
		sets.append({"kind": kind, "trigger": c, "cells": cells, "origin": lo, "size": hi - lo + Vector2i.ONE, "theme": theme})
	if theme == &"hell":
		sets.append_array(_find_gates(megatiles))
	return sets

# Stairs the engine lists no trigger for (plan item 118): the way into the Chamber of Bone is a quest's (quests.cpp), not one of the
# level's. The megatile with the stairs' column says where they are, its second row's first cell is where the trigger would be.
const COLUMN_MEGATILES := {&"catacombs": {77: "up", 160: "up", 78: "down"}}
static func _untriggered(megatiles: PackedInt32Array, theme: StringName) -> Array:
	var out: Array = []
	var ids: Dictionary = COLUMN_MEGATILES.get(theme, {})
	if ids.is_empty():
		return out
	for i in mini(megatiles.size(), MEGA * MEGA):
		if ids.has(megatiles[i]):
			out.append({"x": ORIGIN + 2 * (i % MEGA), "y": ORIGIN + 2 * (i / MEGA) + 1, "msg": WM_DIABNEXTLVL if ids[megatiles[i]] == "down" else WM_DIABNEXTLVL + 1})
	return out

# Hell's gate, by its megatiles: it has a trigger only when it is open.
static func _find_gates(megatiles: PackedInt32Array) -> Array:
	var out: Array = []
	if megatiles.size() < MEGA * MEGA:
		return out
	for kind: String in HELL_GATE:
		var first: int = HELL_GATE[kind]
		var at := megatiles.find(first)
		if at < 0 or at % MEGA > MEGA - 3 or at / MEGA > MEGA - 3:
			continue
		var whole := true
		var cells: Array[Vector2i] = []
		var o := Vector2i(ORIGIN + 2 * (at % MEGA), ORIGIN + 2 * (at / MEGA))
		for y in 6:
			for x in 6:
				whole = whole and megatiles[at + (y >> 1) * MEGA + (x >> 1)] == first + int(HELL_GATE_ORDER[y >> 1][x >> 1])
				cells.append(o + Vector2i(x, y))
		if whole:
			out.append({"kind": kind, "trigger": o, "cells": cells, "origin": o, "size": Vector2i(6, 6), "theme": &"hell"})
	return out

# Writes the sets into the level's cells (RemakeCathedralLevelBuilder's per-cell dictionaries): every footprint cell
# becomes a stairs floor with no walls, columns or spirals ("stair_part"; the level builder draws nothing of its own
# there but the floor where "stair_floor" is set), and the set's first cell carries the set itself ("stair_set") for
# the builder to hand to build(). Every footprint cell keeps the level's floor under the set piece unless the design
# opens it (a well, a pit).
static func mark(cells: Array, sets: Array) -> void:
	for s0: Dictionary in sets:
		print("[Remake] stairs: %s %s trigger=%s footprint=%s+%s design=%s at %s" % [String(s0.get("theme", &"")), s0["kind"], str(s0["trigger"]),
			str(s0["origin"]), str(s0["size"]), String(design_of(s0)[0]), str(design_origin(s0))])
	for s: Dictionary in sets:
		var floor_kind: StringName = &"stairs_down" if s["kind"] == "down" else &"stairs_up"
		var covered := covered_cells(s)
		for p: Vector2i in s["cells"]:
			var i := p.y * GRID + p.x
			if i < 0 or i >= cells.size():
				continue
			cells[i] = {"nw": &"", "ne": &"", "column": false, "floor": floor_kind, "stair_part": true,
				"stair_floor": not covered.has(p)}
		_drop_loose_caps(cells, s["cells"])
		var first: Vector2i = (s["cells"] as Array)[0]
		(cells[first.y * GRID + first.x] as Dictionary)["stair_set"] = s
		var cuts := rock_cuts(s)
		if not cuts.is_empty():
			(cells[first.y * GRID + first.x] as Dictionary)["rock_cuts"] = cuts
			if s["kind"] == "down":   # the hole goes on under the rock behind the trigger's cell
				var t: Vector2i = s["trigger"]
				if t.x > 0:
					(cells[t.y * GRID + t.x - 1] as Dictionary)["floor"] = &"void"

# A round column at the end of a wall that mark() has just cleared: on the set's border, with no wall left at its corner.
static func _drop_loose_caps(cells: Array, set_cells: Array) -> void:
	var edge := func(x: int, y: int, key: String) -> bool:
		return x >= 0 and y >= 0 and x < GRID and y < GRID and (cells[y * GRID + x] as Dictionary).get(key, &"") != &""
	for p: Vector2i in set_cells:
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var c: Vector2i = p + d
			if c.x >= GRID or c.y >= GRID or edge.call(c.x, c.y, "nw") or edge.call(c.x, c.y, "ne") or edge.call(c.x, c.y - 1, "nw") or edge.call(c.x - 1, c.y, "ne"):
				continue
			var cell: Dictionary = cells[c.y * GRID + c.x]
			if bool(cell.get("cap", false)):   # never touch another cell: the Cathedral's plain ones are shared and read-only
				cell["cap"] = false

# Footprint cells whose floor the set piece replaces (the opening of a well or pit), per theme and kind.
static func covered_cells(s: Dictionary) -> Dictionary:
	var out := {}
	for p: Vector2i in opening_cells(s):
		out[p] = true
	return out

# ---------------------------------------------------------------------------------------------------------
# Layout. Each design is drawn in its miniset's own frame: local (0, 0) is the north corner of the miniset's first
# stairs megatile row and column (the footprint's bounding box), and the trigger sits at a fixed cell in it, read
# off the engine's .til for the miniset (the trigger piece of trigs.cpp). The set is placed by its trigger, so a
# megatile that decoded as another id cannot shift the drawing. (DESIGNS below holds those trigger cells.)

# theme -> kind -> [design, the trigger's cell in the design's frame]. The Crypt's minisets copy the Cathedral's
# (crypt.cpp L5STAIRS*) and the Hive's copy the Caves' (drlg_l3.cpp L6UP / L6DOWN), each with its own look.
const DESIGNS := {
	&"hell": {"up": [&"hell_up", Vector2i(5, 4)], "down": [&"hell_down", Vector2i(4, 3)],
		"gate": [&"hell_gate", Vector2i.ZERO], "gate_open": [&"hell_gate_open", Vector2i.ZERO]},
	&"cathedral": {"up": [&"cathedral_up", Vector2i(2, 2)], "down": [&"cathedral_down", Vector2i(3, 2)]},
	&"crypt": {"up": [&"crypt_up", Vector2i(2, 2)], "down": [&"crypt_down", Vector2i(3, 2)]},
	&"catacombs": {"up": [&"catacombs_up", Vector2i(2, 1)], "down": [&"catacombs_down", Vector2i(2, 3)]},
	&"caves": {"up": [&"caves_up", Vector2i(1, 2)], "down": [&"caves_down", Vector2i(0, 1)]},
	&"hive": {"up": [&"hive_up", Vector2i(1, 2)], "down": [&"hive_down", Vector2i(0, 1)]},
}

# Every cell of the sets as `stairs` of RemakePieceStructure.cell_structure(): no wall is read out of the stairs' own pieces,
# so a wall or a lone spike beside them is judged without them.
static func floor_kinds(sets: Array) -> Dictionary:
	var out := {}
	for s: Dictionary in sets:
		for p: Vector2i in s["cells"]:
			out[p] = &"stairs_down" if s["kind"] == "down" else &"stairs_up"
	return out

static func has_design(theme: StringName) -> bool:
	return DESIGNS.has(theme)

static func design_of(s: Dictionary) -> Array:
	var th: StringName = s.get("theme", &"")
	if DESIGNS.has(th) and (DESIGNS[th] as Dictionary).has(s.get("kind", "")):
		return (DESIGNS[th] as Dictionary)[s["kind"]]
	return [&"", Vector2i.ZERO]

# The design frame's (0, 0) in level cells: the trigger minus its cell in the frame.
static func design_origin(s: Dictionary) -> Vector2i:
	var d := design_of(s)
	if d[0] == &"":
		return s["origin"]
	return (s["trigger"] as Vector2i) - (d[1] as Vector2i)

# Footprint cells whose floor the set piece replaces with its own hole (a well, a pit), in level cells.
static func opening_cells(s: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var local: Array = []
	match design_of(s)[0]:
		&"hell_down":
			for z in range(1, 5):
				for x in range(0, 5):
					for q in [Vector2(0.05, 0.05), Vector2(0.95, 0.05), Vector2(0.05, 0.95), Vector2(0.95, 0.95), Vector2(0.5, 0.5)]:
						if in_hell_pit(Vector2(x, z) + q) and not Vector2i(x, z) in local:
							local.append(Vector2i(x, z))
		&"cathedral_down", &"crypt_down":
			var long: bool = design_of(s)[0] == &"crypt_down"
			for z in range(-2 if long else 0, 3):
				for x in range(2, 4 if long else 5):
					local.append(Vector2i(x, z))
		&"catacombs_down":
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					local.append(Vector2i(2 + dx, 2 + dy))
		&"caves_down", &"hive_down":
			local = [Vector2i(0, 1)]
	var o := design_origin(s)
	var cells := {}
	for p: Vector2i in s["cells"]:
		cells[p] = true
	for l: Vector2i in local:
		if cells.has(o + l):
			out.append(o + l)
	return out

# ---------------------------------------------------------------------------------------------------------
# Build

static func build(s: Dictionary, seed: int) -> Node3D:
	var th: StringName = s.get("theme", &"")
	var kind: String = s.get("kind", "")
	var root: Node3D
	match design_of(s)[0]:
		&"hell_up": root = _hell_up(seed, s)
		&"hell_down": root = _hell_down(seed, s)
		&"hell_gate": root = _hell_gate(seed, false)
		&"hell_gate_open": root = _hell_gate(seed, true)
		&"cathedral_up": root = _cathedral_up(seed, false)
		&"crypt_up": root = _cathedral_up(seed, true)
		&"cathedral_down": root = _cathedral_down(seed)
		&"crypt_down": root = _crypt_down(seed)
		&"catacombs_up": root = _catacombs(seed, true)
		&"catacombs_down": root = _catacombs(seed, false)
		&"caves_up": root = _caves_up(seed)
		&"caves_down": root = _caves_down(seed)
		&"hive_up": root = _hive_up(seed)
		&"hive_down": root = _hive_down(seed)
		_: root = _generic(s, seed)
	root.name = "Stairs_%s_%s" % [String(th), kind]
	var o := design_origin(s)
	root.position = Vector3(o.x, 0.0, o.y)
	return root

static func _rng(seed: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(seed, salt))
	return rng

# The dark end of a way out: black whatever light falls on it. Lit, it was a grey board (owner 2026-12-22: "egy ajtó").
static func _dark() -> Material:
	return Kit.cached("stairs_dark", func() -> Material:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color.BLACK
		m.disable_fog = true
		return m)

static func _glow(root: Node3D, pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.name = "StairsGlow"
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.position = pos
	root.add_child(l)

# The stone of the faces drawn next, in any theme (Kit._dress is the Cathedral's): how much of the joints shows, and the
# tone. _tone() without arguments ends it.
static func _tone(joints := -1.0, tone := 1.0) -> void:
	RemakeMeshKit.flat_uv = Vector2(100.0 + joints, tone) if joints >= 0.0 else Vector2.INF

# A straight flight along `dir` (a unit vector in xz) from `start` (the bottom step's outer edge middle): n steps of
# `run` deep and `rise` high (negative: going down), `width` wide; every step a solid block down to `floor_y`.
# `shade`: a dark strip under every nosing, as the original draws its way up; without it the steps run into one another.
const RISER := Vector2(100.0, 0.42)
static func _flight(st: SurfaceTool, start: Vector3, dir: Vector3, n: int, run: float, rise: float, width: float, floor_y: float, rng: RandomNumberGenerator, shade := false) -> void:
	var side := Vector3(-dir.z, 0.0, dir.x)
	for k in n:
		var top := start.y + float(k + 1) * rise
		var bottom := minf(floor_y, top - 0.1) if rise < 0.0 else floor_y
		var c := start + dir * (run * (float(k) + 0.5))
		var w := width - rng.randf_range(0.0, 0.04)
		var size := Vector3(absf(dir.x) * run + absf(side.x) * w, top - bottom, absf(dir.z) * run + absf(side.z) * w)
		RemakeMeshKit.add_bevel_box(st, Vector3(c.x, (top + bottom) * 0.5 + rng.randf_range(-0.012, 0.0), c.z), size + Vector3(0.004, 0.0, 0.004), 0.018)
		if shade:
			var kept := RemakeMeshKit.flat_uv
			RemakeMeshKit.flat_uv = RISER
			var f := start + dir * (run * float(k) - 0.008)
			var a := f - side * (width * 0.5 - 0.02)
			var b := f + side * (width * 0.5 - 0.02)
			RemakeMeshKit.add_polygon(st, PackedVector3Array([Vector3(a.x, top - rise, a.z), Vector3(b.x, top - rise, b.z), Vector3(b.x, top - 0.05, b.z), Vector3(a.x, top - 0.05, a.z)]), -dir)
			RemakeMeshKit.flat_uv = kept

# A bone: a tapered tube through the points, knobbed at both ends.
static func _bone_chain(st: SurfaceTool, pts: PackedVector3Array, r0: float, r1: float) -> void:
	var n := pts.size() - 1
	for i in n:
		var a := pts[i]
		var b := pts[i + 1]
		var t0 := float(i) / float(n)
		var t1 := float(i + 1) / float(n)
		Kit._tube(st, a, b - a, a.distance_to(b) + 0.02, lerpf(r0, r1, t0), lerpf(r0, r1, t1))

# A flat dark polygon just above the floor (the shadow of a hole, the mouth of a well).
static func _dark_poly(st: SurfaceTool, pts: PackedVector2Array, y: float) -> void:
	var v := PackedVector3Array()
	for p in pts:
		v.append(Vector3(p.x, y, p.y))
	RemakeMeshKit.add_polygon(st, v, Vector3.UP)

static func _ellipse(c: Vector2, axis: Vector2, a: float, b: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var perp := Vector2(-axis.y, axis.x)
	for i in n:
		var t := TAU * float(i) / float(n)
		out.append(c + axis * (cos(t) * a) + perp * (sin(t) * b))
	return out

# A pit: its rim polygon (convex, either winding) as walls going down to `depth`, facing into the pit, and a black
# bottom.
static func _pit(walls: SurfaceTool, dark: SurfaceTool, rim: PackedVector2Array, depth: float) -> void:
	var n := rim.size()
	var cen := Vector2.ZERO
	for p in rim:
		cen += p / float(n)
	for i in n:
		var a := rim[i]
		var b := rim[(i + 1) % n]
		var e := b - a
		var nrm := Vector3(e.y, 0.0, -e.x).normalized()
		if Vector2(nrm.x, nrm.z).dot(cen - (a + b) * 0.5) < 0.0:
			nrm = -nrm
		RemakeMeshKit.add_polygon(walls, PackedVector3Array([Vector3(a.x, 0.0, a.y), Vector3(a.x, depth, a.y),
			Vector3(b.x, depth, b.y), Vector3(b.x, 0.0, b.y)]), nrm)
	_dark_poly(dark, rim, depth)

# ---- Hell ----------------------------------------------------------------------------------------------------
# Both stairs bone by bone after the original (item 92; before that item 86). Its picture is one fixed view, so every bone's
# points were set with the level's cells laid over the picture; the pictures stay local (Rule #12). A bone: its kind, its
# points in the design's frame, its radius at the start, the middle and the end.
#
# Up (L4USTAIRS): an open hull of bone. The keel rises from the ground by the trigger to the back, where it ends in a horn;
# ribs leave it on both sides and curl up; above them a beam in the shape of a horseshoe, open to the front, with a horn up and a
# horn down at both ends.
const HELL_KEEL := [Vector3(4.84, -0.03, 4.42), Vector3(4.82, 0.28, 3.62), Vector3(4.78, 0.62, 2.85), Vector3(4.78, 1.05, 2.0), Vector3(4.80, 1.55, 1.30),
	Vector3(4.86, 2.15, 0.80), Vector3(4.90, 2.70, 0.42)]
const HELL_BEAM := [Vector3(2.62, 1.42, 3.20), Vector3(2.72, 1.42, 2.30), Vector3(2.95, 1.45, 1.30), Vector3(3.45, 1.47, 0.55), Vector3(4.25, 1.47, 0.18),
	Vector3(5.05, 1.45, 0.42), Vector3(5.50, 1.42, 1.15), Vector3(5.68, 1.42, 2.10), Vector3(5.74, 1.42, 3.10)]
# along the keel: z, height there, the left tip's x and height, thickness
const HELL_RIBS := [[3.50, 0.33, 3.20, 1.12, 0.19], [3.00, 0.55, 3.10, 0.98, 0.195], [2.45, 0.80, 3.00, 0.92, 0.205], [1.95, 1.08, 3.15, 1.00, 0.205],
	[1.50, 1.35, 3.30, 1.10, 0.20], [1.15, 1.62, 3.70, 1.40, 0.17]]
# Down (L4DSTAIRS): seven ribs arch over a pit, from one side of a ring of bone to the other; the open end, by the trigger, has teeth.
const HELL_RING := [Vector2(4.62, 3.00), Vector2(4.45, 4.00), Vector2(3.75, 4.72), Vector2(2.75, 4.86), Vector2(1.55, 4.62), Vector2(0.55, 4.10), Vector2(0.18, 3.20),
	Vector2(0.75, 2.10), Vector2(1.90, 1.62), Vector2(3.10, 1.45), Vector2(4.10, 1.85)]
# x, the near and the far foot's z, height, thickness at the foot
const HELL_ARCHES := [[3.50, 4.72, 1.52, 2.10, 0.24], [3.04, 4.78, 1.48, 2.12, 0.19], [2.60, 4.78, 1.52, 2.05, 0.175], [2.16, 4.72, 1.58, 1.92, 0.17],
	[1.70, 4.62, 1.72, 1.76, 0.165], [1.22, 4.42, 1.90, 1.54, 0.155], [0.72, 4.14, 2.15, 1.28, 0.14]]
# along the ring: x, the near (1) or far (-1) side, height, thickness
const HELL_TEETH := [[4.18, 1, 0.12, 0.10], [3.92, 1, 0.50, 0.14], [3.05, -1, 0.40, 0.13], [3.30, -1, 0.44, 0.14], [3.75, -1, 0.50, 0.15], [4.02, -1, 0.42, 0.11], [2.70, -1, 0.34, 0.12]]
const HELL_PIT_DEPTH := -1.8
# The reach of the set pieces (design frame, x / z): the footprints, which the bones stay inside but for 0.8 at the back.
const HELL_UP_REACH := Rect2(-0.25, -0.78, 8.5, 7.03)
const HELL_DOWN_REACH := Rect2(-0.51, -0.25, 6.76, 6.5)

static func hell_bones(kind: String) -> Array:
	var out: Array = []
	if kind == "up":
		out.append({"kind": "keel", "pts": HELL_KEEL, "r": [0.27, 0.27, 0.04]})
		out.append({"kind": "beam", "pts": HELL_BEAM, "r": [0.27, 0.31, 0.27]})
		for k in HELL_RIBS.size():
			var d: Array = HELL_RIBS[k]
			var z: float = d[0]
			var h: float = d[1]
			var root := Vector3(4.78, h, z)
			out.append({"kind": "rib", "pts": [root, Vector3((4.78 + d[2]) * 0.5 + 0.05, h - 0.10, z), Vector3(d[2] + 0.25, h * 0.55 + d[3] * 0.45 - 0.17, z), Vector3(d[2], d[3], z + 0.02)],
				"r": [d[4], d[4] * 1.05, 0.05]})
			var tip := Vector3(9.40 - d[2], 1.05 + 0.04 * k, z)   # the other side, smaller
			out.append({"kind": "rib", "pts": [root, Vector3(5.45, h - 0.18, z), Vector3(tip.x - 0.12, h * 0.6 + tip.y * 0.4 - 0.25, z), tip], "r": [d[4] * 0.7, d[4] * 0.5, 0.035]})
		var a: Vector3 = HELL_BEAM[0]
		var b: Vector3 = HELL_BEAM[-1]
		out.append({"kind": "horn", "pts": [a, Vector3(2.55, 1.97, 3.20), Vector3(2.30, 2.42, 3.25), Vector3(1.98, 2.72, 3.30)], "r": [0.20, 0.16, 0.03]})
		out.append({"kind": "horn", "pts": [b, Vector3(5.86, 1.87, 3.12), Vector3(6.10, 2.27, 3.15), Vector3(6.42, 2.50, 3.22)], "r": [0.20, 0.16, 0.03]})
		out.append({"kind": "horn", "pts": [a, Vector3(2.62, 0.95, 3.22), Vector3(2.40, 0.60, 3.24), Vector3(1.93, 0.45, 3.24)], "r": [0.19, 0.15, 0.03]})
		out.append({"kind": "horn", "pts": [b, Vector3(5.85, 0.95, 3.10), Vector3(6.10, 0.55, 3.0), Vector3(6.55, 0.12, 2.86)], "r": [0.19, 0.15, 0.03]})
		return out
	for d: Array in HELL_ARCHES:
		var pts: Array = []
		for i in 9:
			var th := PI * float(i) / 8.0
			var side := cos(th)
			pts.append(Vector3(d[0], maxf(float(d[3]) * pow(sin(th), 0.75), 0.08), lerpf(d[2], d[1], 0.5 + 0.5 * signf(side) * pow(absf(side), 0.8))))
		out.append({"kind": "arch", "pts": pts, "r": [d[4], 0.075, float(d[4]) * 0.9]})
	for d: Array in HELL_TEETH:
		var near: bool = d[1] > 0
		var foot := Vector3(d[0], 0.12, _ring_z(d[0], near))
		var inward := -0.22 if near else 0.10
		out.append({"kind": "tooth", "pts": [foot, foot + Vector3(0.05, float(d[2]) * 0.6, inward * 0.4), foot + Vector3(0.16, d[2], inward)], "r": [d[3], float(d[3]) * 0.85, 0.02]})
	return out

# The ring's z at x on its near (larger z) or far side.
static func _ring_z(x: float, near: bool) -> float:
	var z := 0.0 if near else 9.0
	for i in HELL_RING.size():
		var a: Vector2 = HELL_RING[i]
		var b: Vector2 = HELL_RING[(i + 1) % HELL_RING.size()]
		if (a.x - x) * (b.x - x) <= 0.0 and absf(a.x - b.x) > 0.001:
			var at := lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
			z = maxf(z, at) if near else minf(z, at)
	return z

# `n` points a stretch on a smooth curve through `pts`.
static func _curve(pts: Array, n: int, closed := false) -> Array:
	var out: Array = []
	var c := pts.size()
	for i in (c if closed else c - 1):
		var a: Vector3 = pts[posmod(i - 1, c) if closed else maxi(i - 1, 0)]
		var b: Vector3 = pts[i]
		var d: Vector3 = pts[(i + 1) % c]
		var e: Vector3 = pts[(i + 2) % c if closed else mini(i + 2, c - 1)]
		for k in n:
			out.append(b.cubic_interpolate(d, a, e, float(k) / float(n)))
	out.append(pts[0] if closed else pts[-1])
	return out

static func _bone(st: SurfaceTool, b: Dictionary, rng: RandomNumberGenerator, steps := 5, sides := 9) -> void:
	var pts := _curve(b["pts"], steps)
	var r: Array = b["r"]
	var radii: Array = []
	for i in pts.size():
		var u := float(i) / float(pts.size() - 1)
		var w: float = lerpf(r[0], r[1], u * 2.0) if u < 0.5 else lerpf(r[1], r[2], u * 2.0 - 1.0)
		radii.append(w * rng.randf_range(0.95, 1.05))
	Kit._limb(st, pts, radii, sides)
	for e in ([-1] if b.get("kind", "") == "tooth" else [] if b.get("kind", "") == "arch" else [0, -1]):   # rounded ends, where they stand in no ring
		RemakeMeshKit.add_blob(st, pts[e], Vector3.ONE * float(radii[e]) * 1.02, rng, 1, 0.05)

static func reach_of(design: StringName, s: Dictionary) -> Rect2:
	match design:
		&"hell_up":
			return HELL_UP_REACH
		&"hell_down":
			return HELL_DOWN_REACH
	var o := design_origin(s)
	return Rect2(Vector2(s["origin"] - o), Vector2(s["size"])).grow(1.0)

# Points on every triangle of `mesh`: the corners and points along each edge at most `step` apart. A long bone tube
# has vertices only at its ends, so a check by vertices misses the middle of a bone crossing a spot (final review of
# item 86: the mouth pin checked vertices only). Used by test_remake_stairs_kit.gd and probe_stairs_outline.gd.
static func surface_points(mesh: Mesh, step: float = 0.1) -> PackedVector3Array:
	var out := PackedVector3Array()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[ArrayMesh.ARRAY_VERTEX]
		var idx = arr[ArrayMesh.ARRAY_INDEX]
		var indexed: bool = idx != null and (idx as PackedInt32Array).size() > 0
		var n_tri: int = ((idx as PackedInt32Array).size() if indexed else vs.size()) / 3
		for t in n_tri:
			for k in 3:
				var a: Vector3 = vs[idx[t * 3 + k] if indexed else t * 3 + k]
				var b: Vector3 = vs[idx[t * 3 + (k + 1) % 3] if indexed else t * 3 + (k + 1) % 3]
				var n := maxi(1, ceili(a.distance_to(b) / step))
				for j in n:
					out.append(a.lerp(b, float(j) / float(n)))
	return out

static func _hell_up(seed: int, s: Dictionary) -> Node3D:
	var rng := _rng(seed, 1)
	var root := Node3D.new()
	var bone := Kit.new_st()
	for b: Dictionary in hell_bones("up"):
		_bone(bone, b, rng)
	var shade := Kit.new_st()   # what little light comes through the bones
	_dark_poly(shade, PackedVector2Array([Vector2(5.28, 4.14), Vector2(6.04, 3.38), Vector2(6.05, 2.45), Vector2(5.63, 1.20), Vector2(4.98, 0.40), Vector2(3.92, 0.42), Vector2(3.55, 1.2),
		Vector2(3.45, 2.2), Vector2(3.65, 3.2), Vector2(4.45, 4.0)]), 0.03)
	var o := design_origin(s)
	var floor_st := Kit.new_st()   # the level's own floor on every cell of the footprint: the builder leaves the solid ones bare
	for pc: Vector2i in s["cells"]:
		var lc := Vector2(pc - o)
		RemakeMeshKit.add_polygon(floor_st, PackedVector3Array([Vector3(lc.x, 0.012, lc.y), Vector3(lc.x + 1.0, 0.012, lc.y), Vector3(lc.x + 1.0, 0.012, lc.y + 1.0), Vector3(lc.x, 0.012, lc.y + 1.0)]), Vector3.UP)
	Kit.add_part(root, "Bones", bone, Kit._hell_bone_material())
	Kit.add_part(root, "Shade", shade, _shade())
	Kit.add_part(root, "Apron", floor_st, Kit.floor_material(0.0))
	return root

static func _shade() -> Material:
	return Kit.cached("stairs_shade", func() -> Material:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0, 0, 0, 0.62)
		m.disable_fog = true
		return m)

# The pit's rim: the ring's inner side.
static func _hell_pit_rim() -> PackedVector2Array:
	var pts: Array = []
	for q: Vector2 in HELL_RING:
		pts.append(Vector3(q.x, 0.0, q.y))
	var line := PackedVector2Array()
	for q: Vector3 in _curve(pts, 3, true):
		line.append(Vector2(q.x, q.z))
	line.remove_at(line.size() - 1)
	return Geometry2D.offset_polygon(line, -0.27, Geometry2D.JOIN_ROUND)[0]

# Is q (design frame) inside the pit's opening, grown by `grow`?
static func in_hell_pit(q: Vector2, grow := 0.0) -> bool:
	var rim := _hell_pit_rim()
	return Geometry2D.is_point_in_polygon(q, rim if grow == 0.0 else Geometry2D.offset_polygon(rim, grow)[0])

static func _hell_down(seed: int, s: Dictionary) -> Node3D:
	var rng := _rng(seed, 2)
	var root := Node3D.new()
	var bone := Kit.new_st()
	var dark := Kit.new_st()
	var lining := Kit.new_st()
	var rim := _hell_pit_rim()
	_pit(dark, dark, rim, HELL_PIT_DEPTH)
	for b: Dictionary in hell_bones("down"):
		_bone(bone, b, rng, 3 if b["kind"] == "arch" else 5)
	var ring: Array = []   # a broad, flat, knobbed ring
	for q: Vector2 in HELL_RING:
		ring.append(Vector3(q.x, 0.08, q.y))
	ring = _curve(ring, 5, true)
	var radii: Array = []
	for i in ring.size():
		radii.append(rng.randf_range(0.21, 0.27))
	radii[-1] = radii[0]
	Kit._limb(bone, ring, radii, 9, 0.42)
	for i in 11:   # ribs down the far side of the pit
		var x := 0.95 + 0.33 * float(i)
		var z := _ring_z(x, false) + 0.30
		_bone(lining, {"pts": [Vector3(x, -0.06, z), Vector3(x + 0.02, -0.8, z + 0.10), Vector3(x + 0.05, HELL_PIT_DEPTH + 0.05, z + 0.45)], "r": [0.10, 0.09, 0.05]}, rng, 3, 6)
	var o := design_origin(s)
	var floor_st := Kit.new_st()   # the floor of the pit's cells, round the pit
	for pc: Vector2i in opening_cells(s):
		var at := Vector2(pc - o)
		for part: PackedVector2Array in Geometry2D.clip_polygons(PackedVector2Array([at, at + Vector2(1, 0), at + Vector2(1, 1), at + Vector2(0, 1)]), rim):
			var idx := Geometry2D.triangulate_polygon(part)
			for t in idx.size() / 3:
				var tri := PackedVector3Array()
				for k in 3:
					tri.append(Vector3(part[idx[t * 3 + k]].x, 0.012, part[idx[t * 3 + k]].y))
				RemakeMeshKit.add_polygon(floor_st, tri, Vector3.UP)
	Kit.add_part(root, "Bones", bone, Kit._hell_bone_material())
	Kit.add_part(root, "Lining", lining, Kit.cached_material("hell_pit_bone", Kit.SH_PROP, {"base_color": Kit.HELL_BONE * 0.22, "roughness": 0.8, "mottle": 0.7}))
	Kit.add_part(root, "Dark", dark, _dark())
	Kit.add_part(root, "Apron", floor_st, Kit.floor_material(0.0))
	return root

# The gate to level 16: a pentagram let into the floor, one point to the viewer. Shut it is of bone, open it glows red
# round a dark pit. Sizes read off the original.
static func _hell_gate(seed: int, open: bool) -> Node3D:
	var rng := _rng(seed, 13)
	var root := Node3D.new()
	var st := Kit.new_st()
	var c := Vector3(3.0, 0.03, 3.0)
	var ring: Array = []
	var radii: Array = []
	for i in 49:
		var a := TAU * float(i % 48) / 48.0
		ring.append(c + Vector3(cos(a), 0.0, sin(a)) * 2.57)
		radii.append(0.245)
	Kit._limb(st, ring, radii, 9, 0.20)
	var tips: Array = []
	for k in 5:   # the first point looks along +x +z, at the camera
		var a := PI * 0.25 + TAU * float(k) / 5.0
		tips.append(c + Vector3(cos(a), 0.0, sin(a)) * 2.45)
	for k in 5:
		var p: Vector3 = tips[k]
		var q: Vector3 = tips[(k + 2) % 5]
		var pts: Array = []
		var wide: Array = []
		for i in 7:
			var u := float(i) / 6.0
			pts.append(p.lerp(q, u) + Vector3(0.0, 0.004 * float(k), 0.0))
			wide.append(0.165 * (1.0 if open else rng.randf_range(0.94, 1.06)))
		Kit._limb(st, pts, wide, 7, 0.24)
	if not open:
		Kit.add_part(root, "Bones", st, Kit._hell_bone_material())
		return root
	Kit.add_part(root, "Fire", st, Kit.cached_material("kit_pentagram", Kit.SH_LAVA, {"melt_hot": Vector3(0.9, 0.05, 0.02),
		"melt_core": Vector3(1.0, 0.35, 0.12), "crust_color": Vector3(0.9, 0.05, 0.02), "glow": 3.0}))
	var pit := Kit.new_st()
	var five := PackedVector3Array()
	for k in 5:
		var a := PI * 1.25 + TAU * float(k) / 5.0
		five.append(Vector3(3.0 + cos(a) * 0.90, 0.016, 3.0 + sin(a) * 0.90))
	RemakeMeshKit.add_polygon(pit, five, Vector3.UP)
	Kit.add_part(root, "Dark", pit, _dark())
	_glow(root, Vector3(3.0, 0.7, 3.0), Color(1.0, 0.13, 0.07), 1.6, 4.5)
	return root

# ---- Cathedral and Crypt ---------------------------------------------------------------------------------------
# Item 92 (owner 2026-12-22: "az összes térképen az összes lépcsőt nézd már át"): sides, sizes and heights are read off
# the original with the level's cells laid over it.
#
# Up (STAIRSUP / L5STAIRSUP): a gap in the wall that runs along x at z = 2. A fan of half-round steps lies before it, and
# behind it a flight climbs to the back between two side walls, up to the walls' top.
static func _wall_run(root: Node3D, xs: Array, seed: int) -> void:   # the wall beside the gap, as the level builds it
	for x: int in xs:
		var variant: StringName = &"plain"
		if Kit.theme == Kit.THEME_CATHEDRAL:
			variant = &"arcade_a" if x % 2 == 0 else &"arcade_b"
		var w := Kit.build_wall(Kit.Edge.NE, seed + x * 31, false, variant)
		w.position = Vector3(x, 0.0, 2.0)
		root.add_child(w)

# Half-round steps round c, open to +z: `rings` of them, each `tread` deep and `rise` high, the lowest of radius r.
static func _fan(st: SurfaceTool, c: Vector3, r: float, rings: int, tread: float, rise: float, rng: RandomNumberGenerator) -> void:
	for k in rings:
		var r1 := r - tread * float(k)
		var r0 := maxf(r1 - tread - 0.03, 0.0) if k < rings - 1 else 0.0
		var stones := 14 - k
		var gap := 0.006
		if k == rings - 1:   # the top is one smooth slab
			stones = 24
			gap = 0.0
		for i in stones:
			var a0 := PI * float(i) / float(stones) + gap
			var a1 := PI * float(i + 1) / float(stones) - gap
			Kit._dress(Kit.DRESS_TRIM * Vector2(1.0, rng.randf_range(0.90, 1.0) if k < rings - 1 else 1.0))
			Kit._wedge(st, c, a0, a1, r0, r1 - (rng.randf_range(0.0, 0.015) if k < rings - 1 else 0.0), 0.0, rise * float(k + 1))
			RemakeMeshKit.flat_uv = RISER   # the dark under the nosing
			var d0 := Vector3(cos(a0), 0.0, sin(a0)) * (r1 + 0.006)
			var d1 := Vector3(cos(a1), 0.0, sin(a1)) * (r1 + 0.006)
			var low := Vector3.UP * rise * float(k)
			var high := Vector3.UP * (rise * float(k + 1) - 0.035)
			RemakeMeshKit.add_polygon(st, PackedVector3Array([c + d0 + low, c + d1 + low, c + d1 + high, c + d0 + high]), (d0 + d1).normalized())
	RemakeMeshKit.flat_uv = Vector2.INF
	Kit._dress(Kit.DRESS_FACE)

# A wall box with a cap that stands a little proud of it.
static func _capped(st: SurfaceTool, lo: Vector2, hi: Vector2, h: float, cap: float, proud: float) -> void:
	var c := (lo + hi) * 0.5
	var d := hi - lo
	Kit._dress(Kit.DRESS_FACE)
	RemakeMeshKit.add_bevel_box(st, Vector3(c.x, (h - cap) * 0.5, c.y), Vector3(d.x, h - cap, d.y), 0.006)
	Kit._dress(Kit.DRESS_TRIM)
	RemakeMeshKit.add_bevel_box(st, Vector3(c.x, h - cap * 0.5, c.y), Vector3(d.x + proud * 2.0, cap, d.y + proud * 2.0), 0.025)
	Kit._dress(Kit.DRESS_FACE)

static func _cathedral_up(seed: int, crypt: bool) -> Node3D:
	var rng := _rng(seed, 3)
	var root := Node3D.new()
	var stone := Kit.new_st()
	var steps := Kit.new_st()
	var back := -2.0 if crypt else 0.0
	var h := Kit.WALL_HEIGHT + 0.006
	_wall_run(root, [0, 1, 4, 5], seed)
	if crypt:   # the wall's top runs on over the gap, and its joints are quiet
		_tone(0.3, 1.0)
		RemakeMeshKit.add_bevel_box(stone, Vector3(3.1, 2.20, 2.18), Vector3(1.90, 0.52, 0.40), 0.02)
		RemakeMeshKit.add_bevel_box(stone, Vector3(3.1, 2.38, 2.18), Vector3(1.90, 0.16, 0.50), 0.02)
		for x in [2.26, 3.94]:
			RemakeMeshKit.add_bevel_box(stone, Vector3(x, 0.98, 2.28), Vector3(0.26, 1.96, 0.36), 0.02)
			RemakeMeshKit.add_bevel_box(stone, Vector3(x, 1.80, 2.30), Vector3(0.34, 0.24, 0.42), 0.02)
	_capped(stone, Vector2(1.80, back), Vector2(2.20, 2.36), h, Kit.CORNICE_HEIGHT, 0.03)
	_capped(stone, Vector2(4.00, back), Vector2(4.40, 2.36), h, Kit.CORNICE_HEIGHT, 0.03)
	_capped(stone, Vector2(1.80, back), Vector2(4.40, back + 0.30), h + 0.004, Kit.CORNICE_HEIGHT, 0.03)
	var foot := 2.30
	_fan(steps, Vector3(3.1, 0.0, foot), 1.95, 5, 0.20, 0.10, rng)
	Kit._dress(Kit.DRESS_TRIM * Vector2(1.0, 0.94))
	if crypt:
		_flight(steps, Vector3(3.1, 0.5, foot), Vector3(0, 0, -1), 16, (foot - back - 0.30) / 16.0, 1.72 / 16.0, 1.84, 0.0, rng, true)
	else:   # nine broad steps, then a landing as high as the wall's top
		var land := 0.98
		h -= 0.03
		_flight(steps, Vector3(3.1, 0.5, foot), Vector3(0, 0, -1), 9, (foot - land) / 9.0, (h - 0.5) / 10.0, 1.84, 0.0, rng, true)
		RemakeMeshKit.add_bevel_box(steps, Vector3(3.1, (h - 0.006) * 0.5, (land + 0.28) * 0.5), Vector3(1.84, h - 0.006, land - 0.28), 0.018)
		RemakeMeshKit.flat_uv = RISER
		RemakeMeshKit.add_polygon(steps, PackedVector3Array([Vector3(2.20, h - 0.20, land + 0.008), Vector3(4.00, h - 0.20, land + 0.008), Vector3(4.00, h - 0.05, land + 0.008), Vector3(2.20, h - 0.05, land + 0.008)]), Vector3(0, 0, 1))
	if crypt:
		var statue := Kit.new_st()
		for sx in [1.15, 5.25]:
			_seated(stone, statue, Vector3(sx, 0.0, 2.92), rng)
		Kit.add_part(root, "Statues", statue, Kit.cached_material("crypt_stair_statue", Kit.SH_PROP, {"base_color": Color(0.285, 0.280, 0.320), "roughness": 0.8, "mottle": 0.35}))
		var lamps := Kit.new_st()   # two square lamps let into the wall's top beside the gap
		for x: float in [2.10, 4.10]:
			RemakeMeshKit.add_polygon(lamps, PackedVector3Array([Vector3(x - 0.13, h + 0.012, 2.05), Vector3(x + 0.13, h + 0.012, 2.05), Vector3(x + 0.13, h + 0.012, 2.31), Vector3(x - 0.13, h + 0.012, 2.31)]), Vector3.UP)
		Kit.add_part(root, "Lamps", lamps, Kit.channel_lava())
		_glow(root, Vector3(1.75, 0.55, 3.75), Color(1.0, 0.42, 0.12), 1.7, 2.0)
		_glow(root, Vector3(4.65, 0.55, 3.75), Color(1.0, 0.42, 0.12), 1.7, 2.0)
	_tone()
	Kit.add_part(root, "Stone", stone, Kit.stone_material(0.0 if crypt else Kit.BASE_BLOOD))
	Kit.add_part(root, "Steps", steps, Kit.stone_material(0.0))
	return root

# A crowned figure on a throne (the Crypt's stair guardians), facing +z; `base` is the floor under the seat.
static func _seated(throne: SurfaceTool, st: SurfaceTool, base: Vector3, rng: RandomNumberGenerator) -> void:
	for b in [[Vector3(0, 0.20, 0.55), Vector3(0.84, 0.40, 0.42)], [Vector3(0, 0.39, 0.0), Vector3(0.84, 0.78, 0.76)],
			[Vector3(0, 1.22, -0.30), Vector3(0.66, 0.95, 0.16)], [Vector3(-0.35, 0.92, 0.0), Vector3(0.13, 0.30, 0.62)], [Vector3(0.35, 0.92, 0.0), Vector3(0.13, 0.30, 0.62)]]:
		RemakeMeshKit.add_bevel_box(throne, base + b[0], b[1], 0.025)
	RemakeMeshKit.add_cylinder(st, base + Vector3(0, 0.80, -0.08), 0.26, 0.31, 0.58, 10)
	RemakeMeshKit.add_blob(st, base + Vector3(0, 1.40, -0.08), Vector3(0.36, 0.15, 0.20), rng, 1, 0.08)   # shoulders
	RemakeMeshKit.add_blob(st, base + Vector3(0, 1.66, 0.0), Vector3(0.15, 0.18, 0.17), rng, 1, 0.08)
	RemakeMeshKit.add_blob(st, base + Vector3(0, 1.52, 0.10), Vector3(0.10, 0.13, 0.09), rng, 1, 0.15)   # beard
	RemakeMeshKit.add_blob(st, base + Vector3(0, 1.66, -0.12), Vector3(0.27, 0.30, 0.10), rng, 1, 0.10)   # the headdress falls on the shoulders
	RemakeMeshKit.add_cylinder(st, base + Vector3(0, 1.78, -0.04), 0.17, 0.12, 0.16, 8)
	RemakeMeshKit.add_blob(st, base + Vector3(0, 0.94, 0.20), Vector3(0.24, 0.12, 0.26), rng, 1, 0.1)   # the robe over the lap
	for e: float in [-1.0, 1.0]:
		var hip := base + Vector3(0.13 * e, 0.88, -0.02)
		var knee := base + Vector3(0.16 * e, 0.90, 0.40)
		Kit._limb(st, [hip, knee, base + Vector3(0.16 * e, 0.44, 0.46)], [0.15, 0.14, 0.11], 7)
		RemakeMeshKit.add_blob(st, base + Vector3(0.16 * e, 0.45, 0.54), Vector3(0.07, 0.06, 0.13), rng, 1, 0.1)
		Kit._limb(st, [base + Vector3(0.29 * e, 1.38, -0.08), base + Vector3(0.34 * e, 1.12, 0.05), base + Vector3(0.18 * e, 1.02, 0.36)], [0.11, 0.10, 0.075], 7)

# Down: a well between walls on the left, at the back and on the right; the steps go down from the open front (+z) to
# the back. The floor round the hole is the set's own: the builder leaves the opening's cells without one.
static func _apron_rect(root: Node3D, cells: Rect2, hole: Rect2, mat: Material = null) -> void:
	var st := Kit.new_st()
	for r in [Rect2(cells.position, Vector2(hole.position.x - cells.position.x, cells.size.y)),
			Rect2(Vector2(hole.end.x, cells.position.y), Vector2(cells.end.x - hole.end.x, cells.size.y)),
			Rect2(Vector2(hole.position.x, cells.position.y), Vector2(hole.size.x, hole.position.y - cells.position.y)),
			Rect2(Vector2(hole.position.x, hole.end.y), Vector2(hole.size.x, cells.end.y - hole.end.y))]:
		var q: Rect2 = r
		if q.size.x > 0.001 and q.size.y > 0.001:
			RemakeMeshKit.add_polygon(st, PackedVector3Array([Vector3(q.position.x, 0.0, q.position.y), Vector3(q.end.x, 0.0, q.position.y),
				Vector3(q.end.x, 0.0, q.end.y), Vector3(q.position.x, 0.0, q.end.y)]), Vector3.UP)
	Kit.add_part(root, "Apron", st, mat if mat != null else Kit.floor_material(0.0))

static func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y)])

static func _cathedral_down(seed: int) -> Node3D:
	var rng := _rng(seed, 4)
	var root := Node3D.new()
	var stone := Kit.new_st()
	var steps := Kit.new_st()
	var walls := Kit.new_st()
	var dark := Kit.new_st()
	var hole := Rect2(2.72, 0.67, 1.56, 1.93)
	var h := 1.40
	_capped(stone, Vector2(2.30, 0.25), Vector2(2.72, 2.60), h, 0.14, 0.05)
	_capped(stone, Vector2(4.28, 0.25), Vector2(4.70, 2.60), h, 0.14, 0.05)
	_capped(stone, Vector2(2.30, 0.25), Vector2(4.70, 0.67), h + 0.004, 0.14, 0.05)
	for p in [Vector2(2.51, 2.45), Vector2(4.49, 2.45), Vector2(4.49, 0.44), Vector2(2.51, 0.44)]:   # piers: foot, shaft, flared cap
		Kit._dress(Kit.DRESS_TRIM * Vector2(1.0, 0.96))
		RemakeMeshKit.add_bevel_box(stone, Vector3(p.x, 0.09, p.y), Vector3(0.62, 0.18, 0.62), 0.03)
		RemakeMeshKit.add_bevel_box(stone, Vector3(p.x, 0.62, p.y), Vector3(0.49, 1.0, 0.49), 0.03)
		RemakeMeshKit.add_bevel_box(stone, Vector3(p.x, 1.17, p.y), Vector3(0.55, 0.10, 0.55), 0.03)
		Kit._dress(Kit.DRESS_TRIM)
		RemakeMeshKit.add_bevel_box(stone, Vector3(p.x, h - 0.075, p.y), Vector3(0.66, 0.17, 0.66), 0.03)
	Kit._dress(Kit.DRESS_FACE)
	_pit(walls, dark, _corners(hole), Kit.STAIRWELL_BOTTOM)
	Kit._dress(Kit.DRESS_TRIM)
	_flight(steps, Vector3(3.5, 0.02, 2.60), Vector3(0, 0, -1), 7, 0.25, -0.2, 1.56, Kit.STAIRWELL_BOTTOM, rng)
	Kit._dress()
	_apron_rect(root, Rect2(2, 0, 3, 3), hole)
	Kit.add_part(root, "Stone", stone, Kit.stone_material(0.0))
	Kit.add_part(root, "Steps", steps, Kit.stone_material(0.0))
	Kit.add_part(root, "WellWall", walls, Kit.stone_material(0.0))
	Kit.add_part(root, "Dark", dark, _dark())
	return root

# The Crypt's well (L5STAIRSDOWN) is long. Its carved walls carry a channel of lava on their top, fed from a round
# stone with a beast's head at the back.
static func _crypt_down(seed: int) -> Node3D:
	var rng := _rng(seed, 4)
	var root := Node3D.new()
	var stone := Kit.new_st()
	var steps := Kit.new_st()
	var walls := Kit.new_st()
	var dark := Kit.new_st()
	var lava := Kit.new_st()
	var hole := Rect2(2.45, -2.0, 1.50, 4.60)
	_tone(0.25, 1.12)
	for w in [Rect2(1.75, -2.6, 0.70, 5.2), Rect2(3.95, -2.6, 0.70, 5.2), Rect2(2.45, -2.6, 1.50, 0.60)]:
		var r: Rect2 = w
		var c := r.get_center()
		for b in [[0.0, 0.16, 0.06], [0.16, 0.86, 0.0], [0.86, 0.93, 0.04], [0.93, 1.12, 0.0], [1.12, 1.24, 0.07]]:   # foot, wall, band, frieze, cap
			RemakeMeshKit.add_bevel_box(stone, Vector3(c.x, (b[0] + b[1]) * 0.5, c.y), Vector3(r.size.x + b[2] * 2.0, b[1] - b[0], r.size.y + b[2] * 2.0), 0.015 if b[2] > 0.0 else 0.004)
	var top := 1.24
	for r in [Rect2(1.70, -2.66, 0.13, 5.32), Rect2(2.37, -2.04, 0.13, 4.70), Rect2(3.90, -2.04, 0.13, 4.70), Rect2(4.57, -2.66, 0.13, 5.32),   # the channel's rims
			Rect2(1.83, -2.66, 2.74, 0.13), Rect2(2.50, -2.04, 1.40, 0.10), Rect2(1.83, 2.53, 0.54, 0.13), Rect2(4.03, 2.53, 0.54, 0.13)]:
		var q: Rect2 = r
		RemakeMeshKit.add_bevel_box(stone, Vector3(q.get_center().x, top + 0.035, q.get_center().y), Vector3(q.size.x, 0.09, q.size.y), 0.015)
	for r in [Rect2(1.83, -2.53, 0.54, 5.06), Rect2(4.03, -2.53, 0.54, 5.06), Rect2(2.37, -2.53, 1.66, 0.49)]:
		var q: Rect2 = r
		var n := maxi(int(q.size.y / 0.5), 1)
		for i in n:
			var z0 := q.position.y + q.size.y * float(i) / float(n)
			var z1 := q.position.y + q.size.y * float(i + 1) / float(n)
			RemakeMeshKit.add_polygon(lava, PackedVector3Array([Vector3(q.position.x, top + 0.04, z0), Vector3(q.end.x, top + 0.04, z0), Vector3(q.end.x, top + 0.04, z1), Vector3(q.position.x, top + 0.04, z1)]), Vector3.UP)
	for z in range(0, 20):   # the frieze: a row of ovals on every face the camera sees
		var at := 2.45 - 0.25 * float(z)
		for x in [2.45, 4.65]:
			RemakeMeshKit.add_blob(stone, Vector3(x, 1.02, at), Vector3(0.03, 0.065, 0.095), rng, 1, 0.05)
	for x in [1.90, 2.10, 2.30, 4.10, 4.30, 4.50]:
		RemakeMeshKit.add_blob(stone, Vector3(x, 1.02, 2.60), Vector3(0.08, 0.065, 0.03), rng, 1, 0.05)
	for z in range(0, 5):   # flat pilasters
		for x in [2.45, 4.65]:
			RemakeMeshKit.add_bevel_box(stone, Vector3(x, 0.50, 2.38 - 1.1 * float(z)), Vector3(0.10, 0.72, 0.26), 0.012)
	for x in [1.85, 2.35, 4.05, 4.55]:
		RemakeMeshKit.add_bevel_box(stone, Vector3(x, 0.50, 2.60), Vector3(0.16, 0.72, 0.10), 0.012)
	# the round stone and its beast's head
	var m := Vector3(3.2, top + 0.06, -2.42)
	var arc := PackedVector3Array()
	for i in 13:
		var a := PI * float(i) / 12.0
		arc.append(m + Vector3(-cos(a) * 0.70, sin(a) * 0.74, 0.13))
	RemakeMeshKit.add_polygon(stone, arc, Vector3(0, 0, 1))
	for i in 12:
		var a := PI * (float(i) + 0.5) / 12.0
		RemakeMeshKit.add_polygon(stone, PackedVector3Array([arc[i], arc[i + 1], arc[i + 1] - Vector3(0, 0, 0.26), arc[i] - Vector3(0, 0, 0.26)]), Vector3(-cos(a), sin(a), 0))
		RemakeMeshKit.add_blob(stone, m + Vector3(-cos(a) * 0.60, sin(a) * 0.63, 0.14), Vector3(0.085, 0.085, 0.05), rng, 1, 0.1)
		RemakeMeshKit.add_blob(stone, m + Vector3(-cos(a) * 0.36, 0.06 + sin(a) * 0.36, 0.15), Vector3(0.085, 0.10, 0.07), rng, 1, 0.2)   # mane
	RemakeMeshKit.add_blob(stone, m + Vector3(0, 0.24, 0.20), Vector3(0.20, 0.21, 0.13), rng, 2, 0.12)
	RemakeMeshKit.add_blob(stone, m + Vector3(0, 0.17, 0.33), Vector3(0.11, 0.09, 0.08), rng, 1, 0.1)
	RemakeMeshKit.add_polygon(lava, PackedVector3Array([m + Vector3(-0.09, 0.10, 0.36), m + Vector3(0.09, 0.10, 0.36), m + Vector3(0.12, -0.015, 0.41), m + Vector3(-0.12, -0.015, 0.41)]), Vector3(0, 0.3, 1).normalized())
	_tone(0.35, 1.0)
	_pit(walls, dark, _corners(hole), -1.60)
	_flight(steps, Vector3(3.2, 0.02, 2.60), Vector3(0, 0, -1), 12, 0.36, -0.128, 1.50, -1.60, rng)
	_tone()
	_apron_rect(root, Rect2(2, -2, 2, 5), hole)
	Kit.add_part(root, "Stone", stone, Kit.stone_material(0.0))
	Kit.add_part(root, "Steps", steps, Kit.stone_material(0.0))
	Kit.add_part(root, "WellWall", walls, Kit.stone_material(0.0))
	Kit.add_part(root, "Lava", lava, Kit.channel_lava())
	Kit.add_part(root, "Dark", dark, _dark())
	_glow(root, Vector3(3.2, 1.75, -1.7), Color(1.0, 0.45, 0.13), 1.2, 3.0)
	_glow(root, Vector3(3.2, 1.55, 1.4), Color(1.0, 0.45, 0.13), 0.8, 2.6)
	return root

# ---- Catacombs -----------------------------------------------------------------------------------------------
# USTAIRS / DSTAIRS: a round tower of brick with a flat cap and a wider foot. Up, broad solid steps climb round it from
# the trigger's side (+z) by -x to the back; down, steps sink round it in a hole from +x to the back.
const CATA_TOWER_R := 0.60
const CATA_FOOT_R := 0.71
const CATA_OUTER := 1.42
const CATA_TOWER_H := 2.36
const CATA_HOLE := Vector2(PI / 9.0, -PI * 0.5)   # where the hole begins and ends, as atan2(z, x)
const CATA_DEEP := -PI * 0.95                     # the steps go on under the floor to here
static func _catacombs(seed: int, up: bool) -> Node3D:
	var rng := _rng(seed, 7)
	var root := Node3D.new()
	var stone := Kit.new_st()
	var steps := Kit.new_st()
	var c := Vector3(2.5, 0.0, 0.5) if up else Vector3(2.5, 0.0, 2.5)
	var bottom := 0.0 if up else -1.62
	RemakeMeshKit.add_cylinder(stone, c + Vector3(0, bottom, 0), CATA_TOWER_R, CATA_TOWER_R, CATA_TOWER_H - bottom, 28)
	RemakeMeshKit.add_cylinder(stone, c, CATA_FOOT_R, CATA_FOOT_R - 0.02, 0.36, 28)
	RemakeMeshKit.add_cylinder(stone, c + Vector3(0, 0.36, 0), CATA_FOOT_R - 0.02, CATA_TOWER_R, 0.08, 28)
	_tone(0.45, 1.05)
	RemakeMeshKit.add_cylinder(stone, c + Vector3(0, CATA_TOWER_H - 0.09, 0), CATA_TOWER_R + 0.06, CATA_TOWER_R + 0.07, 0.09, 28)
	_tone()
	if up:
		var n := 9
		var sweep := PI * 2.0 / 3.0
		for i in n:
			var a0 := PI * 0.5 + sweep * float(i) / float(n)
			_tone(0.2, rng.randf_range(0.92, 1.06))
			Kit._wedge(steps, c, a0, a0 + sweep / float(n), CATA_TOWER_R - 0.02, CATA_OUTER - rng.randf_range(0.0, 0.03), 0.0, 0.24 * float(i + 1) + rng.randf_range(-0.012, 0.0))
	else:
		var walls := Kit.new_st()
		var dark := Kit.new_st()
		var floor_st := Kit.new_st()
		var n := 15
		var sweep := CATA_HOLE.x - CATA_DEEP
		for i in n:
			var a1 := CATA_HOLE.x - sweep * float(i) / float(n)
			_tone(0.2, rng.randf_range(0.92, 1.06))
			Kit._wedge(steps, c, a1 - sweep / float(n), a1, CATA_TOWER_R - 0.02, CATA_OUTER, bottom, -0.10 * float(i + 1) + rng.randf_range(-0.012, 0.0))
		_tone()
		var at := func(a: float, r: float, y: float) -> Vector3: return c + Vector3(cos(a) * r, y, sin(a) * r)
		var m := 40
		for i in m:   # the hole's outer wall
			var a0 := CATA_DEEP + sweep * float(i) / float(m)
			var a1 := CATA_DEEP + sweep * float(i + 1) / float(m)
			RemakeMeshKit.add_polygon(walls, PackedVector3Array([at.call(a0, CATA_OUTER, 0.0), at.call(a0, CATA_OUTER, bottom), at.call(a1, CATA_OUTER, bottom), at.call(a1, CATA_OUTER, 0.0)]),
				-Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5)))
		for e in [[CATA_HOLE.x, walls, 1.0], [CATA_DEEP, dark, -1.0]]:   # its two ends: stone at the first step, dark at the last
			var a: float = e[0]
			RemakeMeshKit.add_polygon(e[1], PackedVector3Array([at.call(a, CATA_TOWER_R, 0.0), at.call(a, CATA_OUTER, 0.0), at.call(a, CATA_OUTER, bottom), at.call(a, CATA_TOWER_R, bottom)]),
				Vector3(sin(a), 0.0, -cos(a)) * float(e[2]))
		for i in 72:   # the floor round it: the square of the opening's 3 x 3 cells without the hole
			var a0 := TAU * float(i) / 72.0
			var a1 := TAU * float(i + 1) / 72.0
			var mid := wrapf((a0 + a1) * 0.5, -PI, PI)
			var r0 := CATA_OUTER if mid < CATA_HOLE.x and mid > CATA_HOLE.y else 0.3
			var o0 := 1.5 / maxf(absf(cos(a0)), absf(sin(a0)))
			var o1 := 1.5 / maxf(absf(cos(a1)), absf(sin(a1)))
			RemakeMeshKit.add_polygon(floor_st, PackedVector3Array([at.call(a0, r0, 0.0), at.call(a0, o0, 0.0), at.call(a1, o1, 0.0), at.call(a1, r0, 0.0)]), Vector3.UP)
		Kit.add_part(root, "WellWall", walls, Kit.stone_material(0.0))
		Kit.add_part(root, "Dark", dark, _dark())
		Kit.add_part(root, "Apron", floor_st, Kit.floor_material(0.0))
	_tone()
	Kit.add_part(root, "Tower", stone, Kit.stone_material(0.0))
	Kit.add_part(root, "Steps", steps, Kit.stone_material(0.0))
	return root

# ---- Caves and Hive --------------------------------------------------------------------------------------------
# Both sets are a way through the level's own rock (RemakeCavesTerrain), after the original: mark() leaves the cut in the
# rock, the set piece draws what stands in it. Up, the cut runs back (-z) from the wall that faces +z; down, it is a
# short hole in the wall that faces +x, in the trigger's row, and gets a roof.
const CAVES_PLANK := Color(0.315, 0.232, 0.222)
const UP_FOOT := 2.0           # the way up begins here (design frame, z) and climbs to the rock's top over UP_RUN
const UP_RUN := 2.85
const ROCK_UP := Rect2(0.36, -0.95, 1.16, 3.95)
const ROCK_DOWN := Rect2(-0.76, 1.0, 1.76, 1.0)
const CAVES_DOWN := Rect2(-0.76, 0.82, 1.76, 1.40)   # the Caves' doorway is wider than the Hive's round hole

static func rock_cuts(s: Dictionary) -> Array:
	var o := design_origin(s)
	var r := ROCK_UP if s["kind"] == "up" else (CAVES_DOWN if design_of(s)[0] == &"caves_down" else ROCK_DOWN)
	var cut := {"rect": Rect2(Vector2(o) + r.position, r.size), "cell": s["trigger"]}
	match design_of(s)[0]:
		&"hive_up":   # covered: the rock beside it keeps its height
			return [cut]
		&"caves_up":
			cut["rise"] = [float(o.y) + UP_FOOT, UP_RUN]
			return [cut]
		&"caves_down", &"hive_down":
			cut["open"] = true
			return [cut]
	return []

# Up (L3UP): plank stairs between timber posts.
static func _caves_up(seed: int) -> Node3D:
	var rng := _rng(seed, 5)
	var root := Node3D.new()
	var timber := Kit.new_st()
	var plank := Kit.new_st()
	var top: float = Terrain.TOP[&"caves"]
	var n := 10
	var run := UP_RUN / float(n)
	for k in n:
		var z := UP_FOOT - run * (float(k) + 0.5)
		var y := top * float(k + 1) / float(n)
		RemakeMeshKit.add_bevel_box(timber, Vector3(0.94, (y - 0.05) * 0.5, z), Vector3(1.08, y - 0.05, run), 0.004)
		Terrain.beam(plank, Vector3(0.38, y - 0.02, z + 0.04 + rng.randf_range(-0.01, 0.01)), Vector3(1.50, y - 0.02 + rng.randf_range(-0.012, 0.012), z + 0.04), 0.075)
		RemakeMeshKit.add_bevel_box(plank, Vector3(0.94, y - 0.018, z), Vector3(1.10, 0.036, run + 0.02), 0.006)
	for i in 3:
		var z := 1.93 - 0.98 * float(i)
		Terrain.beam(timber, Vector3(0.40, 0.0, z), Vector3(0.37 + rng.randf_range(-0.03, 0.03), top + 0.10, z + rng.randf_range(-0.04, 0.04)), 0.13, rng.randf() * 0.3)
	Terrain.beam(timber, Vector3(1.53, 0.0, 1.93), Vector3(1.56, 0.72, 1.90), 0.12, 0.2)
	Kit.add_part(root, "Timber", timber, Kit.wood_material(Terrain.TIMBER))
	Kit.add_part(root, "Plank", plank, Kit.wood_material(CAVES_PLANK))
	_glow(root, Vector3(0.95, 1.9, 0.9), Color(1.0, 0.72, 0.52), 0.35, 2.6)   # the 2026-12-16 set was unreadable in the dark
	return root

# A hole in the rock: its black end, and the rock over it (`h` up to the rock's top).
static func _rock_hole(root: Node3D, theme: StringName, seed: int, h: float, r := ROCK_DOWN) -> void:
	var rng := _rng(seed, 21)
	var dark := Kit.new_st()
	var rock := Kit.new_st()
	var roof := Kit.new_st()
	var top: float = Terrain.TOP[theme]
	var end := -0.62
	RemakeMeshKit.flat_uv = Vector2.ZERO   # the rock's own skin (Terrain.material reads its UV as marks)
	RemakeMeshKit.add_polygon(dark, PackedVector3Array([Vector3(end, -1.0, r.position.y), Vector3(end, -1.0, r.end.y), Vector3(end, top - 0.02, r.end.y), Vector3(end, top - 0.02, r.position.y)]), Vector3(1, 0, 0))
	# the roof: its flat top joins the rock's, its front is a rough lip
	top += 0.004
	var z0 := r.position.y - 0.20
	var z1 := r.end.y + 0.20
	var n := 5
	var lip: Array = []
	for i in n + 1:
		var z := lerpf(z0, z1, float(i) / float(n))
		lip.append([Vector3(-0.08 + rng.randf_range(-0.05, 0.05), top, z), Vector3(0.05 + rng.randf_range(-0.04, 0.04), top - 0.12 + rng.randf_range(-0.04, 0.03), z), Vector3(0.12 + rng.randf_range(-0.04, 0.04), h + rng.randf_range(-0.03, 0.05), z)])
	for i in n:
		var a: Array = lip[i]
		var b: Array = lip[i + 1]
		RemakeMeshKit.flat_uv = Vector2(1.0, 0.0)
		RemakeMeshKit.add_polygon(roof, PackedVector3Array([Vector3(r.position.x - 0.20, top, a[0].z), a[0], b[0], Vector3(r.position.x - 0.20, top, b[0].z)]), Vector3.UP)
		RemakeMeshKit.flat_uv = Vector2.ZERO
		for q in [[a[0], a[1], b[0]], [b[0], a[1], b[1]], [a[1], a[2], b[1]], [b[1], a[2], b[2]]]:
			var nn: Vector3 = (q[1] - q[0]).cross(q[2] - q[0]).normalized()
			RemakeMeshKit.add_polygon(rock, PackedVector3Array(q), ((nn if nn.x > 0.0 else -nn) + Vector3(0.2, 0.2, 0.1)).normalized())
		RemakeMeshKit.add_polygon(rock, PackedVector3Array([a[2], b[2], Vector3(end, h, b[2].z), Vector3(end, h, a[2].z)]), Vector3.DOWN)
	RemakeMeshKit.flat_uv = Vector2(0.0, 0.88)
	for q in [[r.position.y, 1.0], [r.end.y, -1.0]]:   # the shaft's two sides under the floor
		var z: float = q[0]
		RemakeMeshKit.add_polygon(rock, PackedVector3Array([Vector3(end, -1.0, z), Vector3(1.0, -1.0, z), Vector3(1.0, 0.0, z), Vector3(end, 0.0, z)]), Vector3(0, 0, q[1]))
		z += 0.015 * float(q[1])   # and over it, before the cut in the level's rock
		RemakeMeshKit.add_polygon(rock, PackedVector3Array([Vector3(end, 0.0, z), Vector3(0.50, 0.0, z), Vector3(0.10, h, z), Vector3(end, h, z)]), Vector3(0, 0, q[1]))
	var steps := Kit.new_st()
	for k in 6:   # cut in the rock, each deeper in the dark
		RemakeMeshKit.flat_uv = Vector2(0.0, minf(0.30 + 0.24 * float(k), 1.0))
		RemakeMeshKit.add_bevel_box(steps, Vector3(0.74 - 0.24 * float(k), -0.42 - 0.15 * float(k), r.get_center().y), Vector3(0.26, 0.60, r.size.y + 0.02), 0.02)
	RemakeMeshKit.flat_uv = Vector2.ZERO
	Kit.add_part(root, "Steps", steps, Terrain.material(theme))
	_apron_rect(root, Rect2(0, r.position.y, 1, r.size.y), Rect2(0.0, r.position.y, 0.86, r.size.y), Terrain.material(theme))
	RemakeMeshKit.flat_uv = Vector2.INF
	Kit.add_part(root, "Rock", rock, Terrain.material(theme))
	Kit.add_part(root, "Roof", roof, Terrain.material(theme))
	Kit.add_part(root, "Dark", dark, _dark())

# Down (L3DOWN): a wide low doorway under a beam, with a post on its right and bare rock on its left; steps cut in the
# rock go down in it.
static func _caves_down(seed: int) -> Node3D:
	var rng := _rng(seed, 6)
	var root := Node3D.new()
	var timber := Kit.new_st()
	var r := CAVES_DOWN
	_rock_hole(root, &"caves", seed, 1.56, r)
	Terrain.beam(timber, Vector3(0.46, -0.20, r.position.y + 0.02), Vector3(0.10, 1.56, r.position.y + 0.02 + rng.randf_range(-0.03, 0.03)), 0.16, rng.randf() * 0.3)
	Terrain.beam(timber, Vector3(0.12, 1.56, r.position.y - 0.10), Vector3(0.14, 1.46, r.end.y + 0.10), 0.15, 0.1)
	Kit.add_part(root, "Timber", timber, Kit.wood_material(Terrain.TIMBER))
	return root

# The Hive's way up (L6UP), after the original: the mass comes down over the climb to a low mouth with roots fanning out
# of it, and behind, where the climb would come out, a wide knotted net lies on the bubbles.
const HIVE_MOUTH := 1.38   # the mass ends here (z), so high as the rock's own slope is there

static func _hive_up(seed: int) -> Node3D:
	var rng := _rng(seed, 11)
	var root := Node3D.new()
	var roots := Kit.new_st()
	var ribs := Kit.new_st()
	var net := Kit.new_st()
	var ground := Kit.new_st()
	var top: float = Terrain.TOP[&"hive"]
	var climb := func(z: float) -> float: return top * clampf((UP_FOOT - z) / UP_RUN, 0.0, 1.0)
	var skin := func(z: float) -> float: return Terrain._slope(UP_FOOT - z, top) + 0.015   # the rock beside it
	var rim: float = skin.call(HIVE_MOUTH)
	RemakeMeshKit.flat_uv = Vector2(0.0, 0.45)
	RemakeMeshKit.add_polygon(ground, PackedVector3Array([Vector3(0.30, -0.06, UP_FOOT), Vector3(1.58, -0.06, UP_FOOT), Vector3(1.58, climb.call(HIVE_MOUTH) - 0.06, HIVE_MOUTH), Vector3(0.30, climb.call(HIVE_MOUTH) - 0.06, HIVE_MOUTH)]), Vector3(0, 1.0, 0.65).normalized())
	RemakeMeshKit.flat_uv = Vector2(0.0, 0.90)   # the dark inside
	RemakeMeshKit.add_polygon(ground, PackedVector3Array([Vector3(0.30, 0.0, HIVE_MOUTH - 0.05), Vector3(1.58, 0.0, HIVE_MOUTH - 0.05), Vector3(1.58, rim, HIVE_MOUTH - 0.05), Vector3(0.30, rim, HIVE_MOUTH - 0.05)]), Vector3(0, 0, 1))
	var back := ROCK_UP.position.y - 0.04
	var strips := 14
	for i in strips:
		var z0 := lerpf(HIVE_MOUTH, back, float(i) / float(strips))
		var z1 := lerpf(HIVE_MOUTH, back, float(i + 1) / float(strips))
		var a := Vector3(0.24, skin.call(z0), z0)
		var b := Vector3(1.64, skin.call(z0), z0)
		var c := Vector3(1.64, skin.call(z1), z1)
		var d := Vector3(0.24, skin.call(z1), z1)
		RemakeMeshKit.flat_uv = Vector2(1.0 if a.y > top - 0.06 else 0.0, 0.0)
		RemakeMeshKit.add_polygon(ground, PackedVector3Array([a, b, c, d]), (b - a).cross(d - a).normalized() * (1.0 if (b - a).cross(d - a).y > 0.0 else -1.0))
	RemakeMeshKit.flat_uv = Vector2.INF
	for k in 3:   # low ribs across the first steps
		var z := 1.90 - 0.18 * float(k)
		var pts: Array = []
		var radii: Array = []
		for i in 7:
			var u := float(i) / 6.0
			pts.append(Vector3(lerpf(0.36, 1.52, u), climb.call(z) + 0.09 * (1.0 - 4.0 * u * (1.0 - u)) + rng.randf_range(-0.015, 0.02), z - 0.10 * sin(PI * u) + rng.randf_range(-0.03, 0.03)))
			radii.append(rng.randf_range(0.045, 0.080))
		Kit._limb(ribs, pts, radii, 6)
	for k in 21:   # roots: thin, bundled over the mouth, and fanning out from there down to the floor
		var u := float(k) / 20.0
		var side := u * 2.0 - 1.0
		var x0 := lerpf(0.20, 1.68, u) + rng.randf_range(-0.05, 0.05)
		var outer := smoothstep(0.35, 0.95, absf(side))
		var start := HIVE_MOUTH - rng.randf_range(0.10, 0.45)
		var pts: Array = []
		var radii: Array = []
		for i in 4:
			var z := lerpf(start, HIVE_MOUTH, float(i) / 3.0)
			pts.append(Vector3(lerpf(0.94 + side * 0.25, x0, float(i) / 3.0) + rng.randf_range(-0.04, 0.04), skin.call(z) + rng.randf_range(0.0, 0.04), z))
			radii.append(lerpf(0.022, 0.050, float(i) / 3.0))
		for i in 4:
			var v := float(i + 1) / 4.0
			var low := lerpf(0.95, 0.04, outer) * rng.randf_range(0.8, 1.15)   # those in the middle hang over the mouth
			pts.append(Vector3(x0 + side * 0.70 * v * v + rng.randf_range(-0.04, 0.04), lerpf(rim, low, v), HIVE_MOUTH + 0.03 + v * (0.08 + 0.75 * outer)))
			radii.append(lerpf(0.050, 0.022, v))
		Kit._limb(roots, pts, radii, 6)
	_net(net, Rect2(0.30, -0.70, 1.55, 1.40), func(z: float) -> float: return skin.call(z) + 0.05, rng)
	Kit.add_part(root, "Ground", ground, Terrain.material(&"hive"))
	Kit.add_part(root, "Ribs", ribs, Terrain.tube_material(&"dark"))
	Kit.add_part(root, "Tubes", roots, Terrain.tube_material())
	Kit.add_part(root, "Web", net, Terrain.tube_material(&"thread"))
	return root

# A ragged net of thick cords; height(z) gives where it lies over `area` (x, z): knots in staggered rows, so its holes are uneven rounds.
static func _net(st: SurfaceTool, area: Rect2, height: Callable, rng: RandomNumberGenerator) -> void:
	var nx := 7
	var nz := 7
	var knots: Array = []
	for r in nz:
		var row: Array = []
		for c in nx:
			var u := (float(c) + (0.5 if r % 2 == 1 else 0.0)) / (float(nx) - 0.5)
			var v := float(r) / float(nz - 1)
			var p := Vector3(area.position.x + area.size.x * u, 0.0, area.position.y + area.size.y * v)
			p += Vector3(rng.randf_range(-0.045, 0.045), 0.0, rng.randf_range(-0.045, 0.045))
			p.y = float(height.call(p.z)) + 0.10 * sin(PI * u) * sin(PI * v) + rng.randf_range(0.0, 0.03)
			if pow(2.0 * u - 1.0, 2.0) + pow(2.0 * v - 1.0, 2.0) > 1.15 + rng.randf_range(-0.20, 0.10):
				row.append(Vector3.INF)   # a ragged patch, not a square
				continue
			row.append(p)
			RemakeMeshKit.add_blob(st, p, Vector3(0.042, 0.030, 0.042), rng, 0, 0.2)
		knots.append(row)
	for r in nz:
		for c in nx:
			var p: Vector3 = knots[r][c]
			if p == Vector3.INF:
				continue
			var ends: Array = []
			if c + 1 < nx and r % 2 == 0:
				ends.append(knots[r][c + 1])
			if r + 1 < nz:
				ends.append(knots[r + 1][c])
				var d := c + 1 if r % 2 == 1 else c - 1
				if d >= 0 and d < nx:
					ends.append(knots[r + 1][d])
			for e: Vector3 in ends:
				if e == Vector3.INF:
					continue
				var mid := (p + e) * 0.5 + Vector3(rng.randf_range(-0.03, 0.03), 0.02, rng.randf_range(-0.03, 0.03))
				Kit._limb(st, [p, mid, e], [0.032, 0.024, 0.032], 5)

# The Hive's way down (L6DOWN): a round black mouth in the wall, ringed with tubes that fan out over the rock.
static func _hive_down(seed: int) -> Node3D:
	var rng := _rng(seed, 12)
	var root := Node3D.new()
	var tubes := Kit.new_st()
	var skin := Kit.new_st()
	_rock_hole(root, &"hive", seed, 1.52)
	var c := Vector3(0.24, 0.72, (ROCK_DOWN.position.y + ROCK_DOWN.end.y) * 0.5)
	# on the leaning face: further out the lower it is
	var at := func(a: float, k: float, out: float) -> Vector3:
		var y := c.y + sin(a) * 0.74 * k
		return Vector3(0.62 - 0.36 * y + out, y, c.z + cos(a) * 0.45 * k)
	for i in 20:   # the skin between the round mouth and the cut
		var a0 := TAU * float(i) / 20.0
		var a1 := TAU * float(i + 1) / 20.0
		if sin((a0 + a1) * 0.5) < -0.55:
			continue
		RemakeMeshKit.add_polygon(skin, PackedVector3Array([at.call(a0, 1.0, 0.0), at.call(a1, 1.0, 0.0), at.call(a1, 1.75, -0.08), at.call(a0, 1.75, -0.08)]), Vector3(1.0, 0.25, 0.0).normalized())
	for ring in 3:
		var pts: Array = []
		var radii: Array = []
		for i in 15:
			var a := lerpf(-0.18 * PI, 1.18 * PI, float(i) / 14.0)
			pts.append(at.call(a, 1.0 + 0.17 * float(ring), 0.05 - 0.05 * float(ring)))
			radii.append((0.085 if i % 2 == 0 else 0.066) * (1.0 + 0.1 * float(ring)))
		Kit._limb(tubes, pts, radii, 7)
	for k in 15:   # the fan
		var a := lerpf(-0.02 * PI, 1.02 * PI, (float(k) + rng.randf_range(0.2, 0.8)) / 15.0)
		var bend := rng.randf_range(-0.25, 0.25)
		var pts: Array = []
		var radii: Array = []
		for i in 7:
			var u := float(i) / 6.0
			var q: Vector3 = at.call(a + bend * u * u, 1.32 + 0.95 * u, 0.0)
			q.y = minf(q.y, 1.80 + 0.06 * u)
			var v := clampf(q.y / Terrain.TOP[&"hive"], 0.13, 1.0)   # on the slope: its depth where it is so high
			q.x = 1.0 + 0.37 - sqrt(0.137 + 2.0 * (v - 0.13)) + 0.06 - 0.12 * maxf(u - 0.6, 0.0)
			pts.append(q)
			radii.append((0.075 if i % 2 == 0 else 0.055) * (1.0 - 0.4 * u))
		Kit._limb(tubes, pts, radii, 6)
	Kit.add_part(root, "Skin", skin, Kit.stone_material(0.0))
	Kit.add_part(root, "Tubes", tubes, Terrain.tube_material())
	return root

# Any other theme: a plain flight over the footprint's middle, down into a dark well or up to a dark door.
static func _generic(s: Dictionary, seed: int) -> Node3D:
	var rng := _rng(seed, 9)
	var root := Node3D.new()
	var stone := Kit.new_st()
	var dark := Kit.new_st()
	var sz: Vector2i = s["size"]
	var mid := Vector3(float(sz.x) * 0.5, 0.0, float(sz.y) * 0.5)
	if s.get("kind", "") == "down":
		_flight(stone, mid + Vector3(0, 0, 1.0), Vector3(0, 0, -1), 6, 0.33, -0.22, 1.0, Kit.STAIRWELL_BOTTOM, rng)
	else:
		_flight(stone, mid + Vector3(0, 0, 1.0), Vector3(0, 0, -1), 6, 0.33, 0.22, 1.0, 0.0, rng)
	Kit.add_part(root, "Stone", stone, Kit.stone_material(Kit.BASE_BLOOD))
	Kit.add_part(root, "Dark", dark, _dark())
	return root
