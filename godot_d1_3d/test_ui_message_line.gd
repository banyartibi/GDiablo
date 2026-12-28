extends SceneTree

# Plan item 90, stage 2: the message line of the HUD (shrines, "Game saved", player lines) with a fake bridge.
# Engine-free.

const PATH := "res://scripts/ui/message_line.gd"
const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const HD := Rect2(0, 76, 1920, 800)
const LONG := "The hands of men may be guided by fate and the way is made clear when viewed from above "

var failures := 0


func check(label: String, condition: bool) -> void:
	print(("PASS  " if condition else "FAIL  ") + label)
	if not condition:
		failures += 1


class FakeBridge extends RefCounted:
	var answer := {}
	var asked: Array = []

	func get_messages(after_id: int) -> Dictionary:
		asked.append(after_id)
		if answer.is_empty():
			return {}
		var d := answer.duplicate(true)
		d["entries"] = d["entries"].filter(func(e): return e["id"] > after_id)
		return d

	func say(id: int, text: String, left_ms: int, entries: Array = [], session := 1) -> void:
		answer = {"session": session, "screen_id": id, "screen_text": text, "screen_left_ms": left_ms, "entries": entries}


func _line(bridge) -> Control:
	var line: Control = load(PATH).new()
	root.add_child(line)
	line.layout(HD)
	line.set_bridge(bridge)
	return line


func _entry(id: int, text: String, age_ms := 0, kind := 1) -> Dictionary:
	return {"id": id, "kind": kind, "text": text, "age_ms": age_ms}


# Time in steps of a frame, as the HUD polls.
func _run(line: Control, seconds: float) -> void:
	for i in range(roundi(seconds * 20.0)):
		line.poll(0.05)


func _shows_text_and_hides_when_done() -> void:
	var b := FakeBridge.new()
	var line := _line(b)
	_run(line, 0.2)
	check("nothing to say: nothing shown", not line.screen_box.visible and line.player_texts().is_empty())
	b.say(3, "Drink and be refreshed", 2000)
	_run(line, 0.2)
	check("a message shows with its text", line.screen_box.visible and line.screen_label.text == "Drink and be refreshed")
	b.say(0, "", 0)
	_run(line, 0.2)
	check("and goes when the game takes it away", not line.screen_box.visible)
	line.free()


func _keeps_last_message_while_unsafe() -> void:
	var b := FakeBridge.new()
	var line := _line(b)
	b.say(1, "Game saved", 2000)
	line.poll(0.2)
	b.answer = {}
	_run(line, 1.0)
	check("no answer for a second: the message stays", line.screen_box.visible and line.screen_label.text == "Game saved")
	_run(line, 1.2)
	check("no answer at all: it still ends in time", not line.screen_box.visible)
	line.free()


func _new_id_replaces_text() -> void:
	var b := FakeBridge.new()
	var line := _line(b)
	b.say(1, "first", 100)
	line.poll(0.2)
	b.say(2, "second", 3500)
	_run(line, 0.2)
	check("the next message replaces the text", line.screen_box.visible and line.screen_label.text == "second")
	_run(line, 1.0)
	check("and has its own time", line.screen_box.visible)
	line.free()


func _player_lines_live_ten_seconds() -> void:
	var b := FakeBridge.new()
	var line := _line(b)
	var entries: Array = [_entry(1, "too old", 10500), _entry(2, "a shrine", 0, 0)]
	for i in range(3, 13):
		entries.append(_entry(i, "line %d" % i, 0 if i == 12 else 4000))
	b.say(0, "", 0, entries)
	line.poll(0.2)
	var texts: PackedStringArray = line.player_texts()
	check("at most eight lines, the newest ones, newest lowest (%s)" % [texts], texts.size() == 8 and texts[0] == "line 5" and texts[7] == "line 12")
	var ys: Array = line.player_labels.filter(func(l): return l.visible).map(func(l): return l.position.y)
	var sorted := ys.duplicate()
	sorted.sort()
	check("stacked from top to bottom", ys == sorted and ys[0] < ys[7])
	_run(line, 6.2)
	check("four seconds old plus six: gone, the new one stays (%s)" % [line.player_texts()], line.player_texts() == PackedStringArray(["line 12"]))
	_run(line, 4.0)
	check("and it goes after ten seconds", line.player_texts().is_empty())
	line.free()


