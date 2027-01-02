extends SceneTree

# R-5 new HUD: the HUD root and the bar (plan 2026-12-06-r5-new-hud.md, Task 4). Engine-free. Ports the bar
# assertions of test_hud_belt_and_bindings.gd (F1..F8, belt clicks, native handover and demotion).

const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const HudRootScene = preload("res://scenes/ui/hud_root.tscn")
const Places = preload("res://scripts/ui/stone_places.gd")
const StoneArt = preload("res://scripts/ui/stone_art.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")

const SCREENS := [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3440, 1440), Vector2(3840, 2160)]
const LANGUAGES := ["bg", "cs", "da", "de", "el", "en", "es", "fr", "hr", "hu", "it", "ja", "ko", "pl", "pt_BR", "ro", "ru", "sv", "tr", "uk", "zh_CN", "zh_TW"]
const BUTTONS := [&"character", &"inventory", &"spellbook", &"quests", &"automap", &"menu"]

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
	var equipment: Array = []
	var info := {}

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
	func get_player_xp() -> int: return 10264
	func get_player_next_xp() -> int: return 12489
	func get_character_info() -> Dictionary: return {"stat_pts": stat_pts}.merged(info)
	var inventory := 1
	func get_inventory_version() -> int: return inventory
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
	func get_player_equipment() -> Array:
		_c("get_player_equipment")
		return equipment
	func run_key_action(name_: String, down: bool) -> void: _c("run_key_action", [name_, down])
	func send_key_event(key: int, down: bool) -> void: _c("send_key_event", [key, down])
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
	func bind_spell_hotkey(id: int, t: int, slot: int) -> void: _c("bind_spell_hotkey", [id, t, slot])
	func cast_from_bar(slot: int) -> void: _c("cast_from_bar", [slot])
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

## How far the medallion's edge is from the horn's, in px: what can be seen of both pictures, row by row.
func _to_the_horn(bar) -> float:
	var stone: Image = bar._art.texture.get_image()
	var medal: Image = bar.demons.ring.texture.get_image()
	var at := Vector2i((bar.demons.position + bar.demons.ring.position - bar._art.position).round())
	var least := 9999.0
	for y in medal.get_height():
		if at.y + y >= stone.get_height() - roundi(Places.TOP * bar._s):       # down there it is the bar
			break
		var x := 0
		while x < medal.get_width() and medal.get_pixel(x, y).a < 0.5:
			x += 1
		if x == medal.get_width():
			continue
		var horn := at.x + medal.get_width() / 2
		while horn >= 0 and stone.get_pixel(horn, at.y + y).a < 0.5:
			horn -= 1
		least = minf(least, at.x + x - horn)
	return least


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


