extends SceneTree

# R-5 new HUD: the HUD root and the bar (plan 2026-12-06-r5-new-hud.md, Task 4). Engine-free. Ports the bar
# assertions of test_hud_belt_and_bindings.gd (F1..F8, belt clicks, native handover and demotion).

const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const HudRootScene = preload("res://scenes/ui/hud_root.tscn")

var failures := 0

func check(label: String, condition: bool) -> void:
	if condition:
		print("PASS  ", label)
	else:
		failures += 1
		print("FAIL  ", label)

class MockBridge extends RefCounted:
	var calls: Array = []
	var text_input := false
	var inventory_open := false
	var hp := 50
	var max_hp := 100
	var mana := 25
	var max_mana := 50
	var seq := 10
	var fallbacks := 0
	var belt_overrides := {}
	var native_calls := []
	var stat_pts := 0
	var target := {}
	var pact := {}
	var pact_reads := 0

	func _c(name: String, args: Array = []) -> void:
		calls.append([name, args])
	func called(name: String) -> Array:
		var out := []
		for c in calls:
			if c[0] == name:
				out.append(c[1])
		return out

	func is_game_running() -> bool: return true
	func is_engine_ready() -> bool: return true
	func is_text_input_active() -> bool: return text_input
	func is_inventory_open() -> bool: return inventory_open
	func get_belt_items() -> Array:
		var arr = []
		for i in range(8):
			arr.append({"slot_id": i, "name": "Potion of Healing" if i < 4 else "Potion of Mana",
				"type": 1 if i < 4 else 3, "count": 1, "misc_id": 3 if i < 4 else 6, "can_use": true})
		for slot in belt_overrides:
			arr[slot] = belt_overrides[slot]
		return arr
	func get_native_item_fallbacks() -> int: return fallbacks
	func use_belt_slot_native(idx: int, misc_id: int, hp_mode: int, hp_delta: int,
		mana_mode: int, mana_delta: int, str_d: int, mag_d: int, dex_d: int, vit_d: int) -> void:
		native_calls.append({"idx": idx, "misc_id": misc_id, "hp_mode": hp_mode, "hp_delta": hp_delta,
			"mana_mode": mana_mode, "mana_delta": mana_delta})
		seq += 1
	func get_player_hp() -> int: return hp
	func get_player_max_hp() -> int: return max_hp
	func get_player_mana() -> int: return mana
	func get_player_max_mana() -> int: return max_mana
	func get_player_hp_raw() -> int: return hp * 64
	func get_player_max_hp_raw() -> int: return max_hp * 64
	func get_player_mana_raw() -> int: return mana * 64
	func get_player_max_mana_raw() -> int: return max_mana * 64
	func get_player_item_flags() -> int: return 0
	func get_player_class() -> int: return 0
	func get_player_level() -> int: return 4
	func get_player_xp() -> int: return 500
	func get_player_next_xp() -> int: return 1000
	func get_character_info() -> Dictionary: return {"stat_pts": stat_pts}
	func get_inventory_version() -> int: return 1
	func get_last_action_seq() -> int: return seq
	func get_last_action_rng_seed() -> int: return 12345
	func get_rng_seed() -> int: return 12345
	func is_hellfire() -> bool: return false
	func get_potion_summary() -> Dictionary: return {"hp_count": 3, "hp_best_type": 1, "mana_count": 0}
	func get_town_portal_summary() -> Dictionary: return {"scroll_count": 2}
	func get_player_spell() -> int: return 1
	func get_player_spell_type() -> int: return 1
	func get_available_spells() -> Array:
		return [{"id": 1, "type": 1, "name": "Firebolt", "mana_cost": 6, "hotkey": "F1"}]
	func get_target_monster_summary(id: int = -1) -> Dictionary: return target.duplicate()
	func get_player_durability_warnings() -> Array: return []
	func get_pact_state() -> Dictionary:
		pact_reads += 1
		return pact.duplicate(true)
	func get_cursor_id() -> int: return 1
	func use_belt_slot(idx: int) -> void:
		_c("use_belt_slot", [idx]); seq += 1
	func click_belt_slot(idx: int) -> void: _c("click_belt_slot", [idx])
	func use_smart_potion(kind: int) -> void: _c("use_smart_potion", [kind])
	func use_smart_town_portal() -> void: _c("use_smart_town_portal")
	func quick_cast_hotkey(idx: int) -> void: _c("quick_cast_hotkey", [idx])
	func select_spell(id: int, t: int) -> void: _c("select_spell", [id, t])
	func get_belt_item_texture(_i: int): return null
	func get_item_texture(_c: int): return null
	func get_spell_icon_texture(_a: int, _b: int): return null

