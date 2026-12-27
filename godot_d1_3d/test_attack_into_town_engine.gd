extends "res://warlock_play.gd"

# Plan item 133 (owner, 2026-12-27, a crash of 0.2.7 on the phone while Town loaded): an order to strike that is given as the hero leaves
# a level is carried out on the next one. In Town nobody fights, there is no picture of a strike, and the game stopped.

const LEVEL := 13


func _initialize() -> void:
	_check(start(LEVEL), "a Warlock in Hell")
	dev(GOD, 1)
	bridge.set_touch_controls(true)
	_check(_nothing_near(), "a place with nothing near him: the big button strikes the air (%s)" % bridge.get_touch_target())
	_leave_with(func(): bridge.touch_main(true), "the big button")
	bridge.touch_main(false)

	_check(warp(LEVEL), "back in Hell")
	var alive: Array = bridge.get_active_monsters_data().filter(func(m): return m["is_alive"])
	_leave_with(func(): bridge.interact_with_monster(int(alive[0]["id"])), "a monster tapped")
	_check(warp(1), "and he can go on, to the Cathedral")
	remove_folder(folder)
	print("%d failed" % _fails)
	quit(1 if _fails > 0 else 0)


## Both orders stand in the same queue: he is on his way to Town when the second one is read.
func _leave_with(order: Callable, what: String) -> void:
	bridge.dev_warp_to_level(0)
	order.call()
	_check(_until(func(): return bridge.get_current_level() == 0 and bridge.get_read_gate_state().get("safe", false), 15000), "%s on the way out: Town is there" % what)
	var at := hero()
	var acts := {}
	for i in 60:
		acts[bridge.get_player_continuous_pos()["action"]] = true
		OS.delay_msec(20)
	_check(acts.keys() == ["STAND"] and hero() == at, "%s: he stands where he came in, %s, %s and %s" % [what, acts.keys(), at, hero()])


func _nothing_near() -> bool:
	for i in 12:
		if bridge.get_touch_target()["kind"] == "none":
			return true
		walk(4)
		OS.delay_msec(300)
	return bridge.get_touch_target()["kind"] == "none"
