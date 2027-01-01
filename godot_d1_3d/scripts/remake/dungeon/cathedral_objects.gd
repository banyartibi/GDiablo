class_name RemakeCathedralObjects
extends RefCounted

# Which Definitive model draws each engine object, in which state and turned which way (plan item 94). Data only: the dungeon layer
# places what look_of() says.
#
# Keys are the engine's _object_id integers (DevilutionX/Source/objdat.h, the order of AllObjects[] in objdat.cpp), the "type" field
# of DiabloBridge.get_active_objects(). The picture frame ("anim_frame", from 1) says the rest, as it does in the original: chests,
# books, racks and bookcases have pictures for both directions, story books for three colours, bodies one picture per pose.
# The bridge's is_open is not used: it calls a closed chest open when it faces the other way.

# A rule is a list of [from this frame, state, turn in degrees (, another kind)]; the last one that has been reached counts.
const STILL := [[1, 0, 0.0]]
const TWO := [[1, 0, 0.0], [2, 1, 0.0]]                                                  # whole / used, broken, thrown over
const CHEST := [[1, 0, 0.0], [2, 1, 0.0], [4, 0, 90.0], [5, 1, 90.0]]
const BOOK := [[1, 0, 0.0], [2, 1, 0.0], [3, 2, 0.0], [4, 0, -90.0], [5, 1, -90.0], [6, 2, -90.0]]   # closed, open, taken
const QUEST_BOOK := [[1, 0, 0.0], [2, 1, 0.0], [3, 6, 0.0], [4, 0, -90.0], [5, 1, -90.0], [6, 6, -90.0]]
const STORY := [[1, 0, -90.0], [2, 1, -90.0], [3, 2, -90.0], [4, 3, -90.0], [5, 4, -90.0], [6, 5, -90.0]]      # three covers, closed / open
const CRYPT_BOOK := [[1, 0, 0.0], [2, 1, 0.0], [3, 2, 0.0], [4, 3, 0.0], [5, 4, 0.0], [6, 5, 0.0]]
const RACK := [[1, 0, 0.0], [2, 1, 0.0], [3, 0, -90.0], [4, 1, -90.0]]
const SHELF := [[1, 1, 0.0], [2, 1, -90.0], [3, 0, 0.0], [4, 0, -90.0], [5, 1, 0.0, &"low_shelf"], [6, 1, -90.0, &"low_shelf"], [7, 0, 0.0, &"low_shelf"],
	[8, 0, -90.0, &"low_shelf"]]
const BANNERS := [[1, 0, 0.0], [2, 0, -45.0], [3, 0, 45.0]]
const EIGHT_WAYS := [[1, 0, 0.0], [2, 0, -45.0], [3, 0, -90.0], [4, 0, -135.0], [5, 0, 180.0], [6, 0, 135.0], [7, 0, 90.0], [8, 0, 45.0]]
const CIRCLES := [[1, 0, 0.0], [2, 1, 0.0], [3, 0, 0.0, &"circle_rings"], [4, 1, 0.0, &"circle_rings"]]
const MEN := [[1, 0, 0.0], [2, 0, 0.0, &"impaled_2"], [3, 0, 0.0, &"impaled_3"], [4, 0, 0.0, &"impaled_4"]]
const WOMEN := [[1, 0, 0.0], [2, 0, 0.0, &"impaled_6"], [3, 0, 0.0, &"impaled_7"]]
const TORN := [[1, 0, 0.0], [2, 0, 0.0, &"torn_2"], [3, 0, 0.0, &"torn_3"], [4, 0, 0.0, &"torn_4"], [5, 0, 0.0, &"torn_5"], [6, 0, 0.0, &"torn_6"]]

## Break in a burst of fire: OBJ_BARRELEX, OBJ_PODEX, OBJ_URNEX.
const EXPLOSIVE := [58, 100, 102]

