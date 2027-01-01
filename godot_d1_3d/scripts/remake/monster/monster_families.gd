class_name RemakeMonsterFamilies
extends RefCounted

# The monster families of the Definitive look: engine monster type (`_monster_id` index, DevilutionX monstdat.cpp) -> family (the
# name of its figure, assets/figures/<family>.res), colour variant, and the engine's own animation data: frames[6] (stand,
# walk, attack, hit, death, special) and the strike frames (animFrameNum, animFrameNumSpecial). The figures pose from these,
# so a hit lands on the engine's frame (Rule #8: the engine decides, the figure mirrors). A type not listed keeps the
# engine's 2D sprite.
#
# Variant = the type's place in its group of four. Its colours are in the figure (tools/figures/colours.py).

const ACTION_INDEX := {"STAND": 0, "WALK": 1, "ATTACK": 2, "RANGED": 2, "HIT": 3, "DEATH": 4, "SPECIAL": 5, "CHARGE": 1,
	"FADEIN": 5, "FADEOUT": 5}

# family -> [first type, last type, frames, strike, strike_special, names]
const GROUPS := {
	&"zombie": [0, 3, [11, 24, 12, 6, 16, 0], 8, 0, ["Zombie", "Ghoul", "Rotting Carcass", "Black Death"]],
	&"fallen_spear": [4, 7, [11, 11, 13, 11, 18, 13], 7, 5, ["Fallen One", "Carver", "Devil Kin", "Dark One"]],
	&"skeleton_axe": [8, 11, [12, 8, 13, 6, 17, 16], 8, 0, ["Skeleton", "Corpse Axe", "Burning Dead", "Horror"]],
	&"fallen_sword": [12, 15, [12, 12, 13, 11, 14, 15], 8, 5, []],
	&"scavenger": [16, 19, [12, 8, 12, 6, 20, 11], 7, 0, ["Scavenger", "Plague Eater", "Shadow Beast", "Bone Gasher"]],
	&"skeleton_bow": [20, 23, [9, 8, 16, 5, 16, 16], 12, 0, ["Corpse Bow"]],
	&"skeleton_captain": [24, 27, [13, 8, 12, 7, 15, 16], 8, 0,
		["Skeleton Captain", "Corpse Captain", "Burning Dead Captain", "Horror Captain"]],
	&"hidden": [29, 32, [16, 8, 12, 8, 24, 15], 8, 0, ["Hidden", "Stalker", "Unseen", "Illusion Weaver"]],
	&"goat_mace": [34, 37, [12, 8, 12, 6, 20, 12], 8, 0, ["Flesh Clan", "Stone Clan", "Fire Clan", "Night Clan"]],
	&"fiend": [38, 41, [9, 13, 10, 9, 13, 0], 5, 0, ["Fiend", "Blink", "Gloom", "Familiar"]],
	&"goat_bow": [42, 45, [12, 8, 16, 6, 20, 0], 13, 0, []],
	&"skeleton_king": [50, 50, [8, 6, 16, 6, 16, 6], 8, 0, ["Skeleton King"]],
	&"butcher": [51, 51, [10, 8, 12, 6, 16, 0], 8, 0, ["The Butcher"]],
	# Catacombs (levels 5-8, plan item 10): the band's new families. Zhar the Mad (level 8) is a Counselor.
	&"acid": [46, 49, [13, 8, 12, 8, 16, 12], 8, 8, ["Acid Beast", "Poison Spitter", "Pit Beast", "Lava Maw"]],
	&"overlord": [52, 55, [8, 10, 15, 6, 16, 10], 8, 0, ["Overlord", "Mud Man", "Toad Demon", "Flayed One"]],
	&"magma": [60, 63, [8, 10, 14, 7, 18, 18], 4, 13, ["Magma Demon", "Blood Stone", "Hell Stone", "Lava Lord"]],
	&"horned": [64, 67, [8, 8, 14, 6, 16, 6], 7, 0, ["Horned Demon", "Mud Runner", "Frost Charger", "Obsidian Lord"]],
	&"gargoyle": [81, 84, [14, 14, 14, 10, 18, 14], 7, 0, ["Winged-Demon", "Gargoyle", "Blood Claw", "Death Wing"]],
	&"counselor": [105, 108, [12, 1, 20, 8, 28, 20], 8, 0, ["Counselor", "Magistrate", "Cabalist", "Advocate"]],
	# Caves (levels 9-12, plan item 10). The uniques of these levels on Never types (Flame Lord, Hell Burner, Red Death,
	# Litch Demon, Undead Balrog, the Unraveler) never spawn: a unique needs its base type among the level's types.
	&"storm": [76, 79, [8, 8, 18, 4, 17, 14], 5, 8, ["Red Storm", "Storm Rider", "Storm Lord", "Maelstrom"]],
	&"slayer": [85, 88, [6, 7, 14, 1, 24, 5], 8, 3, ["Slayer", "Guardian", "Vortex Lord", "Balrog"]],
	&"snake": [89, 92, [12, 11, 13, 5, 18, 0], 8, 0, ["Cave Viper", "Fire Drake", "Gold Viper", "Azure Drake"]],
	&"black_knight": [93, 96, [8, 8, 16, 4, 24, 0], 8, 0, ["Black Knight", "Doom Guard", "Steel Lord", "Blood Knight"]],
	&"succubus": [101, 104, [14, 8, 16, 7, 24, 0], 10, 0, ["Succubus", "Snow Witch", "Hell Spawn", "Soul Burner"]],
	# Hell (levels 13-16, plan item 10): its random monsters are the Caves and Catacombs families in their deepest
	# colours; new is Diablo himself (level 16). The named uniques keep their base type's family in colours of their own.
	&"diablo": [110, 110, [16, 6, 16, 6, 16, 16], 4, 11, ["The Dark Lord", "Diablo"]],
	# plan item 58: the Sorcerer's Golem (any level), a hulking man of grey stone
	&"golem": [109, 109, [0, 16, 12, 0, 12, 20], 7, 0, ["Golem"]],
	# Hellfire, the Hive (levels 17-20, plan item 10). Types 98-100 and 123 are Never (no spawn); the Defiler is the
	# quest unique on the Never type 124 (Hell Bug), placed by its quest.
	&"shredded": [97, 100, [10, 10, 12, 5, 16, 0], 7, 0, ["The Shredded", "Hollow One", "Pain Master", "Reality Weaver"]],
	&"hellboar": [112, 112, [10, 10, 15, 6, 16, 0], 7, 0, ["Hellboar"]],
	&"stinger": [113, 113, [10, 10, 12, 6, 15, 0], 8, 0, ["Stinger"]],
	&"psychorb": [114, 114, [12, 13, 13, 7, 21, 0], 8, 0, ["Psychorb"]],
	&"arachnon": [115, 115, [12, 10, 15, 6, 20, 0], 8, 0, ["Arachnon"]],
	&"felltwin": [116, 116, [13, 13, 15, 11, 16, 0], 8, 0, ["Felltwin"]],
	&"hork_spawn": [117, 117, [15, 12, 14, 11, 14, 0], 8, 0, ["Hork Spawn"]],
	&"venomtail": [118, 118, [10, 10, 12, 6, 15, 0], 8, 0, ["Venomtail"]],
	&"necromorb": [119, 119, [12, 13, 13, 7, 21, 0], 8, 0, ["Necromorb"]],
	&"spider_lord": [120, 120, [12, 10, 15, 6, 20, 10], 8, 8, ["Spider Lord"]],
	&"lashworm": [121, 121, [10, 12, 15, 6, 16, 0], 8, 0, ["Lashworm"]],
	&"torchant": [122, 122, [14, 12, 12, 6, 20, 0], 8, 0, ["Torchant"]],
	# the Hork Demon is a Never type the game still places on level 19 (a special unique, plan item 66)
	&"hork_demon": [123, 123, [15, 8, 16, 6, 16, 9], 8, 8, ["Hork Demon"]],
	&"defiler": [124, 124, [8, 8, 14, 6, 14, 12], 8, 8, ["Hell Bug", "The Defiler"]],
	# Hellfire, the Crypt (levels 21-24, plan item 10). Na-Krul is the quest boss on the Never type 137, placed by its quest.
	&"satyr_lord": [33, 33, [13, 13, 14, 9, 16, 0], 8, 0, ["Satyr Lord"]],
	&"kin_brute": [80, 80, [10, 8, 11, 8, 17, 0], 6, 0, ["Devil Kin Brute"]],
	&"gravedigger": [125, 125, [24, 24, 12, 6, 16, 16], 6, 0, ["Gravedigger"]],
	&"tomb_rat": [126, 126, [11, 8, 12, 6, 20, 0], 8, 0, ["Tomb Rat"]],
	&"firebat": [127, 127, [18, 16, 14, 6, 18, 11], 8, 0, ["Firebat"]],
	&"skullwing": [128, 128, [10, 8, 20, 6, 24, 16], 7, 9, ["Skullwing"]],
	&"lich": [129, 129, [12, 10, 10, 7, 21, 0], 8, 0, ["Lich"]],
	&"crypt_demon": [130, 130, [8, 18, 12, 8, 21, 0], 8, 0, ["Crypt Demon"]],
	&"hellbat": [131, 131, [18, 16, 14, 6, 18, 11], 8, 0, ["Hellbat"]],
	&"bone_demon": [132, 132, [10, 8, 20, 6, 24, 16], 8, 12, ["Bone Demon"]],
	&"arch_lich": [133, 133, [12, 10, 10, 7, 21, 0], 8, 0, ["Arch Lich"]],
	&"biclops": [134, 134, [10, 11, 16, 6, 16, 0], 8, 0, ["Biclops"]],
	&"flesh_thing": [135, 135, [15, 24, 15, 6, 16, 0], 8, 0, ["Flesh Thing"]],
	&"reaper": [136, 136, [12, 10, 14, 6, 16, 0], 8, 0, ["Reaper"]],
	&"nakrul": [137, 137, [2, 6, 16, 3, 16, 16], 7, 10, ["Na-Krul"]],
	# The Warlock's own demon in its three shapes (plan item 105): the frames of the Fallen One, the Winged-Demon and the Balrog.
	&"pact_small": [138, 138, [11, 11, 13, 11, 18, 13], 7, 5, ["Hellspawn"]],
	&"pact_man": [139, 139, [14, 14, 14, 10, 18, 14], 7, 0, ["Hellspawn"]],
	&"pact_great": [140, 140, [6, 7, 14, 1, 24, 5], 8, 3, ["Hellspawn"]],
}

