extends Control
class_name D1SettingsDialog

const ArtStylePref = preload("res://scripts/art_style_pref.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")

signal closed()
signal settings_saved()

## The engine's switches of the two Hellfire classes that were never finished, and the Warlock's (its text comes from the
## engine: his heroes stay in the list), by their key in diablo.ini: first in their list, with a name that says what they do (the engine calls them "Test Bard" and "Test Barbarian"; in Hungarian it is clear).
const EXTRA_CLASSES := {"Test Bard": ["Bard class", "The Bard can be chosen for a new hero. Switched off, heroes of this class are not listed; they are kept."],
	"Test Barbarian": ["Barbarian class", "The Barbarian can be chosen for a new hero. Switched off, heroes of this class are not listed; they are kept."],
	"Warlock Class": ["Warlock class", "The Warlock can be chosen for a new hero. Switched off, the ones you have stay in the list."]}
const EXTRA_CLASS_HU := "Új hősnél választható ez a kaszt. Kikapcsolva az ilyen hőseid nem látszanak a listában, de megmaradnak."
## The language and the game itself: after a change of these all the names here are others.
const REBUILDS := ["Code", "Game", "Shareware"]
const WARLOCK_HU := "Új hősnél választható ez a kaszt. Kikapcsolva a meglévő ilyen hőseid a listában maradnak."

var diablo_bridge: Node = null
var current_category_id: int = 0
var categories: Array = []
var active_cat_btn: Button = null
var is_hungarian: bool = false
var _k := 1.0                      # how large it is on this screen
var _waiting := ""                 # the action whose new key is awaited
var _key_buttons := {}             # action -> Button, while the keys are shown

@onready var main_panel: Control = $MainPanel
@onready var title_label: Label = %TitleLabel
@onready var category_vbox: VBoxContainer = %CategoryVBox
@onready var entries_vbox: VBoxContainer = %EntriesVBox
@onready var desc_label: Label = %DescriptionLabel
@onready var status_label: Label = %StatusLabel
@onready var close_btn: Button = %CloseBtn
@onready var close_x_btn: Button = %CloseXBtn

func set_bridge(bridge: Node) -> void:
	diablo_bridge = bridge
	_follow_language()
	refresh_categories()

func _follow_language() -> void:
	if diablo_bridge and diablo_bridge.has_method("get_language_code"):
		GameLanguage.follow(diablo_bridge)
		apply_localization(GameLanguage.hungarian())

func apply_localization(is_hu: bool) -> void:
	is_hungarian = is_hu
	if not is_node_ready():
		return
	if title_label:
		title_label.text = "JÁTÉK BEÁLLÍTÁSOK" if is_hungarian else "GAME SETTINGS"
	if close_btn:
		close_btn.text = "MENTÉS & BEZÁRÁS" if is_hungarian else "SAVE & CLOSE"
	if desc_label:
		desc_label.text = "Válassz ki egy kategóriát az opciók testreszabásához." if is_hungarian else "Select a category on the left to customize options."
	if status_label:
		status_label.text = "A beállítások automatikusan mentésre kerülnek a diablo.ini fájlba." if is_hungarian else "Settings are automatically saved to diablo.ini."

const FONT_UI = preload("res://assets/fonts/Cinzel.ttf")

func _apply_font_recursive(node: Node):
	if node is Label or node is Button or node is LineEdit:
		node.add_theme_font_override("font", FONT_UI)
	for child in node.get_children():
		_apply_font_recursive(child)

func _ready() -> void:
	_apply_font_recursive(self)
	resized.connect(func(): fit(size))
	fit(size)
	if close_btn:
		close_btn.pressed.connect(_on_close_pressed)
	if close_x_btn:
		close_x_btn.pressed.connect(_on_close_pressed)
	apply_localization(is_hungarian)
	visibility_changed.connect(func():
		if not visible:
			_stop_waiting()
	)
	if diablo_bridge and category_vbox and category_vbox.get_child_count() == 0:
		refresh_categories()

## Built for a picture 1080 px high; larger on a larger one, letters and all (ui_scale.gd).
func fit(screen: Vector2) -> void:
	_k = clampf(minf(screen.y / 1080.0, screen.x / 1600.0), 1.0, 3.0)
	UiScale.fit(main_panel, _k)
	var half := Vector2(590, 400) * _k
	main_panel.offset_left = -half.x
	main_panel.offset_top = -half.y
	main_panel.offset_right = half.x
	main_panel.offset_bottom = half.y

