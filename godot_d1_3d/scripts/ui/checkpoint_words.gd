extends RefCounted

## What the list of the checkpoints says (plan item 155), for the PC's window and the phone's: one line for each level, and what
## the way costs. `list` is the bridge's get_checkpoint_list().

const GameLanguage = preload("res://scripts/ui/game_language.gd")

const TOWN := 0
const NEST := 17             # Hellfire's levels in the engine's count
const CRYPT := 21
## Name, first level, last level.
const AREAS := [["Cathedral", 1, 4], ["Catacombs", 5, 8], ["Caves", 9, 12], ["Hell", 13, 16], ["Nest", NEST, 20], ["Crypt", CRYPT, 24]]
const MISSING := "missing"


## Each way with "text", from the town down, and "first" where another area begins.
static func rows(list: Dictionary) -> Array:
	var out := []
	for way: Dictionary in list.get("ways", []):
		var level := int(way["level"])
		var area: Array = [] if level == TOWN else AREAS.filter(func(a): return level >= a[1] and level <= a[2])[0]
		var text := GameLanguage.say("Town") if area.is_empty() else "%s Lv%d" % [GameLanguage.say(area[0]), level - area[1] + 1 if level >= NEST else level]
		out.append(way.merged({"text": text, "first": not area.is_empty() and level == area[1]}))
	return out


## Where he stands, in rows().
static func here(all: Array) -> int:
	return all.find_custom(func(way): return way["here"])


static func price(list: Dictionary) -> String:
	var amount := int(list.get("amount", 0))
	var left := int(list.get("left", 0))
	match str(list.get("price", "")):
		"free": return GameLanguage.say("Free to use")
		"mana": return GameLanguage.say("Price: %d mana") % amount
		"charge": return GameLanguage.say("Price: one charge of the staff (%d left)") % left
		"scroll": return GameLanguage.say("Price: one Town Portal scroll (%d left)") % left
		MISSING: return GameLanguage.say("Needs Town Portal: mana, a staff's charge or a scroll")
	return ""


static func can_go(list: Dictionary, way: Dictionary) -> bool:
	return bool(way.get("active", false)) and not bool(way.get("here", false)) and str(list.get("price", MISSING)) != MISSING
