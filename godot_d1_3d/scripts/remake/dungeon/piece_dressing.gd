class_name RemakePieceDressing
extends RefCounted

# Plan item 114: what the original paints on its level pieces and the engine knows nothing about: fallen stones, hangings, props, walls
# that came down. Only the pieces' numbers and how much lies on each are kept here, measured on 2026-12-27 from the player's own data.
# dress() writes it into the level's cells: "rubble" (1 to 10, Kit.build_rubble()), "wall_thing" and "wall_variant" (as in
# cathedral_tiles.gd and piece_structure.gd). Blood and damp are in cathedral_blood.gd; pieces that are solid because of what stands on
# them are in piece_structure.gd THINGS. Plan item 118: "bones" (1 to 10, Kit.build_bones()) and "inlay" (Kit.build_inlay()), which stand
# only in the Chamber of Bone.

const GRID := 112

# theme -> piece -> how much of its floor lies under stones, in tenths
const RUBBLE := {
	&"cathedral": {243: 3, 245: 6, 247: 6, 248: 3, 249: 9, 250: 3, 252: 8, 254: 9, 256: 6, 260: 3, 266: 8, 267: 9, 268: 3,
		282: 5, 283: 7, 285: 9, 286: 9, 287: 10, 288: 9, 290: 2, 291: 6, 292: 3, 293: 8},
	&"catacombs": {286: 8, 287: 5, 288: 4, 289: 2, 290: 3, 292: 1, 293: 3, 294: 10, 295: 6, 296: 5, 297: 5, 298: 8, 299: 5, 300: 2, 301: 2,
		302: 9, 303: 6, 304: 6, 305: 3, 306: 4, 307: 7, 308: 3, 309: 7, 310: 5, 311: 3, 312: 5, 313: 7, 314: 3, 315: 3, 316: 3, 317: 3,
		319: 3, 320: 1, 321: 2, 446: 1, 450: 1, 455: 1, 459: 1, 462: 6, 463: 2, 464: 10, 465: 1, 466: 9, 468: 3, 469: 3, 471: 9, 472: 2, 473: 9, 474: 2,
		475: 3, 476: 2, 477: 5, 478: 8, 480: 3, 481: 4, 482: 4, 483: 10, 484: 7, 485: 5, 487: 2, 491: 3, 493: 8, 494: 10, 495: 3, 496: 9,
		497: 5, 499: 9, 500: 3, 501: 2, 502: 6, 505: 3},
	&"crypt": {463: 5, 464: 8, 480: 3, 513: 3, 515: 2, 517: 4, 519: 2, 521: 3, 523: 2, 530: 5, 531: 3, 545: 7, 546: 3, 547: 3},
}

# theme -> piece -> how thick the bones lie on its floor
const BONES := {
	&"catacombs": {170: 8, 172: 9, 174: 6, 176: 10, 178: 10, 180: 7, 184: 10, 187: 10, 188: 10, 191: 6, 192: 10, 195: 8, 196: 8, 197: 8, 198: 9, 199: 8, 200: 10,
		201: 10, 202: 10, 203: 10, 204: 10, 205: 8, 206: 9, 207: 9, 208: 8, 209: 9, 210: 9, 211: 10, 212: 10, 213: 8, 214: 8, 215: 10, 216: 10, 217: 10,
		218: 8, 219: 7, 220: 9, 221: 7, 222: 9, 223: 8, 224: 7, 225: 7, 226: 8, 227: 10, 228: 10, 229: 9, 230: 10, 231: 10, 232: 9},
}

# theme -> the frame in the floor: its pieces -> the place in it. Two megatiles are straight pieces that make it longer.
const INLAYS := {
	&"catacombs": {330: Vector2i(0, 0), 331: Vector2i(1, 0), 346: Vector2i(2, 0), 347: Vector2i(3, 0),
		332: Vector2i(0, 1), 333: Vector2i(1, 1), 348: Vector2i(2, 1), 349: Vector2i(3, 1),
		322: Vector2i(0, 2), 323: Vector2i(1, 2), 338: Vector2i(2, 2), 339: Vector2i(3, 2),
		324: Vector2i(0, 3), 325: Vector2i(1, 3), 340: Vector2i(2, 3), 341: Vector2i(3, 3),
		326: Vector2i(0, 1), 327: Vector2i(1, 1), 328: Vector2i(0, 2), 329: Vector2i(1, 2),
		342: Vector2i(2, 1), 343: Vector2i(3, 1), 344: Vector2i(2, 2), 345: Vector2i(3, 2)},
}

# theme -> piece -> what its wall is or has. A tapestry's two halves are two megatiles, 90 then 89 along y and 91 then 92 along x
# (drlg_l1.cpp Substitution()): it hangs at the end of the first one's second cell.
const COLLAPSED := {"wall_variant": &"collapsed"}
const WALLS := {
	&"cathedral": {184: {"wall_thing": &"tapestry"}, 186: {"wall_thing": &"tapestry"}, 238: {"wall_thing": &"dead_torch"}, 240: {"wall_thing": &"dead_torch"},
		244: {"wall_thing": &"wall_breach"}, 255: {"wall_thing": &"wall_breach"}, 259: {"wall_thing": &"wall_breach"}, 257: {"wall_thing": &"shoring"}},
	&"catacombs": {294: COLLAPSED, 298: COLLAPSED, 302: COLLAPSED, 477: COLLAPSED, 481: COLLAPSED, 483: COLLAPSED, 493: COLLAPSED, 494: COLLAPSED, 497: COLLAPSED},
}


static func dress(cells: Array, pieces: PackedInt32Array, theme: StringName) -> void:
	var stones: Dictionary = RUBBLE.get(theme, {})
	var walls: Dictionary = WALLS.get(theme, {})
	var bones: Dictionary = BONES.get(theme, {})
	var frames: Dictionary = INLAYS.get(theme, {})
	if stones.is_empty() and walls.is_empty() and bones.is_empty() and frames.is_empty():
		return
	for i in mini(cells.size(), pieces.size()):
		var p := pieces[i]
		var lies: bool = stones.has(p)
		var hangs: bool = walls.has(p)
		var plain := not lies and not hangs
		if plain and not bones.has(p) and not frames.has(p):
			continue
		var c := (cells[i] as Dictionary).duplicate()   # the Cathedral's cells are rows of a constant table
		if lies:
			c["rubble"] = stones[p]
		if hangs:
			c.merge(walls[p], true)
		if bones.has(p):
			c["bones"] = bones[p]
		if frames.has(p):
			c["inlay"] = frames[p]
		cells[i] = c