const BY_TYPE := {
	0: {"kind": &"brazier"},                              # OBJ_L1LIGHT, the Cathedral's fire on a pole
	1: {"kind": &"door"},                                 # OBJ_L1LDOOR (nw edge of its cell)
	2: {"kind": &"door"},                                 # OBJ_L1RDOOR (ne edge)
	3: {"kind": &"skull_fire"},                           # OBJ_SKFIRE (skeleton room)
	4: {"kind": &"lever", "rule": TWO},                   # OBJ_LEVER
	5: {"kind": &"chest_small", "rule": CHEST},           # OBJ_CHEST1
	6: {"kind": &"chest_iron", "rule": CHEST},            # OBJ_CHEST2
	7: {"kind": &"chest_large", "rule": CHEST},           # OBJ_CHEST3
	8: {"kind": &"candle_stand"},                         # OBJ_CANDLE1 (no picture of its own)
	9: {"kind": &"candle_stand"},                         # OBJ_CANDLE2
	10: {"kind": &"candle_stand"},                        # OBJ_CANDLEO (no picture of its own)
	11: {"kind": &"banner", "rule": BANNERS},             # OBJ_BANNERL, M, R (skeleton room)
	12: {"kind": &"banner", "rule": BANNERS},
	13: {"kind": &"banner", "rule": BANNERS},
	14: {"kind": &"skull_pile"},                          # OBJ_SKPILE
	15: {"kind": &"impaled_skeleton"},                    # OBJ_SKSTICK1..5 (no pictures of their own)
	16: {"kind": &"impaled_skeleton"},
	17: {"kind": &"impaled_skeleton"},
	18: {"kind": &"impaled_skeleton"},
	19: {"kind": &"impaled_skeleton"},
	20: {"kind": &"crucifix", "rule": TWO},               # OBJ_CRUX1..3: the cross faces us, the lower left, the lower right
	21: {"kind": &"crucifix", "rule": [[1, 0, -45.0], [2, 1, -45.0]]},
	22: {"kind": &"crucifix", "rule": [[1, 0, 45.0], [2, 1, 45.0]]},
	23: {"kind": &"stone_stand"},                         # OBJ_STAND
	24: {"kind": &"angel_statue"},                        # OBJ_ANGEL
	25: {"kind": &"book_bone", "rule": BOOK},             # OBJ_BOOK2L
	26: {"kind": &"burning_cross"},                       # OBJ_BCROSS
	27: {"kind": &"chained_body"},                        # OBJ_NUDEW2R
	28: {"kind": &"skull_lever", "rule": TWO},            # OBJ_SWITCHSKL
	29: {"kind": &"impaled_1", "rule": MEN},              # OBJ_TNUDEM1..4
	30: {"kind": &"impaled_1", "rule": MEN},
	31: {"kind": &"impaled_1", "rule": MEN},
	32: {"kind": &"impaled_1", "rule": MEN},
	33: {"kind": &"impaled_5", "rule": WOMEN},            # OBJ_TNUDEW1..3
	34: {"kind": &"impaled_5", "rule": WOMEN},
	35: {"kind": &"impaled_5", "rule": WOMEN},
	36: {"kind": &"torn_1", "rule": TORN},                # OBJ_TORTURE1..5
	37: {"kind": &"torn_1", "rule": TORN},
	38: {"kind": &"torn_1", "rule": TORN},
	39: {"kind": &"torn_1", "rule": TORN},
	40: {"kind": &"torn_1", "rule": TORN},
	41: {"kind": &"book_bone", "rule": BOOK},             # OBJ_BOOK2R
	42: {"kind": &"door"},                                # OBJ_L2LDOOR (Catacombs)
	43: {"kind": &"door"},                                # OBJ_L2RDOOR
	44: {"kind": &"torch_wall"},                          # OBJ_TORCHL, OBJ_TORCHR: a long torch leaning from the wall
	45: {"kind": &"torch_wall"},
	46: {"kind": &"torch_bracket"},                       # OBJ_TORCHL2, OBJ_TORCHR2: a short one on an iron plate
	47: {"kind": &"torch_bracket"},
	48: {"kind": &"sarcophagus", "rule": TWO},            # OBJ_SARC
	49: {"kind": &"flame_hole", "rule": TWO},             # OBJ_FLAMEHOLE
	50: {"kind": &"lever", "rule": TWO},                  # OBJ_FLAMELVR
	51: {"kind": &"water_pool"},                          # OBJ_WATER
	52: {"kind": &"book_hands", "rule": QUEST_BOOK},      # OBJ_BOOKLVR
	53: {"kind": &"trap_hole"},                           # OBJ_TRAPL
	54: {"kind": &"trap_hole"},                           # OBJ_TRAPR
	55: {"kind": &"bookcase", "rule": SHELF},             # OBJ_BOOKSHELF
	56: {"kind": &"weapon_rack", "rule": RACK},           # OBJ_WEAPRACK
	57: {"kind": &"barrel", "rule": TWO},                 # OBJ_BARREL
	58: {"kind": &"barrel", "rule": TWO},                 # OBJ_BARRELEX (explosive)
	59: {"kind": &"shrine", "rule": [[1, 0, 0.0], [15, 1, 0.0]]},    # OBJ_SHRINEL
	60: {"kind": &"shrine", "rule": [[1, 0, -90.0], [15, 1, -90.0]]},  # OBJ_SHRINER
	61: {"kind": &"book_bone", "rule": BOOK},             # OBJ_SKELBOOK
	62: {"kind": &"bookcase", "rule": SHELF},             # OBJ_BOOKCASEL
	63: {"kind": &"bookcase", "rule": SHELF},             # OBJ_BOOKCASER
	64: {"kind": &"book_bone", "rule": BOOK},             # OBJ_BOOKSTAND
	65: {"kind": &"candle_stand"},                        # OBJ_BOOKCANDLE
	66: {"kind": &"blood_fountain"},                      # OBJ_BLOODFTN
	67: {"kind": &"beheaded_body", "rule": EIGHT_WAYS},   # OBJ_DECAP
	68: {"kind": &"chest_small", "rule": CHEST},          # OBJ_TCHEST1..3 (trapped)
	69: {"kind": &"chest_iron", "rule": CHEST},
	70: {"kind": &"chest_large", "rule": CHEST},
	71: {"kind": &"book_hands", "rule": QUEST_BOOK},      # OBJ_BLINDBOOK
	72: {"kind": &"book_hands", "rule": QUEST_BOOK},      # OBJ_BLOODBOOK
	73: {"kind": &"pedestal", "rule": [[1, 0, 0.0], [2, 1, 0.0], [3, 2, 0.0], [4, 3, 0.0]]},   # OBJ_PEDESTAL: how many blood stones lie on it
	74: {"kind": &"door"},                                # OBJ_L3LDOOR (Caves)
	75: {"kind": &"door"},                                # OBJ_L3RDOOR
	76: {"kind": &"pure_fountain"},                       # OBJ_PURIFYINGFTN
	77: {"kind": &"armor_stand", "rule": TWO},            # OBJ_ARMORSTAND
	78: {"kind": &"armor_stand", "rule": TWO},            # OBJ_ARMORSTANDN
	79: {"kind": &"goat_shrine"},                         # OBJ_GOATSHRINE
	80: {"kind": &"cauldron", "rule": [[1, 0, 0.0], [3, 1, 0.0]]},   # OBJ_CAULDRON
	81: {"kind": &"murky_fountain"},                      # OBJ_MURKYFTN
	82: {"kind": &"tear_fountain"},                       # OBJ_TEARFTN
	83: {"kind": &"altar_boy"},                           # OBJ_ALTBOY
	84: {"kind": &"circle_star", "rule": CIRCLES},        # OBJ_MCIRCLE1
	85: {"kind": &"circle_star", "rule": CIRCLES},        # OBJ_MCIRCLE2
	86: {"kind": &"book_hands", "rule": STORY},           # OBJ_STORYBOOK
	87: {"kind": &"candle_stand"},                        # OBJ_STORYCANDLE
	88: {"kind": &"book_hands", "rule": QUEST_BOOK},      # OBJ_STEELTOME
	89: {"kind": &"armor_stand", "rule": TWO},            # OBJ_WARARMOR
	90: {"kind": &"weapon_rack", "rule": RACK},           # OBJ_WARWEAP
	91: {"kind": &"burning_cross"},                       # OBJ_TBCROSS
	92: {"kind": &"weapon_rack", "rule": RACK},           # OBJ_WEAPONRACK
	93: {"kind": &"weapon_rack", "rule": RACK},           # OBJ_WEAPONRACKN
	94: {"kind": &"mushroom_patch", "rule": TWO},         # OBJ_MUSHPATCH
	95: {"kind": &"lazarus_stand", "rule": TWO},          # OBJ_LAZSTAND
	96: {"kind": &"beheaded_body", "rule": EIGHT_WAYS},   # OBJ_SLAINHERO
	97: {"kind": &"chest_large", "rule": CHEST},          # OBJ_SIGNCHEST (Ogden's sign)
	98: {"kind": &"bookcase", "rule": SHELF},             # OBJ_BOOKSHELFR
	99: {"kind": &"pod", "rule": TWO},                    # OBJ_POD, OBJ_PODEX (Hellfire's Hive)
	100: {"kind": &"pod", "rule": TWO},
	101: {"kind": &"urn", "rule": TWO},                   # OBJ_URN, OBJ_URNEX (Hellfire's Crypt)
	102: {"kind": &"urn", "rule": TWO},
	103: {"kind": &"book_crypt", "rule": CRYPT_BOOK},          # OBJ_L5BOOKS
	104: {"kind": &"crypt_lamp"},                         # OBJ_L5CANDLE
	105: {"kind": &"door"},                               # OBJ_L5LDOOR
	106: {"kind": &"door"},                               # OBJ_L5RDOOR
	107: {"kind": &"crypt_lever", "rule": TWO},           # OBJ_L5LEVER
	108: {"kind": &"crypt_sarcophagus", "rule": TWO},     # OBJ_L5SARC
}


