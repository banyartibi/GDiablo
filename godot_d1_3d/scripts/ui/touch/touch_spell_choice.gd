extends "res://scripts/ui/touch/touch_part.gd"

## Which spell one of the skills round the main button is: a sheet over the fight with every spell the hero has, in cells a thumb hits. While
## it is open every finger is its own. A finger on a cell shows the name; lifting takes it; anywhere else closes.

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const Skill = preload("res://scripts/ui/touch/touch_skill.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const CELL := 9.0            # mm
const GAP := 1.0
const PAD := 2.0
const TITLE := 5.0
const ROWS := 5              # what a phone has room for
const COLUMNS := 6

var slot := 0
var sheet := Rect2()
var cells: Array[Rect2] = []

var _bridge: Object = null
var _spells: Array = []
var _ready_spell := [-1, -1]       # the right button's
var _under := -1
var _screen := Vector2.ZERO


func setup(bridge: Object) -> void:
	_bridge = bridge
	visible = false


func fit(screen: Vector2, px_mm: float) -> void:
	_screen = screen
	mm = px_mm
	_arrange()


func set_spells(spells: Array, ready: Array) -> void:
	_spells = spells
	_ready_spell = ready
	_arrange()


func open(p_slot: int) -> void:
	slot = p_slot
	_under = -1
	visible = true
	queue_redraw()


func close() -> void:
	visible = false


func hit(_p: Vector2) -> bool:
	return true


func press(p: Vector2) -> void:
	drag(p)


func drag(p: Vector2) -> void:
	var under := -1
	for i in cells.size():
		if cells[i].grow(GAP * mm / 2.0).has_point(p):
			under = i
	if under != _under:
		_under = under
		queue_redraw()


func release(p: Vector2) -> void:
	drag(p)
	if _under >= 0:
		var s: Dictionary = _spells[_under]
		_bridge.bind_spell_hotkey(int(s["id"]), int(s["type"]), slot)
	close()


func cancel() -> void:
	close()


func title() -> String:
	if _under < 0:
		return tr("Choose skill %d") % (slot + 1)
	var s: Dictionary = _spells[_under]
	for price in ["life", "mana"]:
		if int(s.get(price + "_cost", 0)) > 0:
			return tr("%s - %d " + price) % [s["name"], s[price + "_cost"]]
	return str(s["name"])


## The numbers of the places where this spell is.
func marks(spell: Dictionary) -> String:
	return " ".join(range(Layout.SKILLS).filter(func(i): return Skill.on_place(i, [spell], _ready_spell) == spell).map(func(i): return str(i + 1)))


func _arrange() -> void:
	if _screen == Vector2.ZERO:
		return
	var n := maxi(_spells.size(), 1)
	var columns := maxi(COLUMNS, ceili(float(n) / ROWS))
	var rows := ceili(float(n) / columns)
	var step := CELL + GAP
	var size_mm := Vector2(columns * step - GAP + 2.0 * PAD, rows * step - GAP + 2.0 * PAD + TITLE)
	var u := minf(mm, minf(_screen.x / size_mm.x, _screen.y / size_mm.y) * 0.97)
	sheet = Rect2((_screen - size_mm * u) / 2.0, size_mm * u)
	cells.clear()
	for i in _spells.size():
		cells.append(Rect2(sheet.position + Vector2(PAD + (i % columns) * step, PAD + TITLE + (i / columns) * step) * u, Vector2.ONE * CELL * u))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen), Color(0, 0, 0, 0.35))
	var style := UiTheme.panel_style()
	style.set_corner_radius_all(roundi(1.2 * mm))
	style.bg_color.a = 0.92
	draw_style_box(style, sheet)
	draw_text(title(), Vector2(sheet.get_center().x, sheet.position.y + (PAD + TITLE / 2.0 - 0.6) * mm), 2.8, UiTheme.TEXT)
	for i in cells.size():
		var s: Dictionary = _spells[i]
		var here := marks(s)
		var box := UiTheme.slot_style(i == _under or str(slot + 1) in here)
		draw_style_box(box, cells[i])
		var tex: Texture2D = IconProvider.spell_icon(_bridge, int(s["id"]), int(s["type"]))
		if tex != null:
			draw_texture_rect(tex, cells[i].grow(-0.4 * mm), false)
		if here != "":
			draw_text(here, cells[i].position + Vector2(0.5 + 0.9 * here.length(), 1.5) * mm, 2.2, UiTheme.GOLD_ACTIVE)
