extends RefCounted
# Explicit fallback fonts for Cinzel (the project theme font and the HUD's font).
#
# Cinzel has no ★ ✕ ✓ ⚡ ☠ ⛤ glyphs, and the HUD and menus use all of them. For a missing glyph
# Godot searches the system fonts through fontconfig, and it repeats that search on EVERY layout of
# the label: about 3 ms each on a machine with ~2,700 fonts, against 0.01 ms for plain text. HUD
# re-layouts paid it many times per frame (2026-12-02 probe: fights at ~11 fps). Fonts listed in the
# font's own `fallbacks` are checked before that search and cost nothing after their first use
# (measured: 3 ms -> 0.007 ms per layout).
#
# DejaVu Sans has every symbol above except ⛤ and the emoji (📜); the symbol and emoji fonts after it
# cover those where installed. A family that is not installed resolves to fontconfig's default font,
# which is harmless.
#
# Chinese, Japanese and Korean (plan item 137) are written with a font of the system, no file of ours: write_in().
# One sign looks different in each of them, so the language decides, not the first font that has the sign.

const FONT_PATH := "res://assets/fonts/Cinzel.ttf"
const FALLBACK_FAMILIES := ["DejaVu Sans", "Noto Sans Symbols2", "Symbola", "Noto Color Emoji"]
## The first one installed is taken: Linux, Windows, macOS, older ones.
const LETTERS := {
	"ja": ["Noto Sans CJK JP", "Noto Sans JP", "Yu Gothic", "Meiryo", "Hiragino Sans", "IPAexGothic", "MS Gothic"],
	"ko": ["Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic", "Apple SD Gothic Neo", "NanumGothic", "Gulim"],
	"zh_CN": ["Noto Sans CJK SC", "Noto Sans SC", "Microsoft YaHei", "PingFang SC", "WenQuanYi Micro Hei", "SimSun"],
	"zh_TW": ["Noto Sans CJK TC", "Noto Sans TC", "Microsoft JhengHei", "PingFang TC", "PMingLiU"],
}
const SAMPLES := {"ja": "日本語のアイテム", "ko": "한국어", "zh_CN": "汉语简体", "zh_TW": "漢語繁體"}
const SCRIPTS := {"ja": "Jpan", "ko": "Hang", "zh_CN": "Hans", "zh_TW": "Hant"}
const FACES := {"ja": "JP", "ko": "KR", "zh_CN": "SC", "zh_TW": "TC"}      # in a file that holds all four

static var _missing := {}              # the languages no font was found for


# Idempotent: the first call wins, later calls return at once.
static func install() -> void:
	var ui: Font = load(FONT_PATH)
	if ui != null and ui.fallbacks.is_empty():
		ui.fallbacks = _signs()


## The fonts for a language of the game (its code).
static func write_in(code: String) -> void:
	var ui: Font = load(FONT_PATH)
	if ui == null:
		return
	var chain := _signs()
	if LETTERS.has(code):
		var letters := by_name(code)
		if letters == null:
			letters = by_text(code)
		if letters != null:
			chain.push_front(letters)
			_missing.erase(code)
		else:
			_missing[code] = true
			print("[Font] no font for %s on this system" % code)
	ui.fallbacks = chain


## True when write_in() found no font with the letters of this language.
static func lacks(code: String) -> bool:
	return _missing.has(code)


static func by_name(code: String) -> Font:
	for family: String in LETTERS[code]:
		if OS.get_system_font_path(family) != "":
			var f := _system(family)
			if _writes(f, code):
				return f
	return null


## Where the fonts have other names or none, as on Android: the system names the files that have such letters. The language's
## own font comes before one that only has its letters.
static func by_text(code: String) -> Font:
	var other: FontFile = null
	for path in OS.get_system_font_path_for_text("sans-serif", SAMPLES[code], code, SCRIPTS[code]):
		var f := FontFile.new()
		if f.load_dynamic_font(path) != OK:
			continue
		var some := -1
		for i in f.get_face_count():
			f.set_face_index(0, i)
			if _writes(f, code):
				if f.get_font_name().ends_with(" " + FACES[code]):
					return f
				if some < 0:
					some = i
		if some >= 0 and other == null:
			f.set_face_index(0, some)
			other = f
	return other


static func _writes(f: Font, code: String) -> bool:
	for c: String in SAMPLES[code]:
		if not f.has_char(c.unicode_at(0)):
			return false
	return true


static func _signs() -> Array[Font]:
	var chain: Array[Font] = []
	for family: String in FALLBACK_FAMILIES:
		chain.append(_system(family))
	return chain


static func _system(family: String) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([family])
	return f