## The later Magma Demons throw one frame later than the first.
const LATER_SPECIAL := {61: 14, 62: 14, 63: 14}

static var _of_type := {}      # monster type -> family_of(); asked for every monster in every frame


static func family_of(monster_type: int) -> Dictionary:
	if _of_type.is_empty():
		for fam: StringName in GROUPS:
			var g: Array = GROUPS[fam]
			for t in range(int(g[0]), int(g[1]) + 1):
				var d := {"family": fam, "variant": t - int(g[0]), "frames": PackedInt32Array(g[2]), "strike": int(g[3]), "strike_special": int(LATER_SPECIAL.get(t, g[4]))}
				d.make_read_only()
				_of_type[t] = d
	return _of_type.get(monster_type, {})


# Corpses carry only the monster's name: the family whose members include it. Names shared by two families (the
# Fallen, the skeletons, the goat clans) give the first; the death pose is close enough for a corpse.
static func family_of_name(monster_name: String) -> StringName:
	for fam: StringName in GROUPS:
		if (GROUPS[fam][5] as Array).has(monster_name):
			return fam
	return &""

## The engine monster type a corpse's name stands for (the family's first type plus the name's place among its
## members), or -1. Used for corpses, which carry only the name.
static func type_of_name(monster_name: String) -> int:
	for fam: StringName in GROUPS:
		var names: Array = GROUPS[fam][5]
		var i := names.find(monster_name)
		if i >= 0:
			return int(GROUPS[fam][0]) + mini(i, int(GROUPS[fam][1]) - int(GROUPS[fam][0]))
	return -1