func _on_close_pressed() -> void:
	if diablo_bridge and diablo_bridge.has_method("save_settings"):
		diablo_bridge.save_settings()
	hide()
	settings_saved.emit()
	closed.emit()

func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

## Shows `stay`, or the first one there is.
func refresh_categories(stay := -1) -> void:
	if not category_vbox:
		return
	_clear(category_vbox)

	if not diablo_bridge or not diablo_bridge.has_method("get_settings_categories"):
		return

	categories = diablo_bridge.get_settings_categories()
	var chosen: Button = null
	for cat in categories:
		var cat_id = int(cat.get("id", 0))
		var cat_name = str(cat.get("name", ""))
		var entries = diablo_bridge.get_settings_entries(cat_id)
		if entries.is_empty():
			continue

		var btn = Button.new()
		btn.text = "  " + cat_name
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 15)
		btn.set_meta("cat_id", cat_id)
		btn.pressed.connect(func(): _select_category(cat_id, btn))
		btn.mouse_entered.connect(func():
			if desc_label:
				desc_label.text = str(cat.get("description", ""))
		)
		category_vbox.add_child(btn)
		if chosen == null or cat_id == stay:
			chosen = btn

	UiScale.fit(category_vbox, _k)
	if chosen != null:
		_select_category(chosen.get_meta("cat_id"), chosen)

func _select_category(cat_id: int, btn: Button = null) -> void:
	current_category_id = cat_id
	active_cat_btn = btn

	for i in range(category_vbox.get_child_count()):
		var b = category_vbox.get_child(i) as Button
		if b:
			var is_active = (b == btn)
			b.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35, 1.0) if is_active else Color(0.8, 0.8, 0.8, 1.0))

	_populate_entries(cat_id)

func _populate_entries(cat_id: int) -> void:
	if not entries_vbox:
		return
	_clear(entries_vbox)
	_stop_waiting()
	_key_buttons = {}

	if not diablo_bridge or not diablo_bridge.has_method("get_settings_entries"):
		return

	var category := _category_key(cat_id)
	if category == "Keymapping":
		_add_key_rows()
		UiScale.fit(entries_vbox, _k)
		return
	var entries: Array = diablo_bridge.get_settings_entries(cat_id)
	var is_extra := func(entry): return EXTRA_CLASSES.has(str(entry.get("key", "")))
	for entry in entries.filter(is_extra) + entries.filter(func(entry): return not is_extra.call(entry)):
		var entry_id = int(entry.get("id", 0))
		var name_str = str(entry.get("name", ""))
		var desc_str = str(entry.get("description", ""))
		if is_extra.call(entry):
			desc_str = (WARLOCK_HU if entry["key"] == "Warlock Class" else EXTRA_CLASS_HU) if is_hungarian else EXTRA_CLASSES[entry["key"]][1]
			if not is_hungarian:
				name_str = EXTRA_CLASSES[entry["key"]][0]
		var entry_type = int(entry.get("type", 0)) # 0: Bool, 1: List, 2: Key, 3: Pad
		var val_str = str(entry.get("value_str", ""))
		var bool_val = bool(entry.get("bool_val", false))
		var list_opts = entry.get("list_options", [])
		var list_idx = int(entry.get("list_index", 0))

		var row := _new_row(name_str, desc_str)
		if entry_type == 0: # Boolean
			var chk = CheckBox.new()
			var on_text = " BE" if is_hungarian else " ON"
			var off_text = " KI" if is_hungarian else " OFF"
			chk.text = on_text if bool_val else off_text
			chk.button_pressed = bool_val
			chk.toggled.connect(func(pressed):
				chk.text = ( " BE" if is_hungarian else " ON" ) if pressed else ( " KI" if is_hungarian else " OFF" )
				if diablo_bridge and diablo_bridge.has_method("set_setting_bool"):
					diablo_bridge.set_setting_bool(cat_id, entry_id, pressed)
				if status_label:
					var state_label = ("BE" if is_hungarian else "ON") if pressed else ("KI" if is_hungarian else "OFF")
					var fmt = "Módosítva: %s -> %s" if is_hungarian else "Changed: %s -> %s"
					status_label.text = fmt % [name_str, state_label]
			)
			chk.mouse_entered.connect(func():
				if desc_label: desc_label.text = desc_str
			)
			row.add_child(chk)
		elif entry_type == 1: # List
			var opt_btn = OptionButton.new()
			opt_btn.custom_minimum_size = Vector2(260, 36)
			for o_idx in range(list_opts.size()):
				opt_btn.add_item(str(list_opts[o_idx]), o_idx)
			if list_idx >= 0 and list_idx < list_opts.size():
				opt_btn.selected = list_idx
			opt_btn.item_selected.connect(func(sel_idx):
				if diablo_bridge and diablo_bridge.has_method("set_setting_list"):
					diablo_bridge.set_setting_list(cat_id, entry_id, sel_idx)
				if status_label:
					var opt_name = list_opts[sel_idx] if sel_idx < list_opts.size() else str(sel_idx)
					var fmt = "Módosítva: %s -> %s" if is_hungarian else "Changed: %s -> %s"
					status_label.text = fmt % [name_str, opt_name]
				if str(entry.get("key", "")) in REBUILDS:
					_follow_language()
					refresh_categories(cat_id)
			)
			opt_btn.mouse_entered.connect(func():
				if desc_label: desc_label.text = desc_str
			)
			row.add_child(opt_btn)
		else: # Key / Pad mapping
			var val_lbl = Label.new()
			val_lbl.text = "[ " + val_str + " ]" if not val_str.is_empty() else "[ - ]"
			val_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0, 1.0))
			val_lbl.add_theme_font_size_override("font_size", 14)
			row.add_child(val_lbl)

	if category in ["Definitive Edition", "Resurrected"]:
		_add_visuals_row()
		_add_mist_row()
	UiScale.fit(entries_vbox, _k)

