extends SceneTree

# Plan item 155: the list of the checkpoints on the PC and on the phone, its words and price, the map's signs, the stone of each
# area. Engine-free: mock bridges. The rules themselves are the engine's: test_checkpoints_engine.gd.

const Words = preload("res://scripts/ui/checkpoint_words.gd")
const HudModel = preload("res://scripts/ui/hud_model.gd")
const HudRoot = preload("res://scripts/ui/hud_root.gd")
const Phone = preload("res://scripts/ui/touch/touch_checkpoints.gd")
const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const Marks = preload("res://scripts/ui/map/map_marks.gd")
const Stone = preload("res://scripts/remake/objects/checkpoint_stone.gd")
const Iso = preload("res://scripts/remake/remake_projection.gd")

const PC := Vector2(1920, 1080)
const GLASS := Vector2(2772, 1280)

var _fails := 0


class MockBridge extends RefCounted:
	var calls := []
	var open := false
	var list := {}

	func get_checkpoint() -> Dictionary:
		return {"level": 1, "cell": Vector2i(30, 30), "active": true, "open": open}

	func get_checkpoint_list() -> Dictionary:
		return list.duplicate(true)

	func travel_to_checkpoint(level: int) -> void:
		calls.append(["travel", level])

	func close_checkpoint_list() -> void:
		calls.append(["close"])


func check(label: String, cond: bool) -> void:
	print("  OK    " if cond else "  FAIL  ", label)
	if not cond:
		_fails += 1


func _init() -> void:
	_run.call_deferred()


static func _list(found: Array, here: int, price := "mana", hellfire := true) -> Dictionary:
	var ways := []
	for level in 25 if hellfire else 16:
		if level != 16:
			ways.append({"level": level, "kind": 0, "active": level == 0 or level in found, "here": level == here})
	return {"ways": ways, "price": price, "amount": 35, "left": 120}


func _run() -> void:
	_words()
	await _pc()
	_phone()
	_marks()
	_stones()
	print("ALL OK" if _fails == 0 else "%d FAIL" % _fails)
	quit(1 if _fails > 0 else 0)


func _words() -> void:
	var rows := Words.rows(_list([1], 0))
	var texts := rows.map(func(w): return w["text"])
	check("a line for each level, from the town down: %s" % [texts], texts.size() == 24 and texts.slice(0, 3) == ["Town", "Cathedral Lv1", "Cathedral Lv2"])
	check("Hell counts on, and Diablo's level is not there", "Catacombs Lv5" in texts and "Hell Lv13" in texts and "Hell Lv15" in texts and not "Hell Lv16" in texts)
	check("the Nest and the Crypt count from one", "Nest Lv1" in texts and texts.back() == "Crypt Lv4")
	check("fifteen and the town without Hellfire", Words.rows(_list([1], 0, "mana", false)).size() == 16)
	check("each area begins apart", rows.filter(func(w): return w["first"]).map(func(w): return w["level"]) == [1, 5, 9, 13, 17, 21])
	check("where he stands", Words.here(rows) == 0 and Words.here(Words.rows(_list([18], 18))) == 17)
	for pair in [["free", "Free to use"], ["mana", "Price: 35 mana"], ["charge", "Price: one charge of the staff (120 left)"],
			["scroll", "Price: one Town Portal scroll (120 left)"], ["missing", "Needs Town Portal: mana, a staff's charge or a scroll"]]:
		check(pair[1], Words.price(_list([], 0, pair[0])) == pair[1])
	var list := _list([1, 5], 1)
	check("he goes where one is active, not where he is, not where none was found", Words.can_go(list, list["ways"][5]) and Words.can_go(list, list["ways"][0])
			and not Words.can_go(list, list["ways"][1]) and not Words.can_go(list, list["ways"][2]))
	list["price"] = "missing"
	check("and nowhere without the price", not Words.can_go(list, list["ways"][5]))


func _pc() -> void:
	var bridge := MockBridge.new()
	var hud := HudRoot.new()
	root.add_child(hud)
	root.size = PC
	hud.set_bridge(bridge)
	hud.bar.layout_for(PC)
	hud._layout_panels(PC)
	var panel: Control = hud.checkpoint_panel
	bridge.list = _list([1, 5, 17], 1)
	hud.model.poll()
	check("no list before he has asked for it", not panel.visible)
	hud.panels.set_right(hud.PanelManager.RIGHT_INVENTORY)
	bridge.open = true
	hud.model.poll()
	await process_frame
	check("it opens when the engine says so, and the bag makes room", panel.visible and not hud.panels.any_open())
	var r: Rect2 = panel.get_global_rect()
	check("at the left, over the bar, no wider than a quarter: %s" % r, r.position.x <= 16.0 and r.size.x <= PC.x / 4.0 and r.end.y <= hud.bar.hud_top())
	check("a line for each level", panel._ways.size() == 24)
	check("found: a way", not panel._ways[5].disabled and not panel._ways[17].disabled and not panel._ways[0].disabled)
	var bar_of: VScrollBar = panel.scroll.get_v_scroll_bar()
	check("they scroll: %s of %s" % [bar_of.page, bar_of.max_value], bar_of.max_value > bar_of.page)
	check("not found: grey, no way", panel._ways[2].disabled and panel._ways[24].disabled)
	check("where he stands: marked, no way", panel._ways[1].disabled and panel._ways[1].get_meta(&"state") == "here")
	panel._ways[5].pressed.emit()
	panel._ways[0].pressed.emit()
	check("a click sends him there", bridge.calls == [["travel", 5], ["travel", 0]])
	bridge.calls.clear()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	check("Escape closes the list and nothing else", hud._handle_key(esc) and bridge.calls == [["close"]])
	panel.close_button.pressed.emit()
	check("so does its cross", bridge.calls == [["close"], ["close"]])
	bridge.list = _list([1, 5, 17], 1, "missing")
	hud.model.poll()
	check("without the price every way is shut, and the line says why", panel._ways[5].disabled and "Town Portal" in panel._price.text)
	bridge.list = _list([1], 1, "free", false)
	hud.model.poll()
	check("another game has other areas", panel._ways.size() == 16)
	bridge.open = false
	hud.model.poll()
	check("it goes when he walks off", not panel.visible)
	bridge.list = _list([1, 24], 24)
	bridge.open = true
	hud.model.poll()
	for i in 4:
		await process_frame
	check("opened deep down, his own line is in sight", panel.scroll.get_global_rect().encloses(panel._ways[24].get_global_rect()))
	root.size = Vector2i(1280, 720)
	hud.bar.layout_for(Vector2(1280, 720))
	hud._layout_panels(Vector2(1280, 720))
	await process_frame
	check("a quarter on a small picture too: %s" % panel.size, panel.size.x <= 320.0)
	root.size = PC
	hud.queue_free()


