extends SceneTree

# Plan item 116: the panels of the PC's HUD grow with the picture (the owner: at 1440p the inventory is small). Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const ModalRoot = preload("res://scripts/ui/modal_root.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")
const GameLanguage = preload("res://scripts/ui/game_language.gd")
const SMALL := Vector2(1280, 720)
const FULL_HD := Vector2(1920, 1080)
const QHD := Vector2(2560, 1440)

var failures := 0


func check(label: String, condition: bool) -> void:
	print(("PASS  " if condition else "FAIL  ") + label)
	if not condition:
		failures += 1


## Where the bar begins under a window, with its orbs and their horns and wings.
func _bar_top(hud, window: Control) -> float:
	return hud.bar.top_over(window.get_rect().position.x, window.get_rect().end.x)


## With room to spare: Windows writes the same letters up to 3 px higher in all (0.2.8, seen under Wine).
func _over_the_bar(hud, window: Control) -> bool:
	return window.get_rect().end.y < _bar_top(hud, window) - 6.0 and window.get_rect().position.y >= 0.0


func _lay(hud, screen: Vector2) -> void:
	hud.bar.layout_for(screen)
	hud._layout_panels(screen)
	await process_frame
	await process_frame


func _initialize() -> void:
	check("720p stays as it was, 1440p is 1.6 times that", UiScale.of(SMALL) == 1.0 and is_equal_approx(UiScale.of(QHD), 1.6))
	check("a narrow window does not get wider panels than it has room for", UiScale.of(Vector2(1000, 2000)) == 1.0)
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	await process_frame                  # it lays itself out for the window of this test, 64 x 64
	var bag = hud.inventory_panel
	var sheet = hud.character_panel
	bag.visible = true
	sheet.visible = true
	var staff := {"cell_x": 3, "cell_y": 1, "cell_w": 2, "cell_h": 3, "name": "Staff", "curs_id": 1}
	bag.apply([], [staff], 1234)
	await _lay(hud, SMALL)
	var small: Vector2 = bag.size / UiScale.now(bag)      # at 720p there is hardly room for the bag
	var small_font: int = sheet.stat_labels[0].get_theme_font_size("font_size")
	var small_sheet: Vector2 = sheet.size
	check("the staff lies over its cells", _covers(bag, 13))
	for screen: Vector2 in [FULL_HD, QHD, SMALL, QHD]:
		await _lay(hud, screen)
		var k: float = UiScale.now(bag)
		check("%s: it is nearly as large as it should be: %.2f" % [screen, k], k > 0.95 * UiScale.of(screen))
		check("%s: the bag is %.1f times as large %s" % [screen, k, bag.size], absf(bag.size.x - small.x * k) < 4.0 and absf(bag.size.y - small.y * k) < 24.0)
		check("its cells are square and %d wide" % roundi(bag.CELL * k), (bag.cells[0].size - Vector2.ONE * bag.CELL * k).abs() < Vector2.ONE)
		check("what lies there still covers its cells", _covers(bag, 13))
		bag.apply([], [staff], 1234)
		check("also when it is drawn anew", _covers(bag, 13))
		check("the sheet grows, its letters too %s" % sheet.size, absf(sheet.size.x - small_sheet.x * UiScale.of(screen)) < 4.0
				and sheet.stat_labels[0].get_theme_font_size("font_size") == roundi(small_font * UiScale.of(screen)))
		check("both are on the screen, over the bar and beside each other", Rect2(Vector2.ZERO, screen).encloses(bag.get_rect())
				and _over_the_bar(hud, bag) and _over_the_bar(hud, sheet) and not bag.get_rect().intersects(sheet.get_rect()))
	await _frames(hud)
	await _demons(hud, sheet)
	sheet.visible = false
	await _book(hud)
	hud.stash_panel.visible = true
	await _lay(hud, FULL_HD)
	check("the stash, the highest, ends over the bar %s" % hud.stash_panel.get_rect(), _over_the_bar(hud, hud.stash_panel))
	await _shops()
	print("ALL PASS" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures > 0 else 0)


