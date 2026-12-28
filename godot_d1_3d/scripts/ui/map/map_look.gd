extends RefCounted

## How much of the game is seen through the small and the big map (owner, 2026-12-28: "the transparency should be adjustable"):
## 0 to 100%. At 100% only the lines are left. Options, the settings and the phone's change it at once; it is kept beside the
## look.

const ArtStylePref = preload("res://scripts/art_style_pref.gd")

const SECTION := "view"
const KEY := "map_transparency"
const FIRST := 50

static var clear := FIRST


static func load_choice(path := ArtStylePref.PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	clear = clampi(int(cfg.get_value(SECTION, KEY, FIRST)), 0, 100)


static func save(path := ArtStylePref.PATH) -> void:
	if path == ArtStylePref.PATH and not ArtStylePref.enabled():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	if int(cfg.get_value(SECTION, KEY, FIRST)) != clear:
		cfg.set_value(SECTION, KEY, clear)
		cfg.save(path)


## The big map's floor, and the shade over the game under it.
static func big_ground() -> float:
	return 0.68 * (1.0 - clear / 100.0)


static func shade() -> float:
	return 0.44 * (1.0 - clear / 100.0)


## What lies behind the small one, and its floor: it is small, so it stays dark for longer.
static func backing() -> float:
	return 1.0 - pow(clear / 100.0, 2.3)


static func small_ground() -> float:
	return 0.78 * backing()


## The walls and doors, and the small one's frame.
static func lines() -> float:
	return 1.0 - maxf(clear / 100.0 - 0.5, 0.0)
