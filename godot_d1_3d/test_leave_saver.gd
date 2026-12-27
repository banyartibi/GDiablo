extends SceneTree

# Plan item 88, stage 4: what Godot does when Android takes the app away. The engine's part is test_leave_save_engine.gd.

const LeaveSaver = preload("res://scripts/platform/leave_saver.gd")

var _fails := 0


class Engine_ extends Node:
	var asked := 0
	var after_ms := 100              # when the answer comes; -1 never
	var answers := ["saved"]
	var _at := []
	func save_on_leave() -> int:
		asked += 1
		_at.append(Time.get_ticks_msec())
		return asked
	func get_leave_save() -> Dictionary:
		var seq := 0
		for i in _at.size():
			if after_ms >= 0 and Time.get_ticks_msec() - _at[i] >= after_ms:
				seq = i + 1
		return {"seq": seq, "answer": answers[mini(seq, answers.size()) - 1] if seq > 0 else ""}


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _leave(engine: Object) -> Array:
	var saver := LeaveSaver.new()
	saver.bridge = func(): return engine
	root.add_child(saver)
	var start := Time.get_ticks_msec()
	saver.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var out := [saver.answer, Time.get_ticks_msec() - start]
	saver.queue_free()
	return out


func _initialize() -> void:
	var engine := Engine_.new()
	var got := _leave(engine)
	_check(got[0] == "saved" and got[1] in range(90, 400) and engine.asked == 1, "it waits for the save and no longer: %s" % [got])
	engine = Engine_.new()
	engine.after_ms = -1
	got = _leave(engine)
	_check(got[0] == "" and got[1] in range(1400, 1800), "it gives up after a second and a half: %s" % [got])
	engine = Engine_.new()
	engine.answers = ["loading", "loading", "saved"]
	got = _leave(engine)
	_check(got[0] == "saved" and engine.asked == 3, "a level that loads: asked again until it can be saved: %s" % [got])
	engine = Engine_.new()
	engine.answers = ["dead"]
	got = _leave(engine)
	_check(got[0] == "dead" and engine.asked == 1, "a no is a no: %s" % [got])
	_check(_leave(null)[0] == "", "without an engine nothing happens")
	var saver := LeaveSaver.new()
	engine = Engine_.new()
	saver.bridge = func(): return engine
	root.add_child(saver)
	saver.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(engine.asked == 0, "a pulled-down notification bar is no leaving")
	print("ALL PASS" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
