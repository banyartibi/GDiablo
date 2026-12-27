extends "res://scripts/ui/components/ui_side_panel.gd"
# R-5 new HUD: the character side panel — name/class header, the four attributes with "+" allocation
# buttons, combat/resist/vital labels, XP and gold. Data arrives from HudModel (character_changed ->
# apply()); "+" is a queued bridge action (add_attribute_point) and apply() never reads the bridge.
# All nodes are built once in _init(); apply() only swaps properties.

const GameLanguage = preload("res://scripts/ui/game_language.gd")

const CLASS_NAMES := {0: "Warrior", 1: "Rogue", 2: "Sorcerer", 3: "Monk", 4: "Bard", 5: "Barbarian", 6: "Warlock"}
const STAT_NAMES := ["Strength", "Magic", "Dexterity", "Vitality"]
const STAT_KEYS := ["str", "mag", "dex", "vit"]

var model = null
var bridge = null

var name_label: Label
var class_label: Label
var gold_label: Label
var xp_label: Label
var points_label: Label
var stat_labels: Array = []      # 4 Labels
var plus_buttons: Array = []     # 4 Buttons
var damage_label: Label
var to_hit_label: Label
var armor_label: Label
var res_magic_label: Label
var res_fire_label: Label
var res_lightning_label: Label
var life_label: Label
var mana_label: Label

# A Warlock's demon and those he has bound (plan item 116); hidden for the others.
var demon_box: VBoxContainer
var demon_name: Label
var demon_state: Label
var demon_numbers: GridContainer
var demon_labels := {}           # life, damage, to_hit, armor -> Label
var bound_grid: GridContainer

var apply_count := 0

func _init() -> void:
	super()   # builds the side panel frame (title row, content box) first
	title = "Character"
	custom_minimum_size = Vector2(360, 0)

	name_label = _make_label(20)
	name_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	content.add_child(name_label)

	class_label = _make_label(14)
	content.add_child(class_label)

	var stats := GridContainer.new()
	stats.columns = 3
	stats.add_theme_constant_override("h_separation", 10)
	stats.add_theme_constant_override("v_separation", 4)
	stats.focus_mode = Control.FOCUS_NONE
	content.add_child(stats)
	for i in 4:
		var name_lbl := _make_label(13)
		name_lbl.text = STAT_NAMES[i]
		stats.add_child(name_lbl)
		var value_lbl := _make_label(13)
		value_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_lbl.custom_minimum_size = Vector2(90, 0)
		stats.add_child(value_lbl)
		stat_labels.append(value_lbl)
		var plus := Button.new()
		plus.text = "+"
		plus.custom_minimum_size = Vector2(26, 26)
		plus.visible = false
		plus.focus_mode = Control.FOCUS_NONE
		plus.pressed.connect(_on_plus.bind(i))
		# a fixed-size holder keeps the grid's third column when the button is hidden (a hidden grid child
		# would shift every later cell)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(26, 26)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.focus_mode = Control.FOCUS_NONE
		holder.add_child(plus)
		stats.add_child(holder)
		plus_buttons.append(plus)

	points_label = _make_label(13)
	points_label.visible = false
	points_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.2))
	content.add_child(points_label)

	var separator := ColorRect.new()
	separator.color = UiTheme.GOLD
	separator.custom_minimum_size = Vector2(0, 1)
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	separator.focus_mode = Control.FOCUS_NONE
	content.add_child(separator)

	var info := GridContainer.new()
	info.columns = 2
	info.add_theme_constant_override("h_separation", 10)
	info.add_theme_constant_override("v_separation", 4)
	info.focus_mode = Control.FOCUS_NONE
	content.add_child(info)
	damage_label = _add_pair(info, "Damage")
	to_hit_label = _add_pair(info, "To hit")
	armor_label = _add_pair(info, "Armor")
	life_label = _add_pair(info, "Life")
	mana_label = _add_pair(info, "Mana")
	res_magic_label = _add_pair(info, "Resist magic")
	res_fire_label = _add_pair(info, "Resist fire")
	res_lightning_label = _add_pair(info, "Resist lightning")

	xp_label = _make_label(13)
	xp_label.add_theme_color_override("font_color", UiTheme.COUNT_TEXT)
	content.add_child(xp_label)

	gold_label = _make_label(13)
	gold_label.add_theme_color_override("font_color", UiTheme.COUNT_TEXT)
	content.add_child(gold_label)

	_build_demons()
	visibility_changed.connect(_on_visibility_changed)

