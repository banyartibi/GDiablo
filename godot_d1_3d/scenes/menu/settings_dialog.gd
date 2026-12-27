extends Control
class_name D1SettingsDialog

const ArtStylePref = preload("res://scripts/art_style_pref.gd")

signal closed()
signal settings_saved()

## The engine's switches of the two Hellfire classes that were never finished, and the Warlock's (its text comes from the
## engine: his heroes stay in the list), by their key in diablo.ini: first in their list, with a name that says what they do (the engine calls them "Test Bard" and "Test Barbarian"; in Hungarian it is clear).
const EXTRA_CLASSES := {"Test Bard": ["Bard class", "The Bard can be chosen for a new hero. Switched off, heroes of this class are not listed; they are kept."],
	"Test Barbarian": ["Barbarian class", "The Barbarian can be chosen for a new hero. Switched off, heroes of this class are not listed; they are kept."],
	"Warlock Class": ["Warlock class", "The Warlock can be chosen for a new hero. Switched off, the ones you have stay in the list."]}
const EXTRA_CLASS_HU := "Új hősnél választható ez a kaszt. Kikapcsolva az ilyen hőseid nem látszanak a listában, de megmaradnak."
const WARLOCK_HU := "Új hősnél választható ez a kaszt. Kikapcsolva a meglévő ilyen hőseid a listában maradnak."

var diablo_bridge: Node = null
var current_category_id: int = 0
var categories: Array = []
var active_cat_btn: Button = null
var is_hungarian: bool = false

@onready var title_label: Label = %TitleLabel
@onready var category_vbox: VBoxContainer = %CategoryVBox
@onready var entries_vbox: VBoxContainer = %EntriesVBox
@onready var desc_label: Label = %DescriptionLabel
@onready var status_label: Label = %StatusLabel
@onready var close_btn: Button = %CloseBtn
@onready var close_x_btn: Button = %CloseXBtn

func set_bridge(bridge: Node) -> void:
	diablo_bridge = bridge
	if diablo_bridge and diablo_bridge.has_method("get_language_code"):
		var code = diablo_bridge.get_language_code().to_lower()
		apply_localization(code.begins_with("hu"))
	refresh_categories()

func apply_localization(is_hu: bool) -> void:
	is_hungarian = is_hu
	if not is_node_ready():
		return
	if title_label:
		title_label.text = "JÁTÉK BEÁLLÍTÁSOK" if is_hungarian else "GAME SETTINGS"
	if close_btn:
		close_btn.text = "MENTÉS & BEZÁRÁS" if is_hungarian else "SAVE & CLOSE"
	if desc_label and (desc_label.text.is_empty() or desc_label.text.contains("kategóriát") or desc_label.text.contains("category")):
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
	if close_btn:
		close_btn.pressed.connect(_on_close_pressed)
	if close_x_btn:
		close_x_btn.pressed.connect(_on_close_pressed)
	apply_localization(is_hungarian)
	if diablo_bridge and category_vbox and category_vbox.get_child_count() == 0:
		refresh_categories()

func _on_close_pressed() -> void:
	if diablo_bridge and diablo_bridge.has_method("save_settings"):
		diablo_bridge.save_settings()
	hide()
	settings_saved.emit()
	closed.emit()

func refresh_categories() -> void:
	if not category_vbox:
		return
	for c in category_vbox.get_children():
		c.queue_free()

	if not diablo_bridge or not diablo_bridge.has_method("get_settings_categories"):
		return

	categories = diablo_bridge.get_settings_categories()
	var first_valid_cat = -1
	for cat in categories:
		var cat_id = int(cat.get("id", 0))
		var cat_name = str(cat.get("name", ""))
		var entries = diablo_bridge.get_settings_entries(cat_id)
		if entries.is_empty():
			continue

		if first_valid_cat == -1:
			first_valid_cat = cat_id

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

	if first_valid_cat != -1:
		var first_btn = category_vbox.get_child(0) as Button if category_vbox.get_child_count() > 0 else null
		_select_category(first_valid_cat, first_btn)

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
	for c in entries_vbox.get_children():
		c.queue_free()

	if not diablo_bridge or not diablo_bridge.has_method("get_settings_entries"):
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

		var panel = PanelContainer.new()
		panel.custom_minimum_size = Vector2(0, 44)
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.08, 0.08, 0.10, 0.75)
		style.corner_radius_top_left = 4
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_right = 4
		style.corner_radius_bottom_left = 4
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		panel.add_theme_stylebox_override("panel", style)

		var row = HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 16)
		panel.add_child(row)

		var name_lbl = Label.new()
		name_lbl.text = name_str
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6, 1.0))
		name_lbl.add_theme_font_size_override("font_size", 15)
		row.add_child(name_lbl)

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
				var lower_name = name_str.to_lower()
				if lower_name.contains("mód") or lower_name.contains("mode") or lower_name.contains("nyelv") or lower_name.contains("lang"):
					refresh_categories()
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

		panel.mouse_entered.connect(func():
			if desc_label: desc_label.text = desc_str
		)
		entries_vbox.add_child(panel)
	if _category_name(cat_id) in ["Definitive Edition", "Resurrected"]:
		_add_visuals_row()
		_add_mist_row()

func _category_name(cat_id: int) -> String:
	for cat in categories:
		if int(cat.get("id", -1)) == cat_id:
			return str(cat.get("name", ""))
	return ""

## Visuals: the look G switches (Legacy or Indie; owner, 2026-12-15: the main menu's Definitive Edition settings
## lacked it). Godot-side like G itself: stored by ArtStylePref, applied live by the GROUP's nodes.
func _add_visuals_row() -> void:
	_add_godot_row("Visuals", "Látvány (G)" if is_hungarian else "Visuals (G)", ArtStylePref.CHOICE_NAMES,
		ArtStylePref.CHOICES.find(ArtStylePref.load_style()), _on_visuals_selected,
		"A játék kinézete: Legacy (az eredeti 1996-os pixelek) vagy Definitive Edition (a saját grafikánk); ugyanaz, mint a G billentyű." if is_hungarian else "The look of the game: Legacy (the original 1996 pixels) or Definitive Edition (our own art); the same as the G key.")

## Floor Mist (plan item 92): the damp mist over the Indie look's Cathedral and Catacombs floors.
func _add_mist_row() -> void:
	_add_godot_row("FloorMist", "Padlóköd" if is_hungarian else "Floor Mist", ["Ki", "Be"] if is_hungarian else ["Off", "On"],
		1 if ArtStylePref.load_mist() else 0, _on_mist_selected,
		"Köd a katedrális és a katakombák padlója fölött, a Definitive Edition kinézetben." if is_hungarian else "The mist over the Cathedral's and the Catacombs' floors in the Definitive Edition look.")

# One row of a setting the engine does not know: `<id>Row` with the choices in `<id>Option`.
func _add_godot_row(id: String, title: String, choices: Array, current: int, on_selected: Callable, desc: String) -> void:
	var panel := PanelContainer.new()
	panel.name = id + "Row"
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
	entries_vbox.add_child(panel)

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

