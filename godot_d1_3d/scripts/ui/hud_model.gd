extends Node

# R-5 new HUD: the one data layer between the bridge and the HUD (spec 2026-12-06-r5-remake-hud-design.md,
# "Architecture"). The HUD root calls poll() once per frame. Cheap per-frame values (life, mana, XP) are read
# every poll; heavier topics are fetched only when a cheap key changed (inventory version, action seq, later
# the bridge's state hashes) and only while a consumer wants them. Every signal fires only when its value
# differs from the last one sent (the first poll always sends), so components update in place and only on a
# change. Components never read the bridge themselves; mutations still go through the bridge's queued actions.

signal vitals_changed(hp: int, max_hp: int, mana: int, max_mana: int)
signal held_changed(part: float)         # of his whole life, what a Warlock's demons lock (item 105)
signal xp_changed(level: int, xp: int, next_xp: int, stat_points: int)
signal belt_changed(items: Array)
signal quick_changed(potions: Dictionary, portal: Dictionary)
signal skills_changed(active_spell: int, active_type: int, spells: Array)
signal hands_changed(weapon: Dictionary, info: Dictionary)   # what he strikes with, {} for the bare fist; get_character_info()
signal target_changed(summary: Dictionary)
signal durability_changed(warnings: Array)
signal inventory_changed(equipment: Array, backpack: Array, gold: int)
signal character_changed(info: Dictionary)
signal demons_changed(pact: Dictionary)    # a Warlock's sheet: his demon and the bound ones (get_pact_state); {} for all others
signal pact_changed(pact: Dictionary)      # the same for the sign on the bar, a few times in a second
signal spellbook_changed(page: int, entries: Array)
signal quests_changed(quests: Array)
signal stash_changed(info: Dictionary, items: Array)
signal hover_changed(info: Dictionary)
signal panels_changed(left: int, right: int)
signal store_changed(goods: Dictionary)      # get_store_goods() of an open list of a townsman, {} without one
signal cursor_changed(id: int)               # the engine's cursor_id: 2 to 10 wait for a target
signal modal_changed(kind: int, payload: Dictionary)
signal checkpoints_changed(list: Dictionary)      # get_checkpoint_list() while the hero stands on one and has asked for it, else {}

const OPTIMISTIC_TTL_MS := 1500
const TARGET_LINGER_S := 2.5
const PACT_MS := 200
const HANDS := [4, 5]            # INVLOC_HAND_LEFT, INVLOC_HAND_RIGHT
const ITEM_SHIELD := 5           # ItemType::Shield

# R-5b modal route values. These MUST equal modal_root.gd's ROUTE_* constants: the model is the
# data layer's leaf and never preloads modal_root (the coupling is these integers only, and both
# files carry this comment).
const MODAL_ROUTE_NONE := 0
const MODAL_ROUTE_ROW_MENU := 1
const MODAL_ROUTE_QTEXT := 2
const MODAL_ROUTE_GOLD := 3

var bridge = null
var _caps := {}
var _wanted := {&"vitals": true, &"xp": true, &"belt": true, &"quick": true, &"skills": true,
	&"target": true, &"durability": true, &"hover": true, &"pact": true, &"hands": true, &"checkpoints": true}
var _last := {}          # topic -> last emitted value
var _keys := {}          # topic -> last cheap key the topic was fetched for
var _optimistic := {}    # {hp, mana, seq, until}
var _target_id := -1
var _target_linger := 0.0

func set_bridge(b) -> void:
	bridge = b
	_caps.clear()
	_last.clear()
	_keys.clear()

func _bm(m: String) -> bool:
	if bridge == null:
		return false
	if not _caps.has(m):
		_caps[m] = bridge.has_method(m)
	return _caps[m]

func want(topic: StringName, on: bool) -> void:
	_wanted[topic] = on
	if on:
		_keys.erase(topic)   # refetch on show: a hidden consumer may have missed changes

func wants(topic: StringName) -> bool:
	return bool(_wanted.get(topic, false))

func set_target_monster(monster_id: int) -> void:
	_target_id = monster_id
	_target_linger = TARGET_LINGER_S

