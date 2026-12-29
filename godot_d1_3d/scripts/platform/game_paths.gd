extends RefCounted

## Where the player's own game files are (plan item 88). On Linux the engine's usual folder; on Windows a folder of this game,
## so that DevilutionX's own heroes and settings stay as they are (item 22); on a phone the app's own shared folder, which a
## file manager and a cable can reach and which needs no permission.

const Archive = preload("res://scripts/platform/game_archive.gd")

const NEEDED: Array[String] = ["DIABDAT.MPQ"]
## All four or none: without them the game is plain Diablo.
const HELLFIRE: Array[String] = ["hellfire.mpq", "hfmonk.mpq", "hfmusic.mpq", "hfvoice.mpq"]
const GAME_FILES: Array[String] = NEEDED + HELLFIRE
const DEMO := "spawn.mpq"              # Blizzard's free demo: enough to play its part of Diablo (item 149)
const PC_DIR := ".local/share/diasurgical/devilution"
const WINDOWS_DIR := "DiabloDefinitiveEdition"      # also Godot's folder for its settings (project.godot, custom_user_dir_name)


static func data_dir() -> String:
	var chosen := OS.get_environment("D1DE_DATA_DIR")
	if chosen != "":
		return chosen
	if OS.has_feature("android"):
		return OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS, false)
	return pc_dir(_pc(), OS.get_environment("HOME"), OS.get_environment("APPDATA"))


static func pc_dir(system: String, home: String, roaming: String) -> String:
	return roaming.replace("\\", "/").path_join(WINDOWS_DIR) if system == "windows" else home.path_join(PC_DIR)


## A PC's folder for the heroes and the engine's settings.
static func saves_dir() -> String:
	return saves_in(_pc(), data_dir())


static func saves_in(system: String, dir: String) -> String:
	return dir.path_join("saves") if system == "windows" else dir


static func _pc() -> String:
	return "windows" if OS.has_feature("windows") else "linux"


## On a PC the player's files stay where they are (item 149); this holds the places, by the game's name of the file.
static var places_file := "user://game_files.cfg"


static func remember(file: String, path: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(places_file)
	cfg.set_value("files", file, path)
	cfg.save(places_file)


## Where the game's file is: in its own folder, or where the player has it. "" when there is none, or not a whole one.
static func place_of(dir: String, file: String) -> String:
	var own := dir.path_join(file)
	if is_whole(own):
		return own
	var cfg := ConfigFile.new()
	if cfg.load(places_file) != OK:
		return ""
	var path := str(cfg.get_value("files", file, ""))
	return path if path != "" and is_whole(path) and known(FileAccess.open(path, FileAccess.READ)) == file else ""


## The game's name for this archive, or "".
static func known(archive: FileAccess) -> String:
	var kind := Archive.kind(archive)
	return DEMO if kind == "trial" else kind


## Tells the engine the places outside its folder (LoadMPQ() in init.cpp), before it starts.
static func tell_engine(dir: String) -> void:
	for file: String in GAME_FILES + [DEMO]:
		var place := place_of(dir, file)
		var name := "D1DE_FILE_" + file.get_basename().to_upper()
		if place != "" and place != dir.path_join(file):
			OS.set_environment(name, place)
		elif OS.has_environment(name):
			OS.unset_environment(name)


static func has_diablo(dir: String) -> bool:
	return place_of(dir, NEEDED[0]) != ""


static func only_demo(dir: String) -> bool:
	return not has_diablo(dir) and place_of(dir, DEMO) != ""


## The game files that are absent, cut short or something else.
static func missing_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in GAME_FILES:
		if place_of(dir, name) == "":
			out.append(name)
	return out


static func is_whole(path: String) -> bool:
	return FileAccess.file_exists(path) and Archive.problem(FileAccess.open(path, FileAccess.READ)) == ""


static func can_start(dir: String) -> bool:
	return has_diablo(dir) or only_demo(dir)


static func has_hellfire(dir: String) -> bool:
	return has_diablo(dir) and HELLFIRE.all(func(n): return place_of(dir, n) != "")