## Every place lies in its hollow of the picture, nothing over anything else, all of it on the screen.
func _layout(hud) -> void:
	var bar = hud.bar
	bar.apply_durability([{"durability": 1, "status": 2}, {"durability": 2, "status": 2}, {"durability": 3, "status": 1}, {"durability": 4, "status": 1}])
	bar.apply_pact({"bound": [], "limit": 1})
	bar.apply_xp(16, 5, 10, 5)
	for res: Vector2 in SCREENS:
		bar.layout_for(res)
		var s := StoneArt.scale_of(res)
		var foot := Vector2(res.x / 2.0, res.y)
		var off := []
		for name_: StringName in bar.places:
			var want := Rect2(foot + Places.PLACES[name_].position * s, Places.PLACES[name_].size * s)
			var is_: Rect2 = bar.places[name_].get_global_rect()
			if absf(is_.position.x - want.position.x) > 1.0 or absf(is_.position.y - want.position.y) > 1.0 or absf(is_.size.x - want.size.x) > 1.0 or absf(is_.size.y - want.size.y) > 1.0:
				off.append([name_, is_, want])
		check("%s: every place in its hollow %s" % [res, off], off.is_empty())
		check("%s: the light of an open window's button lies on the stone, not under it" % res, bar.BUTTONS.all(func(n): return bar.places[n].get_index() > bar._art.get_index()) and not bar.places[&"quick_1"].get_index() > bar._art.get_index())
		for name_: StringName in bar.mice:
			var sign_: Rect2 = bar.mice[name_].get_global_rect()
			var plate := Vector2(foot.x + Places.PLACES[name_].get_center().x * s, foot.y - Places.KEY_Y * s)
			check("%s: the mouse of %s on its plate %s" % [res, name_, sign_], (sign_.get_center() - plate).abs() <= Vector2(1, 1) and sign_.size.y <= 15.5 * s and sign_.size.y >= 8.0)
		for side in [[bar.life_orb, -1.0], [bar.mana_orb, 1.0]]:
			var middle: Vector2 = side[0].get_global_rect().get_center()
			check("%s: the orb in its ring %s" % [res, middle], middle.distance_to(foot + Vector2(Places.ORB.x * side[1], -Places.ORB.y) * s) <= 1.5)
		var over: Array[Rect2] = [bar.demons.get_global_rect(), bar.level_up_button.get_global_rect()]
		for tile in bar.durability.get_children():
			over.append(Rect2(bar.durability.position + tile.position, tile.size))
		var ok := true
		for a in over.size():
			ok = ok and Rect2(Vector2.ZERO, res).encloses(over[a]) and over[a].end.y <= res.y - (Places.TOP - 11.0) * s and over[a].position.y >= res.y - 300.0 * s
			ok = ok and over[a].position.x > foot.x - (Places.ORB.x - 100.0) * s and over[a].end.x < foot.x + (Places.ORB.x - 100.0) * s
			for b in range(a + 1, over.size()):
				ok = ok and not over[a].intersects(over[b])
		check("%s: demons, level-up and four worn things stand over the stone, clear of each other %s" % [res, over], ok)
		var gap := _to_the_horn(bar) / s
		check("%s: the demons' medallion stands close to the horn and does not touch it: %.1f" % [res, gap], gap >= 8.0 and gap <= 20.0)
		check("%s: the level-up button over the third skill" % res, absf(bar.level_up_button.get_global_rect().get_center().x - bar.places[&"quick_3"].get_global_rect().get_center().x) <= 1.0)
		check("%s: the stone is no floor, nor is the glass" % res, bar.covers(foot - Vector2(0, 5)) and bar.covers(foot + Vector2(-Places.ORB.x, -Places.ORB.y) * s) and bar.covers(foot + Vector2(500, -80) * s))
		check("%s: beside it and through the horns lies the world" % res, not bar.covers(foot + Vector2(-Places.ORB.x - 135.0, -150) * s) and not bar.covers(foot - Vector2(0, 170) * s) and not bar.covers(foot + Vector2(-Places.ORB.x, -260) * s))
		check("%s: over an orb a window ends higher than over the stone" % res, bar.top_over(foot.x - Places.ORB.x * s - 20.0, foot.x - Places.ORB.x * s) < bar.top_over(foot.x - 10.0, foot.x + 10.0) - 100.0 * s)
	bar.apply_durability([])
	bar.apply_pact({})


func _box(label: Label) -> Rect2:
	var px := label.get_theme_font_size("font_size")
	var wide := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var r := label.get_global_rect()
	var x := r.get_center().x - wide / 2.0 if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER else r.end.x - wide
	return Rect2(x, r.position.y, wide, r.size.y)


## The middle of its capital letters.
func _caps(label: Label) -> float:
	var px := label.get_theme_font_size("font_size")
	return label.get_global_rect().position.y + label.get_theme_font("font").get_ascent(px) - 0.35 * px