## Its name in diablo.ini, the same in every language.
func _category_key(cat_id: int) -> String:
	for cat in categories:
		if int(cat.get("id", -1)) == cat_id:
			return str(cat.get("key", cat.get("name", "")))
	return ""

# A row with its name on the left; what it sets goes into the box this returns.
func _new_row(title: String, desc: String, id := "") -> HBoxContainer:
	var panel := PanelContainer.new()
	if id != "":
		panel.name = id
	panel.custom_minimum_size = Vector2(0, 44)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.10, 0.75)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	var name_lbl := Label.new()
	name_lbl.text = title
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6, 1.0))
	name_lbl.add_theme_font_size_override("font_size", 15)
	row.add_child(name_lbl)
	panel.mouse_entered.connect(func():
		if desc_label: desc_label.text = desc
	)
	entries_vbox.add_child(panel)
	return row

## The keys of the game (key_map.gd), not the engine's list: that one knows nothing of this HUD (owner, 2026-12-27:
## "nothing can be changed under Keymapping").
func _add_key_rows() -> void:
	const HINT := "Click a key, then press the new one. Esc leaves it as it was, Delete leaves it without a key."
	for action in KeyMap.ACTIONS.map(func(row): return row[0]):
		var row := _new_row(KeyMap.title(action), tr(HINT))
		var button := _key_button("Key_" + action)
		button.pressed.connect(_wait_for_key.bind(action))
		row.add_child(button)
		_key_buttons[action] = button
	var all := _new_row(tr("All keys"), tr("Gives every action the key it had at first."))
	var back := _key_button("KeysReset")
	back.text = tr("As they were at first")
	back.pressed.connect(func():
		_stop_waiting()
		KeyMap.reset()
		_show_keys()
		status_label.text = tr("All keys are as they were at first.")
	)
	all.add_child(back)
	_show_keys()
	desc_label.text = tr(HINT)

