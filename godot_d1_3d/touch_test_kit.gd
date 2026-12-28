extends SceneTree

# What the suites of the touch HUD's full screens share (plan item 88, stage 3): the game's own HUD on a mock bridge, and
# fingers as the phone makes them. Not a suite itself: they extend it and write _tests().

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const TouchHud = preload("res://scripts/ui/touch/touch_hud.gd")
const ModalRoot = preload("res://scripts/ui/modal_root.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")
const TouchButton = preload("res://scripts/ui/touch/touch_button.gd")

const SCREEN := Vector2(2772, 1280)
const PX_MM := 17.6
const BODY := 0
const BAG := 1
const BELT := 2
const STASH := 3

var _fails := 0
var bridge: MockBridge
var hud
var touch
var dialogs                     # modal_root.gd
var game := true
var view: MockView = null       # the game's picture, for suites that tap on the world


class MockBridge extends RefCounted:
	var calls := []
	var panels := Vector2i.ZERO
	var hp := 80
	var in_game := true
	var cursor := 1
	var cursor_spell := -1
	var monsters := []
	var objects := []
	var equipment := []
	var backpack := []
	var belt := []
	var stash := []
	var stash_info := {"page": 1, "total_pages": 100, "gold": 0}
	var gold := 1500
	var info := {"name": "Aidan", "class": 0, "level": 7, "gold": 1500, "exp": 9000, "next_exp": 12000, "stat_pts": 0,
		"str_base": 40, "str_now": 45, "str_max": 250, "mag_base": 10, "mag_now": 10, "mag_max": 50,
		"dex_base": 20, "dex_now": 20, "dex_max": 60, "vit_base": 30, "vit_now": 30, "vit_max": 100,
		"dmg_min": 4, "dmg_max": 12, "to_hit": 70, "armor": 25, "res_magic": 0, "res_fire": 10, "res_lightning": 0,
		"hp": 80, "max_hp": 90, "mana": 5, "max_mana": 10}
	var spells := []
	var ready := [-1, -1]          # the right mouse button's spell and its kind
	var book := []
	var quests := []
	var modal := false
	var modal_type := 2
	var rows := []
	var dead := false
	var qtext := []
	var gold_dialog := {}
	var goods := {}
	var deal_answer := {"answer": ""}
	var deals := 0
	# the engine's settings, in two languages; `fixed`: not in a running game
	var lang := "en"
	var music := -800
	var sound := -1600
	var speed := 20
	var saves := 0
	var settings := [
		["Language", "Nyelv", [["Code", "Language", "Nyelv", 1, ["Deutsch", "English", "Magyar"], true]]],
		["Graphics", "Grafika", [["Show FPS", "Show FPS", "FPS mutatása", false], ["V-Sync", "V-Sync", "V-Sync", true], ["Zoom", "Zoom", "Nagyítás", false]]],
		["Definitive Edition", "Definitive Edition", [["Atmospheric Fog", "Atmospheric Fog", "Atmospheric Fog", 0, ["OFF", "Mist", "Dense"]], ["Color Profile", "Color Profile", "Color Profile", 1, ["OFF", "Dark", "Red", "Cyan", "Noir"]],
			["HDR Glow Level", "Engine HDR Glow", "Engine HDR Glow", 0, ["OFF", "1.0x", "2.0x", "3.0x"]], ["Upscaler Mode", "Upscaler", "Upscaler", 0, ["xBRZ", "None"]], ["Wet Floor", "Wet Floor", "Wet Floor", true], ["Definitive Effects", "Definitive Effects", "Definitive Effects", true]]],
		["Audio", "Hang", [["Walking Sound", "Walking Sound", "Lépések hangja", true]]],
		["Gameplay", "Játékmenet", [["Friendly Fire", "Friendly Fire", "Baráti tűz", true], ["Randomize Quests", "Randomize Quests", "Véletlen küldetések", true, [], true], ["Run in Town", "Run in Town", "Futás a városban", false],
			["Quick Cast", "Quick Cast", "Gyors varázslás", false], ["Test Bard", "Test Bard", "Bárd osztály", false, [], true], ["Test Barbarian", "Test Barbarian", "Barbár osztály", false, [], true], ["Warlock Class", "Warlock class", "Boszorkánymester osztály", false, [], true],
			["Show Item Labels", "Show Item Labels", "Tárgyak címkéi", true], ["Auto Gold Pickup", "Auto Gold Pickup", "Arany felvétele", false], ["Heal Potion Pickup", "Heal Potion Pickup", "Gyógyitalok felvétele", 0, ["0", "1", "2", "4", "8", "16"]], ["Grab Input", "Grab Input", "Egér befogása", false]]],
		["Keymapping", "Billentyűk", [["Inventory", "Inventory", "Tárgyak", "I"]]]]
	var seq := 0
	var answer := {"seq": 0, "answer": ""}

	func _did(what: Array) -> void:
		calls.append(what)
		seq += 1

	# An action on items: the test says what the engine answers.
	func _item(what: Array) -> void:
		_did(what)

	func reply(text := "") -> void:
		answer = {"seq": int(answer["seq"]) + 1, "answer": text}

	func take() -> Array:
		var out := calls
		calls = []
		return out

	func is_game_running() -> bool:
		return in_game

	func is_engine_ready() -> bool:
		return true

	func set_ui_panels(left: int, right: int) -> void:
		_did(["panels", left, right])
		panels = Vector2i(left, right)

	func get_ui_panels() -> Vector2i:
		return panels

	func get_hud_state_hashes() -> PackedInt64Array:
		return PackedInt64Array([hash([equipment, backpack, gold]), hash(belt), hash(info), hash(book), hash(quests), hash([stash, stash_info])])

	func get_last_action_seq() -> int:
		return seq

	func get_player_hp() -> int:
		return hp

	func get_player_max_hp() -> int:
		return 90

	func get_cursor_id() -> int:
		return cursor

	func cancel_targeting_cursor() -> void:
		_did(["cancel_cursor"])
		cursor = 1

	func use_cursor_at(cell: Vector2i) -> void:
		_did(["cursor_at", cell])

	func use_cursor_on_item(from: int, index: int) -> void:
		calls.append(["cursor_on", from, index])      # `seq` moves on when the test says the engine has done it

	func get_cursor_spell() -> int:
		return cursor_spell

	func get_dungeon_light_grid() -> PackedByteArray:
		return PackedByteArray()

	func get_active_monsters_data() -> Array:
		return monsters

	func get_active_items() -> Array:
		return []

	func get_active_objects() -> Array:
		return objects

	func get_level_triggers() -> Array:
		return []

	func get_active_missiles() -> Array:
		return []

	func has_held_item() -> bool:
		return false

	func interact_with_monster(id: int) -> void:
		_did(["monster", id])

	func interact_with_object(id: int, x: int, y: int) -> void:
		_did(["object", id, x, y])

	func get_player_equipment() -> Array:
		return equipment.duplicate(true)

	func get_player_backpack() -> Array:
		return backpack.duplicate(true)

	func get_player_gold() -> int:
		return gold

	func get_belt_items() -> Array:
		var out := []
		for slot in 8:
			var here := belt.filter(func(i): return i["slot"] == slot)
			out.append(here[0].duplicate() if not here.is_empty() else {"slot": slot, "type": 0, "name": "", "count": 0})
		return out

	func get_stash_items() -> Array:
		return stash.duplicate(true)

	func get_stash_info() -> Dictionary:
		return stash_info.duplicate()

	func stash_change_page(delta: int) -> void:
		_did(["page", delta])

	var pact := {}
	func get_pact_state() -> Dictionary: return pact.duplicate(true)
	func get_character_info() -> Dictionary:
		return info.duplicate()

	func add_attribute_point(i: int) -> void:
		_did(["point", i])

	func get_player_spell() -> int:
		return ready[0]

	func get_player_spell_type() -> int:
		return ready[1]

	func get_available_spells() -> Array:
		return spells.duplicate(true)

	var info_extra := {}
	func get_spell_info(id: int, type: int) -> Dictionary:
		if type == 2:
			return {"spell_id": id, "spell_type": type, "name": "x", "type_text": "2 Scrolls", "level": 0, "mana": 0, "detail": "", "can_cast": true}
		return {"spell_id": id, "spell_type": type, "name": "x", "type_text": "Level 3", "level": 3, "mana": 6, "detail": "Damage: 4 - 9", "can_cast": true}.merged(info_extra, true)

	func get_spell_book_entries() -> Array:
		return book.duplicate(true)

	func bind_spell_hotkey(id: int, type: int, slot: int) -> void:
		_did(["bind", id, type, slot])

	func get_quests_info() -> Array:
		return quests.duplicate(true)

	func select_quest(index: int) -> void:
		_did(["quest", index])

	func equip_item(cell: int, body := -1) -> void:
		_item(["equip", cell, body])

	func take_off(body: int) -> void:
		_item(["take_off", body])

	func drop_item(from: int, index: int) -> void:
		_item(["drop", from, index])

	func move_item(from: int, index: int, to: int, to_index: int) -> void:
		_item(["move", from, index, to, to_index])

	func stow_held_item(on_floor: bool) -> void:
		_item(["stow", on_floor])

	func get_item_answer() -> Dictionary:
		return answer

	func use_inventory_slot(type: int, index: int) -> void:
		_did(["use", type, index])

	func use_belt_slot(index: int) -> void:
		_did(["use_belt", index])

	func click_inventory_slot(type: int, index: int, _shift: bool, _ctrl: bool) -> void:
		_did(["click", type, index])

	func get_language_code() -> String:
		return lang

	func is_class_allowed(id: int) -> bool:
		return id < 4 or bool(setting(["Test Bard", "Test Barbarian", "Warlock Class"][id - 4]))

	func setting(key: String) -> Variant:
		for cat in settings:
			for e in cat[2]:
				if e[0] == key:
					return e[3]
		return null

	func get_settings_categories() -> Array:
		return range(settings.size()).map(func(i): return {"id": i, "name": settings[i][1 if lang == "hu" else 0]})

	func get_settings_entries(cat: int) -> Array:
		return range(settings[cat][2].size()).map(func(i):
			var e: Array = settings[cat][2][i]
			return {"id": i, "key": e[0], "name": e[2 if lang == "hu" else 1], "type": 0 if e[3] is bool else (1 if e[3] is int else 2), "bool_val": e[3] is bool and e[3],
				"list_index": e[3] if e[3] is int else 0, "list_options": e[4] if e.size() > 4 else [], "fixed_in_game": e.size() > 5})

	func set_setting_bool(cat: int, id: int, on: bool) -> void:
		settings[cat][2][id][3] = on
		calls.append(["setting", settings[cat][2][id][0], on])

	func set_setting_list(cat: int, id: int, index: int) -> void:
		settings[cat][2][id][3] = index
		calls.append(["setting", settings[cat][2][id][0], index])
		if cat == 0:
			lang = ["de", "en", "hu"][index]

	func save_settings() -> void:
		saves += 1

	func get_music_volume() -> int:
		return music

	func get_sound_volume() -> int:
		return sound

	func get_speed() -> int:
		return speed

	func set_music_volume(v: int) -> void:
		music = v

	func set_sound_volume(v: int) -> void:
		sound = v

	func set_speed(v: int) -> void:
		speed = v

	func set_gamma(v: int) -> void:
		calls.append(["gamma", v])

	func is_modal_active() -> bool:
		return modal

	func get_modal_type() -> int:
		return modal_type

	func get_current_menu_items() -> Array:
		return rows.duplicate(true)

	func is_player_dead() -> bool:
		return dead

	func is_qtext_active() -> bool:
		return not qtext.is_empty()

	func get_qtext_title() -> String:
		return "Ogden"

	func get_qtext_lines() -> Array:
		return qtext

	func dismiss_qtext() -> void:
		_did(["dismiss"])

	func activate_modal_item(i: int) -> void:
		_did(["row", i])

	func select_modal_item(i: int) -> void:
		_did(["select", i])

	func send_key_event(key: int, pressed: bool) -> void:
		_did(["key", key, pressed])

	func get_gold_dialog_info() -> Dictionary:
		return gold_dialog

	func gold_dialog_set_value(v: int) -> void:
		_did(["gold", v])

	func gold_dialog_confirm() -> void:
		_did(["gold_ok"])

	func gold_dialog_cancel() -> void:
		_did(["gold_cancel"])

	func gold_dialog_open_withdraw() -> void:
		_did(["withdraw"])

	func get_store_goods() -> Dictionary:
		return goods.duplicate(true)

	func get_store_rev() -> Vector2i:
		return Vector2i(0 if goods.is_empty() else 1, deals)

	func store_deal(index: int) -> void:
		_did(["deal", index])

	func get_store_answer() -> Dictionary:
		return deal_answer

	func send_input(_type: int, _code: int, _state: int, _x: int, _y: int) -> void:
		pass

	func touch_main(pressed: bool) -> void:
		calls.append(["main", pressed])

	func set_touch_controls(_on: bool) -> void:
		pass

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


