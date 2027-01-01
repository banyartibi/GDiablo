class_name DefinitiveFigureData
extends Resource

# One baked Definitive figure (assets/figures/<id>.res, written by scripts/tools/pack_figures.gd from tools/figures/): a
# skinned mesh with levels of detail, its skeleton and its animation tables in RemakeAnimator's format.
# Table names: "STAND", "WALK", "ATTACK", ... or narrower "STAND|bow", "WALK||town" (action|stance|town).

@export var mesh: ArrayMesh
@export var skin: Skin
@export var bones: PackedStringArray
@export var parents: PackedInt32Array
@export var rests: PackedVector3Array     # in the figure's own space, not against the parent
@export var anims: Dictionary
@export var meta: Dictionary              # "variants", "uniques": recolouring keys (figure_store.gd material()); "head": the helmet's seat; "height"; "hover" ...


const ALIAS := {"RATTACK": "ATTACK", "SPELL_LM": "SPELL", "SPELL_QM": "SPELL"}   # an action without a table of its own
const STANCE_ALIAS := {"mace": "sword", "mace_shield": "sword_shield"}  # fallback when there is no dedicated carry
const TOWN_ALIAS := {"sword": "unarmed", "sword_shield": "unarmed_shield"}             # in Tristram the sword hangs at the hip

## The table for an action, the narrowest first; {} when the figure has none.
func table(action: String, stance: String = "", town: bool = false) -> Dictionary:
	if town:
		for hold: String in [TOWN_ALIAS.get(stance, stance), ""]:
			var there := "%s|%s|town" % [action, hold]
			if anims.has(there):
				return anims[there]
	var key := action + "|" + stance
	if anims.has(key):
		return anims[key]
	if STANCE_ALIAS.has(stance):
		key = action + "|" + str(STANCE_ALIAS[stance])
		if anims.has(key):
			return anims[key]
	if anims.has(action):
		return anims[action]
	if ALIAS.has(action):
		return table(ALIAS[action], stance, town)
	return {}
