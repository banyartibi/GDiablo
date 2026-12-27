extends "res://touch_test_kit.gd"

# Plan item 88, stage 3, task 8: scrolls and skills that ask for a target. Items are chosen in the bag, the rest on the world.

const Target = preload("res://scripts/ui/touch/touch_target.gd")

const HAND := 1
const IDENTIFY := 2
const REPAIR := 3
const DISARM := 5
const OIL := 6
const TELEKINESIS := 7
const TELEPORT := 9
const FIRE_WALL_SPELL := 6
const TELEPORT_SPELL := 23
const HERO := Vector2i(50, 50)

var bag
var now := 0                    # the HUD's clock


func _tests() -> void:
	view = MockView.new()
	root.add_child(view)
	view.camera.position = _px(HERO)
	touch.world.clock = func(): return now
	bridge.equipment = [sword(0, {"name": "Sabre", "slot_id": 4, "curs_id": 100, "durability": 10, "max_durability": 45})]
	bridge.backpack = [sword(3), cape(5), potion(0), ring(1, {"quality": 1, "is_identified": false})]
	bag = touch.sheet.pages[&"bag"]
	await _test_identify_from_bag()
	await _test_repair_skill_opens_bag()
	await _test_wrong_item()
	await _test_oil()
	await _test_in_the_stash()
	await _test_teleport_scroll()
	await _test_aimed_scroll()
	await _test_telekinesis()
	await _test_disarm()
	await _test_cancel()
	await _test_line_fits()


static func _px(cell: Vector2i) -> Vector2:
	return Vector2((cell.x - cell.y) * 32.0, (cell.x + cell.y) * 16.0 + 16.0)


func _on_glass(cell: Vector2i) -> Vector2:
	return (_px(cell) - view.camera.position) * view.zoom + touch._screen / 2.0


func _at(from: int, index: int) -> Vector2:
	var grid = touch.sheet.pages[touch.sheet.page].grids[from]
	return grid.get_global_rect().position + grid.rect_of(index).get_center()


func _asks(cursor: int, spell := -1) -> void:
	now += 1000                 # long after the last answer
	bridge.cursor_spell = spell
	bridge.cursor = cursor
	await _frames()
	bridge.take()


func _words(page) -> Array:
	return _buttons(page.card).map(func(b): return b.text)


func _test_identify_from_bag() -> void:
	await _open(0, 1)
	await _tap(_at(BAG, 3))
	await _asks(IDENTIFY)
	_check(bag.card.message == "Choose an item to identify" and bag.card.item.is_empty(), "the bag asks for an item (%s)" % bag.card.message)
	_check(_words(bag) == ["Cancel"], "with a way out")
	_check(bag.grids[BAG].marks == {1: true}, "what is not identified is marked %s" % bag.grids[BAG].marks)
	_check(not touch.target.visible, "no line over the bag")
	await _pull(_at(BAG, 1), _at(BAG, 1) + Vector2(200, 100))
	_finger(_at(BAG, 1) + Vector2(200, 100), false)
	await _frames()
	_check(not bag.dragging() and bridge.take().is_empty(), "nothing is pulled about meanwhile")
	await _tap(_at(BAG, 1))
	_check(bridge.take() == [["cursor_on", BAG, 1]], "a tap on the ring identifies it")
	await _tap(_at(BAG, 1))
	_check(bridge.take().is_empty(), "a second tap, before the engine is done, does nothing")
	bridge.backpack[3] = ring(1, {"quality": 1, "is_identified": true, "name": "Ring of Light"})
	bridge.cursor = HAND
	await _frames()
	_check(bag.card.item.get("name", "") == "Ring of Light", "then the card shows what it is (%s)" % bag.card.item.get("name", ""))
	_check(_words(bag) == ["Equip", "Drop"] and bag.card.message == "" and bag.grids[BAG].marks == {}, "and the bag is as before %s" % [_words(bag)])
	await _tap(_at(BAG, 3))
	_check(bridge.take().is_empty() and bag.card.item["name"] == "Short Sword", "a tap only chooses again")


