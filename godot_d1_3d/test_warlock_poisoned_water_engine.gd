extends "res://warlock_binding.gd"

# Engine-driven (run_tests.sh --all). Plan items 166 to 168 (owner, 2026-12-30): "Poisoned Water Supply does not get complete, for two monsters are
# bound and the quest counts them as living". Bound demons are the hero's: when only they are left, the water is clean. The same game shows
# what he says when his life is too little for a spell, and that a thing going into the stash is heard.
# needs-local: godot_d1_3d/bin

const SET_LEVEL := 1
const QUEST := 2
const TALK := 8
const GILLIAN := 4
const Q_PWATER := 13
const SL_POISONWATER := 4
const CAP := 48


func _init() -> void:
	_check(start(0), "a new Warlock in Town")
	dev(GOD, 0)
	_into_the_stash()
	_the_water()
	remove_folder(folder)
	finish()


func _heard() -> Array:
	return bridge.poll_audio_events().map(func(e): return String(e["path"]).replace("\\", "/").to_lower())


func _into_the_stash() -> void:
	dev(STRIP, 0)
	dev(GIVE, CAP)
	dev(TALK, GILLIAN)
	_until(func(): return not bridge.get_current_menu_items().is_empty(), 1500)
	var rows: Array = bridge.get_current_menu_items()
	for i in rows.size():
		if ("árol" if hungarian() else "torage") in str(rows[i]["text"]) and rows[i]["selectable"]:
			act(func(): bridge.activate_modal_item(i))
			break
	_check(_until(bridge.is_stash_open, 1500), "the stash is open")
	OS.delay_msec(300)
	var there: int = bridge.get_stash_items().size()
	for way in ["into the stash", "back into the bag"]:
		var bag: Array = bridge.get_player_backpack()
		_heard()
		if way == "into the stash":
			_check(bag.size() == 1, "one thing in the bag")
			act(func(): bridge.click_inventory_slot(1, bag[0]["cell_y"] * 10 + bag[0]["cell_x"], false, true))
		else:
			var lies: Dictionary = bridge.get_stash_items()[-1]
			act(func(): bridge.click_stash_slot(lies["cell_y"] * 10 + lies["cell_x"], false, true))
		var heard := _heard()
		_check(bridge.get_stash_items().size() == there + int(way == "into the stash") and bridge.get_player_backpack().size() == int(way != "into the stash") and not bridge.has_held_item(), "Ctrl and a click: %s" % way)
		_check(heard.filter(func(s): return s.begins_with("sfx/items/")).size() == 1, "%s is heard, once: %s" % [way, heard])


func _the_water() -> void:
	dev(QUEST, Q_PWATER)
	bridge.dev_debug_command(SET_LEVEL, SL_POISONWATER)
	_until(func(): return bridge.is_level_loading(), 1500)
	_check(_in_game() and _until(func(): return monsters().size() > 4, 5000), "in the cavern of the poisoned water, %d monsters" % monsters().size())
	var done := func() -> bool: return bridge.get_quests_info().any(func(q): return q["id"] == Q_PWATER and q["is_finished"])
	_check(not done.call(), "the quest is open")
	bridge.bind_spell_hotkey(BIND, SKILL, 0)
	var goat: int = spawn(FLESH_CLAN)[0]
	_check(bind(goat), "one demon is his %s" % why)
	_no_life()
	for n in 8:
		var rest := monsters().filter(func(m): return not m["is_own"])
		for m in rest:
			set_life(m["id"], 0)
		OS.delay_msec(300)
		if rest.is_empty():
			break
	_check(_until(done, 4000) and pact()["bound"] == [goat], "all others are dead: the water is clean, and the demon still his %s" % [pact()["bound"]])


func _no_life() -> void:
	dev(GOD, 0)      # off: an immortal hero pays nothing
	dev(HERO_LIFE, 1)
	bridge.bind_spell_hotkey(BLOOD_ARROW, SPELL, 1)
	_heard()
	bridge.cast_at_cell(1, hero() + Vector2i(3, 0))
	_check(_until(func(): return message() in ["Not enough life", "Nincs elég életed"], 2500), "too little life for his arrow: \"%s\"" % message())
	OS.delay_msec(200)
	var said := _heard().filter(func(s): return s.begins_with("sfx/warrior/") or s.begins_with("sfx/sorceror/") or s.begins_with("sfx/rogue/"))
	_check(said.size() == 1 and said[0].contains("36"), "and he does not speak of mana: %s" % [said])
	dev(HERO_LIFE, 60)
	dev(GOD, 0)