class MockView extends Node2D:
	var world_root := Node2D.new()
	var camera := Node2D.new()
	var zoom := 2.0
	var item_label_scale := 1.0
	var label_room = null
	var item_nodes := {}

	func _init() -> void:
		add_child(world_root)
		add_child(camera)

	func set_zoom(z: float) -> void:
		zoom = z

	func camera_zoom() -> float:
		return zoom

	func is_town_level() -> bool:
		return false


## An item as the bridge gives it. `more` overwrites.
static func item(name: String, cell: int, more := {}) -> Dictionary:
	var d := {"name": name, "slot_id": -1, "type": 0, "misc_id": 0, "curs": 0, "curs_id": 12, "quality": 0, "stats": "", "cell_x": cell % 10, "cell_y": cell / 10,
		"cell_w": 1, "cell_h": 1, "can_use": true, "is_identified": true, "durability": 0, "max_durability": 0, "value": 10, "inv_list_index": 0,
		"min_dam": 0, "max_dam": 0, "ac": 0, "place": ""}
	d.merge(more, true)
	return d


static func sword(cell: int, more := {}) -> Dictionary:
	var d := item("Short Sword", cell, {"type": 1, "curs_id": 76, "cell_h": 3, "stats": "Damage: 2-6  Dur: 24/24\nRequired Strength: 18", "min_dam": 2, "max_dam": 6,
		"place": "hand", "durability": 24, "max_durability": 24})
	d.merge(more, true)
	return d


