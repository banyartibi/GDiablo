extends Control

# Plan item 33: the Remake hero select screen, built in code. Same signals and bridge calls as the screen it
# replaces (get_hero_list, is_class_allowed, delete_hero; play_requested -> launch_hero_game in main_menu.gd).
# Layout: the heroes stand at the campfire (RemakeMenuBackdrop); the selected hero's name is written over the
# scene at the lower left; a glass panel on the right holds the save list, the attributes, the difficulty and
# the actions. Keys: Up/Down pick a hero, Enter plays, Delete deletes, Esc goes back.

signal hero_focused(class_id: int)
signal play_requested(save_num: int, difficulty: int, load_saved: bool)
signal create_hero_requested()
signal back_requested()

const Style = preload("res://scenes/menu/remake/remake_menu_style.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const HeroSaves = preload("res://scenes/menu/remake/hero_saves.gd")
const HeroFiles = preload("res://scripts/platform/hero_files.gd")
const Rounds = preload("res://scripts/ui/hero_rounds.gd")
const Glyphs = preload("res://scripts/ui/touch/touch_glyphs.gd")

const CLASS_NAMES = ["Warrior", "Rogue", "Sorcerer", "Monk", "Bard", "Barbarian", "Warlock"]
const STAT_KEYS = ["strength", "magic", "dexterity", "vitality"]
const STAT_NAMES = ["Strength", "Magic", "Dexterity", "Vitality"]
const PANEL_W := 470.0

var diablo_bridge: Node = null
var hero_list: Array = []
var selected_index: int = -1
var selected_difficulty: int = 0   # 0 Normal, 1 Nightmare, 2 Hell

var title_label: Label
var hero_vbox: VBoxContainer
var scroll: ScrollContainer
var caption_name: Label
var caption_class: Label
var attributes_title: Label
var stat_names: Array[Label] = []
var stat_values: Array[Label] = []
var difficulty_title: Label
var diff_buttons: Array[Button] = []
var play_button: Button
var create_button: Button
var delete_button: Button
var back_button: Button
var export_button: Button
var import_button: Button
var delete_confirm_dialog: ConfirmationDialog
var round_dialog := ConfirmationDialog.new()      # a new round of a hero who has a game (plan item 153)
var _round := 0
var files := HeroFiles.new()           # a hero out as a file and in again (plan item 143)
var note_dialog := AcceptDialog.new()
var twin_dialog := ConfirmationDialog.new()
var _both_button: Button
var _twin := -1                        # the save number of the one like him
var panel: PanelContainer


func _init() -> void:
	name = "CharacterSelect"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Style.make_theme()
	_build()


func _build() -> void:
	var shade := Style.shade(false, 0.78)
	shade.anchor_left = 0.55
	shade.anchor_right = 1.0
	shade.anchor_bottom = 1.0
	add_child(shade)

	# the selected hero's name over the scene, lower left
	var cap := VBoxContainer.new()
	cap.name = "Caption"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.anchor_top = 1.0
	cap.anchor_bottom = 1.0
	cap.offset_left = 70.0
	cap.offset_top = -190.0
	cap.offset_right = 900.0
	cap.offset_bottom = -60.0
	cap.add_theme_constant_override("separation", 2)
	add_child(cap)
	caption_name = Style.title("", 64)
	cap.add_child(caption_name)
	caption_class = Style.text("", 24, Style.TEXT)
	caption_class.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	caption_class.add_theme_constant_override("outline_size", 4)
	cap.add_child(caption_class)

	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_W - 48.0
	panel.offset_right = -48.0
	panel.offset_top = 48.0
	panel.offset_bottom = -48.0
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)

	title_label = Style.title("", 34)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title_label)
	var r := Style.rule(PANEL_W - 60.0)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(r)

	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	hero_vbox = VBoxContainer.new()
	hero_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(hero_vbox)

	attributes_title = Style.text("", 16, Style.DIM)
	v.add_child(attributes_title)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for i in 4:
		var n := Style.text("", 17, Style.TEXT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(n)
		stat_names.append(n)
		var val := Style.text("--", 19, Style.GOLD_ACTIVE)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.custom_minimum_size = Vector2(44, 0)
		grid.add_child(val)
		stat_values.append(val)

	difficulty_title = Style.text("", 16, Style.DIM)
	v.add_child(difficulty_title)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 6)
	v.add_child(dh)
	var group := ButtonGroup.new()
	for d in 3:
		var b := Style.button("")
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", Style.row_style(true))
		b.pressed.connect(_on_difficulty_pressed.bind(d))
		b.draw.connect(func() -> void:
			if not _is_open(d):
				Glyphs.draw(b, "lock", Vector2(13.0, b.size.y / 2.0), 6.5, 0.9))
		dh.add_child(b)
		diff_buttons.append(b)

	play_button = Style.button("", true)
	play_button.name = "PlayButton"
	play_button.pressed.connect(_on_play_pressed)
	v.add_child(play_button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	create_button = Style.button("")
	delete_button = Style.button("")
	back_button = Style.button("")
	for b in [create_button, delete_button, back_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	create_button.pressed.connect(_on_create_pressed)
	delete_button.pressed.connect(_on_delete_pressed)
	back_button.pressed.connect(_on_back_pressed)

	var file_row := HBoxContainer.new()
	file_row.add_theme_constant_override("separation", 6)
	v.add_child(file_row)
	export_button = Style.button("")
	import_button = Style.button("")
	for b in [export_button, import_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		file_row.add_child(b)
	export_button.pressed.connect(func() -> void:
		if selected_index >= 0:
			files.take_out(hero_list[selected_index]))
	import_button.pressed.connect(func() -> void: files.take_in(hero_list))
	add_child(files)
	files.said.connect(_on_files_said)
	files.twin_found.connect(_on_twin_found)
	files.came_in.connect(_on_came_in)
	add_child(note_dialog)
	_both_button = twin_dialog.add_button("", false, "both")
	twin_dialog.confirmed.connect(func() -> void: files.settle(_twin))
	twin_dialog.custom_action.connect(func(_action: StringName) -> void:
		twin_dialog.hide()
		files.settle(-1))
	add_child(twin_dialog)

	round_dialog.name = "RoundDialog"
	round_dialog.confirmed.connect(_on_round_confirmed)
	add_child(round_dialog)
	delete_confirm_dialog = ConfirmationDialog.new()
	delete_confirm_dialog.name = "DeleteConfirmDialog"
	delete_confirm_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(delete_confirm_dialog)


func _ready() -> void:
	_set_difficulty(0)
	apply_localization()


func set_bridge(bridge: Node) -> void:
	diablo_bridge = bridge
	files.bridge = bridge
	GameLanguage.follow(diablo_bridge)
	apply_localization()


func get_localized_class_name(class_id: int) -> String:
	if class_id >= 0 and class_id < CLASS_NAMES.size():
		return GameLanguage.of_class(CLASS_NAMES[class_id])
	return tr("Hero")


func class_level_text(h: Dictionary) -> String:
	var c_name := get_localized_class_name(int(h.get("class_id", 0)))
	var lvl := int(h.get("level", 1))
	return tr("Level %d %s") % [lvl, c_name]


func apply_localization() -> void:
	title_label.text = tr("SELECT HERO")
	attributes_title.text = tr("ATTRIBUTES")
	for i in 4:
		stat_names[i].text = tr(STAT_NAMES[i])
	for d in 3:
		diff_buttons[d].text = Rounds.name_of(d)
	round_dialog.ok_button_text = tr("Yes, start")
	round_dialog.cancel_button_text = tr("Cancel")
	_show_rounds()
	create_button.text = tr("NEW HERO")
	delete_button.text = tr("DELETE")
	back_button.text = tr("BACK")
	delete_confirm_dialog.title = tr("Delete Hero")
	delete_confirm_dialog.ok_button_text = tr("Yes, delete")
	delete_confirm_dialog.cancel_button_text = tr("Cancel")
	export_button.text = tr("EXPORT HERO")
	import_button.text = tr("IMPORT HERO")
	Style.fit_row([export_button, import_button], PANEL_W - 54.0, 6.0)
	twin_dialog.title = tr("Import Hero")
	twin_dialog.ok_button_text = tr("Replace")
	twin_dialog.cancel_button_text = tr("Cancel")
	_both_button.text = tr("Keep Both")
	if not hero_list.is_empty():
		_rebuild_rows()
		select_hero(clampi(selected_index, 0, hero_list.size() - 1))
	else:
		_show_empty()


## Reads the saves from the bridge (the engine is in hero select, menu mode 2) and lists the allowed ones.
func refresh_hero_list(chosen := -1) -> void:
	var raw_heroes: Array = await HeroSaves.fetch(diablo_bridge, self)
	if is_inside_tree():
		set_heroes(raw_heroes)
		select_hero(hero_list.map(func(h): return int(h.get("save_num", -1))).find(chosen))


## The list from save dictionaries (name, class_id, level, strength.., save_num, has_saved).
func set_heroes(raw_heroes: Array) -> void:
	hero_list = HeroSaves.allowed(diablo_bridge, raw_heroes)
	_rebuild_rows()
	if hero_list.is_empty():
		selected_index = -1
		_show_empty()
		hero_focused.emit(-1)
		return
	select_hero(0)


func _rebuild_rows() -> void:
	for c in hero_vbox.get_children():
		hero_vbox.remove_child(c)
		c.queue_free()
	for i in hero_list.size():
		var h: Dictionary = hero_list[i]
		var b := Button.new()
		b.name = "Hero%d" % i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s\n%s" % [str(h.get("name", "?")), class_level_text(h)]
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size = Vector2(0, 62)
		b.pressed.connect(select_hero.bind(i))
		hero_vbox.add_child(b)
	_paint_rows()


func _paint_rows() -> void:
	for i in hero_vbox.get_child_count():
		var b := hero_vbox.get_child(i) as Button
		var sel := i == selected_index
		b.add_theme_stylebox_override("normal", Style.row_style(sel))
		b.add_theme_stylebox_override("hover", Style.row_style(true))
		b.add_theme_stylebox_override("pressed", Style.row_style(true))
		b.add_theme_color_override("font_color", Style.GOLD_ACTIVE if sel else Style.TEXT)


func _hero() -> Dictionary:
	return hero_list[selected_index] if selected_index >= 0 and selected_index < hero_list.size() else {}


func _is_open(d: int) -> bool:
	return Rounds.is_open(_hero(), d)


func _show_rounds() -> void:
	var h := _hero()
	play_button.text = Rounds.play_text(h) if Rounds.has_game(h) else tr("PLAY")
	difficulty_title.text = Rounds.heading(h)
	for d in 3:
		var b := diff_buttons[d]
		b.modulate.a = 1.0 if _is_open(d) else 0.55
		b.set_pressed_no_signal(d == selected_difficulty)
		b.queue_redraw()


# With a saved game a difficulty begins a new round, else it is chosen for Play.
func _on_difficulty_pressed(d: int) -> void:
	var h := _hero()
	if not h.is_empty() and not _is_open(d):
		_on_files_said(Rounds.name_of(d), Rounds.why_closed(d))
	elif Rounds.has_game(h):
		_round = d
		round_dialog.title = Rounds.name_of(d)
		round_dialog.dialog_text = Rounds.question(h, d)
		round_dialog.popup_centered()
	else:
		selected_difficulty = d
	_show_rounds()


func _on_round_confirmed() -> void:
	if not _hero().is_empty():
		play_requested.emit(int(_hero().get("save_num", 0)), _round, false)


func _show_empty() -> void:
	_show_rounds()
	play_button.disabled = true
	delete_button.disabled = true
	export_button.disabled = true
	caption_name.text = tr("No hero yet")
	caption_class.text = tr("Create a new hero to begin")
	for val in stat_values:
		val.text = "--"


func select_hero(idx: int) -> void:
	if idx < 0 or idx >= hero_list.size():
		return
	selected_index = idx
	var h: Dictionary = hero_list[idx]
	caption_name.text = str(h.get("name", "?"))
	caption_class.text = class_level_text(h)
	for i in 4:
		stat_values[i].text = str(int(h.get(STAT_KEYS[i], 0)))
	selected_difficulty = Rounds.first(h)
	_show_rounds()
	play_button.disabled = false
	delete_button.disabled = false
	export_button.disabled = false
	_paint_rows()
	var row := hero_vbox.get_child(idx) as Control
	if row and scroll.is_inside_tree():
		scroll.ensure_control_visible(row)
	hero_focused.emit(int(h.get("class_id", 0)))


func _set_difficulty(diff: int) -> void:
	selected_difficulty = diff
	_show_rounds()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or delete_confirm_dialog.visible or round_dialog.visible or note_dialog.visible or twin_dialog.visible:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_UP:
			select_hero(maxi(0, selected_index - 1))
		KEY_DOWN:
			select_hero(mini(hero_list.size() - 1, selected_index + 1))
		KEY_ENTER, KEY_KP_ENTER:
			_on_play_pressed()
		KEY_DELETE:
			_on_delete_pressed()
		KEY_ESCAPE:
			_on_back_pressed()
		_:
			return
	get_viewport().set_input_as_handled()


func _on_play_pressed() -> void:
	if selected_index < 0 or selected_index >= hero_list.size():
		return
	var h: Dictionary = hero_list[selected_index]
	play_requested.emit(int(h.get("save_num", 0)), selected_difficulty, Rounds.has_game(h))


func _on_create_pressed() -> void:
	create_hero_requested.emit()


func _on_delete_pressed() -> void:
	if selected_index < 0 or selected_index >= hero_list.size():
		return
	var n := str(hero_list[selected_index].get("name", "?"))
	delete_confirm_dialog.dialog_text = tr("Delete %s? This cannot be undone.") % n
	delete_confirm_dialog.popup_centered()


func _on_delete_confirmed() -> void:
	if selected_index < 0 or selected_index >= hero_list.size():
		return
	if diablo_bridge and diablo_bridge.has_method("delete_hero"):
		diablo_bridge.delete_hero(int(hero_list[selected_index].get("save_num", 0)))
	refresh_hero_list()


# What a dialog with one button says: files, and a difficulty that is closed.
func _on_files_said(title: String, text: String) -> void:
	if is_visible_in_tree():
		note_dialog.title = title
		note_dialog.dialog_text = text
		note_dialog.popup_centered()


func _on_twin_found(who: Dictionary, twin: Dictionary) -> void:
	_twin = int(twin.get("save_num", -1))
	twin_dialog.dialog_text = files.twin_text(who, twin)
	twin_dialog.popup_centered()


func _on_came_in(save_num: int) -> void:
	refresh_hero_list(save_num)


func _on_back_pressed() -> void:
	back_requested.emit()
