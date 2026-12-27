extends RefCounted

## Where the player's own game files are (plan item 88). On Linux the engine's usual folder; on Windows a folder of this game,
## so that DevilutionX's own heroes and settings stay as they are (item 22); on a phone the app's own shared folder, which a
## file manager and a cable can reach and which needs no permission.

const Archive = preload("res://scripts/platform/game_archive.gd")

const NEEDED: Array[String] = ["DIABDAT.MPQ"]
## All four or none: without them the game is plain Diablo.
const HELLFIRE: Array[String] = ["hellfire.mpq", "hfmonk.mpq", "hfmusic.mpq", "hfvoice.mpq"]
const GAME_FILES: Array[String] = NEEDED + HELLFIRE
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


## The game files that are absent, cut short or something else.
static func missing_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name in GAME_FILES:
		if not is_whole(dir.path_join(name)):
			out.append(name)
	return out


static func is_whole(path: String) -> bool:
	return FileAccess.file_exists(path) and Archive.problem(FileAccess.open(path, FileAccess.READ)) == ""


static func can_start(dir: String) -> bool:
	return NEEDED.all(func(n): return is_whole(dir.path_join(n)))


static func has_hellfire(dir: String) -> bool:
	return HELLFIRE.all(func(n): return is_whole(dir.path_join(n)))
