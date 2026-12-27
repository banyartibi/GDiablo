extends "res://scripts/ui/touch/touch_page.gd"

## The hero: who he is and his four attributes on the left, with a plus while he has points to give; the rest on the right.

const GameLanguage = preload("res://scripts/ui/game_language.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")
const CharacterPanel = preload("res://scripts/ui/panels/character_panel.gd")

const PLUS := 8.5          # mm
const TOP := 15.0          # name, class and level, experience
const ROW := 8.0           # of the right side, at most
const RESIST := {"Resist magic": Color("d9b0e8"), "Resist fire": Color("f0a070"), "Resist lightning": Color("9cc8f0")}

var head := ["", ""]
var experience := ""
var attributes := []       # [name, now, base where it differs]
var values := []           # [name, value]
var demons := []           # a Warlock's: [name, value], his own one's numbers and the life of those he has bound
var demon_words := ""      # where his own is, when it is not beside him
var plus: Array[Button_] = []

var _info := {}


func setup(p_bridge: Object, p_hud: Node) -> void:
	super(p_bridge, p_hud)
	topics = [&"character"]
	for i in 4:
		var b := Button_.new()
		b.glyph = "plus"
		b.visible = false
		b.pressed.connect(func(): bridge.add_attribute_point(i))
		plus.append(b)
		add_child(b)
	hud.model.character_changed.connect(_on_character)
	hud.model.demons_changed.connect(_on_demons)


func _on_demons(pact: Dictionary) -> void:
	demons = []
	demon_words = CharacterPanel.demon_words(pact) if not pact.is_empty() else ""
	if not pact.is_empty():
		var alive := bool(pact.get("demon_alive", false))
		demons.append([str(pact.get("demon_name", "")), "%d / %d" % [pact.get("demon_hp", 0), pact.get("demon_max_hp", 0)] if alive else "-"])
		if alive:
			demons.append_array([["Damage", "%d-%d" % [pact.get("demon_dmg_min", 0), pact.get("demon_dmg_max", 0)]],
				["To hit", "%d%%" % pact.get("demon_to_hit", 0)], ["Armor", str(pact.get("demon_armor", 0))]])
		demons.append(["Bound demons", "%d / %d" % [pact.get("bound_ones", []).size(), pact.get("limit", 0)]])
		for one in pact.get("bound_ones", []):
			demons.append([str(one["name"]), "%d / %d" % [one["hp"], one["max_hp"]]])
	queue_redraw()


func _on_character(info: Dictionary) -> void:
	_info = info
	if info.is_empty():
		return
	head = [str(info.get("name", "")), tr("Level %d %s") % [info.get("level", 1), GameLanguage.of_class(CharacterPanel.CLASS_NAMES.get(int(info.get("class", 0)), "Adventurer"))]]
	experience = "%s / %s" % [Card.number(int(info.get("exp", 0))), Card.number(int(info.get("next_exp", 0)))]
	attributes = []
	var points := int(info.get("stat_pts", 0))
	for i in 4:
		var key: String = CharacterPanel.STAT_KEYS[i]
		var base := int(info.get(key + "_base", 0))
		var now := int(info.get(key + "_now", 0))
		attributes.append([CharacterPanel.STAT_NAMES[i], str(now), str(base) if base != now else ""])
		plus[i].visible = points > 0
		plus[i].enabled = base < int(info.get(key + "_max", 0))
	values = [["Damage", "%d-%d" % [info.get("dmg_min", 0), info.get("dmg_max", 0)]], ["To hit", "%d%%" % info.get("to_hit", 0)], ["Armor", str(info.get("armor", 0))],
		["Life", "%d / %d" % [info.get("hp", 0), info.get("max_hp", 0)]], ["Mana", "%d / %d" % [info.get("mana", 0), info.get("max_mana", 0)]],
		["Resist magic", "%d%%" % info.get("res_magic", 0)], ["Resist fire", "%d%%" % info.get("res_fire", 0)], ["Resist lightning", "%d%%" % info.get("res_lightning", 0)]]
	queue_redraw()


func _row(i: int) -> Rect2:
	var left: Rect2 = layout["left"].grow(-1.5 * mm)
	var high := minf((left.size.y - (TOP + 5.0) * mm) / 4.0, 11.0 * mm)
	return Rect2(left.position + Vector2(0, TOP * mm + i * high), Vector2(left.size.x, high))


