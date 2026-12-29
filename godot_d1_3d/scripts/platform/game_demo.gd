extends Node

## Fetches Blizzard's free demo of Diablo, when the player asks for it (plan item 149): the installer from Blizzard's own
## server, out of which only the demo's data is taken; when that one does not give it, the data from one of two reserves
## (owner, 2026-12-29). Nothing of it is part of our packages, and the installer never runs.

const Archive = preload("res://scripts/platform/game_archive.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")

const PIECE := 4 << 20                 # at most so much in one frame

signal progress(done: int, all: int)
signal finished(problem: String)       # "", "net", "wrong" or "write"

## Where it is, in the order they are asked: the address and what its file's SHA-256 must be. Blizzard's server has no secure
## address, so the sum decides. DevilutionX's file is the same demo, packed smaller.
var sources: Array = [
	["http://ftp.blizzard.com/pub/demos/diablosw.exe", "d2bbdc06850303a936b0184c8cf47a3df61b107fdc600720a4322ea9f862d3b6"],
	["https://github.com/banyartibi/GDiablo/releases/download/demo-1996/spawn.mpq", "ea7de65bd1f12f1d04561c62a68f80eb36341e224974e1d93931fe82dc814e75"],
	["https://github.com/diasurgical/devilutionx-assets/releases/download/v5/spawn.mpq", "64427cd7c1ba904eaa2e0031c16a6b136d0ecef9abc888c5ff8344b459356e38"],
]
var target := ""                       # the game's folder
var longest_silence := 20.0            # seconds without a byte; then the next source is asked

var _ask: HTTPRequest = null
var _thread: Thread = null
var _source := 0
var _had := 0
var _silent := 0.0


func busy() -> bool:
	return _ask != null or _thread != null


func fetch() -> void:
	if busy():
		return
	DirAccess.make_dir_recursive_absolute(target)
	_source = 0
	_begin()


func _begin() -> void:
	_had = 0
	_silent = 0.0
	_ask = HTTPRequest.new()
	# No thread: that one waits for the server inside a read, and cancel_request() waits for it. With a server that says
	# nothing the whole game stood still, the X too.
	_ask.use_threads = false
	_ask.download_chunk_size = PIECE
	_ask.download_file = _installer()
	_ask.request_completed.connect(_on_came)
	add_child(_ask)
	if _ask.request(sources[_source][0]) != OK:
		_end("net")


## The player does not want it any more. What is being unpacked already is finished.
func stop() -> void:
	if _ask != null:
		_forget()


func _installer() -> String:
	return target.path_join("diablosw.exe.part")


func _forget() -> void:
	if _ask != null:
		_ask.cancel_request()
		_ask.queue_free()
		_ask = null
	DirAccess.remove_absolute(_installer())


func _end(problem: String) -> void:
	_forget()
	if problem in ["net", "wrong"] and _source + 1 < sources.size():
		_source += 1
		_begin()
	else:
		finished.emit(problem)


func _process(delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		var problem: String = _thread.wait_to_finish()
		_thread = null
		_end(problem)
	elif _ask != null:
		var has := _ask.get_downloaded_bytes()
		_silent = 0.0 if has != _had else _silent + delta
		if has != _had:
			_had = has
			progress.emit(has, maxi(_ask.get_body_size(), has))
		if _silent > longest_silence:
			_end("net")


func _on_came(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR or result == HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN:
		_end("write")
	elif result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_end("net")
	else:
		_ask.queue_free()
		_ask = null
		_thread = Thread.new()
		_thread.start(unpack.bind(_installer(), sources[_source][1]))


## Takes the demo's data out of the installer into the game's folder, or puts it there as it came.
func unpack(came: String, sum: String) -> String:
	if FileAccess.get_sha256(came) != sum:
		return "wrong"
	var path := target.path_join(GamePaths.DEMO)
	var head := FileAccess.open(came, FileAccess.READ)
	var whole := false
	if head.get_buffer(3).get_string_from_ascii() == "MPQ":
		head = null
		whole = DirAccess.rename_absolute(came, path + ".part") == OK
	else:
		head = null
		var data: PackedByteArray = ClassDB.class_call_static("DiabloBridge", "read_from_archive", came, GamePaths.DEMO)
		var file := FileAccess.open(path + ".part", FileAccess.WRITE)
		if data.is_empty() or file == null:
			return "wrong" if data.is_empty() else "write"
		whole = file.store_buffer(data) and file.get_error() == OK
		file.close()
	if whole:
		var read := FileAccess.open(path + ".part", FileAccess.READ)
		whole = read != null and Archive.problem(read) == "" and Archive.kind(read) == "trial"
		read = null
	if whole and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)       # a broken one; not every system puts a file over another
	if not whole or DirAccess.rename_absolute(path + ".part", path) != OK:
		DirAccess.remove_absolute(path + ".part")
		return "write"
	return ""


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	_forget()
