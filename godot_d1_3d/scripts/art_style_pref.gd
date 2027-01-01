extends RefCounted

# The look the player picked with G (or in Options / Settings > Visuals), kept across restarts: Legacy, the 1996
# pixels drawn and lit by Godot, or Definitive, the project's own art (plan item 90). Godot-side, in user://, so no engine
# option holds it. Runs started with --script (suites, captures) neither read nor write it (-s / --script): they pick
# their look themselves and must not inherit the player's.
#
# Until 2026-12-22 there were two settings: the art style here (key "art_style": 0 HD 4x, 1 HD 2x, 2 Enhanced 1x,
# 3 Authentic, 4 Remake) and "Display Mode" in diablo.ini (0 = the engine's own picture). load_style() moves them once
# into the key "look". The old key stays in the file, so its numbers are never read as the new ones.

const GamePaths = preload("res://scripts/platform/game_paths.gd")

const PATH := "user://d1de_view.cfg"
const SECTION := "view"
const KEY := "look"
const OLD_KEY := "art_style"
## The Definitive dungeons' floor mist (plan item 92): on unless the player switched it off.
const MIST_KEY := "floor_mist"
## The picture's own brightness and gamma, in percent (bridge_receiver.gd). The engine keeps its palette's gamma itself.
const BRIGHTNESS_KEY := "brightness"
const GAMMA_KEY := "gamma"
## Set once a phone has switched the names of the things on the floor on (touch_hud.gd).
const LABELS_KEY := "touch_labels_given"

const LEGACY := 0
const DEFINITIVE := 1
## The looks G switches between (native_25d_view.gd ArtStyle values) and their names in the menus.
const CHOICES := [0, 1]
const CHOICE_NAMES := ["Legacy", "Definitive Edition"]     # Definitive everywhere (owner, 2027-01-01; it was Indie in code until then)
const DEFAULT_STYLE := DEFINITIVE
## Nodes that apply a changed stored look live (bridge_receiver.gd apply_art_style_pref()).
const GROUP := &"d1de_art_style"

const _OLD_ENHANCED_1X := 2
const _OLD_ENGINE_PICTURE := 0


static func enabled() -> bool:
	var args := OS.get_cmdline_args()
	return not (args.has("--script") or args.has("-s"))


## Where the engine reads diablo.ini (render_bridge.cpp EngineArgs(): --config-dir).
static func ini_path() -> String:
	var dir := OS.get_environment("D1DE_CONFIG_DIR")
	if dir == "":
		dir = GamePaths.data_dir()
	return dir.path_join("diablo.ini")


## "Display Mode" in the text of a diablo.ini, or -1. A file from an older version has it twice: under
## [Definitive Edition], which counts, and under that section's former name [Resurrected].
static func stored_display_mode(ini_text: String) -> int:
	var found := {}
	var section := ""
	for raw in ini_text.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("["):
			section = line.trim_prefix("[").get_slice("]", 0)
		elif line.get_slice("=", 0).strip_edges() == "Display Mode":
			var value := line.get_slice("=", 1).strip_edges()
			if value.is_valid_int():
				found[section] = int(value)
	return found.get("Definitive Edition", found.get("Resurrected", -1))


## The look for the settings of an older version (-1 = nothing stored).
static func migrated_look(old_style: int, display_mode: int) -> int:
	if display_mode == _OLD_ENGINE_PICTURE or old_style == _OLD_ENHANCED_1X:
		return LEGACY
	return DEFAULT_STYLE


## The stored look. The first call after the update moves the old settings; diablo.ini (`ini`) is only read for that.
static func load_style(path: String = PATH, ini: String = "") -> int:
	if path == PATH and not enabled():
		return DEFAULT_STYLE
	var cfg := ConfigFile.new()
	cfg.load(path)
	if cfg.has_section_key(SECTION, KEY):
		var look := int(cfg.get_value(SECTION, KEY))
		return look if look in CHOICES else DEFAULT_STYLE
	if ini == "":
		ini = ini_path()
	var ini_text := FileAccess.get_file_as_string(ini) if FileAccess.file_exists(ini) else ""
	var moved := migrated_look(int(cfg.get_value(SECTION, OLD_KEY, -1)), stored_display_mode(ini_text))
	save_style(moved, path)
	return moved


static func save_style(style: int, path: String = PATH) -> void:
	if path == PATH and not enabled():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	cfg.set_value(SECTION, KEY, style)
	cfg.save(path)


static func load_mist(path: String = PATH) -> bool:
	if path == PATH and not enabled():
		return true
	var cfg := ConfigFile.new()
	cfg.load(path)
	return bool(cfg.get_value(SECTION, MIST_KEY, true))


static func save_mist(on: bool, path: String = PATH) -> void:
	if path == PATH and not enabled():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	cfg.set_value(SECTION, MIST_KEY, on)
	cfg.save(path)


## [brightness, gamma]; what was never set is as given.
static func load_picture(brightness: int, gamma: int, path: String = PATH) -> Array:
	if path == PATH and not enabled():
		return [brightness, gamma]
	var cfg := ConfigFile.new()
	cfg.load(path)
	return [int(cfg.get_value(SECTION, BRIGHTNESS_KEY, brightness)), int(cfg.get_value(SECTION, GAMMA_KEY, gamma))]


static func save_picture(brightness: int, gamma: int, path: String = PATH) -> void:
	if path == PATH and not enabled():
		return
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	cfg.set_value(SECTION, BRIGHTNESS_KEY, brightness)
	cfg.set_value(SECTION, GAMMA_KEY, gamma)
	cfg.save(path)


## True the first time only.
static func first_labels(path: String = PATH) -> bool:
	if path == PATH and not enabled():
		return false
	var cfg := ConfigFile.new()
	cfg.load(path)   # keep any other key
	if bool(cfg.get_value(SECTION, LABELS_KEY, false)):
		return false
	cfg.set_value(SECTION, LABELS_KEY, true)
	cfg.save(path)
	return true