## The stone frame (plan item 145): the title in its middle on its plate, all else inside, in every language.
func _frames(hud) -> void:
	hud.set_process(false)
	var all := [hud.character_panel, hud.spellbook_panel, hud.quest_panel, hud.stash_panel, hud.inventory_panel, hud.message_log]
	for language: String in ["en"] + GameLanguage.CODES:
		GameLanguage.use(language)
		var bad := []
		for screen: Vector2 in [SMALL, FULL_HD, QHD, Vector2(3440, 1440), Vector2(3840, 2160)] if language in ["en", "de", "ru", "hu"] else [QHD]:
			for p: Control in all:
				p.visible = true
			await _lay(hud, screen)
			for p: Control in all:
				var frame := p.get_global_rect()
				var plate: Rect2 = p.title_plate.get_global_rect()
				var word: float = p.title_label.get_theme_font("font").get_string_size(p.title_label.tr(p.title_label.text), HORIZONTAL_ALIGNMENT_LEFT, -1, p.title_label.get_theme_font_size("font_size")).x
				if absf(plate.get_center().x - frame.get_center().x) > 1.5 or word > plate.size.x - 8.0 or plate.intersects(p.close_button.get_global_rect()):
					bad.append([p.name, screen, "title", plate, word, p.close_button.get_global_rect()])
				var inside := frame.grow(-14.0 * UiScale.now(p))
				if not inside.encloses(p.close_button.get_global_rect()) or not inside.encloses(p.content.get_global_rect()):
					bad.append([p.name, screen, "content", frame, p.content.get_global_rect(), p.close_button.get_global_rect()])
				if not _over_the_bar(hud, p) or not Rect2(Vector2.ZERO, screen).encloses(frame):
					bad.append([p.name, screen, "bar", frame, _bar_top(hud, p)])
			if screen == SMALL:
				for p: Control in all.slice(0, 4):
					for other: Control in all:
						other.visible = other == p
					var line := Rect2(hud.beside_windows(Rect2(40, 75, 70, 24)), Vector2(70, 24))
					if line.intersects(p.get_global_rect()) or not is_equal_approx(line.position.y, 75.0):
						bad.append([p.name, screen, "the line of the frame counter", line])
		check("%s: every window's title and content are in its frame, and it ends over the bar %s" % [language, bad], bad.is_empty())
	GameLanguage.use("en")
	for p: Control in all:
		p.visible = p == hud.character_panel or p == hud.inventory_panel
	hud.set_process(true)


# A Warlock's sheet: the lines of his bound ones come after the panel got its size (until 0.2.7 they stayed small for that).
func _demons(hud, sheet) -> void:
	hud.set_process(false)               # it would hide the sheet: no game runs here
	sheet.visible = true
	await _lay(hud, QHD)
	var ones := range(3).map(func(i): return {"name": "Overlord", "hp": 100 + i, "max_hp": 120})
	var pact := {"held_life": 99, "limit": 3, "bound": [4, 5, 6], "bound_ones": ones, "demon_id": 0, "demon_hp": 278, "demon_max_hp": 278,
		"demon_name": "Hellspawn", "demon_alive": true, "demon_to_hit": 95, "demon_dmg_min": 16, "demon_dmg_max": 42, "demon_armor": 35}
	sheet.apply_demons(pact)
	var letters: Array = sheet.bound_grid.get_children().filter(func(l): return l.visible).map(func(l): return l.get_theme_font_size("font_size"))
	var others: int = sheet.demon_labels["life"].get_theme_font_size("font_size")
	check("the lines of the bound ones are as large as the others %s, %d" % [letters, others], letters.size() == 6 and letters.all(func(n): return n == others))
	# all there can be on it: points to spend, a full purse, his demon and three bound ones (0.2.8: it covered the life orb)
	var info := {"name": "WWWWWWWWWWWWWWW", "class": 6, "level": 50, "gold": 9999999, "exp": 1583495809, "next_exp": 1583495809, "stat_pts": 145,
		"dmg_min": 100, "dmg_max": 200, "to_hit": 100, "armor": 200, "res_magic": 75, "res_fire": 75, "res_lightning": 75,
		"hp": 1333, "max_hp": 1333, "mana": 1333, "max_mana": 1333}
	for language: String in ["en"] + GameLanguage.CODES:
		GameLanguage.use(language)
		sheet.apply(info)
		sheet.apply_demons(pact)
		for screen: Vector2 in [FULL_HD, QHD, Vector2(3840, 2160)]:
			await _lay(hud, screen)
			check("%s, %s: a Warlock's full sheet ends well over the bar: %d, %d" % [language, screen, sheet.get_rect().end.y, _bar_top(hud, sheet)], _over_the_bar(hud, sheet))
			check("%s: it is on the screen, and no wider than the others' %s" % [language, sheet.size.x], sheet.is_visible_in_tree() and absf(sheet.size.x - sheet.WIDTH * UiScale.now(sheet)) < 2.0 and UiScale.now(sheet) > 0.85 * UiScale.of(screen))
	GameLanguage.use("en")
	hud.set_process(true)


