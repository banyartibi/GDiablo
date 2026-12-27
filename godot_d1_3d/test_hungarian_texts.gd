extends SceneTree

# Engine-free. The game reads assets/hu.gmo, which is made from DevilutionX/Translations/hu.po by hand:
#   msgfmt -o assets/hu.gmo DevilutionX/Translations/hu.po
# Every text of the .po must be in it, or the player reads English (plan item 105: sixteen of them did).

var fails := 0


func _init() -> void:
	var at := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var made := _made(FileAccess.get_file_as_bytes(at.path_join("assets/hu.gmo")))
	var missing := []
	var written := _written(FileAccess.get_file_as_string(at.path_join("DevilutionX/Translations/hu.po")))
	for text: String in written:
		if made.get(text) != written[text]:
			missing.append(text)
	_check(written.size() > 2000, "%d texts in hu.po" % written.size())
	_check(missing.is_empty(), "all of them in hu.gmo; not there: %d %s" % [missing.size(), missing.slice(0, 20)])
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		fails += 1


## The texts of a .gmo: English (with its context before a \4) to Hungarian.
func _made(b: PackedByteArray) -> Dictionary:
	var out := {}
	var count := b.decode_u32(8)
	var from := b.decode_u32(12)
	var to := b.decode_u32(16)
	var text := func(table: int, i: int) -> String:
		var start := b.decode_u32(table + i * 8 + 4)
		return b.slice(start, start + b.decode_u32(table + i * 8)).get_string_from_utf8()
	for i in count:
		out[text.call(from, i)] = text.call(to, i)
	return out


## Those of a .po, without plurals, unfinished ones and those marked fuzzy.
func _written(po: String) -> Dictionary:
	var out := {}
	for entry in po.replace("\r", "").split("\n\n"):
		if entry.contains("\n#, fuzzy") or entry.begins_with("#, fuzzy") or entry.contains("msgid_plural"):
			continue
		var parts := {"msgctxt": "", "msgid": "", "msgstr": ""}
		var part := ""
		for line in entry.split("\n"):
			if line.begins_with("#"):
				continue
			for name in parts:
				if line.begins_with(name + " "):
					part = name
					line = line.trim_prefix(name + " ")
			if part != "" and line.length() > 1:
				parts[part] += line.substr(1, line.length() - 2).c_unescape()
		if parts["msgid"] != "" and parts["msgstr"] != "":
			out[parts["msgid"] if parts["msgctxt"] == "" else parts["msgctxt"] + char(4) + parts["msgid"]] = parts["msgstr"]
	return out
