extends SceneTree

# Plan item 88, stage 3, task 3: the sheet for the full screens: tabs, close, the engine's own panel changes, back.
# Engine-free: the game's own HUD with a mock bridge.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

const SCREEN := Vector2(2772, 1280)
const PX_MM := 17.6

var _fails := 0
var bridge: MockBridge
var hud
var touch
var game := true
var keys: KeyEar


class MockBridge extends RefCounted:
	var calls := []
	var panels := Vector2i.ZERO
	var hp := 80
	var in_game := true

	func is_game_running() -> bool:
		return in_game

	func is_engine_ready() -> bool:
		return true

	func set_ui_panels(left: int, right: int) -> void:
		calls.append(["panels", left, right])
		panels = Vector2i(left, right)

	func get_ui_panels() -> Vector2i:
		return panels

	func get_player_hp() -> int:
		return hp

	func get_player_max_hp() -> int:
		return 90

	func get_cursor_id() -> int:
		return 1

	func send_input(type: int, _code: int, _state: int, _x: int, _y: int) -> void:
		calls.append(["input", type])

	func touch_main(pressed: bool) -> void:
		calls.append(["main", pressed])

	func set_touch_controls(_on: bool) -> void:
		pass

	func has_hover_item() -> bool:
		return false

	func get_level_triggers() -> Array:
		return []

	func is_item_label_highlight_enabled() -> bool:
		return true

	func get_touch_target() -> Dictionary:
		return {"kind": "none", "cell": Vector2i(-1, -1)}

	func get_game_tick() -> int:
		return 0

	func is_automap_active() -> bool:
		return false

	func get_map_level() -> Dictionary:
		return {}

	func get_map_state() -> Dictionary:
		return {}

	func take() -> Array:
		var out := calls
		calls = []
		return out


# What the game's own key handling would see.
class KeyEar extends Node:
	var heard := []

	func _unhandled_key_input(event: InputEvent) -> void:
		if event.pressed:
			heard.append(event.keycode)


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run()


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS      # a headless window has no size of its own
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(SCREEN)
	bridge = MockBridge.new()
	hud = HudRootScene.instantiate()
	root.add_child(hud)
	hud.set_bridge(bridge)
	keys = KeyEar.new()
	root.add_child(keys)
	await _test_pc_unchanged()
	touch = TouchHud.new()
	touch.setup(bridge, hud, func(): return game)
	root.add_child(touch)
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	await _frames()
	await _test_tabs()
	await _test_close()
	await _test_engine_opens()
	await _test_no_fight_under_it()
	await _test_back()
	await _test_death()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


# A tap as the phone makes it: the finger, and the mouse that Godot makes of it when nobody took the finger.
func _tap(at: Vector2) -> void:
	for pressed in [true, false]:
		var finger := InputEventScreenTouch.new()
		finger.position = at
		finger.pressed = pressed
		if touch.handle(finger):
			continue
		var mouse := InputEventMouseButton.new()
		mouse.device = InputEvent.DEVICE_ID_EMULATION
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = at
		mouse.global_position = at
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await _frames()


func _tab(i: int) -> Vector2:
	return touch.sheet.tabs[i].get_global_rect().get_center()


func _lit() -> Array:
	return range(4).filter(func(i): return touch.sheet.tabs[i].lit)


func _test_pc_unchanged() -> void:
	await _frames()
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	hud.panels.set_left(PanelManager.LEFT_QUESTS)
	_check(hud.inventory_panel.visible and hud.quest_panel.visible, "without touch the PC's own panels open")
	hud.panels.close_all()
	bridge.take()


func _test_tabs() -> void:
	_check(not touch.sheet.visible, "no sheet in the fight")
	bridge.take()                    # the stick has said that it is there
	await _tap(touch.bag.at)
	_check(touch.sheet.visible and _lit() == [0] and not hud.inventory_panel.visible, "the bag button opens the sheet, not the PC's panel")
	var sent: Array = bridge.take()
	_check(sent == [["panels", 0, 1]], "the engine hears of it once (%s)" % [sent])
	_check(not touch.bag.visible and not touch.main.visible, "the fight's buttons are gone")
	var want := [Vector2i(0, 1), Vector2i(PanelManager.LEFT_CHARACTER, 0), Vector2i(PanelManager.LEFT_SPELLBOOK, 0), Vector2i(PanelManager.LEFT_QUESTS, 0)]
	for i in [1, 2, 3, 0]:
		await _tap(_tab(i))
		_check(bridge.take() == [["panels", want[i].x, want[i].y]] and _lit() == [i], "tab %d: one push, it is lit" % i)
		_check(not hud.character_panel.visible and not hud.spellbook_panel.visible and not hud.quest_panel.visible, "and no panel of the PC's")
	await _tap(_tab(0))
	_check(bridge.take().is_empty() and touch.sheet.visible, "the open one again: nothing")


func _test_close() -> void:
	await _tap(touch.sheet.close.get_global_rect().get_center())
	_check(bridge.take() == [["panels", 0, 0]] and not touch.sheet.visible and touch.main.visible, "the cross closes it, the fight is back")
	await _tap(touch.hero.at)
	_check(touch.sheet.visible and _lit() == [1], "the hero button opens his page")
	await _tap(touch.sheet.close.get_global_rect().get_center())
	bridge.take()


# The stash opens by the engine's own doing, a new level closes everything.
func _test_engine_opens() -> void:
	bridge.panels = Vector2i(PanelManager.LEFT_STASH, 1)
	await _frames(4)
	_check(touch.sheet.visible and touch.sheet.page == &"stash" and not touch.sheet.tabs[0].visible and not hud.stash_panel.visible, "the stash: its sheet, without tabs")
	_check(bridge.take().is_empty(), "the engine did it, it is told nothing")
	bridge.panels = Vector2i.ZERO
	await _frames(4)
	_check(not touch.sheet.visible, "a new level closes it")
	bridge.panels = Vector2i(PanelManager.LEFT_CHARACTER, 1)
	await _frames(4)
	_check(touch.sheet.page == &"bag" and touch.sheet.tabs[0].visible, "two at once, as a PC may have: the bag")
	hud.panels.close_all()
	await _frames()
	bridge.take()


func _test_no_fight_under_it() -> void:
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	await _frames()
	bridge.take()
	for at: Vector2 in [touch.main.at, touch.stick.at, touch.life.at, touch.minimap.at, SCREEN * Vector2(0.5, 0.02), SCREEN - Vector2(3, 3)]:
		await _tap(at)
	_check(bridge.take().is_empty() and touch.sheet.visible, "a tap on the sheet reaches nothing below it")
	hud.panels.close_all()
	await _frames()
	bridge.take()


func _test_back() -> void:
	keys.heard.clear()
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	await _frames()
	touch.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(not hud.panels.any_open() and keys.heard.is_empty(), "back closes the sheet, and only that")
	touch.choice.open(0)
	_check(touch.back() and not touch.choice.visible and keys.heard.is_empty(), "it closes the choice of a spell")
	touch.back()
	await _frames()
	_check(keys.heard == [KEY_ESCAPE], "with nothing open it is the Esc key: the game menu")
	bridge.in_game = false
	_check(not touch.back(), "outside the game it does nothing yet")
	bridge.in_game = true
	await _frames()


func _test_death() -> void:
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	await _frames()
	bridge.hp = 0
	await _frames()
	_check(not touch.sheet.visible and not hud.panels.any_open(), "death closes the sheet")
	bridge.hp = 80
	await _frames()
	_check(not touch.sheet.visible and touch.main.visible, "and it stays closed in the next life")
