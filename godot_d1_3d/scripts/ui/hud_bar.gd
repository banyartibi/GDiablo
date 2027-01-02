extends Control
## The PC's bar at the lower edge: stone with a demon round the life and an angel round the mana (plan item 145). The picture
## (tools/hud/) is one, its hollows are open; what changes in the game lies under it, the letters over it. Where everything
## stands is told by stone_places.gd, which is written together with the picture. Built once in _init(); the apply_* setters only
## change properties, never add or free nodes. layout_for() works without being in the tree (the tests call it directly).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const StoneArt = preload("res://scripts/ui/stone_art.gd")
const UiLetters = preload("res://scripts/ui/ui_letters.gd")
const UiMouseSign = preload("res://scripts/ui/components/ui_mouse_sign.gd")
const Places = preload("res://scripts/ui/stone_places.gd")
const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const UiOrb = preload("res://scripts/ui/components/ui_orb.gd")
const UiLine = preload("res://scripts/ui/components/ui_line.gd")
const UiEnemyBar = preload("res://scripts/ui/components/ui_enemy_bar.gd")
const UiDurability = preload("res://scripts/ui/components/ui_durability.gd")
const UiDemons = preload("res://scripts/ui/components/ui_demons.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")

const QUICK := [&"quick_1", &"quick_2", &"quick_3", &"quick_4"]
const POTIONS := [&"potion_life", &"potion_mana", &"potion_rejuv", &"town_portal"]
const BUTTONS := [&"character", &"inventory", &"spellbook", &"quests", &"automap", &"menu"]
const RING := 112.0              # radius of an orb with its ring: so far a click is not on the world
const ORNAMENT := Vector2(144, 290)      # how far horns and wings reach to each side, and how high they stand
const SIGNS := 250.0             # how high the demons' medallion stands, the highest thing over the stone
const MEDAL_X := -490.0            # close to the horn (owner, 2026-12-28)
const WORN_END := 466.0
const PLATE := 34.0              # room for a key's letters
const LEAST := UiLetters.LEAST

signal place_pressed(name_: StringName, button: int)
signal level_up_pressed
signal demons_pressed

var bridge = null

var places := {}                 # name of stone_places.gd -> UiSlot
var life_orb: Control
var mana_orb: Control
var xp_line: Control
var level_label: Label
var level_up_button: Button
var enemy_bar: Control
var durability: Control
var demons: Control              # only a Warlock has it

var quick_spell_data: Array = [{}, {}, {}, {}]

var _mana := 0
var _life := 0
var screen := Vector2.ZERO        # what it was laid out for
var _s := 1.0                    # how much larger or smaller than at 1440p
var _foot := Vector2.ZERO        # the middle of the screen's lower edge
var _body := Control.new()       # the stone: takes the clicks between the places
var _art := TextureRect.new()
var _over := Control.new()       # the letters
var _halo := Panel.new()         # the light round the level-up button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = UiTheme.make_theme()

	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_body)
	life_orb = _add_orb("life")
	mana_orb = _add_orb("mana")
	xp_line = UiLine.new()
	xp_line.parts = 10
	xp_line.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(xp_line)
	for name_: StringName in QUICK + [&"attack", &"right"] + POTIONS + BUTTONS:
		var slot := UiSlot.new()
		slot.into_stone(name_ not in BUTTONS)
		slot.pressed.connect(func(button: int): place_pressed.emit(name_, button))
		places[name_] = slot
		add_child(slot)
	for name_: StringName in POTIONS + [&"attack"]:
		places[name_].icon_rect.trim = true
	places[&"attack"].answers = false        # it only shows what he strikes with

	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art)
	for name_: StringName in BUTTONS:        # their signs are cut into the stone; their light lies on it
		move_child(places[name_], -1)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_over)
	for name_: StringName in places:
		var slot: UiSlot = places[name_]
		for label: Label in [slot.key_label, slot.count_label, slot.badge_label]:
			slot.remove_child(label)
			label.set_anchors_preset(Control.PRESET_TOP_LEFT)
			_over.add_child(label)
	for name_: StringName in mice:
		_over.add_child(mice[name_])
	for orb in [life_orb, mana_orb]:
		orb.remove_child(orb.value_label)
		orb.value_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_over.add_child(orb.value_label)
	level_label = Label.new()
	level_label.add_theme_font_override("font", UiTheme.font())
	level_label.add_theme_color_override("font_color", UiTheme.TEXT)
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_label.focus_mode = Control.FOCUS_NONE
	_over.add_child(level_label)

	level_up_button = Button.new()
	level_up_button.visible = false
	level_up_button.focus_mode = Control.FOCUS_NONE
	level_up_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	level_up_button.mouse_filter = Control.MOUSE_FILTER_STOP
	level_up_button.add_theme_color_override("font_color", Color8(255, 226, 150))
	level_up_button.add_theme_color_override("font_hover_color", Color.WHITE)
	level_up_button.add_theme_color_override("font_pressed_color", UiTheme.GOLD_ACTIVE)
	level_up_button.pressed.connect(func(): level_up_pressed.emit())
	_halo.show_behind_parent = true
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo.set_anchors_preset(Control.PRESET_FULL_RECT)
	level_up_button.add_child(_halo)
	add_child(level_up_button)

	enemy_bar = UiEnemyBar.new()
	add_child(enemy_bar)
	durability = UiDurability.new()
	add_child(durability)
	demons = UiDemons.new()
	demons.pressed.connect(func(): demons_pressed.emit())
	add_child(demons)

	apply_hands({}, {})
	follow_keys()
	resized.connect(func(): layout_for(size))
	layout_for(Vector2(1920, 1080))


