class_name RemakeCavesTerrain
extends RefCounted

# The solid rock of the Caves and the Hive (item 92, after the original). There the rock is no wall: the ground itself
# rises in a hollow curve to a steep edge, and the solid mass behind has a flat top of another colour that never hides
# the floor behind it. So the engine's solid cells become one surface, a height over the level's plane:
#   height = the least of: the top; the slope, from the distance to the nearest open cell; the sight line that touches
#   the open cell behind the point, as the game's camera sees it.
# On the floor cells before the rock the slope runs out within a cell. The shape is a function of the place in the
# world, so it runs on over cells and chunks without a seam. Walkability stays the engine's (Rule #8).
#
# mark() writes into the level's cells: "rock", and for the Caves "rail" (a wooden fence's cell: bits +x 1, -x 2, +z 4,
# -z 8) and "timber" (rock held by posts, hollowed out behind them: &"x" facing +x, &"z" facing +z, &"xz"). The megatile
# ids are those of drlg_l3.cpp (numbers from the engine's source, no art: Rule #12).

const Kit = preload("res://scripts/remake/dungeon/cathedral_kit.gd")
const RemakeMeshKit = preload("res://scripts/remake/procgen/mesh_kit.gd")

const SH_ROCK = preload("res://shaders/remake/remake_solid_rock.gdshader")

# Measured against the original (scripts/look_pairs.sh)
# remake_solid_rock.gdshader's own colours, written out so that a level's palette can move them
const ROCK_COLORS := {"ground_light": Vector3(0.43, 0.32, 0.31), "ground_dark": Vector3(0.24, 0.17, 0.17),
	"stone_light": Vector3(0.42, 0.34, 0.34), "stone_dark": Vector3(0.15, 0.12, 0.13),
	"top_light": Vector3(0.25, 0.13, 0.13), "top_dark": Vector3(0.14, 0.07, 0.075)}
const ROCK_LOOK := {
	&"caves": {"top_y": 1.90},
	&"hive": {"top_y": 1.90, "hive": 1.0, "wetness": 0.7, "relief": 1.6,
		"ground_light": Vector3(0.360, 0.450, 0.345), "ground_dark": Vector3(0.060, 0.085, 0.075),
		"top_light": Vector3(0.150, 0.370, 0.390), "top_dark": Vector3(0.020, 0.050, 0.070), "face_tint": Vector3(0.24, 0.34, 0.48)},
}

const GRID := 112
const MEGA := 40
const ORIGIN := 16
const TOP := {&"caves": 1.90, &"hive": 1.90}
const ROUGH := {&"caves": 1.0, &"hive": 0.45}   # how much the shape strays from the plain curve
const FACE := 1.0             # how far the slope runs into the rock, from its foot to the top
const FLARE := 0.75           # and how far out on the floor
const FOOT := 0.13            # its height at the foot, of the top's
const STUB_CELLS := 6         # a rock of so few cells stands free, as a pillar; it may hide what is behind it
const SIGHT := 0.8165         # how far the camera's sight line drops over one cell along x and z
const LIP := 0.10             # how high the rock stands at a stair beside it
# How high it stands at its edge behind. In the Caves as in the original, where a rock hides about two cells of the floor behind it: a thin
# one was nothing but a ridge, for its top lay in the sight line (owner, 2026-12-30: "that wall is a bit narrow").
const RISE := {&"caves": 1.50, &"hive": 0.10}
const STEEP := 0.55           # FACE of a rock two cells thick, so that a flat top is left on it
const STEPS := 6              # surface points along a cell's side near an edge; a cell of flat top is two triangles
const HOLLOW := Vector2(0.48, 0.80)   # behind timber: low ground up to x, then a dark wall up to y

static func has_terrain(theme: StringName) -> bool:
	return TOP.has(theme)

static func _is_fence(id: int) -> bool:
	return id >= 130 and id <= 152

# blocked: 1 where the engine says solid (or outside the level). Runs after RemakeStairsKit.mark(), which leaves a
# stair's way through the rock as "rock_cuts" on the set's first cell.
static func mark(cells: Array, blocked: PackedByteArray, megatiles: PackedInt32Array, theme: StringName) -> void:
	var fences := {}
	_lone_pools(cells, blocked)
	for y in GRID:
		for x in GRID:
			var i := y * GRID + x
			var c: Dictionary = cells[i]
			var f: StringName = c.get("floor", &"void")
			if f == &"lava" or f == &"water":
				continue
			var bx := (x - ORIGIN) >> 1
			var by := (y - ORIGIN) >> 1
			var mega := megatiles[by * MEGA + bx] if bx >= 0 and by >= 0 and bx < MEGA and by < MEGA and megatiles.size() >= MEGA * MEGA else 0
			var id := mega if theme == &"caves" else 0
			var door: bool = c.get("nw", &"") == &"door" or c.get("ne", &"") == &"door"
			if blocked[i] != 0 and not door and _is_fence(id):
				# 130 / 132: a wall along z (its rock in the block's first column) met by a fence; 131 / 133: a wall along x
				var wall := ((id == 130 or id == 132) and (x - ORIGIN) % 2 == 0) or ((id == 131 or id == 133) and (y - ORIGIN) % 2 == 0)
				if not wall:
					fences[Vector2i(x, y)] = true
					_clear(c)
					c["fence_cell"] = true
					continue
			if blocked[i] != 0 and not door:
				_clear(c)
				c["rock"] = true
				c["mega"] = mega
			elif not door:
				for key in ["nw", "ne"]:   # timber on a wall reads as an arch over the floor cell before it
					if c.get(key, &"") == &"arch":
						c[key] = &""
				c["cap"] = false
			if bool(c.get("rock", false)) and id >= 121 and id <= 129:
				# 123 / 127 begin a timbered run, with bare rock in their first half; 124 / 129 have a broken beam
				var ox := (x - ORIGIN) % 2
				var oy := (y - ORIGIN) % 2
				if id <= 124 and ox == 0 and not (id == 123 and oy == 0):
					c["timber"] = &"x"
				elif id >= 126 and oy == 0 and not (id == 127 and ox == 0):
					c["timber"] = &"z"
				elif id == 125 and ox + oy == 1:
					c["timber"] = &"x" if ox == 0 else &"z"
				if c.has("timber") and (id == 124 or id == 129) and ox + oy == 0:
					c["timber_broken"] = true
	for p: Vector2i in fences:
		var bits := 0
		for k in 4:
			var q: Vector2i = p + [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][k]
			if q.x < 0 or q.y < 0 or q.x >= GRID or q.y >= GRID:
				continue
			var d: Dictionary = cells[q.y * GRID + q.x]
			if fences.has(q) or d.get("nw", &"") == &"door" or d.get("ne", &"") == &"door":
				bits |= 1 << k
		for k in 4:   # a fence that ends at the rock is fixed to it
			var q: Vector2i = p + [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][k]
			var along := bits & (3 if k < 2 else 12)
			if along != 0 and q.x >= 0 and q.y >= 0 and q.x < GRID and q.y < GRID and bool((cells[q.y * GRID + q.x] as Dictionary).get("rock", false)):
				bits |= 1 << k
		(cells[p.y * GRID + p.x] as Dictionary)["rail"] = bits if bits != 0 else 3

