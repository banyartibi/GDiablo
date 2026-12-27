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

static var _map: ImageTexture
static var picture: Image          # what the map holds


static func floor_of(piece: int) -> float:
	return 1.0 if piece >= ROOM[0] and piece <= ROOM[1] else float(FLOOR.get(piece, 0.0))


static func wall_of(piece: int) -> float:
	return 1.0 if piece >= ROOM[0] and piece <= ROOM[1] else float(WALL.get(piece, 0.0))


# The bloody cells of a level (Vector2i -> true) from its 112 x 112 pieces; map() holds how much from here on. r: the floor's,
# carried one cell past the room so that the filtered map does not thin out along its walls; g: the walls', as it is.
static func lay(pieces: PackedInt32Array) -> Dictionary:
	var out := {}
	var img := Image.create_empty(GRID, GRID, false, Image.FORMAT_RG8)
	if pieces.size() >= GRID * GRID:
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
