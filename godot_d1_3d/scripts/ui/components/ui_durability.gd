extends HBoxContainer
# R-5 new HUD: up to 6 durability warning tiles above the right belt block.
# Tiles are created once in _init(); apply() only recolours and relabels them.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const NAMES := ["Helm", "Armor", "Weapon", "Shield", "Weapon", "Ring", "Amulet"]

var _tiles: Array = []
var _labels: Array = []
var _styles: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false
	add_theme_constant_override("separation", 6)
	for i in range(6):
		var tile := Panel.new()
		tile.custom_minimum_size = Vector2(30, 30)
		tile.mouse_filter = Control.MOUSE_FILTER_PASS
		tile.focus_mode = Control.FOCUS_NONE
		tile.visible = false
		var sb: StyleBoxFlat = UiTheme.slot_style(false).duplicate()
		_styles.append(sb)
		tile.add_theme_stylebox_override("panel", sb)
		var label := Label.new()
		label.add_theme_font_override("font", UiTheme.font())
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", UiTheme.TEXT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.focus_mode = Control.FOCUS_NONE
		tile.add_child(label)
		_tiles.append(tile)
		_labels.append(label)
		add_child(tile)

func apply(warnings: Array) -> void:
	visible = not warnings.is_empty()
	for i in range(6):
		var tile: Panel = _tiles[i]
		if i >= warnings.size():
			tile.visible = false
			continue
		var w: Dictionary = warnings[i]
		var idx := int(w.get("icon_idx", 0))
		var slot_name: String = NAMES[idx] if idx >= 0 and idx < NAMES.size() else "Item"
		var short_name: String = slot_name.substr(0, 4) if slot_name.length() > 4 else slot_name
		var status := int(w.get("status", 0))
		var color := Color("ff4a3a") if status >= 2 else Color("ffd24a")
		_labels[i].text = short_name
		_labels[i].add_theme_color_override("font_color", color)
		(_styles[i] as StyleBoxFlat).border_color = color
		tile.tooltip_text = "%s durability %d / %d" % [short_name, int(w.get("durability", 0)), int(w.get("max_durability", 0))]
		tile.visible = true

func shown_count() -> int:
	var n := 0
	for tile in _tiles:
		if (tile as Panel).visible:
			n += 1
	return n