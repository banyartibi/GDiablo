extends RefCounted

## The keys of the game on a PC (plan item 116): what each does, which one the player chose for it, and where that is kept.
## Everything reads it here: the HUD (hud_root.gd), the letters on its slots (hud_bar.gd), G (bridge_receiver.gd) and the
## Keymapping page of the settings (settings_dialog.gd). The engine has a list of its own ([Keymapping] in diablo.ini) that
## knows nothing of this HUD; it is out of use while the HUD stands (set_host_keys), and what only the engine can do is
## asked of it by the name of its action (run_key_action).
##
## A key does one thing: who gets it takes it from the other. Runs started with --script neither read nor write the
## player's file; a test gives `path` one of its own.

const PATH := "user://d1de_keys.cfg"
const SECTION := "keys"

## They have a job that cannot move: menus and dialogs, walking the map, standing still, the item under Ctrl.
const FIXED := [KEY_NONE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SHIFT, KEY_CTRL, KEY_META, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN,
	KEY_PLUS, KEY_MINUS, KEY_EQUAL, KEY_UNDERSCORE, KEY_KP_ADD, KEY_KP_SUBTRACT, KEY_PRINT, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK]

## [name here, the keys it has from the start, the name the player reads, the engine's action if the engine does it].
## A name with %d comes with its number.
const ACTIONS := [
	["potion_life", [KEY_Q], "Healing potion", ""],
	["potion_mana", [KEY_W], "Mana potion", ""],
	["potion_rejuv", [KEY_E], "Rejuvenation potion", ""],
	["town_portal", [KEY_T], "Town portal", ""],
	["quick_1", [KEY_1], "Quick skill %d", ""], ["quick_2", [KEY_2], "Quick skill %d", ""],
	["quick_3", [KEY_3], "Quick skill %d", ""], ["quick_4", [KEY_4], "Quick skill %d", ""],
	["quick_9", [KEY_F9], "Quick skill %d", ""], ["quick_10", [KEY_F10], "Quick skill %d", ""],
	["quick_11", [KEY_F11], "Quick skill %d", ""], ["quick_12", [KEY_F12], "Quick skill %d", ""],
	["belt_1", [KEY_F1], "Belt %d", ""], ["belt_2", [KEY_F2], "Belt %d", ""], ["belt_3", [KEY_F3], "Belt %d", ""],
	["belt_4", [KEY_F4], "Belt %d", ""], ["belt_5", [KEY_F5, KEY_5], "Belt %d", ""], ["belt_6", [KEY_F6, KEY_6], "Belt %d", ""],
	["belt_7", [KEY_F7, KEY_7], "Belt %d", ""], ["belt_8", [KEY_F8, KEY_8], "Belt %d", ""],
	["speedbook", [KEY_S], "Speedbook", ""],
	["character", [KEY_C], "Character", ""],
	["inventory", [KEY_I], "Inventory", ""],
	["spellbook", [KEY_B], "Spellbook", ""],
	["quests", [KEY_J, KEY_L], "Quest Log", ""],
	["messages", [KEY_M], "Messages", ""],
	["automap", [KEY_TAB], "Automap", "Toggle Automap"],
	["item_names", [KEY_ALT], "Item labels while held", "Item Highlighting"],
	["item_names_stay", [], "Item labels on and off", "Toggle Item Highlighting"],
	["close", [KEY_SPACE], "Close everything", "Hide Info Screens"],
	["pause", [KEY_P, KEY_PAUSE], "Pause", "Pause Game"],
	["look", [KEY_G], "Legacy / Definitive Edition", ""],
	["quick_save", [], "Quick save", "QuickSave"],
	["quick_load", [], "Quick load", "QuickLoad"],
	["stop_hero", [], "Stop the hero", "StopHero"],
	["version", [KEY_V], "Game version", "GameInfo"],
]

static var path := PATH
## Goes up with every change, so that what shows a key can look whether it still shows the right one.
static var revision := 1
static var _keys := {}             # name -> Array of keycodes
static var _by_key := {}


static func _row(action: String) -> Array:
	for row in ACTIONS:
		if row[0] == action:
			return row
	return []


static func _enabled() -> bool:
	var args := OS.get_cmdline_args()
	return path != PATH or not (args.has("--script") or args.has("-s"))


static func _ready_keys() -> void:
	if _keys.is_empty():
		load_keys()


