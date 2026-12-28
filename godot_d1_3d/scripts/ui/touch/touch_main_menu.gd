extends "res://scripts/ui/touch/touch_menu_pane.gd"

## The phone's main menu: four entries for a thumb on the left, the scene with the campfire on the right. No multiplayer on a
## phone yet, so it is not offered.

signal chosen(what: StringName)        # &"single", &"settings", &"credits", &"exit"

const WIDE := 46.0                 # mm
const SHARE := 0.39                # of the width, at most: the heroes at the fire stay in sight
const ENTRY := 11.0
const NAME := 7.0
const UNDER := 3.0
const VERSION := 1.7               # the letters of the line at the bottom
const ENTRIES := [[&"single", "Single Player"], [&"settings", "Settings"], [&"credits", "Credits"], [&"exit", "Exit"]]

var hellfire := true:
	set(v):
		hellfire = v
		queue_redraw()
var entries: Array[Button_] = []
var version := ""                  # the PC's line at the bottom left (main_menu.gd footer_text())


func _init() -> void:
	super()
	close.visible = false
	for e in ENTRIES:
		entries.append(add_button(chosen.emit.bind(e[0]), 3.8))
	apply_localization()


func apply_localization() -> void:
	for i in ENTRIES.size():
		entries[i].text = tr(ENTRIES[i][1])


func _arrange() -> void:
	# this one stands at the left: the PC's menu shows the church on the right
	var wide := minf(WIDE * mm, (panel.end.x - free.position.x) * SHARE)
	var high := (NAME + UNDER + ENTRY * 4.0 + GAP * 4.0) * mm
	panel = Rect2(free.position.x + mm, free.position.y + maxf((free.size.y - high) / 2.0, 0.0), wide, high)
	var top := panel.position.y + (NAME + UNDER + GAP) * mm
	for b in entries:
		b.put(Rect2(panel.position.x, top, panel.size.x, ENTRY * mm), mm)
		top += (ENTRY + GAP) * mm


func shade() -> Vector2:
	return Vector2(0.0, panel.end.x + 3.0 * mm)


## The version at the bottom, in the middle of the entries: a phone's round corner would cut it at the edge. Where the entries fill the
## height it stands right under them.
func version_place() -> Rect2:
	var px := text_px(version, VERSION, panel.size.x)
	var wide := letters.get_string_size(version, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var top := maxf(free.end.y - px, panel.end.y + 0.2 * mm)
	return Rect2(panel.get_center().x - wide / 2.0, top, wide, px)


func _draw() -> void:
	draw_rect(Rect2(0, 0, shade().y, size.y), SHADE)
	var middle := panel.get_center().x
	write("DIABLO", Vector2(middle, panel.position.y + NAME / 2.0 * mm), NAME, UiTheme.GOLD_ACTIVE, panel.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	write(("HELLFIRE  -  " if hellfire else "") + "DEFINITIVE EDITION", Vector2(middle, panel.position.y + (NAME + UNDER / 2.0) * mm), 2.2, UiTheme.TEXT, panel.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	write(version, version_place().get_center(), VERSION, DIM, panel.size.x, HORIZONTAL_ALIGNMENT_CENTER)