func _phone() -> void:
	var pane := Phone.new()
	root.add_child(pane)
	var went := []
	pane.chosen.connect(func(level): went.append(level))
	var level_of := func(i: int) -> int: return int(pane._rows[i]["level"])
	for mm: float in [17.6, 11.0]:
		pane.place(Layout.sheet(GLASS, mm, Rect2(Vector2.ZERO, GLASS), true))
		pane.apply({})
		pane.apply(_list([1, 5, 24], 5))
		check("at the left, no wider than a quarter: %s (%.1f px/mm)" % [pane.box, mm], pane.visible and pane.box.position.x <= 2.0 * mm and pane.box.size.x <= GLASS.x / 4.0 and pane.box.end.y <= GLASS.y)
		check("the lines lie in it, and scroll", pane.box.encloses(pane.ways.get_rect()) and pane.ways.row_mm * mm * 24 > pane.ways.size.y)
		check("the cross stands beside it", not pane.close.get_rect().intersects(pane.box))
		check("his own line is in sight", pane.ways.get_global_rect().encloses(pane.ways.row_rect(5)))
	check("found, here, not found", not pane.ways.rows[1]["off"] and pane.ways.chosen == 5 and pane.ways.rows[2]["off"])
	check("without the price every way is shut", not Words.can_go(_list([1], 5, "missing"), {"active": true}))
	pane.ways.tapped.emit(23)
	pane.ways.tapped.emit(0)
	check("a tap sends him there: %s" % level_of.call(23), went == [24, 0])
	pane.apply(_list([1], 1, "free", false))
	check("another game has other areas", pane.ways.rows.size() == 16)
	pane.apply({})
	check("nothing: hidden", not pane.visible)
	pane.queue_free()


func _marks() -> void:
	check("the map has a sign for an active one and for a sleeping one, as the engine counts", Marks.Kind.CHECKPOINT == 5 and Marks.Kind.SLEEPING_CHECKPOINT == 6)
	check("named alike, blue and grey", Marks.of(5) == Marks.of(6) and Marks.of(5) == "Checkpoint" and Marks.colour(5) == Marks.BLUE and Marks.colour(6) == Marks.DONE)


func _stones() -> void:
	var kinds := {}
	for level in 25:
		kinds[level] = String(Stone.kind_of(level))
	check("the star in the town, the Cathedral and the Catacombs", range(0, 9).all(func(l): return kinds[l] == "checkpoint_star"))
	check("standing stones in the Caves and the Nest", (range(9, 13) + range(17, 21)).all(func(l): return kinds[l] == "checkpoint_stones"))
	check("horns in Hell and the Crypt", (range(13, 16) + range(21, 25)).all(func(l): return kinds[l] == "checkpoint_horns"))
	var world := Node3D.new()
	root.add_child(world)
	var stone: Node3D = null
	for level: int in [1, 9, 13]:
		stone = Stone.keep(stone, {"level": level, "cell": Vector2i(30, 31), "active": false, "open": false}, world, PackedByteArray(), 0.1)
		check("%s has its model and its runes, and sleeps" % kinds[level], stone.level == level and stone.get_child_count() >= 4 and not stone._lamp.visible and stone._glow.all(func(g): return not g.visible)
				and stone._glow[0].material_override.get_shader_parameter(&"runes") != null)
	check("who stands on it stands higher, who is beside it does not", Iso.mound == Vector2(30.5, 31.5) and is_equal_approx(Iso.mound_rises.z, Stone.HIGH))
	for i in 30:
		stone = Stone.keep(stone, {"level": 13, "cell": Vector2i(30, 31), "active": true, "open": false}, world, PackedByteArray(), 0.1)
	check("then it wakes: the light stays", stone._lamp.visible and stone._awake == 1.0)
	check("no checkpoint, no stone", Stone.keep(stone, {}, world, PackedByteArray(), 0.1) == null and Iso.mound != Vector2(30.5, 31.5))
	world.queue_free()
