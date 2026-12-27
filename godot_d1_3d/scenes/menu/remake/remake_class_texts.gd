extends RefCounted

# Plan item 33: the hero classes' names, roles, lore and perks shown on the new-hero screen (moved here from the
# retired character_create.gd). Index = engine class id (0 Warrior .. 6 Warlock).

const CLASS_DATA_HU = [
	{
		"name": "Harcos",
		"role": "Nehézvértezetű közelharcos mester",
		"lore": "Aidan, Khanduras hercege, visszatért a keleti hadjáratból, hogy szembeszálljon a Tristram alatti sötétséggel. A legmagasabb fizikai erővel és védelemmel rendelkezik.",
		"perk": "Egyedi Képesség: Fegyverjavítás a vadonban Griswold műhelye nélkül."
	},
	{
		"name": "Íjásznő",
		"role": "Lopakodó távolsági lövész & mesterlövész",
		"lore": "A Vak Szem Nővériségének halálos íjásza. Villámgyors mozgásával és páratlan pontosságával már messziről elpusztítja a démoni seregeket.",
		"perk": "Egyedi Képesség: Csapdák Hatástalanítása a kincsesládákról és szarkofágokról."
	},
	{
		"name": "Varázsló",
		"role": "A pusztító elemi mágia beavatottja",
		"lore": "A Vizjerei mágusszövetség Keletről érkezett tudósa. A fizikai harcban törékeny, de félelmetes arkánum, tűz és villámvarázslatai hegyeket mozgatnak meg.",
		"perk": "Egyedi Képesség: Varázsbotok Újratöltése saját manából."
	},
	{
		"name": "Szerzetes",
		"role": "Fegyelmezett harcművész és botforgató",
		"lore": "A Hellfire aszkéta vándora. Könnyű páncélzatban, kétkezes bottal vagy pusztakezes harcművészettel küzd halálos hatékonysággal.",
		"perk": "Egyedi Képesség: Körkörös Botcsapás egyszerre több ellenséget talál el."
	},
	{
		"name": "Bárd",
		"role": "Kétkezes vívó és sokoldalú mágiahasználó",
		"lore": "Ravasz utazó dalnok és bajvívó. Képes egyszerre két karddal küzdeni és mágikus tekercseket forgatni.",
		"perk": "Egyedi Képesség: Kétkezes Kardforgatás & Tárgyazonosítás Cain segítsége nélkül."
	},
	{
		"name": "Barbár",
		"role": "Az Arreat-hegy vad és félelmetes fia",
		"lore": "A fagyos északi vadonok gigantikus harcosa. Brutális fizikai ereje lehetővé teszi a kétkezes fegyverek egy kézzel való forgatását.",
		"perk": "Egyedi Képesség: Féktelen Düh & Kétkezes Fegyverek egy kézzel forgatása."
	},
	{
		"name": "Boszorkánymester",
		"role": "Démonok ura, aki az életével fizet",
		"lore": "Tiltott szerződések embere, aki a mélységbe nem harcolni, hanem szolgákért jött. Az élete az ára mindennek, és az ellenségeitől szerzi vissza.",
		"perk": "Fegyverei: bot és kétkezes egyedi fegyver, pajzs és íj nélkül. Egészségének fele beleszámít a fegyverei követelményeibe, a páncélokéba nem."
	}
]

const CLASS_DATA_EN = [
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
		"perk": "Weapons: staves and two-handed unique weapons, no shield, no bow. Half of his Vitality counts towards what weapons need, not armor."
	}
]
