extends "res://scripts/ui/touch/touch_dialog.gd"

## A townsman's list: what there is to buy, sell, repair, recharge or identify on the left, the chosen one on the right with a
## single button that names the price. A tap on a row never deals; the engine checks money and room. Shown by modal_root.gd.

signal dealt(index: int)

const List = preload("res://scripts/ui/touch/touch_list.gd")
const Card = preload("res://scripts/ui/touch/touch_item_card.gd")
const IconProvider = preload("res://scripts/ui/icon_provider.gd")

const PAD := 1.5                   # mm
const BUTTON := 10.0
const REST_MS := 450               # after a deal the button waits: a quick second tap must not go to the next thing
const WAIT_MS := 1500              # for the engine's answer
const WORDS := {"buy": "Buy", "sell": "Sell for", "repair": "Repair", "recharge": "Recharge", "identify": "Identify"}
const ANSWERS := {"no_money": "Not enough gold", "no_room": "No room in the bag"}

var hud: Node = null
var left := Rect2()
var right := Rect2()
var title := ""
var list := List.new()
var card := Card.new()
var button := Button_.new()
var clock: Callable = Time.get_ticks_msec

var _kind := ""
var _goods: Array = []
var _deals := -1
var _gold := 0
var _chosen := -1
var _equipment: Array = []
var _asked := -1                   # the count of deals when the button was pressed; -1: none under way
var _ready_at := 0
var _found := {}                   # what Cain has just named


func _init() -> void:
	super()
	list.tapped.connect(_choose)
	add_child(list)
	card.tall = true
	card.hint = "Tap an item"
	add_child(card)
	button.pressed.connect(_deal)
	add_child(button)
	visibility_changed.connect(_on_shown)


func setup(p_bridge: Object, p_hud: Node) -> void:
	bridge = p_bridge
	hud = p_hud
	card.bridge = bridge
	hud.model.inventory_changed.connect(func(worn: Array, _bag, _g): _equipment = worn; _show())


func _on_shown() -> void:
	if hud != null:
		hud.model.want(&"inventory", visible)
	if not visible:
		_kind = ""


## `goods`: the bridge's get_store_goods(); `p_title`: the townsman's line above his list.
func apply(goods: Dictionary, p_title: String, gold: int) -> void:
	title = p_title
	_gold = gold
	var fresh: bool = str(goods["kind"]) != _kind
	_kind = goods["kind"]
	_goods = goods["goods"]
	list.set_rows(_goods.map(_row), fresh)
	if fresh:
		_asked = -1
		_choose(-1)
	elif int(goods["deal"]) != _deals:
		_answered()
	_deals = int(goods["deal"])
	_show()


func _row(good: Dictionary) -> Dictionary:
	return {"text": tr("%s (worn)") % good["name"] if bool(good.get("worn", false)) else str(good["name"]), "right": Card.number(int(good["price"])),
		"right_red": not bool(good.get("affordable", true)), "picture": IconProvider.item_icon(bridge, good), "colour": Card.colour_of(good)}


func _choose(i: int) -> void:
	_chosen = i
	card.message = ""
	_found = {}
	_show()


func _answered() -> void:
	_asked = -1
	var last: Dictionary = bridge.get_store_answer()
	card.message = ANSWERS.get(str(last["answer"]), "")
	if _kind == "identify" and last["answer"] == "done" and last.has("item"):
		_found = last["item"]
		_chosen = -1
	_chosen = mini(_chosen, _goods.size() - 1)


func _show() -> void:
	list.chosen = _chosen
	var good: Dictionary = _found if not _found.is_empty() else (_goods[_chosen] if _chosen >= 0 and _chosen < _goods.size() else {})
	card.show_item(good, Card.worn_like(good, _equipment) if _kind in ["buy", "sell"] and not bool(good.get("worn", false)) else {}, [])
	button.visible = _chosen >= 0 and _found.is_empty()
	if button.visible:
		button.text = "%s %s" % [tr(WORDS.get(_kind, "")), Card.number(int(good["price"]))]
	_wake()
	queue_redraw()


func _wake() -> void:
	button.enabled = _asked < 0 and int(clock.call()) >= _ready_at


func _deal() -> void:
	card.message = ""
	_asked = _deals
	_ready_at = int(clock.call()) + REST_MS
	dealt.emit(_chosen)
	_wake()


func _process(_delta: float) -> void:
	if visible and not button.enabled:
		if _asked >= 0 and int(clock.call()) >= _ready_at + WAIT_MS:
			_asked = -1
		_wake()


func place(layout: Dictionary) -> void:
	left = layout["left"]
	right = layout["right"]
	super(layout)


func _arrange() -> void:
	list.put(left.grow_individual(-PAD * mm, -(PAD + TITLE) * mm, -PAD * mm, -PAD * mm), mm)
	button.put(Rect2(right.position.x + PAD * mm, right.end.y - (PAD + BUTTON) * mm, right.size.x - PAD * 2.0 * mm, BUTTON * mm), mm)
	var top := close.position.y + close.size.y + 0.5 * mm
	card.put(Rect2(right.position.x + PAD * mm, top, right.size.x - PAD * 2.0 * mm, button.position.y - top - mm), mm)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GLASS)
	frame(left, false, PANEL)
	frame(right, false, PANEL)
	write(title, Vector2(left.position.x + (PAD + 0.5) * mm, left.position.y + (0.8 + TITLE / 2.0) * mm), TEXT, UiTheme.GOLD_ACTIVE, left.size.x - (PAD + 1.0) * 2.0 * mm)
	write(tr("Your gold: %s") % Card.number(_gold), Vector2(right.position.x + (PAD + 0.5) * mm, right.position.y + 4.0 * mm), 2.3, UiTheme.COUNT_TEXT, close.position.x - right.position.x - 4.0 * mm)
