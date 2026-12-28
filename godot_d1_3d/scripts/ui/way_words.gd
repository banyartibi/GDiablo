extends RefCounted

## The engine's words for a way out of a level (levels/trigs.cpp), in the player's language.

const GameLanguage = preload("res://scripts/ui/game_language.gd")

const NEST := 17             # Hellfire's levels in the engine's count
const CRYPT := 21
const FROM_TOWN := {5: "Down to catacombs", 9: "Down to caves", 13: "Down to hell", NEST: "Down to Hive", CRYPT: "Down to Crypt"}


## "" for those that only the engine can name. `trigger`: one of
## get_level_triggers(), its "msg" the engine's interface_mode.
static func of(level: int, trigger: Dictionary) -> String:
	match int(trigger["msg"]):
		0:
			if level == 15:
				return GameLanguage.say("Down to Diablo")
			if level >= CRYPT:
				return GameLanguage.say("Down to Crypt level %d") % (level - CRYPT + 2)
			return GameLanguage.say("Down to level %d") % (level - NEST + 2 if level >= NEST else level + 1)
		1:
			if level in [1, NEST, CRYPT]:
				return GameLanguage.say("Up to town")
			if level > CRYPT:
				return GameLanguage.say("Up to Crypt level %d") % (level - CRYPT)
			return GameLanguage.say("Up to Nest level %d") % (level - NEST) if level > NEST else GameLanguage.say("Up to level %d") % (level - 1)
		5:
			return GameLanguage.say(FROM_TOWN[int(trigger["target_level"])]) if int(trigger["target_level"]) in FROM_TOWN else ""
		6:
			return GameLanguage.say("Up to town")
	return ""