func _key_button(id: String) -> Button:
	var b := Button.new()
	b.name = id
	b.custom_minimum_size = Vector2(260, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_size_override("font_size", 14)
	return b

func _show_keys() -> void:
	for action in _key_buttons:
		var keys := KeyMap.text(action)
		_key_buttons[action].text = tr("Press a key...") if action == _waiting else keys if keys != "" else "-"

func _wait_for_key(action: String) -> void:
	_waiting = action if _waiting != action else ""
	_show_keys()

func _takes_key() -> bool:
	return _waiting != ""

func _stop_waiting() -> void:
	if _waiting != "":
		_waiting = ""
		_show_keys()

func _input(event: InputEvent) -> void:
	if _waiting == "" or not event is InputEventKey:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	var key := KeyMap.code_of(event)
	var action := _waiting
	if key == KEY_ESCAPE:
		_stop_waiting()
	elif key == KEY_DELETE or key == KEY_BACKSPACE:
		KeyMap.clear(action)
		_stop_waiting()
		status_label.text = tr("%s has no key now.") % KeyMap.title(action)
	elif not KeyMap.is_free_to_use(key):
		status_label.text = tr("%s has a job of its own; choose another key.") % KeyMap.key_name(key)
	else:
		var lost := KeyMap.set_key(action, key)
		_stop_waiting()
		status_label.text = "%s: %s" % [KeyMap.title(action), KeyMap.key_name(key)]
		if lost != "":
			status_label.text += "  -  " + tr("taken from: %s") % KeyMap.title(lost)

## Visuals: the look G switches (Legacy or Indie; owner, 2026-12-15: the main menu's Definitive Edition settings
## lacked it). Godot-side like G itself: stored by ArtStylePref, applied live by the GROUP's nodes.
func _add_visuals_row() -> void:
	_add_godot_row("Visuals", ("Látvány" if is_hungarian else "Visuals") + KeyMap.behind("look"), ArtStylePref.CHOICE_NAMES,
		ArtStylePref.CHOICES.find(ArtStylePref.load_style()), _on_visuals_selected,
		"A játék kinézete: Legacy (az eredeti 1996-os pixelek) vagy Definitive Edition (a saját grafikánk); játék közben a billentyűje is átváltja." if is_hungarian else "The look of the game: Legacy (the original 1996 pixels) or Definitive Edition (our own art); its key switches it in the game too.")

## Floor Mist (plan item 92): the damp mist over the Indie look's Cathedral and Catacombs floors.
func _add_mist_row() -> void:
	_add_godot_row("FloorMist", "Padlóköd" if is_hungarian else "Floor Mist", ["Ki", "Be"] if is_hungarian else ["Off", "On"],
		1 if ArtStylePref.load_mist() else 0, _on_mist_selected,
		"Köd a katedrális és a katakombák padlója fölött, a Definitive Edition kinézetben." if is_hungarian else "The mist over the Cathedral's and the Catacombs' floors in the Definitive Edition look.")

# One row of a setting the engine does not know: `<id>Row` with the choices in `<id>Option`.
func _add_godot_row(id: String, title: String, choices: Array, current: int, on_selected: Callable, desc: String) -> void:
	var row := _new_row(title, desc, id + "Row")
	var opt_btn := OptionButton.new()
	opt_btn.name = id + "Option"
	opt_btn.custom_minimum_size = Vector2(260, 36)
	for i in choices.size():
		opt_btn.add_item(str(choices[i]), i)
	opt_btn.selected = maxi(current, 0)
	opt_btn.item_selected.connect(on_selected)
	opt_btn.mouse_entered.connect(func():
		if desc_label: desc_label.text = desc
	)
	row.add_child(opt_btn)

func _on_mist_selected(idx: int) -> void:
	ArtStylePref.save_mist(idx == 1)
	if is_inside_tree():
		get_tree().call_group(ArtStylePref.GROUP, "apply_art_style_pref")
	if status_label:
		var on := ("Be" if idx == 1 else "Ki") if is_hungarian else ("On" if idx == 1 else "Off")
		status_label.text = ("Módosítva: %s -> %s" if is_hungarian else "Changed: %s -> %s") % ["Padlóköd" if is_hungarian else "Floor Mist", on]

func _on_visuals_selected(idx: int) -> void:
	if idx < 0 or idx >= ArtStylePref.CHOICES.size():
		return
	if ArtStylePref.enabled():
		ArtStylePref.save_style(int(ArtStylePref.CHOICES[idx]))
	if is_inside_tree():
		get_tree().call_group(ArtStylePref.GROUP, "apply_art_style_pref")
	if status_label:
		var fmt = "Módosítva: %s -> %s" if is_hungarian else "Changed: %s -> %s"
		status_label.text = fmt % ["Látvány" if is_hungarian else "Visuals", ArtStylePref.CHOICE_NAMES[idx]]

