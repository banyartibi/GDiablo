extends SceneTree

# Plan item 88, stage 2, task 4: the main button, the five skills with aiming, choosing a skill. Engine-free: a mock bridge.

const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const TouchMain = preload("res://scripts/ui/touch/touch_main.gd")
const TouchSkill = preload("res://scripts/ui/touch/touch_skill.gd")
const HudModel = preload("res://scripts/ui/hud_model.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

const SCREEN := Vector2(2772, 1280)
const PX_MM := 17.6
const HERO := Vector2i(50, 60)
const KINDS := ["none", "attack", "talk", "open", "pickup", "stairs"]

var _fails := 0
var bridge: MockBridge
var hud: MockHud
var view: MockView
var touch
var now_ms := 1000


class MockBridge extends RefCounted:
	var calls := []
	var kind := "none"
	var asked := 0
	var mana := 50
	var seq := 0
	var ready := [-1, -1]     # the right mouse button's spell and its kind
	var spells := [
		{"id": 1, "type": 1, "name": "Firebolt", "mana_cost": 6, "hotkey": "F1"},
		{"id": 14, "type": 1, "name": "Teleport", "mana_cost": 35, "hotkey": "F2"},
		{"id": 7, "type": 2, "name": "Town Portal", "mana_cost": 0, "hotkey": "F3"},
		{"id": 6, "type": 1, "name": "Fire Wall", "mana_cost": 20, "hotkey": ""},
	]

	func is_game_running() -> bool:
		return true

	func send_input(_type: int, _code: int, _state: int, _x: int, _y: int) -> void:
		pass

	func set_touch_controls(_on: bool) -> void:
		pass

	func set_ui_panels(_left: int, _right: int) -> void:
		pass

	func get_player_hp() -> int:
		return 100

	func get_player_max_hp() -> int:
		return 100

	func get_player_mana() -> int:
		return mana

	func get_player_max_mana() -> int:
		return 100

	func get_last_action_seq() -> int:
		return seq

	func get_available_spells() -> Array:
		return spells.duplicate(true)

	func get_player_continuous_pos() -> Dictionary:
		return {"tile_x": HERO.x, "tile_y": HERO.y}

	func has_hover_item() -> bool:
		return false

	func get_level_triggers() -> Array:
		return []

	func is_item_label_highlight_enabled() -> bool:
		return true

	func get_touch_target() -> Dictionary:
		asked += 1
		return {"kind": kind, "cell": Vector2i(-1, -1)}

	func get_game_tick() -> int:
		return 0

	func is_automap_active() -> bool:
		return false

	func get_map_level() -> Dictionary:
		return {}

	func get_map_state() -> Dictionary:
		return {}

	func touch_main(pressed: bool) -> void:
		calls.append(["main", pressed])

	func get_player_spell() -> int:
		return ready[0]

	func get_player_spell_type() -> int:
		return ready[1]

	func cast_at_nearest(slot: int) -> void:
		calls.append(["nearest", slot])

	func cast_at_cell(slot: int, cell: Vector2i) -> void:
		calls.append(["cell", slot, cell])

	func bind_spell_hotkey(id: int, type: int, slot: int) -> void:
		calls.append(["bind", id, type, slot])

	func take() -> Array:
		var out := calls
		calls = []
		return out


class MockLine extends Control:
	var min_font := 0
	var narrow := false


class MockHud extends Node:
	var model: Node
	var panels: Node
	var touch_rect := Rect2()
	var message_line := MockLine.new()

	func _init() -> void:
		add_child(message_line)

	func send_key(_key: int) -> void:
		pass

	func set_touch(_on: bool) -> void:
		pass


class MockView extends Node2D:
	var world_root := Node2D.new()
	var item_label_scale := 1.0
	var label_room = null

	func set_zoom(_z: float) -> void:
		pass

	func _init() -> void:
		add_child(world_root)


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = pressed
	touch.handle(e)


func _drag(index: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	touch.handle(e)


func _after(ms: int) -> void:
	now_ms += ms
	touch.tick()


func _model() -> void:
	bridge.seq += 1
	hud.model.poll()


func _initialize() -> void:
	bridge = MockBridge.new()
	hud = MockHud.new()
	hud.model = HudModel.new()
	hud.panels = PanelManager.new()
	hud.model.set_bridge(bridge)
	hud.panels.bridge = bridge
	view = MockView.new()
	touch = TouchHud.new()
	touch.clock = func(): return now_ms
	touch.setup(bridge, hud, func(): return true, func(): return view)
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	_model()
	touch.tick()

	test_main_picture()
	test_main_hold()
	test_skill_tap()
	test_skill_drag()
	test_skill_drag_back()
	test_fifth_skill()
	test_main_quarter()
	test_aim_reach()
	test_long_press()
	test_choice()
	test_price_in_life()
	test_greyed()
	test_androids_buttons()

	touch.free()
	view.free()
	hud.model.free()
	hud.panels.free()
	hud.free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


# The phone is turned round, or its own buttons come: the picture keeps its size, and everything makes room.
func test_androids_buttons() -> void:
	var bars := [Vector2.ZERO]
	var asked := [0]
	var places := [0]
	touch.ask_glass = func(screen: Vector2) -> Array:
		asked[0] += 1
		return [PX_MM, TouchHud.Layout.beside_bars(Rect2(Vector2.ZERO, screen), screen, bars[0], PX_MM)]
	touch.placed.connect(func(_l): places[0] += 1)
	touch.look_again(0.1, SCREEN + Vector2(40, 0))
	_check(places[0] == 1, "a new size is taken at once")
	for i in 20:
		touch.look_again(0.1, SCREEN + Vector2(40, 0))
	_check(places[0] == 1 and asked[0] <= 4, "nothing moves while nothing changes, and the phone is asked seldom (%d)" % asked[0])
	var before: Vector2 = touch.main.at
	bars[0] = Vector2(0, 7.5 * PX_MM)
	for i in 12:
		touch.look_again(0.1, SCREEN + Vector2(40, 0))
	_check(places[0] == 2 and touch.main.at.x < before.x, "the buttons come: the main button moves out of their way")
	var x: Rect2 = touch.options.close.get_rect()
	_check(x.end.x < SCREEN.x + 40 - 7.5 * PX_MM, "and the X of the options (%s)" % x)


func test_main_picture() -> void:
	var main: TouchMain = touch.main
	var seen := {}
	for kind in KINDS:
		bridge.kind = kind
		_after(200)
		_check(main.kind == kind and TouchMain.GLYPHS.has(kind), "a picture for %s" % kind)
		seen[TouchMain.GLYPHS[kind]] = true
	_check(seen.size() == KINDS.size() - 1, "each its own; with nothing near the sword, dimmed")
	bridge.asked = 0
	for i in 60:
		_after(16)
	_check(bridge.asked >= 8 and bridge.asked <= 11, "asked ten times a second, not every frame (%d)" % bridge.asked)


func test_main_hold() -> void:
	var main: TouchMain = touch.main
	bridge.take()
	_finger(1, main.at, true)
	for i in 30:
		_after(16)
	_drag(1, main.at + Vector2(400, 400))
	_check(bridge.take() == [["main", true]], "pressed once, however long and wherever the finger goes")
	_finger(1, main.at + Vector2(400, 400), false)
	_check(bridge.take() == [["main", false]], "and let go once")
	_finger(1, main.at, true)
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	touch.tick()
	_check(bridge.take() == [["main", true], ["main", false]], "a panel lets go of it")
	hud.panels.close_all()
	touch.tick()
	_finger(1, main.at, false)
	bridge.take()


func test_skill_tap() -> void:
	var skill: TouchSkill = touch.skills[0]
	_finger(1, skill.at + Vector2(skill.radius * 0.8, 0), true)
	_after(60)
	_drag(1, skill.at + Vector2(skill.radius * 0.8 + 1.5 * PX_MM, 0))
	_check(bridge.take().is_empty() and not touch.aim_mark.visible, "nothing yet, and no mark for a trembling finger")
	_after(60)
	_finger(1, skill.at, false)
	_check(bridge.take() == [["nearest", 0]], "a tap casts at the nearest")


func test_skill_drag() -> void:
	var skill: TouchSkill = touch.skills[1]
	_finger(1, skill.at, true)
	_drag(1, skill.at + Vector2(-6, 0) * PX_MM)
	_after(16)
	var first: Vector2i = touch.aim_mark.cell
	_check(touch.aim_mark.visible, "dragged off, a mark lies on the floor")
	_check(first.x < HERO.x and first.y > HERO.y and absi((HERO.x - first.x) - (first.y - HERO.y)) <= 1, "to the left on the screen is x less, y more (%s)" % (first - HERO))
	_check(touch.aim_mark.get_parent() == view.world_root and touch.aim_mark.position == Vector2((first.x - first.y) * 32.0, (first.x + first.y) * 16.0 + 16.0), "where that cell is")
	_after(900)
	_check(not touch.choice.visible, "however slow the aim is, no choice opens")
	_drag(1, skill.at + Vector2(0, -6) * PX_MM)
	_after(16)
	var second: Vector2i = touch.aim_mark.cell
	_check(second.x < HERO.x and second.y < HERO.y, "up is both less (%s)" % (second - HERO))
	_check(bridge.take().is_empty(), "nothing is cast while aiming")
	_finger(1, skill.at + Vector2(0, -6) * PX_MM, false)
	_check(bridge.take() == [["cell", 1, second]] and not touch.aim_mark.visible, "let go: at that cell, and the mark is gone")


# Owner, 2026-12-28: the attack fills the corner within the skills, a quarter of a circle.
func test_main_quarter() -> void:
	var main = touch.main
	for way: Vector2 in [Vector2(-0.95, -0.1), Vector2(-0.68, -0.68), Vector2(-0.1, -0.95), Vector2(-0.05, -0.05), Vector2(0.05, 0.05)]:
		_finger(1, main.at + way * main.radius, true)
		_finger(1, main.at + way * main.radius, false)
		_check(bridge.take() == [["main", true], ["main", false]], "a finger at %s of it strikes" % way)
	for skill: TouchSkill in touch.skills.slice(0, 2):
		var inner := skill.at.move_toward(main.at, skill.radius * 0.95)
		_check(skill.hit(inner) and not main.hit(inner), "skill %d keeps its whole circle" % (skill.slot + 1))
	var box := Rect2(main.at - Vector2.ONE * main.radius, Vector2.ONE * main.radius)
	_check(main.shape.size() > 20 and Array(main.shape).all(func(p): return box.grow(0.5).has_point(p) and p.distance_to(main.at) <= main.radius + 0.5), "it is drawn as that quarter")
	var middle: Vector2 = main.middle()
	_check(Geometry2D.is_point_in_polygon(middle, main.shape) and absf((main.at - middle).x - (main.at - middle).y) < 0.5, "its picture in the middle")


# Owner, 2026-12-28: five skills beside the attack. The fifth is the spell of the PC's right mouse button, which may stand on another place too.
func test_fifth_skill() -> void:
	_check(touch.skills.size() == 5, "five skills")
	var fifth: TouchSkill = touch.skills[4]
	_finger(1, fifth.at, true)
	_finger(1, fifth.at, false)
	_check(bridge.take().is_empty() and touch.choice.visible and touch.choice.slot == 4 and touch.choice.title() == "Choose skill 5", "nothing is ready: a tap asks for a skill")
	_finger(1, touch.choice.cells[3].get_center(), true)
	_finger(1, touch.choice.cells[3].get_center(), false)
	_check(bridge.take() == [["bind", 6, 1, 4]], "chosen: on the fifth place")
	bridge.ready = [6, 1]
	_model()
	_check(fifth.spell.get("name", "") == "Fire Wall", "the button has the right button's spell")
	_finger(1, fifth.at, true)
	_finger(1, fifth.at, false)
	_check(bridge.take() == [["nearest", 4]], "a tap casts it")
	_check(touch.choice.marks(bridge.spells[3]) == "5" and touch.choice.marks(bridge.spells[0]) == "1", "the choice marks where each spell is")
	bridge.ready = [1, 1]
	_model()
	_check(fifth.spell.get("name", "") == "Firebolt" and touch.skills[0].spell.get("name", "") == "Firebolt", "one spell on key 1 and on the right button: on both here")
	_check(touch.choice.marks(bridge.spells[0]) == "1 5", "and marked with both")
	bridge.ready = [1, 3]
	_model()
	_check(fifth.spell.is_empty(), "a staff's charges are not the learned spell")
	bridge.ready = [-1, -1]
	_model()


func test_skill_drag_back() -> void:
	var skill: TouchSkill = touch.skills[1]
	_finger(1, skill.at, true)
	_drag(1, skill.at + Vector2(-6, 0) * PX_MM)
	_drag(1, skill.at + Vector2(-2, 1) * PX_MM)
	_after(16)
	_check(not touch.aim_mark.visible, "back on the button the mark goes")
	_after(900)
	_finger(1, skill.at + Vector2(-2, 1) * PX_MM, false)
	_check(bridge.take().is_empty() and not touch.choice.visible, "and nothing is cast")
	_finger(1, skill.at, true)
	_drag(1, skill.at + Vector2(-6, 0) * PX_MM)
	_after(16)
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	touch.tick()
	_check(bridge.take().is_empty() and not touch.aim_mark.visible, "a panel ends the aiming")
	hud.panels.close_all()
	touch.tick()
	_finger(1, skill.at, false)


func test_aim_reach() -> void:
	var near := TouchSkill.aim(Vector2(-4, 0))
	var right := TouchSkill.aim(Vector2(6, 0))
	var far := TouchSkill.aim(Vector2(-40, -10))
	_check(near.length() >= 2.0 and near.length() <= 4.0, "4 mm is 2 to 4 cells (%.1f)" % near.length())
	_check(right.length() >= 5.0, "the 6 mm to the right edge are at least 5 cells (%.1f)" % right.length())
	_check(far.length() <= TouchSkill.FARTHEST + 0.01, "and never farther than the screen shows")


func test_long_press() -> void:
	var skill: TouchSkill = touch.skills[2]
	_finger(1, skill.at, true)
	_after(400)
	_check(not touch.choice.visible, "0.4 s is still a tap")
	_after(60)
	_check(touch.choice.visible and touch.choice.slot == 2, "0.45 s opens the choice for that slot")
	_finger(1, skill.at, false)
	_check(bridge.take().is_empty() and touch.choice.visible, "lifting casts nothing and leaves it open")


func test_choice() -> void:
	var choice = touch.choice
	_check(choice.cells.size() == bridge.spells.size(), "all spells are there")
	_check(choice.cells[0].size.x >= 8.9 * PX_MM and Rect2(Vector2.ZERO, SCREEN).encloses(choice.sheet), "in cells a thumb hits, on the screen")
	_finger(1, choice.cells[3].get_center(), true)
	_check(choice.title() == "Fire Wall - 20 mana", "a finger on one shows its name (%s)" % choice.title())
	_drag(1, choice.cells[1].get_center())
	_check(choice.title().begins_with("Teleport"), "sliding on, the next one's")
	_drag(1, choice.cells[3].get_center())
	_finger(1, choice.cells[3].get_center(), false)
	_check(bridge.take() == [["bind", 6, 1, 2]] and not choice.visible, "let go: it is on that slot")

	choice.open(2)
	_finger(1, choice.sheet.position - Vector2(50, -50), true)
	_finger(1, choice.sheet.position - Vector2(50, -50), false)
	_check(bridge.take().is_empty() and not choice.visible, "a tap elsewhere closes it")
	choice.open(2)
	_finger(1, touch.main.at, true)
	_finger(1, touch.main.at, false)
	_check(bridge.take().is_empty() and not choice.visible, "also one on a button, which does nothing else")
	choice.open(2)
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	touch.tick()
	hud.panels.close_all()
	touch.tick()
	_check(not choice.visible, "a panel closes it for good")
	_check(touch.main.visible and touch.stick.visible, "and the rest is back")

	var many := []
	for i in 44:
		many.append({"id": 1 + i, "type": 1, "name": "S%d" % i, "mana_cost": 1, "hotkey": ""})
	for shape in [Vector2(2772, 1280), Vector2(1280, 720), Vector2(2560, 1600)]:
		choice.fit(shape, shape.length() / 5.0 / 25.4)
		choice.set_spells(many, [-1, -1])
		_check(Rect2(Vector2.ZERO, shape).encloses(choice.sheet), "44 spells fit a 5 inch screen of %s" % shape)
	choice.fit(SCREEN, PX_MM)


func test_price_in_life() -> void: # the Warlock (item 105)
	var skill = touch.skills[0]
	var before: Dictionary = skill.spell
	skill.set_spell({"id": 53, "type": 1, "name": "Blood Arrow", "mana_cost": 0, "life_cost": 2, "hotkey": "F1"})
	skill.set_life(3)
	_check(skill.usable, "3 life pay for 2")
	skill.set_life(2)
	_check(not skill.usable, "2 do not: one is always left")
	skill.set_life(100)
	skill.set_spell(before)


func test_greyed() -> void:
	_check(touch.skills[0].usable and touch.skills[1].usable, "with 50 mana both are ready")
	bridge.mana = 10
	_model()
	_check(touch.skills[0].usable and not touch.skills[1].usable, "with 10 the dear one is grey")
	_finger(1, touch.skills[1].at, true)
	_finger(1, touch.skills[1].at, false)
	_check(bridge.take() == [["nearest", 1]], "a tap still asks the engine, and the hero says why not")

	bridge.spells = bridge.spells.filter(func(s): return s["id"] != 7)   # the last scroll is read
	_model()
	_check(touch.skills[2].spell.is_empty(), "a spell the hero no longer has leaves its slot empty")
	_finger(1, touch.skills[2].at, true)
	_finger(1, touch.skills[2].at, false)
	_check(bridge.take().is_empty() and touch.choice.visible and touch.choice.slot == 2, "a tap on an empty slot asks for a skill")
	touch.choice.close()
