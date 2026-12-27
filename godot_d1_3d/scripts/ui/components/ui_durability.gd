extends HBoxContainer
## What the hero wears and is nearly worn out: over the right belt block, each with its picture and how much is left; what is
## about to break is red and beats. As large as a belt slot (plan item 116: until 0.2.3 there stood four small letters, and of
## the wrong thing). The tiles are made once in _init().

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

## By the engine's number of the picture (GetDurIconIndex in render_bridge.cpp): shield, sword, chest, head, mace, axe, bow, staff.
const NAMES := ["Shield", "Weapon", "Armor", "Helm", "Weapon", "Weapon", "Weapon", "Weapon"]
const LOW := Color("ffd24a")
const BREAKING := Color("ff4a3a")
const PLACES := 4                # head, chest and both hands

var _tiles: Array[Tile] = []


class Tile extends Panel:
	var picture := TextureRect.new()
	var left := Label.new()
	var frame: StyleBoxFlat = UiTheme.slot_style(false).duplicate()
	var beats := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_NONE
		visible = false
		frame.set_border_width_all(2)
		add_theme_stylebox_override("panel", frame)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(picture)
		left.add_theme_font_override("font", UiTheme.font())
		left.add_theme_color_override("font_outline_color", Color.BLACK)
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		left.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		left.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left.focus_mode = Control.FOCUS_NONE
		add_child(left)

	func _process(_delta: float) -> void:
		modulate.a = 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.008) if beats else 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false
	add_theme_constant_override("separation", 6)
	for i in PLACES:
		_tiles.append(Tile.new())
		add_child(_tiles[i])
	fit(40.0)


## `side`: of one tile, in px.
func fit(side: float) -> void:
	for tile in _tiles:
		tile.custom_minimum_size = Vector2(side, side)
		tile.left.add_theme_font_size_override("font_size", roundi(side * 0.34))
		tile.left.add_theme_constant_override("outline_size", roundi(side * 0.12))


func apply(warnings: Array) -> void:
	visible = not warnings.is_empty()
	for i in PLACES:
		var tile := _tiles[i]
		tile.visible = i < warnings.size()
		tile.set_process(tile.visible)
		if not tile.visible:
			continue
		var w: Dictionary = warnings[i]
		var idx := int(w.get("icon_idx", 0))
		var color := BREAKING if int(w.get("status", 0)) >= 2 else LOW
		tile.beats = color == BREAKING
		tile.picture.texture = IconProvider.item_icon(null, w)
		tile.left.text = str(int(w.get("durability", 0)))
		tile.left.add_theme_color_override("font_color", color)
		tile.frame.border_color = color
		tile.tooltip_text = tr("%s durability %d / %d") % [tr(NAMES[idx] if idx >= 0 and idx < NAMES.size() else "Item"), int(w.get("durability", 0)), int(w.get("max_durability", 0))]


func shown_count() -> int:
	return _tiles.filter(func(tile): return tile.visible).size()