func _build_demons() -> void:
	demon_box = VBoxContainer.new()
	demon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	demon_box.add_theme_constant_override("separation", 4)
	demon_box.visible = false
	content.add_child(demon_box)
	var line := ColorRect.new()
	line.color = UiTheme.GOLD
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	demon_box.add_child(line)
	demon_name = _make_label(16)
	demon_name.add_theme_color_override("font_color", UiTheme.OWN_DEMON)
	demon_box.add_child(demon_name)
	demon_state = _make_label(12)
	demon_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	demon_box.add_child(demon_state)
	demon_numbers = _demon_grid(4)
	for pair in [["life", "Life"], ["damage", "Damage"], ["armor", "Armor"], ["to_hit", "To hit"]]:
		demon_labels[pair[0]] = _add_pair(demon_numbers, pair[1])
	bound_grid = _demon_grid(2)
	for n in 5:                    # how many are bound, three of them, the life they hold: made here, so that they grow with the panel
		_add_pair(bound_grid, "")

func _demon_grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 4)
	demon_box.add_child(grid)
	return grid

func apply_demons(pact: Dictionary) -> void:
	demon_box.visible = not pact.is_empty()
	if pact.is_empty():
		return
	var alive := bool(pact.get("demon_alive", false))
	demon_name.text = str(pact.get("demon_name", ""))
	demon_state.text = demon_words(pact)
	demon_state.visible = demon_state.text != ""
	demon_numbers.visible = alive
	demon_labels["life"].text = "%d / %d" % [pact.get("demon_hp", 0), pact.get("demon_max_hp", 0)]
	demon_labels["damage"].text = "%d - %d" % [pact.get("demon_dmg_min", 0), pact.get("demon_dmg_max", 0)]
	demon_labels["to_hit"].text = "%d%%" % pact.get("demon_to_hit", 0)
	demon_labels["armor"].text = str(pact.get("demon_armor", 0))
	var rows := [[tr("Bound demons"), "%d / %d" % [pact.get("bound_ones", []).size(), pact.get("limit", 0)]]]
	for one in pact.get("bound_ones", []):
		rows.append([str(one["name"]), "%d / %d" % [one["hp"], one["max_hp"]]])
	if int(pact.get("held_life", 0)) > 0:
		rows.append([tr("Life they hold"), str(pact["held_life"])])
	for i in bound_grid.get_child_count():
		var label: Label = bound_grid.get_child(i)
		label.visible = i < rows.size() * 2
		if label.visible:
			label.text = rows[i / 2][i % 2]

## Where it is, when it is not beside him; the phone's sheet says the same.
static func demon_words(pact: Dictionary) -> String:
	if not pact.get("demon_alive", false):
		return GameLanguage.say("It is dead. Bind on empty ground calls it back.")
	if int(pact.get("demon_id", -1)) < 0:
		return GameLanguage.say("It waits for you outside of Town.")
	return ""

func _make_label(size: int) -> Label:
	var lbl := Label.new()
	lbl.add_theme_font_override("font", UiTheme.font())
	lbl.add_theme_font_size_override("font_size", size)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.focus_mode = Control.FOCUS_NONE
	return lbl

func _add_pair(parent: Container, caption: String) -> Label:
	var key := _make_label(13)
	key.text = caption
	parent.add_child(key)
	var value := _make_label(13)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(value)
	return value

func bind(m, b) -> void:
	model = m
	bridge = b
	model.character_changed.connect(apply)
	model.demons_changed.connect(apply_demons)
	model.want(&"character", visible)

