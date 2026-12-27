extends "res://scripts/ui/touch/touch_pane.gd"

## The page of the speed test (speed_test.gd, plan item 88, stage 5): one line and Stop over the level while it runs, for
## the level must be seen to be measured; then the numbers, to be copied. The fingers reach nothing under it.

signal done

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const LastRun = preload("res://scripts/platform/last_run.gd")
const SpeedTest = preload("res://scripts/platform/speed_test.gd")

const LINE_MM := 2.8
const BUTTON := 9.0
const HEADER := 7.0
const GROUND := Color(0.02, 0.018, 0.024)

var test: SpeedTest = null
var may_run := func() -> bool: return true   # false while the pause menu is still closing
var hungarian := GameLanguage.hungarian()
var stop := Button_.new()
var copy := Button_.new()
var go_on := Button_.new()
var put_on_clipboard := func(text: String) -> void: DisplayServer.clipboard_set(text)

var _plain := SystemFont.new()
var _box := Rect2()
var _screen := Vector2.ZERO
var _placed_by_hand := false


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_plain.font_names = PackedStringArray(["sans-serif"])
	stop.text = word("Stop", "Leállítás")
	stop.pressed.connect(func():
		test.put_back()
		done.emit())
	copy.text = word("Copy", "Másolás")
	copy.lit = true
	copy.pressed.connect(func():
		put_on_clipboard.call(LastRun.phone_text() + "\n" + test.text())
		copy.text = word("Copied", "Kimásolva"))
	go_on.text = word("Continue", "Tovább")
	go_on.pressed.connect(func(): done.emit())
	for b in [stop, copy, go_on]:
		b.text_mm = 2.8
		b.visible = b == stop
		add_child(b)


func _exit_tree() -> void:
	if test != null:
		test.put_back()


func word(english: String, in_hungarian: String) -> String:
	return in_hungarian if hungarian else english


func _process(delta: float) -> void:
	if not _placed_by_hand and get_viewport_rect().size != _screen:
		_screen = get_viewport_rect().size
		var glass := Layout.glass(_screen)
		_put(_screen, glass[0], glass[1])
	if test == null or copy.visible or not may_run.call():
		return
	var part := test.part()
	test.step(delta)
	if test.finished():
		stop.visible = false
		copy.visible = true
		go_on.visible = true
	if test.part() != part:
		queue_redraw()


func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_placed_by_hand = true
	_screen = screen
	_put(screen, px_mm, safe)


func _put(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	mm = Layout.menu(screen, px_mm, safe)["mm"]
	_box = (safe if safe.has_area() else Rect2(Vector2.ZERO, screen)).grow(-2.0 * mm)
	var wide := (_box.size.x - 0.8 * mm) / 2.0
	copy.put(Rect2(_box.position.x, _box.end.y - BUTTON * mm, wide, BUTTON * mm), mm)
	go_on.put(Rect2(_box.end.x - wide, _box.end.y - BUTTON * mm, wide, BUTTON * mm), mm)
	stop.put(Rect2(_box.get_center().x - 15.0 * mm, _box.position.y + 6.0 * mm, 30.0 * mm, BUTTON * mm), mm)
	queue_redraw()


func _draw() -> void:
	letters = UiTheme.font()
	if test == null:
		return
	if not copy.visible:
		letters = _plain
		var line := "%s %d / %d: %s" % [word("Speed Test", "Sebességpróba"), SpeedTest.PARTS.find(test.part()) + 1, SpeedTest.PARTS.size(), test.part()]
		draw_rect(Rect2(_box.get_center().x - 45.0 * mm, _box.position.y, 90.0 * mm, 5.0 * mm), Color(GROUND, 0.8))
		write(line, Vector2(_box.get_center().x - 44.0 * mm, _box.position.y + 2.5 * mm), 2.2, UiTheme.GOLD_ACTIVE, 88.0 * mm)
		return
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	write(word("Speed Test", "Sebességpróba"), Vector2(_box.position.x, _box.position.y + HEADER / 2.0 * mm), 3.4, UiTheme.GOLD_ACTIVE)
	letters = _plain
	var lines := test.text().split("\n")
	var y := _box.position.y + (HEADER + 0.8 + LINE_MM / 2.0) * mm
	var step := minf(LINE_MM * mm, (_box.end.y - (BUTTON + 0.8) * mm - y) / maxi(lines.size(), 1))
	for line in lines:
		write(line, Vector2(_box.position.x, y), minf(1.8, step / mm * 0.75), UiTheme.TEXT, _box.size.x)
		y += step
