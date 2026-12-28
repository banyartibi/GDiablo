extends RefCounted

## What the map is made of (plan item 147): floor, water, walls, doors, grates, columns, worked out from the numbers the engine
## gives for its 40 x 40 places (get_map_level). A place is two cells of the level wide; all points are in places, and a wall
## runs along whole numbers. Nothing is drawn here.

const SIDE := 40
const NUMBERS := 3                # of a place: what stands there, how, how well it is known

## AutomapTile::Types in automap.cpp.
enum Type {NONE, DIAMOND, VERTICAL, HORIZONTAL, CROSS, FENCE_VERTICAL, FENCE_HORIZONTAL, CORNER, CAVE_HORIZONTAL_CROSS, CAVE_VERTICAL_CROSS,
	CAVE_HORIZONTAL, CAVE_VERTICAL, CAVE_CROSS, BRIDGE, RIVER}
## AutomapTile::Flags there.
enum Flag {VERTICAL_DOOR = 1, HORIZONTAL_DOOR = 2, VERTICAL_ARCH = 4, HORIZONTAL_ARCH = 8, VERTICAL_GRATE = 16, HORIZONTAL_GRATE = 32, DIRT = 64, STAIRS = 128}

const TOLD := 2                   # how well: a shrine or a scroll has shown it, he was not there
const CATACOMBS := 2              # dungeon_type
const SAME_STAIRS := 2.5          # places: ways of one kind this close are one stair

const ALONG_X := [Type.HORIZONTAL, Type.FENCE_HORIZONTAL, Type.CROSS, Type.CAVE_VERTICAL_CROSS]
const ALONG_Y := [Type.VERTICAL, Type.FENCE_VERTICAL, Type.CROSS, Type.CAVE_HORIZONTAL_CROSS]
const FAR_X := [Type.CAVE_HORIZONTAL, Type.CAVE_HORIZONTAL_CROSS, Type.CAVE_CROSS]
const FAR_Y := [Type.CAVE_VERTICAL, Type.CAVE_VERTICAL_CROSS, Type.CAVE_CROSS]

var ground: Array[Vector2i] = []
var water: Array[Vector2i] = []
var bridges: Array[Vector2i] = []
var walls := []                   # [from, to]
var told := []                    # the same, where he was not himself
var doors := []
var grates := []
var columns: Array[Vector2] = []

var _cells: PackedByteArray
var _at_walls := {}               # Vector2i: the corners of places that a wall touches
var _middle := 0.5                # of a wall: where its door is
var _lines := {}                  # [runs along y, its place across, told] -> the parts of it


func _init(cells: PackedByteArray, kind := 1) -> void:
	_cells = cells
	_middle = 0.0 if kind == CATACOMBS else 0.5
	if cells.size() < SIDE * SIDE * NUMBERS:
		return
	for y in SIDE:
		for x in SIDE:
			if known(x, y):
				_place(x, y)
	_join()


