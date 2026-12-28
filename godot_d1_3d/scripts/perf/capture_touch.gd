extends SceneTree

# Pictures of the touch HUD in the running game (plan item 88, stage 2), made with fingers only. Started by
# scripts/capture_touch.sh, which sets TOUCH_SLOT, TOUCH_OUT and the shape of the screen.

var ctrl
var touch
var bridge
var out := OS.get_environment("TOUCH_OUT")


func _initialize() -> void:
	ctrl = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(ctrl)
	_go()


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _finger(i: int, at: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at
	Input.parse_input_event(e)


func _tap(at: Vector2) -> void:
	_finger(0, at, true)
	await _wait(0.06)
	_finger(0, at, false)
	await _wait(0.35)


func _give(items: Array) -> void:
	for it in items:
		bridge.dev_debug_command(10, it)
		await _wait(0.12)


func _cell(page: Node, from: int, index: int) -> Vector2:
	var grid = page.grids[from]
	return grid.get_global_rect().position + grid.rect_of(index).get_center()


# The top left cell of the first item in the bag with that name.
func _bag_cell(name: String) -> int:
	for i: Dictionary in bridge.get_player_backpack():
		if i["name"] == name:
			return int(i["cell_y"]) * 10 + int(i["cell_x"])
	return -1


# The full screens (stage 3), with things from the engine's item table.
func _sheets(which: PackedStringArray) -> void:
	bridge.dev_debug_command(11, 0)
	await _give([0, 0, 48, 54, 71, 119])
	for name in ["Cap", "Cape", "Buckler", "Short Sword"]:
		bridge.equip_item(_bag_cell(name))
		await _wait(0.15)
	await _give([156, 159])
	for name in ["Ring", "Amulet"]:
		bridge.equip_item(_bag_cell(name))
		await _wait(0.15)
	await _give([77, 79, 77, 77, 79, 94, 98, 112, 77, 79, 77, 77, 83, 3, 49, 70, 156 + 1000000, 132])
	var sheet = touch.sheet
	if "bag" in which:
		await _tap(touch.bag.at)
		await _shot("bag")
		var bag = sheet.pages[&"bag"]
		await _tap(_cell(bag, 1, _bag_cell("Club")))
		await _shot("bag_compare")
		await _tap(_cell(bag, 1, _bag_cell("Full Plate Mail")))
		await _shot("bag_red")
		hud_close()
	if "hero" in which:
		ctrl.hud.panels.show_both(1, 0)
		await _shot("hero")
		hud_close()
	if "book" in which:
		ctrl.hud.panels.show_both(3, 0)
		await _wait(0.4)
		var book = sheet.pages[&"book"]
		await _tap(book.cells[1].get_global_rect().get_center())
		await _shot("book")
		hud_close()
	if "quests" in which:
		ctrl.hud.panels.show_both(2, 0)
		await _wait(0.4)
		await _tap(sheet.pages[&"quests"].list.row_rect(1).get_center())
		await _shot("quests")
		hud_close()


	if "options" in which:
		ctrl.hud.send_key(KEY_ESCAPE)
		await _wait(0.6)
		await _shot("pause")
		var texts: Array = touch.rows.list.rows.map(func(r): return str(r["text"]))
		await _tap(touch.rows.list.row_rect(texts.find("Options")).get_center())
		await _wait(0.4)
		await _options(touch.options)
		touch.back()
		await _wait(0.6)
		await _shot("after_options")
		touch.back()
		await _wait(0.6)

	if "quest" in which:                # a speech without anybody by name: they have other names in other languages
		bridge.select_quest(1)
		await _wait(1.0)
		await _shot("quest")
		bridge.dismiss_qtext()
		await _wait(0.5)
	if "map" in which:
		bridge.send_key_event(Minimap.TAB, true)
		bridge.send_key_event(Minimap.TAB, false)
		await _wait(1.0)
		await _shot("map")
		bridge.send_key_event(Minimap.TAB, true)
		bridge.send_key_event(Minimap.TAB, false)
		await _wait(0.5)
	if "talk" in which:
		await _talk_to(0, "")
		await _shot("talk")
		await _pick("Talk to")
		if touch.rows.is_visible_in_tree():      # with quests to speak of he offers a list first
			await _pick("Gossip")
		await _shot("speech")
		touch.back()
		await _wait(0.4)
		touch.back()
		await _wait(0.4)
		await _pick("basic")
		await _tap(touch.shop.list.row_rect(1).get_center())
		await _shot("shop_buy")
		touch.back()
		await _wait(0.4)
		await _pick("Sell")
		await _tap(touch.shop.list.row_rect(0).get_center())
		await _shot("shop_sell")
		touch.back()
		await _wait(0.4)
		touch.back()
		await _wait(0.4)
	if "stash" in which:
		await _talk_to(GILLIAN, "torage")
		await _wait(0.6)
		var stash = sheet.pages[&"stash"]
		await _shot("stash")
		for name in ["Club", "Full Plate Mail", "Large Axe"]:
			bridge.move_item(1, _bag_cell(name), 3, -1)
			await _wait(0.3)
		await _tap(_cell(stash, 3, stash.grids[3].items.keys()[0]))
		await _shot("stash_choice")
		hud_close()
		await _wait(0.4)
	if "gold" in which:
		await _tap(touch.bag.at)
		var bag = sheet.pages[&"bag"]
		await _tap(_cell(bag, 1, _bag_cell("Gold")))
		bag._on_action(&"split")
		await _wait(0.5)
		await _shot("gold")
		touch.back()
		await _wait(0.4)
		hud_close()
		await _wait(0.4)
	if "target" in which:
		await _read_scroll("Scroll of Identify")
		await _shot("target_item")
		await _tap(_cell(sheet.pages[&"bag"], 1, _bag_cell("Ring")))
		await _wait(0.5)
		await _shot("identified")
		hud_close()
		await _wait(0.4)
	if "menu" in which:
		await _tap(touch.menu.at)
		await _wait(0.5)
		await _shot("pause")
		touch.back()
		await _wait(0.5)
	if "video" in which:                # Lazarus' scene, with a finger held on it
		bridge.dev_debug_command(5, 0)
		await _wait(2.5)
		_finger(0, touch._screen * Vector2(0.75, 0.55), true)
		await _wait(0.5)
		await _shot("video")
		await _wait(1.0)
		_finger(0, touch._screen * Vector2(0.75, 0.55), false)
		await _wait(1.5)
		await _shot("after_video")
	if "death" in which:                # the last one: he is dead after it
		bridge.dev_debug_command(15, -2000)
		await _wait(4.0)
		await _shot("death")


# By the bag's own button; a moment later the engine asks for its target.
func _read_scroll(name: String) -> void:
	await _tap(touch.bag.at)
	var bag = touch.sheet.pages[&"bag"]
	await _tap(_cell(bag, 1, _bag_cell(name)))
	bag._on_action(&"use")
	await _wait(1.5)


const Minimap = preload("res://scripts/ui/touch/touch_minimap.gd")
const TALK := 8
const GILLIAN := 4


# To a townsman, and on through the row that has the word.
func _talk_to(who: int, word: String) -> void:
	bridge.dev_debug_command(TALK, who)
	await _wait(0.6)
	if word != "":
		await _pick(word)


func _pick(word: String) -> void:
	var rows: Array = touch.rows.list.rows
	for i in rows.size():
		if word in rows[i]["text"]:
			await _tap(touch.rows.list.row_rect(i).get_center())
			await _wait(0.3)
			return
	push_error("no row with " + word)


func hud_close() -> void:
	ctrl.hud.panels.close_all()


func _shot(what: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [out, what])
	print("[TOUCH] ", what)


func _options(options) -> void:
	for i in 4:
		await _tap(options.tabs[i].get_global_rect().get_center())
		await _wait(0.3)
		await _shot("options%d" % i)
	await _tap(options.tabs[0].get_global_rect().get_center())
	await _tap(options.list.row_rect(1).get_center())          # the quality: a list of choices
	await _wait(0.3)
	await _shot("options_choice")
	options.back()


# The menus before the game (stage 4), on copies of the test heroes.
func _menus(which: PackedStringArray) -> void:
	touch = ctrl.touch_hud
	var menu = ctrl.main_menu_instance
	var menus = touch.menus
	while bridge.get_menu_mode() != 1:
		await _wait(0.2)
	await _wait(2.5)
	if "main" in which:
		await _shot("main")
	if "options" in which:
		await _tap(menus.main.entries[1].get_global_rect().get_center())
		await _options(menus.options)
		menus.back()
	if "files" in which:
		await _tap(menus.main.entries[1].get_global_rect().get_center())
		menus.options.show_tab(2)
		menus.options._open_files()
		menus.options.files.changed = true
		menus.options.files.message = "DIABDAT.MPQ is cut short. Copy it to the phone once more."
		menus.options.files.refresh()
		await _wait(0.3)
		await _shot("files")
		menus.back()
		menus.back()
	await _tap(menus.main.entries[0].get_global_rect().get_center())
	await _wait(3.0)
	if "heroes" in which:
		await _tap(menus.heroes.list.row_rect(1).get_center())
		await _wait(1.0)
		await _shot("heroes")
	if "delete" in which:
		await _tap(menus.heroes.delete.get_global_rect().get_center())
		await _shot("delete")
		menus.back()
	if "new" in which or "keyboard" in which:
		await _tap(menus.heroes.create.get_global_rect().get_center())
		await _tap(menus.new_hero.classes[int(OS.get_environment("TOUCH_CLASS")) if OS.has_environment("TOUCH_CLASS") else 1].get_global_rect().get_center())
		await _wait(1.0)
		await _shot("new")
		if "keyboard" in which:
			menus.new_hero.keyboard = func() -> int: return roundi(root.get_visible_rect().size.y * 0.45)
			await _wait(0.3)
			await _shot("keyboard")


func _go() -> void:
	await process_frame
	await process_frame
	bridge = ctrl.diablo_bridge
	while not bridge.is_engine_ready():
		await _wait(0.2)
	if OS.get_environment("TOUCH_MENU") != "":
		await _menus(OS.get_environment("TOUCH_MENU").split(","))
		quit()
		return
	var town := OS.get_environment("TOUCH_TOWN") == "1"
	bridge.menu_select_single_player()
	await _wait(1.0)
	bridge.launch_hero_game(int(OS.get_environment("TOUCH_SLOT")), 0, not town)
	while not bridge.is_game_running():
		await _wait(0.2)
	await _wait(5.0)
	touch = ctrl.touch_hud
	var mm: float = touch.layout["mm"]
	print("[TOUCH] screen %s, %.1f px per mm" % [root.get_visible_rect().size, mm])
	bridge.dev_debug_command(4, 0)      # god mode: the hero stands still for his pictures
	for spell in [[1, 1, 0], [14, 1, 1], [6, 1, 2]]:
		bridge.bind_spell_hotkey(spell[0], spell[1], spell[2])
	await _wait(0.6)
	if OS.get_environment("TOUCH_SHEETS") != "":
		await _sheets(OS.get_environment("TOUCH_SHEETS").split(","))
		quit()
		return
	if town:
		await _shot("town")
		quit()
		return

	if touch.main.kind == "stairs":        # the test heroes arrive beside them
		await _shot("stairs")
	_finger(0, touch.stick.at, true)
	_drag(0, touch.stick.at + Vector2(0.7, 0.5) * touch.stick.radius)
	await _wait(0.4)
	_finger(1, touch.main.at, true)
	await _wait(0.5)
	await _shot("fight")
	_finger(1, touch.main.at, false)
	_finger(0, touch.stick.at, false)
	await _wait(0.4)

	_finger(1, touch.skills[1].at, true)
	_drag(1, touch.skills[1].at + Vector2(-5.5, -2.0) * mm)
	await _wait(0.3)
	await _shot("aim")
	_drag(1, touch.skills[1].at)
	_finger(1, touch.skills[1].at, false)

	_finger(1, touch.skills[3].at, true)
	await _wait(0.6)
	_finger(1, touch.skills[3].at, false)
	if not touch.choice.cells.is_empty():
		_finger(1, touch.choice.cells[2].get_center(), true)
	await _wait(0.2)
	await _shot("choice")
	touch.fingers.release_all()
	_finger(1, touch.main.at, false)
	await _wait(0.2)

	bridge.dev_debug_command(11, 0)
	await _give([112])
	await _read_scroll("Scroll of Teleport")
	await _shot("target_place")
	touch.back()
	await _wait(0.3)

	ctrl.hud.model.vitals_changed.emit(24, 200, 60, 180)
	await _wait(0.35)
	await _shot("low_life")
	quit()