# {"kind", "state", "turn"} of one object from get_active_objects(); {} for a type the engine does not have.
# Where a thing stands in its cell, measured on the original's pictures (owner 2026-12-23: shelves and shrine off their wall): original
# pixels to the right and down on the screen from the cell's middle; per turn where the original's two pictures differ.
const PLACE := {
	&"altar_boy": Vector2(6, -5), &"angel_statue": Vector2(11, 2), &"barrel": Vector2(-3, 3), &"blood_fountain": Vector2(-2, -6),
	&"beheaded_body": {0.0: Vector2(0, -13), -45.0: Vector2(11, -14), -90.0: Vector2(10, -10), -135.0: Vector2(8, -6), 180.0: Vector2(2, -4),
		135.0: Vector2(-6, -6), 90.0: Vector2(-10, -8), 45.0: Vector2(-9, -12)},
	&"book_bone": {0.0: Vector2(-5, 3), -90.0: Vector2(2, 5)}, &"book_hands": {0.0: Vector2(-2, 4), -90.0: Vector2(-4, 4)},
	&"bookcase": {0.0: Vector2(8, -6), -90.0: Vector2(21, -3)}, &"low_shelf": {0.0: Vector2(9, -4), -90.0: Vector2(23, -5)},
	&"shrine": {0.0: Vector2(-14, -14), -90.0: Vector2(6, -16)},
	&"burning_cross": Vector2(0, -8), &"cauldron": Vector2(-2, 3), &"chained_body": Vector2(19, -7),
	&"chest_small": {0.0: Vector2(-4, 4), 90.0: Vector2(-1, 5)}, &"chest_iron": {0.0: Vector2(2, 2), 90.0: Vector2(-6, 2)},
	&"chest_large": {0.0: Vector2(6, 3), 90.0: Vector2(-4, 1)},
	&"circle_star": Vector2(-3, -9), &"circle_rings": Vector2(-3, -9), &"crypt_lever": Vector2(0, 8), &"skull_lever": Vector2(-3, 5), &"lever": Vector2(0, 3),
	&"impaled_1": Vector2(1, 4), &"impaled_2": Vector2(-5, 9), &"impaled_3": Vector2(2, 8), &"impaled_4": Vector2(-5, 4), &"impaled_5": Vector2(-2, 5),
	&"impaled_6": Vector2(-2, 5), &"impaled_7": Vector2(-6, 3), &"lazarus_stand": Vector2(-4, -1), &"mushroom_patch": Vector2(0, -20),
	&"pure_fountain": Vector2(13, -1), &"stone_stand": Vector2(-3, 3), &"skull_pile": Vector2(0, 3), &"weapon_rack": Vector2(1, -11),
	&"torn_1": Vector2(-33, 12), &"torn_2": Vector2(-30, 1), &"torn_3": Vector2(-1, 16), &"torn_4": Vector2(0, 12), &"torn_5": Vector2(-31, 11), &"torn_6": Vector2(4, 16),
}
# Things that stand with their back to a wall, and how far their back is from their middle. The original paints them against its walls;
# ours are thinner, so the thing moves on until it touches (back_to_wall).
const BACK := {&"bookcase": 0.217, &"low_shelf": 0.157, &"shrine": 0.236}

