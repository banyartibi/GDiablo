extends RefCounted

## Reads as much of one of the game's archives (MPQ) as tells which one it is and whether it is whole, before the engine
## runs: the head, and the coded table of the files' names (plan item 88, stage 4).

const HEAD := 32
const MOST_NAMES := 1 << 16
const FREE := 0xFFFFFFFF               # an entry of the table that holds no file
const M := 0xFFFFFFFF

## One file that only this archive has.
const MARKS := {
	"DIABDAT.MPQ": "levels\\l4data\\l4.cel",
	"hellfire.mpq": "nlevels\\l5data\\l5.cel",
	"hfmonk.mpq": "plrgfx\\monk\\mha\\mhaas.cl2",
	"hfmusic.mpq": "music\\dlvlf.wav",
	"hfvoice.mpq": "sfx\\hellfire\\cowsut1.wav",
}
const TRIAL := "ui_art\\title.pcx"     # the free trial has it too, but not the fourth dungeon

static var _codes := PackedInt64Array()


## "" for an archive that is all there, else "wrong" (no archive) or "short" (its end is missing).
static func problem(file: FileAccess) -> String:
	if file == null:
		return "unreadable"
	var length := file.get_length()
	file.seek(0)
	var head := file.get_buffer(HEAD)
	if head.size() < HEAD or head.decode_u32(0) != 0x1A51504D or head.decode_u32(4) < HEAD:
		return "wrong"
	# the tables: where they begin, how many entries of 16 bytes
	for at in [16, 20]:
		if head.decode_u32(at) + head.decode_u32(at + 8) * 16 > length:
			return "short"
	return ""


## The game's name for this archive (a key of MARKS), "trial" for the free one, "" for any other. For one without a problem.
static func kind(file: FileAccess) -> String:
	file.seek(0)
	var head := file.get_buffer(HEAD)
	var count := head.decode_u32(24)
	if count == 0 or count > MOST_NAMES:
		return ""
	file.seek(head.decode_u32(16))
	var bytes := file.get_buffer(count * 16)
	var words := PackedInt64Array()
	words.resize(bytes.size() / 4)
	for i in words.size():
		words[i] = bytes.decode_u32(i * 4)
	words = coded(words, name_hash("(hash table)", 3), false)
	var names := {}
	for i in range(0, words.size() - 3, 4):
		if words[i + 3] != FREE:
			names[Vector2i(words[i], words[i + 1])] = true
	for archive in MARKS:
		if names.has(_id(MARKS[archive])):
			return archive
	return "trial" if names.has(_id(TRIAL)) else ""


static func _id(path: String) -> Vector2i:
	return Vector2i(name_hash(path, 1), name_hash(path, 2))


## `type`: 0 the place in the table, 1 and 2 the name's two halves, 3 a key.
static func name_hash(text: String, type: int) -> int:
	_make_codes()
	var a := 0x7FED7FED
	var b := 0xEEEEEEEE
	for c in text.to_upper().to_ascii_buffer():
		a = (_codes[(type << 8) + c] ^ ((a + b) & M)) & M
		b = (c + a + b + (b << 5) + 3) & M
	return a


static func coded(words: PackedInt64Array, key: int, encode: bool) -> PackedInt64Array:
	_make_codes()
	var out := words.duplicate()
	var b := 0xEEEEEEEE
	for i in out.size():
		b = (b + _codes[0x400 + (key & 0xFF)]) & M
		var given := out[i]
		out[i] = given ^ ((key + b) & M)
		var plain := given if encode else out[i]
		key = ((((~key & M) << 21) + 0x11111111) & M) | (key >> 11)
		b = (plain + b + (b << 5) + 3) & M
	return out


static func _make_codes() -> void:
	if not _codes.is_empty():
		return
	var codes := PackedInt64Array()
	codes.resize(0x500)
	var s := 0x00100001
	for i in 256:
		for j in 5:
			s = (s * 125 + 3) % 0x2AAAAB
			var high := (s & 0xFFFF) << 16
			s = (s * 125 + 3) % 0x2AAAAB
			codes[i + j * 256] = high | (s & 0xFFFF)
	_codes = codes
