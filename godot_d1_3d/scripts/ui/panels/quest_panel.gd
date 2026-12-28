extends "res://scripts/ui/components/ui_side_panel.gd"

# R-5 quest log (left panel 2; spec 2026-12-06-r5-remake-hud-design.md). Rows are built once and updated in place
# from HudModel.quests_changed (keyed by the bridge's quest hash); a click asks the engine to replay the quest's
# narration (select_quest). Lore texts ported from the old d1de_quest_log.gd.

const WIDTH := 360.0 + 2.0 * (EDGE + FIELD_ROOM)
const ROWS := 24

const QUEST_LORE: Dictionary = {
	0: {"desc": "Find the Magic Rock fallen from the heavens on Dungeon Level 5.", "depth": "Cathedral"},
	1: {"desc": "Deliver the Black Mushroom from Level 9 to Adria the Witch.", "depth": "Caves"},
	2: {"desc": "Confront the deceitful goatman Gharbad on Dungeon Level 4.", "depth": "Cathedral"},
	3: {"desc": "Confront the deranged sorcerer Zhar on Dungeon Level 8.", "depth": "Catacombs"},
	4: {"desc": "Find the Golden Elixir to restore the noble captain Lachdanan.", "depth": "Hell"},
	5: {"desc": "Venture into the heart of Hell on Level 16 and destroy the Lord of Terror.", "depth": "Hell / Sanctum"},
	6: {"desc": "Slay the demonic Butcher lurking in his slaughterhouse on Level 2.", "depth": "Cathedral"},
	7: {"desc": "Recover the stolen tavern sign for Ogden on Dungeon Level 4.", "depth": "Cathedral"},
	8: {"desc": "Navigate the labyrinthine Halls of the Blind on Level 7.", "depth": "Catacombs"},
	9: {"desc": "Retrieve the legendary Armor of Arkaine's Valor on Level 5.", "depth": "Catacombs"},
	10: {"desc": "Recover the lost Anvil of Fury for Griswold on Level 10.", "depth": "Caves"},
	11: {"desc": "Defeat the bloodthirsty Warlord of Blood on Dungeon Level 13.", "depth": "Hell"},
	12: {"desc": "Descend into the Royal Crypt on Level 3 and banish the Skeleton King.", "depth": "King's Tomb"},
	13: {"desc": "Cleanse the tainted underground water cavern to save Tristram.", "depth": "Water Cavern"},
	14: {"desc": "Uncover the mythical Chamber of Bone on Dungeon Level 6.", "depth": "Catacombs"},
	15: {"desc": "Confront the treacherous Archbishop Lazarus in the Unholy Altar.", "depth": "Unholy Altar"},
}

var model = null
var bridge = null
var rows: Array = []      # Button per quest
var titles: Array = []
var statuses: Array = []
var subs: Array = []
var descs: Array = []
var quest_ids: Array = []
var empty_label: Label
var apply_count := 0

func _init() -> void:
	super()
	title = "Quest Log"
	custom_minimum_size = Vector2(WIDTH, 0)
	empty_label = _label("No active quests yet.", 13, UiTheme.KEY_TEXT)
	content.add_child(empty_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	for i in ROWS:
		var row := Button.new()
		row.flat = true
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_stylebox_override("normal", UiTheme.slot_style(false))
		row.add_theme_stylebox_override("hover", UiTheme.slot_style(true))
		row.add_theme_stylebox_override("pressed", UiTheme.slot_style(true))
		row.visible = false
		row.pressed.connect(_on_row.bind(i))
		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 8)
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 2)
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := _label("", 14, UiTheme.GOLD_ACTIVE)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var st := _label("", 11, UiTheme.KEY_TEXT)
		head.add_child(t)
		head.add_child(st)
		var sub := _label("", 11, UiTheme.KEY_TEXT)
		var d := _label("", 11, UiTheme.TEXT)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(head)
		box.add_child(sub)
		box.add_child(d)
		margin.add_child(box)
		row.add_child(margin)
		# A Button does not grow to fit its children: without this every row stayed one line high and the titles,
		# levels and descriptions of the quests drew over each other (owner 2026-12-09). The row follows its text.
		margin.minimum_size_changed.connect(func(): row.custom_minimum_size.y = margin.get_combined_minimum_size().y)
		list.add_child(row)
		rows.append(row)
		titles.append(t)
		statuses.append(st)
		subs.append(sub)
		descs.append(d)
		quest_ids.append(-1)
	visibility_changed.connect(_on_visibility_changed)

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.focus_mode = Control.FOCUS_NONE
	l.add_theme_font_override("font", UiTheme.font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l

func bind(m, b) -> void:
	model = m
	bridge = b
	model.quests_changed.connect(apply)
	model.want(&"quests", visible)

func _on_visibility_changed() -> void:
	if model != null:
		model.want(&"quests", visible)

func apply(quests: Array) -> void:
	apply_count += 1
	empty_label.visible = quests.is_empty()
	for i in ROWS:
		var q: Dictionary = quests[i] if i < quests.size() and quests[i] is Dictionary else {}
		rows[i].visible = not q.is_empty()
		if q.is_empty():
			quest_ids[i] = -1
			continue
		var qid: int = int(q.get("idx", q.get("id", 0)))
		var done: bool = bool(q.get("is_finished", false)) or int(q.get("state", 0)) == 3
		var lvl: int = int(q.get("level", 0))
		var lore: Dictionary = QUEST_LORE.get(qid, {})
		var depth: String = str(lore.get("depth", "Cathedral"))
		quest_ids[i] = qid
		titles[i].text = str(q.get("name", "Unknown Quest"))
		statuses[i].text = "Completed" if done else "Active"
		subs[i].text = (tr("Level %d") % lvl + "  ·  " + tr(depth)) if lvl > 0 else ("Tristram  ·  " + tr(depth))
		descs[i].text = str(lore.get("desc", ""))
		descs[i].visible = descs[i].text != ""
		rows[i].modulate = Color(1, 1, 1, 0.55) if done else Color(1, 1, 1, 1)

func _on_row(i: int) -> void:
	var qid: int = quest_ids[i]
	if qid >= 0 and bridge != null and bridge.has_method("select_quest"):
		bridge.select_quest(qid)
