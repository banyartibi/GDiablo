extends RefCounted

## Looks for the player's own game files where they usually are on a PC (plan item 22). It only reads there.

const GamePaths = preload("res://scripts/platform/game_paths.gd")
const Archive = preload("res://scripts/platform/game_archive.gd")

const MOST_FOLDERS := 200              # of a place such as the downloads
const DEVILUTIONX := "diasurgical/devilution"


## The likeliest first.
static func places() -> PackedStringArray:
	var program := OS.get_executable_path().get_base_dir()
	var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if not OS.has_feature("windows"):
		return linux_places(program, OS.get_environment("HOME"), downloads)
	var drives := []
	for i in DirAccess.get_drive_count():
		drives.append(DirAccess.get_drive_name(i))
	return windows_places(program, OS.get_environment("APPDATA").replace("\\", "/"), downloads, drives)


static func windows_places(program: String, roaming: String, downloads: String, drives: Array) -> PackedStringArray:
	var out := PackedStringArray([program, roaming.path_join(DEVILUTIONX)])
	for drive in drives:
		for folder in ["GOG Games/Diablo", "GOG Galaxy/Games/Diablo", "Program Files (x86)/GOG Galaxy/Games/Diablo", "Program Files (x86)/Diablo", "Program Files/Diablo", "Games/Diablo", "Diablo"]:
			out.append(str(drive).path_join(folder))
	out.append(downloads)
	return out


static func linux_places(program: String, home: String, downloads: String) -> PackedStringArray:
	return PackedStringArray([program, home.path_join(".var/app/org.diasurgical.DevilutionX/data").path_join(DEVILUTIONX),
		"/usr/share/diasurgical/devilutionx", "/usr/local/share/diasurgical/devilutionx",
		home.path_join("GOG Games/Diablo"), home.path_join("Games/Heroic/Diablo"), home.path_join("Games/Diablo"), downloads])


## The game's files in these places and in the folders right below them, whole and really what they are called: each once, as
## a full path.
static func found(in_places: Array) -> PackedStringArray:
	var out := {}
	for place in in_places:
		if place == "" or not DirAccess.dir_exists_absolute(place):
			continue
		var folders := [place]
		for below in DirAccess.get_directories_at(place).slice(0, MOST_FOLDERS):
			folders.append(str(place).path_join(below))
		for folder in folders:
			for file in DirAccess.get_files_at(folder):
				var name := _game_name(file)
				if name != "" and not out.has(name) and _is(name, str(folder).path_join(file)):
					out[name] = str(folder).path_join(file)
	return PackedStringArray(out.values())


static func _game_name(file: String) -> String:
	for name in GamePaths.GAME_FILES + [GamePaths.DEMO]:
		if name.to_lower() == file.to_lower():
			return name
	return ""


static func _is(name: String, path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return Archive.problem(file) == "" and GamePaths.known(file) == name
