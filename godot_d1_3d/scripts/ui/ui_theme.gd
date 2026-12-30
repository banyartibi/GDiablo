extends RefCounted
# R-5 new HUD: the single source of colours, styles and the shared Theme.
# Static only; scripts are preloaded as consts (no class_name in this project).

const UiFontFallbacks = preload("res://scripts/ui_font_fallbacks.gd")

const GOLD := Color(0.839, 0.667, 0.376, 0.55)
const GOLD_ACTIVE := Color("e9c27a")
const PANEL_FILL := Color(0.047, 0.047, 0.055, 0.80)
const SELECTED_FILL := Color(0.36, 0.255, 0.10, 0.88)
const SLOT_FILL := Color(0.055, 0.055, 0.063, 0.55)
const TEXT := Color("e6d3a8")
const KEY_TEXT := Color("cdb88c")
const COUNT_TEXT := Color("f0e2c0")
const OWN_DEMON := Color("ff5a4a")      # the name of a demon that fights for him
const LIFE_TEXT := Color("ff8f82")      # a price in life (the Warlock, item 105)
const LIFE_TOP := Color("c4282a")
const LIFE_BOTTOM := Color("6d0b0d")
const MANA_TOP := Color("3a5fd0")
const MANA_BOTTOM := Color("0f1f63")
const XP_FILL := Color("d6aa60")

const FONT_PATH := "res://assets/fonts/Cinzel.ttf"

## Cinzel with its explicit symbol fallbacks installed, then the font itself.
static func font() -> Font:
	UiFontFallbacks.install()
	return load(FONT_PATH) as Font

## Panel background: dark fill, thin gold border, rounded corners, roomy margins.
static func panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_FILL
	sb.border_color = GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10.0
	sb.content_margin_top = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_bottom = 10.0
	return sb

## Belt/action slot background. Highlighted slots glow with a gold shadow.
static func slot_style(highlight: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = SLOT_FILL
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	if highlight:
		sb.border_color = GOLD_ACTIVE
		sb.shadow_color = Color(GOLD_ACTIVE.r, GOLD_ACTIVE.g, GOLD_ACTIVE.b, 0.45)
		sb.shadow_size = 6
	else:
		sb.border_color = GOLD
	return sb

static func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	return sb

## Selected-row stylebox for the modal row menu (mirror of the old modal layer's selected box,
## in the shared palette): a ground of dark gold, a GOLD_ACTIVE border with a bar at the left, a glow round it (owner, 2026-12-30: with
## a frame alone one hardly saw which row it was).
static func button_selected_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = SELECTED_FILL
	sb.border_color = GOLD_ACTIVE
	sb.set_border_width_all(2)
	sb.border_width_left = 6
	sb.set_corner_radius_all(4)
	sb.shadow_color = Color(GOLD_ACTIVE.r, GOLD_ACTIVE.g, GOLD_ACTIVE.b, 0.28)
	sb.shadow_size = 7
	return sb

## The Theme shared by every new HUD control.
static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = font()
	theme.default_font_size = 14
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	theme.set_constant("outline_size", "Label", 3)
	theme.set_stylebox("panel", "PanelContainer", panel_style())
	theme.set_stylebox("panel", "Panel", slot_style(false))
	theme.set_stylebox("normal", "Button", _button_style(SLOT_FILL, GOLD))
	theme.set_stylebox("hover", "Button", _button_style(SLOT_FILL, GOLD_ACTIVE))
	theme.set_stylebox("pressed", "Button", _button_style(PANEL_FILL, GOLD_ACTIVE))
	theme.set_stylebox("hover_pressed", "Button", _button_style(PANEL_FILL, GOLD_ACTIVE))      # a switch that is on, under the mouse: without it the frame went and the word jumped
	theme.set_color("font_hover_pressed_color", "Button", GOLD_ACTIVE)
	theme.set_stylebox("disabled", "Button", _button_style(Color(SLOT_FILL.r, SLOT_FILL.g, SLOT_FILL.b, 0.3), GOLD))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", GOLD_ACTIVE)
	return theme

## Recursively disable keyboard/gamepad focus on a node and every Control under it.
static func no_focus(node: Node) -> void:
	if node is Control:
		(node as Control).focus_mode = Control.FOCUS_NONE
	for ch in node.get_children():
		no_focus(ch)


## A spell that a Warlock pays for with life (item 105): one point is always left to him.
static func can_pay_life(life: int, spell: Dictionary) -> bool:
	var price := int(spell.get("life_cost", 0))
	return price == 0 or life > price
