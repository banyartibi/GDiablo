extends "res://scripts/ui/touch/touch_pane.gd"

## The common ground of the phone's menus (plan item 88, stage 4): a dark panel over the scene with the campfire, whose
## heroes stay in sight beside it, a cross in the corner, and words over the scene.

const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const ClassTexts = preload("res://scenes/menu/remake/remake_class_texts.gd")

const MENU_HEAD := 3.4             # mm
const MENU_TEXT := 2.6
const HEADER := 7.0                # the heading's line, beside the cross
const BUTTON := 9.0
const GAP := 0.8
const DIM := Color("9a8f78")
const SHADE := Color(0.02, 0.018, 0.024, 0.9)
const STAT_KEYS := ["strength", "magic", "dexterity", "vitality"]
const STAT_NAMES := [["Str", "Mag", "Dex", "Vit"], ["Erő", "Mág", "Ügy", "Egészség"]]

var bridge: Object = null
var hungarian := false
var title := ""
var panel := Rect2()               # px
var free := Rect2()                # the scene beside it
var close := Button_.new()


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	close.glyph = "cross"
	close.round_one = true
	add_child(close)


## `layout`: TouchLayout.menu().
func place(layout: Dictionary) -> void:
	mm = layout["mm"]
	panel = layout["panel"]
	free = layout["free"]
	var r: float = layout["close"]["r"]
	close.put(Rect2(layout["close"]["at"] - Vector2.ONE * r, Vector2.ONE * r * 2.0), mm)
	_arrange()
	queue_redraw()


## The children's places.
func _arrange() -> void:
	pass


## The dark part under the panel, from and to.
func shade() -> Vector2:
	return Vector2(panel.position.x - 1.5 * mm, size.x)


func word(english: String, in_hungarian: String) -> String:
	return in_hungarian if hungarian else english


func add_button(act: Callable, text_mm := MENU_TEXT) -> Button_:
	var b := Button_.new()
	b.text_mm = text_mm
	b.pressed.connect(act)
	add_child(b)
	return b


## A row of buttons across the panel, `high` mm, with their shares of the width.
func row(buttons: Array, top: float, high: float, shares: Array) -> void:
	var whole: float = shares.reduce(func(sum, s): return sum + s, 0.0)
	var room := panel.size.x - GAP * mm * (buttons.size() - 1)
	var x := panel.position.x
	for i in buttons.size():
		var wide: float = room * shares[i] / whole
		buttons[i].put(Rect2(x, top, wide, high * mm), mm)
		x += wide + GAP * mm


func class_name_of(id: int) -> String:
	var data: Array = ClassTexts.CLASS_DATA_HU if hungarian else ClassTexts.CLASS_DATA_EN
	return str(data[id]["name"]) if id >= 0 and id < data.size() else word("Hero", "Hős")


func stats_text(stats: Dictionary) -> String:
	var parts := PackedStringArray()
	for i in 4:
		parts.append("%s %d" % [STAT_NAMES[1 if hungarian else 0][i], int(stats.get(STAT_KEYS[i], 0))])
	return "   ".join(parts)


## Words over the scene, its last line `above` px over the bottom of `free`: [[text, mm, colour, in one line], ...].
func _draw_caption(blocks: Array, above := 0.0) -> void:
	var font := UiTheme.font()
	var y := free.end.y - mm - above
	for i in range(blocks.size() - 1, -1, -1):
		var text := str(blocks[i][0])
		if text == "":
			continue
		var px := text_px(text, blocks[i][1], free.size.x - mm * 1.5 if blocks[i].size() > 3 else 0.0)
		var tall := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, free.size.x - mm, px).y
		var from := Vector2(free.position.x + mm, y - tall + font.get_ascent(px))
		draw_multiline_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, free.size.x - mm, px, -1, maxi(roundi(px * 0.22), 3), Color(0, 0, 0, 0.9))
		draw_multiline_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, free.size.x - mm, px, -1, blocks[i][2])
		y -= tall + 0.6 * mm


func _draw() -> void:
	var dark := shade()
	draw_rect(Rect2(dark.x, 0, dark.y - dark.x, size.y), SHADE)
	write(title, Vector2(panel.position.x + mm, panel.position.y + HEADER / 2.0 * mm), MENU_HEAD, UiTheme.GOLD_ACTIVE, close.position.x - panel.position.x - 2.0 * mm)
