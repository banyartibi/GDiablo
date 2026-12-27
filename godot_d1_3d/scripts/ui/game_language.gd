extends RefCounted

## The game's language for what this project writes itself. The engine translates its own texts (assets/hu.gmo); these are
## written in English where they are shown and looked up in hungarian_texts.gd while the game is Hungarian. Labels and
## buttons do that by themselves, touch_pane.gd does it for what the phone's parts draw, and a text with a number or a
## name in it goes through tr() first.
##
## The language is the one chosen in the game, never the system's (owner, 2026-12-27: Hungarian and English mixed);
## before the engine runs it is read from diablo.ini, and without that file it is the system's, as the engine does.

const ArtStylePref = preload("res://scripts/art_style_pref.gd")
const Texts = preload("res://scripts/ui/hungarian_texts.gd")

const KeyMap = preload("res://scripts/platform/key_map.gd")
const CLASS := &"class"

static var _hungarian: Translation


static func hungarian() -> bool:
	return _hungarian != null


static func use(code: String) -> void:
	var wanted := code.to_lower().begins_with("hu")
	if wanted == hungarian():
		return
	if wanted:
		_hungarian = Translation.new()
		_hungarian.locale = "hu"
		for text in Texts.TEXTS:
			_hungarian.add_message(text, Texts.TEXTS[text])
		for name in Texts.CLASSES:
			_hungarian.add_message(name, Texts.CLASSES[name], CLASS)
		TranslationServer.add_translation(_hungarian)
		TranslationServer.set_locale("hu")
	else:
		TranslationServer.remove_translation(_hungarian)
		_hungarian = null
		TranslationServer.set_locale("en")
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
	return OS.get_locale_language()
