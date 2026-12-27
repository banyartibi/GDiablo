extends "res://scripts/ui/touch/touch_pane.gd"

## After a crash the next start shows this first (plan item 104): what the player can send, to be photographed or copied.

signal done
signal test_asked                  # picture_test.gd

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const LastRun = preload("res://scripts/platform/last_run.gd")

const WIDEST := 140.0              # mm
const HEADER := 7.0
const LINE_MM := 2.9
const SMALL_LINE_MM := 2.4
const TEXT_MM := 2.1
const SMALL_MM := 1.5
const BUTTON := 9.0
const GAP := 0.8
const GROUND := Color(0.02, 0.018, 0.024)
const DIM := Color("9a8f78")

var report := {}
var hungarian := GameLanguage.hungarian()
var copy := Button_.new()
var try_picture := Button_.new()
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
	copy.text = word("Copy", "Másolás")
	copy.lit = true
	copy.pressed.connect(func():
		put_on_clipboard.call(LastRun.text(report, false))
		copy.text = word("Copied", "Kimásolva")
		copy.queue_redraw())
	go_on.text = word("Continue", "Tovább")
	go_on.pressed.connect(leave)
	try_picture.text = word("Picture Test", "Képpróba")
	try_picture.pressed.connect(test_asked.emit)
	for b in [copy, try_picture, go_on]:
		b.text_mm = 2.8
		add_child(b)


func word(english: String, in_hungarian: String) -> String:
	return in_hungarian if hungarian else english


func leave() -> void:
	LastRun.report = {}
	done.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		leave()


func _process(_delta: float) -> void:
	if not _placed_by_hand and get_viewport_rect().size != _screen:
		_screen = get_viewport_rect().size
		var glass := Layout.glass(_screen)
		_put(_screen, glass[0], glass[1])


func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_placed_by_hand = true
	_put(screen, px_mm, safe)


func _put(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	mm = Layout.menu(screen, px_mm, safe)["mm"]
	var room := (safe if safe.has_area() else Rect2(Vector2.ZERO, screen)).grow(-2.0 * mm)
	var box := Vector2(minf(room.size.x, WIDEST * mm), room.size.y)
	_box = Rect2(room.get_center() - box / 2.0, box)
	var wide := (_box.size.x - 2.0 * GAP * mm) / 3.0
	for i in 3:
		[copy, try_picture, go_on][i].put(Rect2(_box.position.x + i * (wide + GAP * mm), _box.end.y - BUTTON * mm, wide, BUTTON * mm), mm)
	queue_redraw()


func _lines() -> PackedStringArray:
	return LastRun.text(report, hungarian).split("\n")


## The small lines take what is left between the heading and the buttons.
func _small_line() -> float:
	var top := _box.position.y + (HEADER + GAP + 2.0 * LINE_MM) * mm
	return minf(SMALL_LINE_MM * mm, (_box.end.y - (BUTTON + GAP) * mm - top) / maxi(_lines().size(), 1))


func text_end() -> float:
	return _box.position.y + (HEADER + GAP + 2.0 * LINE_MM) * mm + _lines().size() * _small_line()


func _draw() -> void:
	letters = UiTheme.font()
	draw_rect(Rect2(Vector2.ZERO, size), GROUND)
	var x := _box.position.x
	write(word("The Game Stopped Last Time", "Legutóbb leállt a játék"), Vector2(x, _box.position.y + HEADER / 2.0 * mm), 3.4, UiTheme.GOLD_ACTIVE, _box.size.x)
	letters = _plain
	var y := _box.position.y + (HEADER + GAP + LINE_MM / 2.0) * mm
	write(word("Send this to whoever gave you the game: a photo of the screen, or Copy and paste it into a message.",
		"Küldd el annak, akitől a játékot kaptad: fotózd le a képernyőt, vagy nyomd meg a Másolást, és illeszd be egy üzenetbe."), Vector2(x, y), TEXT_MM, UiTheme.TEXT, _box.size.x)
	y = _box.position.y + (HEADER + GAP + 2.0 * LINE_MM) * mm
	var step := _small_line()
	var lines := _lines()
	for i in lines.size():
		write(lines[i], Vector2(x, y + step * (i + 0.5)), minf(SMALL_MM, step / mm * 0.75), UiTheme.TEXT if i < 4 else DIM, _box.size.x)
