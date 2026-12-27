extends SceneTree

# R-5 new HUD: HudModel, the one data layer between the bridge and the HUD (plan 2026-12-06-r5-new-hud.md,
# Task 3). Engine-free: a MockBridge with mutable fields and per-getter call counters.

const HudModel = preload("res://scripts/ui/hud_model.gd")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class MockBridge extends RefCounted:
	var running := true
	var empty := false
	var calls := {}
	var hp := 50
	var max_hp := 100
	var held := 0
	var mana := 20
	var max_mana := 40
	var level := 3
	var xp := 1200
	var next_xp := 2000
	var stat_pts := 0
	var inv_version := 1
	var seq := 10
	var belt: Array = [{"slot_id": 0, "name": "Potion of Healing", "type": 1, "count": 1, "can_use": true}]
	var target: Dictionary = {}

	func _c(n: String) -> void:
		calls[n] = int(calls.get(n, 0)) + 1
	func count(n: String) -> int:
		return int(calls.get(n, 0))
	func reads() -> int:
		var t := 0
		for k in calls:
			t += int(calls[k])
		return t

	func is_game_running() -> bool:
		_c("is_game_running")
		return running
	func get_player_hp() -> int:
		_c("get_player_hp"); return 0 if empty else hp
	func get_player_max_hp() -> int:
		_c("get_player_max_hp"); return 0 if empty else max_hp
	func get_player_held_life() -> int:
		return held
	func get_player_mana() -> int:
		_c("get_player_mana"); return 0 if empty else mana
	func get_player_max_mana() -> int:
		_c("get_player_max_mana"); return 0 if empty else max_mana
	func get_player_level() -> int:
		_c("get_player_level"); return 0 if empty else level
	func get_player_xp() -> int:
		_c("get_player_xp"); return 0 if empty else xp
	func get_player_next_xp() -> int:
		_c("get_player_next_xp"); return 0 if empty else next_xp
	func get_character_info() -> Dictionary:
		_c("get_character_info"); return {} if empty else {"stat_pts": stat_pts, "gold": 100}
	func get_inventory_version() -> int:
		_c("get_inventory_version"); return inv_version
	func get_last_action_seq() -> int:
		_c("get_last_action_seq"); return seq
	func get_belt_items() -> Array:
		_c("get_belt_items"); return [] if empty else belt.duplicate(true)
	func get_potion_summary() -> Dictionary:
		_c("get_potion_summary"); return {} if empty else {"hp_count": 2, "hp_best_type": 1}
	func get_town_portal_summary() -> Dictionary:
		_c("get_town_portal_summary"); return {} if empty else {"scroll_count": 1}
	func get_player_spell() -> int:
		_c("get_player_spell"); return -1 if empty else 1
	func get_player_spell_type() -> int:
		_c("get_player_spell_type"); return -1 if empty else 1
	func get_available_spells() -> Array:
		_c("get_available_spells"); return [] if empty else [{"id": 1, "type": 1, "name": "Firebolt", "mana_cost": 6, "hotkey": "F1"}]
	func get_target_monster_summary(id: int = -1) -> Dictionary:
		_c("get_target_monster_summary"); return {} if empty else target.duplicate()
	func get_player_durability_warnings() -> Array:
		_c("get_player_durability_warnings"); return []
	func get_player_backpack() -> Array:
		_c("get_player_backpack"); return []
	func get_player_equipment() -> Array:
		_c("get_player_equipment"); return []

# The real bridge: its state hashes are empty exactly while its lists are; mana and the selected spell come from the
# last exported frame and stay.
class HashBridge extends MockBridge:
	func get_player_mana() -> int:
		return mana
	func get_player_spell() -> int:
		return 1
	func get_player_spell_type() -> int:
		return 1
	func get_hud_state_hashes() -> PackedInt64Array:
		return PackedInt64Array() if empty else PackedInt64Array([1, 2, 3, 4, 5, 6])

var log: Array = []

func _hook(model) -> void:
	for sig in ["vitals_changed", "xp_changed", "belt_changed", "quick_changed", "skills_changed", "target_changed", "durability_changed"]:
		model.connect(sig, func(...args: Array):
			var e := [sig]
			e.append_array(args)
			while e.size() < 5:
				e.append(null)
			log.append(e))

func _names() -> Array:
	var out := []
	for e in log:
		out.append(e[0])
	return out

func _new_model(mb) -> Node:
	var m = HudModel.new()
	root.add_child(m)
	m.set_bridge(mb)
	_hook(m)
	return m