# The low cell of a free-standing rock lets light and shots pass, as a pool does; a pool is never one cell beside rock.
static func _lone_pools(cells: Array, blocked: PackedByteArray) -> void:
	var lone: Array[int] = []
	for i in cells.size():
		var f: StringName = (cells[i] as Dictionary).get("floor", &"void")
		if f != &"lava" and f != &"water":
			continue
		var x := i % GRID
		var y := i / GRID
		var pool := false
		var rock := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var u: int = x + d.x
			var v: int = y + d.y
			if u < 0 or v < 0 or u >= GRID or v >= GRID:
				continue
			if (cells[v * GRID + u] as Dictionary).get("floor", &"void") == f:
				pool = true
			elif blocked[v * GRID + u] != 0:
				rock = true
		if rock and not pool:
			lone.append(i)
	for i in lone:
		(cells[i] as Dictionary)["floor"] = &"stone"

static func _clear(c: Dictionary) -> void:
	c["nw"] = &""
	c["ne"] = &""
	c["column"] = false
	c["cap"] = false

# What height() needs to know about a level: {"rock", "stub" (per cell of a small rock, how far its middle lies from the
# floor, in 1/100), "timber" (per cell 1 facing +x, 2 facing +z), "cuts", "theme", "top"}. A cut is a way through the
# rock (a stair's): {"rect": Rect2, "cell": an open cell the rock counts as its own there, "open": the set piece has the
# floor, "rise": [z of its foot, length of the climb], for a way up that the rock before it must not hide}.
static func field(cells: Array, theme: StringName) -> Dictionary:
	var rock := PackedByteArray()
	rock.resize(GRID * GRID)
	var timber := PackedByteArray()
	timber.resize(GRID * GRID)
	var cuts: Array = []
	for i in rock.size():
		var c: Dictionary = cells[i]
		if bool(c.get("rock", false)):
			rock[i] = 1
		if c.has("timber"):
			timber[i] = 1 if c["timber"] == &"x" else 2
		if c.has("rock_cuts"):
			cuts.append_array(c["rock_cuts"])
	for cut: Dictionary in cuts:
		if cut.has("cell"):
			var t: Vector2i = cut["cell"]
			rock[t.y * GRID + t.x] = 1
	var f := {"rock": rock, "stub": PackedByteArray(), "timber": timber, "cuts": cuts, "theme": theme, "top": float(TOP[theme])}
	f["pods"] = {}
	f["stub"] = _stubs(f)
	if theme == &"hive":   # there the free-standing blocks are growths of tubes on the open floor, no pillars of rock
		for i in rock.size():
			if f["stub"][i] == 0:
				continue
			rock[i] = 0
			var id := int((cells[i] as Dictionary).get("mega", 0))
			var at := Vector2i(i % GRID, i / GRID)
			if (at.x - ORIGIN) % 2 == 0 and (at.y - ORIGIN) % 2 == 0:
				f["pods"][at] = id
		f["rock"] = rock
		(f["stub"] as PackedByteArray).fill(0)
	return f

static func _stubs(f: Dictionary) -> PackedByteArray:
	var rock: PackedByteArray = f["rock"]
	var out := PackedByteArray()
	out.resize(GRID * GRID)
	var seen := PackedByteArray()
	seen.resize(GRID * GRID)
	for start in rock.size():
		if rock[start] == 0 or seen[start] != 0:
			continue
		var todo := PackedInt32Array([start])
		seen[start] = 1
		var k := 0
		while k < todo.size():
			var i := todo[k]
			k += 1
			var x := i % GRID
			var y := i / GRID
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var u: int = x + d.x
				var v: int = y + d.y
				if u >= 0 and v >= 0 and u < GRID and v < GRID and rock[v * GRID + u] != 0 and seen[v * GRID + u] == 0:
					seen[v * GRID + u] = 1
					todo.append(v * GRID + u)
		if todo.size() > STUB_CELLS:
			continue
		var middle := 0.5
		for i in todo:   # a corner that four of its cells share lies a whole cell from the floor
			var x := i % GRID
			var y := i / GRID
			if _is_rock(f, x + 1, y) and _is_rock(f, x, y + 1) and _is_rock(f, x + 1, y + 1):
				middle = 1.0
		for i in todo:
			out[i] = int(middle * 100.0)
	return out

