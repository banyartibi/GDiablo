extends "res://scripts/ui/touch/touch_pane.gd"

## Over the engine's videos on the phone (plan item 88, stage 4): a tap only says how to skip one, holding skips it. It
## stands in video_screen.gd and is there while a video plays; touch_hud.gd gives it the fingers.

signal skipped

const HOLD_MS := 700
const HINT_MS := 2000
const RING := 9.0              # mm, its radius: it is seen round a thumb
const WIDTH := 1.0

var bridge: Object = null
var hint := ""

var _finger := -1
var _at := Vector2.ZERO
var _since := 0
var _done := false              # this finger has skipped one; the next video waits for the next finger
var _hint_until := 0


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(func(): if not is_visible_in_tree(): forget())


func forget() -> void:
	_finger = -1
	_done = false
	hint = ""
	queue_redraw()


## How far the finger's ring is round, 0 to 1.
func held() -> float:
	return clampf((Time.get_ticks_msec() - _since) / float(HOLD_MS), 0.0, 1.0) if _finger >= 0 and not _done else 0.0


## True for everything that is a finger; the engine gets none of it, so no tap skips anything.
func take(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		if event.index == _finger:
			_at = event.position
	elif event is InputEventMouseButton:
		if event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:      # on the PC, to try it
			_touch(0, event.position, event.pressed)
	else:
		return false
	return true


func _touch(finger: int, at: Vector2, down: bool) -> void:
	if down and _finger < 0:
		_finger = finger
		_at = at
		_since = Time.get_ticks_msec()
		_done = false
		_hint_until = _since + HINT_MS
		var hu := bridge != null and str(bridge.get_language_code()).to_lower().begins_with("hu")
		hint = "Az átugráshoz tartsd nyomva" if hu else "Hold to skip"
	elif not down and finger == _finger:
		_finger = -1
	queue_redraw()


func _process(_delta: float) -> void:
	if hint == "" and _finger < 0:
		return
	if held() >= 1.0:
		_done = true
		hint = ""
		skipped.emit()
	if hint != "" and Time.get_ticks_msec() >= _hint_until:
		hint = ""
	queue_redraw()


func _draw() -> void:
	if hint != "":
		draw_text(hint, Vector2(size.x / 2.0, size.y - 7.0 * mm), 2.8, UiTheme.TEXT)
	var turn := held() * TAU
	if turn > 0.0:
		draw_arc(_at, RING * mm, 0.0, TAU, 64, Color(0, 0, 0, 0.55), (WIDTH + 0.5) * mm, true)
		draw_arc(_at, RING * mm, -TAU / 4.0, turn - TAU / 4.0, 64, UiTheme.GOLD_ACTIVE, WIDTH * mm, true)