func _wraps_and_stays_inside() -> void:
	var text := LONG.repeat(4).left(300)
	for screen in [Vector2(1280, 720), Vector2(3840, 2160)]:
		var free_rect := Rect2(0, 70, screen.x, screen.y * 0.75 - 70)
		var b := FakeBridge.new()
		var line := _line(b)
		line.layout(free_rect)
		var entries: Array = []
		for i in range(8):
			entries.append(_entry(i + 2, text))
		b.say(1, text, 3500, entries)
		line.poll(0.2)
		await process_frame
		var box: Rect2 = line.screen_box.get_rect()
		check("%s: a long message wraps inside the free space %s" % [screen, box], free_rect.encloses(box) and box.size.x <= free_rect.size.x * 0.6 + 1.0)
		check("%s: all of its lines are drawn" % screen, line.screen_label.get_line_count() > 2
			and line.screen_label.get_visible_line_count() == line.screen_label.get_line_count())
		check("%s: centred" % screen, absf(box.get_center().x - free_rect.get_center().x) <= 1.0)
		var inside := true
		for l in line.player_labels:
			inside = inside and (not l.visible or (free_rect.encloses(l.get_rect()) and l.get_visible_line_count() == l.get_line_count()))
		check("%s: player lines inside too, the newest one shown" % screen, inside and line.player_labels[7].visible)
		line.free()
	var b3 := FakeBridge.new()
	var phone := _line(b3)
	phone.min_font = 21
	phone.narrow = true
	phone.layout(Rect2(330, 120, 290, 550))   # between the thumbs on a small phone
	b3.say(1, "Drink and be refreshed", 3500, [_entry(2, "A god descended.")])
	phone.poll(0.2)
	await process_frame
	check("on a phone a line takes all the room there is", phone.player_labels[7].get_line_count() == 1)
	check("and so does the message (%d lines)" % phone.screen_label.get_line_count(), phone.screen_label.get_line_count() <= 2)
	phone.free()
	var b2 := FakeBridge.new()
	var line2 := _line(b2)
	b2.say(1, "Game saved", 3500)
	line2.poll(0.2)
	check("a short message is as wide as its text", line2.screen_box.size.x < 400.0)
	check("at 22% of the height", absf(line2.screen_box.get_rect().get_center().y - (HD.position.y + HD.size.y * 0.22)) <= 1.0)
	line2.layout(Rect2(500, 76, 900, 800))
	check("an open panel moves it at once", absf(line2.screen_box.get_rect().get_center().x - 950.0) <= 1.0)
	line2.free()


func _never_takes_the_mouse(node: Node) -> bool:
	if node is Control and (node.mouse_filter != Control.MOUSE_FILTER_IGNORE or node.focus_mode != Control.FOCUS_NONE):
		return false
	for child in node.get_children():
		if not _never_takes_the_mouse(child):
			return false
	return true


func _asks_only_for_new_entries() -> void:
	var b := FakeBridge.new()
	var line := _line(b)
	var got: Array = []
	line.entries_added.connect(func(session, entries): got.append([session, entries.map(func(e): return e["id"])]))
	b.say(0, "", 0, [_entry(4, "a"), _entry(5, "b", 0, 0)])
	line.poll(0.2)
	line.poll(0.2)
	check("first everything, then only what is new %s" % [b.asked], b.asked == [0, 5])
	check("both kinds are handed on once %s" % [got], got == [[1, [4, 5]]])
	b.say(0, "", 0, [], 2)
	line.poll(0.2)
	check("a new session is told although it is empty, and its lines are gone", got.size() == 2 and got[1] == [2, []] and line.player_texts().is_empty())
	line.free()


func _in_the_hud() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	hud.bar.layout_for(Vector2(1920, 1080))   # the headless window is 64x64
	hud._layout_panels(Vector2(1920, 1080))
	var bar_top: float = hud.bar.hud_top()
	var free_rect: Rect2 = hud.free_rect()
	check("the HUD has the line", hud.message_line != null and hud.message_line.get_parent() == hud)
	check("the free space ends above orbs, slots, level button and warnings", free_rect.end.y <= bar_top
		and bar_top <= hud.bar.life_orb.position.y and bar_top <= hud.bar.places[&"quick_1"].position.y
		and bar_top <= hud.bar.level_up_button.position.y and bar_top <= hud.bar.durability.position.y)
	check("and starts below the enemy bar", free_rect.position.y >= hud.bar.enemy_bar.get_rect().end.y)
	hud.character_panel.visible = true
	hud.inventory_panel.visible = true
	var narrow: Rect2 = hud.free_rect()
	check("open side panels cut it left and right", narrow.position.x >= hud.character_panel.get_rect().end.x
		and narrow.end.x <= hud.inventory_panel.position.x and narrow.size.x > 0.0)
	hud.free()


func _initialize() -> void:
	if not ResourceLoader.exists(PATH):
		check("message_line.gd is there", false)
		quit(1)
		return
	await process_frame
	_shows_text_and_hides_when_done()
	_keeps_last_message_while_unsafe()
	_new_id_replaces_text()
	_player_lines_live_ten_seconds()
	await _wraps_and_stays_inside()
	var line := _line(FakeBridge.new())
	check("no part of it takes the mouse or the focus", _never_takes_the_mouse(line))
	line.free()
	_asks_only_for_new_entries()
	_in_the_hud()
	print("message line: %s" % ("OK" if failures == 0 else "%d failed" % failures))
	quit(1 if failures > 0 else 0)
