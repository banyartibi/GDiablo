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
# Plan item 151: what lies in the Crypt's floor (remake_ring_floor.gdshader), looked up on 2026-12-29: the lava flowers, loose grit and
# broken stones, in tenths.
const CRYPT_FLOWERS := [166, 167, 168, 169, 170, 192, 195, 196, 199, 200, 254, 266, 273, 276, 281, 282, 283, 284, 285, 286, 287, 288, 290, 302, 537,
	557, 559, 561, 563, 564, 568, 578, 580, 584, 589, 592, 594, 595, 596, 597, 598, 599, 600, 601]
const CRYPT_LIT := [251, 253, 260, 263, 264, 445, 532, 533, 534, 536, 549, 550, 551]     # walls with a glow in their carvings
const CRYPT_GRIT := {324: 2, 325: 2, 329: 4, 335: 3, 337: 6, 341: 3, 345: 5, 370: 5, 404: 8, 408: 9, 409: 8, 410: 8, 411: 7, 414: 6, 415: 9, 417: 5, 418: 2, 419: 3, 421: 9,
	423: 4, 424: 5, 425: 5, 427: 4, 429: 6, 454: 5, 456: 8, 473: 6, 474: 3, 475: 5, 476: 5, 491: 7, 492: 8, 493: 8, 494: 9, 495: 5, 496: 5, 497: 5, 498: 5, 535: 4, 565: 4,
	567: 4, 587: 7, 588: 7}
const CRYPT_BROKEN := {333: 6, 343: 5, 358: 8, 359: 4, 360: 6, 361: 5, 366: 9, 367: 8, 368: 7, 381: 4, 383: 6, 384: 8, 385: 5, 432: 4, 433: 4, 441: 3, 451: 3, 452: 4,
	499: 3, 500: 3, 501: 3, 502: 3, 503: 9, 504: 4, 505: 3, 506: 3, 547: 5, 548: 6, 570: 4, 590: 5}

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
	elif theme == &"crypt":   # nothing of it is blood, so no cell takes the gory twin: the Crypt's own floor reads the map
		for k in mini(pieces.size(), GRID * GRID):
			var p := pieces[k]
			var glow := 1.0 if p in CRYPT_FLOWERS else (0.35 if p in CRYPT_LIT else 0.0)
			if glow > 0.0 or CRYPT_GRIT.has(p) or CRYPT_BROKEN.has(p):
				img.set_pixel(k % GRID, k / GRID, Color(glow, float(CRYPT_GRIT.get(p, 0)) / 10.0, float(CRYPT_BROKEN.get(p, 0)) / 10.0))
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
