extends SceneTree

# Plan item 88, stage 2, task 5: potions, portal, the corner buttons, enemy, experience, danger, a real pad. Engine-free.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const HudModel = preload("res://scripts/ui/hud_model.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const WayWords = preload("res://scripts/ui/way_words.gd")

const SCREENS := {
	"owner's phone": [Vector2(2772, 1280), 17.6], "small": [Vector2(1280, 720), 11.6], "20:9": [Vector2(2400, 1080), 16.0],
	"5 inch, 16:9": [Vector2(1920, 1080), 17.4], "tablet, 4:3": [Vector2(2048, 1536), 10.4],
}
const SCREEN := Vector2(2772, 1280)
const PX_MM := 17.6
const HERO := Vector2i(50, 60)

var _fails := 0
var bridge: MockBridge
var hud: MockHud
var view: MockView
var touch
var now_ms := 1000


class MockBridge extends RefCounted:
	var calls := []
	var kind := "none"
	var way := Vector2i(-1, -1)
	var says := {}             # the engine's words for what is chosen
	var level := 13
	var names := true         # the engine's switch "Show Item Labels"
	var asked := 0
	var mana := 50
	var seq := 0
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

	func is_item_label_highlight_enabled() -> bool:
		return names

	func get_touch_target() -> Dictionary:
		asked += 1
		return {"kind": kind, "cell": way}

	func get_settings_categories() -> Array:
		return [{"id": 3, "name": "Gameplay"}]

	func get_settings_entries(_category: int) -> Array:
		return [{"id": 9, "key": "Show Item Labels", "name": "Show Item Labels", "type": 0, "bool_val": names}]

	func set_setting_bool(category: int, id: int, on: bool) -> void:
		calls.append(["set", category, id, on])
		names = on

	func save_settings() -> void:
		calls.append(["save"])

	func has_hover_item() -> bool:
		return not says.is_empty()

	func get_hover_item_info() -> Dictionary:
		return says

	func get_current_level() -> int:
		return level

	func get_level_triggers() -> Array:
		return [{"x": 50, "y": 61, "msg": 1, "target_level": 12}, {"x": 20, "y": 20, "msg": 0, "target_level": 14}]

	func use_smart_potion(kind: int) -> void:
		calls.append(["drink", kind])

	func use_smart_town_portal() -> void:
		calls.append(["portal"])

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

	var keys := []
	var message_line := MockLine.new()
	var touch_rect := Rect2()

	func _init() -> void:
		add_child(message_line)

	func set_touch(_on: bool) -> void:
		pass

	func send_key(key: int) -> void:
		keys.append(key)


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


func _tap(at: Vector2) -> void:
	_finger(1, at, true)
	_after(40)
	_finger(1, at, false)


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

	test_potions()
	test_portal()
	test_corner()
	test_names()
	test_enemy()
	test_experience()
	test_level()
	test_way()
	test_way_words()
	test_danger()
	await test_worn_items()
	test_messages()
	test_pad_hides()

	touch.free()
	view.free()
	hud.model.free()
	hud.panels.free()
	hud.free()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


func _quick(life: int, mana: int, rejuv: int, portal := {}) -> void:
	hud.model.quick_changed.emit({"hp_count": life, "mana_count": mana, "rejuv_count": rejuv}, portal)


func test_potions() -> void:
	_quick(3, 2, 1)
	_check(touch.life.at.x < touch.rejuv.at.x and touch.rejuv.at.x < touch.mana.at.x, "life, rejuvenation, mana from left to right")
	for p in [["life", 0, 3], ["rejuv", 2, 1], ["mana", 1, 2]]:
		var part = touch.get(p[0])
		_check(part.count == p[2] and part.usable and part.picture != null, "%s: %d left" % [p[0], p[2]])
		_finger(1, part.at, true)
		_check(bridge.take() == [["drink", p[1]]], "drunk as the finger comes down")
		_finger(1, part.at, false)
		_check(bridge.take().is_empty(), "once")
	_quick(0, 2, 1)
	_check(not touch.life.usable, "grey with none left")
	_tap(touch.life.at)
	_check(bridge.take().is_empty(), "and does nothing")