static func cape(cell: int, more := {}) -> Dictionary:
	var d := item("Cape", cell, {"type": 6, "curs_id": 161, "cell_w": 2, "cell_h": 3, "stats": "Armor: 3  Dur: 12/12", "ac": 3, "place": "body", "durability": 12, "max_durability": 12})
	d.merge(more, true)
	return d


static func potion(cell: int, more := {}) -> Dictionary:
	var d := item("Potion of Healing", cell, {"misc_id": 3, "curs_id": 44})
	d.merge(more, true)
	return d


static func ring(cell: int, more := {}) -> Dictionary:
	var d := item("Ring", cell, {"type": 12, "curs_id": 24, "place": "ring"})
	d.merge(more, true)
	return d


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	create_timer(50.0).timeout.connect(func(): print("FAIL: it hangs"); quit(1))
	_run()


func _tests() -> void:
	pass


func _run() -> void:
	bridge = MockBridge.new()
	hud = HudRootScene.instantiate()
	root.add_child(hud)
	hud.set_bridge(bridge)
	touch = TouchHud.new()
	dialogs = ModalRoot.new()
	touch.setup(bridge, hud, func(): return game and not dialogs.visible, func(): return view)
	root.add_child(touch)
	var over := CanvasLayer.new()
	over.layer = 120
	over.add_child(dialogs)
	root.add_child(over)
	dialogs.use_panels(touch.rows, touch.speech, touch.gold, touch.shop, touch.options)      # in the game's order
	dialogs.set_bridge(bridge, hud.model)
	await _glass(SCREEN, PX_MM)
	bridge.take()
	await _tests()
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)