func _add_orb(kind: String) -> Control:
	var orb := UiOrb.new()
	orb.kind = kind
	orb.focus_mode = Control.FOCUS_NONE
	orb.into_stone()
	add_child(orb)
	return orb


var mice := {&"attack": UiMouseSign.new(false), &"right": UiMouseSign.new(true)}      # on the plates under these two
var _keys_shown := 0             # KeyMap.revision
var _potions := {}               # what was applied last, to say it again with other keys
var _portal := {}
var _skills: Array = [-1, -1, []]

## The places' letters and tips say the keys the player has set.
func follow_keys() -> void:
	if _keys_shown == KeyMap.revision:
		return
	KeyMap.keys("")                  # they may still be unread
	_keys_shown = KeyMap.revision
	for name_: StringName in BUTTONS:
		if name_ != &"menu":
			places[name_].tooltip_text = KeyMap.title(name_) + KeyMap.behind(name_)
	places[&"menu"].tooltip_text = "%s  [%s]" % [tr("Game menu"), KeyMap.key_name(KEY_ESCAPE)]
	apply_quick(_potions, _portal)
	apply_skills(_skills[0], _skills[1], _skills[2])
	_write_keys()


# --- where everything stands -------------------------------------------------------------------------------------------------

func scale_now() -> float:
	return _s


func _rect_of(name_: StringName) -> Rect2:
	var r: Rect2 = Places.PLACES[name_]
	var from := (_foot + r.position * _s).round()
	return Rect2(from, (_foot + r.end * _s).round() - from)


func layout_for(on: Vector2) -> void:
	screen = on
	_s = StoneArt.scale_of(screen)
	_foot = Vector2(roundf(screen.x / 2.0), screen.y)
	_put(_body, Rect2(_foot + Vector2(-Places.ORB.x, -Places.TOP) * _s, Vector2(Places.ORB.x * 2.0, Places.TOP) * _s))
	_art.texture = StoneArt.picture("bar", _s)
	_put(_art, Rect2((_foot + Places.PICTURE.position * _s).round(), _art.texture.get_size() if _art.texture != null else Vector2.ZERO))
	for name_: StringName in places:
		var slot: UiSlot = places[name_]
		slot.inset(roundf(6.0 * _s) if name_ in POTIONS or name_ == &"attack" else 0.0)
		slot.fit_stone(_s)
		_put(slot, _rect_of(name_))
	for side: Array in [[life_orb, -1.0], [mana_orb, 1.0]]:
		var glass := Vector2.ONE * roundf(Places.GLASS * _s) * 2.0
		_put(side[0], Rect2((_foot + Vector2(Places.ORB.x * side[1], -Places.ORB.y) * _s - glass / 2.0).round(), glass))
		side[0].reach = RING * _s
	_put(xp_line, _rect_of(&"xp"))

	demons.fit(_s)
	demons.position = (_foot + Vector2(MEDAL_X, -Places.TOP - 40.0) * _s - demons.size / 2.0).round()
	durability.fit(_s)
	durability.position = (_foot + Vector2(WORN_END * _s - durability.size.x, -(Places.TOP + 12.0 + UiDurability.SIDE) * _s)).round()
	enemy_bar.size = Vector2(round(screen.x * 0.30), 60)
	enemy_bar.position = Vector2(round(screen.x * 0.35), roundf(screen.y * 0.015))

	_style_level_up()
	_write_all()