func test_portal() -> void:
	_quick(1, 1, 1, {"scroll_count": 2, "charge_count": 0, "has_spell": false, "can_cast_spell": false})
	_check(touch.portal.count == 2 and touch.portal.usable, "two scrolls")
	_finger(1, touch.portal.at, true)
	_check(bridge.take().is_empty(), "the portal waits for the finger to lift")
	_drag(1, touch.portal.at + Vector2(0, 300))
	_finger(1, touch.portal.at + Vector2(0, 300), false)
	_check(bridge.take().is_empty(), "slid off: none")
	_tap(touch.portal.at)
	_check(bridge.take() == [["portal"]], "a tap opens it")
	_quick(1, 1, 1, {"scroll_count": 0, "charge_count": 0, "has_spell": true, "can_cast_spell": true})
	_check(touch.portal.usable and touch.portal.count == 0, "the spell alone will do")
	_quick(1, 1, 1, {})
	_check(not touch.portal.usable, "grey without any")


func test_corner() -> void:
	_tap(touch.menu.at)
	_check(hud.keys == [27], "the menu button is the PC's Esc")
	hud.keys.clear()
	_tap(touch.bag.at)
	touch.tick()
	_check(hud.panels.right == PanelManager.RIGHT_INVENTORY and not touch.main.visible, "the bag opens")
	_check(touch.sheet.visible and not touch.bag.visible, "on a sheet of its own (test_touch_sheet.gd)")
	hud.panels.close_all()
	touch.tick()
	_check(touch.bag.visible and touch.main.visible, "closed, the fight is back")
	_tap(touch.hero.at)
	touch.tick()
	_check(hud.panels.left == PanelManager.LEFT_CHARACTER, "the hero's page opens")
	hud.panels.close_all()
	touch.tick()
	hud.model.xp_changed.emit(5, 100, 200, 0)
	_check(not touch.hero.marked, "no mark without points")
	hud.model.xp_changed.emit(6, 100, 200, 5)
	_check(touch.hero.marked, "a mark while points can be given")


# Beside the portal: the names of the things on the floor on and off, the same switch as in the options.
func test_names() -> void:
	bridge.take()
	_check(touch.names.visible and touch.names.glyph == "tag", "the names are on")
	_tap(touch.names.at)
	_check(bridge.take() == [["set", 3, 9, false], ["save"]], "a tap switches them off, and that is kept")
	touch.tick()
	_check(touch.names.glyph == "tag_off", "the button shows it")
	_tap(touch.names.at)
	_check(bridge.take() == [["set", 3, 9, true], ["save"]], "the next one on again")
	bridge.names = false
	touch.tick()
	_check(touch.names.glyph == "tag_off", "switched in the options, the button follows")
	bridge.names = true
	touch.tick()


func test_enemy() -> void:
	hud.model.target_changed.emit({"has_target": true, "name": "Fallen One", "hp": 3, "max_hp": 12, "class_name": "Demon", "immunes": "Fire"})
	_check(touch.status.enemy_name == "Fallen One" and is_equal_approx(touch.status.enemy_part, 0.25), "his name and a quarter of his life")
	_check(touch.status.enemy_line == "Demon   Immune: Fire", "what he is and what cannot hurt him")
	hud.model.target_changed.emit({"has_target": true, "name": "Hellspawn", "hp": 3, "max_hp": 12, "is_own": true})
	_check(touch.status._enemy_color == UiTheme.OWN_DEMON, "his own demon's name is red")
	hud.model.target_changed.emit({})
	_check(touch.status.enemy_name.is_empty(), "gone with him")


func test_experience() -> void:
	hud.model.xp_changed.emit(1, 500, 2000, 0)
	_check(is_equal_approx(touch.status.xp_part, 0.25), "a quarter of the way")
	hud.model.xp_changed.emit(30, 15871031, 20066900, 0)
	_check(is_equal_approx(touch.status.xp_part, 300000.0 / 4495869.0), "within-level progress on level 30")
	hud.model.xp_changed.emit(50, 1310707109, 1310707109, 0)
	_check(touch.status.xp_part == 1.0, "full at max level")
	hud.model.xp_changed.emit(50, 50, 0, 0)
	_check(touch.status.xp_part == 0.0, "nothing left to reach")


# As on the PC: the hero's level in the middle, over the line of experience.
func test_level() -> void:
	hud.model.xp_changed.emit(23, 50, 200, 0)
	_check(touch.status.level_text == "Level 23", "the hero's level (%s)" % touch.status.level_text)
	for name: String in SCREENS:
		var screen: Vector2 = SCREENS[name][0]
		var l := Layout.make(screen, SCREENS[name][1], Rect2(Vector2.ZERO, screen))
		touch.place(screen, SCREENS[name][1], Rect2(Vector2.ZERO, screen))
		var box: Rect2 = touch.status.level_rect()
		var under := []
		for part in ["main", "skill0", "skill1", "skill2", "skill3", "skill4", "life", "rejuv", "mana", "stick"]:
			var r: float = l["ring"] if part == "stick" else l[part]["r"]
			if l[part]["at"].distance_to(l[part]["at"].clamp(box.position, box.end)) < r:
				under.append(part)
		_check(under.is_empty() and Rect2(Vector2.ZERO, screen).encloses(box), "%s: whole, and under no control (%s, %s)" % [name, box, under])
		_check(not hud.touch_rect.intersects(box), "%s: no message runs over it" % name)
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))