func _on_visibility_changed() -> void:
	if model != null:
		model.want(&"character", visible)

func apply(info: Dictionary) -> void:
	apply_count += 1
	if info.is_empty():
		return

	var level: int = int(info.get("level", 1))
	var class_id: int = int(info.get("class", 0))
	var gold: int = int(info.get("gold", 0))
	var exp: int = int(info.get("exp", 0))
	var next_exp: int = int(info.get("next_exp", 0))
	var pts: int = int(info.get("stat_pts", 0))

	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.text = str(info.get("name", "Hero"))
	class_label.text = tr("Level %d %s") % [level, GameLanguage.of_class(CLASS_NAMES.get(class_id, "Adventurer"))]
	gold_label.text = tr("Gold") + ": " + _fmt(gold)
	xp_label.text = tr("XP") + ": %s / %s" % [_fmt(exp), _fmt(next_exp)]

	points_label.visible = pts > 0
	points_label.text = tr("Points to spend: %d") % pts

	for i in 4:
		var k: String = STAT_KEYS[i]
		var base: int = int(info.get(k + "_base", 0))
		var now: int = int(info.get(k + "_now", 0))
		var max: int = int(info.get(k + "_max", 0))
		var lbl: Label = stat_labels[i]
		lbl.text = "%d (%d)" % [now, base]
		lbl.add_theme_color_override("font_color", _color_stat_label(now, base, max))
		plus_buttons[i].visible = pts > 0 and base < max

	var dmg_min: int = int(info.get("dmg_min", 0))
	var dmg_max: int = int(info.get("dmg_max", 0))
	damage_label.text = "%d - %d" % [dmg_min, dmg_max]

	var to_hit: int = int(info.get("to_hit", 0))
	to_hit_label.text = "%d%%" % to_hit

	var armor: int = int(info.get("armor", 0))
	armor_label.text = "%d" % armor

	var res_magic: int = int(info.get("res_magic", 0))
	var res_fire: int = int(info.get("res_fire", 0))
	var res_lightning: int = int(info.get("res_lightning", 0))
	res_magic_label.text = "%d%%" % res_magic
	res_fire_label.text = "%d%%" % res_fire
	res_lightning_label.text = "%d%%" % res_lightning

	var hp: int = int(info.get("hp", info.get("life_now", 0)))
	var max_hp: int = int(info.get("max_hp", info.get("life_max", 0)))
	var mana: int = int(info.get("mana", info.get("mana_now", 0)))
	var max_mana: int = int(info.get("max_mana", info.get("mana_max", 0)))
	life_label.text = "%d / %d" % [hp, max_hp]
	mana_label.text = "%d / %d" % [mana, max_mana]

func _on_plus(i: int) -> void:
	# No refresh here: the model's character hash changes and calls apply().
	if bridge != null and bridge.has_method("add_attribute_point"):
		bridge.add_attribute_point(i)

## Ported from the old d1de_character_panel.gd _color_stat_label: gold at the stat maximum,
## blue above base (items/buffs), red below (curses), plain parchment otherwise.
static func _color_stat_label(now_val: int, base_val: int, max_val: int) -> Color:
	if base_val >= max_val and max_val > 0:
		return Color(1.0, 0.88, 0.35, 1.0)
	if now_val > base_val:
		return Color(0.4, 0.75, 1.0, 1.0)
	if now_val < base_val:
		return Color(1.0, 0.35, 0.35, 1.0)
	return Color(0.92, 0.90, 0.85, 1.0)

## Thousands separators, keeps the minus sign: -1234 -> "-1,234".
static func _fmt(n: int) -> String:
	var s := str(n)
	var out := ""
	var digits := 0
	for i in range(s.length() - 1, -1, -1):
		var ch := s[i]
		if ch >= "0" and ch <= "9":
			digits += 1
		out = ch + out
		if digits > 0 and digits % 3 == 0 and i > 0:
			out = "," + out
	return out