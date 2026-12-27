extends SceneTree

# Plan item 90, stage 2: the message log of the HUD on M, with a fake bridge. Engine-free.

const PATH := "res://scripts/ui/message_log.gd"
const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const SCREEN := Vector2(1920, 1080)

var failures := 0


func check(label: String, condition: bool) -> void:
	print(("PASS  " if condition else "FAIL  ") + label)
	if not condition:
		failures += 1


class FakeBridge extends RefCounted:
	var modal := false
	var typing := false
	var keys: Array = []
	var answer := {}

	func is_game_running() -> bool: return true
	func is_engine_ready() -> bool: return true
	func is_modal_active() -> bool: return modal
	func is_text_input_active() -> bool: return typing
	func get_ui_panels() -> Vector2i: return Vector2i.ZERO
	func set_ui_panels(_l: int, _r: int) -> void: pass
	func send_key_event(key: int, pressed: bool) -> void: keys.append([key, pressed])
	func get_messages(after_id: int) -> Dictionary:
		var d := answer.duplicate(true)
		if not d.is_empty():
			d["entries"] = d["entries"].filter(func(e): return e["id"] > after_id)
		return d


func _entry(id: int, text: String, kind := 0) -> Dictionary:
	return {"id": id, "kind": kind, "text": text, "age_ms": 0}


func _key(hud, kc: int) -> bool:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = kc
	return hud._handle_key(ev)


func _hud(b) -> CanvasLayer:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	hud.set_bridge(b)
	hud.bar.layout_for(SCREEN)
	hud._layout_panels(SCREEN)
	return hud


func _the_log_itself() -> void:
	var log_panel: Control = load(PATH).new()
	root.add_child(log_panel)
	log_panel.visible = true
	log_panel.refresh()
	check("an empty log says so", log_panel.shown_text() == "No messages yet")
	log_panel.add_entries(1, [_entry(1, "Game saved"), _entry(2, "Player [b]x[/b] left", 1)])
	log_panel.add_entries(1, [_entry(3, "Drink and be refreshed")])
	check("newest first %s" % [log_panel.texts()], log_panel.texts() == PackedStringArray(["Drink and be refreshed", "Player [b]x[/b] left", "Game saved"]))
	var shown: String = log_panel.shown_text()
	check("an open log shows new messages at once, as they are (%s)" % shown.c_escape(), shown.begins_with("Drink and be refreshed\n")
		and shown.contains("Player [b]x[/b] left") and shown.ends_with("Game saved"))
	var many: Array = []
	for i in range(4, 154):
		many.append(_entry(i, "m%d" % i))
	log_panel.add_entries(1, many)
	var texts: PackedStringArray = log_panel.texts()
	check("at most 100, the newest ones", texts.size() == 100 and texts[0] == "m153" and texts[99] == "m54")
	log_panel.add_entries(2, [])
	check("a new session empties it", log_panel.texts().is_empty() and log_panel.shown_text() == "No messages yet")
	log_panel.add_entries(2, [_entry(200, "new")])
	check("and fills it again", log_panel.texts() == PackedStringArray(["new"]))
	log_panel.free()


func _in_the_hud() -> void:
	var b := FakeBridge.new()
	b.answer = {"session": 1, "screen_id": 0, "screen_text": "", "screen_left_ms": 0, "entries": [_entry(1, "Blood and dust")]}
	var hud = _hud(b)
	var log_panel: Control = hud.message_log
	check("closed at the start", not log_panel.visible)
	hud.message_line.poll(0.2)
	check("what the message line hears is logged", log_panel.texts() == PackedStringArray(["Blood and dust"]))
	check("M opens it", _key(hud, KEY_M) and log_panel.visible and log_panel.shown_text() == "Blood and dust")
	await process_frame
	var rect: Rect2 = log_panel.get_global_rect()
	check("in the right half, above the bar %s" % rect, rect.position.x >= SCREEN.x * 0.5 and rect.end.x <= SCREEN.x and rect.end.y <= hud.bar.hud_top())
	check("it takes the mouse while open", hud._over_hud(rect.get_center()) and log_panel.mouse_filter == Control.MOUSE_FILTER_STOP)
	check("messages stay clear of it", hud.free_rect().end.x <= rect.position.x)
	check("M closes it", _key(hud, KEY_M) and not log_panel.visible)
	check("closed, the world has the mouse again", not hud._over_hud(rect.get_center()))
	_key(hud, KEY_M)
	check("Esc closes it and the engine gets no Esc", _key(hud, KEY_ESCAPE) and not log_panel.visible and b.keys.is_empty())
	check("with nothing open Esc is not taken", not _key(hud, KEY_ESCAPE))
	_key(hud, KEY_I)
	_key(hud, KEY_M)
	hud.place_message_log()
	check("beside an open inventory, not over it", log_panel.visible and log_panel.get_rect().end.x <= hud.inventory_panel.position.x)
	check("one Esc closes both", _key(hud, KEY_ESCAPE) and not log_panel.visible and not hud.panels.any_open())
	b.modal = true
	_key(hud, KEY_M)
	check("a store, a dialog, the gold question: M does nothing", not log_panel.visible)
	b.modal = false
	b.typing = true
	_key(hud, KEY_M)
	check("nor while one types", not log_panel.visible)
	b.typing = false
	_key(hud, KEY_M)
	b.modal = true
	check("Esc belongs to a dialog that came up meanwhile", not _key(hud, KEY_ESCAPE) and log_panel.visible)
	b.modal = false
	log_panel.close_button.pressed.emit()
	check("its close button works", not log_panel.visible)
	hud.free()


func _initialize() -> void:
	if not ResourceLoader.exists(PATH):
		check("message_log.gd is there", false)
		quit(1)
		return
	await process_frame
	_the_log_itself()
	await _in_the_hud()
	print("message log: %s" % ("OK" if failures == 0 else "%d failed" % failures))
	quit(1 if failures > 0 else 0)
