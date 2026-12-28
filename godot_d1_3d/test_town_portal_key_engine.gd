extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). The T key (Town Portal, plan item 141): with a mouse the scroll used to ask for a place
# with the aiming cursor, which was taken away again at once, so nothing opened. Now a portal opens beside the hero, by
# spell or by scroll, wherever the mouse is; the spell on the right mouse button stays what it was.
# needs-local: godot_d1_3d/bin

const PORTAL_SCROLL := 27     # IDI_PORTAL
const PORTAL_SPELL := 7
const PORTAL := 6             # MissileGraphicID::TownPortal
const SPELL := 1


func _init() -> void:
	_check(start(1), "a new Warlock in the Cathedral")
	dev(GOD, 0)
	for i in 3:
		dev(GIVE, PORTAL_SCROLL)
	var before := _scrolls()
	_check(before == 3 and not _portal_open(), "three scrolls, no portal yet (%d)" % before)
	_check(not _only_moved(Vector2i(0, 0)), "a control: the mouse alone opens none")
	_check(_opens("a scroll, the mouse on the ground"), "it opens")
	_check(_scrolls() == before - 1, "one scroll is gone (%d left)" % _scrolls())
	_check(bridge.get_cursor_id() == 1, "the cursor is the hand (%d)" % bridge.get_cursor_id())
	_check(warp(2), "a level down")
	_move_mouse(Vector2i(20, 20))
	_check(_opens("a scroll, the mouse in a far corner of the screen"), "it opens beside him")
	_check(_scrolls() == before - 2, "one more is gone (%d left)" % _scrolls())
	dev(LEARN, PORTAL_SPELL * 100 + 1)
	_check(warp(3), "and another")
	dev(GOD, 0)                # off again: with it every spell is free
	var right := _right_button()
	_check(not bridge.get_town_portal_summary()["can_cast_spell"], "he knows the spell and has no mana for it")
	_check(_opens("spell known, no mana: a scroll"), "it opens")
	_check(_scrolls() == before - 3, "the last one is gone (%d left)" % _scrolls())
	_check(_right_button() == right, "the right mouse button keeps its spell %s %s" % [right, _right_button()])
	_check(warp(4), "and the last")
	bridge.use_smart_town_portal()
	_check(not _until(_portal_open, 1200), "no scroll and no mana: none opens")
	finish()


func _opens(how: String) -> bool:
	_move_mouse_if_unset()
	bridge.use_smart_town_portal()
	if not _until(_portal_open, 3000):
		print("  %s: no portal, cursor %d" % [how, bridge.get_cursor_id()])
		return false
	var at := _portal()
	print("  %s: hero %s, portal %s" % [how, hero(), at])
	OS.delay_msec(300)
	return steps(at, hero()) <= 2


var _moved := false

func _move_mouse(at: Vector2i) -> void:
	_moved = true
	bridge.send_input(1, 0, 0, at.x, at.y)
	OS.delay_msec(150)


func _move_mouse_if_unset() -> void:
	if not _moved:
		var h := hero() + Vector2i(1, 1)
		_move_mouse(bridge.map_world_to_screen(Vector2((h.x - h.y) * 32.0, (h.x + h.y) * 16.0 + 16.0)))


func _only_moved(at: Vector2i) -> bool:
	_move_mouse(at)
	_moved = false
	return _until(_portal_open, 300)


func _portal() -> Vector2i:
	for m in bridge.get_active_missiles():
		if int(m["type"]) == PORTAL:
			return Vector2i(m["tile_x"], m["tile_y"])
	return Vector2i(-1, -1)


func _portal_open() -> bool:
	return _portal().x >= 0


func _scrolls() -> int:
	return int(bridge.get_town_portal_summary()["scroll_count"])


func _right_button() -> Array:
	return [bridge.get_player_spell(), bridge.get_player_spell_type()]
