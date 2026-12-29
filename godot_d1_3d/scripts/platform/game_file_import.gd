extends Node

## Copies the game files that the player chose into the game's own folder, one after the other, on a thread (plan item 88,
## stage 4). On Android a chosen file has a content:// address, which only FileAccess can open, and only while the app runs.
## A file is written beside its place and put there when it is whole. On a PC nothing is copied: the game remembers the place.

const Archive = preload("res://scripts/platform/game_archive.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")

const PIECE := 4 << 20
const SPARE := 100 << 20               # what stays free on the phone for saves and for Android
const PART := ".part"

signal progress(done: int, all: int)
## `file`: the game's name for it, or, with a problem, the chosen file's own as far as it is known. `problem`: "", "unreadable",
## "wrong", "short", "room" (see `lacking_mb`) or "write".
signal finished(file: String, problem: String)

var in_place := false                  # a PC
var target := ""                       # the game's folder
var current := ""                      # the file that is being copied
var lacking_mb := 0
## How many bytes the folder can take; 0 when nobody knows.
var free_bytes := func() -> int:
	var dir := DirAccess.open(target)
	return dir.get_space_left() if dir != null else 0

var _thread: Thread = null
var _stop := false


func busy() -> bool:
	return _thread != null


func take(uris: PackedStringArray) -> void:
	if busy() or uris.is_empty():
		return
	_stop = false
	var free: int = free_bytes.call()
	_thread = Thread.new()
	_thread.start(_work.bind(uris, free))


func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		_thread.wait_to_finish()
		_thread = null


func _exit_tree() -> void:
	_stop = true
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


func _work(uris: PackedStringArray, free: int) -> void:
	for uri in uris:
		if _stop:
			return
		var end := _one(uri, free)
		if end[1] == "":
			free = maxi(free - int(end[2]), 1) if free > 0 else 0
		_set_current.call_deferred("")
		_tell_end.call_deferred(end[0], end[1], uri if in_place else "")


func _set_current(file: String) -> void:
	current = file


func _tell_end(file: String, problem: String, stays_at: String) -> void:
	if problem == "" and stays_at != "":
		GamePaths.remember(file, stays_at)
	finished.emit(file, problem)


func _tell_progress(done: int, all: int) -> void:
	progress.emit(done, all)


func _one(uri: String, free: int) -> Array:
	var shown := shown_name(uri)
	var from := FileAccess.open(uri, FileAccess.READ)
	var problem := Archive.problem(from)
	if problem != "":
		return [shown, problem]
	var file := GamePaths.known(from)
	if file == "":
		return [shown, "wrong"]
	if in_place:
		return [file, "", 0]
	var size := from.get_length()
	if free > 0 and size + SPARE > free:
		lacking_mb = ceili((size + SPARE - free) / float(1 << 20))
		return [file, "room"]
	_set_current.call_deferred(file)
	problem = _copy(from, size, target.path_join(file))
	return [file, problem, size]


func _copy(from: FileAccess, size: int, path: String) -> String:
	var part := path + PART
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var to := FileAccess.open(part, FileAccess.WRITE)
	if to == null:
		return "write"
	var problem := ""
	var done := 0
	from.seek(0)
	while done < size and problem == "" and not _stop:
		var piece := from.get_buffer(mini(PIECE, size - done))
		if piece.is_empty():
			problem = "unreadable"
		elif not to.store_buffer(piece) or to.get_error() != OK:
			problem = "write"
		else:
			done += piece.size()
			_tell_progress.call_deferred(done, size)
	to.close()
	from = null
	if problem == "" and not _stop:
		var copy := FileAccess.open(part, FileAccess.READ)
		if copy == null or copy.get_length() != size or Archive.problem(copy) != "":
			problem = "write"
	if problem == "" and not _stop:
		if DirAccess.rename_absolute(part, path) != OK:
			# not every system puts a file over another
			DirAccess.remove_absolute(path)
			if DirAccess.rename_absolute(part, path) != OK:
				problem = "write"
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(part)
	return problem


## The end of the address: "content://.../document/primary%3ADownload%2FDIABDAT.MPQ" is DIABDAT.MPQ. Some of Android's
## addresses hold only a number; then it is "".
static func shown_name(uri: String) -> String:
	var file := uri.uri_decode().replace(":", "/").get_file()
	return file if file.contains(".") else ""
