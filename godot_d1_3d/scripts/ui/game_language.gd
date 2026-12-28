extends RefCounted

## The game's language for what this project writes itself. The engine translates its own texts (assets/<code>.gmo); these are
## written in English where they are shown and looked up in res://texts/<code>.po while the game speaks another language.
## Labels and buttons do that by themselves, touch_pane.gd does it for what the phone's parts draw, and a text with a number
## or a name in it goes through tr() first. test_game_language.gd finds what is missing in a file.
##
## The language is the one chosen in the game, never the system's (owner, 2026-12-27: Hungarian and English mixed);
## before the engine runs it is read from diablo.ini, and without that file it is the system's, as the engine does.

const ArtStylePref = preload("res://scripts/art_style_pref.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const FontFallbacks = preload("res://scripts/ui_font_fallbacks.gd")

## The engine's own (its list in options.cpp), without English.
const CODES := ["bg", "cs", "da", "de", "el", "es", "fr", "hr", "hu", "it", "ja", "ko", "pl", "pt_BR", "ro", "ru", "sv", "tr", "uk", "zh_CN", "zh_TW"]
const ENGLISH := "en"
const CLASS := &"class"

static var _code := ENGLISH
static var _texts: Translation


static func code() -> String:
	return _code


## Chinese, Japanese or Korean: their letters are the system's, and the engine has none of them (ui_font_fallbacks.gd).
static func of_wide_letters() -> bool:
	return FontFallbacks.LETTERS.has(_code)


static func file_of(language: String) -> String:
	return "res://texts/%s.po" % language


## Which of ours is meant by "de", "de_AT" or "pt"; English for one we do not have.
static func known(wanted: String) -> String:
	var asked := wanted.replace("-", "_").to_lower()
	for c: String in CODES:
		if asked == c.to_lower():
			return c
	if asked.begins_with("zh"):
		return "zh_TW" if "hant" in asked or "_hk" in asked or "_tw" in asked or "_mo" in asked else "zh_CN"
	for c: String in CODES:
		if asked.get_slice("_", 0) == c.get_slice("_", 0):
			return c
	return ENGLISH


static func use(wanted: String) -> void:
	var next := known(wanted)
	if next == _code:
		return
	if _texts != null:
		TranslationServer.remove_translation(_texts)
		_texts = null
	_code = next
	if next != ENGLISH:
		_texts = load(file_of(next))
		_texts.locale = next
		TranslationServer.add_translation(_texts)
	TranslationServer.set_locale(next)
	FontFallbacks.write_in(next)
	KeyMap.revision += 1       # the bar writes its keys and their words again


## tr() for what has no node at hand.
static func say(text: String) -> String:
	return String(TranslationServer.translate(text))


## "Fire, Lightning"
static func all(names: String) -> String:
	return ", ".join(Array(names.split(", ")).map(say))


static func of_class(name: String) -> String:
	return String(TranslationServer.translate(name, CLASS))


## A line of an item, which the bridge gives in English: "Damage: 2-6", "Required Strength: 18", "Indestructible".
static func line(text: String) -> String:
	var whole := say(text)
	var colon := text.find(":")
	return whole if whole != text or colon < 0 else say(text.substr(0, colon)) + text.substr(colon)


## A bridge that does not say its language (a test's) leaves it as it is.
static func follow(bridge: Object) -> void:
	if bridge != null and bridge.has_method("get_language_code"):
		use(str(bridge.get_language_code()))


## Before the engine runs.
static func at_start(ini := "") -> void:
	var file := ini if ini != "" else ArtStylePref.ini_path()
	use(stored(FileAccess.get_file_as_string(file) if FileAccess.file_exists(file) else ""))


## [Language] Code in the text of a diablo.ini, or the system's.
static func stored(ini_text: String) -> String:
	var section := ""
	for line in ini_text.split("\n"):
		line = line.strip_edges()
		if line.begins_with("["):
			section = line
		elif section == "[Language]" and line.get_slice("=", 0).strip_edges() == "Code":
			return line.get_slice("=", 1).strip_edges()
	return OS.get_locale()
