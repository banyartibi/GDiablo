extends Node

## A hero out of the game as a file, and into it (plan item 143): what the PC's and the phone's hero choice share. The engine
## reads, judges and stores the save (hero_file.h); here are the file choosers and the words. The stash is the player's, not
## the hero's, and stays where it is.

signal said(title: String, text: String)
## A hero of the same name and class is here already: the player decides, then settle().
signal twin_found(who: Dictionary, twin: Dictionary)
signal came_in(save_num: int)

const PROBLEMS := {
	"no_hero": "This is not a hero of this game, or a part of the file is missing.",
	"hellfire": "This hero comes from Hellfire, which is missing here.",
	"class": "This hero's class is switched off in the settings.",
}
const LARGEST := 64 << 20              # bytes; a hero with a whole game is 1 to 2 MB
const HERO_CHOICE := 2                 # get_menu_mode()

var bridge: Object = null
## (save, title, file name, done(ok, paths, filter)) -> Error. Tests put their own here.
var choose := _system_chooser
## (path, bytes) -> bool: writes to a place that only the phone itself can open.
var stream := _phone_stream

var _file := PackedByteArray()         # the one that waits for settle()
var _who := {}


func take_out(hero: Dictionary) -> void:
	var number := int(hero.get("save_num", -1))
	var ending := "hsv" if bridge.is_hellfire() else "sv"
	var hero_name := str(hero.get("name", "?"))
	var bytes: PackedByteArray = bridge.read_hero_file(number)
	if bytes.is_empty():               # the owner's phone, 0.3.0: here it ended at once. The log and the message say why.
		var save := "single_%d.%s" % [number, ending]
		var path := OS.get_environment("D1DE_SAVE_DIR").path_join(save)
		bytes = FileAccess.get_file_as_bytes(path)
		var why := "%s, menu %d, %s" % [save, bridge.get_menu_mode(), error_string(FileAccess.get_open_error())]
		print("[hero file] the engine gave nothing: %s, %d bytes in %s" % [why, bytes.size(), path])
		if bytes.is_empty():
			said.emit(tr("Export Hero"), "%s\n(%s)" % [tr("The file could not be read."), why])
			return
	var file := "%s_%d.%s" % [hero_name.validate_filename(), int(hero.get("level", 1)), ending]
	_ask(true, tr("Export Hero"), file, func(path: String) -> void:
		var why := _write(path, bytes)
		said.emit(tr("Export Hero"), (tr("%s is in the file now.") % hero_name) if why == "" else "%s\n(%s)" % [tr("The file could not be written."), why]))


## `heroes`: those in the list, to find one like him.
func take_in(heroes: Array) -> void:
	_ask(false, tr("Import Hero"), "", _look.bind(heroes))


## `over`: the save number whose place he takes, or -1 for one of his own.
func settle(over: int) -> void:
	if _file.is_empty():
		return
	bridge.look_at_hero_file(_file)
	_file = PackedByteArray()
	var save: int = bridge.take_hero_file(over)
	if save >= 0:
		came_in.emit(save)
	said.emit(tr("Import Hero"), (tr("%s is in the list now.") % _who["name"]) if save >= 0 else tr("There is no room for another hero."))


func _look(path: String, heroes: Array) -> void:
	if bridge.get_menu_mode() != HERO_CHOICE:      # the system's chooser does not stop the game's menu
		return
	var from := FileAccess.open(path, FileAccess.READ)
	if from == null:
		said.emit(tr("Import Hero"), tr("The file could not be read."))
		return
	var bytes := from.get_buffer(from.get_length()) if from.get_length() <= LARGEST else PackedByteArray()
	_who = bridge.look_at_hero_file(bytes)
	bridge.look_at_hero_file(PackedByteArray())    # nothing waits in the save folder while the player thinks
	if _who["problem"] != "":
		said.emit(tr("Import Hero"), tr(PROBLEMS[_who["problem"]]))
		return
	_file = bytes
	for h: Dictionary in heroes:
		if h.get("name", "") == _who["name"] and int(h.get("class_id", -1)) == int(_who["class_id"]):
			twin_found.emit(_who, h)
			return
	settle(-1)


func twin_text(who: Dictionary, twin: Dictionary) -> String:
	return tr("%s is here already, at level %d.\nIn the file: level %d.") % [who["name"], int(twin["level"]), int(who["level"])]


## "" when it is written, or what went wrong.
func _write(path: String, bytes: PackedByteArray) -> String:
	var to := FileAccess.open(path, FileAccess.WRITE)
	var why := FileAccess.get_open_error() if to == null else (OK if to.store_buffer(bytes) else ERR_FILE_CANT_WRITE)
	if to != null:
		to.close()
	# Godot empties the file before it writes, which a cloud's folder (a pipe) does not allow.
	if why != OK and path.begins_with("content://") and stream.call(path, bytes) == true:
		why = OK
	if why == OK:
		return ""
	print("[hero file] not written: %s, %s" % [error_string(why), path])
	return error_string(why)


func _phone_stream(path: String, bytes: PackedByteArray) -> bool:
	var runtime: Object = Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null
	if runtime == null:
		return false
	var java: Object = Engine.get_singleton("JavaClassWrapper")
	var place: Object = java.wrap("android.net.Uri").parse(path)
	var out: Object = runtime.getApplicationContext().getContentResolver().openOutputStream(place, "wt")
	if out == null:
		return false
	out.write(bytes)
	out.close()
	return java.get_exception() == null


func _ask(save: bool, title: String, file: String, then: Callable) -> void:
	var done := func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
		if ok and not paths.is_empty():
			then.call_deferred(paths[0])
	if choose.call(save, title, file, done) != OK:
		said.emit(title, tr("The file chooser does not open."))


func _system_chooser(save: bool, title: String, file: String, done: Callable) -> int:
	var mode := DisplayServer.FILE_DIALOG_MODE_SAVE_FILE if save else DisplayServer.FILE_DIALOG_MODE_OPEN_FILE
	if OS.has_feature("android"):      # it filters by kinds of files, and has none for these
		return DisplayServer.file_dialog_show(title, "", file, false, mode, PackedStringArray(), done)
	var kinds := PackedStringArray(["*.hsv,*.sv;Diablo", "*;*"])
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE) \
			and DisplayServer.file_dialog_show(title, OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS), file, false, mode, kinds, done) == OK:
		return OK
	_own_chooser(save, title, file, kinds, done)
	return OK


# A Linux without a desktop's chooser.
func _own_chooser(save: bool, title: String, file: String, kinds: PackedStringArray, done: Callable) -> void:
	var box := FileDialog.new()
	box.access = FileDialog.ACCESS_FILESYSTEM
	box.file_mode = FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	box.title = title
	box.filters = kinds
	box.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	box.current_file = file
	box.file_selected.connect(func(path: String) -> void: done.call(true, PackedStringArray([path]), 0))
	box.visibility_changed.connect(func() -> void:
		if not box.visible:
			box.queue_free())
	add_child(box)
	box.popup_centered(Vector2i(900, 640))
