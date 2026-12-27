class_name RemakeEngineTables
extends RefCounted

# Engine tables the Remake heroes copy from DevilutionX, so their animation timing and weapon
# models follow the engine. Every number here is copied from the source named above it; do not
# retune by eye. Expected values are checked by test_remake_engine_tables.gd.

# HeroClass order: DevilutionX/Source/player.h:58-67 (enum class HeroClass).
const CLASSES := ["warrior", "rogue", "sorcerer", "monk", "bard", "barbarian", "warlock"]

# PlayerWeaponGraphic order: DevilutionX/Source/player.h:105-114 (enum class PlayerWeaponGraphic).
# _pgfxnum & 0xF selects the entry (player.cpp SetPlrAnims, line 2230).
const WEAPON_GFX := ["unarmed", "unarmed_shield", "sword", "sword_shield", "bow", "axe", "mace", "mace_shield", "staff"]

# PlayerArmorGraphic: DevilutionX/Source/items.cpp:144-148. Light = 0, Medium = 1 << 4, Heavy = 1 << 5.
const ARMOUR_LIGHT := 0
const ARMOUR_MEDIUM := 1
const ARMOUR_HEAVY := 2

# ItemType values: DevilutionX/Source/itemdat.h:238-254 (enum class ItemType : int8_t).
const ITEM_TYPE_NONE := -1
const ITEM_TYPE_MISC := 0
const ITEM_TYPE_SWORD := 1
const ITEM_TYPE_AXE := 2
const ITEM_TYPE_BOW := 3
const ITEM_TYPE_MACE := 4
const ITEM_TYPE_SHIELD := 5
const ITEM_TYPE_STAFF := 10

# PlayersAnimData rows, one per HeroClass: DevilutionX/Source/playerdat.cpp:116-121.
# Column order is the struct order in DevilutionX/Source/playerdat.hpp:81-136:
#   0 unarmedFrames            1 unarmedActionFrame
#   2 unarmedShieldFrames      3 unarmedShieldActionFrame
#   4 swordFrames              5 swordActionFrame
#   6 swordShieldFrames        7 swordShieldActionFrame
#   8 bowFrames                9 bowActionFrame
#  10 axeFrames               11 axeActionFrame
#  12 maceFrames              13 maceActionFrame
#  14 maceShieldFrames        15 maceShieldActionFrame
#  16 staffFrames             17 staffActionFrame
#  18 idleFrames              19 walkingFrames
#  20 blockingFrames          21 deathFrames
#  22 castingFrames           23 recoveryFrames
#  24 townIdleFrames          25 townWalkingFrames
#  26 castingActionFrame
const _ANIM_ROWS: Array = [
	[16, 9, 16, 9, 16, 9, 16, 9, 16, 11, 20, 10, 16, 9, 16, 9, 16, 11, 10, 8, 2, 20, 20, 6, 20, 8, 14], # warrior
	[18, 10, 18, 10, 18, 10, 18, 10, 12, 7, 22, 13, 18, 10, 18, 10, 16, 11, 8, 8, 4, 20, 16, 7, 20, 8, 12], # rogue
	[20, 12, 16, 9, 16, 12, 16, 12, 20, 16, 24, 16, 16, 12, 16, 12, 16, 12, 8, 8, 6, 20, 12, 8, 20, 8, 8], # sorcerer
	[12, 7, 12, 7, 16, 12, 16, 12, 20, 14, 23, 14, 16, 12, 16, 12, 13, 8, 8, 8, 3, 20, 18, 6, 20, 8, 13], # monk
	[18, 10, 18, 10, 18, 10, 18, 10, 12, 11, 22, 13, 18, 10, 18, 10, 16, 11, 8, 8, 4, 20, 16, 7, 20, 8, 12], # bard
	[16, 9, 16, 9, 16, 9, 16, 9, 16, 11, 20, 8, 16, 8, 16, 8, 16, 11, 10, 8, 2, 20, 20, 6, 20, 8, 14], # barbarian
	[20, 12, 16, 9, 16, 12, 16, 12, 20, 16, 24, 16, 16, 12, 16, 12, 16, 12, 8, 8, 6, 20, 12, 8, 20, 8, 8], # warlock: the sorcerer's
]

# Column of the frame count for each attack weapon kind; the action frame is the next column.
const _ATTACK_COL := {
	"unarmed": 0,
	"unarmed_shield": 2,
	"sword": 4,
	"sword_shield": 6,
	"bow": 8,
	"axe": 10,
	"mace": 12,
	"mace_shield": 14,
	"staff": 16,
}

