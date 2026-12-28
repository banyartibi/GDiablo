extends Control
## What the hero wears and is nearly worn out: over the right end of the bar, each with its picture and how much is left; what
## is about to break is red and beats (plan item 116: until 0.2.3 there stood four small letters, and of the wrong thing). Each
## in a frame of the bar's metal (item 145). The tiles are made once in _init().

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const UiPicture = preload("res://scripts/ui/components/ui_picture.gd")
const UiLetters = preload("res://scripts/ui/ui_letters.gd")
const StoneArt = preload("res://scripts/ui/stone_art.gd")

## By the engine's number of the picture (GetDurIconIndex in render_bridge.cpp): shield, sword, chest, head, mace, axe, bow, staff.
const NAMES := ["Shield", "Weapon", "Armor", "Helm", "Weapon", "Weapon", "Weapon", "Weapon"]
const LOW := Color("ffd24a")
const BREAKING := Color("ff4a3a")
const PLACES := 4                # head, chest and both hands
const SIDE := 52.0               # of one, at 1440p
const PITCH := 68.0

var _tiles: Array[Tile] = []
var _k := 1.0


class Tile extends Panel:
	var picture := UiPicture.new()
	var left := Label.new()
	var ground := StyleBoxFlat.new()
	var frame := Panel.new()
	var beats := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		focus_mode = Control.FOCUS_NONE
		visible = false
		ground.bg_color = Color8(20, 16, 15)
		ground.set_corner_radius_all(5)
		add_theme_stylebox_override("panel", ground)
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.trim = true
		add_child(picture)
		frame.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(frame)
		left.add_theme_font_override("font", UiTheme.font())
		left.add_theme_color_override("font_outline_color", Color.BLACK)
		left.mouse_filter = Control.MOUSE_FILTER_IGNORE
		left.focus_mode = Control.FOCUS_NONE
		add_child(left)

	func fit(k: float) -> void:
		for part: Control in [picture, frame]:
			var gap := (4.0 if part == picture else 0.0) * k
			part.offset_left = gap
			part.offset_top = gap
			part.offset_right = -gap
			part.offset_bottom = -gap
		frame.add_theme_stylebox_override("panel", StoneArt.nine("frame", k))
		ground.shadow_size = roundi(13.0 * k)
		left.add_theme_constant_override("outline_size", maxi(roundi(6.0 * k), 3))
		write(k)

	func write(k: float) -> void:
		UiLetters.write(left, Vector2(SIDE - 3.0, SIDE - 10.0) * k, 17.0 * k, (SIDE - 6.0) * k, HORIZONTAL_ALIGNMENT_RIGHT)

	func _process(_delta: float) -> void:
		modulate.a = 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.008) if beats else 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false
	for i in PLACES:
		_tiles.append(Tile.new())
		add_child(_tiles[i])
	fit(1.0)


## `k`: how much larger or smaller than at 1440p.
func fit(k: float) -> void:
	_k = k
	size = Vector2((PITCH * (PLACES - 1) + SIDE) * k, SIDE * k).round()
	for tile in _tiles:
		tile.fit(k)
		tile.size = Vector2.ONE * roundf(SIDE * k)
	_place()



## The last one stands at the right end.
func _place() -> void:
	var shown := shown_count()
	for i in PLACES:
		_tiles[i].position = Vector2(roundf(size.x - (SIDE + PITCH * (maxi(shown, 1) - 1 - i)) * _k), 0)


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
		tile.picture.icon = IconProvider.item_icon(null, w)
		tile.left.text = str(int(w.get("durability", 0)))
		tile.write(_k)
		tile.left.add_theme_color_override("font_color", color)
		tile.ground.shadow_color = Color(color, 0.6 if tile.beats else 0.0)
		tile.tooltip_text = tr("%s durability %d / %d") % [tr(NAMES[idx] if idx >= 0 and idx < NAMES.size() else "Item"), int(w.get("durability", 0)), int(w.get("max_durability", 0))]
	_place()


func shown_count() -> int:
	return _tiles.filter(func(tile): return tile.visible).size()
