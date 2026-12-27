extends Control
# R-5 new HUD: the frameless bottom HUD bar. Built once in _init(); the apply_*
# setters only swap properties in place, never add or free nodes. layout_for()
# works without being in the tree (the tests call it directly).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const UiOrb = preload("res://scripts/ui/components/ui_orb.gd")
const UiLine = preload("res://scripts/ui/components/ui_line.gd")
const UiEnemyBar = preload("res://scripts/ui/components/ui_enemy_bar.gd")
const UiDurability = preload("res://scripts/ui/components/ui_durability.gd")

const LEFT_KEYS := ["1", "2", "3", "4", "Q", "W", "E", "T"]

signal left_slot_pressed(idx: int, button: int)
signal belt_slot_pressed(idx: int, button: int, shift: bool)
signal level_up_pressed

var bridge = null

var life_orb: Control
var mana_orb: Control
var left_slots: Array = []
var right_slots: Array = []
var xp_line: Control
var level_label: Label
var level_up_button: Button
var enemy_bar: Control
var durability: Control

var quick_spell_data: Array = [{}, {}, {}, {}]

var _mana := 0
var _life := 0
var _slot := 48.0
var _gap := 6.0
var _left_origin := Vector2.ZERO
var _right_origin := Vector2.ZERO

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = UiTheme.make_theme()

	life_orb = UiOrb.new()
	life_orb.kind = "life"
	life_orb.mouse_filter = Control.MOUSE_FILTER_PASS
	life_orb.focus_mode = Control.FOCUS_NONE
	add_child(life_orb)

	mana_orb = UiOrb.new()
	mana_orb.kind = "mana"
	mana_orb.mouse_filter = Control.MOUSE_FILTER_PASS
	mana_orb.focus_mode = Control.FOCUS_NONE
	add_child(mana_orb)

	for i in range(8):
		var slot := UiSlot.new()
		slot.set_key_label(LEFT_KEYS[i])
		slot.pressed.connect(_on_left.bind(i))
		left_slots.append(slot)
		add_child(slot)
	for i in range(8):
		var slot := UiSlot.new()
		slot.set_key_label("F%d" % (i + 1))
		slot.pressed.connect(_on_belt.bind(i))
		right_slots.append(slot)
		add_child(slot)

	xp_line = UiLine.new()
	add_child(xp_line)

	level_label = Label.new()
	level_label.add_theme_font_override("font", UiTheme.font())
	level_label.add_theme_font_size_override("font_size", 12)
	level_label.add_theme_color_override("font_color", UiTheme.TEXT)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_label.focus_mode = Control.FOCUS_NONE
	add_child(level_label)

	level_up_button = Button.new()
	level_up_button.text = "+ Level up"
	level_up_button.visible = false
	level_up_button.focus_mode = Control.FOCUS_NONE
	level_up_button.mouse_filter = Control.MOUSE_FILTER_STOP
	level_up_button.pressed.connect(_on_level_up)
	add_child(level_up_button)

	enemy_bar = UiEnemyBar.new()
	add_child(enemy_bar)

	durability = UiDurability.new()
	add_child(durability)

	resized.connect(func(): layout_for(size))
	layout_for(Vector2(1920, 1080))

func _on_left(button: int, idx: int) -> void:
	left_slot_pressed.emit(idx, button)

func _on_belt(button: int, idx: int) -> void:
	belt_slot_pressed.emit(idx, button, Input.is_key_pressed(KEY_SHIFT))

func _on_level_up() -> void:
	level_up_pressed.emit()

const HUD_SCALE := 0.7

