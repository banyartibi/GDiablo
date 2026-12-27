extends "res://scripts/ui/touch/touch_pane.gd"

## The page of the picture test (picture_test.gd, plan item 104): draws one part after the other and then shows what
## became of them, to be copied. A phone whose driver fails ends the app here; at the next start the page goes on.

signal done

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const LastRun = preload("res://scripts/platform/last_run.gd")
const PictureTest = preload("res://scripts/platform/picture_test.gd")

const LINE_MM := 2.6
const BUTTON := 9.0
const HEADER := 7.0
const GROUND := Color(0.02, 0.018, 0.024)

var test: PictureTest = null
var part_s := 0.8                  # each part at least so long: a phone makes its programs for it while it is on
var part_frames := 20
var hungarian := GameLanguage.hungarian()
var stage: SubViewport = null
var copy := Button_.new()
var go_on := Button_.new()
var put_on_clipboard := func(text: String) -> void: DisplayServer.clipboard_set(text)

var _part := ""
var _clock := 0.0
var _frames := 0
var _picture := TextureRect.new()
var _plain := SystemFont.new()
var _box := Rect2()
var _screen := Vector2.ZERO
var _placed_by_hand := false


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_plain.font_names = PackedStringArray(["sans-serif"])
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	copy.text = word("Copy", "Másolás")
	copy.lit = true
	copy.pressed.connect(func():
		put_on_clipboard.call(LastRun.phone_text() + "\n" + test.text())
		copy.text = word("Copied", "Kimásolva"))
	go_on.text = word("Continue", "Tovább")
	go_on.pressed.connect(func():
		test.close()
		done.emit())
	for b in [copy, go_on]:
		b.text_mm = 2.8
		b.visible = false
		add_child(b)


func word(english: String, in_hungarian: String) -> String:
	return in_hungarian if hungarian else english


func _process(delta: float) -> void:
	if not _placed_by_hand and get_viewport_rect().size != _screen:
		_screen = get_viewport_rect().size
		var glass := Layout.glass(_screen)
		_put(_screen, glass[0], glass[1])
	if test != null and not copy.visible:
		_go(delta)


# One part, then an empty picture, then the next: so the log's last line is the part that ended the app.
func _go(delta: float) -> void:
	_clock += delta
	_frames += 1
	if stage == null:
		_part = test.next()
		if _part == "":
			copy.visible = true
			go_on.visible = true
			queue_redraw()
			return
		test.begin(_part)
		print("[picture] %s" % _part)
		stage = PictureTest.room(_part, Vector2i(_screen if _screen.x > 0.0 else Vector2(1280, 720)))
		add_child(stage)
		_picture.texture = stage.get_texture()
		_clock = 0.0
		_frames = 0
		queue_redraw()
	elif _clock >= part_s and _frames >= part_frames:
		test.passed(_part)
		_picture.texture = null
		stage.free()
		stage = null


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
	var high := _box.size.y - (HEADER + BUTTON + 1.6) * mm
	_picture.position = Vector2(_box.get_center().x, _box.position.y + (HEADER + 0.8) * mm)
	_picture.size = Vector2(_box.size.x / 2.0, high)
	queue_redraw()


func _draw() -> void:
	letters = UiTheme.font()
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	if test == null:
		return
	var x := _box.position.x
	write(word("Picture Test", "Képpróba"), Vector2(x, _box.position.y + HEADER / 2.0 * mm), 3.4, UiTheme.GOLD_ACTIVE)
	letters = _plain
	var y := _box.position.y + (HEADER + 0.8 + LINE_MM / 2.0) * mm
	var lines := PackedStringArray()
	if copy.visible:
		lines = test.text().split("\n")
	else:
		var all := test.parts()
		lines = PackedStringArray([word("If the game stops here, start it again: the test goes on by itself.", "Ha itt leáll a játék, indítsd el újra: a próba magától folytatódik."),
			"%d / %d: %s" % [all.find(_part) + 1, all.size(), _part]])
	var step := minf(LINE_MM * mm, (_box.end.y - (BUTTON + 0.8) * mm - y) / maxi(lines.size(), 1))
	for line in lines:
		write(line, Vector2(x, y), minf(1.7, step / mm * 0.75), UiTheme.TEXT, _box.size.x * (1.0 if copy.visible else 0.48))
		y += step