## From the file; what it does not name has its key from the start, unless the player gave that one to something else.
static func load_keys() -> void:
	_keys = {}
	var cfg := ConfigFile.new()
	if _enabled():
		cfg.load(path)
	var taken := {}
	for row in ACTIONS:
		var chosen = cfg.get_value(SECTION, row[0]) if cfg.has_section_key(SECTION, row[0]) else null
		if chosen is Array:
			_keys[row[0]] = chosen.filter(func(k): return k is int and is_free_to_use(k) and not taken.has(k))
			for k in _keys[row[0]]:
				taken[k] = true
	for row in ACTIONS:
		if not _keys.has(row[0]):
			_keys[row[0]] = row[1].filter(func(k): return not taken.has(k))
	_changed()


static func _changed() -> void:
	_by_key = {}
	for action in _keys:
		for k in _keys[action]:
			_by_key[k] = action
	revision += 1


static func _save() -> void:
	if not _enabled():
		return
	var cfg := ConfigFile.new()
	for row in ACTIONS:
		if _keys[row[0]] != row[1]:
			cfg.set_value(SECTION, row[0], _keys[row[0]])
	cfg.save(path)


static func is_free_to_use(keycode: int) -> bool:
	return keycode not in FIXED


## Gives the key to `action`, in place of those it had. The name of the action that lost it, or "".
static func set_key(action: String, keycode: int) -> String:
	_ready_keys()
	if _row(action).is_empty() or not is_free_to_use(keycode):
		return ""
	var before: String = _by_key.get(keycode, "")
	if before != "":
		_keys[before] = _keys[before].filter(func(k): return k != keycode)
	_keys[action] = [keycode]
	_changed()
	_save()
	return before if before != action else ""


static func clear(action: String) -> void:
	_ready_keys()
	_keys[action] = []
	_changed()
	_save()


static func reset() -> void:
	_keys = {}
	for row in ACTIONS:
		_keys[row[0]] = row[1].duplicate()
	_changed()
	_save()


static func keys(action: String) -> Array:
	_ready_keys()
	return _keys.get(action, [])


static func code_of(event: InputEventKey) -> int:
	return event.keycode if event.keycode != KEY_NONE else event.physical_keycode


## What the key of this event does, or "".
static func action_for(event: InputEventKey) -> String:
	_ready_keys()
	return _by_key.get(code_of(event), "")


static func engine_action(action: String) -> String:
	var row := _row(action)
	return row[3] if not row.is_empty() else ""


static func title(action: String) -> String:
	var row := _row(action)
	if row.is_empty():
		return action
	var text := String(TranslationServer.translate(row[2]))
	return text % int(action.get_slice("_", 1)) if "%d" in text else text


static func key_name(keycode: int) -> String:
	if keycode > 32 and keycode < 127 or keycode > 160 and keycode < 0x400000:
		return String.chr(keycode)
	return String(TranslationServer.translate(OS.get_keycode_string(keycode)))


## The first key of an action, for a slot or a tip; "" without one.
static func short(action: String) -> String:
	var has := keys(action)
	return key_name(has[0]) if not has.is_empty() else ""


const PLATE := {KEY_SPACE: "Spc", KEY_BACKSPACE: "Bsp", KEY_TAB: "Tab", KEY_INSERT: "Ins", KEY_DELETE: "Del", KEY_HOME: "Hom", KEY_END: "End",
	KEY_PAGEUP: "PUp", KEY_PAGEDOWN: "PDn", KEY_CAPSLOCK: "Cap", KEY_ALT: "Alt", KEY_PAUSE: "Brk", KEY_PRINT: "Prt", KEY_SCROLLLOCK: "ScL",
	KEY_NUMLOCK: "NmL", KEY_KP_MULTIPLY: "N*", KEY_KP_ADD: "N+", KEY_KP_SUBTRACT: "N-", KEY_KP_DIVIDE: "N/", KEY_KP_PERIOD: "N."}

## The first key in at most three letters, for the small plates of the PC's HUD (plan item 145).
static func on_plate(action: String) -> String:
	var has := keys(action)
	if has.is_empty():
		return ""
	if has[0] >= KEY_KP_0 and has[0] <= KEY_KP_9:
		return "N%d" % (has[0] - KEY_KP_0)
	return PLATE.get(has[0], key_name(has[0]).left(3))


## All of them, for the list.
static func text(action: String) -> String:
	return " / ".join(keys(action).map(key_name))


## "  [Q]" behind a word, or nothing.
static func behind(action: String) -> String:
	var k := short(action)
	return "  [%s]" % k if k != "" else ""
