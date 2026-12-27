extends SceneTree
# Plan item 81: every sound the game can load must come through DiabloBridge.load_wav_stream as a valid
# stream. Some original WAVs overstate a chunk size (owner's log 2026-12-16: 17x "p_position > length",
# 2x "Reading less data than requested" from Godot's strict parser); the bridge's tolerant parser clamps
# those. This suite loads all of them (the effect table in effects.cpp plus every monster sound built
# from monstdat.cpp, like InitMonsterSND does) and checks each file's chunks itself:
#   - a file the tolerant parser would reject (no fmt/data, not 8/16-bit PCM) would fall back to the
#     strict parser and its errors, so there must be none;
#   - the stream's data must be exactly the data chunk clamped to the bytes present.
# Needs the MPQ (engine suite). Files a Diablo-only MPQ lacks (Hellfire sounds) are counted, not failed.

static var MPQ_DIR := OS.get_environment("HOME").path_join(".local/share/diasurgical/devilution")


# Counts the engine errors and warnings printed while the WAVs load (Godot 4.5+ Logger): the strict
# parser's "p_position > length" / "Reading less data than requested" are exactly what item 81 is about.
class ErrCounter extends Logger:
	var lock := Mutex.new()
	var lines: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		lock.lock()
		lines.append("%s %s (%s:%d %s)" % [code, rationale, file.get_file(), line, function])
		lock.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


func _wav_paths() -> PackedStringArray:
	# an export has no project folder around it; run_tests_windows.sh says where it is
	var repo := OS.get_environment("D1DE_TEST_REPO") if OS.has_feature("template") else ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var src := repo.path_join("DevilutionX/Source")
	var out := {}
	var eff := FileAccess.get_file_as_string(src.path_join("effects.cpp"))
	var re_wav := RegEx.create_from_string("\"([^\"]*\\.wav)\"")
	for m in re_wav.search_all(eff):
		out[m.get_string(1).replace("\\\\", "/").to_lower()] = true
	var mon := FileAccess.get_file_as_string(src.path_join("monstdat.cpp"))
	# /* MT_X */ { P_("monster", "Name"), assetsSuffix, soundSuffix, trnFile, availability, width, image,
	#   hasSpecial, hasSpecialSound, ...
	var re_mon := RegEx.create_from_string(
		"(?m)^/\\*[^*]*\\*/\\s*\\{\\s*P_\\(\"monster\",\\s*\"[^\"]*\"\\),\\s*(\"[^\"]*\"|nullptr),\\s*(\"[^\"]*\"|nullptr),"
		+ "\\s*[^,]*,\\s*[^,]*,\\s*[^,]*,\\s*[^,]*,\\s*(true|false),\\s*(true|false)")
	var monsters := 0
	for m in re_mon.search_all(mon):
		monsters += 1
		var base := m.get_string(2) if m.get_string(2) != "nullptr" else m.get_string(1)
		base = base.trim_prefix("\"").trim_suffix("\"").replace("\\\\", "/").to_lower()
		var prefixes := ["a", "h", "d"]
		if m.get_string(4) == "true":
			prefixes.append("s")
		for p in prefixes:
			for j in [1, 2]:
				out["monsters/%s%s%d.wav" % [base, p, j]] = true
	print("sources: ", out.size(), " paths (", monsters, " monster types)")
	var keys := PackedStringArray(out.keys())
	keys.sort()
	return keys


# Walks the RIFF chunks like the bridge's wav_load_tolerant(). Returns
# {ok: the tolerant parser accepts it, data_len: clamped data size, clamped: a chunk overstated its size}.
func _scan(b: PackedByteArray) -> Dictionary:
	var r := {"ok": false, "data_len": -1, "clamped": ""}
	var n := b.size()
	if n < 12 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE":
		return r
	var tag := -1
	var ch := -1
	var rate := -1
	var bits := -1
	var data_len := -1
	var data_off := -1
	var pos := 12
	while pos + 8 <= n:
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var sz := b.decode_u32(pos + 4)
		var avail := n - (pos + 8)
		if sz > avail and tag >= 0 and data_len >= 0:
			# junk after fmt and data: the bridge stops there (fballbow.wav's misaligned 'ISTn')
			r.clamped = "junk after data: '%s' %d > %d" % [id, sz, avail]
			break
		if sz > avail:
			if r.clamped == "":
				r.clamped = "%s %d > %d" % [id, sz, avail]
			sz = avail
		if id == "fmt " and sz >= 16:
			tag = b.decode_u16(pos + 8)
			ch = b.decode_u16(pos + 10)
			rate = b.decode_u32(pos + 12)
			bits = b.decode_u16(pos + 22)  # tag u16, channels u16, rate u32, byte rate u32, block align u16, bits u16
		elif id == "data":
			data_len = sz
			data_off = pos + 8
		pos += 8 + sz + (sz & 1)
	r.data_len = data_len
	r.data_off = data_off
	r.bits = bits
	r.ch = ch
	r.rate = rate
	r.ok = data_len >= 0 and tag == 1 and (bits == 8 or bits == 16) and ch >= 1 and ch <= 2 and rate > 0
	return r


