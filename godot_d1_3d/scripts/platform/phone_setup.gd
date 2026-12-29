extends Node

## The first autoload (plan item 88). On a phone it gives the engine its folders, through the environment switches the
## engine and the scripts already read, before any of them starts. In a package for the PC (item 22) it does the same. In a
## game that runs from the source tree it does nothing, unless D1DE_PHONE_DIR=<folder> asks for a dry run of the phone that
## keeps everything inside that folder.

const GamePaths = preload("res://scripts/platform/game_paths.gd")
const Import = preload("res://scripts/platform/game_file_import.gd")

const LastRun = preload("res://scripts/platform/last_run.gd")
const Search = preload("res://scripts/platform/game_file_search.gd")
const NoiseMaps = preload("res://scripts/remake/remake_noise_maps.gd")

const CORE_ZIP := "res://core_assets.zip"
const VERSION_FILE := "version.txt"
const TEST_FILE := "phone_test.cfg"

static var active := false             # a phone, or its dry run
## [probe] of the test file: what the measuring part shall do. Empty in normal play.
static var probe := {}


func _init() -> void:
	NoiseMaps.apply()
	var dry_run := OS.get_environment("D1DE_PHONE_DIR")
	if not OS.has_feature("android") and dry_run == "":
		if packaged():
			LastRun.on_pc = true
			take_beside(OS.get_executable_path().get_base_dir(), GamePaths.data_dir())
			add_child(LastRun.new())
			var err := prepare_pc(CORE_ZIP, OS.get_user_data_dir().path_join("core"), GamePaths.saves_dir())
			if err != OK:
				push_error("[package] the engine's own files could not be unpacked: %s" % error_string(err))
		return
	active = true
	var start := Time.get_ticks_msec()
	if dry_run != "":
		OS.set_environment("D1DE_DATA_DIR", dry_run)
	var data := GamePaths.data_dir()
	var core := dry_run.path_join("core") if dry_run != "" else OS.get_user_data_dir().path_join("core")
	remove_parts(data)
	probe = apply_test_file(data.path_join(TEST_FILE))
	if dry_run == "" or OS.get_environment("D1DE_LAST_RUN") == "1":
		LastRun.begin(OS.get_user_data_dir() if dry_run == "" else dry_run, OS.get_user_data_dir().path_join("logs") if dry_run == "" else dry_run.path_join("logs"))
		add_child(LastRun.new())
	var err := unpack(CORE_ZIP, core, FileAccess.get_md5(CORE_ZIP))
	if err != OK:
		push_error("[phone] the engine's own files could not be unpacked to %s: %s" % [core, error_string(err)])
	var saves := data.path_join("saves")
	DirAccess.make_dir_recursive_absolute(saves)
	OS.set_environment("D1_ASSETS_DIR", core)
	OS.set_environment("D1DE_REPO_ROOT", data)
	OS.set_environment("D1DE_SAVE_DIR", saves)
	OS.set_environment("D1DE_CONFIG_DIR", saves)
	print("[phone] data=%s core=%s missing=%s in %d ms" % [data, core, GamePaths.missing_files(data), Time.get_ticks_msec() - start])


## An exported game on Windows or Linux.
static func packaged() -> bool:
	return OS.has_feature("template") and (OS.has_feature("windows") or OS.has_feature("linux"))


## Unpacks the engine's own files into `core` and tells the engine its folders, unless somebody has chosen others.
static func prepare_pc(zip: String, core: String, saves: String) -> Error:
	var err := unpack(zip, core, FileAccess.get_md5(zip))
	DirAccess.make_dir_recursive_absolute(saves)
	var folders := {"D1_ASSETS_DIR": core, "D1DE_SAVE_DIR": saves, "D1DE_CONFIG_DIR": saves}
	for name in folders:
		if OS.get_environment(name) == "":
			OS.set_environment(name, folders[name])
	return err


## Files that the player has put beside the program need no question.
static func take_beside(program: String, data: String) -> void:
	if not GamePaths.missing_files(data).is_empty():
		for path in Search.found([program]):
			var file := GamePaths.known(FileAccess.open(path, FileAccess.READ))
			if GamePaths.place_of(data, file) == "":
				GamePaths.remember(file, path)


static var demo_chosen := false        # in this run


## Nothing to start with yet, or only the demo. The main scene then asks for the files (touch_first_start.gd).
static func start_blocked() -> bool:
	var data := GamePaths.data_dir()
	return (active or packaged()) and (not GamePaths.can_start(data) or GamePaths.only_demo(data) and not demo_chosen)


## Game files whose copying the end of the app cut off.
static func remove_parts(dir: String) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(Import.PART):
			DirAccess.remove_absolute(dir.path_join(file))


## Unpacks `zip` into `target`, unless the same version is there already. The version is written last, so an unpacking
## that was cut off starts afresh.
static func unpack(zip: String, target: String, version: String) -> Error:
	var stamp := target.path_join(VERSION_FILE)
	if FileAccess.file_exists(stamp) and FileAccess.get_file_as_string(stamp) == version:
		return OK
	# Inside an APK the zip is packed once more: every step back in it would unpack all of it from the start again. So it is
	# copied out in one go, and read from there.
	var copy := target.path_join("unpacking.zip")
	var err := _store(copy, FileAccess.get_file_as_bytes(zip))
	var reader := ZIPReader.new()
	if err == OK:
		err = reader.open(copy)
	if err != OK:
		DirAccess.remove_absolute(copy)
		return err
	if FileAccess.file_exists(stamp):
		DirAccess.remove_absolute(stamp)
	for name in reader.get_files():
		if name.ends_with("/"):
			continue
		err = _store(target.path_join(name), reader.read_file(name))
		if err != OK:
			break
	reader.close()
	DirAccess.remove_absolute(copy)
	return _store(stamp, version.to_utf8_buffer()) if err == OK else err


static func _store(path: String, bytes: PackedByteArray) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	return f.get_error()


## A phone has no command line. This file stands in for it: [env] is set as environment variables, [probe] is given back.
static func apply_test_file(path: String) -> Dictionary:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path) != OK:
		return {}
	if cfg.has_section("env"):
		for key in cfg.get_section_keys("env"):
			OS.set_environment(key, str(cfg.get_value("env", key)))
	var out := {}
	if cfg.has_section("probe"):
		for key in cfg.get_section_keys("probe"):
			out[key] = cfg.get_value("probe", key)
	return out