static func _is_rock(f: Dictionary, x: int, y: int) -> bool:
	return x < 0 or y < 0 or x >= GRID or y >= GRID or (f["rock"] as PackedByteArray)[y * GRID + x] != 0

static func _byte(f: Dictionary, key: String, x: int, y: int) -> int:
	return 0 if x < 0 or y < 0 or x >= GRID or y >= GRID else (f[key] as PackedByteArray)[y * GRID + x]

# The shape's surroundings of cell (x, y): the centres of the open cells that reach it (rock) or of the rock cells that
# reach it (floor), its cuts, its timber.
static func around(f: Dictionary, x: int, y: int) -> Dictionary:
	var rock := _is_rock(f, x, y)
	var near := PackedVector2Array()
	for dy in range(-3 if rock else -1, 2):
		for dx in range(-3 if rock else -1, 2):
			if absi(dx - dy) <= 2 and (dx != 0 or dy != 0) and _is_rock(f, x + dx, y + dy) != rock:
				near.append(Vector2(x + dx + 0.5, y + dy + 0.5))
	var cuts: Array = []
	for cut: Dictionary in f["cuts"]:
		if (cut["rect"] as Rect2).grow(3.0).intersects(Rect2(x, y, 1, 1)):
			cuts.append(cut)
	var timber := _byte(f, "timber", x, y)
	var ends := [false, false]
	if timber != 0:
		var along := Vector2i(0, 1) if timber == 1 else Vector2i(1, 0)
		ends = [_byte(f, "timber", x - along.x, y - along.y) == 0, _byte(f, "timber", x + along.x, y + along.y) == 0]
	return {"rock": rock, "near": near, "cuts": cuts, "timber": timber, "ends": ends, "stub": _byte(f, "stub", x, y), "at": Vector2i(x, y)}

static func height(f: Dictionary, p: Vector2) -> Vector3:
	return _height(f, p, around(f, floori(p.x), floori(p.y)))

# The ground's height over cell (x, y) at the surface's own points, row by row; empty where no rock stands beside it.
static func lift(f: Dictionary, x: int, y: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var a := around(f, x, y)
	if (a["near"] as PackedVector2Array).is_empty():
		return out
	for j in STEPS + 1:
		for i in STEPS + 1:
			out.append(_height(f, Vector2(x + float(i) / STEPS, y + float(j) / STEPS), a).x)
	return out

# x: the height; y: 1 where the surface is the mass's top (flat, or the slope behind), 0 on the slope that is seen;
# z: how deep in shadow.
static func _height(f: Dictionary, p: Vector2, a: Dictionary) -> Vector3:
	var top: float = f["top"]
	var dist := 9.0
	var out := Vector2.ZERO   # from the point to the nearest open cell, or from the rock to the point
	for q: Vector2 in a["near"]:
		var v := p - q
		var o := Vector2(maxf(absf(v.x) - 0.5, 0.0) * signf(v.x), maxf(absf(v.y) - 0.5, 0.0) * signf(v.y))
		var d := o.length()
		if d < dist - 0.0001:
			dist = d
			out = Vector2.ZERO
		if d <= dist + 0.0001:   # on the border itself the direction is that of the cells that meet there
			out += o if d > 0.0001 else Vector2(roundf(v.x * 1.02), roundf(v.y * 1.02))
	var stub: int = a["stub"]
	var corner := -1.0   # where four cells meet they must agree: the foot's height comes from all of them
	if dist < 0.0001 and absf(p.x - roundf(p.x)) < 0.0001 and absf(p.y - roundf(p.y)) < 0.0001:
		corner = FOOT * top * _corner(f, Vector2i(roundi(p.x), roundi(p.y)))
	if not bool(a["rock"]):
		if dist >= FLARE:
			return Vector3.ZERO
		if corner >= 0.0:
			return Vector3(corner, 0.0, 0.0)
		var w := _faces(out)
		if w < 1.0:
			for q: Vector2 in a["near"]:   # a pillar has a foot all round
				var v := p - q
				if absf(Vector2(maxf(absf(v.x) - 0.5, 0.0), maxf(absf(v.y) - 0.5, 0.0)).length() - dist) < 0.0001 and _byte(f, "stub", floori(q.x), floori(q.y)) != 0:
					w = 1.0
		return Vector3(FOOT * top * w * pow(1.0 - dist / FLARE, 2.0), 0.0, 0.0)
	var wall := top
	var back := 9.0
	var shade := 0.0
	for cut: Dictionary in a["cuts"]:
		var r: Rect2 = cut["rect"]
		var o := Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0))
		var d := o.length()
		wall = minf(wall, top * clampf((d - 0.01) / 0.10, 0.0, 1.0))
		if cut.has("rise") and p.x >= r.end.x and d < 3.0:   # the sight line that touches the stair beside it
			var t := p.x - r.end.x
			var z := p.y - t
			if z < r.end.y:
				back = minf(back, SIGHT * t + LIP + top * clampf((float(cut["rise"][0]) - z) / float(cut["rise"][1]), 0.0, 1.0))
	if corner >= 0.0:
		return Vector3(minf(corner, wall), 0.0, shade)
	if (a["near"] as PackedVector2Array).is_empty() or dist > 3.0:
		var h0 := minf(minf(top, wall), back)
		return Vector3(h0, 1.0 if h0 > top - 0.05 or back < wall else 0.0, 0.0)
	var w3 := Vector3(p.x, 0.0, p.y)
	var fine := Kit._rock_shape(w3 * 2.9 + Vector3(11.0, 3.0, 0.0)) * float(ROUGH[f["theme"]])
	if stub != 0:
		var m := float(stub) * 0.01
		var u := clampf(dist / (m * 0.80) + 0.10 * fine * minf(dist * 6.0, 1.0), 0.0, 1.0)
		return Vector3(minf(top * (FOOT + 0.17 * u + 0.70 * pow(u, 2.4)), wall), 1.0 if u >= 0.97 else 0.0, 0.0)
	var room := 3.0   # from the edge behind to the foot before, along the sight line
	var rise: float = RISE[f["theme"]]
	for q: Vector2 in a["near"]:
		var v := p - q
		# along the sight line to the cell, dearer the further the line passes beside it or the cell lies before the point
		var t := maxf(maxf(v.x, v.y) - 0.5, 0.0) + 1.3 * maxf(absf(v.x - v.y) - 1.0, 0.0) + 6.0 * maxf(-minf(v.x, v.y) - 0.5, 0.0)
		if t < 3.0:
			back = minf(back, SIGHT * t + rise + 0.10 * Kit._rock_shape(w3 * 1.3))
			room = minf(room, t + dist)
	back = maxf(minf(back, dist * 6.0), FOOT * top * _faces(-out) * (1.0 - minf(dist, 1.0)))   # the foot stands at every edge that is seen
	var rough := Kit._rock_shape(w3 * 1.25) * float(ROUGH[f["theme"]])
	var lean := minf(dist * 3.0, 1.0) * clampf((1.0 - dist) * 3.0, 0.0, 1.0)
	var face := FACE if rise <= LIP else lerpf(STEEP, FACE, smoothstep(2.0, 3.0, room))
	var u := clampf(dist / face - 0.16 * rough * lean, 0.0, 1.0)
	var side := top * (FOOT * _faces(-out) * (1.0 - u) + FOOT * u + 0.37 * u + 0.50 * u * u) + 0.20 * fine * lean * sin(PI * u)
	if int(a["timber"]) != 0:
		var at: Vector2i = a["at"]
		var along := p.y - at.y if int(a["timber"]) == 1 else p.x - at.x
		var k := minf(1.0 if not bool(a["ends"][0]) else along / 0.16, 1.0 if not bool(a["ends"][1]) else (1.0 - along) / 0.16)
		k = clampf(k, 0.0, 1.0)
		var s := smoothstep(HOLLOW.x, HOLLOW.y, dist + 0.05 * fine)
		side = lerpf(side, lerpf(top * (FOOT + 0.05 * dist), top, s), k)
		shade = maxf(shade, k * smoothstep(HOLLOW.x - 0.12, HOLLOW.x + 0.06, dist) * (1.0 - smoothstep(0.90, 1.0, s)) * 0.93)
	var h := maxf(minf(minf(top, side), minf(back, wall)), 0.0)
	return Vector3(h, 1.0 if h > top - 0.05 or (back < side - 0.02 and wall >= back and (dist > 0.6 or _faces(-out) < 0.6)) else 0.0, shade)