## No word leaves its plate, none is too small to read, whatever the language and the key.
func _words(hud) -> void:
	var bar = hud.bar
	var before := TranslationServer.get_locale()
	for language: String in LANGUAGES:
		TranslationServer.set_locale(language)
		var bad := []
		for res: Vector2 in SCREENS:
			var s := StoneArt.scale_of(res)
			bar.apply_xp(50, 5, 10, 25)
			bar.layout_for(res)
			var plate := Rect2(Vector2(res.x / 2.0, res.y) + Places.PLACES[&"level"].position * s, Places.PLACES[&"level"].size * s)
			var word := _box(bar.level_label)
			if word.position.x < plate.position.x + 8.0 * s or word.end.x > plate.end.x - 8.0 * s or absf(_caps(bar.level_label) - plate.get_center().y) > 0.6 or bar.level_label.get_theme_font_size("font_size") < 9:
				bad.append([res, "level", bar.level_label.text, word, plate])
			var button: Button = bar.level_up_button
			var wide := button.get_theme_font("font").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
			if wide > button.size.x - 20.0 * s or button.get_theme_font_size("font_size") < 9 or button.position.x < res.x / 2.0 - 412.0 * s:
				bad.append([res, "button", button.text, wide, button.size])
		check("%s: level and level-up stand in their plates %s" % [language, bad], bad.is_empty())
	TranslationServer.set_locale(before)
	bar.apply_xp(16, 5, 10, 0)
	KeyMap.path = "user://test_ui_hud_bar_keys.cfg"
	for key in [KEY_BACKSPACE, KEY_PAGEDOWN, KEY_F12, KEY_X, KEY_KP_MULTIPLY]:
		KeyMap.set_key("quick_2", key)
		bar.follow_keys()
		for res: Vector2 in [SCREENS[0], SCREENS[1], SCREENS[2]]:
			bar.layout_for(res)
			var s := StoneArt.scale_of(res)
			var label: Label = bar.places[&"quick_2"].key_label
			var word := _box(label)
			var at := Vector2(bar.places[&"quick_2"].get_global_rect().get_center().x, res.y - Places.KEY_Y * s)
			check("%s: \"%s\" on its plate %s" % [res, label.text, word], label.text == KeyMap.on_plate("quick_2") and word.size.x <= 34.0 * s + 0.5 and absf(word.get_center().x - at.x) <= 1.0 and absf(_caps(label) - at.y) <= 0.6 and label.get_theme_font_size("font_size") >= 9)
	KeyMap.clear("quick_2")
	bar.follow_keys()
	check("a skill without a key: an empty plate", bar.places[&"quick_2"].key_label.text == "")
	KeyMap.reset()
	DirAccess.remove_absolute(KeyMap.path)
	KeyMap.path = KeyMap.PATH
	bar.follow_keys()


## Owner, 2026-12-30: a left click on a skill casts it, a right click brings the list for this place, a second one takes it away
## and changes nothing; in the list a left click puts the spell where the list was opened.
func _skill_clicks(hud, bridge, press: Callable) -> void:
	var book = hud.speedbook
	var kept: Array = hud.bar.quick_spell_data.duplicate()
	hud.bar.quick_spell_data[2] = {"id": 1, "type": 1, "name": "Firebolt"}
	bridge.calls.clear()
	press.call(&"quick_3")
	check("a left click on a skill casts it at the nearest enemy", bridge.called("cast_from_bar") == [[2]] and bridge.calls.size() == 1 and not book.visible)
	bridge.calls.clear()
	press.call(&"right")
	check("a left click on the right button's spell casts that", bridge.called("cast_from_bar") == [[4]] and bridge.calls.size() == 1 and not book.visible)
	bridge.calls.clear()
	press.call(&"quick_3", MOUSE_BUTTON_RIGHT)
	check("a right click brings the list for the third place", book.visible and book.place == 2)
	check("it stands over the bar", book.get_global_rect().end.y <= hud.bar.screen.y - Places.TOP * hud.bar.scale_now())
	press.call(&"quick_3", MOUSE_BUTTON_RIGHT)
	check("a second right click takes it away", not book.visible)
	press.call(&"quick_3", MOUSE_BUTTON_RIGHT)
	press.call(&"right", MOUSE_BUTTON_RIGHT)
	check("on another place it moves there", book.visible and book.place == book.READY)
	book._on_pressed(MOUSE_BUTTON_RIGHT, 0)
	check("a right click in the list takes it away too", not book.visible)
	check("and nothing has changed by all that", bridge.calls.is_empty())
	press.call(&"quick_3", MOUSE_BUTTON_RIGHT)
	book._on_pressed(MOUSE_BUTTON_LEFT, 0)
	var sp: Dictionary = book.spell_data[0]
	check("a left click on a spell puts it on the third place", bridge.calls.size() == 1 and bridge.called("bind_spell_hotkey") == [[int(sp["id"]), int(sp["type"]), 2]] and not book.visible)
	bridge.calls.clear()
	press.call(&"right", MOUSE_BUTTON_RIGHT)
	book._on_pressed(MOUSE_BUTTON_LEFT, 0)
	check("or on the right button", bridge.calls.size() == 1 and bridge.called("select_spell") == [[int(sp["id"]), int(sp["type"])]])
	hud._choose_for(2)
	var beside := InputEventMouseButton.new()
	beside.button_index = MOUSE_BUTTON_RIGHT
	beside.pressed = true
	beside.position = Vector2(4, 4)
	bridge.calls.clear()
	check("a right click in the world takes it away and does no more", hud._leaves_speedbook(beside) and not book.visible and bridge.calls.is_empty())
	check("the next one is the world's", not hud._leaves_speedbook(beside))
	hud.bar.quick_spell_data.assign(kept)


