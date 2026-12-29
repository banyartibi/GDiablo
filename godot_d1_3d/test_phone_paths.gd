extends SceneTree

# Plan item 88, stage 1, task 2: where the game finds its files, on the PC and on a phone. Engine-free.

const GamePaths = preload("res://scripts/platform/game_paths.gd")
const PhoneSetup = preload("res://scripts/platform/phone_setup.gd")
const RawImage = preload("res://scripts/platform/raw_image.gd")
const ICON := "res://assets/icons/hud/portal_icon.png"
const MPQ_HEAD := [0x4D, 0x50, 0x51, 0x1A]

var _fails := 0
var _tmp := ""


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	z.open(path)
	for name: String in files:
		z.start_file(name)
		z.write_file((files[name] as String).to_utf8_buffer())
		z.close_file()
	z.close()


func _remove_tree(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


func _scripts(dir: String, out: PackedStringArray) -> void:
	for d in DirAccess.get_directories_at(dir):
		_scripts(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))


func _test_data_dir() -> void:
	var before := OS.get_environment("D1DE_DATA_DIR")
	OS.set_environment("D1DE_DATA_DIR", "/somewhere/else")
	_check(GamePaths.data_dir() == "/somewhere/else", "the data folder follows D1DE_DATA_DIR")
	OS.unset_environment("D1DE_DATA_DIR")
	var own := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")
	if OS.has_feature("windows"):
		own = OS.get_environment("APPDATA").replace("\\", "/").path_join("DiabloDefinitiveEdition")
	_check(GamePaths.data_dir() == own, "without it the PC's own data folder")
	if before != "":
		OS.set_environment("D1DE_DATA_DIR", before)


# The head of an archive, and a table behind it with `n` names and places.
func _archive(n: int) -> PackedByteArray:
	var out := PackedByteArray(MPQ_HEAD)
	out.resize(32 + n * 32)
	for at in [[4, 32], [16, 32], [20, 32 + n * 16], [24, n], [28, n]]:
		out.encode_u32(at[0], at[1])
	return out


func _test_missing_files() -> void:
	var dir := _tmp.path_join("data")
	DirAccess.make_dir_recursive_absolute(dir)
	_check(GamePaths.missing_files(dir).size() == 5, "an empty folder misses all five game files")
	for name in GamePaths.GAME_FILES:
		_write(dir.path_join(name), _archive(2))
	_check(GamePaths.missing_files(dir).is_empty(), "five whole archives are enough")
	_write(dir.path_join("DIABDAT.MPQ"), _archive(2).slice(0, 40))
	_check(GamePaths.missing_files(dir) == PackedStringArray(["DIABDAT.MPQ"]), "one whose end is missing is not")
	_write(dir.path_join("DIABDAT.MPQ"), PackedByteArray([0x4D, 0x50, 0x51]))
	_check(GamePaths.missing_files(dir) == PackedStringArray(["DIABDAT.MPQ"]), "a file cut short counts as missing")
	_write(dir.path_join("DIABDAT.MPQ"), PackedByteArray([1, 2, 3, 4, 5]))
	_check(GamePaths.missing_files(dir) == PackedStringArray(["DIABDAT.MPQ"]), "a file that is no MPQ counts as missing")