func _initialize() -> void:
	var mb := MockBridge.new()
	var m = _new_model(mb)

	m.poll()
	var first := _names()
	var all_once := true
	for sig in ["vitals_changed", "xp_changed", "belt_changed", "quick_changed", "skills_changed", "target_changed", "durability_changed"]:
		if first.count(sig) != 1:
			all_once = false
	check("first poll emits every bar topic once", all_once)
	var v = log[first.find("vitals_changed")]
	check("vitals carry hp/max/mana/max", v[1] == 50 and v[2] == 100 and v[3] == 20 and v[4] == 40)
	var x = log[first.find("xp_changed")]
	check("xp carries level/xp/next/stat points", x[1] == 3 and x[2] == 1200 and x[3] == 2000 and x[4] == 0)

	log.clear()
	m.poll()
	check("unchanged state emits nothing", log.is_empty())

	log.clear()
	mb.hp = 40
	m.poll()
	check("hp change emits vitals only", _names() == ["vitals_changed"])
	var parts := []                      # the Warlock (item 105): the share of his whole life that his demons lock
	m.held_changed.connect(func(part: float): parts.append(part))
	m.poll()
	mb.held = 25
	mb.max_hp = 75
	m.poll()
	m.poll()
	check("locked life comes once, as a share of the whole", parts == [0.25])
	mb.held = 0
	mb.max_hp = 100
	m.poll()
	check("and goes", parts == [0.25, 0.0])

	check("belt not refetched while version and seq unchanged", mb.count("get_belt_items") == 1)
	mb.seq = 11
	log.clear()
	m.poll()
	check("seq bump refetches belt", mb.count("get_belt_items") == 2)
	check("unchanged belt after refetch emits nothing", not _names().has("belt_changed"))
	mb.belt.append({"slot_id": 1, "name": "Potion of Mana", "type": 3, "count": 1, "can_use": true})
	mb.inv_version = 2
	log.clear()
	m.poll()
	check("inventory version bump with new belt emits belt", _names().has("belt_changed"))

	m.want(&"inventory", false)
	for i in range(5):
		m.poll()
	check("unwanted heavy topic is never fetched", mb.count("get_player_backpack") == 0)

	mb.stat_pts = 2
	mb.inv_version = 3
	log.clear()
	m.poll()
	check("stat points change emits xp", _names().has("xp_changed"))

	# optimistic potion delta: shown until the engine's action seq passes the push
	mb.hp = 40
	mb.seq = 20
	m.poll()
	log.clear()
	m.note_optimistic(20, 0, 20)
	m.poll()
	var opt := log.filter(func(e): return e[0] == "vitals_changed")
	check("optimistic delta shows until seq passes", opt.size() == 1 and opt[0][1] == 60)
	log.clear()
	mb.seq = 21
	m.poll()
	opt = log.filter(func(e): return e[0] == "vitals_changed")
	check("optimistic delta cleared when seq passes", opt.size() == 1 and opt[0][1] == 40)
	log.clear()
	m.note_optimistic(500, 0, 21)
	m.poll()
	opt = log.filter(func(e): return e[0] == "vitals_changed")
	check("optimistic delta clamps to max", opt.size() == 1 and opt[0][1] == 100)
	mb.seq = 22
	m.poll()

	# target: hovered monster, then linger, then none
	log.clear()
	mb.target = {"has_target": true, "is_hovered": true, "monster_id": 7, "name": "Fallen One", "hp": 10, "max_hp": 20}
	m.poll(0.016)
	var tg := log.filter(func(e): return e[0] == "target_changed")
	check("hovered monster emits target", tg.size() == 1 and tg[0][1].get("monster_id", -1) == 7)
	log.clear()
	mb.target = {"has_target": false}
	m.poll(3.0)
	m.poll(0.016)
	tg = log.filter(func(e): return e[0] == "target_changed")
	check("target clears after linger", tg.size() >= 1 and tg[tg.size() - 1][1].is_empty())

	# Review Focus 4: bridge not safe -> getters return empty values
	var mb2 := MockBridge.new()
	mb2.empty = true
	log.clear()
	var m2 = _new_model(mb2)
	m2.poll()
	var belts := log.filter(func(e): return e[0] == "belt_changed")
	check("empty bridge results clear topics without errors", belts.size() == 1 and belts[0][1] == [])
	var vit := log.filter(func(e): return e[0] == "vitals_changed")
	check("empty vitals are zeros", vit.size() == 1 and vit[0][1] == 0 and vit[0][2] == 0)

	# stale data must clear when the bridge goes empty after a level change
	log.clear()
	mb.empty = true
	mb.inv_version = 99
	m.poll()
	belts = log.filter(func(e): return e[0] == "belt_changed")
	check("belt clears when bridge empties", belts.size() == 1 and belts[0][1] == [])

	# A scene in the game (Lazarus): the screen fades out, the bridge reads empty for a while with an action still
	# being counted, and comes back with the same version, seq and mana.
	var mb5 := HashBridge.new()
	var m5 = _new_model(mb5)
	m5.poll()
	mb5.empty = true
	mb5.seq += 1
	m5.poll()
	log.clear()
	mb5.empty = false
	m5.poll()
	var quick := log.filter(func(e): return e[0] == "quick_changed")
	check("potions come back when the bridge does", quick.size() == 1 and quick[0][1].get("hp_count", 0) == 2)
	var skills := log.filter(func(e): return e[0] == "skills_changed")
	check("so do the quick spells", not skills.is_empty() and skills[-1][3].size() == 1)

	var mb3 := MockBridge.new()
	mb3.running = false
	var m3 = _new_model(mb3)
	m3.poll()
	check("no polling when game not running", mb3.reads() == mb3.count("is_game_running"))

	var m4 = HudModel.new()
	root.add_child(m4)
	m4.poll()
	check("no bridge no error", true)

	print("test_ui_hud_model: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
