extends "res://touch_test_kit.gd"

# Plan item 88, stage 3, task 6: talks, menus, speeches, gold and death under the thumb.

const GRISWOLD := ["-Welcome to the", "-Blacksmith's shop", "-Would you like to:", "Talk to Griswold", "Buy basic items", "Buy premium items", "Sell items", "Repair items", "Leave the shop"]
const WIRT := ["-Wirt the Peg-legged boy", "Talk to Wirt", "-I have something for sale,", "-but it will cost 50 gold", "-just to take a look.", "What have you got?", "Say goodbye"]


func _tests() -> void:
	await _test_rows()
	await _test_leave()
	await _test_text()
	await _test_gold_split()
	await _test_gold_withdraw()
	await _test_pause_menu()
	await _test_death()
	await _test_shapes()


# "-" before what is no choice.
func _talk(texts: Array, type := 2) -> void:
	bridge.modal = not texts.is_empty()
	bridge.modal_type = type
	bridge.rows = texts.map(func(t): return {"text": t.trim_prefix("-"), "enabled": not t.begins_with("-"), "selectable": not t.begins_with("-"), "price": 0})
	await _frames()
	bridge.take()


func _row(i: int) -> void:
	await _tap(touch.rows.list.row_rect(i).get_center())


func _esc() -> Array:
	return [["key", KEY_ESCAPE, true], ["key", KEY_ESCAPE, false]]


func _test_rows() -> void:
	await _talk(GRISWOLD)
	var rows = touch.rows
	_check(rows.is_visible_in_tree() and not touch.stick.is_visible_in_tree(), "a talk takes the glass")
	_check(rows.title == ["Welcome to the", "Blacksmith's shop", "Would you like to:"], "what no one can choose stands above: %s" % [rows.title])
	_check(rows.list.rows.map(func(r): return r["text"]) == GRISWOLD.slice(3), "the choices as rows")
	_check(rows.list.row_rect(0).size.y >= 8.0 * PX_MM - 0.1 and rows.list.size.y >= 6 * 8.0 * PX_MM - 0.1, "8 mm high, all six on the glass")
	await _row(1)
	_check(bridge.take() == [["row", 4]], "a tap is the engine's own row")
	await _talk(WIRT)
	_check(rows.list.rows.map(func(r): return r["text"]) == ["Talk to Wirt", "I have something for sale, but it will cost 50 gold just to take a look.", "What have you got?", "Say goodbye"],
		"lines of one sentence are one line")
	await _row(1)
	_check(bridge.take().is_empty(), "words are no button")
	await _row(2)
	_check(bridge.take() == [["row", 5]], "the row after them is still the right one")
	await _talk(["-Talk to Cain"] + range(20).map(func(i): return "Quest %d" % i) + ["Back"])
	var middle: Vector2 = rows.list.get_global_rect().get_center()
	await _pull(middle, middle - Vector2(0, 20 * PX_MM))
	_finger(middle - Vector2(0, 20 * PX_MM), false)
	await _frames()
	_check(rows.list.scrolled > 15 * PX_MM and bridge.take().is_empty(), "a long list goes with the finger, and that is no tap")
	await _talk(GRISWOLD)
	_check(rows.list.scrolled == 0.0, "the next talk begins at its top")


func _test_leave() -> void:
	await _talk(GRISWOLD)
	await _tap(touch.rows.close.get_global_rect().get_center())
	_check(bridge.take() == _esc(), "the cross is Esc")
	touch.back()
	await _frames()
	_check(bridge.take() == _esc(), "the back key too")
	await _talk(WIRT)
	await _tap(touch.rows.close.get_global_rect().get_center())
	_check(bridge.take() == [["row", 6]], "where a row says goodbye it is that row, as on the PC")
	await _talk([])
	_check(not touch.rows.is_visible_in_tree() and touch.stick.is_visible_in_tree(), "after it the fight controls are back")


func _test_text() -> void:
	bridge.modal = true
	bridge.qtext = range(40).map(func(i): return "Line %d of what Ogden has to say about it" % i)
	await _frames()
	var speech = touch.speech
	_check(speech.is_visible_in_tree() and speech.title == "Ogden" and speech.list.rows.size() == 40, "a speech with its speaker")
	bridge.take()
	var middle: Vector2 = speech.list.get_global_rect().get_center()
	await _pull(middle, middle - Vector2(0, 25 * PX_MM))
	_finger(middle - Vector2(0, 25 * PX_MM), false)
	await _frames()
	_check(speech.list.scrolled > 20 * PX_MM and bridge.take().is_empty(), "the finger scrolls it")
	await _tap(middle)
	_check(bridge.take() == [["dismiss"]], "a tap goes on")
	await _tap(Vector2(20, 1000))
	_check(bridge.take() == [["dismiss"]], "beside it too")
	await _tap(speech.close.get_global_rect().get_center())
	_check(bridge.take() == [["dismiss"]], "and the cross")
	touch.back()
	await _frames()
	_check(bridge.take() == [["dismiss"]], "and back")
	bridge.qtext = []
	await _talk([])


