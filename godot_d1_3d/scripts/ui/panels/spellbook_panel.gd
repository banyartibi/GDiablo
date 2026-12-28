extends "res://scripts/ui/components/ui_side_panel.gd"
# R-5 new HUD: the spellbook side panel — 5 page tabs and 8 entry rows (icon slot + name + type/detail).
# Data arrives from HudModel (spellbook_changed -> apply()); page tabs and entry clicks are queued bridge
# actions and never trigger a local refresh: the model's spellbook hash changes and re-emits.
# All nodes are built once in _init(); apply() only swaps properties.

const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const WIDTH := 360.0 + 2.0 * (EDGE + FIELD_ROOM)
const PAGES := 6             # five in Hellfire, one more for a Warlock
const ROWS := 8

var model = null
var bridge = null

var scroll: ScrollContainer    # the rows: a Warlock's page is higher than the screen
var page_buttons: Array = []   # PAGES Buttons (page tabs)
var entry_rows: Array = []     # ROWS UiSlots, the row's clickable icon
var entry_names: Array = []    # ROWS Labels
var entry_details: Array = []  # ROWS Labels
var entry_data: Array = []     # ROWS Dictionaries

var current_page := 0
var apply_count := 0

func _init() -> void:
	super()   # builds the side panel frame (title row, content box) first
	title = "Spellbook"
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_force_pass_scroll_events = false   # the wheel at the end of the page is not for the map behind it

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tabs.focus_mode = Control.FOCUS_NONE
	content.add_child(tabs)
	for i in PAGES:
		var btn := Button.new()
		btn.text = str(i + 1)
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(40, 28)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_page.bind(i))
		tabs.add_child(btn)
		page_buttons.append(btn)

	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for i in ROWS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.focus_mode = Control.FOCUS_NONE
		row.visible = false
		list.add_child(row)

		var slot: UiSlot = UiSlot.new()
		slot.into_cell()
		slot.custom_minimum_size = Vector2(46, 46)
		slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		slot.focus_mode = Control.FOCUS_NONE
		slot.visible = false
		slot.pressed.connect(_on_entry.bind(i))
		row.add_child(slot)
		entry_rows.append(slot)

		var text_col := VBoxContainer.new()
		text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_col.add_theme_constant_override("separation", 0)
		text_col.focus_mode = Control.FOCUS_NONE
		row.add_child(text_col)

		var name_lbl := Label.new()
		name_lbl.add_theme_font_override("font", UiTheme.font())
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.focus_mode = Control.FOCUS_NONE
		text_col.add_child(name_lbl)
		entry_names.append(name_lbl)

		var detail_lbl := Label.new()
		detail_lbl.add_theme_font_override("font", UiTheme.font())
		detail_lbl.add_theme_font_size_override("font_size", 11)
		detail_lbl.add_theme_color_override("font_color", UiTheme.KEY_TEXT)
		detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		detail_lbl.focus_mode = Control.FOCUS_NONE
		text_col.add_child(detail_lbl)
		entry_details.append(detail_lbl)

		entry_data.append({})

	visibility_changed.connect(_on_visibility_changed)

func bind(m, b) -> void:
	model = m
	bridge = b
	model.spellbook_changed.connect(apply)
	model.want(&"spellbook", visible)

func _on_visibility_changed() -> void:
	if model != null:
		model.want(&"spellbook", visible)

func apply(page: int, entries: Array) -> void:
	apply_count += 1
	if page != current_page:
		scroll.scroll_vertical = 0
	current_page = page
	var pages: int = bridge.get_spell_book_pages() if bridge != null and bridge.has_method("get_spell_book_pages") else 5
	for i in PAGES:
		var tab: Button = page_buttons[i]
		tab.visible = i < pages
		tab.set_pressed_no_signal(i == page)
	for i in ROWS:
		var e: Dictionary = entries[i] if i < entries.size() and entries[i] is Dictionary else {}
		entry_data[i] = e
		var slot: UiSlot = entry_rows[i]
		var row: HBoxContainer = slot.get_parent()
		var show := not e.is_empty()
		# Row container and its slot stay in sync (tests read entry_rows[i].visible).
		row.visible = show
		slot.visible = show
		if not show:
			continue
		var spell_id: int = int(e.get("spell_id", 0))
		var spell_type: int = int(e.get("spell_type", 0))
		slot.set_icon(IconProvider.spell_icon(bridge, spell_id, spell_type))
		slot.set_highlight(bool(e.get("is_equipped", false)))
		var life := int(e.get("life_cost", 0))
		slot.set_price(int(e.get("mana", 0)), life)
		var spell_name: String = str(e.get("name", ""))
		var level: int = int(e.get("level", 0))
		var name_lbl: Label = entry_names[i]
		name_lbl.text = (tr("%s  (level %d)") % [spell_name, level]) if level > 0 else spell_name
		var type_text: String = str(e.get("type_text", ""))
		var detail: String = str(e.get("detail", ""))
		var detail_lbl: Label = entry_details[i]
		detail_lbl.text = "  ·  ".join([type_text, tr("%d life") % life if life > 0 else "", detail].filter(func(t): return t != ""))
		if str(e.get("note", "")) != "":
			detail_lbl.text += "\n" + str(e["note"])
		var alpha := 1.0 if bool(e.get("can_cast", true)) else 0.5
		var c := Color(1.0, 1.0, 1.0, alpha)
		row.modulate = c
		slot.modulate = c

func _on_page(i: int) -> void:
	# No refresh here: the model's spellbook hash changes and calls apply().
	if bridge != null and bridge.has_method("set_spell_book_page"):
		bridge.set_spell_book_page(i)
	for j in PAGES:
		var tab: Button = page_buttons[j]
		tab.set_pressed_no_signal(j == current_page)

func _on_entry(button: int, i: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	var e: Dictionary = entry_data[i]
	if e.is_empty():
		return
	if bridge != null and bridge.has_method("select_spell_book_entry"):
		bridge.select_spell_book_entry(int(e.get("spell_id", 0)), int(e.get("spell_type", 0)))