func _test_repair_skill_opens_bag() -> void:
	touch.hud.panels.close_all()
	await _frames()
	await _asks(REPAIR)
	_check(touch.sheet.page == &"bag" and touch.sheet.visible, "a skill that wants an item opens the bag")
	_check(bag.card.message == "Choose an item to repair", "and it asks")
	_check(bag.grids[BODY].marks == {4: true} and bag.grids[BAG].marks == {}, "worn out is only the sabre in his hand")
	await _tap(_at(BODY, 4))
	_check(bridge.take() == [["cursor_on", BODY, 4]], "a tap repairs it")
	bridge.cursor = HAND
	await _frames()


func _test_wrong_item() -> void:
	bridge.backpack[3] = ring(1, {"quality": 1, "is_identified": false})
	await _open(0, 1)
	await _asks(IDENTIFY)
	await _tap(_at(BAG, 3))
	_check(bridge.take().is_empty() and bag.card.message == "There is nothing to identify on it", "a plain sword: the scroll is not wasted (%s)" % bag.card.message)
	await _tap(bag.grids[BAG].get_global_rect().position + bag.grids[BAG].rects[39].get_center())
	_check(bridge.take().is_empty() and _words(bag) == ["Cancel"], "an empty cell: it goes on asking")
	await _tap(_at(BAG, 1))
	_check(bridge.take() == [["cursor_on", BAG, 1]], "then the ring")
	bridge.cursor = HAND
	await _frames()


func _test_oil() -> void:
	await _asks(OIL)
	_check(bag.card.message == "Choose an item for the oil", "oil asks as well")
	await _tap(_at(BAG, 5))
	_check(bridge.take() == [["cursor_on", BAG, 5]], "whether it helps a cape the engine knows")
	bridge.seq += 1             # done, and the hand still holds the oil
	await _frames()
	_check(bag.card.message == "It does nothing for that item", "it does not (%s)" % bag.card.message)
	await _tap(_at(BAG, 3))
	_check(bridge.take() == [["cursor_on", BAG, 3]], "the sword, then")
	bridge.cursor = HAND
	bridge.seq += 1
	await _frames()
	_check(bag.card.message == "", "done")


func _test_in_the_stash() -> void:
	bridge.stash = [ring(22, {"quality": 1, "is_identified": false})]
	await _open(PanelManager.LEFT_STASH, 1)
	await _asks(IDENTIFY)
	var stash = touch.sheet.pages[&"stash"]
	_check(touch.sheet.page == &"stash" and _words(stash) == ["Cancel"], "in the stash it asks there")
	await _tap(_at(STASH, 22))
	_check(bridge.take() == [["cursor_on", STASH, 22]], "a ring in the stash")
	bridge.cursor = HAND
	await _frames()


func _test_teleport_scroll() -> void:
	touch.hud.panels.close_all()
	await _frames()
	var covered := []
	var note := func(on: bool): covered.append(on)
	touch.covered.connect(note)
	await _open(0, 1)
	await _asks(TELEPORT, TELEPORT_SPELL)
	touch.covered.disconnect(note)
	_check(not touch.sheet.visible and touch.hud.panels.right == 0, "a scroll of teleport closes the bag")
	_check(touch.target.visible and touch.target.text == "x: tap where", "a line asks where (%s)" % touch.target.text)
	_check(not touch.main.visible and not touch.life.visible and not touch.menu.visible and not touch.skills[0].visible, "the buttons make room")
	_check(touch.stick.visible and touch.minimap.visible, "stick and minimap stay")
	_check(covered == [true], "the frame rate leaves the line its place %s" % [covered])
	bridge.monsters = [{"id": 4, "type": 3, "pos_x": 54.0, "pos_y": 50.0, "is_alive": true, "is_visible": true}]
	await _tap(_on_glass(Vector2i(54, 51)))
	_check(bridge.take() == [["cursor_at", Vector2i(54, 51)]], "a tap on bare floor is the answer, a monster beside it or not")
	await _tap(_on_glass(Vector2i(54, 50)))
	_check(bridge.take().is_empty(), "a trembling second tap attacks nobody")
	bridge.cursor = HAND
	await _frames()
	_check(not touch.target.visible and touch.main.visible and touch.menu.visible, "then the fight screen is back")
	now += 1000
	await _tap(_on_glass(Vector2i(54, 50)))
	_check(bridge.take() == [["monster", 4]], "and a tap means what it did")


