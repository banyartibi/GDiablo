extends "res://scripts/ui/touch/touch_part.gd"

## Where the stairs lead (plan item 108): while the big button would take them, their words stand at the top in the middle,
## under the enemy when one is shown there. They are the engine's own ("Up to level 12", "Town Portal"); while its line has
## a monster's name, they come from the stairs themselves.

const GameLanguage = preload("res://scripts/ui/game_language.gd")

const SIZE_MM := 2.6
const TOP_MM := 3.6          # the middle of the words; an enemy has the same place (touch_status.gd)
const UNDER_ENEMY_MM := 12.0
const NEST := 17             # Hellfire's levels in the engine's count
const CRYPT := 21

var text := ""

var _bridge: Object = null
var _cell := Vector2i(-1, -1)


func setup(bridge: Object) -> void:
	_bridge = bridge
	visible = false


func hit(_p: Vector2) -> bool:
	return false


## Once a frame. `on`: the big button shows the stairs; `cell`: theirs; `enemy`: one is shown at the top.
func follow(on: bool, cell: Vector2i, enemy: bool, screen: Vector2) -> void:
	var said := _said(cell) if on else ""
	visible = said != ""
	if not visible:
		_cell = Vector2i(-1, -1)
		return
	_cell = cell
	var place := Vector2(screen.x / 2.0, (UNDER_ENEMY_MM if enemy else TOP_MM) * mm)
	if said != text or place != at:
		text = said
		at = place
		queue_redraw()


## What the words cover, in px of the screen.
func box() -> Rect2:
	var px := text_px(text, SIZE_MM)
	var size := Vector2(letters.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 3.0 * mm, px * 1.6)
	return Rect2(at - size / 2.0, size)


func _said(cell: Vector2i) -> String:
	var info: Dictionary = _bridge.get_hover_item_info() if _bridge.has_hover_item() else {}
	if not info.is_empty() and not info.get("is_monster", false):
		return str(info.get("name", ""))
	if cell == _cell:
		return text              # the same stairs: they lead where they did
	for t: Dictionary in _bridge.get_level_triggers():
		if Vector2i(t["x"], t["y"]) == cell:
			return words(_bridge.get_current_level(), t)
	return ""


## The engine's words for a way out of a level (levels/trigs.cpp); "" for those that only it can name. `trigger`: one of
## get_level_triggers(), its "msg" the engine's interface_mode.
static func words(level: int, trigger: Dictionary) -> String:
	match int(trigger["msg"]):
		0:
			if level == 15:
				return GameLanguage.say("Down to Diablo")
			if level >= CRYPT:
				return GameLanguage.say("Down to Crypt level %d") % (level - CRYPT + 2)
			return GameLanguage.say("Down to level %d") % (level - NEST + 2 if level >= NEST else level + 1)
		1:
			if level in [1, NEST, CRYPT]:
				return GameLanguage.say("Up to town")
			if level > CRYPT:
				return GameLanguage.say("Up to Crypt level %d") % (level - CRYPT)
			return GameLanguage.say("Up to Nest level %d") % (level - NEST) if level > NEST else GameLanguage.say("Up to level %d") % (level - 1)
		6:
			return GameLanguage.say("Up to town")
	return ""


func _draw() -> void:
	var plate := box()
	draw_rect(plate, Color(0.03, 0.03, 0.04, 0.72))
	draw_rect(plate, Color(UiTheme.GOLD, 0.7), false, 0.12 * mm)
	draw_text(text, at, SIZE_MM, UiTheme.GOLD_ACTIVE)
