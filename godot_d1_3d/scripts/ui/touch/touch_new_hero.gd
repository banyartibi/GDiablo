extends "res://scripts/ui/touch/touch_menu_pane.gd"

## The phone's hero creation, in place of the PC's remake_character_create.gd, with its signals. A name is there from the
## start, so nobody has to type; while the phone's keyboard is up, the name and Create stand above it.

signal class_focused(class_id: int)
signal hero_created(save_num: int)
signal cancelled()

const Create = preload("res://scenes/menu/remake/remake_character_create.gd")

const MAKE := 10.0                 # mm

var classes: Array[Button_] = []
var available_classes: Array[int] = []
var selected_class := 0
var name_input := LineEdit.new()
var another: Button_
var make: Button_
var error := ""
## The keyboard's height in px.
var keyboard: Callable = DisplayServer.virtual_keyboard_get_height

var _given := ""                   # the last name that was not typed
var _up := 0


func _init() -> void:
	super()
	close.pressed.connect(leave)
	name_input.name = "NameInput"
	name_input.max_length = Create.NAME_MAX
	name_input.context_menu_enabled = false
	name_input.text_submitted.connect(func(_t): name_input.release_focus())
	add_child(name_input)
	another = add_button(func(): _give_name(); name_input.release_focus())
	make = add_button(_on_make, MENU_HEAD)
	make.lit = true
	apply_localization(false)


func set_bridge(p_bridge: Object) -> void:
	bridge = p_bridge
	update_available_classes()


func apply_localization(is_hu: bool) -> void:
	hungarian = is_hu
	title = word("New Hero", "Új hős")
	another.text = word("Another", "Másik")
	make.text = word("Create", "Létrehozás")
	for i in classes.size():
		classes[i].text = class_name_of(available_classes[i])
	queue_redraw()


func update_available_classes() -> void:
	available_classes.clear()
	for id in 7:
		if bridge == null or not bridge.has_method("is_class_allowed") or bridge.is_class_allowed(id):
			available_classes.append(id)
	for b in classes:
		remove_child(b)
		b.queue_free()
	classes.clear()
	for id in available_classes:
		var b := add_button(select_class.bind(id))
		b.text = class_name_of(id)
		classes.append(b)
	if panel.has_area():
		_arrange()
	error = ""
	select_class(selected_class if available_classes.has(selected_class) else 0)


func select_class(id: int) -> void:
	selected_class = id
	for i in classes.size():
		classes[i].lit = available_classes[i] == id
	if name_input.text == "" or name_input.text == _given:
		_give_name()
	class_focused.emit(id)
	queue_redraw()


func _give_name() -> void:
	_given = str(bridge.get_random_hero_name(selected_class)) if bridge != null and bridge.has_method("get_random_hero_name") else word("Hero", "Hős")
	name_input.text = _given


func _on_make() -> void:
	name_input.release_focus()
	var wanted := name_input.text.strip_edges()
	error = Create.validate_name(wanted, hungarian)
	if error == "" and bridge != null and not bridge.create_hero(wanted, selected_class):
		error = word("Failed to create the hero.", "Nem sikerült menteni a hőst.")
	queue_redraw()
	if error == "":
		name_input.text = ""
		hero_created.emit(0)


func leave() -> void:
	name_input.release_focus()
	error = ""
	cancelled.emit()


func _process(_delta: float) -> void:
	var now: int = keyboard.call() if is_visible_in_tree() else 0
	if now != _up:
		_up = now
		_arrange()
		queue_redraw()


func _arrange() -> void:
	var top := panel.position.y + (HEADER + GAP) * mm
	var i := 0
	while i < classes.size():            # two in a row; three in the first of seven, for a fourth row has no room
		var line := classes.slice(i, i + (3 if classes.size() > 6 and i == 0 else 2))
		row(line, top, BUTTON, line.map(func(_b): return 1.0))
		top += (BUTTON + GAP) * mm
		i += line.size()
	var bottom := panel.end.y
	if _up > 0:
		bottom = minf(bottom, get_viewport_rect().size.y - _up - mm)
	row([make], bottom - MAKE * mm, MAKE, [1.0])
	var y := bottom - (MAKE + GAP + BUTTON) * mm
	var aside := 20.0 * mm
	name_input.position = Vector2(panel.position.x, y)
	name_input.size = Vector2(panel.size.x - aside - GAP * mm, BUTTON * mm)
	another.put(Rect2(panel.end.x - aside, y, aside, BUTTON * mm), mm)
	for b in classes:                    # what the keyboard pushes the name over is not needed meanwhile
		b.visible = _up == 0
	name_input.add_theme_font_override("font", UiTheme.font())
	name_input.add_theme_font_size_override("font_size", roundi(MENU_HEAD * mm))
	name_input.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	for style in ["normal", "focus", "read_only"]:
		var box := UiTheme.slot_style(style == "focus")
		box.bg_color = FILL
		box.shadow_size = 0
		box.set_corner_radius_all(roundi(0.6 * mm))
		box.set_border_width_all(maxi(roundi(0.12 * mm), 1))
		box.set_content_margin_all(0.0)
		box.content_margin_left = 1.5 * mm
		name_input.add_theme_stylebox_override(style, box)


func _draw() -> void:
	super()
	if error != "":
		write(error, Vector2(panel.position.x + mm, name_input.position.y - 1.8 * mm), 2.2, Color("e0705a"), panel.size.x - 2.0 * mm)
	if _up > 0:
		return
	var data: Array = ClassTexts.CLASS_DATA_HU if hungarian else ClassTexts.CLASS_DATA_EN
	var stats: Dictionary = bridge.get_class_base_stats(selected_class) if bridge != null and bridge.has_method("get_class_base_stats") else {}
	_draw_caption([[data[selected_class]["name"], 5.0, UiTheme.GOLD_ACTIVE, true], [data[selected_class]["role"], MENU_TEXT, UiTheme.TEXT],
		[data[selected_class]["perk"], 2.2, UiTheme.COUNT_TEXT], [stats_text(stats) if not stats.is_empty() else "", 2.2, UiTheme.TEXT, true]])
