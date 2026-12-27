extends RefCounted

# Plan item 101: the blood on the Cathedral's stone, where the original's own pieces have it: the Butcher's room lies under
# it wall to wall, with splashes up its walls, and here and there a floor has a patch (owner 2026-12-24: "A Butcher barlang
# padlója eredetileg tiszta vér"). Only the pieces' numbers and how much of each is bloody are kept here, measured on
# 2026-12-24 from the player's own data: a piece counts when over 4 % of its floor or 3 % of its wall is red.
#
# lay() turns a level's pieces into a map, one texel per cell, and says which cells have any. Those cells' floor and walls take
# the gory twin of their material (Kit.gory), which reads the map; all others stay as they were and pay nothing for it.

const GRID := 112
const ROOM := [355, 390]          # the Butcher's room, floors and walls
const FLOOR := {208: 0.55, 213: 0.95, 215: 0.80, 216: 0.80, 217: 0.80, 218: 0.80, 222: 0.72, 223: 0.72, 197: 0.62, 407: 0.95}
const WALL := {196: 0.6, 197: 0.4, 200: 0.7, 208: 0.4}
# Plan item 114: the Catacombs' floors have blood (megatiles 108 to 111) and damp (105 to 107, 112 to 115, 120 to 127) of their own.
const CATACOMBS_FLOOR := {383: 0.58, 384: 0.76, 385: 0.64, 386: 0.70, 387: 0.54, 388: 0.55, 391: 0.56, 392: 0.62, 393: 0.60, 395: 0.88}
const CATACOMBS_DAMP := {371: 0.64, 373: 0.58, 374: 0.72, 378: 0.75, 379: 0.58, 380: 0.80, 381: 0.62, 397: 0.64, 398: 0.85, 400: 0.74, 402: 0.70, 403: 0.64, 404: 0.67,
	405: 0.61, 406: 0.64, 407: 0.54, 408: 0.68, 409: 0.80, 410: 0.55, 411: 0.67, 412: 0.70, 430: 0.56, 431: 0.86, 432: 0.58, 434: 0.62, 435: 0.58, 436: 0.96,
	437: 0.54, 438: 0.66, 439: 0.98, 440: 0.78, 441: 0.91, 442: 0.59, 443: 0.78, 444: 0.80, 446: 0.66, 448: 0.54, 450: 0.54, 452: 0.64, 456: 0.77, 459: 0.58, 460: 0.61}

static var _map: ImageTexture
static var picture: Image          # what the map holds


static func floor_of(piece: int) -> float:
	return 1.0 if piece >= ROOM[0] and piece <= ROOM[1] else float(FLOOR.get(piece, 0.0))


static func wall_of(piece: int) -> float:
	return 1.0 if piece >= ROOM[0] and piece <= ROOM[1] else float(WALL.get(piece, 0.0))


# The bloody and the damp cells of a level (Vector2i -> true) from its 112 x 112 pieces; map() holds how much from here on. r: the
# floor's blood, carried one cell past the room so that the filtered map does not thin out along its walls; g: the walls', as it is;
# b: how damp the floor is.
static func lay(pieces: PackedInt32Array, theme: StringName = &"cathedral") -> Dictionary:
	var out := {}
	var img := Image.create_empty(GRID, GRID, false, Image.FORMAT_RGB8)
	if theme == &"catacombs":
		for k in mini(pieces.size(), GRID * GRID):
			var red := float(CATACOMBS_FLOOR.get(pieces[k], 0.0))
			var damp := float(CATACOMBS_DAMP.get(pieces[k], 0.0))
			if red > 0.0 or damp > 0.0:
				out[Vector2i(k % GRID, k / GRID)] = true
				img.set_pixel(k % GRID, k / GRID, Color(red, 0.0, damp))
	elif theme == &"cathedral" and pieces.size() >= GRID * GRID:
		for k in GRID * GRID:
			var f := floor_of(pieces[k])
			var w := wall_of(pieces[k])
			if f > 0.0 or w > 0.0:
				var c := Vector2i(k % GRID, k / GRID)
				out[c] = true
				img.set_pixelv(c, Color(maxf(f, img.get_pixelv(c).r), w, 0.0))
				if f >= 1.0:
					for dy in range(-1, 2):
						for dx in range(-1, 2):
							var n := Vector2i(clampi(c.x + dx, 0, GRID - 1), clampi(c.y + dy, 0, GRID - 1))
							var was := img.get_pixelv(n)
							img.set_pixelv(n, Color(1.0, was.g, 0.0))
	picture = img
	if _map == null:
		_map = ImageTexture.create_from_image(img)
	else:
		_map.update(img)
	return out


static func map() -> Texture2D:
	if _map == null:
		lay(PackedInt32Array())
	return _map