func layout_for(screen: Vector2) -> void:
	var m: float = roundf(screen.y * 0.015)
	var xp_h := 3.0
	_gap = maxf(4.0, round(screen.y * 0.006))
	# Owner 2026-12-09: the slots and the orbs were "a bit big"; both are drawn 30% smaller (HUD_SCALE).
	_slot = floor(minf((screen.x * 0.17 - 3.0 * _gap) / 4.0, screen.y * 0.065) * HUD_SCALE)
	var block_w := 4.0 * _slot + 3.0 * _gap
	var block_h := 2.0 * _slot + _gap
	var bottom: float = screen.y - xp_h - roundf(screen.y * 0.02)
	_left_origin = Vector2(round(screen.x * 0.21), bottom - block_h)
	_right_origin = Vector2(round(screen.x * 0.79 - block_w), bottom - block_h)
	for i in range(8):
		var r := i / 4
		var c := i % 4
		# left block: 0..3 row 0, 4..7 row 1; right block the same
		left_slots[i].position = _left_origin + Vector2(c * (_slot + _gap), r * (_slot + _gap))
		left_slots[i].size = Vector2(_slot, _slot)
		right_slots[i].position = _right_origin + Vector2(c * (_slot + _gap), r * (_slot + _gap))
		right_slots[i].size = Vector2(_slot, _slot)

	var d: float = floorf(minf(screen.x * 0.09, screen.y * 0.16) * HUD_SCALE)
	var orb_y: float = screen.y - xp_h - m - 22.0 - d
	life_orb.position = Vector2(m, orb_y)
	life_orb.size = Vector2(d, d)
	mana_orb.position = Vector2(screen.x - m - d, orb_y)
	mana_orb.size = Vector2(d, d)

	xp_line.position = Vector2(0, screen.y - xp_h)
	xp_line.size = Vector2(screen.x, xp_h)

	level_label.size = Vector2(200, 18)
	level_label.position = Vector2(screen.x / 2.0 - 100.0, screen.y - xp_h - 18.0)

	level_up_button.size = Vector2(block_w, 28)
	level_up_button.position = Vector2(_left_origin.x, _left_origin.y - 36.0)

	enemy_bar.size = Vector2(round(screen.x * 0.30), 60)
	enemy_bar.position = Vector2(round(screen.x * 0.35), m)

	durability.position = Vector2(_right_origin.x, _right_origin.y - 40.0)
	durability.size = Vector2(block_w, 32)

## The highest point of the bar's lower part: orbs, slot blocks, level-up button and durability warnings.
func hud_top() -> float:
	return minf(minf(life_orb.position.y, _left_origin.y), minf(level_up_button.position.y, durability.position.y))

func left_block_rect() -> Rect2:
	return Rect2(_left_origin, Vector2(4.0 * _slot + 3.0 * _gap, 2.0 * _slot + _gap))

func right_block_rect() -> Rect2:
	return Rect2(_right_origin, Vector2(4.0 * _slot + 3.0 * _gap, 2.0 * _slot + _gap))

func apply_vitals(hp: int, max_hp: int, mana: int, max_mana: int) -> void:
	life_orb.set_values(hp, max_hp)
	mana_orb.set_values(mana, max_mana)
	_mana = mana
	_life = hp
	life_orb.tooltip_text = "Life %d / %d" % [hp, max_hp]
	mana_orb.tooltip_text = "Mana %d / %d" % [mana, max_mana]
	_refresh_skill_usable()

func apply_xp(level: int, xp: int, next_xp: int, stat_points: int) -> void:
	level_label.text = "Level %d" % level
	xp_line.set_ratio(float(xp) / float(next_xp) if next_xp > 0 else 0.0)
	xp_line.tooltip_text = "Experience %d / %d" % [xp, next_xp]
	level_up_button.visible = stat_points > 0
	level_up_button.text = "+ Level up (%d)" % stat_points

func apply_belt(items: Array) -> void:
	for i in range(8):
		var item: Dictionary = items[i] if i < items.size() and items[i] is Dictionary else {}
		var slot = right_slots[i]
		var tex: Texture2D = IconProvider.belt_icon(bridge, item, i) if not item.is_empty() else null
		slot.set_icon(tex)
		var cnt := int(item.get("count", 0))
		slot.set_count(cnt if cnt > 1 else 0)
		slot.set_usable(bool(item.get("can_use", true)))
		if tex != null:
			slot.tooltip_text = "%s\n%s\n[F%d] Hotkey" % [str(item.get("name", "")), _belt_action(item), i + 1]
		else:
			slot.tooltip_text = "Belt %d  [F%d]" % [i + 1, i + 1]