## A button does what its key does.
func _buttons(hud, bridge) -> void:
	var press := func(name_: StringName, button := MOUSE_BUTTON_LEFT) -> void: hud.bar.place_pressed.emit(name_, button)
	var P = hud.PanelManager
	for pair in [[&"character", P.LEFT_CHARACTER], [&"spellbook", P.LEFT_SPELLBOOK], [&"quests", P.LEFT_QUESTS]]:
		hud.panels.close_all()
		press.call(pair[0])
		check("%s opens, and its button is lit" % pair[0], hud.panels.left == pair[1] and hud.bar.places[pair[0]].highlighted)
		press.call(pair[0])
		check("and closes", hud.panels.left == P.LEFT_NONE and not hud.bar.places[pair[0]].highlighted)
	press.call(&"inventory")
	check("the bag opens", hud.panels.right == P.RIGHT_INVENTORY)
	press.call(&"inventory")
	check("and closes ", hud.panels.right == P.RIGHT_NONE)
	bridge.calls.clear()
	press.call(&"automap")
	check("the map as with its key", bridge.called("run_key_action") == [["Toggle Automap", true], ["Toggle Automap", false]])
	bridge.calls.clear()
	press.call(&"menu")
	check("the menu as with Escape", bridge.called("send_key_event") == [[27, true]])
	bridge.calls.clear()
	press.call(&"attack")
	press.call(&"attack", MOUSE_BUTTON_RIGHT)
	check("the attack is only shown", bridge.calls.is_empty() and not hud.speedbook.visible)
	_skill_clicks(hud, bridge, press)
	press.call(&"quick_3")
	check("an empty skill place opens it too", hud.speedbook.visible)
	hud.speedbook.close()
	for name_: StringName in BUTTONS:
		var key := KeyMap.short(String(name_))
		check("%s says what it is and its key: %s" % [name_, hud.bar.places[name_].tooltip_text], hud.bar.places[name_].tooltip_text != "" and (key == "" or "[%s]" % key in hud.bar.places[name_].tooltip_text))
	check("the readied spell stands on the right button", hud.bar.places[&"right"].icon == IconProvider.spell_icon(null, 1, 1) and "Firebolt" in hud.bar.places[&"right"].tooltip_text)


## The left button shows what he strikes with.
func _hands(hud, bridge) -> void:
	var attack = hud.bar.places[&"attack"]
	var look := func(things: Array) -> void:
		bridge.equipment = things
		bridge.inventory += 1
		hud.model.poll()
	var sword := {"slot_id": 4, "type": 1, "curs_id": 64, "name": "Short Sword", "durability": 9}
	var shield := {"slot_id": 5, "type": 5, "curs_id": 83, "name": "Buckler", "durability": 9}
	bridge.info = {"damage_min": 3, "damage_max": 9, "to_hit": 71}
	look.call([sword, shield])
	check("the sword in his hand", attack.icon == IconProvider.item_icon(null, sword))
	check("with its name in the tip: %s" % attack.tooltip_text, "Short Sword" in attack.tooltip_text)
	look.call([shield.merged({"slot_id": 4}, true), sword.merged({"slot_id": 5}, true)])
	check("not the shield, whichever hand holds it", attack.icon == IconProvider.item_icon(null, sword))
	look.call([shield, {"slot_id": 0, "type": 7, "curs_id": 90, "name": "Cap"}])
	check("without a weapon a fist", attack.icon == StoneArt.picture("fist", 1.0) or attack.icon != null and attack.icon != IconProvider.item_icon(null, shield))
	bridge.calls.clear()
	for n in 10:
		hud.model.poll()
	check("asked only when something changed", bridge.called("get_player_equipment").is_empty())