# 1 where an edge that looks along `out` is seen by the camera (+x, +z), 0 where it looks away.
static func _faces(out: Vector2) -> float:
	return smoothstep(-0.55, 0.35, out.normalized().dot(Vector2(0.7071, 0.7071))) if out.length_squared() > 0.00000001 else 1.0

# How much of a foot the rock has at the corner (x, y) of four cells, open and solid ones.
static func _corner(f: Dictionary, at: Vector2i) -> float:
	var out := Vector2.ZERO
	for k in 4:
		var d := Vector2i(k & 1, k >> 1)
		var c := at - d
		if not _is_rock(f, c.x, c.y):
			out += Vector2(0.5 - d.x, 0.5 - d.y)
		elif _byte(f, "stub", c.x, c.y) != 0:
			return 1.0
	return _faces(out)

static func material(theme: StringName) -> ShaderMaterial:
	var params := Kit.with_look(ROCK_COLORS.merged(ROCK_LOOK[theme], true), &"floor", ["ground_light", "ground_dark", "stone_light", "stone_dark"])
	params = Kit.with_look(params, &"mass", ["top_light", "top_dark"])
	return Kit.cached_material("solid_rock_%s%s%s" % [theme, Kit.look_key(&"floor"), Kit.look_key(&"mass")], SH_ROCK, params)

# The surface over cell (x, y), rock or floor, as [vertices, normals, uvs] for material(). UV: x 1 on the mass's top, y
# how deep in shadow.
static func cell_surface(f: Dictionary, x: int, y: int) -> Array:
	var a := around(f, x, y)
	var rock: bool = a["rock"]
	if (a["near"] as PackedVector2Array).is_empty() and (a["cuts"] as Array).is_empty():
		var h: float = f["top"] if rock else 0.0
		var uv0 := PackedVector2Array()
		uv0.resize(6)
		uv0.fill(Vector2(1.0 if rock else 0.0, 0.0))
		var n0 := PackedVector3Array()
		n0.resize(6)
		n0.fill(Vector3.UP)
		return [PackedVector3Array([Vector3(x, h, y), Vector3(x + 1, h, y), Vector3(x, h, y + 1), Vector3(x + 1, h, y), Vector3(x + 1, h, y + 1), Vector3(x, h, y + 1)]), n0, uv0]
	var w := STEPS + 1
	var pts := PackedVector3Array()
	var uvs := PackedVector2Array()
	for j in w:
		for i in w:
			var p := Vector2(x + float(i) / STEPS, y + float(j) / STEPS)
			var h := _height(f, p, a)
			pts.append(Vector3(p.x, h.x, p.y))
			uvs.append(Vector2(h.y, h.z))
	# one normal a point from its neighbours in the cell, then half a turn towards each facet's own
	var smooth := PackedVector3Array()
	for j in w:
		for i in w:
			var l := pts[j * w + maxi(i - 1, 0)]
			var r := pts[j * w + mini(i + 1, STEPS)]
			var u := pts[maxi(j - 1, 0) * w + i]
			var d := pts[mini(j + 1, STEPS) * w + i]
			smooth.append((d - u).cross(r - l).normalized())
	var open := Rect2()
	for cut: Dictionary in a["cuts"]:
		if bool(cut.get("open", false)):
			open = cut["rect"]
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var us := PackedVector2Array()
	for j in STEPS:
		for i in STEPS:
			var k0 := j * w + i
			var k1 := k0 + 1
			var k2 := k0 + w
			var k3 := k2 + 1
			# the diagonal that joins the two corners of nearer height keeps the ridges whole
			var tris := [k0, k1, k2, k1, k3, k2] if absf(pts[k1].y - pts[k2].y) <= absf(pts[k0].y - pts[k3].y) else [k0, k1, k3, k0, k3, k2]
			for t in 2:
				var a0: int = tris[t * 3]
				var a1: int = tris[t * 3 + 1]
				var a2: int = tris[t * 3 + 2]
				var mid := (pts[a0] + pts[a1] + pts[a2]) / 3.0
				if mid.y < 0.004 and open.has_point(Vector2(mid.x, mid.z)):
					continue   # the hole of a way down
				var fn := (pts[a2] - pts[a0]).cross(pts[a1] - pts[a0]).normalized()
				for q: int in [a0, a1, a2]:
					vs.append(pts[q])
					ns.append((smooth[q] + fn * 0.6).normalized())
					us.append(uvs[q])
	return [vs, ns, us]