func note_optimistic(hp_delta: int, mana_delta: int, seq_at_push: int) -> void:
	_optimistic = {"hp": hp_delta, "mana": mana_delta, "seq": seq_at_push,
		"until": Time.get_ticks_msec() + OPTIMISTIC_TTL_MS}

# Forget everything sent so far: the next poll re-emits every wanted topic (used when the HUD is shown again).
func reset() -> void:
	_last.clear()
	_keys.clear()

func _emit_if_changed(topic: StringName, value, emitter: Callable) -> void:
	if _last.has(topic) and _last[topic] == value:
		return
	_last[topic] = value
	emitter.call()

func _read(m: String, default):
	return bridge.call(m) if _bm(m) else default

func _read_pact() -> Dictionary:
	var pact: Dictionary = _read("get_pact_state", {}).duplicate()
	pact.erase("bindable")         # these two change all the time, and neither the sheet nor the sign shows them
	pact.erase("fury")
	return pact

func poll(delta: float = 0.0) -> void:
	if bridge == null:
		return
	if _bm("is_game_running") and not bridge.is_game_running():
		return
	var seq: int = _read("get_last_action_seq", 0)
	var inv_ver: int = _read("get_inventory_version", 0)
	# The bridge's per-topic state hashes (R-5 Task 6): [0] backpack+equipment+gold, [1] belt, [2] character,
	# [3] spellbook, [4] quests, [5] stash. Empty while the engine is not safe to read (level change, menus).
	var hashes: PackedInt64Array = _read("get_hud_state_hashes", PackedInt64Array())
	# Part of every key below that has no hash of its own: what was read as empty meanwhile must be read again.
	var unreadable := hashes.is_empty()

	# vitals (every poll; cheap)
	var hp: int = _read("get_player_hp", 0)
	var max_hp: int = _read("get_player_max_hp", 0)
	var mana: int = _read("get_player_mana", 0)
	var max_mana: int = _read("get_player_max_mana", 0)
	if not _optimistic.is_empty():
		if seq > int(_optimistic.seq) or Time.get_ticks_msec() > int(_optimistic.until):
			_optimistic = {}
		else:
			hp = clampi(hp + int(_optimistic.hp), 0, max(max_hp, 0))
			mana = clampi(mana + int(_optimistic.mana), 0, max(max_mana, 0))
	var held: int = _read("get_player_held_life", 0)
	var held_part := float(held) / (max_hp + held) if held > 0 else 0.0
	if held_part != float(_last.get(&"held", 0.0)):
		_last[&"held"] = held_part
		held_changed.emit(held_part)
	_emit_if_changed(&"vitals", [hp, max_hp, mana, max_mana],
		func(): vitals_changed.emit(hp, max_hp, mana, max_mana))

	# xp (every poll; the character info only on an inventory/action change)
	var level: int = _read("get_player_level", 0)
	var xp: int = _read("get_player_xp", 0)
	var next_xp: int = _read("get_player_next_xp", 0)
	var pts_key := [inv_ver, seq, level, unreadable]
	if _keys.get(&"stat_points") != pts_key:
		_keys[&"stat_points"] = pts_key
		var info: Dictionary = _read("get_character_info", {})
		_last[&"stat_points_value"] = int(info.get("stat_pts", 0))
	var pts: int = int(_last.get(&"stat_points_value", 0))
	_emit_if_changed(&"xp", [level, xp, next_xp, pts], func(): xp_changed.emit(level, xp, next_xp, pts))

	var key := [inv_ver, seq, unreadable]
	var belt_key = [hashes[1]] if hashes.size() == 6 else key
	if wants(&"belt") and _keys.get(&"belt") != belt_key:
		_keys[&"belt"] = belt_key
		var items: Array = _read("get_belt_items", [])
		_emit_if_changed(&"belt", items, func(): belt_changed.emit(items))

	if wants(&"quick"):
		var qkey := [inv_ver, seq, mana, unreadable]
		if _keys.get(&"quick") != qkey:
			_keys[&"quick"] = qkey
			var potions: Dictionary = _read("get_potion_summary", {})
			var portal: Dictionary = _read("get_town_portal_summary", {})
			_emit_if_changed(&"quick", [potions, portal], func(): quick_changed.emit(potions, portal))

	if wants(&"skills"):
		var spell: int = _read("get_player_spell", -1)
		var stype: int = _read("get_player_spell_type", -1)
		var skey := [inv_ver, seq, spell, stype, unreadable]
		if _keys.get(&"skills") != skey:
			_keys[&"skills"] = skey
			var spells: Array = _read("get_available_spells", [])
			_emit_if_changed(&"skills", [spell, stype, spells], func(): skills_changed.emit(spell, stype, spells))

	# With the character's hash: strength and skill change the numbers, not what is in the hand.
	if wants(&"hands"):
		var hkey := [hashes[0], hashes[2]] if hashes.size() == 6 else key
		if _keys.get(&"hands") != hkey:
			_keys[&"hands"] = hkey
			var weapon := {}
			for item: Dictionary in _read("get_player_equipment", []):
				if int(item.get("slot_id", -1)) in HANDS and int(item.get("type", ITEM_SHIELD)) != ITEM_SHIELD:
					weapon = item
					break
			var sheet: Dictionary = _read("get_character_info", {})
			_emit_if_changed(&"hands", [weapon, sheet], func(): hands_changed.emit(weapon, sheet))

	if wants(&"target"):
		_poll_target(delta)

	if wants(&"durability") and _keys.get(&"durability") != key:
		_keys[&"durability"] = key
		var warnings: Array = _read("get_player_durability_warnings", [])
		_emit_if_changed(&"durability", warnings, func(): durability_changed.emit(warnings))

	if wants(&"inventory"):
		var ikey = [hashes[0]] if hashes.size() == 6 else ([inv_ver] if not _bm("get_hud_state_hashes") else [])
		if _keys.get(&"inventory") != ikey:
			_keys[&"inventory"] = ikey
			var equipment: Array = _read("get_player_equipment", []) if not ikey.is_empty() else []
			var backpack: Array = _read("get_player_backpack", []) if not ikey.is_empty() else []
			var gold: int = _read("get_player_gold", 0) if not ikey.is_empty() else 0
			_emit_if_changed(&"inventory", [equipment, backpack, gold],
				func(): inventory_changed.emit(equipment, backpack, gold))

	if wants(&"character"):
		var ckey = [hashes[2]] if hashes.size() == 6 else key
		if _keys.get(&"character") != ckey:
			_keys[&"character"] = ckey
			var info: Dictionary = _read("get_character_info", {})
			_emit_if_changed(&"character", info, func(): character_changed.emit(info))
		var own := _read_pact()
		_emit_if_changed(&"demons", own, func(): demons_changed.emit(own))

	if wants(&"pact") and Time.get_ticks_msec() >= int(_keys.get(&"pact", 0)):
		_keys[&"pact"] = Time.get_ticks_msec() + PACT_MS
		var pact := _read_pact()
		_emit_if_changed(&"pact", pact, func(): pact_changed.emit(pact))

	if wants(&"spellbook"):
		var bkey = [hashes[3]] if hashes.size() == 6 else key
		if _keys.get(&"spellbook") != bkey:
			_keys[&"spellbook"] = bkey
			var page: int = _read("get_spell_book_page", 0)
			var entries: Array = _read("get_spell_book_entries", [])
			_emit_if_changed(&"spellbook", [page, entries], func(): spellbook_changed.emit(page, entries))

	if wants(&"quests"):
		var qkey = [hashes[4]] if hashes.size() == 6 else key
		if _keys.get(&"quests") != qkey:
			_keys[&"quests"] = qkey
			var quests: Array = _read("get_quests_info", [])
			_emit_if_changed(&"quests", quests, func(): quests_changed.emit(quests))

	if wants(&"stash"):
		var skey = [hashes[5]] if hashes.size() == 6 else key
		if _keys.get(&"stash") != skey:
			_keys[&"stash"] = skey
			var sinfo: Dictionary = _read("get_stash_info", {})
			var sitems: Array = _read("get_stash_items", [])
			_emit_if_changed(&"stash", [sinfo, sitems], func(): stash_changed.emit(sinfo, sitems))

	if wants(&"cursor"):
		var cursor: int = _read("get_cursor_id", 1)
		_emit_if_changed(&"cursor", cursor, func(): cursor_changed.emit(cursor))

	# The list itself, not the engine's page of four rows; only the phone's shop wants it. Before "modal", which it belongs to.
	if wants(&"store"):
		var store_rev: Vector2i = _read("get_store_rev", Vector2i.ZERO)
		if _keys.get(&"store") != store_rev:
			_keys[&"store"] = store_rev
			var goods: Dictionary = _read("get_store_goods", {}) if store_rev.x != 0 else {}
			_emit_if_changed(&"store", goods, func(): store_changed.emit(goods))

	# R-5b modal routing: one topic for every modal screen (row menu / qtext / gold dialogs).
	# Priority: an open gold dialog > qtext > row menu; nothing when the engine has no modal up.
	# The heavy per-route data is fetched only here — the panels never read the bridge (data rule).
	if wants(&"modal"):
		if not _read("is_modal_active", false):
			_emit_if_changed(&"modal", [MODAL_ROUTE_NONE, {}], func(): modal_changed.emit(MODAL_ROUTE_NONE, {}))
		else:
			var m_dead: bool = _read("is_player_dead", false)
			var m_hellfire: bool = _read("is_hellfire", false)
			var m_gold: Dictionary = _read("get_gold_dialog_info", {})
			if bool(m_gold.get("open", false)):
				# The gold dialogs are Godot-drawn in Definitive (Task 2 gates the engine's own).
				_emit_if_changed(&"modal", [MODAL_ROUTE_GOLD, m_gold], func(): modal_changed.emit(MODAL_ROUTE_GOLD, m_gold))
			elif _read("is_qtext_active", false):
				var m_title: String = _read("get_qtext_title", "")
				var m_lines: Array = _read("get_qtext_lines", [])
				var m_qpayload := {"title": m_title, "lines": m_lines}
				_emit_if_changed(&"modal", [MODAL_ROUTE_QTEXT, m_qpayload], func(): modal_changed.emit(MODAL_ROUTE_QTEXT, m_qpayload))
			else:
				var m_mtype: int = _read("get_modal_type", 0)
				var m_items: Array = _read("get_current_menu_items", [])
				var m_sel: int = _read("get_modal_selection_index", -1)
				var m_store_gold: int = _read("get_store_gold", -1)
				var m_rpayload := {"mtype": m_mtype, "items": m_items, "sel": m_sel,
					"store_gold": m_store_gold, "page": _read("get_store_page", {}), "dead": m_dead, "hellfire": m_hellfire}
				_emit_if_changed(&"modal", [MODAL_ROUTE_ROW_MENU, m_rpayload], func(): modal_changed.emit(MODAL_ROUTE_ROW_MENU, m_rpayload))

	if wants(&"checkpoints"):
		var ways: Dictionary = _read("get_checkpoint_list", {}) if bool(_read("get_checkpoint", {}).get("open", false)) else {}
		_emit_if_changed(&"checkpoints", ways, func(): checkpoints_changed.emit(ways))

	# The item under the cursor in the world (the engine's hover), for the tooltip: {} when none.
	if wants(&"hover"):
		var hinfo: Dictionary = _read("get_hover_item_info", {}) if _read("has_hover_item", false) else {}
		_emit_if_changed(&"hover", hinfo, func(): hover_changed.emit(hinfo))

	# Which panels the engine has open (cheap read under the bridge lock); the panel manager adopts engine-side
	# changes from this.
	if _bm("get_ui_panels"):
		var p: Vector2i = bridge.get_ui_panels()
		_emit_if_changed(&"panels", p, func(): panels_changed.emit(p.x, p.y))

# Hovered monster first; after the cursor leaves it, the last one lingers for TARGET_LINGER_S (as the old bar).
func _poll_target(delta: float) -> void:
	var summary := {}
	if _bm("get_target_monster_summary"):
		var hover: Dictionary = bridge.get_target_monster_summary(-1)
		if hover.get("has_target", false) and hover.get("is_hovered", false):
			_target_id = int(hover.get("monster_id", -1))
			_target_linger = TARGET_LINGER_S
			summary = hover
		elif _target_id >= 0 and _target_linger > 0.0:
			_target_linger -= delta
			var live: Dictionary = bridge.get_target_monster_summary(_target_id)
			if live.get("has_target", false) and _target_linger > 0.0:
				summary = live
			else:
				_target_id = -1
		else:
			_target_id = -1
	_emit_if_changed(&"target", summary, func(): target_changed.emit(summary))