# What clicking the belt item does (as the old HUD's tooltip said).
static func _belt_action(item: Dictionary) -> String:
	var type := int(item.get("type", 0))
	var name_l := str(item.get("name", "")).to_lower()
	if type == 8:
		return "[LMB] Read Scroll\n[RMB] Read Scroll"
	if type == 9:
		return "[LMB] Apply Oil\n[RMB] Apply Oil"
	if type == 10 or "rune" in name_l:
		return "[LMB] Inscribe Rune\n[RMB] Inscribe Rune"
	return "[LMB] Drink / Move\n[RMB] Drink"

func _smart(slot, tex: Texture2D, count: int, available: bool) -> void:
	slot.set_icon(tex)
	slot.set_count(count)
	slot.modulate = Color(1, 1, 1, 1) if available else Color(1, 1, 1, 0.45)

func apply_quick(potions: Dictionary, portal: Dictionary) -> void:
	# Q: healing potion (scroll art when the best heal is a healing scroll)
	var t := int(potions.get("hp_best_type", 0))
	var heal_tex: Texture2D = IconProvider.potion_icon(3) if t == 8 else IconProvider.potion_icon(0)
	var heal_count := int(potions.get("hp_count", 0))
	_smart(left_slots[4], heal_tex, heal_count, heal_count > 0)
	left_slots[4].tooltip_text = "Healing [Q]"

	var mana_count := int(potions.get("mana_count", 0))
	_smart(left_slots[5], IconProvider.potion_icon(1), mana_count, mana_count > 0)
	left_slots[5].tooltip_text = "Mana [W]"

	var rejuv_count := int(potions.get("rejuv_count", 0))
	_smart(left_slots[6], IconProvider.potion_icon(2), rejuv_count, rejuv_count > 0)
	left_slots[6].tooltip_text = "Rejuvenation [E]"

	var portal_count := int(portal.get("scroll_count", 0)) + int(portal.get("charge_count", 0))
	var portal_ok: bool = (bool(portal.get("has_spell", false)) and bool(portal.get("can_cast_spell", false))) or portal_count > 0
	_smart(left_slots[7], IconProvider.portal_icon(), portal_count, portal_ok)
	left_slots[7].tooltip_text = "Town Portal [T]"

func apply_skills(active_spell: int, active_type: int, spells: Array) -> void:
	for i in range(4):
		var sp: Dictionary = {}
		var found := false
		for candidate in spells:
			if candidate is Dictionary and str((candidate as Dictionary).get("hotkey", "")) == "F%d" % (i + 1):
				sp = candidate
				found = true
				break
		quick_spell_data[i] = sp if found else {}
		var slot = left_slots[i]
		if found:
			slot.set_icon(IconProvider.spell_icon(bridge, int(sp.get("id", 0)), int(sp.get("type", 0))))
			slot.set_price(int(sp.get("mana_cost", 0)), int(sp.get("life_cost", 0)))
			slot.set_highlight(int(sp.get("id", -2)) == active_spell and int(sp.get("type", -2)) == active_type)
			slot.tooltip_text = "%s  [%d]" % [str(sp.get("name", "")), i + 1]
		else:
			slot.set_icon(null)
			slot.set_price(0, 0)
			slot.set_highlight(false)
			slot.tooltip_text = "Empty: press S to bind  [%d]" % (i + 1)
	_refresh_skill_usable()

func _refresh_skill_usable() -> void:
	for i in range(4):
		var sp: Dictionary = quick_spell_data[i]
		left_slots[i].set_usable(sp.is_empty() or (_mana >= int(sp.get("mana_cost", 0)) and UiTheme.can_pay_life(_life, sp)))

func apply_target(summary: Dictionary) -> void:
	enemy_bar.apply(summary)

func apply_durability(warnings: Array) -> void:
	durability.apply(warnings)