# The shift in the cell, in cells along x and z.
static func shift_of(kind: StringName, turn: float) -> Vector2:
	var at: Variant = PLACE.get(kind, Vector2.ZERO)
	var px: Vector2 = at if at is Vector2 else (at as Dictionary).get(turn, Vector2.ZERO)
	return Vector2(px.x / 64.0 + px.y / 32.0, px.y / 32.0 - px.x / 64.0)

# The place of a thing's middle in the world, x and z. `wall_at`: true when (cell, edge &"nw" | &"ne") is a wall.
static func place_of(kind: StringName, turn: float, cell: Vector2i, wall_at: Callable, wall_thickness: float) -> Vector2:
	var mid := Vector2(cell) + Vector2(0.5, 0.5)
	if BACK.has(kind):
		if turn == 0.0 and wall_at.call(cell + Vector2i(-1, 0), &"nw"):
			return Vector2(float(cell.x) - 1.0 + wall_thickness + float(BACK[kind]), mid.y)
		if turn == -90.0 and wall_at.call(cell + Vector2i(0, -1), &"ne"):
			return Vector2(mid.x, float(cell.y) - 1.0 + wall_thickness + float(BACK[kind]))
	return mid + shift_of(kind, turn)

static func look_of(obj: Dictionary) -> Dictionary:
	var entry: Dictionary = BY_TYPE.get(int(obj.get("type", -1)), {})
	if entry.is_empty():
		return {}
	if entry["kind"] == &"door":
		return {"kind": &"door", "state": 1 if bool(obj.get("is_open", false)) else 0, "turn": 0.0}
	var frame := maxi(int(obj.get("anim_frame", 1)), 1)
	var hit: Array = (entry.get("rule", STILL) as Array)[0]
	for r: Array in entry.get("rule", STILL):
		if frame >= int(r[0]):
			hit = r
	return {"kind": hit[3] if hit.size() > 3 else entry["kind"], "state": int(hit[1]), "turn": float(hit[2])}