# A squared beam from a to b, w thick.
static func beam(st: SurfaceTool, a: Vector3, b: Vector3, w: float, roll := 0.0) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized().rotated(dir, roll)
	var up := side.cross(dir)
	var r := w * 0.5
	var ring := [side * r + up * r, -side * r + up * r, -side * r - up * r, side * r - up * r]
	for k in 4:
		var p: Vector3 = ring[k]
		var q: Vector3 = ring[(k + 1) % 4]
		RemakeMeshKit.add_polygon(st, PackedVector3Array([a + p, a + q, b + q, b + p]), (p + q).normalized())
	RemakeMeshKit.add_polygon(st, PackedVector3Array([b + ring[0], b + ring[1], b + ring[2], b + ring[3]]), dir)
	RemakeMeshKit.add_polygon(st, PackedVector3Array([a + ring[0], a + ring[1], a + ring[2], a + ring[3]]), -dir)

const TIMBER := Color(0.110, 0.083, 0.080)
const RAILS := [0.82, 1.55]   # a fence's, about as high as the hero

# The Caves' woodwork on cell (x, y), in the cell's own frame: a fence's post and rails; the posts that hold the rock
# (one near each cell's first corner, leaning from the hollow's foot to the crest) and their rails.
static func add_woodwork(st: SurfaceTool, c: Dictionary, seed: int, last := false) -> bool:
	var any := false
	var rng := Kit.seeded_rng(seed, 0, 53)
	var jit := func(a: float) -> float: return rng.randf_range(-a, a)
	if c.has("rail"):
		var bits: int = c["rail"]
		beam(st, Vector3(0.5 + jit.call(0.05), 0.0, 0.5 + jit.call(0.05)), Vector3(0.5 + jit.call(0.10), 1.76 + jit.call(0.10), 0.5 + jit.call(0.10)), 0.155, rng.randf())
		for k in 4:
			if bits & (1 << k):
				var to: Vector3 = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][k]
				var off := Vector3(to.z, 0, to.x).abs() * 0.10
				for h: float in RAILS:
					beam(st, Vector3(0.5, h, 0.5) + off, Vector3(0.5, h, 0.5) + off + to * 0.52, 0.11)
		any = true
	if c.has("timber"):
		var x_side: bool = c["timber"] == &"x"
		var place := func(along: float, out: float, y: float) -> Vector3: return Vector3(out, y, along) if x_side else Vector3(along, y, out)
		var posts := [0.08, 1.02] if last else [0.08]
		for a: float in posts:
			beam(st, place.call(a + jit.call(0.05), 0.62, 0.12), place.call(a + jit.call(0.07), 0.04, 1.90 + jit.call(0.05)), 0.165, rng.randf() * 0.3)
		for h: float in [0.72, 1.62]:
			var out := lerpf(0.62, 0.04, (h - 0.12) / 1.78) + 0.03
			beam(st, place.call(-0.08, out, h + jit.call(0.04)), place.call(1.12, out, h + jit.call(0.04)), 0.12)
		if bool(c.get("timber_broken", false)):
			beam(st, place.call(0.35, 0.30, 1.20), place.call(1.15, 1.35, 0.16), 0.13)
		any = true
	return any

# A door of the Caves: a gate in a fence, after the original (plan item 118). Its post stands at the cell's far end, a little higher than
# the fence's; the leaf hangs on it in the fence's line and opens away from the camera. Both as Kit.build_door_frame() / _leaf().
const GATE_AT := 0.5          # the fence's line across the cell, as its posts have it
const GATE_POST := 0.09
static func build_gate_post(edge: int, seed: int) -> Node3D:
	var rng := Kit.seeded_rng(seed, edge, 61)
	var root := Node3D.new()
	root.name = "CavesGatePost"
	var st := Kit.new_st()
	beam(st, Kit._p(edge, GATE_POST, 0.0, GATE_AT), Kit._p(edge, GATE_POST + rng.randf_range(-0.02, 0.02), 2.02, GATE_AT + rng.randf_range(-0.02, 0.02)), 0.17, 0.0)
	Kit.add_part(root, "Post", st, Kit.wood_material(TIMBER))
	return root