func _arrange() -> void:
	for i in 4:
		var row := _row(i)
		plus[i].put(Rect2(row.end.x - PLUS * mm, row.get_center().y - PLUS * mm / 2.0, PLUS * mm, PLUS * mm), mm)


func _draw() -> void:
	if layout.is_empty() or attributes.is_empty():
		return
	var left: Rect2 = layout["left"].grow(-1.5 * mm)
	write(head[0], Vector2(left.get_center().x, left.position.y + 2.5 * mm), 3.2, UiTheme.GOLD_ACTIVE, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	write(head[1], Vector2(left.get_center().x, left.position.y + 6.6 * mm), TEXT, UiTheme.TEXT, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var xp := Rect2(left.position + Vector2(0, 9.2 * mm), Vector2(left.size.x, 3.2 * mm))
	frame(xp)
	var part := clampf(float(_info.get("exp", 0)) / maxf(float(_info.get("next_exp", 1)), 1.0), 0.0, 1.0)
	draw_rect(Rect2(xp.position + Vector2.ONE * 0.2 * mm, Vector2((xp.size.x - 0.4 * mm) * part, xp.size.y - 0.4 * mm)), Color(UiTheme.XP_FILL, 0.35))
	write(experience, xp.get_center(), 1.8, UiTheme.TEXT, xp.size.x - 2.0 * mm, HORIZONTAL_ALIGNMENT_CENTER)
	var points := int(_info.get("stat_pts", 0))
	for i in 4:
		var row := _row(i)
		var y := row.get_center().y
		var key: String = CharacterPanel.STAT_KEYS[i]
		var colour: Color = CharacterPanel._color_stat_label(int(_info.get(key + "_now", 0)), int(_info.get(key + "_base", 0)), int(_info.get(key + "_max", 0)))
		var end := row.end.x - (PLUS + 1.5) * mm
		write(attributes[i][0], Vector2(row.position.x, y), TEXT, UiTheme.TEXT, row.size.x * 0.42)
		if attributes[i][2] != "":
			write("(%s)" % attributes[i][2], Vector2(end, y), 1.7, Card.DIM, 0.0, HORIZONTAL_ALIGNMENT_RIGHT)
			end -= 6.2 * mm
		write(attributes[i][1], Vector2(end, y), 3.0, colour, 0.0, HORIZONTAL_ALIGNMENT_RIGHT)
	if points > 0:
		write(tr("%d points to give") % points if points > 1 else "One point to give", Vector2(left.get_center().x, left.end.y - 1.8 * mm), TEXT, UiTheme.GOLD_ACTIVE, left.size.x, HORIZONTAL_ALIGNMENT_CENTER)

	var right: Rect2 = layout["right"].grow_individual(-3.0 * mm, -1.5 * mm, -10.0 * mm, -1.5 * mm)       # clear of the cross
	var words := 1.0 if demon_words != "" else 0.0
	var rows := values + demons
	var high := minf(right.size.y / (rows.size() + words), ROW * mm)
	if words > 0.0:
		write(demon_words, Vector2(right.position.x, right.position.y + (rows.size() + 0.5) * high), 1.8, Card.DIM, right.size.x)
	for i in rows.size():
		var y := right.position.y + (i + 0.5) * high
		var its := i >= values.size()      # his demon's, in its colour: the name, and its numbers a step in
		var in_ := 3.0 * mm if its and i > values.size() and i < values.size() + 4 and demons.size() >= 4 else 0.0
		if i > 0:
			draw_line(Vector2(right.position.x, y - high / 2.0), Vector2(right.end.x, y - high / 2.0), Color(UiTheme.GOLD, 0.18), 1.0)
		write(rows[i][0], Vector2(right.position.x + in_, y), 2.3, UiTheme.OWN_DEMON if its and in_ == 0.0 else RESIST.get(rows[i][0], UiTheme.TEXT), right.size.x * 0.6 - in_)
		write(rows[i][1], Vector2(right.end.x, y), 2.6, UiTheme.COUNT_TEXT, right.size.x * 0.4, HORIZONTAL_ALIGNMENT_RIGHT)