# Item model per base item, keyed by IDidx (index into AllItemsList, DevilutionX/Source/itemdat.cpp:50-222).
# Two-handed means iLoc == ILOC_TWOHAND (itemdat.cpp, ItemData.iLoc); Club and Spiked Club share the club
# model; Maul has no two-handed mace model, so it uses mace.
const _ITEM_MODEL := {
	1: "sword", # Short Sword
	2: "shield_small", # Buckler
	3: "club", # Club
	4: "bow", # Short Bow
	5: "staff", # Short Staff of Mana
	6: "axe_2h", # Cleaver
	31: "sword", # Griswold's Edge
	36: "staff", # Short Staff
	37: "sword", # Sword
	38: "sword", # Dagger
	71: "shield_small", # Buckler
	72: "shield_small", # Small Shield
	73: "shield_medium", # Large Shield
	74: "shield_medium", # Kite Shield
	75: "shield_large", # Tower Shield
	76: "shield_large", # Gothic Shield
	118: "sword", # Dagger
	119: "sword", # Short Sword
	120: "sword", # Falchion
	121: "sword", # Scimitar
	122: "sword", # Claymore
	123: "sword", # Blade
	124: "sword", # Sabre
	125: "sword", # Long Sword
	126: "sword", # Broad Sword
	127: "sword", # Bastard Sword
	128: "sword_2h", # Two-Handed Sword
	129: "sword_2h", # Great Sword
	130: "axe_2h", # Small Axe
	131: "axe_2h", # Axe
	132: "axe_2h", # Large Axe
	133: "axe_2h", # Broad Axe
	134: "axe_2h", # Battle Axe
	135: "axe_2h", # Great Axe
	136: "mace", # Mace
	137: "mace", # Morning Star
	138: "mace", # War Hammer
	139: "club", # Spiked Club
	140: "club", # Club
	141: "mace", # Flail
	142: "mace", # Maul
	143: "bow", # Short Bow
	144: "bow", # Hunter's Bow
	145: "bow", # Long Bow
	146: "bow", # Composite Bow
	147: "bow", # Short Battle Bow
	148: "bow", # Long Battle Bow
	149: "bow", # Short War Bow
	150: "bow", # Long War Bow
	151: "staff", # Short Staff
	152: "staff", # Long Staff
	153: "staff", # Composite Staff
	154: "staff", # Quarter Staff
	155: "staff", # War Staff
	166: "staff", # Short Staff of Charged Bolt
}


## Animation frame counts and action frames for one hero class (PlayersAnimData, playerdat.cpp:116-121).
## Returns {idle, walk, town_idle, town_walk, recovery, block, cast, death, cast_action_frame,
## attack: {weapon_gfx_name: [frames, action_frame]}}.
static func anim_frames(hero_class: int) -> Dictionary:
	var row: Array = _ANIM_ROWS[hero_class]
	var attack := {}
	for gfx_name in _ATTACK_COL:
		var col: int = _ATTACK_COL[gfx_name]
		attack[gfx_name] = [int(row[col]), int(row[col + 1])]
	return {
		"idle": int(row[18]),
		"walk": int(row[19]),
		"town_idle": int(row[24]),
		"town_walk": int(row[25]),
		"recovery": int(row[23]),
		"block": int(row[20]),
		"cast": int(row[22]),
		"death": int(row[21]),
		"cast_action_frame": int(row[26]),
		"attack": attack,
	}


## Weapon graphic index (PlayerWeaponGraphic) from _pgfxnum: the low 4 bits (player.cpp SetPlrAnims).
static func weapon_gfx(gfx_num: int) -> int:
	return gfx_num & 0xF


## Armour tier (ARMOUR_LIGHT / ARMOUR_MEDIUM / ARMOUR_HEAVY) from _pgfxnum: bits 4 and 5 (items.cpp:144-148).
static func armour_tier(gfx_num: int) -> int:
	var high: int = gfx_num & 0xF0
	if high & 0x20:
		return ARMOUR_HEAVY
	if high & 0x10:
		return ARMOUR_MEDIUM
	return ARMOUR_LIGHT


## Model name for a base item. idx is the IDidx (AllItemsList index); unknown indices fall back by
## item_type and two_handed. Returns "" when the item is not a weapon or shield.
static func item_model(idx: int, item_type: int, two_handed: bool) -> String:
	if _ITEM_MODEL.has(idx):
		var known: String = _ITEM_MODEL[idx]
		return known
	match item_type:
		ITEM_TYPE_SWORD:
			return "sword_2h" if two_handed else "sword"
		ITEM_TYPE_AXE:
			return "axe_2h" if two_handed else "axe"
		ITEM_TYPE_MACE:
			return "mace"
		ITEM_TYPE_BOW:
			return "bow"
		ITEM_TYPE_STAFF:
			return "staff"
		ITEM_TYPE_SHIELD:
			return "shield_medium"
	return ""
