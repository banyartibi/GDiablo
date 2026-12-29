extends RefCounted

## What a hero of the choice may start (plan item 153, the owner's rule): the difficulties open one after the other, each
## when he has defeated Diablo on the one before; a hero with a saved game goes on with it, or begins a new round with all
## he has. For the PC's and the phone's hero choice. A hero is one of get_hero_list().

const GameLanguage = preload("res://scripts/ui/game_language.gd")

const NAMES := ["Normal", "Nightmare", "Hell"]


static func has_game(hero: Dictionary) -> bool:
	return bool(hero.get("has_saved", false))


static func is_open(hero: Dictionary, difficulty: int) -> bool:
	return difficulty <= int(hero.get("open_difficulty", 0))


## The one that is lit when he is chosen: his game's, else the highest that is open.
static func first(hero: Dictionary) -> int:
	return clampi(int(hero.get("saved_difficulty" if has_game(hero) else "open_difficulty", 0)), 0, 2)


static func name_of(difficulty: int) -> String:
	return GameLanguage.say(NAMES[difficulty])


static func play_text(hero: Dictionary) -> String:
	return GameLanguage.say("Continue: %s") % name_of(first(hero)) if has_game(hero) else GameLanguage.say("Play")


## Over the three buttons.
static func heading(hero: Dictionary) -> String:
	return GameLanguage.say("NEW ROUND") if has_game(hero) else GameLanguage.say("DIFFICULTY")


static func why_closed(difficulty: int) -> String:
	return GameLanguage.say("Defeat Diablo on %s first.") % name_of(difficulty - 1)


static func question(hero: Dictionary, difficulty: int) -> String:
	return GameLanguage.say("Start a new round on %s?\n%s keeps level, spells, items and gold.\nThe dungeon and the quests begin anew,\nand the saved game is replaced.") % [name_of(difficulty), str(hero.get("name", "?"))]
