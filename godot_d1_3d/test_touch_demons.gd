extends "res://touch_test_kit.gd"

# Plan item 122: the fourth button at the top left of a phone, a Warlock's demons: how many he has bound of how many he may.

const PACT := {"held_life": 9, "limit": 1, "bound": [], "bound_ones": [], "bindable": [], "demon_id": 0, "demon_hp": 15, "demon_max_hp": 20,
	"demon_name": "Hellspawn", "demon_alive": true, "demon_to_hit": 51, "demon_dmg_min": 2, "demon_dmg_max": 6, "demon_armor": 6}


func _with(more: Dictionary) -> void:
	bridge.pact = PACT.merged(more, true) if not more.is_empty() else {}
	# it looks a few times in a second, by the clock: a timer is over too soon after a long frame
	var end := Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < end:
		await process_frame


func _tests() -> void:
	var button = touch.demons
	await _with({})
	_check(not button.visible and touch.hero.visible, "nobody but a Warlock has the button")
	await _with({"limit": 1})
	_check(button.visible and button.words == "0/1" and button.faint, "none bound: 0/1, and faded (%s)" % button.words)
	await _with({"limit": 2, "bound": [7, 9]})
	_check(button.words == "2/2" and not button.faint, "two of two (%s)" % button.words)
	await _with({"limit": 3, "bound": [7, 9]})
	_check(button.words == "2/3" and not button.faint, "from level 30 there is room for a third (%s)" % button.words)
	_check(is_equal_approx(button.own, 0.75), "the ring is the life of his own demon (%.2f)" % button.own)
	await _with({"limit": 3, "bound": [7], "demon_alive": false, "demon_id": -1, "demon_hp": 0})
	_check(button.words == "1/3" and button.own == 0.0, "his own is dead: no ring (%s, %.2f)" % [button.words, button.own])
	await _tap(button.at)
	_check(touch.sheet.page == &"hero", "a tap opens the page with their numbers")
