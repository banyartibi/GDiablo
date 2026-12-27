extends Node

## A phone takes the app away - a call, the home button, the battery (plan item 88, stage 4): the running game is saved
## before Android may end the app (the engine's part: leave_save.cpp). Only a phone sends this notification.

const LONGEST_MS := 1500               # Android gives an app a few seconds

var bridge := Callable()               # gives the DiabloBridge or null
var answer := ""                       # the engine's last one


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_save()


# No frame comes after this one until the app is back (Godot stops drawing next), so the wait is here.
func _save() -> void:
	answer = ""
	var engine: Object = bridge.call() if bridge.is_valid() else null
	if engine == null or not engine.has_method("save_on_leave"):
		return
	var end := Time.get_ticks_msec() + LONGEST_MS
	var seq: int = engine.save_on_leave()
	while Time.get_ticks_msec() < end:
		OS.delay_msec(5)
		var last: Dictionary = engine.get_leave_save()
		if int(last["seq"]) < seq:
			continue
		answer = str(last["answer"])
		if answer != "loading":
			break
		seq = engine.save_on_leave()
	print("[phone] left: %s" % (answer if answer != "" else "no answer"))
