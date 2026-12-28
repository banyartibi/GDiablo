extends "res://scripts/ui/touch/touch_small.gd"

## A Warlock's demons beside the hero's button (plan item 122): "bound/limit" at a demon's head, faded while none is bound.
## The ring is the life of his own demon, which the numbers do not count; no ring: it is dead or not called. A tap opens the
## hero's page, where all their numbers are.

const LOOK_MS := 200
const RING := Color("c8402c")
const RING_BACK := Color(0.05, 0.03, 0.02, 0.8)

var bridge: Object = null
var words := ""              # empty: this hero has no pact
var faint := false
var own := 0.0               # of its whole life
var badge := true            # it writes its words itself

var _looked := -LOOK_MS


## Whether there is anything to show. The engine is asked a few times in a second.
func there() -> bool:
	var now := Time.get_ticks_msec()
	if now - _looked >= LOOK_MS:
		_looked = now
		show_pact(bridge.get_pact_state() if bridge.has_method("get_pact_state") else {})
	return words != ""


func show_pact(pact: Dictionary) -> void:
	var bound: int = pact.get("bound", []).size()
	var new_words := "%d/%d" % [bound, pact.get("limit", 0)] if not pact.is_empty() else ""
	var new_own := 0.0
	if bool(pact.get("demon_alive", false)):
		new_own = clampf(float(pact.get("demon_hp", 0)) / maxf(float(pact.get("demon_max_hp", 0)), 1.0), 0.0, 1.0)
	if new_words == words and is_equal_approx(new_own, own):
		return
	words = new_words
	own = new_own
	faint = bound == 0
	queue_redraw()


## The mouse is over it (the PC's sign, ui_demons.gd).
func light(on: bool) -> void:
	_set_held(on)


func _draw() -> void:
	draw_glass(_held)
	if own > 0.0:
		var r := radius - 0.35 * mm
		draw_arc(at, r, 0.0, TAU, 48, RING_BACK, 0.6 * mm, true)
		draw_arc(at, r, -PI / 2.0, -PI / 2.0 + TAU * own, 48, RING, 0.45 * mm, true)
	Glyphs.draw(self, "demon", at - Vector2(0, 0.12) * radius, radius * 0.56, 0.35 if faint else 1.0)
	if badge:
		draw_badge(words, at + Vector2(0.42, 0.90) * radius, UiTheme.COUNT_TEXT if not faint else Color(UiTheme.COUNT_TEXT, 0.55))
