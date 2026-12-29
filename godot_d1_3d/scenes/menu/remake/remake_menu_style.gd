extends RefCounted

# Plan item 33: the Remake menus' look, built on the R-5 HUD palette (scripts/ui/ui_theme.gd): Cinzel, dark
# glass panels with a thin gold rim, gold-lit hover. Static only, preloaded as a const.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

const TITLE := Color("e9c27a")
const TITLE_GLOW := Color(0.85, 0.35, 0.10, 0.55)
const TEXT := UiTheme.TEXT
const DIM := Color(0.80, 0.74, 0.62, 0.70)
const GOLD := UiTheme.GOLD
const GOLD_ACTIVE := UiTheme.GOLD_ACTIVE
const ERROR := Color("e0614f")
const PANEL_FILL := Color(0.035, 0.035, 0.045, 0.86)


## The theme every menu screen uses: the HUD theme plus menu sizes, LineEdit and dialog styles.
static func make_theme() -> Theme:
	var t: Theme = UiTheme.make_theme()
	t.default_font_size = 18
	t.set_stylebox("panel", "PanelContainer", panel_style())
	var le := UiTheme._button_style(Color(0.02, 0.02, 0.025, 0.85), GOLD)
	le.content_margin_left = 10.0
	le.content_margin_right = 10.0
	le.content_margin_top = 6.0
	le.content_margin_bottom = 6.0
	t.set_stylebox("normal", "LineEdit", le)
	var lf := le.duplicate() as StyleBoxFlat
	lf.border_color = GOLD_ACTIVE
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_color("font_color", "LineEdit", Color("f0e2c0"))
	t.set_color("caret_color", "LineEdit", GOLD_ACTIVE)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	for b in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := t.get_stylebox(b, "Button") as StyleBoxFlat
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
	t.set_stylebox("focus", "Button", _focus_style())
	t.set_color("font_disabled_color", "Button", Color(TEXT.r, TEXT.g, TEXT.b, 0.35))
	t.set_color("font_pressed_color", "Button", GOLD_ACTIVE)
	t.set_stylebox("panel", "AcceptDialog", panel_style())
	t.set_stylebox("panel", "ConfirmationDialog", panel_style())
	t.set_stylebox("embedded_border", "Window", panel_style())
	t.set_color("title_color", "Window", GOLD_ACTIVE)
	t.set_font("title_font", "Window", UiTheme.font())
	return t


static func panel_style() -> StyleBoxFlat:
	var sb := UiTheme.panel_style()
	sb.bg_color = PANEL_FILL
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 18
	sb.content_margin_left = 26.0
	sb.content_margin_right = 26.0
	sb.content_margin_top = 22.0
	sb.content_margin_bottom = 22.0
	return sb


static func _focus_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(GOLD_ACTIVE.r, GOLD_ACTIVE.g, GOLD_ACTIVE.b, 0.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	return sb


## A gold caption with a dark outline and an ember glow (the game title, screen titles).
static func title(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", TITLE)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.0, 0.95))
	l.add_theme_constant_override("outline_size", maxi(3, size / 12))
	l.add_theme_color_override("font_shadow_color", TITLE_GLOW)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.add_theme_constant_override("shadow_outline_size", maxi(6, size / 5))
	return l


static func text(t: String, size: int, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## A thin gold rule that fades out at both ends.
static func rule(width: float) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(GOLD_ACTIVE, 0.0), Color(GOLD_ACTIVE, 0.85), Color(GOLD_ACTIVE, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 1
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.custom_minimum_size = Vector2(width, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A main-menu entry: large text, no box; hover lights it gold over a soft bar with a gold edge on the left.
static func menu_entry(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOLD_ACTIVE)
	b.add_theme_color_override("font_focus_color", GOLD_ACTIVE)
	b.add_theme_color_override("font_pressed_color", Color("fff0c8"))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	b.add_theme_constant_override("outline_size", 4)
	var idle := StyleBoxEmpty.new()
	idle.content_margin_left = 20.0
	idle.content_margin_top = 6.0
	idle.content_margin_bottom = 6.0
	b.add_theme_stylebox_override("normal", idle)
	b.add_theme_stylebox_override("disabled", idle)
	var lit := _entry_lit()
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", lit)
	return b


static func _entry_lit() -> StyleBoxTexture:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.012, 0.02, 1.0])
	g.colors = PackedColorArray([GOLD_ACTIVE, GOLD_ACTIVE, Color(0.55, 0.32, 0.12, 0.32), Color(0.55, 0.32, 0.12, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 1
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.content_margin_left = 20.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


## A panel button; `primary` is the gold-rimmed call to action (Play, Create).
static func button(t: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", 22 if primary else 17)
	if primary:
		var n := UiTheme._button_style(Color(0.22, 0.12, 0.04, 0.92), GOLD_ACTIVE)
		n.shadow_color = Color(GOLD_ACTIVE.r, GOLD_ACTIVE.g, GOLD_ACTIVE.b, 0.25)
		n.shadow_size = 8
		var h := n.duplicate() as StyleBoxFlat
		h.bg_color = Color(0.34, 0.19, 0.06, 0.95)
		h.shadow_color = Color(GOLD_ACTIVE.r, GOLD_ACTIVE.g, GOLD_ACTIVE.b, 0.45)
		for sb in [n, h]:
			sb.content_margin_top = 12.0
			sb.content_margin_bottom = 12.0
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", h)
		b.add_theme_color_override("font_color", Color("f6dca0"))
	return b


## Buttons side by side in `width`: where a language's words are longer, all of them in the same smaller letters.
static func fit_row(buttons: Array, width: float, gap: float) -> void:
	for letters in range(17, 11, -1):
		var need := gap * (buttons.size() - 1)
		for b: Button in buttons:
			b.add_theme_font_size_override("font_size", letters)
			need += b.get_combined_minimum_size().x
		if need <= width:
			return


## A selectable list row (hero, class): highlight = the HUD's lit slot.
static func row_style(selected: bool) -> StyleBoxFlat:
	var sb := UiTheme.slot_style(selected)
	if selected:
		sb.bg_color = Color(0.20, 0.12, 0.05, 0.85)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


## A dark gradient strip behind text on the scene (left or right edge), so the 3D backdrop stays visible.
static func shade(from_left: bool, strength: float = 0.82) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var dark := Color(0.0, 0.0, 0.0, strength)
	var mid := Color(0.0, 0.0, 0.0, strength * 0.55)
	var none := Color(0.0, 0.0, 0.0, 0.0)
	g.colors = PackedColorArray([dark, mid, none] if from_left else [none, mid, dark])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 1
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