func _test_aimed_scroll() -> void:
	await _asks(TELEPORT, FIRE_WALL_SPELL)
	await _tap(_on_glass(Vector2i(54, 50)) - Vector2(0, 40.0 * view.zoom))
	_check(bridge.take() == [["cursor_at", Vector2i(54, 50)]], "another scroll: a tap on a monster's head is its cell")
	bridge.cursor = HAND
	await _frames()


func _test_telekinesis() -> void:
	bridge.objects = [{"id": 9, "tile_x": 47, "tile_y": 53, "selectable": true}]
	await _asks(TELEKINESIS)
	_check(touch.target.text == "Tap an item, a door or a monster", "telekinesis asks for a thing")
	await _tap(_on_glass(Vector2i(50, 57)))
	_check(bridge.take().is_empty() and touch.target.visible, "bare floor is none")
	await _tap(_on_glass(Vector2i(47, 53)))
	_check(bridge.take() == [["cursor_at", Vector2i(47, 53)]], "a door is")
	bridge.cursor = HAND
	await _frames()


func _test_disarm() -> void:
	await _asks(DISARM)
	_check(touch.target.text == "Tap what to disarm", "a skill of the fight screen asks")
	await _tap(_on_glass(Vector2i(54, 50)))
	_check(bridge.take().is_empty() and touch.target.visible, "a monster is no trap")
	await _tap(_on_glass(Vector2i(47, 53)))
	_check(bridge.take() == [["object", 9, 47, 53]], "a chest: he goes there and disarms it")
	bridge.cursor = HAND
	await _frames()


func _test_cancel() -> void:
	var over := [["cancel_cursor"]]
	await _asks(TELEPORT, TELEPORT_SPELL)
	await _tap(touch.target.cancel_rect.get_center())
	_check(bridge.take() == over and not touch.target.visible, "the line's button calls it off")
	await _asks(TELEPORT, TELEPORT_SPELL)
	await _tap(touch.target.rect.position + Vector2.ONE * PX_MM)
	_check(bridge.take().is_empty(), "its text does nothing, the floor under it neither")
	touch.back()
	await _frames()
	_check(bridge.take() == over, "back calls it off")
	await _asks(IDENTIFY)
	await _press(bag.card, "Cancel")
	_check(bridge.take() == over and touch.sheet.page == &"bag" and _words(bag).is_empty(), "the card's button, and the bag stays open")
	await _asks(IDENTIFY)
	touch.back()
	await _frames()
	_check(bridge.take() == over and touch.sheet.page == &"bag", "back does the same")
	await _asks(IDENTIFY)
	await _tap(touch.sheet.close.get_global_rect().get_center())
	_check(bridge.take().has(over[0]) and not touch.sheet.visible, "closing the bag calls it off as well")
	await _asks(REPAIR)
	bridge.take()
	await _tap(touch.sheet.tabs[1].get_global_rect().get_center())
	_check(bridge.take().has(over[0]) and touch.sheet.page == &"hero", "and so does another tab")
	touch.hud.panels.close_all()
	await _frames()


func _test_line_fits() -> void:
	for glass in [[Vector2(2772, 1280), 17.6], [Vector2(1280, 720), 11.56], [Vector2(2400, 1080), 15.2], [Vector2(2560, 1600), 10.8]]:
		await _glass(glass[0], glass[1])
		for cursor in Target.ASKS:
			await _asks(cursor, TELEPORT_SPELL)
			var box: Rect2 = touch.target.rect
			_check(Rect2(Vector2.ZERO, glass[0]).encloses(box) and not box.intersects(touch.layout["map"]) and box.encloses(touch.target.cancel_rect)
				and touch.target.cancel_rect.size.y >= 7.0 * touch.target.mm, "%s, %d: the line fits beside the minimap" % [glass[0], cursor])
			bridge.cursor = HAND
			await _frames()