func _put(c: Control, r: Rect2) -> void:
	c.position = r.position
	c.size = r.size


## Whether the HUD lies here: the stone, both orbs with their rings, and what stands on the stone. Beside the horns and
## the wings lies the world.
func covers(p: Vector2) -> bool:
	if absf(p.x - _foot.x) <= Places.ORB.x * _s and p.y >= _foot.y - Places.TOP * _s:
		return true
	for orb: Control in [life_orb, mana_orb]:
		if p.distance_to(orb.position + orb.size / 2.0) <= RING * _s:
			return true
	for c: Control in [demons, level_up_button]:
		if c.visible and c.get_rect().has_point(p):
			return true
	for tile: Control in durability.get_children() if durability.visible else []:
		if tile.visible and tile.get_rect().has_point(p - durability.position):
			return true
	return false


## The highest point of the HUD between these two, in px of the screen: so far down a window may reach.
func top_over(x0: float, x1: float) -> float:
	var from := (x0 - _foot.x) / _s
	var to := (x1 - _foot.x) / _s
	var high := 0.0
	if to > -Places.ORB.x and from < Places.ORB.x:
		high = Places.TOP
	if to > 200.0 and from < WORN_END + 8.0:
		high = Places.TOP + 74.0
	if to > MEDAL_X - 50.0 and from < MEDAL_X + 50.0:
		high = SIGNS
	for middle: float in [-Places.ORB.x, Places.ORB.x]:
		if to > middle - ORNAMENT.x and from < middle + ORNAMENT.x:
			high = ORNAMENT.y
	return _foot.y - high * _s


## Where the Speedbook stands, its lower left corner: over the six skills, always at the same spot (owner, 2026-12-28). It
## begins beside the demons' medallion, so neither that nor the orb is covered.
func speedbook_place() -> Vector2:
	return (_foot + Vector2(MEDAL_X + 56.0, -Places.TOP) * _s).round()


## The highest point of what stands between the orbs.
func hud_top() -> float:
	return _foot.y - SIGNS * _s


# --- the letters ---------------------------------------------------------------------------------------------------------------

