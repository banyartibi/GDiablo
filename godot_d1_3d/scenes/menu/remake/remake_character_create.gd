extends Control

# Plan item 33: the Remake new-hero screen, built in code. Same signals and bridge calls as the screen it
# replaces (is_class_allowed, get_class_base_stats, get_random_hero_name, create_hero). The class in focus steps
# forward at the campfire (class_focused -> RemakeMenuBackdrop); its name and role are written over the scene,
# the panel on the right holds the class picker, the lore, the starting attributes and the name.
# Keys: Left/Right pick a class, Enter creates, Esc cancels.

signal class_focused(class_id: int)
signal hero_created(save_num: int)
signal cancelled()

const Style = preload("res://scenes/menu/remake/remake_menu_style.gd")
const ClassTexts = preload("res://scenes/menu/remake/remake_class_texts.gd")

const STAT_KEYS = ["strength", "magic", "dexterity", "vitality"]
const STAT_NAMES_HU = ["Erősség", "Mágia", "Ügyesség", "Egészség"]   # as on the character sheet (hu.po)
const STAT_NAMES_EN = ["Strength", "Magic", "Dexterity", "Vitality"]
const NAME_MAX := 15
const PANEL_W := 470.0

var diablo_bridge: Node = null
var selected_class: int = 0
var is_hungarian: bool = false
var available_classes: Array[int] = [0, 1, 2, 3, 4, 5, 6]
var _auto_name := ""                 # the last generated name: replaced on a class change, a typed one is kept

var title_label: Label
var class_grid: GridContainer
var caption_name: Label
var caption_role: Label
var lore_label: Label
var perk_label: Label
var stats_title: Label
var stat_names: Array[Label] = []
var stat_values: Array[Label] = []
var name_title: Label
var name_input: LineEdit
var random_name_btn: Button
var error_label: Label
var create_btn: Button
var cancel_btn: Button


func _init() -> void:
	name = "CharacterCreate"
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

	var cap := VBoxContainer.new()
	cap.name = "Caption"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.anchor_top = 1.0
	cap.anchor_bottom = 1.0
	cap.offset_left = 70.0
	cap.offset_top = -190.0
	cap.offset_right = 1000.0
	cap.offset_bottom = -60.0
	cap.add_theme_constant_override("separation", 2)
	add_child(cap)
	caption_name = Style.title("", 64)
	cap.add_child(caption_name)
	caption_role = Style.text("", 24, Style.TEXT)
	caption_role.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	caption_role.add_theme_constant_override("outline_size", 4)
	cap.add_child(caption_role)

	var panel := PanelContainer.new()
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

	class_grid = GridContainer.new()
	class_grid.columns = 2
	class_grid.add_theme_constant_override("h_separation", 6)
	class_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(class_grid)

	lore_label = Style.text("", 16, Style.TEXT)
	lore_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(lore_label)
	perk_label = Style.text("", 15, Style.GOLD_ACTIVE)
	perk_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(perk_label)

	stats_title = Style.text("", 16, Style.DIM)
	v.add_child(stats_title)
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

	name_title = Style.text("", 16, Style.DIM)
	v.add_child(name_title)
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 6)
	v.add_child(nh)
	name_input = LineEdit.new()
	name_input.name = "NameInput"
	name_input.max_length = NAME_MAX
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input.add_theme_font_size_override("font_size", 20)
	name_input.text_submitted.connect(func(_t: String) -> void: _on_create_pressed())
	nh.add_child(name_input)
	random_name_btn = Style.button("")
	random_name_btn.pressed.connect(_generate_name)
	nh.add_child(random_name_btn)
	error_label = Style.text("", 15, Style.ERROR)
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(error_label)

	create_btn = Style.button("", true)
	create_btn.name = "CreateButton"
	create_btn.pressed.connect(_on_create_pressed)
	v.add_child(create_btn)
	cancel_btn = Style.button("")
	cancel_btn.pressed.connect(_on_cancel_pressed)
	v.add_child(cancel_btn)


func _ready() -> void:
	apply_localization(is_hungarian)


func set_bridge(bridge: Node) -> void:
	diablo_bridge = bridge
	if diablo_bridge and diablo_bridge.has_method("get_language_code"):
		is_hungarian = str(diablo_bridge.get_language_code()).to_lower().begins_with("hu")
	update_available_classes()
	apply_localization(is_hungarian)


func update_available_classes() -> void:
	available_classes.clear()
	for c_id in range(7):
		if diablo_bridge and diablo_bridge.has_method("is_class_allowed"):
			if diablo_bridge.is_class_allowed(c_id):
				available_classes.append(c_id)
		else:
			var is_hf: bool = diablo_bridge.is_hellfire() if (diablo_bridge and diablo_bridge.has_method("is_hellfire")) else true
			if c_id < 3 or c_id == 6 or is_hf:
				available_classes.append(c_id)
	if not available_classes.has(selected_class):
		selected_class = available_classes[0] if not available_classes.is_empty() else 0
	_setup_class_buttons()
	select_class(selected_class)