# A Warlock's page says what every spell does (0.2.8): higher than the screen, so its rows scroll and the panel ends over the bar.
func _book(hud) -> void:
	var book = hud.spellbook_panel
	hud.set_process(false)               # it would hide the book: no game runs here
	book.visible = true
	var entries := range(7).map(func(i): return {"spell_id": 53, "spell_type": 1, "name": "Blood Ritual", "level": 1, "life_cost": 14, "type_text": "Level 1", "can_cast": true,
			"detail": "Damage: 28 - 38", "note": "Kills a bound demon and strikes all enemies around it. You get 25% of the life it had left. ".repeat(5 if i == 0 else 1)})
	for screen: Vector2 in [SMALL, FULL_HD, QHD, Vector2(3840, 2160)]:
		book.apply(0, entries)
		for n in 3:                      # words wrap anew when the width is known, and move the rows under them
			await _lay(hud, screen)
		check("%s: a Warlock's book ends over the bar: %d, %d" % [screen, book.get_rect().end.y, _bar_top(hud, book)], _over_the_bar(hud, book))
		check("and is as wide as ever %s" % book.size.x, absf(book.size.x - book.WIDTH * UiScale.of(screen)) < 2.0)
		var last: Control = book.entry_rows[6]
		check("the last one is below", not book.scroll.get_global_rect().encloses(last.get_global_rect()))
		book.scroll.scroll_vertical = 100000
		await process_frame
		await process_frame
		check("and can be scrolled to", book.scroll.get_global_rect().grow(1.0).encloses(last.get_global_rect()))
		book.apply(0, entries)
		await process_frame
		check("it stays there when the engine tells the page again", book.scroll.scroll_vertical > 0)
		book.apply(1, entries)
		await process_frame
		check("another page begins at its top", book.scroll.scroll_vertical == 0)
	await _wheel(book)
	book.visible = false
	hud.set_process(true)


## What nothing on the screen took: the game's view zooms by it.
class Behind extends Node:
	var turns := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			turns += 1


# The wheel over the book turns the book, also at its end, and never the zoom of the map behind it.
func _wheel(book) -> void:
	var behind := Behind.new()
	root.add_child(behind)
	var on_it: Vector2 = book.scroll.get_global_rect().get_center()
	var beside := Vector2(root.size) - Vector2(20, 300)
	var turn := func(at: Vector2) -> void:
		for pressed in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_WHEEL_DOWN
			event.pressed = pressed
			event.position = at
			event.global_position = at
			root.push_input(event, true)
	turn.call(beside)
	check("beside the book it reaches the map (%d)" % behind.turns, behind.turns == 1)
	turn.call(on_it)
	await process_frame
	check("over the book it turns the book", book.scroll.scroll_vertical > 0 and behind.turns == 1)
	book.scroll.scroll_vertical = 100000
	await process_frame
	turn.call(on_it)
	turn.call(book.get_global_rect().position + Vector2(60, 20))
	check("and at its end or over its title nothing (%d)" % behind.turns, behind.turns == 1)
	behind.queue_free()


# The picture of the thing at `cell` lies on its two by three cells.
func _covers(bag, cell: int) -> bool:
	var first: Control = bag.cells[cell]
	var last: Control = bag.cells[cell + 1 + 20] if cell + 21 < 40 else null
	if last == null:
		return false
	var over: Control = bag.overlays[cell]
	return over.position.is_equal_approx(first.position) and (over.position + over.size).is_equal_approx(last.position + last.size)


# The engine's own menus and lists in the middle of the screen.
func _shops() -> void:
	var modal := ModalRoot.new()
	root.add_child(modal)
	modal.visible = true
	var rows = modal.row_menu_panel
	var items := []
	for i in 9:
		items.append({"text": "Thing %d" % i, "price": 100, "enabled": true, "selectable": true})
	var widths := {}
	for screen: Vector2 in [SMALL, QHD, SMALL, QHD]:
		modal.set_anchors_preset(Control.PRESET_TOP_LEFT)
		modal.size = screen
		await process_frame
		modal.current_payload = {"mtype": 2, "items": items, "sel": 0}
		rows.apply(modal.current_payload)
		rows.visible = true
		await process_frame
		await process_frame
		widths[screen] = widths.get(screen, []) + [rows.size]
	check("a shop's list grows %s" % widths, absf(widths[QHD][0].x - widths[SMALL][0].x * 1.6) < 4.0 and absf(widths[QHD][0].y - widths[SMALL][0].y * 1.6) < 24.0)
	check("and comes out the same every time", widths[QHD][0] == widths[QHD][1] and widths[SMALL][0] == widths[SMALL][1])
	check("it stands in the middle", absf(rows.get_rect().get_center().x - QHD.x / 2.0) < 2.0 and absf(rows.get_rect().get_center().y - QHD.y / 2.0) < 2.0)
	modal.free()
