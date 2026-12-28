extends SceneTree

const GameLanguage = preload("res://scripts/ui/game_language.gd")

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
	_test_vitality(made)
	print("ALL PASS" if fails == 0 else "FAILED: %d" % fails)
	quit(1 if fails > 0 else 0)


## What half of a Warlock's Vitality counts for: weapons, not armor (the owner, 2026-12-27, before a Full Plate Mail he could
## not wear). In Hungarian Vitality is "Egészség", as on the character sheet; "Életerő" is Life.
func _test_vitality(made: Dictionary) -> void:
	var said := {}
	for text: String in made:
		if text.begins_with("Binds a weakened demon."):
			said["Bind's card"] = made[text]
	var classes = load("res://scenes/menu/remake/remake_class_texts.gd")
	GameLanguage.use("hu")
	said["the class"] = classes.shown()[-1]["perk"]
	_check(made.get("Vitality") == "Egészség" and said.size() == 2, "both texts found")
	for where in said:
		_check("Egészség" in said[where] and "Életer" not in said[where], "%s calls it Egészség: %s" % [where, said[where]])
		_check("páncél" in said[where], "%s says that armor is not in it" % where)
	# the menus call the four as the character sheet does, or nobody finds what the text speaks of
	var four := ["Strength", "Magic", "Dexterity", "Vitality"].map(func(n): return made.get(n))
	for page in ["create", "select"]:
		var names: Array = load("res://scenes/menu/remake/remake_character_%s.gd" % page).STAT_NAMES.map(GameLanguage.say)
		_check(names == four, "the PC's page to %s a hero: %s" % [page, names])
	var pane = load("res://scripts/ui/touch/touch_menu_pane.gd")
	var short: Array = pane.STAT_NAMES.map(GameLanguage.say)
	_check(range(4).all(func(i): return str(four[i]).begins_with(short[i])), "and the phone's, shorter: %s" % [short])
	GameLanguage.use("en")
	_check("armor" in classes.CLASS_DATA[-1]["perk"], "the class in English too: %s" % classes.CLASS_DATA[-1]["perk"])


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