# The first sample that differs from the file, or -1. 8-bit WAVs are unsigned (silence is 128) and Godot's 8-bit format
# is signed: passed on unconverted, every effect was a nearly full-scale square of noise (2026-12-21 to 12-22).
func _wrong_sample(b: PackedByteArray, s: Dictionary, data: PackedByteArray) -> int:
	if int(s.bits) == 16:
		return -1 if data == b.slice(s.data_off, s.data_off + s.data_len) else 0
	for i in range(0, data.size(), 7):
		if data.decode_s8(i) != b[s.data_off + i] - 128:
			return i
	return -1


func _init() -> void:
	print("==================================================")
	print(" Item 81: every game WAV loads through the bridge")
	print("==================================================")
	if not ClassDB.class_exists("DiabloBridge"):
		print("FAIL: DiabloBridge not found")
		quit(1)
		return
	var paths := _wav_paths()
	if paths.size() < 1000:
		print("FAIL: only ", paths.size(), " WAV paths parsed from the engine sources")
		quit(1)
		return
	var bridge = ClassDB.instantiate("DiabloBridge")
	root.add_child(bridge)
	bridge.init_engine(MPQ_DIR)
	var waited := 0
	while not bridge.is_engine_ready() and waited < 200:
		OS.delay_msec(20)
		waited += 1
	if not bridge.is_engine_ready():
		print("FAIL: engine not ready")
		quit(1)
		return

	var trace := OS.get_environment("WAV_TRACE") != ""
	var errs := ErrCounter.new()
	OS.add_logger(errs)
	var loaded := 0
	var absent := 0
	var clamped := []
	var bad := 0
	for p in paths:
		var bytes: PackedByteArray = bridge.get_asset_bytes(p)
		if bytes.is_empty():
			absent += 1
			continue
		var s := _scan(bytes)
		if not s.ok:
			bad += 1
			print("FAIL: %s would fall back to the strict parser (%d bytes)" % [p, bytes.size()])
			continue
		if trace:
			print("TRACE ", p)
		var stream = bridge.load_wav_stream(p, false)
		if stream == null or not (stream is AudioStreamWAV):
			bad += 1
			print("FAIL: %s did not load" % p)
			continue
		if stream.data.size() != int(s.data_len):
			bad += 1
			print("FAIL: %s data %d bytes, chunk says %d" % [p, stream.data.size(), s.data_len])
			continue
		var want_fmt := AudioStreamWAV.FORMAT_16_BITS if int(s.bits) == 16 else AudioStreamWAV.FORMAT_8_BITS
		if stream.format != want_fmt or stream.stereo != (int(s.ch) == 2) or stream.mix_rate != int(s.rate):
			bad += 1
			print("FAIL: %s format %d stereo %s rate %d, file says %d-bit %d ch %d Hz" % [p, stream.format,
				stream.stereo, stream.mix_rate, s.bits, s.ch, s.rate])
			continue
		var wrong := _wrong_sample(bytes, s, stream.data)
		if wrong >= 0:
			bad += 1
			if bad <= 5:
				print("FAIL: %s sample %d is %d, the file says %d of 0..255" % [p, wrong, stream.data.decode_s8(wrong), bytes[s.data_off + wrong]])
			continue
		loaded += 1
		if s.clamped != "":
			clamped.append("%s (%s)" % [p, s.clamped])
	OS.remove_logger(errs)
	print("loaded ", loaded, ", not in this MPQ ", absent, ", rejected ", bad)
	# The bridge names a clamped chunk once per file on purpose; anything else is a parser error.
	var parse_errors := errs.lines.filter(func(l): return not l.contains("load_wav_stream"))
	print("engine errors while loading: ", parse_errors.size())
	for l in parse_errors.slice(0, 5):
		print("  error: ", l)
	if not parse_errors.is_empty():
		bad += 1
		print("FAIL: %d engine error(s) while loading the WAVs (item 81)" % parse_errors.size())
	print("files with a broken chunk (the item-81 files): ", clamped.size())
	for c in clamped:
		print("  broken chunk: ", c)
	bridge.quit_engine()
	if loaded < 900:
		print("FAIL: only ", loaded, " WAVs loaded")
		quit(1)
		return
	print("PASS" if bad == 0 else "FAIL: %d WAV(s) rejected" % bad)
	quit(0 if bad == 0 else 1)