# The big button's picture turns to stairs: the words stand at the top in the middle, and go when it turns to something else.
func test_way() -> void:
	bridge.says = {"name": "Up to level 12", "is_monster": false}
	bridge.way = Vector2i(50, 61)
	_after(200)
	_check(touch.main.kind == "none" and not touch.way.visible, "no words before the button takes the stairs")
	bridge.kind = "stairs"
	_after(200)
	_check(touch.way.visible and touch.way.text == "Up to level 12", "the engine's words with the stairs on the button (%s)" % touch.way.text)
	for name: String in SCREENS:
		var screen: Vector2 = SCREENS[name][0]
		touch.place(screen, SCREENS[name][1], Rect2(Vector2.ZERO, screen))
		_after(16)
		var box: Rect2 = touch.way.box()
		var l: Dictionary = touch.layout
		var under: Array = ["menu", "bag", "hero", "demons", "portal"].filter(func(part): return l[part]["at"].distance_to(l[part]["at"].clamp(box.position, box.end)) < l[part]["r"])
		_check(absf(box.get_center().x - screen.x / 2.0) < 1.0 and box.position.y >= 0.0 and box.end.y < 8.0 * l["mm"], "%s: at the top in the middle (%s)" % [name, box])
		_check(under.is_empty() and not l["map"].intersects(box), "%s: under no control (%s)" % [name, under])
	touch.place(SCREEN, PX_MM, Rect2(Vector2.ZERO, SCREEN))
	hud.model.target_changed.emit({"has_target": true, "name": "Balrog", "hp": 3, "max_hp": 12, "class_name": "Demon"})
	_after(16)
	_check(touch.way.box().position.y > (8.7 + 0.9) * PX_MM, "below the enemy's name, bar and line (%s)" % touch.way.box())
	hud.model.target_changed.emit({})
	_after(16)
	_check(touch.way.box().end.y < 8.0 * PX_MM, "at the top again without him")
	bridge.kind = "attack"
	_after(200)
	_check(not touch.way.visible, "gone when the button strikes again")
	bridge.kind = "stairs"
	_after(200)
	_check(touch.way.visible, "back")
	hud.panels.set_right(PanelManager.RIGHT_INVENTORY)
	touch.tick()
	_check(not touch.way.is_visible_in_tree(), "not behind a page")
	hud.panels.close_all()
	bridge.kind = "none"
	_after(200)


# A monster stands farther off: the engine's line has its name, and the words come from the stairs themselves.
func test_way_words() -> void:
	bridge.kind = "stairs"
	bridge.way = Vector2i(50, 61)
	bridge.says = {"name": "Balrog", "is_monster": true}
	_after(200)
	_check(touch.way.visible and touch.way.text == "Up to level 12", "with a monster farther off (%s)" % touch.way.text)
	bridge.says = {}
	bridge.way = Vector2i(33, 33)
	_after(200)
	_check(not touch.way.visible, "no words for a way nobody can name")
	bridge.kind = "none"
	bridge.way = Vector2i(-1, -1)
	_after(200)
	# interface_mode: 0 next level, 1 the one before, 2 back from a quest's level, 5 from Town, 6 up to Town
	for t in [[13, 1, 12, "Up to level 12"], [3, 0, 4, "Down to level 4"], [1, 1, 0, "Up to town"], [15, 0, 16, "Down to Diablo"],
			[5, 6, 0, "Up to town"], [17, 1, 0, "Up to town"], [18, 1, 17, "Up to Nest level 1"], [17, 0, 18, "Down to level 2"],
			[21, 1, 0, "Up to town"], [22, 1, 21, "Up to Crypt level 1"], [21, 0, 22, "Down to Crypt level 2"], [3, 2, 0, ""]]:
		var said: String = WayWords.of(t[0], {"msg": t[1], "target_level": t[2]})
		_check(said == t[3], "level %d, way %d: %s (%s)" % [t[0], t[1], t[3], said])


