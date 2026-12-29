extends RefCounted

# Plan item 33: the hero classes' names, roles, lore and perks shown on the new-hero screen (moved here from the
# retired character_create.gd). Index = engine class id (0 Warrior .. 6 Warlock). In English here; shown() gives them in the
# game's language.

const GameLanguage = preload("res://scripts/ui/game_language.gd")

const CLASS_DATA = [
	{
		"name": "Warrior",
		"role": "Heavy-armored Melee Champion",
		"lore": "Aidan, Prince of Khanduras, returns from eastern wars to confront the rising darkness beneath Tristram. Boasts peerless physical strength and resilience.",
		"perk": "Unique Skill: Item Repair in the field without needing Griswold's forge."
	},
	{
		"name": "Rogue",
		"role": "Stealth Marksman & Scout",
		"lore": "A master archer of the Sisterhood of the Sightless Eye. Her blinding speed and pinpoint precision eradicate demonic hordes from afar.",
		"perk": "Unique Skill: Disarm Traps on treasure chests, barrels, and sarcophagi."
	},
	{
		"name": "Sorcerer",
		"role": "Master of Destructive Elements",
		"lore": "A scholar of the ancient Vizjerei mage clan. Fragile in close combat, but commands cataclysmic fire, lightning, and arcane devastation.",
		"perk": "Unique Skill: Recharge Staffs directly from internal mana."
	},
	{
		"name": "Monk",
		"role": "Disciplined Martial Artist",
		"lore": "An ascetic traveler disciplined in staff defense and barehand combat. Fights lightly armored with lethal martial precision.",
		"perk": "Unique Skill: Staff Sweep cleaves multiple surrounding demons in one blow."
	},
	{
		"name": "Bard",
		"role": "Dual-Wielding Agile Spellsword",
		"lore": "A versatile rover skilled with twin blades and arcane lore. Capable of dual-wielding swords and casting utility enchantments.",
		"perk": "Unique Skill: Dual-Wield Swords & Identify magical relics without Deckard Cain."
	},
	{
		"name": "Barbarian",
		"role": "Fierce Juggernaut of Mount Arreat",
		"lore": "A mighty warrior from the northern wastes. Savage fury and colossal strength grant him the power to swing two-handed weapons in one hand.",
		"perk": "Unique Skill: Berserk Rage & One-Handed Greatweapon Mastery."
	},
	{
		"name": "Warlock",
		"role": "Master of Demons who pays with his Life",
		"lore": "A man of forbidden pacts, come to the depths not to fight but to find servants. Everything he does costs him life, and he takes it back from his enemies.",
		"perk": "Weapons: staves, flails and two-handed unique weapons, no shield, no bow. Half of his Vitality counts towards what weapons need, not armor."
	}
]


## As they are read on the screen, a name with a capital wherever it stands.
static func shown() -> Array:
	return CLASS_DATA.map(func(c):
		var called := GameLanguage.of_class(c["name"])
		return {"name": called.left(1).to_upper() + called.substr(1), "role": GameLanguage.say(c["role"]), "lore": GameLanguage.say(c["lore"]), "perk": GameLanguage.say(c["perk"])})