static func build_gate_leaf(edge: int, seed: int) -> Node3D:
	var rng := Kit.seeded_rng(seed, edge, 62)
	var root := Node3D.new()
	root.name = "CavesGateLeaf"
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position = Kit._p(edge, GATE_POST + 0.09, 0.0, GATE_AT + 0.09)
	hinge.set_meta("open_sign", 1.0 if edge == Kit.Edge.NE else -1.0)    # the other way than a door in a wall: to -depth
	root.add_child(hinge)
	var st := Kit.new_st()
	const WIDE := 0.78
	const TOP_RAIL := 1.56
	for a: float in [0.05, WIDE - 0.045]:
		beam(st, Kit._p(edge, a, 0.10, 0.0), Kit._p(edge, a, TOP_RAIL + (0.06 if a < 0.1 else 0.03), 0.0), 0.085)
	for y: float in [0.24, 0.68, 1.12, TOP_RAIL]:
		var tilt := rng.randf_range(-0.015, 0.015)
		beam(st, Kit._p(edge, 0.02, y - tilt, 0.035), Kit._p(edge, WIDE, y + tilt, 0.035), 0.085)
	beam(st, Kit._p(edge, 0.09, 0.28, -0.035), Kit._p(edge, WIDE - 0.08, TOP_RAIL - 0.04, -0.035), 0.06)       # the brace
	Kit.add_part(hinge, "Rails", st, Kit.wood_material(TIMBER))
	return root

# ---- The Hive's tubes -------------------------------------------------------------------------------------------
# Ribbed tubes climb the slope from the floor to the crest, in a tangle, with threads between them. A cell's side takes
# one of a few bundles, made once: thousands of sides, and a tube is costly to work out.

const BUNDLES := 12
const TUBE_LOOK := {
	&"light": {"base_color": Color(0.285, 0.375, 0.405), "roughness": 0.34, "mottle": 0.8},
	&"dark": {"base_color": Color(0.110, 0.165, 0.205), "roughness": 0.34, "mottle": 0.8},
	&"thread": {"base_color": Color(0.40, 0.45, 0.46), "roughness": 0.7, "mottle": 0.2},
	&"egg": {"base_color": Color(0.30, 0.25, 0.24), "roughness": 0.4, "mottle": 0.8},
}
static var _bundles: Array = []

static func tube_material(kind := &"light") -> Material:
	return Kit.cached_material("hive_tube_%s%s" % [kind, Kit.look_key(&"wall")], Kit.SH_PROP, Kit.with_look(TUBE_LOOK[kind], &"wall"))

# The plain slope's height at depth d into the rock (the shape _height() strays from).
static func _slope(d: float, top: float) -> float:
	if d <= 0.0:
		return FOOT * top * pow(maxf(1.0 + d / FLARE, 0.0), 2.0)
	var u := minf(d / FACE, 1.0)
	return top * (FOOT + 0.37 * u + 0.50 * u * u)

# [[kind, mesh arrays]] for the side of a cell that faces +x, in the cell's frame.
static func tube_bundle(k: int) -> Array:
	if _bundles.is_empty():
		for i in BUNDLES:
			_bundles.append(_make_bundle(i))
	return _bundles[posmod(k, BUNDLES)]

# One coil over the slope from (depth, along) `a` to `b`: it comes out of the rock, swells and goes in again.
static func _coil(st: SurfaceTool, a: Vector2, b: Vector2, bend: float, r: float, rib: float) -> void:
	var top: float = TOP[&"hive"]
	var side := (b - a).orthogonal()
	var n := clampi(int(a.distance_to(b) / 0.085), 7, 13)
	var pts: Array = []
	var radii: Array = []
	for i in n + 1:
		var u := float(i) / float(n)
		var swell := sin(PI * u)
		var q := a.lerp(b, u) + side * bend * swell
		var slope := (_slope(q.x + 0.05, top) - _slope(q.x - 0.05, top)) / 0.10
		var out := Vector3(slope, 1.0, 0.0).normalized()   # away from the rock (it rises towards -x)
		pts.append(Vector3(1.0 - q.x, _slope(q.x, top), q.y) + out * r * (1.60 * pow(swell, 0.45) - 1.10))
		radii.append(r * (0.62 + 0.38 * swell) * (1.0 if i % 2 == 0 else rib))
	Kit._limb(st, pts, radii, 6)