# A phone's glass. A headless window has no size of its own, so the content's is set.
func _glass(screen: Vector2, px_mm: float, safe := Rect2()) -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(screen)
	touch.place(screen, px_mm, safe)
	await _frames()


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


# What the phone sends: the finger, and the mouse that Godot makes of it when nobody took the finger.
func _finger(at: Vector2, pressed: bool) -> void:
	var finger := InputEventScreenTouch.new()
	finger.position = at
	finger.pressed = pressed
	if touch.handle(finger):
		return
	var mouse := InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	mouse.position = at
	mouse.global_position = at
	mouse.pressed = pressed
	root.push_input(mouse, true)


func _slide(from: Vector2, to: Vector2) -> void:
	var finger := InputEventScreenDrag.new()
	finger.position = to
	finger.relative = to - from
	if touch.handle(finger):
		return
	var mouse := InputEventMouseMotion.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	mouse.position = to
	mouse.global_position = to
	mouse.relative = to - from
	root.push_input(mouse, true)


func _tap(at: Vector2) -> void:
	_finger(at, true)
	_finger(at, false)
	await _frames()


# Down, along in ten steps, and not yet up.
func _pull(from: Vector2, to: Vector2) -> void:
	_finger(from, true)
	for i in 10:
		_slide(from.lerp(to, i / 10.0), from.lerp(to, (i + 1) / 10.0))
	await _frames()


func _buttons(under: Node) -> Array:
	return under.find_children("*", "", true, false).filter(func(n): return n is TouchButton and n.is_visible_in_tree())


func _button(under: Node, text: String) -> TouchButton:
	for b: TouchButton in _buttons(under):
		if b.text == text:
			return b
	return null


func _press(under: Node, text: String) -> void:
	var b := _button(under, text)
	_check(b != null, "there is a button \"%s\"" % text)
	if b != null:
		await _tap(b.get_global_rect().get_center())


func _open(left: int, right: int) -> void:
	hud.panels.show_both(left, right)
	await _frames()
	bridge.take()