func _data() -> Array:
	return ClassTexts.CLASS_DATA_HU if is_hungarian else ClassTexts.CLASS_DATA_EN


func apply_localization(is_hu: bool) -> void:
	is_hungarian = is_hu
	title_label.text = "ÚJ HŐS" if is_hu else "NEW HERO"
	stats_title.text = "KEZDŐ TULAJDONSÁGOK" if is_hu else "STARTING ATTRIBUTES"
	for i in 4:
		stat_names[i].text = (STAT_NAMES_HU if is_hu else STAT_NAMES_EN)[i]
	name_title.text = "NÉV" if is_hu else "NAME"
	name_input.placeholder_text = "A hős neve" if is_hu else "Hero name"
	random_name_btn.text = "VÉLETLEN" if is_hu else "RANDOM"
	create_btn.text = "LÉTREHOZÁS" if is_hu else "CREATE"
	cancel_btn.text = "MÉGSEM" if is_hu else "CANCEL"
	_setup_class_buttons()
	select_class(selected_class)


func _setup_class_buttons() -> void:
	for c in class_grid.get_children():
		class_grid.remove_child(c)
		c.queue_free()
	var data := _data()
	for class_idx in available_classes:
		if class_idx < 0 or class_idx >= data.size():
			continue
		var b := Button.new()
		b.name = "Class%d" % class_idx
		b.text = data[class_idx]["name"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.set_meta("class_id", class_idx)
		b.pressed.connect(select_class.bind(class_idx))
		class_grid.add_child(b)


func select_class(class_id: int) -> void:
	if available_classes.has(class_id):
		selected_class = class_id
	elif not available_classes.is_empty():
		selected_class = available_classes[0]
	var data := _data()
	if selected_class >= 0 and selected_class < data.size():
		var d: Dictionary = data[selected_class]
		caption_name.text = d["name"]
		caption_role.text = d["role"]
		lore_label.text = d["lore"]
		perk_label.text = d["perk"]
	for b in class_grid.get_children():
		var sel: bool = int(b.get_meta("class_id", -1)) == selected_class
		b.add_theme_stylebox_override("normal", Style.row_style(sel))
		b.add_theme_stylebox_override("hover", Style.row_style(true))
		b.add_theme_stylebox_override("pressed", Style.row_style(true))
		b.add_theme_color_override("font_color", Style.GOLD_ACTIVE if sel else Style.TEXT)
	var stats := {"strength": 20, "magic": 10, "dexterity": 20, "vitality": 20}
	if diablo_bridge and diablo_bridge.has_method("get_class_base_stats"):
		stats = diablo_bridge.get_class_base_stats(selected_class)
	for i in 4:
		stat_values[i].text = str(int(stats.get(STAT_KEYS[i], 0)))
	if name_input.text.is_empty() or name_input.text == _auto_name:
		_generate_name()
	class_focused.emit(selected_class)


func _generate_name() -> void:
	var n := "Hős" if is_hungarian else "Hero"
	if diablo_bridge and diablo_bridge.has_method("get_random_hero_name"):
		n = str(diablo_bridge.get_random_hero_name(selected_class))
	name_input.text = n
	_auto_name = n


## The name check the engine's own dialog does: not empty, at most 15 characters.
static func validate_name(h_name: String, hu: bool) -> String:
	if h_name.is_empty():
		return "Adj nevet a hősnek!" if hu else "Please enter a name for your hero."
	if h_name.length() > NAME_MAX:
		return "A név legfeljebb 15 karakter lehet." if hu else "The name cannot exceed 15 characters."
	return ""


func _on_create_pressed() -> void:
	var h_name := name_input.text.strip_edges()
	error_label.text = validate_name(h_name, is_hungarian)
	if error_label.text != "":
		return
	if diablo_bridge and diablo_bridge.has_method("create_hero"):
		if diablo_bridge.create_hero(h_name, selected_class):
			name_input.text = ""
			hero_created.emit(0)
		else:
			error_label.text = "Nem sikerült menteni a hőst." if is_hungarian else "Failed to create the hero."
	else:
		hero_created.emit(0)


func _on_cancel_pressed() -> void:
	error_label.text = ""
	cancelled.emit()


func _step_class(delta: int) -> void:
	if available_classes.is_empty():
		return
	var i := maxi(0, available_classes.find(selected_class))
	select_class(available_classes[clampi(i + delta, 0, available_classes.size() - 1)])


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).keycode:
		KEY_LEFT, KEY_UP:
			if name_input.has_focus():
				return
			_step_class(-1)
		KEY_RIGHT, KEY_DOWN:
			if name_input.has_focus():
				return
			_step_class(1)
		KEY_ESCAPE:
			_on_cancel_pressed()
		_:
			return
	get_viewport().set_input_as_handled()