func _test_unpack() -> void:
	var zip := _tmp.path_join("core.zip")
	var target := _tmp.path_join("core")
	_zip(zip, {"data/a.txt": "one", "top.gmo": "two"})
	_check(PhoneSetup.unpack(zip, target, "v1") == OK, "unpacking reports success")
	_check(FileAccess.get_file_as_string(target.path_join("data/a.txt")) == "one", "a file in a folder is there")
	_check(FileAccess.get_file_as_string(target.path_join("top.gmo")) == "two", "a file at the top is there")
	_write(target.path_join("data/a.txt"), "changed".to_utf8_buffer())
	PhoneSetup.unpack(zip, target, "v1")
	_check(FileAccess.get_file_as_string(target.path_join("data/a.txt")) == "changed", "the same version is not unpacked again")
	PhoneSetup.unpack(zip, target, "v2")
	_check(FileAccess.get_file_as_string(target.path_join("data/a.txt")) == "one", "a new version is unpacked over the old one")
	_write(target.path_join("data/a.txt"), "changed".to_utf8_buffer())
	DirAccess.remove_absolute(target.path_join("version.txt"))
	PhoneSetup.unpack(zip, target, "v2")
	_check(FileAccess.get_file_as_string(target.path_join("data/a.txt")) == "one", "an unpacking that was cut off is done afresh")
	_check(PhoneSetup.unpack(_tmp.path_join("none.zip"), _tmp.path_join("core2"), "v1") != OK, "a missing package is an error")
	var left := Array(DirAccess.get_files_at(target)) + Array(DirAccess.get_files_at(_tmp.path_join("core2")))
	_check(not left.has("unpacking.zip"), "the copy of the package is gone afterwards (%s)" % [left])
	_check(not FileAccess.file_exists(_tmp.path_join("core2/version.txt")), "and leaves no version behind")


func _test_test_file() -> void:
	var path := _tmp.path_join("phone_test.cfg")
	_write(path, "[env]\nD1DE_TEST_PHONE_VALUE=\"17\"\nD1DE_TEST_PHONE_NUMBER=3\n[probe]\nheat=15\n".to_utf8_buffer())
	var probe: Dictionary = PhoneSetup.apply_test_file(path)
	_check(OS.get_environment("D1DE_TEST_PHONE_VALUE") == "17", "the test file sets an environment variable")
	_check(OS.get_environment("D1DE_TEST_PHONE_NUMBER") == "3", "a number too")
	_check(probe == {"heat": 15}, "and gives back the probe's settings")
	_check(PhoneSetup.apply_test_file(_tmp.path_join("none.cfg")).is_empty(), "without the file nothing happens")


func _test_raw_image() -> void:
	var from_file := RawImage.load_image(ICON)
	var imported := RawImage.from_import(ICON)
	_check(from_file != null and imported != null, "an icon comes from the file and from its import")
	if from_file == null or imported == null:
		return
	from_file.convert(Image.FORMAT_RGBA8)
	imported.convert(Image.FORMAT_RGBA8)
	var same := from_file.get_size() == imported.get_size()
	if same:
		for y in from_file.get_height():
			for x in from_file.get_width():
				var a := from_file.get_pixel(x, y)
				var b := imported.get_pixel(x, y)
				# Godot's import recolours nearly clear pixels (fix_alpha_border, alpha under 20 of 255)
				if a.a8 != b.a8 or (a.a8 >= 20 and a != b):
					same = false
	_check(same, "both ways give the same picture")
	_check(RawImage.load_image("res://assets/icons/hud/none.png") == null, "no picture where there is none")


func _test_sources() -> void:
	var files := PackedStringArray()
	_scripts("res://scripts", files)
	var disk_pictures := PackedStringArray()
	var home := PackedStringArray()
	for path in files:
		if "/perf/" in path or "/tools/" in path or "capture_" in path or path.ends_with("/raw_image.gd"):
			continue
		var text := FileAccess.get_file_as_string(path)
		if "load_from_file(ProjectSettings.globalize_path(" in text:
			disk_pictures.append(path)
		if "/home/" in text:
			home.append(path)
	_check(disk_pictures.is_empty(), "no script reads a picture by its place on the disk %s" % [disk_pictures])
	_check(home.is_empty(), "no script names a home folder %s" % [home])


func _initialize() -> void:
	_tmp = OS.get_cache_dir().path_join("d1de_test_phone_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp)
	GamePaths.places_file = "user://no_such_places.cfg"
	_test_data_dir()
	_test_missing_files()
	_test_unpack()
	_test_test_file()
	_test_raw_image()
	_test_sources()
	_remove_tree(_tmp)
	print("RESULT: %s" % ("ok" if _fails == 0 else "%d failed" % _fails))
	quit(0 if _fails == 0 else 1)
