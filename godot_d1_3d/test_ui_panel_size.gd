extends SceneTree

# Plan item 116: the panels of the PC's HUD grow with the picture (the owner: at 1440p the inventory is small). Engine-free.

const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const ModalRoot = preload("res://scripts/ui/modal_root.gd")
const UiScale = preload("res://scripts/ui/ui_scale.gd")
const SMALL := Vector2(1280, 720)
const FULL_HD := Vector2(1920, 1080)
const QHD := Vector2(2560, 1440)

var failures := 0


func check(label: String, condition: bool) -> void:
	print(("PASS  " if condition else "FAIL  ") + label)
	if not condition:
		failures += 1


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
	var bag = hud.inventory_panel
	var sheet = hud.character_panel
	bag.visible = true
	sheet.visible = true
	var staff := {"cell_x": 3, "cell_y": 1, "cell_w": 2, "cell_h": 3, "name": "Staff", "curs_id": 1}
	bag.apply([], [staff], 1234)
	await _lay(hud, SMALL)
	var small: Vector2 = bag.size
	var small_font: int = sheet.stat_labels[0].get_theme_font_size("font_size")
	var small_sheet: Vector2 = sheet.size
	check("the staff lies over its cells", _covers(bag, 13))
	for screen: Vector2 in [FULL_HD, QHD, SMALL, QHD]:
		await _lay(hud, screen)
		var k: float = UiScale.of(screen)
		check("%s: the bag is %.1f times as large %s" % [screen, k, bag.size], absf(bag.size.x - small.x * k) < 4.0 and absf(bag.size.y - small.y * k) < 24.0)
		check("its cells are square and %d wide" % roundi(34 * k), bag.cells[0].size.is_equal_approx(Vector2.ONE * 34.0 * k))
		check("what lies there still covers its cells", _covers(bag, 13))
		bag.apply([], [staff], 1234)
		check("also when it is drawn anew", _covers(bag, 13))
		check("the sheet grows, its letters too %s" % sheet.size, absf(sheet.size.x - small_sheet.x * k) < 4.0
				and sheet.stat_labels[0].get_theme_font_size("font_size") == roundi(small_font * k))
		check("both are on the screen, over the bar and beside each other", Rect2(Vector2.ZERO, screen).encloses(bag.get_rect())
				and bag.get_rect().end.y < hud.bar.left_block_rect().position.y and not bag.get_rect().intersects(sheet.get_rect()))
	await _demons(hud, sheet)
	sheet.visible = false
	hud.stash_panel.visible = true
	await _lay(hud, FULL_HD)
	check("the stash, the highest, ends over the bar %s" % hud.stash_panel.get_rect(), hud.stash_panel.get_rect().end.y < hud.bar.left_block_rect().position.y)
	await _shops()
	print("ALL PASS" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures > 0 else 0)


# A Warlock's sheet: the lines of his bound ones come after the panel got its size (until 0.2.7 they stayed small for that).
func _demons(hud, sheet) -> void:
	await _lay(hud, QHD)
	var ones := range(3).map(func(i): return {"name": "Overlord", "hp": 100 + i, "max_hp": 120})
	sheet.apply_demons({"held_life": 99, "limit": 3, "bound": [4, 5, 6], "bound_ones": ones, "demon_id": 0, "demon_hp": 278, "demon_max_hp": 278,
		"demon_name": "Hellspawn", "demon_alive": true, "demon_to_hit": 95, "demon_dmg_min": 16, "demon_dmg_max": 42, "demon_armor": 35})
	var letters: Array = sheet.bound_grid.get_children().filter(func(l): return l.visible).map(func(l): return l.get_theme_font_size("font_size"))
	var others: int = sheet.demon_labels["life"].get_theme_font_size("font_size")
	check("the lines of the bound ones are as large as the others %s, %d" % [letters, others], letters.size() == 10 and letters.all(func(n): return n == others))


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
