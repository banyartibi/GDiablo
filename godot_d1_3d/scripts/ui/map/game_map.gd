extends CanvasLayer

## The map in the game (plan item 147, owner 2026-12-28): its key goes from nothing to the small map in the upper right corner,
## to the big one over the whole picture, and to nothing again. The engine keeps which one it is (DoAutoMap()), so a pad's
## button does the same. Both lie over the world and under the HUD. A phone has a small one of its own (touch_minimap.gd).

signal shown(on: bool)             # one of the two: the bar's button is lit

const Drawing = preload("res://scripts/ui/map/map_drawing.gd")
const MapLook = preload("res://scripts/ui/map/map_look.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")
const StoneArt = preload("res://scripts/ui/stone_art.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const SMALL := Vector2(232, 168)   # in the pixels of 900p, as the windows
const EDGE := 16.0
const RIM := 2.0                   # px at 1440p: the drawing goes on under the frame's inner edge
const SMALL_ACROSS := 9.0          # places, from its left to its right
const BIG_HALF := 24.0             # px at 1440p, at the engine's smallest scale: a level's width nearly fills the screen
const PHONE_HALF := 36.0           # the same on a phone, which has no key to enlarge it
const SMALLEST := 50.0             # AutoMapScale
const BACKING := Color(0.045, 0.038, 0.036)
const LEVEL_MS := 150              # how often it asks what he has seen; the rest is asked in every picture
const LETTER := 17.0               # px at 1440p
const PHONE_LETTER := 36.0

var bridge: Object = null
var hud: Object = null             # hud_root.gd: its windows at the right take the small map's place
var touch := false
var clock := func() -> int: return Time.get_ticks_msec()

var big := Drawing.new()
var small := Drawing.new()
var frame := Control.new()         # of the small one
var words := Label.new()           # of the big one
var name_plate := Label.new()      # of the small one
var _shade := ColorRect.new()
var _rim := Control.new()
var _k := 1.0
var _asked := -LEVEL_MS
var _was := false
var _clear := -1
var _screen := Vector2.ZERO


func _init() -> void:
	layer = 9                       # the HUD's is 10
	visible = false
	for c: Control in [_shade, big, words, frame]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	big.names = true
	for c: Control in [small, _rim, name_plate]:
		frame.add_child(c)
	frame.draw.connect(func() -> void: frame.draw_rect(Rect2(Vector2.ZERO, frame.size), Color(BACKING, MapLook.backing())))
	_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rim.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_rim.draw.connect(_draw_rim)
	for l: Label in [words, name_plate]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", UiTheme.font())
		l.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func setup(p_bridge: Object, p_hud: Object, on_phone: bool) -> void:
	bridge = p_bridge
	hud = p_hud
	touch = on_phone


## All sizes for a screen.
func place(screen: Vector2) -> void:
	if screen == _screen:
		return
	_screen = screen
	_k = StoneArt.scale_of(screen)
	for c: Control in [_shade, big]:
		c.position = Vector2.ZERO
		c.size = screen
	big.letter = roundi((PHONE_LETTER if touch else LETTER * 1.05) * _k)
	small.letter = roundi(LETTER * 0.88 * _k)
	var k := UiScale.of(screen)
	frame.size = (SMALL * k).round()
	frame.position = Vector2(screen.x - EDGE - frame.size.x, EDGE).round()
	var rim := roundf(RIM * _k)
	small.position = Vector2(rim, rim)
	small.size = frame.size - Vector2(rim, rim) * 2.0
	small.half = small.size.x / SMALL_ACROSS / 2.0
	name_plate.add_theme_font_size_override("font_size", roundi(LETTER * 0.94 * _k))
	name_plate.add_theme_constant_override("outline_size", roundi(4.0 * _k))
	name_plate.size = Vector2(small.size.x, roundf(26.0 * _k))
	name_plate.position = Vector2(rim, frame.size.y - rim - name_plate.size.y)
	words.add_theme_font_size_override("font_size", roundi(LETTER * 1.3 * _k))
	words.add_theme_constant_override("outline_size", roundi(5.0 * _k))
	words.size = Vector2(700.0 * _k, 80.0 * _k)
	words.position = Vector2(screen.x - words.size.x - 28.0 * _k, 22.0 * _k)
	_rim.size = frame.size
	frame.queue_redraw()
	_rim.queue_redraw()


func _process(_delta: float) -> void:
	if bridge == null:
		return
	place(get_viewport().get_visible_rect().size)
	follow()


## Once a picture.
func follow() -> void:
	var state: Dictionary = bridge.get_map_state() if bridge.is_game_running() else {}
	var is_big: bool = state.get("big", false)
	var is_small: bool = state.get("small", false) and not is_big and not touch
	if (is_big or is_small) != _was:
		_was = is_big or is_small
		_asked = -LEVEL_MS
		shown.emit(_was)
	is_small = is_small and _corner_is_free()
	visible = is_big or is_small
	if not visible:
		return
	if _clear != MapLook.clear:
		_dress()
	for c: Control in [_shade, big, words]:
		c.visible = is_big
	words.visible = is_big and not touch     # a phone says it under its small map
	frame.visible = is_small
	var on: Drawing = big if is_big else small
	var now: int = clock.call()
	if now - _asked >= LEVEL_MS:
		var level: Dictionary = bridge.get_map_level()
		if not level.is_empty():
			_asked = now
			on.show_level(level)
			_say(level["words"])
	if is_big:
		big.half = (PHONE_HALF if touch else BIG_HALF) * _k * float(state["scale"]) / SMALLEST
	on.show_state(state, state["middle"] if is_big else Drawing.own_place(state))


## As see-through as the player wants it.
func _dress() -> void:
	_clear = MapLook.clear
	_shade.color = Color(0, 0, 0, MapLook.shade())
	big.strength(MapLook.big_ground(), MapLook.lines())
	small.strength(MapLook.small_ground(), MapLook.lines())
	_rim.modulate.a = MapLook.lines()
	frame.queue_redraw()
	_rim.queue_redraw()


func _corner_is_free() -> bool:
	return hud == null or not (hud.panels.right != PanelManager.RIGHT_NONE or hud.message_log.visible)


func _say(lines: Array) -> void:
	var all := "\n".join(lines)
	if words.text != all:
		words.text = all
		name_plate.text = lines[0] if lines.size() < 3 else lines[-2]      # with others the game's name comes first


## Dark below, for the level's name, and the stone round it all.
func _draw_rim() -> void:
	var all := Rect2(Vector2.ZERO, _rim.size)
	var from := all.size.y - 46.0 * _k
	var none := Color(0, 0, 0, 0)
	var dark := Color(0, 0, 0, 0.85 * MapLook.backing())
	_rim.draw_polygon(PackedVector2Array([Vector2(0, from), Vector2(all.size.x, from), all.size, Vector2(0, all.size.y)]), PackedColorArray([none, none, dark, dark]))
	_rim.draw_style_box(StoneArt.nine("frame", _k), all)
