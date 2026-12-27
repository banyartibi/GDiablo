extends "res://scripts/ui/touch/touch_pane.gd"

## The phone's options (plan item 88, stage 4), one screen for the main menu and the game: in place of the PC's
## settings_dialog.gd there and options_panel.gd here. What they change is the engine's settings and the picture's
## (bridge_receiver.gd); what needs a key, a pad, a mouse or the PC's own panel is not shown.

signal close_requested
signal language_changed
signal exit_requested               # new game files: they are used from the next start

const QualityLevel = preload("res://scripts/platform/quality_level.gd")
const FpsLine = preload("res://scripts/platform/fps_line.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const List = preload("res://scripts/ui/touch/touch_option_list.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const Files = preload("res://scripts/ui/touch/touch_first_start.gd")
const GamePaths = preload("res://scripts/platform/game_paths.gd")
const PhoneSetup = preload("res://scripts/platform/phone_setup.gd")

const TABS := [["Picture", "Kép"], ["Sound", "Hang"], ["Game", "Játék"], ["Language", "Nyelv"]]
const TAB_WIDE := 25.0             # mm
const TAB_HIGH := 11.0
const HEADER := 8.0
const GAP := 0.8
const WIDEST := 150.0
const HIGHEST := 92.0
const TITLE_MM := 3.4
const SHADE := Color(0.02, 0.018, 0.024, 0.95)

# [key of the engine or a name of ours ("look" ... "speed"), English, Hungarian]
const PICTURE := [["look", "Visuals", "Látvány"], ["quality", "Quality", "Minőség"], ["brightness", "Brightness", "Fényerő"], ["gamma", "Gamma", "Gamma"], ["mist", "Floor Mist", "Padlóköd"],
	["Atmospheric Fog", "Atmospheric Fog", "Légköri köd"], ["Color Profile", "Color Profile", "Színvilág"], ["HDR Glow Level", "Engine HDR Glow", "Fények ragyogása"],
	["Wet Floor", "Wet Floor", "Nedves padló"], ["Definitive Effects", "Definitive Effects", "Látványeffektek"], ["fps", "Show FPS", "FPS kijelzése"],
	["measure", "Speed Test", "Sebességpróba"]]
const SOUND := [["music", "Music", "Zene"], ["sound", "Sound", "Hangok"]]
const GAME := [["Test Bard", "Bard class", "Bárd osztály"], ["Test Barbarian", "Barbarian class", "Barbár osztály"], ["Warlock Class", "Warlock class", "Boszorkánymester osztály"], ["Show Item Labels", "Item Labels", "Tárgyak nevei"], ["speed", "Speed", "Sebesség"],
	["files", "Game Files", "Játékfájlok"]]
const LANGUAGE := "Code"
# After ours come all others of the category that has this key.
const REST := {1: "Walking Sound", 2: "Run in Town"}

const HIDDEN_KEYS := {
	"Friendly Fire": "multiplayer", "MultiplayerFullQuests": "multiplayer",
	"Quick Cast": "for keys; the skill buttons cast at once",
	"Grab Input": "holds the mouse in the window",
	"Experience Bar": "the 1996 panel, which is never shown", "Show health values": "the same", "Show mana values": "the same",
	"Show Item Graphics in Stores": "the engine's own shop screen", "Enemy Health Bar": "the engine's own; the phone's stands at the top",
	"Show Monster Type": "the line under the engine's panel", "Enable floating numbers": "drawn in the engine's picture only",
}

## name: [least, most]
const SLIDERS := {"brightness": [50, 150], "gamma": [30, 100], "music": [0, 100], "sound": [0, 100], "speed": [20, 50]}

var is_open := false                   # modal_root.gd's
var in_game := true
var bridge: Object = null
var host: Object = null                # bridge_receiver.gd: the picture's own settings
var hungarian := false
var title := ""
var tab := 0
var list := List.new()
var tabs: Array[Button_] = []
var close := Button_.new()
var files: Files = null                # the screen for the game's own files, while it is open

var _entries := {}                     # key: the engine's entry with its category
var _choosing := ""                    # the key whose choices are shown
var _place := 0.0                      # where the list stood before them
var _glass := []


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	for i in TABS.size():
		var b := Button_.new()
		b.text_mm = 2.8
		b.pressed.connect(show_tab.bind(i))
		tabs.append(b)
		add_child(b)
	close.glyph = "cross"
	close.round_one = true
	close.pressed.connect(back)
	add_child(close)
	list.tapped.connect(_on_tapped)
	list.slid.connect(_on_slid)
	add_child(list)
	_show_words()


func set_bridge(p_bridge: Object) -> void:
	bridge = p_bridge


func set_brightness_host(p_host: Object) -> void:
	host = p_host


func word(english: String, in_hungarian: String) -> String:
	return in_hungarian if hungarian else english


func _show_words() -> void:
	for i in TABS.size():
		tabs[i].text = word(TABS[i][0], TABS[i][1])
		tabs[i].lit = i == tab
	title = word("Options", "Beállítások")
	queue_redraw()


## Before it is shown: reads everything.
func refresh_values() -> void:
	_choosing = ""
	_read()
	_show_rows(true)


func _read() -> void:
	_entries = {}
	if bridge == null or not bridge.has_method("get_settings_categories"):
		return
	hungarian = bridge.has_method("get_language_code") and str(bridge.get_language_code()).to_lower().begins_with("hu")
	for cat in bridge.get_settings_categories():
		for entry in bridge.get_settings_entries(int(cat["id"])):
			if int(entry["type"]) < 2 and not _entries.has(entry["key"]):
				entry["cat"] = int(cat["id"])
				_entries[entry["key"]] = entry
	_show_words()


func show_tab(i: int) -> void:
	tab = i
	_choosing = ""
	_show_words()
	_show_rows(true)


## Out of a setting's choices, or out of the options.
func back() -> void:
	if files != null:
		files.back()
	elif _choosing != "":
		_choosing = ""
		_show_rows(false)
		list.scrolled = _place
	else:
		_keep()
		close_requested.emit()


func _keep() -> void:
	if bridge != null and bridge.has_method("save_settings"):
		bridge.save_settings()
	if host != null and host.has_method("save_picture"):
		host.save_picture()


# --- rows ---

func _show_rows(top: bool) -> void:
	list.chosen = -1
	if _choosing == "quality":
		list.set_rows(range(-1, 3).map(func(l): return {"text": _quality_name(l)}), true)
		list.chosen = host.get_quality().x + 1
		return
	if _choosing == "fps":
		list.set_rows(FpsLine.NAMES.map(func(n): return {"text": word(n[0], n[1])}), true)
		list.chosen = host.get_fps_line()
		return
	if _choosing != "" or tab == 3:
		var key := _choosing if _choosing != "" else LANGUAGE
		var entry: Dictionary = _entries.get(key, {})
		var fixed: bool = in_game and bool(entry.get("fixed_in_game", false))
		var rows: Array = entry.get("list_options", []).map(func(o): return {"text": str(o), "off": fixed})
		if fixed:
			rows.push_front({"text": _elsewhere(), "heading": true})
		else:
			list.chosen = int(entry.get("list_index", -1))
		list.set_rows(rows, true)
		list.show_row(maxi(list.chosen, 0))
		return
	var wanted: Array = [PICTURE, SOUND, GAME][tab]
	var rows := []
	for w in wanted:
		var row := _row(w[0], word(w[1], w[2]))
		if not row.is_empty():
			rows.append(row)
	if REST.has(tab) and _entries.has(REST[tab]):
		var ours := wanted.map(func(w): return w[0])
		for key in _entries:
			if _entries[key]["cat"] == _entries[REST[tab]]["cat"] and not key in ours and not HIDDEN_KEYS.has(key):
				rows.append(_row(key, str(_entries[key]["name"])))
	list.set_rows(rows, top)


func _elsewhere() -> String:
	return word("Only in the main menu", "Csak a főmenüben")


func _row(id: String, text: String) -> Dictionary:
	if SLIDERS.has(id):
		if id in ["brightness", "gamma"] and host == null:
			return {}
		return _slider_row(id, text, _slider_value(id))
	match id:
		"look":
			return {"id": id, "text": text, "kind": "choice", "value": str(host.get_graphics_style_label())} if host != null else {}
		"quality":
			if not _is_phone():
				return {}
			var q: Vector2i = host.get_quality()
			var name_now := _quality_name(q.x)
			return {"id": id, "text": text, "kind": "choice", "value": name_now if q.x >= 0 else "%s (%s)" % [name_now, _quality_name(q.y)]}
		"fps":
			if host == null or not host.has_method("get_fps_line"):
				return {}
			var line: Array = FpsLine.NAMES[host.get_fps_line()]
			return {"id": id, "text": text, "kind": "choice", "value": word(line[0], line[1])}
		"files":
			if not PhoneSetup.active:
				return {}
			var row := {"id": id, "text": text, "kind": "choice", "value": "Diablo + Hellfire" if GamePaths.has_hellfire(GamePaths.data_dir()) else "Diablo"}
			if in_game:
				row.merge({"off": true, "note": _elsewhere()})
			return row
		"measure":                     # what it measures is the new look's picture of a level
			if not in_game or host == null or not host.has_method("can_test_speed"):
				return {}
			var start := {"id": id, "text": text, "kind": "choice", "value": word("Start", "Indítás")}
			if not host.can_test_speed():
				start.merge({"off": true, "note": word("Only in Definitive Edition", "Csak a Definitive Edition látványban")})
			return start
		"mist":
			return _not_at_low({"id": id, "text": text, "kind": "switch", "value": bool(host.get_floor_mist())}) if host != null else {}
	if not _entries.has(id):
		return {}
	var entry: Dictionary = _entries[id]
	var row := {"id": id, "text": text, "kind": "switch", "value": bool(entry["bool_val"])}
	if int(entry["type"]) == 1:
		var options: Array = entry["list_options"]
		row["kind"] = "choice"
		row["value"] = str(options[entry["list_index"]]) if int(entry["list_index"]) in range(options.size()) else ""
	if in_game and bool(entry.get("fixed_in_game", false)):
		row["off"] = true
		row["note"] = _elsewhere()
	return _not_at_low(row) if id == "HDR Glow Level" else row


func _is_phone() -> bool:
	return host != null and host.has_method("get_quality") and host.get_quality().x >= -1


func _quality_name(level: int) -> String:
	return word(QualityLevel.NAMES[level + 1][0], QualityLevel.NAMES[level + 1][1])


# What Low leaves out cannot be switched on there.
func _not_at_low(row: Dictionary) -> Dictionary:
	if _is_phone() and host.get_quality().y == QualityLevel.LOW:
		row.merge({"off": true, "note": word("Not at Low quality", "Alacsony minőségnél nincs")}, true)
	return row


func _slider_row(id: String, text: String, value: int) -> Dictionary:
	var label := "%d%%" % value
	if id in ["music", "sound"] and value == 0:
		label = word("Off", "Ki")
	elif id == "speed":
		label = str(value)
	return {"id": id, "text": text, "kind": "slider", "min": SLIDERS[id][0], "max": SLIDERS[id][1], "value": value, "label": label}


# The engine's volume goes from -1600, mute, to 0.
func _slider_value(id: String) -> int:
	var value := 0
	match id:
		"brightness": value = int(host.get_brightness())
		"gamma": value = int(host.get_gamma_pct())
		"music": value = roundi((int(bridge.get_music_volume()) + 1600) / 16.0)
		"sound": value = roundi((int(bridge.get_sound_volume()) + 1600) / 16.0)
		"speed": value = int(bridge.get_speed())
	return clampi(value, SLIDERS[id][0], SLIDERS[id][1])


# --- changes ---

func _on_slid(i: int, value: int) -> void:
	var row: Dictionary = list.rows[i]
	var id := str(row["id"])
	list.rows[i] = _slider_row(id, row["text"], value)
	match id:
		"brightness": host.set_brightness(value)
		"gamma":                       # Rule #4: the picture's gamma and the engine's palette
			host.set_gamma_pct(value)
			bridge.set_gamma(value)
		"music": bridge.set_music_volume(value * 16 - 1600)
		"sound": bridge.set_sound_volume(value * 16 - 1600)
		"speed": bridge.set_speed(value)


func _on_tapped(i: int) -> void:
	if _choosing != "" or tab == 3:
		_choose(i)
		return
	var id := str(list.rows[i]["id"])
	if id == "look":
		host.toggle_graphics_style()
	elif id == "mist":
		host.toggle_floor_mist()
	elif id == "files":
		_open_files()
	elif id == "measure":
		back()
		host.start_speed_test()
		return
	elif list.rows[i]["kind"] == "choice":
		_place = list.scrolled
		_choosing = id
		title = list.rows[i]["text"]
		queue_redraw()
	else:
		var entry: Dictionary = _entries[id]
		bridge.set_setting_bool(entry["cat"], int(entry["id"]), not bool(entry["bool_val"]))
		bridge.save_settings()
		_read()
	_show_rows(false)


func _open_files() -> void:
	files = Files.new()
	files.in_options = true
	files.hungarian = hungarian
	files.data_dir = GamePaths.data_dir()
	files.exit_requested.connect(exit_requested.emit)
	files.close_requested.connect(func():
		files.queue_free()
		files = null
		_show_rows(false))
	add_child(files)
	files.place(_glass[0], _glass[1], _glass[2])
	files.refresh()


func _choose(i: int) -> void:
	if _choosing in ["quality", "fps"]:
		if _choosing == "quality":
			host.set_quality(i - 1)
		else:
			host.set_fps_line(i)
		_choosing = ""
		_show_words()
		_show_rows(false)
		list.scrolled = _place
		return
	var key := _choosing if _choosing != "" else LANGUAGE
	var entry: Dictionary = _entries[key]
	bridge.set_setting_list(entry["cat"], int(entry["id"]), i)
	bridge.save_settings()
	_choosing = ""
	_read()
	_show_rows(false)
	if key == LANGUAGE:
		language_changed.emit()
	else:
		list.scrolled = _place


# --- places ---

func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_glass = [screen, px_mm, safe]
	if files != null:
		files.place(screen, px_mm, safe)
	mm = Layout.menu(screen, px_mm, safe)["mm"]
	var room := (safe if safe.has_area() else Rect2(Vector2.ZERO, screen)).grow(-2.0 * mm)
	var box := Vector2(minf(room.size.x, WIDEST * mm), minf(room.size.y, HIGHEST * mm))
	var from := room.get_center() - box / 2.0
	var top := from.y + (HEADER + GAP) * mm
	for i in tabs.size():
		tabs[i].put(Rect2(from.x, top + i * (TAB_HIGH + GAP) * mm, TAB_WIDE * mm, TAB_HIGH * mm), mm)
	var left := from.x + (TAB_WIDE + 3.0) * mm
	list.put(Rect2(left, top, from.x + box.x - left, from.y + box.y - top), mm)
	var r := Layout.CLOSE_R * mm
	close.put(Rect2(from.x + box.x - 2.0 * r, from.y, 2.0 * r, 2.0 * r), mm)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SHADE if in_game else Color(SHADE, 1.0))
	write(title, Vector2(list.position.x + mm, close.get_rect().get_center().y), TITLE_MM, UiTheme.GOLD_ACTIVE, close.position.x - list.position.x - 3.0 * mm)