func _pulses(hp: int) -> int:
	hud.model.vitals_changed.emit(hp, 100, 50, 50)
	var n := 0
	var was := 0.0
	var rising := false
	for i in 235:            # 4 s; 17 ms, so no two frames lie evenly round a peak
		_after(17)
		var a: float = touch.status.danger()
		if a < was and rising:
			n += 1
		rising = a > was
		was = a
	return n


func test_danger() -> void:
	_check(_pulses(100) == 0 and touch.status.danger() == 0.0, "nothing with full life")
	_check(_pulses(30) == 0, "nor at 30 %")
	var slow := _pulses(29)
	var fast := _pulses(14)
	_check(slow >= 3 and slow <= 5, "below 30 %% the edge beats about once a second (%d in 4 s)" % slow)
	_check(fast >= slow * 1.7, "below 15 %% twice as fast (%d)" % fast)
	_check(_pulses(0) == 0 and touch.status.danger() == 0.0, "not for the dead")
	hud.model.vitals_changed.emit(100, 100, 50, 50)
	touch.tick()


func test_worn_items() -> void:
	# plan item 118 ("what does the red word Weapon under the map mean?"): its picture and what is left of it, under the map
	var worn = touch.status.worn
	hud.model.durability_changed.emit([{"icon_idx": 0, "curs_id": 100, "status": 1, "durability": 5, "max_durability": 30}, {"icon_idx": 2, "curs_id": 101, "status": 2, "durability": 2, "max_durability": 60}])
	var tiles: Array = worn.get_children().filter(func(t): return t.visible)
	_check(worn.visible and tiles.size() == 2 and tiles.all(func(t): return t.picture.texture != null), "what is nearly worn out: its pictures")
	_check(tiles.map(func(t): return t.left.text) == ["5", "2"] and tiles.map(func(t): return t.beats) == [false, true], "what is left, and only what is about to break beats")
	touch.status.remove_child(worn)           # a container puts its tiles in order only where they can be seen
	root.add_child(worn)
	await process_frame
	await process_frame
	var map: Rect2 = touch.layout["map"]
	var mm: float = touch.layout["mm"]
	var places: Array = tiles.map(func(t): return t.get_global_rect())
	_check(absf(places[1].end.x - map.end.x) < 1.0 and places[1].position.y > map.end.y and places[1].position.y < map.end.y + 2.0 * mm, "close under the map, at its right edge %s %s" % [places, map])
	_check(places[0].end.x < places[1].position.x and places[0].position.y == places[1].position.y, "the other beside it, to the left")
	_check(places.all(func(r): return absf(r.size.x - r.size.y) < 1.0 and r.size.x > 5.5 * mm and r.size.x < 7.0 * mm), "as large as the round buttons beside the map")
	_check(tiles.all(func(t): return t.mouse_filter == Control.MOUSE_FILTER_IGNORE), "a finger goes through it")
	hud.model.durability_changed.emit([])
	_check(not worn.visible and worn.shown_count() == 0, "mended")
	root.remove_child(worn)
	touch.status.add_child(worn)


func test_messages() -> void:
	var free: Rect2 = hud.touch_rect
	_check(free.has_area() and free.position.x >= touch.stick.at.x + touch.stick.ring_radius, "messages stand right of the stick")
	_check(free.end.x <= touch.life.at.x and free.end.y <= SCREEN.y, "and left of the potions")


func test_pad_hides() -> void:
	var stick_at: Vector2 = touch.stick.at
	_finger(0, stick_at, true)
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	touch.handle(e)
	touch.tick()
	_check(not touch.main.visible and not touch.life.visible and not touch.bag.visible, "with a pad in the hand the buttons go")
	_check(touch.stick.visible and touch.stick.bare and touch.status.visible, "life, mana and the enemy stay to be seen")
	_drag(0, stick_at + Vector2(50, 0))
	_finger(0, stick_at, false)
	bridge.take()
	_check(true if not touch.main.visible else false, "an old finger lifting changes nothing")
	_finger(1, touch.main.at, true)
	touch.tick()
	_check(touch.main.visible and not touch.stick.bare, "a touch brings them back")
	_finger(1, touch.main.at, false)
	_check(bridge.take().is_empty(), "and does nothing else")
	_finger(1, touch.main.at, true)
	_finger(1, touch.main.at, false)
	_check(bridge.take() == [["main", true], ["main", false]], "the next one does")
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_LEFT_X
	drift.axis_value = 0.1
	touch.handle(drift)
	touch.tick()
	_check(touch.main.visible, "a pad's trembling stick does not hide them")