func _test_gold_split() -> void:
	await _open(0, PanelManager.RIGHT_INVENTORY)
	bridge.modal = true
	bridge.gold_dialog = {"open": true, "kind": 1, "max": 3000, "value": 0}
	await _frames()
	var gold = touch.gold
	_check(gold.is_visible_in_tree() and gold.value == 1500, "it begins in the middle (%d)" % gold.value)
	_check(touch.sheet.is_visible_in_tree(), "the bag stays behind it")
	bridge.take()
	var rail: Rect2 = gold.rail()
	await _tap(rail.position + Vector2(rail.size.x * 0.25, rail.size.y / 2.0))
	_check(absi(gold.value - 750) <= 10, "a tap on the rail (%d)" % gold.value)
	await _pull(rail.position + Vector2(rail.size.x * 0.25, rail.size.y / 2.0), rail.end + Vector2(200, 100))
	_check(gold.value == 3000, "the slider goes to the pile's value (%d)" % gold.value)
	_slide(rail.end, rail.position - Vector2(300, 0))
	await _frames()
	_check(gold.value == 1, "and down to 1 (%d)" % gold.value)
	_finger(rail.position, false)
	for glyph in ["plus", "plus", "minus"]:
		await _tap(_buttons(gold).filter(func(b): return b.glyph == glyph)[0].get_global_rect().get_center())
	_check(gold.value == 2, "one by one (%d)" % gold.value)
	_check(bridge.take().is_empty(), "nothing yet is the engine's")
	await _press(gold, "Split")
	_check(bridge.take() == [["gold", 2], ["gold_ok"], ["stow", false]], "Split: a new pile in the bag")
	bridge.gold_dialog = {}
	await _talk([])
	bridge.modal = true
	bridge.gold_dialog = {"open": true, "kind": 1, "max": 100, "value": 0}
	await _frames()
	_check(gold.value == 50, "the next time from the middle again (%d)" % gold.value)
	bridge.take()
	await _press(gold, "Drop")
	_check(bridge.take() == [["gold", 50], ["gold_ok"], ["stow", true]], "Drop: on the floor")
	await _tap(gold.close.get_global_rect().get_center())
	_check(bridge.take() == [["gold_cancel"]], "the cross leaves it")
	touch.back()
	await _frames()
	_check(bridge.take() == [["gold_cancel"]], "back too")


func _test_gold_withdraw() -> void:
	bridge.gold_dialog = {}
	await _talk([])
	bridge.modal = true
	bridge.gold_dialog = {"open": true, "kind": 2, "max": 9000, "value": 0}
	await _frames()
	bridge.take()
	_check(touch.gold.value == 9000 and _button(touch.gold, "Drop") == null, "out of the stash: all of it at first")
	await _press(touch.gold, "Take out")
	_check(bridge.take() == [["gold", 9000], ["gold_ok"]], "it goes into the bag by itself")
	bridge.gold_dialog = {}
	await _talk([])
	hud.panels.close_all()
	await _frames()


func _test_pause_menu() -> void:
	await _talk(["Save Game", "Options", "New Game", "-Load Game", "Quit Game"], 1)
	var rows = touch.rows
	_check(rows.title == ["Game Menu"] and rows.list.rows.size() == 5, "the pause menu")
	await _row(3)
	_check(bridge.take().is_empty(), "what is not possible now does nothing")
	await _row(0)
	_check(bridge.take() == [["row", 0]], "save")
	touch.back()
	await _frames()
	_check(bridge.take() == _esc(), "back closes it and never quits")
	await _row(1)
	_check(dialogs.options_panel.visible and not rows.is_visible_in_tree(), "the options are the PC's until stage 4")
	touch.back()
	await _frames()
	_check(not dialogs.options_panel.visible and rows.is_visible_in_tree(), "and back leads out of them")
	await _talk([])


func _test_death() -> void:
	bridge.hp = 0
	bridge.dead = true
	await _talk(["Load Game", "New Game", "Quit Game"], 1)
	var rows = touch.rows
	_check(rows.is_visible_in_tree() and rows.list.rows.size() == 3 and rows.title == ["DIABLO"], "dead: the engine's choices")
	_check(not rows.close.visible, "there is no way round them")
	touch.back()
	await _frames()
	_check(bridge.take().is_empty(), "nor by the back key")
	await _row(0)
	_check(bridge.take() == [["row", 0]], "a tap chooses")
	bridge.hp = 80
	bridge.dead = false
	await _talk([])
	_check(touch.stick.is_visible_in_tree(), "alive again")


func _test_shapes() -> void:
	for shape in [[Vector2(1920, 1080), 17.4], [Vector2(2520, 1080), 16.0], [Vector2(2048, 1536), 10.4], [SCREEN, PX_MM]]:
		await _glass(shape[0], shape[1])
		await _talk(GRISWOLD)
		var rows = touch.rows
		var bad := []
		if not Rect2(Vector2.ZERO, shape[0]).encloses(rows.box) or rows.box.intersects(rows.close.get_global_rect()):
			bad.append("rows")
		if rows.list.row_rect(0).size.y < 8.0 * rows.mm - 0.1:
			bad.append("row height")
		bridge.gold_dialog = {"open": true, "kind": 1, "max": 3000, "value": 0}
		await _frames()
		var gold = touch.gold
		if not Rect2(Vector2.ZERO, shape[0]).encloses(gold.box) or gold.box.intersects(gold.close.get_global_rect()):
			bad.append("gold")
		for b in _buttons(gold):
			if b != gold.close and (not gold.box.encloses(b.get_global_rect()) or b.get_global_rect().intersects(gold.rail())):
				bad.append(b.text)
		bridge.gold_dialog = {}
		_check(bad.is_empty(), "%s: all of it on the glass (%s)" % [shape[0], bad])
	await _talk([])
