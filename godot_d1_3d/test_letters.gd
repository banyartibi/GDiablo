extends SceneTree

# The project's font, Cinzel, writes Latin letters only, but held four Greek ones as signs (Delta, Omega, mu, pi):
# until 0.2.10 a Greek word was drawn with those from Cinzel, as capitals, and the rest from the fallback font. Four of them were
# taken out of the font's letter table (assets/LICENSES.txt). A word of another script comes from one font, whichever that is.

const FontFallbacks = preload("res://scripts/ui_font_fallbacks.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const WORDS := {"el": "αποθήκευσή μου Δύναμη Επίπεδο δημιούργησε Ωμέγα", "ru": "Сохранить игру Ёлка", "uk": "Її життя ґанок", "bg": "Щастие ъгъл"}

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _fonts(font: Font, text: String) -> Dictionary:
	var line := TextLine.new()
	line.add_string(text, font, 20)
	var found := {}
	for g: Dictionary in TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid()):
		if text.substr(g["start"], 1) != " ":
			found[g["font_rid"]] = str(found.get(g["font_rid"], "")) + text.substr(g["start"], 1)
	return found


## Chinese, Japanese and Korean come from a font of the system, and each from its own: one sign is written differently there.
func _test_wide(ui: Font, cinzel: RID) -> void:
	var server := TextServerManager.get_primary_interface()
	var seen := {}
	for code: String in FontFallbacks.LETTERS:
		FontFallbacks.write_in(code)
		if FontFallbacks.lacks(code):
			print("  no font for %s on this system: not tested" % code)
			continue
		var text := "".join(load(GameLanguage.file_of(code)).get_translated_message_list())
		var used := {}
		for m in RegEx.create_from_string("[\\x{1100}-\\x{11ff}\\x{3000}-\\x{ffef}]").search_all(text):
			used[m.get_string()] = true
		var from := _fonts(ui, "".join(used.keys()))
		var font_name := server.font_get_name(from.keys()[0])
		_check(from.size() == 1 and not from.has(cinzel), "%s: its %d letters are of one font: %s" % [code, used.size(), font_name])
		seen[font_name] = code
		var half := _fonts(ui, "Diablo 50")
		_check(half.size() == 1 and half.has(cinzel), "%s: Latin letters and numbers stay the project's font's" % code)
		var by_path: Font = FontFallbacks.by_text(code)
		_check(by_path != null and Array(FontFallbacks.SAMPLES[code].split("")).all(func(c): return by_path.has_char(c.unicode_at(0))), "%s: found by its letters too, as on a phone: %s" % [code, by_path.get_font_name() if by_path != null else "none"])
		if by_path != null and "CJK" in by_path.get_font_name():
			_check(by_path.get_font_name().ends_with(FontFallbacks.FACES[code]), "%s: and the right one of the file's fonts" % code)
	_check(seen.size() == FontFallbacks.LETTERS.size() or seen.size() == 0 or not "Noto Sans CJK JP" in seen, "each has a font of its own: %s" % [seen])
	FontFallbacks.write_in("de")
	_check(ui.fallbacks.size() == FontFallbacks.FALLBACK_FAMILIES.size(), "another language: only the signs' fonts again")
	_check(not FontFallbacks.lacks("de"), "which needs none of the system's")


func _initialize() -> void:
	FontFallbacks.install()
	var ui: Font = load(FontFallbacks.FONT_PATH)
	var latin := _fonts(ui, "Diablo Łódź ăîșț İğ őű")
	_check(latin.size() == 1, "Latin letters come from the project's font: %s" % [latin.values()])
	for code: String in WORDS:
		var found := _fonts(ui, WORDS[code])
		_check(found.size() == 1 and not found.has(latin.keys()[0]), "%s: a word is written with one font: %s" % [code, found.values()])
	var letter := RegEx.create_from_string("\\p{L}")
	for code: String in GameLanguage.CODES:
		if WORDS.has(code) or code.left(2) in ["ja", "ko", "zh"]:
			continue
		var used := {}
		for m in letter.search_all("".join(load(GameLanguage.file_of(code)).get_translated_message_list())):
			used[m.get_string()] = true
		var from := _fonts(ui, "".join(used.keys()))
		_check(from.size() == 1 and from.has(latin.keys()[0]), "%s: all its %d letters are in the project's font" % [code, used.size()])
	_test_wide(ui, latin.keys()[0])
	var signs := _fonts(ui, "100% + 5-7 (3/4)")
	_check(signs.size() == 1 and signs.has(latin.keys()[0]), "numbers and signs stay the project's font's")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(0 if _fails == 0 else 1)
