extends Control

## What the fight tells the player without being touched: the enemy at the top, the experience along the lower edge and the
## hero's level over it, worn items under the minimap, and the red edge of low life.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const UiDurability = preload("res://scripts/ui/components/ui_durability.gd")
const TouchPart = preload("res://scripts/ui/touch/touch_part.gd")

const LOW := 0.30            # of the life
const VERY_LOW := 0.15
const BEAT_MS := 1000.0      # one beat of the edge, half of it with very little life
const ENEMY_WIDE := 34.0     # mm
const EDGE_DEEP := 7.5
const XP_HIGH := 0.7
const LEVEL_SIZE := 1.7

var enemy_name := ""
var enemy_line := ""
var enemy_part := 0.0
var xp_part := 0.0
var level_text := ""
var worn: Array = []         # [name, in great need]
var aside := false:          # something else needs the enemy's place
	set(v):
		if v != aside:
			aside = v
			_text.queue_redraw()
var clock := Callable()

var _enemy_color := UiTheme.TEXT
var _life_part := 1.0
var _mm := 17.6
var _screen := Vector2.ZERO
var _potions := 0.0
var _worn_at := Vector2.ZERO
var _text: TouchPart = null
var _edge := Control.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.modulate.a = 0.0
	_edge.draw.connect(_draw_edge)
	add_child(_edge)
	_text = TouchPart.new()
	_text.draw.connect(_draw_texts)
	add_child(_text)


## `map`: the minimap's place; the worn items stand under it. `potions`: where the potions begin; the hero's level ends before.
func put(screen: Vector2, px_mm: float, map: Rect2, potions: float) -> void:
	_screen = screen
	_potions = potions
	_mm = px_mm
	_text.mm = px_mm
	_worn_at = Vector2(map.end.x, map.end.y + 1.5 * px_mm)
	_edge.queue_redraw()
	_text.queue_redraw()


func set_target(summary: Dictionary) -> void:
	enemy_name = str(summary.get("name", "")) if summary.get("has_target", false) else ""
	enemy_part = clampf(float(summary.get("hp", 0)) / maxf(float(summary.get("max_hp", 1)), 1.0), 0.0, 1.0)
	var immunes := str(summary.get("immunes", ""))
	enemy_line = "   ".join([tr(str(summary.get("class_name", ""))), tr("Immune: ") + GameLanguage.all(immunes) if immunes != "" else ""].filter(func(s): return s != ""))
	_enemy_color = UiTheme.OWN_DEMON if summary.get("is_own", false) else UiTheme.GOLD_ACTIVE if summary.get("is_unique", false) else (Color("8fb0ff") if summary.get("is_champion", false) else UiTheme.TEXT)
	_text.queue_redraw()


func set_xp(level: int, xp: int, next_xp: int) -> void:
	level_text = tr("Level %d") % level
	xp_part = clampf(float(xp) / next_xp, 0.0, 1.0) if next_xp > 0 else 0.0
	_text.queue_redraw()


func set_worn(warnings: Array) -> void:
	worn = warnings.map(func(w: Dictionary) -> Array:
		var i := int(w.get("icon_idx", 0))
		return [UiDurability.NAMES[i] if i >= 0 and i < UiDurability.NAMES.size() else "Item", int(w.get("status", 0)) >= 2])
	_text.queue_redraw()


func set_life(hp: int, max_hp: int) -> void:
	_life_part = float(hp) / max_hp if max_hp > 0 else 1.0
	if hp <= 0:
		_edge.modulate.a = 0.0


## The place of the hero's level, in px of the screen: as on the PC, in the middle over the line of experience, or as near
## to it as the potions allow.
func level_rect() -> Rect2:
	var px := _text.text_px(level_text, LEVEL_SIZE)
	var size := Vector2(_text.letters.get_string_size(level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, px * 1.1)
	return Rect2(Vector2(minf((_screen.x - size.x) / 2.0, _potions - _mm - size.x), _screen.y - (XP_HIGH + 0.4) * _mm - size.y), size)


## How strongly the edge shows now, 0 to 1.
func danger() -> float:
	return _edge.modulate.a


func tick() -> void:
	var a := 0.0
	if _life_part > 0.0 and _life_part < LOW:
		var beat := BEAT_MS * (0.5 if _life_part < VERY_LOW else 1.0)
		a = 0.55 - 0.45 * cos(TAU * fposmod(float(clock.call()), beat) / beat)
	if a != _edge.modulate.a:
		_edge.modulate.a = a


# Four strips that fade inwards: far fewer pixels than a picture over the whole screen.
func _draw_edge() -> void:
	var deep := EDGE_DEEP * _mm
	var outer := [Vector2.ZERO, Vector2(_screen.x, 0), _screen, Vector2(0, _screen.y)]
	var inner := [Vector2(deep, deep), Vector2(_screen.x - deep, deep), _screen - Vector2(deep, deep), Vector2(deep, _screen.y - deep)]
	var red := Color(0.66, 0.02, 0.02, 0.55)
	for i in 4:
		var k := (i + 1) % 4
		_edge.draw_polygon(PackedVector2Array([outer[i], outer[k], inner[k], inner[i]]), PackedColorArray([red, red, Color(red, 0.0), Color(red, 0.0)]))


func _draw_texts() -> void:
	var line := Rect2(0, _screen.y - XP_HIGH * _mm, _screen.x, XP_HIGH * _mm)
	_text.draw_rect(line, Color(0.02, 0.02, 0.02, 0.75))
	_text.draw_rect(Rect2(line.position, Vector2(line.size.x * xp_part, line.size.y)), UiTheme.XP_FILL)
	for i in range(1, 10):
		_text.draw_rect(Rect2(line.size.x * i / 10.0 - 1.0, line.position.y, 2.0, line.size.y), Color(0, 0, 0, 0.6))
	if level_text != "":
		_text.draw_text(level_text, level_rect().get_center(), LEVEL_SIZE, UiTheme.TEXT)

	if enemy_name != "" and not aside:
		var centre := _screen.x / 2.0
		_text.draw_text(enemy_name, Vector2(centre, 3.4 * _mm), 2.6, _enemy_color)
		var bar := Rect2(centre - ENEMY_WIDE * _mm / 2.0, 5.4 * _mm, ENEMY_WIDE * _mm, 1.7 * _mm)
		_text.draw_rect(bar.grow(0.25 * _mm), Color(0.02, 0.02, 0.02, 0.80))
		_text.draw_rect(Rect2(bar.position, Vector2(bar.size.x * enemy_part, bar.size.y)), UiTheme.LIFE_TOP)
		_text.draw_rect(Rect2(bar.position, Vector2(bar.size.x * enemy_part, bar.size.y * 0.35)), Color(1, 1, 1, 0.16))
		_text.draw_rect(bar.grow(0.25 * _mm), UiTheme.GOLD, false, 0.14 * _mm)
		if enemy_line != "":
			_text.draw_text(enemy_line, Vector2(centre, 8.7 * _mm), 1.7, UiTheme.KEY_TEXT)

	var x := _worn_at.x
	for w in worn:
		var color := Color("ff4a3a") if w[1] else Color("ffd24a")
		var wide := UiTheme.font().get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(1.7 * _mm)).x + 1.8 * _mm
		var box := Rect2(x - wide, _worn_at.y, wide, 3.2 * _mm)
		_text.draw_rect(box, Color(0.03, 0.03, 0.04, 0.80))
		_text.draw_rect(box, color, false, 0.16 * _mm)
		_text.draw_text(w[0], box.get_center(), 1.7, color)
		x -= wide + 0.8 * _mm