## Whether he has seen this place, or been shown it.
func known(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < SIDE and y < SIDE and _cells[(y * SIDE + x) * NUMBERS + 2] > 0


## Whether the floor goes on at this corner of four places, or ends at a wall there; otherwise he has not seen how it goes on.
func ends_well(corner: Vector2i) -> bool:
	return corner in _at_walls or (_is_open(corner.x - 1, corner.y - 1) and _is_open(corner.x, corner.y - 1) and _is_open(corner.x - 1, corner.y) and _is_open(corner.x, corner.y))


func _is_open(x: int, y: int) -> bool:
	return known(x, y) and not _cells[(y * SIDE + x) * NUMBERS + 1] & Flag.DIRT


## How much water there is round this corner of four places, 0 to 1.
func wet(corner: Vector2i) -> float:
	var round_it := [corner, corner - Vector2i(1, 0), corner - Vector2i(0, 1), corner - Vector2i(1, 1)]
	return smoothstep(0.1, 0.8, round_it.reduce(func(sum: float, at: Vector2i) -> float: return sum + (0.25 if _is_wet(at) else 0.0), 0.0))


func _is_wet(at: Vector2i) -> bool:
	return known(at.x, at.y) and _cells[(at.y * SIDE + at.x) * NUMBERS] >= Type.BRIDGE


func _place(x: int, y: int) -> void:
	var i := (y * SIDE + x) * NUMBERS
	var type := _cells[i]
	var flags := _cells[i + 1]
	var by_hearsay := _cells[i + 2] == TOLD
	if type == Type.BRIDGE:
		bridges.append(Vector2i(x, y))
	elif type >= Type.RIVER:
		water.append(Vector2i(x, y))
	elif not flags & Flag.DIRT:
		ground.append(Vector2i(x, y))
	if type == Type.DIAMOND:
		columns.append(Vector2(x, y))
	if type in ALONG_Y:
		_wall(true, x, y, flags, Flag.VERTICAL_DOOR, Flag.VERTICAL_ARCH, Flag.VERTICAL_GRATE, by_hearsay)
	if type in ALONG_X:
		_wall(false, y, x, flags, Flag.HORIZONTAL_DOOR, Flag.HORIZONTAL_ARCH, Flag.HORIZONTAL_GRATE, by_hearsay)
	# the walls on a cave's far edges: the flags are the other way round there, and they have no arches
	if type in FAR_X:
		_wall(false, y + 1, x, flags, Flag.VERTICAL_DOOR, 0, 0, by_hearsay)
	if type in FAR_Y:
		_wall(true, x + 1, y, flags, Flag.HORIZONTAL_DOOR, 0, 0, by_hearsay)


## One place long. `across`: where it stands, `from`: where it begins.
func _wall(along_y: bool, across: int, from: int, flags: int, door: int, arch: int, grate: int, by_hearsay: bool) -> void:
	var parts: Array = _lines.get_or_add([along_y, across, by_hearsay], [])
	for end in [from, from + 1]:
		_at_walls[Vector2i(_point(along_y, across, end))] = true
	if flags & door:
		if _middle > 0.0:
			parts.append(Vector2(from, from + _middle - 0.25))
		parts.append(Vector2(from + _middle + 0.25, from + 1))
		doors.append([_point(along_y, across, from + _middle - 0.25), _point(along_y, across, from + _middle + 0.25)])
	if flags & grate:
		grates.append([_point(along_y, across, from), _point(along_y, across, from + 1)])
	elif flags & arch:
		var at := _point(along_y, across, from)
		if not at in columns:
			columns.append(at)
	elif not flags & door:
		parts.append(Vector2(from, from + 1))


static func _point(along_y: bool, across: float, along: float) -> Vector2:
	return Vector2(across, along) if along_y else Vector2(along, across)


## Parts of one wall that touch are one line: no seams, and far less to draw.
func _join() -> void:
	for line: Array in _lines:
		var parts: Array = _lines[line]
		parts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var into: Array = told if line[2] else walls
		var now := Vector2(-1, -1)
		for p: Vector2 in parts:
			if p.x > now.y:
				if now.y >= 0.0:
					into.append([_point(line[0], line[1], now.x), _point(line[0], line[1], now.y)])
				now = p
			else:
				now.y = maxf(now.y, p.y)
		if now.y >= 0.0:
			into.append([_point(line[0], line[1], now.x), _point(line[0], line[1], now.y)])
	_lines.clear()


## The engine has a way out in each cell of a stair; the map one mark for all of them, in their middle.
static func gather(ways: Array) -> Array:
	var out := []
	for w: Dictionary in ways:
		var mine := out.filter(func(o): return o["msg"] == w["msg"] and o.get("target_level", 0) == w.get("target_level", 0) \
				and o["cells"].any(func(c): return c.distance_to(w["at"]) <= SAME_STAIRS))
		if mine.is_empty():
			var fresh := w.duplicate()
			fresh["cells"] = [w["at"]]
			out.append(fresh)
		else:
			mine[0]["cells"].append(w["at"])
	for o: Dictionary in out:
		o["at"] = o["cells"].reduce(func(sum, c): return sum + c, Vector2.ZERO) / o["cells"].size()
	return out