static func _make_bundle(seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7001 + seed * 97
	var sts := {&"light": Kit.new_st(), &"dark": Kit.new_st(), &"thread": Kit.new_st()}
	for k in 7:   # up the slope, over the crest
		var at := (float(k) + rng.randf_range(0.1, 0.9)) / 7.0
		var d0 := rng.randf_range(0.0, 0.40)
		_coil(sts[&"light" if rng.randf() < 0.6 else &"dark"], Vector2(d0, at), Vector2(rng.randf_range(0.78, 1.02), at + rng.randf_range(-0.40, 0.40)), rng.randf_range(-0.35, 0.35), rng.randf_range(0.095, 0.155), 0.80)
	for k in 5:   # and across its foot
		var d := rng.randf_range(-0.40, 0.45)
		var at := rng.randf_range(-0.1, 0.6)
		_coil(sts[&"light" if rng.randf() < 0.6 else &"dark"], Vector2(d, at), Vector2(clampf(d + rng.randf_range(-0.3, 0.3), -0.45, 0.6), at + rng.randf_range(0.45, 0.85)), rng.randf_range(-0.35, 0.35), rng.randf_range(0.085, 0.15), 0.84)
	var top: float = TOP[&"hive"]
	for k in 2:
		var d := rng.randf_range(-0.2, 0.7)
		var a := Vector3(1.0 - d, _slope(d, top) + 0.17, rng.randf())
		d = clampf(d + rng.randf_range(-0.4, 0.4), -0.3, 0.95)
		var b := Vector3(1.0 - d, _slope(d, top) + 0.17, rng.randf())
		Kit._tube(sts[&"thread"], a, b - a, a.distance_to(b), 0.009, 0.006)
	return _parts(sts)

# How high the slope of a cell's side really gets, of the plain one: where the rock behind it is thin it stays low.
static func _reach(f: Dictionary, x: int, y: int, x_side: bool) -> float:
	var least := 1.0
	for a: float in [0.1, 0.5, 0.9]:
		var p := Vector2(x + 0.15, y + a) if x_side else Vector2(x + a, y + 0.15)
		least = minf(least, height(f, p).x / _slope(0.85, f["top"]))
	return clampf(least, 0.12, 1.0)

static func _parts(sts: Dictionary) -> Array:
	var out: Array = []
	for kind: StringName in sts:
		var arrays := (sts[kind] as SurfaceTool).commit_to_arrays()
		if not arrays.is_empty() and arrays[Mesh.ARRAY_VERTEX] != null:
			out.append([kind, arrays])
	return out

# The sides of rock cell (x, y) that carry tubes: [[bundle, transform]].
static func tube_sides(f: Dictionary, x: int, y: int, seed: int) -> Array:
	var out: Array = []
	if not _is_rock(f, x, y):
		return out
	for cut: Dictionary in f["cuts"]:
		if (cut["rect"] as Rect2).grow(0.15).intersects(Rect2(x, y, 1, 1)):
			return out   # the set piece has its own
	if not _is_rock(f, x + 1, y):
		out.append([tube_bundle(seed), Transform3D(Basis(Vector3.RIGHT, Vector3(0, _reach(f, x, y, true), 0), Vector3.BACK), Vector3(x, 0.0, y))])
	if not _is_rock(f, x, y + 1):   # turned a quarter: +x to +z
		out.append([tube_bundle(seed / BUNDLES), Transform3D(Basis(Vector3.BACK, Vector3(0, _reach(f, x, y, false), 0), Vector3.LEFT), Vector3(x + 1, 0.0, y))])
	return out

# The free-standing growths by megatile (drlg_l3.cpp's L6 set, 51..64 horns and fingers, 89..97 stalks under a cap of
# bubbles). A limb: points across the picture (right, up), then its thickness at both ends.
const PODS := {
	51: [[-0.10, 0.10, 0.0, 0.80, 0.08, 1.38, 0.40, 0.24], [0.20, 0.30, 0.55, 0.40, 0.90, 0.22, 0.15, 0.10], [-0.3, 0.3, -0.7, 0.4, -1.0, 0.15, 0.14, 0.08]],
	52: [[-0.75, 0.10, -0.80, 0.60, -0.83, 1.02, 0.14, 0.09], [0.05, 0.25, -0.20, 0.55, -0.29, 0.80, 0.11, 0.07], [0.12, 0.25, -0.05, 0.65, -0.10, 0.95, 0.11, 0.07],
		[0.20, 0.25, 0.15, 0.70, 0.13, 1.04, 0.11, 0.07], [0.28, 0.25, 0.36, 0.70, 0.39, 1.02, 0.11, 0.07], [0.35, 0.25, 0.54, 0.65, 0.62, 0.92, 0.11, 0.07],
		[0.42, 0.22, 0.70, 0.50, 0.81, 0.76, 0.11, 0.07], [0.45, 0.18, 0.85, 0.35, 1.00, 0.56, 0.11, 0.07]],
	53: [[-0.56, 0.05, -0.30, 1.35, 0.50, 1.70, 0.38, 0.16], [0.50, 1.70, 0.62, 1.55, 0.48, 1.25, 0.16, 0.10], [-0.85, 0.10, -0.95, 0.35, -1.0, 0.62, 0.14, 0.09]],
	54: [[-1.0, 0.05, -0.30, 0.95, 0.39, 2.00, 0.24, 0.13], [0.40, 0.20, 0.52, 0.80, 0.62, 1.35, 0.15, 0.10], [0.30, 1.70, 0.20, 1.10, 0.10, 0.40, 0.09, 0.12]],
	55: [[-0.15, 0.05, -0.50, 0.30, -0.42, 0.92, 0.15, 0.09], [0.0, 0.05, -0.10, 0.60, 0.02, 1.20, 0.15, 0.09], [0.15, 0.05, 0.42, 0.60, 0.48, 1.45, 0.15, 0.10], [0.06, 0.05, 1.05, 0.10, 0.93, 1.70, 0.20, 0.12]],
	56: [[-0.80, 0.0, -0.85, 1.35, 0.0, 1.85, 0.24, 0.20], [0.0, 1.85, 0.85, 1.95, 1.0, 1.10, 0.20, 0.17], [1.0, 1.10, 1.10, 0.60, 1.02, 0.05, 0.17, 0.20]],
	57: [[-0.70, 0.05, -1.15, 1.20, -0.64, 1.86, 0.26, 0.20], [-0.64, 1.86, -0.40, 2.05, -0.10, 1.88, 0.20, 0.17], [0.80, 0.10, 1.05, 0.60, 1.10, 1.10, 0.18, 0.12], [-0.1, 0.1, 0.25, 0.65, 0.60, 0.1, 0.30, 0.25]],
	58: [[-0.35, 0.05, -0.38, 1.20, -0.08, 2.15, 0.22, 0.13], [-0.38, 0.80, -0.55, 1.20, -0.58, 1.60, 0.12, 0.09], [-0.30, 0.90, 0.0, 1.15, 0.11, 1.42, 0.12, 0.09], [0.45, 0.10, 0.85, 0.45, 1.18, 0.95, 0.15, 0.10]],
	59: [[0.05, 0.05, 0.12, 0.90, 0.35, 1.70, 0.24, 0.14], [-0.40, 0.10, -0.75, 0.30, -0.90, 0.72, 0.16, 0.10], [0.2, 0.2, 0.7, 0.35, 1.0, 0.1, 0.14, 0.09]],
	60: [[-0.30, 0.10, -0.85, 1.40, -0.10, 2.25, 0.25, 0.14], [0.35, 0.15, 1.30, 0.20, 1.22, 0.95, 0.22, 0.18], [1.22, 0.95, 1.10, 1.45, 0.62, 1.32, 0.18, 0.12]],
	62: [[-0.95, 0.10, -1.05, 1.40, -0.93, 2.40, 0.16, 0.08], [-0.60, 0.30, -0.70, 1.20, -0.62, 1.95, 0.16, 0.08], [-0.10, 0.30, -0.05, 1.00, 0.05, 1.70, 0.16, 0.08], [0.30, 0.20, 0.42, 1.10, 0.38, 2.05, 0.15, 0.08], [0.80, 0.10, 0.95, 0.50, 1.02, 1.05, 0.15, 0.08]],
	63: [[-0.85, 0.10, -1.20, 1.50, -1.08, 2.55, 0.18, 0.10], [-0.60, 0.20, -0.80, 1.10, -0.68, 1.85, 0.15, 0.09], [0.45, 0.20, 0.65, 0.95, 0.60, 1.70, 0.14, 0.08], [0.85, 0.10, 1.32, 1.40, 1.15, 2.65, 0.19, 0.11]],
}
const PODS_OF_CAP := [[-0.25, 0.05, -0.10, 0.90, -0.30, 1.95, 0.22, 0.15], [0.30, 0.05, 0.10, 0.90, 0.32, 1.95, 0.20, 0.14], [-0.75, 1.95, -0.85, 1.55, -0.72, 1.15, 0.09, 0.05], [0.80, 0.05, 0.75, 0.40, 0.90, 0.80, 0.14, 0.08]]

# [[kind, mesh arrays]] in the frame of the growth's megatile (its first cell's corner).
static func pod(id: int, seed: int) -> Array:
	var rng := Kit.seeded_rng(seed, 0, 61)
	var cap := id >= 89 and id <= 97
	var limbs: Array = PODS_OF_CAP if cap else PODS.get(id, PODS[59 if id == 61 or id == 64 else 55 + posmod(id, 5)])
	var sts := {&"light": Kit.new_st(), &"dark": Kit.new_st(), &"thread": Kit.new_st(), &"egg": Kit.new_st()}
	var right := Vector3(0.7071, 0.0, -0.7071)
	var front := Vector3(0.7071, 0.0, 0.7071)
	var c := Vector3(1.0, 0.0, 1.0)
	var tips: Array = []
	for l: Array in limbs:
		var w := rng.randf_range(-0.12, 0.12)
		var a := c + right * float(l[0]) + Vector3(0, l[1], 0) + front * w
		var b := c + right * float(l[2]) + Vector3(0, l[3], 0) + front * (w + 0.08)
		var e := c + right * float(l[4]) + Vector3(0, l[5], 0) + front * w
		var pts: Array = []
		var radii: Array = []
		for i in 12:
			var u := float(i) / 11.0
			pts.append(a.lerp(b, u).lerp(b.lerp(e, u), u))
			radii.append(lerpf(float(l[6]), float(l[7]), u) * (1.0 if i % 2 == 0 else 0.88))
		Kit._limb(sts[&"light"], pts, radii, 8)
		RemakeMeshKit.add_blob(sts[&"light"], e, Vector3.ONE * float(l[7]) * 1.12, rng, 1, 0.08)
		tips.append(e)
	for k in 9:   # the heap of coils they grow from
		var th := TAU * (float(k) + rng.randf()) / 9.0
		var p := c + Vector3(cos(th), 0.0, sin(th)) * rng.randf_range(0.30, 0.62)
		var q := p + Vector3(-sin(th), 0.0, cos(th)) * rng.randf_range(0.3, 0.5) + Vector3(cos(th), 0.0, sin(th)) * rng.randf_range(-0.1, 0.2)
		var pts: Array = []
		var radii: Array = []
		for i in 6:
			var u := float(i) / 5.0
			pts.append(p.lerp(q, u) + Vector3(0, 0.05 + rng.randf_range(0.10, 0.26) * sin(PI * u), 0))
			radii.append(rng.randf_range(0.10, 0.15) * (0.6 + 0.4 * sin(PI * u)))
		Kit._limb(sts[&"dark" if k % 3 == 0 else &"light"], pts, radii, 6)
	RemakeMeshKit.add_blob(sts[&"dark"], c + Vector3(0, 0.08, 0), Vector3(0.62, 0.34, 0.62), rng, 2, 0.15)
	for k in rng.randi_range(1, 3):   # clutches of eggs
		var at := c + right * rng.randf_range(-0.6, 0.6) + front * rng.randf_range(0.35, 0.6) + Vector3(0, 0.22, 0)
		for i in 7:
			RemakeMeshKit.add_blob(sts[&"egg"], at + Vector3(rng.randf_range(-0.10, 0.10), rng.randf_range(-0.05, 0.11), rng.randf_range(-0.10, 0.10)), Vector3.ONE * rng.randf_range(0.055, 0.085), rng, 1, 0.05)
	if cap:
		for i in 11:
			var th := TAU * float(i) * 0.382
			var rr := 0.20 * sqrt(float(i))
			var at := c + Vector3(cos(th) * rr, 2.02 + rng.randf_range(-0.06, 0.08), sin(th) * rr)
			Kit._limb(sts[&"dark"], [at - Vector3(0, 0.22, 0), at, at + Vector3(0, 0.10, 0)], [0.05, 0.17, 0.155], 8)
			RemakeMeshKit.add_blob(sts[&"egg"], at + Vector3(0, 0.07, 0), Vector3(0.14, 0.07, 0.14), rng, 1, 0.05)
	elif tips.size() > 1:
		Kit._tube(sts[&"thread"], tips[0], tips[1] - tips[0], (tips[0] as Vector3).distance_to(tips[1]), 0.010, 0.010)
	return _parts(sts)
