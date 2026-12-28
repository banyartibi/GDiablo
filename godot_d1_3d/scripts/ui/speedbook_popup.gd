extends PanelContainer
# R-5 new HUD: the speedbook popup — the spell picker that opens above the left slot block.
# Up to MAX spell slots in a COLS-wide grid; hover tracks which spell 1-4 would bind,
# a click selects the spell and closes. All nodes are built once in _init().

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const UiSlot = preload("res://scripts/ui/components/ui_slot.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")
const MAX := 48
const COLS := 8

var bridge = null

var slots: Array = []        # MAX UiSlots
var spell_data: Array = []   # MAX Dictionaries
var hovered_index := -1

func _init() -> void:
	add_theme_stylebox_override("panel", UiTheme.panel_style())
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	visible = false

	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.focus_mode = Control.FOCUS_NONE
	add_child(grid)

	for i in MAX:
		var slot: UiSlot = UiSlot.new()
		slot.custom_minimum_size = Vector2(44, 44)
		slot.focus_mode = Control.FOCUS_NONE
		slot.visible = false
		slot.pressed.connect(_on_pressed.bind(i))
		slot.hovered.connect(_on_hovered.bind(i))
		grid.add_child(slot)
		slots.append(slot)
		spell_data.append({})

func set_spells(spells: Array, active_spell: int, active_type: int) -> void:
	for i in MAX:
		var sp: Dictionary = spells[i] if i < spells.size() and spells[i] is Dictionary else {}
		spell_data[i] = sp
		var slot: UiSlot = slots[i]
		var show := not sp.is_empty()
		slot.visible = show
		if show:
			var spell_id: int = int(sp.get("id", 0))
			var spell_type: int = int(sp.get("type", 0))
			slot.set_icon(IconProvider.spell_icon(bridge, spell_id, spell_type))
			var hotkey: String = str(sp.get("hotkey", "")).replace("F", "")
			slot.set_key_label(hotkey)
			var mana_cost: int = int(sp.get("mana_cost", 0))
			var life_cost := int(sp.get("life_cost", 0))
			slot.set_price(mana_cost, life_cost)
			slot.set_highlight(spell_id == active_spell and spell_type == active_type)
			var info := _info(spell_id, spell_type)
			var does := _lines(str(info.get("detail", "")))       # a skill's text; the damage of a spell, or what it does
			var tip: Array[String] = [str(sp.get("name", ""))]
			if spell_type != 0 or does == "":
				tip.append("%s: %d" % [tr("Life") if life_cost > 0 else tr("Mana"), maxi(life_cost, mana_cost)])
			tip.append(does)
			if spell_type != 0:
				tip.append(_lines(str(info.get("note", ""))))     # a Warlock's own: what comes back to him
			slot.tooltip_text = "\n".join(tip.filter(func(t): return t != ""))
	if hovered_index >= 0 and not (slots[hovered_index] as UiSlot).visible:
		hovered_index = -1
	reset_size()

func _info(spell_id: int, spell_type: int) -> Dictionary:
	return bridge.get_spell_info(spell_id, spell_type) if bridge != null and bridge.has_method("get_spell_info") else {}

## In lines of at most 60 letters.
func _lines(text: String) -> String:
	var out: Array[String] = []
	for word in text.split(" ", false):
		if out.is_empty() or out[-1].length() + 1 + word.length() > 60:
			out.append(word)
		else:
			out[-1] += " " + word
	return "\n".join(out)

func visible_slot_count() -> int:
	var n := 0
	for s in slots:
		if (s as Control).visible:
			n += 1
	return n

func hovered_spell() -> Dictionary:
	if hovered_index < 0 or hovered_index >= spell_data.size():
		return {}
	var sp: Dictionary = spell_data[hovered_index]
	return sp

func _on_hovered(inside: bool, i: int) -> void:
	if inside:
		hovered_index = i
	elif hovered_index == i:
		hovered_index = -1

func _on_pressed(button: int, i: int) -> void:
	var sp: Dictionary = spell_data[i]
	if sp.is_empty():
		return
	if bridge != null and bridge.has_method("select_spell"):
		bridge.select_spell(int(sp.get("id", 0)), int(sp.get("type", 0)))
	close()

func open_at(anchor: Vector2) -> void:
	visible = true
	reset_size()
	position = Vector2(anchor.x, anchor.y - size.y - 8.0)

func close() -> void:
	visible = false
	hovered_index = -1