func _key(hud, kc: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = kc
	hud._handle_key(ev)

func _mouse(button: int) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	return ev

func _count_children(n: Node) -> int:
	var c := 0
	for ch in n.get_children(true):
		c += 1 + _count_children(ch)
	return c

## Plan item 122 on the PC (owner, 2026-12-27): a Warlock's bound demons counted beside the life orb.
func _demons(hud, bridge) -> void:
	var sign_: Control = hud.bar.demons
	hud.bar.visible = true
	var look := func(pact: Dictionary) -> void:
		bridge.pact = pact
		hud.model.reset()
		hud.model.poll()
	var one := {"held_life": 9, "limit": 1, "bound": [], "bound_ones": [], "bindable": [3], "fury": 0, "demon_id": 0, "demon_hp": 15,
		"demon_max_hp": 20, "demon_name": "Hellspawn", "demon_alive": true}
	look.call({})
	check("nobody but a Warlock has the demons' sign", not sign_.visible)
	check("nor does it take a click there", not hud._over_hud(sign_.get_global_rect().get_center()))
	look.call(one)
	check("none bound: 0/1, faded", sign_.visible and sign_.picture.words == "0/1" and sign_.picture.faint)
	check("the ring is the life of his own", is_equal_approx(sign_.picture.own, 0.75))
	look.call(one.merged({"limit": 3, "bound": [7, 9]}, true))
	check("two of three", sign_.picture.words == "2/3" and not sign_.picture.faint)
	check("its tip says both (%s)" % sign_.tooltip_text, "2 / 3" in sign_.tooltip_text and "Hellspawn" in sign_.tooltip_text and "15 / 20" in sign_.tooltip_text)
	look.call(one.merged({"demon_alive": false, "demon_id": -1, "demon_hp": 0}, true))
	check("his own is dead: no ring, and the tip says how it comes back", sign_.picture.own == 0.0 and "15 / 20" not in sign_.tooltip_text and "Bind" in sign_.tooltip_text)
	check("the mouse on it is not on the world", hud._over_hud(sign_.get_global_rect().get_center()))

	hud.panels.set_left(0)
	sign_.gui_input.emit(_mouse(MOUSE_BUTTON_LEFT))
	check("a click opens the page with their numbers", hud.panels.left == hud.PanelManager.LEFT_CHARACTER)
	sign_.gui_input.emit(_mouse(MOUSE_BUTTON_LEFT))
	check("and another closes it", hud.panels.left == hud.PanelManager.LEFT_NONE)

	# the engine is asked a few times in a second, not in every frame
	bridge.pact_reads = 0
	for n in 20:
		hud.model.poll(0.001)
	check("twenty frames ask the engine once at most (%d)" % bridge.pact_reads, bridge.pact_reads <= 1)
	bridge.pact = one.merged({"bound": [7]}, true)
	# by the clock the model goes by: a timer of 0.3 s takes the time of long frames too and is over after 0.2 s (red on GitHub)
	var end: int = Time.get_ticks_msec() + hud.model.PACT_MS + 20
	while Time.get_ticks_msec() < end:
		await process_frame
	hud.model.poll(0.001)
	check("a new one shows in a moment", sign_.picture.words == "1/1")
	hud.set_touch(true)
	bridge.pact_reads = 0
	hud.model.reset()
	hud.model.poll()
	check("a phone has its own button for it", bridge.pact_reads == 0)
	hud.set_touch(false)


func _initialize() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var bridge := MockBridge.new()
	hud.set_bridge(bridge)
	hud.model.poll()

	check("root is a CanvasLayer on layer 10", hud is CanvasLayer and hud.layer == 10)
	check("8 left and 8 right slots", hud.bar.left_slots.size() == 8 and hud.bar.right_slots.size() == 8)
	check("hud root in the d1de_hud group", hud.is_in_group("d1de_hud"))

	# keys
	for i in range(8):
		bridge.calls.clear()
		_key(hud, KEY_F1 + i)
		check("F%d uses belt slot %d" % [i + 1, i], bridge.called("use_belt_slot") == [[i]])
	for k in [[KEY_Q, 0], [KEY_W, 1], [KEY_E, 2]]:
		bridge.calls.clear()
		_key(hud, k[0])
		check("key %s calls use_smart_potion(%d)" % [OS.get_keycode_string(k[0]), k[1]], bridge.called("use_smart_potion") == [[k[1]]])
	bridge.calls.clear()
	_key(hud, KEY_T)
	check("T calls use_smart_town_portal", bridge.called("use_smart_town_portal").size() == 1)
	for i in range(4):
		bridge.calls.clear()
		_key(hud, KEY_1 + i)
		check("%d calls quick_cast_hotkey(%d)" % [i + 1, i], bridge.called("quick_cast_hotkey") == [[i]])
	bridge.calls.clear()
	_key(hud, KEY_F9)
	check("F9 calls quick_cast_hotkey(8)", bridge.called("quick_cast_hotkey") == [[8]])

	# Review Focus 2: text entry swallows nothing and triggers nothing
	bridge.text_input = true
	bridge.calls.clear()
	for kc in [KEY_Q, KEY_1, KEY_F1, KEY_S, KEY_T]:
		_key(hud, kc)
	check("keys ignored while text input active", bridge.calls.is_empty())
	bridge.text_input = false

	# belt clicks (ported from test_hud_belt_and_bindings.gd)
	bridge.calls.clear()
	hud._on_belt_slot_pressed(2, MOUSE_BUTTON_LEFT, false)
	check("LMB when inventory closed drinks potion", bridge.called("use_belt_slot") == [[2]] and bridge.called("click_belt_slot").is_empty())
	bridge.calls.clear()
	hud.panels.set_right(1)   # inventory open (R-5 Task 8: the panel manager knows)
	hud._on_belt_slot_pressed(2, MOUSE_BUTTON_LEFT, false)
	check("LMB when inventory open clicks belt slot", bridge.called("click_belt_slot") == [[2]] and bridge.called("use_belt_slot").is_empty())
	hud.panels.set_right(0)
	bridge.calls.clear()
	hud._on_belt_slot_pressed(5, MOUSE_BUTTON_RIGHT, false)
	check("RMB drinks potion", bridge.called("use_belt_slot") == [[5]])
	bridge.calls.clear()
	hud._on_belt_slot_pressed(3, MOUSE_BUTTON_LEFT, true)
	check("shift+LMB clicks belt slot", bridge.called("click_belt_slot") == [[3]])

	# smart slots by mouse
	bridge.calls.clear()
	hud._on_left_slot_pressed(4, MOUSE_BUTTON_LEFT)
	hud._on_left_slot_pressed(7, MOUSE_BUTTON_LEFT)
	check("clicking Q slot and T slot", bridge.called("use_smart_potion") == [[0]] and bridge.called("use_smart_town_portal").size() == 1)
	bridge.calls.clear()
	hud._on_left_slot_pressed(0, MOUSE_BUTTON_LEFT)
	check("clicking a bound quick slot casts", bridge.called("quick_cast_hotkey") == [[0]])
	bridge.calls.clear()
	hud._on_left_slot_pressed(0, MOUSE_BUTTON_RIGHT)
	check("right-clicking a bound quick slot selects the spell", bridge.called("select_spell") == [[1, 1]])

	# native handover and demotion (ported)
	var Authority := preload("res://scripts/logic/d1_logic_authority.gd")
	var auth = hud._auth()
	var auth_before: int = auth.get_authority("inventory_item_use")
	auth.set_authority("inventory_item_use", Authority.AUTH_NATIVE)
	bridge.calls.clear()
	bridge.native_calls.clear()
	hud._use_hud_belt_slot(0)
	check("partial heal still decided by C++", bridge.called("use_belt_slot") == [[0]] and bridge.native_calls.is_empty())
	bridge.calls.clear()
	bridge.belt_overrides[1] = {"slot_id": 1, "name": "Potion of Full Healing", "type": 1, "count": 1, "misc_id": 2, "can_use": true}
	hud._use_hud_belt_slot(1)
	check("full heal takes the native path", bridge.native_calls.size() == 1 and bridge.called("use_belt_slot").is_empty())
	if bridge.native_calls.size() == 1:
		var call: Dictionary = bridge.native_calls[0]
		check("native payload: misc id, full hp, mana untouched, slot", call["misc_id"] == 2 and call["hp_mode"] == 1 and call["hp_delta"] == 0 and call["mana_mode"] == 0 and call["idx"] == 1)
	bridge.fallbacks = 1
	hud._check_native_handover()
	bridge.fallbacks = 2
	hud._check_native_handover()
	check("fallback demotes to SHADOW", auth.get_authority("inventory_item_use") == Authority.AUTH_SHADOW)
	bridge.calls.clear()
	bridge.native_calls.clear()
	hud._use_hud_belt_slot(1)
	check("after demotion C++ decides again", bridge.called("use_belt_slot") == [[1]] and bridge.native_calls.is_empty())
	auth.set_authority("inventory_item_use", auth_before)
	bridge.belt_overrides.clear()

	# optimistic delta (old test_native_consumer part 1, now on the new root)
	hud.apply_optimistic_item_delta(30, 0, bridge.seq)
	hud.model.poll()
	check("orb shows predicted hp while action queued", hud.bar.life_orb.value_label.text == "80 / 100")
	bridge.seq += 1
	hud.model.poll()
	check("orb drops the offset once the engine caught up", hud.bar.life_orb.value_label.text == "50 / 100")

	# Review Focus 3: layout at four resolutions
	for res in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3440, 1440)]:
		hud.bar.layout_for(res)
		var screen := Rect2(Vector2.ZERO, res)
		var rects := [hud.bar.life_orb.get_rect(), hud.bar.left_block_rect(), hud.bar.right_block_rect(), hud.bar.mana_orb.get_rect(), hud.bar.demons.get_rect()]
		var ok := true
		for a in range(rects.size()):
			if not screen.encloses(rects[a]):
				ok = false
			for b in range(a + 1, rects.size()):
				if rects[a].intersects(rects[b]):
					ok = false
		check("layout has no overlap at %dx%d" % [res.x, res.y], ok)
		check("the demons' sign stays under the bar's upper edge at %dx%d" % [res.x, res.y], hud.bar.demons.position.y >= hud.bar.hud_top() and hud.bar.demons.size.x >= 40.0)
		check("left block starts ~21%% in at %dx%d" % [res.x, res.y], absf(rects[1].position.x / res.x - 0.21) <= 0.02)

	# belt icons follow the model, in place
	var before := _count_children(hud.bar)
	var three := [{"slot_id": 0, "name": "Potion of Healing", "type": 1, "count": 1, "can_use": true},
		{"slot_id": 1, "name": "Potion of Mana", "type": 3, "count": 1, "can_use": true},
		{"slot_id": 2, "name": "Potion of Healing", "type": 1, "count": 2, "can_use": false}]
	for i in range(5):
		three.append({"slot_id": 3 + i, "type": 0, "name": ""})
	hud.model.belt_changed.emit(three)
	var icons_ok := true
	for i in range(8):
		var has_icon: bool = hud.bar.right_slots[i].icon_rect.texture != null
		if has_icon != (i < 3):
			icons_ok = false
	check("belt icons follow model", icons_ok)
	check("belt count label shows 2", hud.bar.right_slots[2].count_label.visible and hud.bar.right_slots[2].count_label.text == "2")
	check("unusable belt item tinted", hud.bar.right_slots[2].icon_rect.modulate == Color(1, 0.35, 0.35))
	check("belt update keeps child count", _count_children(hud.bar) == before)

	# quick block: potions Q W E and portal T counts, spell in slot 1
	check("Q slot shows heal count 3", hud.bar.left_slots[4].count_label.text == "3" and hud.bar.left_slots[4].count_label.visible)
	check("W slot without mana potions shows no count", not hud.bar.left_slots[5].count_label.visible)
	check("T slot shows 2 scrolls", hud.bar.left_slots[7].count_label.text == "2")
	check("quick slot 1 highlighted for the active spell", hud.bar.left_slots[0].highlighted)
	check("quick slot 1 shows mana cost badge", hud.bar.left_slots[0].badge_label.text == "6")

	# level-up button
	check("level-up button hidden without stat points", not hud.bar.level_up_button.visible)
	bridge.stat_pts = 3
	bridge.seq += 1
	hud.model.poll()
	check("level-up button visible with stat points", hud.bar.level_up_button.visible)
	check("level label", hud.bar.level_label.text.contains("4"))
	check("xp line ratio", absf(hud.bar.xp_line.ratio - 0.5) < 0.001)

	# enemy bar
	check("enemy bar hidden without target", not hud.bar.enemy_bar.visible)
	hud.bar.enemy_bar.apply({"has_target": true, "name": "Hellspawn", "hp": 5, "max_hp": 20, "is_own": true})
	check("his own demon's name is red", hud.bar.enemy_bar.name_label.get_theme_color("font_color") == UiTheme.OWN_DEMON)
	hud.bar.enemy_bar.apply({"has_target": true, "name": "Zombie", "hp": 5, "max_hp": 20})
	check("an enemy's is not", hud.bar.enemy_bar.name_label.get_theme_color("font_color") == UiTheme.TEXT)
	hud.bar.enemy_bar.apply({})
	bridge.target = {"has_target": true, "is_hovered": true, "monster_id": 3, "name": "Fallen One", "hp": 5, "max_hp": 20}
	hud.model.poll(0.016)
	check("enemy bar shows name", hud.bar.enemy_bar.visible and hud.bar.enemy_bar.name_label.text == "Fallen One")
	check("enemy bar hp percent", absf(hud.bar.enemy_bar.ratio - 0.25) < 0.001)

	# durability widget
	hud.model.durability_changed.emit([{"icon_idx": 0, "durability": 2, "max_durability": 30, "status": 2}])
	check("durability warning shown", hud.bar.durability.visible and hud.bar.durability.shown_count() == 1)
	# owner 2026-12-27: his armour broke and he had seen no sign: it stood there as "Weap", and small
	hud.model.durability_changed.emit([{"icon_idx": 2, "curs_id": 13, "durability": 4, "max_durability": 30, "status": 1}, {"icon_idx": 7, "curs_id": 0, "durability": 1, "max_durability": 30, "status": 2}])
	var signs: Array = hud.bar.durability.get_children()
	check("armour is called armour, a staff a weapon", "Armor" in signs[0].tooltip_text and "Weapon" in signs[1].tooltip_text)
	check("with its picture and how much is left", signs[0].picture.texture == IconProvider.item_icon(null, {"curs_id": 13}) and signs[0].left.text == "4")
	check("as large as a belt slot", signs[0].custom_minimum_size.x >= hud.bar.right_slots[0].size.x - 1.0)
	hud.model.durability_changed.emit([])
	check("durability hidden when no warnings", not hud.bar.durability.visible)

	# the Warlock (item 105): a price in life
	hud.bar.apply_skills(53, 1, [{"id": 53, "type": 1, "name": "Blood Arrow", "mana_cost": 0, "life_cost": 2, "hotkey": "F1"}])
	hud.bar.apply_vitals(3, 90, 0, 5)
	check("a price in life on the button", hud.bar.left_slots[0].badge_label.text == "2" and hud.bar.left_slots[0].usable)
	hud.bar.apply_vitals(2, 90, 0, 5)
	check("one point is always left", not hud.bar.left_slots[0].usable)

	await _demons(hud, bridge)

	hud.queue_free()
	print("test_ui_hud_bar: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
