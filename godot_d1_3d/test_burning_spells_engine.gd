extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Owner, 2026-12-28: the card of a spell that burns on says how much it hurts in a second and
# for how long, not the damage of 16 ticks as if it were one hit; and a common spell gives a Warlock no life back.
# needs-local: godot_d1_3d/bin

const SPELL := 1
const FIREBOLT := 1
const FIRE_WALL := 6
const LIGHTNING_WALL := 40
const RING_OF_FIRE := 45
const ZOMBIE := 0
const HERO_MANA := 35


func _init() -> void:
	_check(start(1), "a new Warlock in the Cathedral")
	dev(NO_DEMON, 0)
	dev(HERO_LEVEL, 50)
	dev(HERO_MANA, 4000)
	_card(FIRE_WALL, 1, [130, 175, 16])
	_card(RING_OF_FIRE, 1, [130, 175, 16])
	_card(LIGHTNING_WALL, 1, [260, 350, 25])
	_card(FIRE_WALL, 5, [130, 175, 48])
	dev(LEARN, FIREBOLT * 100 + 1)
	_check(_numbers(bridge.get_spell_info(FIREBOLT, SPELL)["detail"]).size() == 2, "a Firebolt hits once: %s" % bridge.get_spell_info(FIREBOLT, SPELL)["detail"])
	var id := _target()
	if id >= 0:
		_firebolt(id)
		dev(LEARN, FIRE_WALL * 100 + 1)
		_burn(id, FIRE_WALL, 130, 175)
		var from := Time.get_ticks_msec()
		_check(_until(func(): return bridge.get_active_missiles().is_empty(), 20000), "the fire goes out")
		var seconds := (Time.get_ticks_msec() - from) / 1000.0 + _burnt
		_check(seconds > 14.5 and seconds < 17.5, "after 16 seconds: %.1f" % seconds)
		dev(LEARN, LIGHTNING_WALL * 100 + 1)
		_burn(id, LIGHTNING_WALL, 260, 350)
	remove_folder(folder)
	finish()


var _burnt := 0.0


static func _numbers(text: String) -> Array:
	var found := RegEx.create_from_string("\\d+").search_all(text)
	return found.map(func(m): return int(m.get_string()))


func _card(spell: int, level: int, wanted: Array) -> void:
	dev(LEARN, spell * 100 + level)
	var info: Dictionary = bridge.get_spell_info(spell, SPELL)
	_check(_numbers(info["detail"]) == wanted, "%s at level %d: %s" % [info["name"], level, info["detail"]])
	_check(info.get("note", "x") == "", "and nothing of life that comes back")


## A Zombie that stands still and that every hit strikes.
func _target() -> int:
	var before: Array = bridge.get_active_monsters_data().map(func(m): return m["id"])
	dev(27, 1000 + ZOMBIE)
	var new := func() -> Array: return bridge.get_active_monsters_data().filter(func(m): return m["is_alive"] and not before.has(m["id"]))
	_check(_until(func(): return not new.call().is_empty(), 2000), "a Zombie beside him")
	if new.call().is_empty():
		return -1
	var id: int = new.call()[0]["id"]
	dev(MONSTER_LIFE, id * 10000 + 9000)
	dev(29, id)
	return id


func _life(id: int) -> int:
	return int(bridge.get_target_monster_summary(id).get("hp", 0))


func _firebolt(id: int) -> void:
	dev(HERO_LIFE, 20)
	var his: int = bridge.get_player_hp_raw()
	bridge.bind_spell_hotkey(FIREBOLT, SPELL, 0)
	OS.delay_msec(200)
	bridge.cast_from_bar(0)
	_check(_until(func(): return _life(id) < 9000, 3000), "a click on its place in the bar casts it at the nearest enemy")
	bridge.select_spell(FIREBOLT, SPELL)
	OS.delay_msec(600)
	dev(MONSTER_LIFE, id * 10000 + 9000)
	bridge.cast_from_bar(4)
	_check(_until(func(): return _life(id) < 9000, 3000), "so does one on the right button's place")
	OS.delay_msec(600)
	dev(MONSTER_LIFE, id * 10000 + 9000)
	bridge.cast_at_nearest(0)
	_check(_until(func(): return _life(id) < 9000, 3000), "a Firebolt hurts it: %d" % (9000 - _life(id)))
	_check(bridge.get_player_hp_raw() == his, "and gives him nothing back: %d, %d" % [his, bridge.get_player_hp_raw()])


func _burn(id: int, spell: int, least: int, most: int) -> void:
	dev(MONSTER_LIFE, id * 10000 + 9000)
	dev(HERO_LIFE, 20)
	var his: int = bridge.get_player_hp_raw()
	bridge.bind_spell_hotkey(spell, SPELL, 0)
	OS.delay_msec(200)
	bridge.cast_at_nearest(0)
	_check(_until(func(): return _life(id) < 9000, 4000), "the wall stands on it")
	var from := Time.get_ticks_msec()
	var life := _life(id)
	OS.delay_msec(3000)
	_burnt = (Time.get_ticks_msec() - from) / 1000.0
	var at := {}
	for m in bridge.get_active_monsters_data():
		if int(m["id"]) == id:
			at = m
	# where it was aimed both halves of the wall begin, so two flames burn there, as in 1996
	var flames: int = bridge.get_active_missiles().filter(func(m): return int(m["tile_x"]) == int(at["pos_x"]) and int(m["tile_y"]) == int(at["pos_y"])).size()
	_check(flames in [1, 2], "flames on its cell: %d" % flames)
	var each := (life - _life(id)) / _burnt / maxi(flames, 1)
	_check(each > least * 0.93 and each < most * 1.07, "it burns as the card says, %d to %d a second: %.0f" % [least, most, each])
	_check(bridge.get_player_hp_raw() == his, "and gives him nothing back: %d, %d" % [his, bridge.get_player_hp_raw()])
