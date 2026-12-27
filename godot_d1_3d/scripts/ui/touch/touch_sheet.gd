extends "res://scripts/ui/touch/touch_pane.gd"

## The full screens' common ground: dark glass over the running game, tabs on the left edge, a cross top right. It shows the
## page for what PanelManager has open. Nothing below it gets a finger.

const Layout = preload("res://scripts/ui/touch/touch_layout.gd")
const Button_ = preload("res://scripts/ui/touch/touch_button.gd")
const Page = preload("res://scripts/ui/touch/touch_page.gd")
const PanelManager = preload("res://scripts/ui/panel_manager.gd")

const GLASS := Color(0.015, 0.015, 0.02, 0.80)
const PANEL := Color(0.035, 0.035, 0.042, 0.92)
## Tab by tab: the page, its shape, what PanelManager opens for it (left, right).
const TABS := [
	[&"bag", "bag", PanelManager.LEFT_NONE, PanelManager.RIGHT_INVENTORY],
	[&"hero", "hero", PanelManager.LEFT_CHARACTER, PanelManager.RIGHT_NONE],
	[&"book", "book", PanelManager.LEFT_SPELLBOOK, PanelManager.RIGHT_NONE],
	[&"quests", "scroll", PanelManager.LEFT_QUESTS, PanelManager.RIGHT_NONE],
]

var body := Control.new()      # the pages
var pages := {}                # name -> TouchPage
var page := &""                # the one that is open
var tabs: Array[Button_] = []
var close: Button_ = null
var layout := {}

var _panels: Node = null
var _bag := {}                 # the two arrangements of TouchLayout.sheet()
var _trade := {}


func setup(panels: Node) -> void:
	_panels = panels
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	for tab in TABS:
		var b := Button_.new()
		b.glyph = tab[1]
		b.pressed.connect(panels.show_both.bind(tab[2], tab[3]))
		tabs.append(b)
		add_child(b)
	close = Button_.new()
	close.glyph = "cross"
	close.round_one = true
	close.pressed.connect(panels.close_all)
	add_child(close)
	panels.changed.connect(show_tab)
	show_tab(panels.left, panels.right)


func add_page(p_name: StringName, p: Page) -> void:
	pages[p_name] = p
	body.add_child(p)
	if not _bag.is_empty():
		p.place(_trade if p_name == &"stash" else _bag)
	p.visible = p_name == page


func place(screen: Vector2, px_mm: float, safe: Rect2) -> void:
	_bag = Layout.sheet(screen, px_mm, safe, false)
	_trade = Layout.sheet(screen, px_mm, safe, true)
	for p_name in pages:
		pages[p_name].place(_trade if p_name == &"stash" else _bag)
	_arrange()


static func page_of(left: int, right: int) -> StringName:
	if left == PanelManager.LEFT_STASH:
		return &"stash"
	for tab in TABS:
		if tab[3] == right and (right != PanelManager.RIGHT_NONE or tab[2] == left):
			return tab[0]
	return &""


func show_tab(left: int, right: int) -> void:
	page = page_of(left, right)
	for p_name in pages:                # first the one that goes: it takes its wishes to HudModel with it
		if p_name != page:
			pages[p_name].visible = false
	if pages.has(page):
		pages[page].visible = true
	_arrange()


func _arrange() -> void:
	layout = _trade if page == &"stash" else _bag
	if layout.is_empty():
		return
	mm = layout["mm"]
	for i in tabs.size():
		tabs[i].visible = page != &"stash"
		tabs[i].lit = TABS[i][0] == page
		tabs[i].put(_bag["tabs"][i], mm)
	var r: float = layout["close"]["r"]
	close.put(Rect2(layout["close"]["at"] - Vector2.ONE * r, Vector2.ONE * r * 2.0), mm)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), GLASS)
	if not layout.is_empty():
		frame(layout["left"], false, PANEL)
		frame(layout["right"], false, PANEL)
