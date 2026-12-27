extends "res://warlock_play.gd"

# Engine-driven (run_tests.sh --all). Plan item 105, task 3: life that his demons lock, that he pays with and that he steals.
# Exact numbers come from the engine's own measuring (dev_class_rules.cpp); here also what the HUD reads in a real game.
# needs-local: godot_d1_3d/bin


func _init() -> void:
	_check(start(1), "a new Warlock in the Cathedral")
	dev(NO_DEMON, 0)
	dev(HERO_LIFE, 90)
	_check(int(info()["hp"]) == 90 and int(info()["max_hp"]) == 90, "90 of 90 life")
	_measured()
	_in_the_game()
	remove_folder(folder)
	finish()


func _pair() -> Array:
	return [int(info()["hp"]), int(info()["max_hp"])]


func _in_the_game() -> void:
	var p: Dictionary = bridge.get_pact_state()
	_check(p.get("held_life") == 0 and p.get("full_max_life") == 90 and p.get("limit") == 1 and p.get("bound") == []
		and p.get("demon_id") == -1 and p.get("demon_stage") == 0 and p.get("demon_hp") == 0 and p.get("demon_max_hp") == 0, "nothing bound: %s" % [p])
	dev(PRETEND_BOUND, 1)
	p = bridge.get_pact_state()
	_check(_pair() == [81, 81] and p.get("held_life") == 9 and p.get("full_max_life") == 90, "one demon: 81 of 81, 9 locked %s %s" % [_pair(), p])
	_check(bridge.get_player_held_life() == 9, "and the HUD reads it")
	dev(PRETEND_BOUND, 0)
	_check(_pair() == [81, 90], "let go: the place is back, the life is not %s" % [_pair()])
	dev(HERO_LEVEL, 30)
	_check(int(bridge.get_player_level()) == 30 and bridge.get_pact_state().get("limit") == 3, "level 30: three at once")
	dev(PRETEND_BOUND, 3)
	var full: int = bridge.get_pact_state()["full_max_life"]
	_check(full == 90 + 29 * 2 and _pair()[1] == int(full * 0.7), "three hold 30%% of %d: %s" % [full, _pair()])
	_check(save_and_load() and _pair()[0] > 0 and _pair()[0] <= full, "saved and loaded alive %s" % [_pair()])
	_more_is_held()


# 0.2.8 (item 135): his own demon holds 20% instead of 10%. A hero saved before it is loaded with more of his life locked.
func _more_is_held() -> void:
	for life in [9999, 3]:
		dev(PRETEND_BOUND, 0)
		dev(HERO_LIFE, life)
		var before := _pair()
		_check(save(), "saved with %s" % [before])
		dev(PRETEND_BOUND, 1)
		_check(load_last() and _pair()[1] < before[1] and _pair()[0] >= 1 and _pair()[0] <= _pair()[1], "loaded with a tenth more locked: %s, he lives and has no more than fits" % [_pair()])


func _measured() -> void:
	_until(func(): return bridge.dev_class_rules() != "", 60000)
	var all: Dictionary = JSON.parse_string(bridge.dev_class_rules())
	var now := func(key: String) -> Array: return Array(all.get("warlock/life/" + key, [])).map(func(v): return int(v))
	_check(now.call("full") == [90, 90, 81, 81, 81, 90], "life / most: 90 / 90, one demon 81 / 81, none again 81 / 90 %s" % [now.call("full")])
	_check(now.call("half") == [50, 81, 50, 90], "at 50 life nothing is taken and nothing is given %s" % [now.call("half")])
	var ring: Array = now.call("ring")
	_check(ring.size() == 3 and ring[1] < ring[0] and ring[2] == ring[0], "a ring of life off and on again gives nothing %s" % [ring])
	var last: Array = now.call("ring_at_the_end")
	_check(last == [3, 1, 3], "at 3 life, three demons: without the ring 1, he lives; with it 3 again %s" % [last])
	_check(now.call("level") == [1, 1], "a new level fills his life up to what is free %s" % [now.call("level")])
	_check(now.call("pay") == [1, 40, 0, 40, 1, 1], "10 of 50 life paid; 40 more are refused; 39 leave one %s" % [now.call("pay")])
	var stolen: Array = now.call("stolen")
	_check(stolen.size() == 4 and stolen[0] >= 6400 and stolen[1] == stolen[0] * 5 / 100, "a blow gives 5%% of its damage back %s" % [stolen])
	_check(stolen.size() == 4 and stolen[2] == stolen[3], "never more than the free part of his life %s" % [stolen])
	_check(now.call("warrior") == [0, 0], "a Warrior's blow gives nothing, his life is not locked %s" % [now.call("warrior")])
	_check(Array(all.get("warlock/skills", [])) == [0.0], "no skill is no bit in the list of skills")