func _initialize() -> void:
	var hud = HudRootScene.instantiate()
	root.add_child(hud)
	var bridge := MockBridge.new()
	hud.set_bridge(bridge)
	hud.model.poll()

	check("root is a CanvasLayer on layer 10", hud is CanvasLayer and hud.layer == 10)
	check("ten places for skills and potions and six buttons", hud.bar.places.size() == 16)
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
	var bound: Array = hud.bar.quick_spell_data.duplicate()
	for i in range(4):
		hud.bar.quick_spell_data[i] = {"id": 1, "type": 1, "name": "Firebolt"}
		bridge.calls.clear()
		_key(hud, KEY_1 + i)
		check("%d calls quick_cast_hotkey(%d)" % [i + 1, i], bridge.called("quick_cast_hotkey") == [[i]])
	bridge.calls.clear()
	hud.bar.quick_spell_data.assign(bound)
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
	hud.bar.place_pressed.emit(&"potion_life", MOUSE_BUTTON_LEFT)
	hud.bar.place_pressed.emit(&"town_portal", MOUSE_BUTTON_LEFT)
	check("clicking Q slot and T slot", bridge.called("use_smart_potion") == [[0]] and bridge.called("use_smart_town_portal").size() == 1)
	bridge.calls.clear()
	hud.bar.place_pressed.emit(&"quick_1", MOUSE_BUTTON_LEFT)
	check("clicking a bound quick slot casts", bridge.called("cast_from_bar") == [[0]])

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

	_layout(hud)
	_words(hud)
	_buttons(hud, bridge)
	_hands(hud, bridge)

	# quick block: potions Q W E and portal T counts, spell in slot 1
	check("Q slot shows heal count 3", hud.bar.places[&"potion_life"].count_label.text == "3" and hud.bar.places[&"potion_life"].count_label.visible)
	check("W slot without mana potions shows no count", not hud.bar.places[&"potion_mana"].count_label.visible)
	check("T slot shows 2 scrolls", hud.bar.places[&"town_portal"].count_label.text == "2")
	check("quick slot 1 highlighted for the active spell", hud.bar.places[&"quick_1"].highlighted)
	check("quick slot 1 shows mana cost badge", hud.bar.places[&"quick_1"].badge_label.text == "6")

	# level-up button
	check("level-up button hidden without stat points", not hud.bar.level_up_button.visible)
	bridge.stat_pts = 3
	bridge.seq += 1
	hud.model.poll()
	check("level-up button visible with stat points", hud.bar.level_up_button.visible)
	check("level label", hud.bar.level_label.text.contains("4"))
	check("xp line ratio", absf(hud.bar.xp_line.ratio - 0.5) < 0.001)
	check("xp tooltip shows within-level numbers", hud.bar.xp_line.tooltip_text == "Experience 2224 / 4449")
	hud.bar.apply_xp(30, 15871031, 20066900, 0)
	check("xp mid-level progress", hud.bar.xp_line.tooltip_text == "Experience 300000 / 4495869" and absf(hud.bar.xp_line.ratio - 300000.0 / 4495869.0) < 0.000001)
	hud.bar.apply_xp(50, 1310707109, 1310707109, 0)
	check("xp full at max level", hud.bar.xp_line.ratio == 1.0)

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
	check("with its picture and how much is left", signs[0].picture.icon == IconProvider.item_icon(null, {"curs_id": 13}) and signs[0].left.text == "4")
	check("and large enough to be seen %s" % signs[0].size, signs[0].size.x >= roundf(52.0 * hud.bar.scale_now()))
	hud.model.durability_changed.emit([])
	check("durability hidden when no warnings", not hud.bar.durability.visible)

	# the Warlock (item 105): a price in life
	hud.bar.apply_skills(53, 1, [{"id": 53, "type": 1, "name": "Blood Arrow", "mana_cost": 0, "life_cost": 2, "hotkey": "F1"}])
	hud.bar.apply_vitals(3, 90, 0, 5)
	check("a price in life on the button", hud.bar.places[&"quick_1"].badge_label.text == "2" and hud.bar.places[&"quick_1"].usable)
	hud.bar.apply_vitals(2, 90, 0, 5)
	check("one point is always left", not hud.bar.places[&"quick_1"].usable)

	await _demons(hud, bridge)

	hud.queue_free()
	print("test_ui_hud_bar: %d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
