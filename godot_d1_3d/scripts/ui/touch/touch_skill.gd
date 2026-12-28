extends "res://scripts/ui/touch/touch_part.gd"

## One of the five skills round the main button: on a PC keys 1-4 and the right mouse button. A tap: at the nearest enemy. Dragged off: aims, a
## mark on the floor shows where; back on the button cancels. Held still, or tapped while empty: choose another spell.

const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const STILL_MM := 3.0        # less than this is not dragging, and the button's middle cancels
const LONG_PRESS_MS := 450
const FARTHEST := 11.0       # cells: about what the screen shows

const RIGHT_BUTTON := 4      # the slot of the spell on the PC's right mouse button, the engine's RightButtonPlace

signal choose(slot: int)

enum Touching { NO, PRESSED, AIMING, DONE }

var slot := 0
var spell := {}
var usable := true
var aim_mark: Node2D = null
var clock := Callable()

var _bridge: Object = null
var _mana := 0
var _life := 0
var _touching := Touching.NO
var _down_at := Vector2.ZERO
var _finger := Vector2.ZERO
var _since := 0


func setup(bridge: Object, p_slot: int) -> void:
	_bridge = bridge
	slot = p_slot


## The spell on one of the five places, or {}. `ready` [id, type] is the right button's; a spell may stand there and on a key.
static func on_place(p_slot: int, spells: Array, ready: Array) -> Dictionary:
	for s: Dictionary in spells:
		if ([int(s["id"]), int(s["type"])] == ready) if p_slot == RIGHT_BUTTON else str(s.get("hotkey", "")) == "F%d" % (p_slot + 1):
			return s
	return {}


func set_spell(p_spell: Dictionary) -> void:
	spell = p_spell
	_refresh()


func set_mana(mana: int) -> void:
	if mana != _mana:
		_mana = mana
		_refresh()


func set_life(life: int) -> void:
	if life != _life:
		_life = life
		_refresh()


func _refresh() -> void:
	usable = spell.is_empty() or (_mana >= int(spell.get("mana_cost", 0)) and UiTheme.can_pay_life(_life, spell))
	queue_redraw()


## From the finger's way off the button, in mm, to cells from the hero, in the same direction on the screen. It grows
## faster than the way: fine near the hero, and the few millimetres to the screen's edge still reach far.
static func aim(off_mm: Vector2) -> Vector2:
	var cells := Vector2(off_mm.x / 64.0 + off_mm.y / 32.0, off_mm.y / 32.0 - off_mm.x / 64.0)
	var way := off_mm.length()
	return cells.normalized() * minf(0.6 * way + 0.05 * way * way, FARTHEST)


func press(p: Vector2) -> void:
	_touching = Touching.PRESSED
	_down_at = p
	_finger = p
	_since = clock.call()
	queue_redraw()


func drag(p: Vector2) -> void:
	_finger = p
	if _touching == Touching.PRESSED and p.distance_to(_down_at) > STILL_MM * mm and not spell.is_empty():
		_touching = Touching.AIMING
		queue_redraw()


func tick() -> void:
	if _touching == Touching.PRESSED and clock.call() - _since >= LONG_PRESS_MS:
		_touching = Touching.DONE
		queue_redraw()
		choose.emit(slot)
	if _touching == Touching.AIMING:
		if _aims():
			var hero := _hero()
			aim_mark.show_at(_cell(hero), hero)
		else:
			aim_mark.visible = false


func release(p: Vector2) -> void:
	_finger = p
	match _touching:
		Touching.PRESSED:
			if spell.is_empty():
				choose.emit(slot)
			else:
				_bridge.cast_at_nearest(slot)
		Touching.AIMING:
			if _aims():
				_bridge.cast_at_cell(slot, _cell(_hero()))
	cancel()


func cancel() -> void:
	if _touching == Touching.AIMING:
		aim_mark.visible = false
	_touching = Touching.NO
	queue_redraw()


func _aims() -> bool:
	return _finger.distance_to(at) > STILL_MM * mm


func _hero() -> Vector2:
	var p: Dictionary = _bridge.get_player_continuous_pos()
	return Vector2(p["tile_x"], p["tile_y"])


func _cell(hero: Vector2) -> Vector2i:
	return Vector2i((hero + aim((_finger - at) / mm)).round())


func _draw() -> void:
	draw_glass(_touching != Touching.NO)
	if spell.is_empty():
		var plus := radius * 0.26
		for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			draw_line(at - way * plus, at + way * plus, Color(RIM, 0.7), 0.3 * mm, true)
		return
	var tex: Texture2D = IconProvider.spell_icon(_bridge, int(spell["id"]), int(spell["type"]))
	if tex != null:
		draw_round_picture(tex, at, radius * 0.86, Color.WHITE if usable else Color(0.42, 0.42, 0.48, 0.65))
	draw_ring(at, radius * 0.87, Color(0, 0, 0, 0.6), 0.2 * mm)
	var life := int(spell.get("life_cost", 0))
	var cost := maxi(life, int(spell.get("mana_cost", 0)))
	if cost > 0:
		var paid := UiTheme.LIFE_TEXT if life > 0 else Color("9db8ff")
		draw_badge(str(cost), at + Vector2(0, radius * 0.92), paid if usable else Color("ff7a6a") if life == 0 else Color(paid, 0.45))
