class_name RemakeSilhouette
extends RefCounted

# Who stands behind a wall shows through it (remake_xray.gdshader). The walls of this look are solid since 0.2.5 (owner, 2026-12-27);
# the shapes say where everybody is. One shared material for each colour.

const SHADER := preload("res://shaders/remake/remake_xray.gdshader")
const GRID := 112
const OWN := Color(0.25, 0.55, 1.0, 0.55)              # the hero and whoever fights for him
const ENEMY := Color(0.95, 0.16, 0.10, 0.55)
const TOWNSFOLK := Color(0.90, 0.80, 0.55, 0.42)
const THING := Color(0.26, 0.26, 0.28, 0.60)           # a barrel, a chest, a book: what the hero could use (owner, 2026-12-30)
const WAY := Color(0.12, 0.32, 0.80, 0.34)             # a checkpoint that is awake: large, so no more than a shimmer
const LOOT := Color(0.50, 0.36, 0.14, 0.65)             # what lies on the floor to be taken
# The camera looks from the south at a wall of a good two cells, so one that hides somebody is in one of these cells down the picture.
const IN_FRONT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)]

static var _made := {}
const TOWN_FINE := 4       # the Town's map: so many texels for a cell, because a roof reaches over its walls
const EAVES := 2           # and so many of them

static var _walls: ImageTexture = null
static var _town: ImageTexture = null


## Only a wall in front counts (walls_are(), town_is()): not another figure, nor his own weapon, nor a tree's leaves.
static func of(color: Color, in_town := false) -> ShaderMaterial:
	var key := [color, in_town]
	if not _made.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("xray_color", color)
		m.set_shader_parameter("walls_map", _town_map() if in_town else _walls_map())
		var thing := color == THING or color == LOOT
		m.set_shader_parameter("only_in_light", thing)
		if thing:
			m.set_shader_parameter("thickness", 0.3)      # it stands nearer to the wall than a man does, and has no arms
		_made[key] = m
	return _made[key]


## The same over a glow that lies on the figure already.
static func over(glow: ShaderMaterial, shape: ShaderMaterial) -> ShaderMaterial:
	var key := [glow, shape]
	if not _made.has(key):
		var m := glow.duplicate() as ShaderMaterial
		m.next_pass = shape
		_made[key] = m
	return _made[key]


## The cells where a wall stands, 255 each: solid in the engine's map, a doorway, or one the level's builder put a wall on;
## but not a fence (see_through), which hides nobody.
static func cover_of(solidity: PackedByteArray, walls: Dictionary, see_through: Array[Vector2i] = []) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(GRID * GRID)
	if solidity.size() >= out.size():
		for i in out.size():
			if solidity[i] != 1:
				out[i] = 255
	for c: Vector2i in walls:
		if c.x >= 0 and c.y >= 0 and c.x < GRID and c.y < GRID:
			out[c.y * GRID + c.x] = 255
	for c in see_through:
		out[c.y * GRID + c.x] = 0
	return out


## Whether a wall may stand between the camera and who is in this cell; the shape itself asks the picture's depth.
static func may_hide(cell: Vector2i, cover: PackedByteArray) -> bool:
	for d in IN_FRONT:
		var c := cell + d
		if c.x >= 0 and c.y >= 0 and c.x < GRID and c.y < GRID and cover[c.y * GRID + c.x] != 0:
			return true
	return false


## The level's walls, for every shape that asks for walls only.
static func walls_are(cover: PackedByteArray) -> void:
	_walls_map().set_image(Image.create_from_data(GRID, GRID, false, Image.FORMAT_R8, cover))


## The Town's houses and walls (RemakeTownLayout.hiding_cells()).
static func town_is(cells: Array[Vector2i]) -> void:
	_town_map().set_image(town_image(cells))


static func town_image(cells: Array[Vector2i]) -> Image:
	var img := Image.create_empty(GRID * TOWN_FINE, GRID * TOWN_FINE, false, Image.FORMAT_R8)
	for c in cells:
		img.fill_rect(Rect2i(c * TOWN_FINE, Vector2i.ONE * TOWN_FINE).grow(EAVES), Color.WHITE)
	return img


static func _town_map() -> ImageTexture:
	if _town == null:
		_town = ImageTexture.create_from_image(Image.create_empty(GRID * TOWN_FINE, GRID * TOWN_FINE, false, Image.FORMAT_R8))
	return _town


static func _walls_map() -> ImageTexture:
	if _walls == null:
		_walls = ImageTexture.create_from_image(Image.create_empty(GRID, GRID, false, Image.FORMAT_R8))
	return _walls
