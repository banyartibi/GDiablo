class_name RemakePieceDressing
extends RefCounted

# Plan item 114: what the original paints on its level pieces and the engine knows nothing about: fallen stones, hangings, props, walls
# that came down. Only the pieces' numbers and how much lies on each are kept here, measured on 2026-12-27 from the player's own data.
# dress() writes it into the level's cells: "rubble" (1 to 10, Kit.build_rubble()), "wall_thing" and "wall_variant" (as in
# cathedral_tiles.gd and piece_structure.gd). Blood and damp are in cathedral_blood.gd; pieces that are solid because of what stands on
# them are in piece_structure.gd THINGS.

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
	if stones.is_empty() and walls.is_empty():
		return
	for i in mini(cells.size(), pieces.size()):
		var p := pieces[i]
		var lies: bool = stones.has(p)
		var hangs: bool = walls.has(p)
		if not lies and not hangs:
			continue
		var c := (cells[i] as Dictionary).duplicate()   # the Cathedral's cells are rows of a constant table
		if lies:
			c["rubble"] = stones[p]
		if hangs:
			c.merge(walls[p], true)
		cells[i] = c