func _write(label: Label, at: Vector2, size_1440: float, room := 0.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	UiLetters.write(label, at, size_1440 * _s, room, align)


func _write_keys() -> void:
	for name_: StringName in QUICK + POTIONS:
		var slot: UiSlot = places[name_]
		slot.set_key_label(KeyMap.on_plate(name_))
		slot.key_label.add_theme_constant_override("outline_size", 0)
		_write(slot.key_label, Vector2(_rect_of(name_).get_center().x, _foot.y - Places.KEY_Y * _s), 13.0, PLATE * _s)


func _write_all() -> void:
	_write_keys()
	for name_: StringName in mice:
		mice[name_].put(Vector2(_rect_of(name_).get_center().x, _foot.y - Places.KEY_Y * _s), 14.0 * _s)
	for name_: StringName in places:
		var slot: UiSlot = places[name_]
		var r := _rect_of(name_)
		for label: Label in [slot.count_label, slot.badge_label]:
			label.add_theme_constant_override("outline_size", maxi(roundi(6.0 * _s), 3))
		_write(slot.count_label, Vector2(r.end.x - 4.0 * _s, r.end.y - 11.0 * _s), 17.0, r.size.x - 8.0 * _s, HORIZONTAL_ALIGNMENT_RIGHT)
		_write(slot.badge_label, Vector2(r.end.x - 4.0 * _s, r.position.y + 11.0 * _s), 14.0, r.size.x - 8.0 * _s, HORIZONTAL_ALIGNMENT_RIGHT)
	for orb: Control in [life_orb, mana_orb]:
		orb.value_label.add_theme_constant_override("outline_size", maxi(roundi(6.0 * _s), 3))
		_write(orb.value_label, orb.position + orb.size / 2.0, 20.0, 150.0 * _s)
	level_label.add_theme_constant_override("outline_size", 0)
	_write(level_label, _rect_of(&"level").get_center(), 15.0, 132.0 * _s)
	_fit_level_up()


func _style_level_up() -> void:
	var plate := StoneArt.nine("plaque", _s * 0.8)
	for state in ["normal", "hover", "pressed", "disabled"]:
		level_up_button.add_theme_stylebox_override(state, plate)
	level_up_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var light := StyleBoxFlat.new()
	light.bg_color = Color8(20, 14, 8)
	light.shadow_color = Color(1.0, 0.75, 0.30, 0.42)
	light.shadow_size = roundi(16.0 * _s)
	light.set_corner_radius_all(roundi(4.0 * _s) + 1)      # without it the light's corners are cut
	_halo.add_theme_stylebox_override("panel", light)


## Over the third skill (owner, 2026-12-28), as wide as its words, but never into the demons' medallion.
func _fit_level_up() -> void:
	var middle := _rect_of(&"quick_3").get_center().x
	var most := 2.0 * (middle - (_foot.x + (MEDAL_X + 58.0) * _s))
	var font := level_up_button.get_theme_font("font")
	var px := maxi(roundi(17.0 * _s), LEAST)
	var width := func() -> float: return font.get_string_size(level_up_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 40.0 * _s
	while px > LEAST and width.call() > most:
		px -= 1
	level_up_button.add_theme_font_size_override("font_size", px)
	var wide := roundf(clampf(width.call(), 190.0 * _s, most) / 2.0) * 2.0
	level_up_button.custom_minimum_size = Vector2.ZERO
	_put(level_up_button, Rect2(Vector2(roundf(middle - wide / 2.0), roundf(_foot.y - (Places.TOP + 52.0) * _s)), Vector2(wide, roundf(40.0 * _s))))


# --- what the game tells -------------------------------------------------------------------------------------------------------

func apply_vitals(hp: int, max_hp: int, mana: int, max_mana: int) -> void:
	life_orb.set_values(hp, max_hp)
	mana_orb.set_values(mana, max_mana)
	_mana = mana
	_life = hp
	life_orb.tooltip_text = tr("Life %d / %d") % [hp, max_hp]
	mana_orb.tooltip_text = tr("Mana %d / %d") % [mana, max_mana]
	_refresh_skill_usable()

func apply_xp(level: int, xp: int, next_xp: int, stat_points: int) -> void:
	level_label.text = tr("Level %d") % level
	_write(level_label, _rect_of(&"level").get_center(), 15.0, 132.0 * _s)
	xp_line.set_ratio(XpLevels.ratio(level, xp, next_xp))
	var shown := XpLevels.shown_span(level, xp, next_xp)
	xp_line.tooltip_text = tr("Experience %d / %d") % [shown.x, shown.y]
	level_up_button.visible = stat_points > 0
	level_up_button.text = tr("+ Level up (%d)") % stat_points
	_fit_level_up()

func _smart(slot, tex: Texture2D, count: int, available: bool) -> void:
	slot.set_icon(tex)
	slot.set_count(count)
	slot.icon_rect.modulate = Color.WHITE if available else Color(0.7, 0.7, 0.7, 0.40)

func apply_quick(potions: Dictionary, portal: Dictionary) -> void:
	_potions = potions
	_portal = portal
	# healing potion (scroll art when the best heal is a healing scroll)
	var t := int(potions.get("hp_best_type", 0))
	var heal_tex: Texture2D = IconProvider.potion_icon(3) if t == 8 else IconProvider.potion_icon(0)
	var heal_count := int(potions.get("hp_count", 0))
	_smart(places[&"potion_life"], heal_tex, heal_count, heal_count > 0)
	places[&"potion_life"].tooltip_text = tr("Healing") + KeyMap.behind("potion_life")

	var mana_count := int(potions.get("mana_count", 0))
	_smart(places[&"potion_mana"], IconProvider.potion_icon(1), mana_count, mana_count > 0)
	places[&"potion_mana"].tooltip_text = tr("Mana") + KeyMap.behind("potion_mana")

	var rejuv_count := int(potions.get("rejuv_count", 0))
	_smart(places[&"potion_rejuv"], IconProvider.potion_icon(2), rejuv_count, rejuv_count > 0)
	places[&"potion_rejuv"].tooltip_text = tr("Rejuvenation") + KeyMap.behind("potion_rejuv")

	var portal_count := int(portal.get("scroll_count", 0)) + int(portal.get("charge_count", 0))
	var portal_ok: bool = (bool(portal.get("has_spell", false)) and bool(portal.get("can_cast_spell", false))) or portal_count > 0
	_smart(places[&"town_portal"], IconProvider.portal_icon(), portal_count, portal_ok)
	places[&"town_portal"].tooltip_text = tr("Town Portal") + KeyMap.behind("town_portal")

func apply_skills(active_spell: int, active_type: int, spells: Array) -> void:
	_skills = [active_spell, active_type, spells]
	for i in range(4):
		var sp: Dictionary = {}
		var found := false
		for candidate in spells:
			if candidate is Dictionary and str((candidate as Dictionary).get("hotkey", "")) == "F%d" % (i + 1):
				sp = candidate
				found = true
				break
		quick_spell_data[i] = sp if found else {}
		var slot: UiSlot = places[QUICK[i]]
		if found:
			slot.set_icon(IconProvider.spell_icon(bridge, int(sp.get("id", 0)), int(sp.get("type", 0))))
			slot.set_price(int(sp.get("mana_cost", 0)), int(sp.get("life_cost", 0)))
			slot.tooltip_text = str(sp.get("name", "")) + KeyMap.behind(QUICK[i])
		else:
			slot.set_icon(null)
			slot.set_price(0, 0)
			slot.tooltip_text = "%s\n%s%s" % [tr("Empty"), tr("Choose skill %d") % (i + 1), KeyMap.behind(QUICK[i])]
	_ready_spell = {}
	for candidate in spells:
		if candidate is Dictionary and int(candidate.get("id", -2)) == active_spell and int(candidate.get("type", -2)) == active_type:
			_ready_spell = candidate
	var right: UiSlot = places[&"right"]
	right.set_icon(IconProvider.spell_icon(bridge, active_spell, active_type) if not _ready_spell.is_empty() else null)
	right.set_price(int(_ready_spell.get("mana_cost", 0)), int(_ready_spell.get("life_cost", 0)))
	right.tooltip_text = "%s: %s\n%s%s" % [tr("Right mouse button"), str(_ready_spell.get("name", tr("Empty"))), tr("Click: choose another"), KeyMap.behind("speedbook")]
	_refresh_skill_usable()
	choosing_for(_choosing)

const NOBODY := -2
var _choosing := NOBODY
var _ready_spell := {}           # on the right mouse button

## The place the Speedbook is open for is lit: -1 the right button's, 0 to 3. A skill that is the readied spell always is.
func choosing_for(which: int) -> void:
	_choosing = which
	for i in 4:
		var sp: Dictionary = quick_spell_data[i]
		places[QUICK[i]].set_highlight(i == which or not sp.is_empty() and int(sp.get("id", -2)) == _skills[0] and int(sp.get("type", -2)) == _skills[1])
	places[&"right"].set_highlight(which == -1)

func right_is_empty() -> bool:
	return _ready_spell.is_empty()

func _refresh_skill_usable() -> void:
	for i in range(4):
		var sp: Dictionary = quick_spell_data[i]
		places[QUICK[i]].set_usable(_can_pay(sp))
	places[&"right"].set_usable(_can_pay(_ready_spell))

func _can_pay(spell: Dictionary) -> bool:
	return spell.is_empty() or _mana >= int(spell.get("mana_cost", 0)) and UiTheme.can_pay_life(_life, spell)

## What the left button strikes with: the weapon in his hand, {} for the bare fist. `info`: get_character_info().
func apply_hands(weapon: Dictionary, info: Dictionary) -> void:
	var slot: UiSlot = places[&"attack"]
	slot.set_icon(IconProvider.item_icon(bridge, weapon) if not weapon.is_empty() else StoneArt.picture("fist", 2.0))
	var tip: Array[String] = ["%s: %s" % [tr("Left mouse button"), tr("Attack")]]
	if not weapon.is_empty():
		tip.append(str(weapon.get("name", "")))
	if info.has("dmg_min"):
		tip.append("%s: %d - %d" % [tr("Damage"), int(info["dmg_min"]), int(info.get("dmg_max", 0))])
		tip.append("%s: %d%%" % [tr("To hit"), int(info.get("to_hit", 0))])
	slot.tooltip_text = "\n".join(tip)

## The buttons of the windows that are open are lit. `names`: of stone_places.gd.
func show_open(names: Array) -> void:
	for name_: StringName in BUTTONS:
		places[name_].set_highlight(name_ in names)

func apply_target(summary: Dictionary) -> void:
	enemy_bar.apply(summary)

func apply_durability(warnings: Array) -> void:
	durability.apply(warnings)

func apply_pact(pact: Dictionary) -> void:
	demons.apply(pact)
