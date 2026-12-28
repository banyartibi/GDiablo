extends "res://scripts/ui/touch/touch_page.gd"

## The spellbook: all that the hero can cast on the right, by kind; on the left the chosen one and the five places of the
## fight screen. A spell, then a place: bound.

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const Skill = preload("res://scripts/ui/touch/touch_skill.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")
const List = preload("res://scripts/ui/touch/touch_list.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const CELL := 9.0          # mm
const LEAST := 5.0         # where very many spells have to fit
const GAP := 1.0
const PLACE := 9.0
const PICTURE := 13.0
const SIDE := 1.25         # the words' room at both sides: the list keeps 2.5 mm at its right for its bar

var cells: Array[Button_] = []
var places: Array[Button_] = []
var chosen := []           # [id, type]
var lines: Array = []
var words := List.new()    # `lines`; the finger scrolls what is longer than its place

var _spells: Array = []


func setup(p_bridge: Object, p_hud: Node) -> void:
	super(p_bridge, p_hud)
	for i in Layout.SKILLS:
		var b := Button_.new()
		b.pressed.connect(_on_place.bind(i))
		places.append(b)
		add_child(b)
	words.plain = true
	words.centred = true
	words.row_mm = HEAD + 0.8
	words.visible = false
	add_child(words)
	hud.model.skills_changed.connect(_on_skills)


func _on_skills(active: int, type: int, spells: Array) -> void:
	_spells = spells
	if not chosen.is_empty() and _chosen_spell().is_empty():
		chosen = []
	while cells.size() < spells.size():
		var b := Button_.new()
		b.pressed.connect(_on_cell.bind(cells.size()))
		cells.append(b)
		add_child(b)
	for i in cells.size():
		cells[i].visible = i < spells.size()
		if i < spells.size():
			cells[i].picture = IconProvider.spell_icon(bridge, int(spells[i]["id"]), int(spells[i]["type"]))
	for i in places.size():
		var own := Skill.on_place(i, spells, [active, type])
		places[i].picture = IconProvider.spell_icon(bridge, int(own["id"]), int(own["type"])) if not own.is_empty() else null
		places[i].queue_redraw()
	if not layout.is_empty():
		_arrange()
	_show()


func _chosen_spell() -> Dictionary:
	for s: Dictionary in _spells:
		if not chosen.is_empty() and int(s["id"]) == chosen[0] and int(s["type"]) == chosen[1]:
			return s
	return {}


func _on_shown() -> void:
	super()
	if not visible:
		chosen = []
	_show()


func _on_cell(i: int) -> void:
	chosen = [int(_spells[i]["id"]), int(_spells[i]["type"])]
	_show()


func _on_place(slot: int) -> void:
	if not chosen.is_empty():
		bridge.bind_spell_hotkey(chosen[0], chosen[1], slot)


func _show() -> void:
	var before := lines
	lines = []
	if not chosen.is_empty():
		var info: Dictionary = bridge.get_spell_info(chosen[0], chosen[1])
		lines.append(str(info.get("type_text", "")))
		if int(info.get("life_cost", 0)) > 0:
			lines.append(tr("%d life") % int(info["life_cost"]))
		if int(info.get("mana", 0)) > 0:
			lines.append(tr("%d mana") % int(info["mana"]))
		for text in [str(info.get("detail", "")).replace(" - ", "-"), str(info.get("note", ""))]:
			lines.append_array(wrapped(text, TEXT, layout["left"].size.x - (3.0 + 2.0 * SIDE) * mm))
		if not bool(info.get("can_cast", true)):
			lines.append("Not here and now")
	words.visible = not lines.is_empty()
	words.set_rows(lines.map(func(l): return {"text": l}), lines != before)
	for i in mini(cells.size(), _spells.size()):
		cells[i].lit = not chosen.is_empty() and int(_spells[i]["id"]) == chosen[0] and int(_spells[i]["type"]) == chosen[1]
	for place in places:
		place.lit = not chosen.is_empty()
	queue_redraw()


func _arrange() -> void:
	var left: Rect2 = layout["left"].grow(-1.5 * mm)
	var gaps := GAP * mm * (places.size() - 1)
	var place := minf(PLACE * mm, (left.size.x - gaps) / places.size())
	var from := left.get_center().x - (place * places.size() + gaps) / 2.0
	for i in places.size():
		places[i].put(Rect2(from + i * (place + GAP * mm), left.end.y - place, place, place), mm)
	var top := left.position.y + (PICTURE + HEAD + 2.1) * mm
	words.put(Rect2(left.position.x + SIDE * mm, top, left.size.x, places[0].position.y - 4.6 * mm - top), mm)
	var right: Rect2 = layout["right"].grow_individual(-1.5 * mm, -1.5 * mm, -9.0 * mm, -1.5 * mm)      # clear of the cross
	var cell := CELL
	var columns := 1
	while true:
		columns = maxi(floori((right.size.x / mm + GAP) / (cell + GAP)), 1)
		if ceili(float(_spells.size()) / columns) * (cell + GAP) - GAP <= right.size.y / mm or cell <= LEAST:
			break
		cell -= 0.5
	for i in cells.size():
		cells[i].put(Rect2(right.position + Vector2(i % columns, i / columns) * (cell + GAP) * mm, Vector2.ONE * cell * mm), mm)


func _draw() -> void:
	if layout.is_empty():
		return
	var left: Rect2 = layout["left"].grow(-1.5 * mm)
	var middle := left.get_center().x
	var above := places[0].position.y - 3.0 * mm
	write("Skills", Vector2(middle, above), TEXT, Card.DIM, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	for i in places.size():
		if places[i].picture == null:
			write(str(i + 1), places[i].position + places[i].size / 2.0, 3.0, Card.DIM, 0.0, HORIZONTAL_ALIGNMENT_CENTER)
	var spell := _chosen_spell()
	if spell.is_empty():
		write("Tap a spell," if not _spells.is_empty() else "He knows no spells yet", Vector2(middle, left.position.y + 14.0 * mm), TEXT, Card.DIM, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if not _spells.is_empty():
			write("then one of the five places", Vector2(middle, left.position.y + 17.0 * mm), TEXT, Card.DIM, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	draw_fitted(IconProvider.spell_icon(bridge, chosen[0], chosen[1]), Rect2(middle - PICTURE * mm / 2.0, left.position.y + 0.5 * mm, PICTURE * mm, PICTURE * mm))
	var y := left.position.y + (PICTURE + 3.0) * mm
	write(str(spell["name"]), Vector2(middle, y), HEAD, UiTheme.GOLD_ACTIVE, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
