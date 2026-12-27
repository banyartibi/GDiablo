extends "res://scripts/ui/touch/touch_page.gd"

## The quests: open and done ones on the left, the chosen one's story on the right, with a button to hear it again.

const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const List = preload("res://scripts/ui/touch/touch_list.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")
const QuestPanel = preload("res://scripts/ui/panels/quest_panel.gd")

var list := List.new()
var again := Button_.new()
var quest := {}
var story := ""

var _by_row: Array = []


func setup(p_bridge: Object, p_hud: Node) -> void:
	super(p_bridge, p_hud)
	topics = [&"quests"]
	list.tapped.connect(_on_row)
	add_child(list)
	again.text = "Hear it again"
	again.visible = false
	again.pressed.connect(func(): bridge.select_quest(int(quest["idx"])))
	add_child(again)
	hud.model.quests_changed.connect(_on_quests)


func _on_quests(quests: Array) -> void:
	var rows := []
	_by_row = []
	for done in [false, true]:
		var these := quests.filter(func(q): return bool(q.get("is_finished", false)) == done)
		if these.is_empty():
			continue
		rows.append({"text": "Done" if done else "Open", "heading": true})
		_by_row.append({})
		for q: Dictionary in these:
			rows.append({"text": str(q.get("name", "")), "dim": done})
			_by_row.append(q)
	list.set_rows(rows)
	var still := _by_row.filter(func(q): return not quest.is_empty() and q.get("idx", -1) == quest["idx"])
	_choose(still[0] if not still.is_empty() else {})


func _on_row(i: int) -> void:
	_choose(_by_row[i])


func _choose(q: Dictionary) -> void:
	quest = q
	story = str(QuestPanel.QUEST_LORE.get(int(q.get("idx", -1)), {}).get("desc", ""))
	again.visible = not q.is_empty()
	list.chosen = _by_row.find(q) if not q.is_empty() else -1
	queue_redraw()


func _arrange() -> void:
	var pad: float = layout["pad"]
	list.put(layout["left"].grow(-pad), mm)
	var right: Rect2 = layout["right"]
	again.put(Rect2(right.position.x + 3.0 * mm, right.end.y - 11.0 * mm, 28.0 * mm, 8.5 * mm), mm)


func _draw() -> void:
	if layout.is_empty():
		return
	var right: Rect2 = layout["right"].grow_individual(-3.0 * mm, -3.0 * mm, -10.0 * mm, -13.0 * mm)
	if quest.is_empty():
		write("No quests yet" if list.rows.is_empty() else "Tap a quest", layout["right"].get_center(), TEXT, Card.DIM, right.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	write(str(quest["name"]), right.position + Vector2(0, 1.7 * mm), 3.2, UiTheme.GOLD_ACTIVE, right.size.x)
	var where := tr("Level %d") % int(quest.get("level", 0)) if int(quest.get("level", 0)) > 0 else "Tristram"
	write("%s  -  %s" % [tr("Done") if bool(quest.get("is_finished", false)) else tr("Open"), where], right.position + Vector2(0, 6.2 * mm), TEXT, Card.DIM, right.size.x)
	draw_multiline_string(UiTheme.font(), right.position + Vector2(0, 12.0 * mm), tr(story), HORIZONTAL_ALIGNMENT_LEFT, right.size.x, roundi(2.3 * mm), -1, UiTheme.TEXT)
