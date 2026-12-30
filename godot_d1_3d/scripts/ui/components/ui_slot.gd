extends Panel
# R-5 new HUD: one belt/action slot. All children are built once in _init();
# the setters only swap properties and styleboxes, never add or free nodes.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const UiPicture = preload("res://scripts/ui/components/ui_picture.gd")
const StoneArt = preload("res://scripts/ui/stone_art.gd")

signal pressed(button_index: int)
var pressed_at := Vector2.ZERO    # where in it, with the last press
var _reach := 0.0                 # how far it takes the mouse beyond its edge, as a part of its width
signal hovered(inside: bool)

var icon_rect: UiPicture
var icon: Texture2D:       # as it was given; icon_rect shows it in its own size
	get:
		return icon_rect.icon
var key_label: Label
var count_label: Label
var badge_label: Label
var highlighted := false
var usable := true
var change_count := 0   # real changes only: unchanged values return early (a theme override re-set relayouts)

var _sb_plain: StyleBoxFlat
var _sb_highlight: StyleBoxFlat

func _init() -> void:
	custom_minimum_size = Vector2(28, 28)   # HUD_SCALE 0.7 (2026-12-09): 32 px slots at 720p must not be clamped up
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	_sb_plain = UiTheme.slot_style(false)
	_sb_highlight = UiTheme.slot_style(true)
	add_theme_stylebox_override("panel", _sb_plain)

	icon_rect = UiPicture.new()
	icon_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon_rect.offset_left = 3.0
	icon_rect.offset_top = 3.0
	icon_rect.offset_right = -3.0
	icon_rect.offset_bottom = -3.0
	add_child(icon_rect)

	key_label = _make_label(UiTheme.KEY_TEXT, 11)
	key_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	key_label.offset_left = 3.0
	key_label.offset_top = 2.0
	key_label.offset_right = 30.0
	key_label.offset_bottom = 16.0
	add_child(key_label)

	count_label = _make_label(UiTheme.COUNT_TEXT, 12)
	count_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	count_label.offset_left = -30.0
	count_label.offset_top = -16.0
	count_label.offset_right = -4.0
	count_label.offset_bottom = -2.0
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count_label.visible = false
	add_child(count_label)

	badge_label = _make_label(UiTheme.COUNT_TEXT, 10)
	badge_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	badge_label.offset_left = -20.0
	badge_label.offset_top = 2.0
	badge_label.offset_right = -4.0
	badge_label.offset_bottom = 14.0
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge_label.visible = false
	add_child(badge_label)

# --- a place in the stone (plan item 145): the hollow is in the bar's picture or in a frame that lies over it ---------------

var answers := true        # it lights up under the mouse
var _ring: Panel = null
var _frame: Panel = null
var _under_mouse := false

static var _ground: GradientTexture2D = null

## Instead of its own box: dark ground with a little light in the middle, and gold along the edge while it is chosen.
func into_stone(with_ground := true) -> void:
	custom_minimum_size = Vector2.ZERO
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if with_ground:
		if _ground == null:
			_ground = GradientTexture2D.new()
			_ground.gradient = Gradient.new()
			_ground.gradient.offsets = PackedFloat32Array([0.0, 1.0])
			_ground.gradient.colors = PackedColorArray([Color8(54, 44, 33), Color8(13, 11, 12)])
			_ground.fill = GradientTexture2D.FILL_RADIAL
			_ground.fill_from = Vector2(0.5, 0.5)
			_ground.fill_to = Vector2(1.0, 0.5)
		var under := TextureRect.new()
		under.texture = _ground
		under.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		under.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		under.set_anchors_preset(Control.PRESET_FULL_RECT)
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(under)
		move_child(under, 0)
	_ring = Panel.new()
	_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.visible = highlighted
	add_child(_ring)
	inset(0.0)


## One of many in a field of its own: a thin line, no frame.
func into_cell() -> void:
	_reach = 0.035
	custom_minimum_size = Vector2.ZERO
	_sb_plain = _thin(Color8(23, 21, 22), Color8(52, 45, 38))
	_sb_highlight = _thin(Color8(44, 36, 24), UiTheme.GOLD_ACTIVE)
	add_theme_stylebox_override("panel", _sb_plain)


static func _thin(ground: Color, line: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ground
	sb.border_color = line
	sb.set_border_width_all(1)
	return sb


## How far the picture keeps from the edge, in px.
func inset(px: float) -> void:
	icon_rect.offset_left = px
	icon_rect.offset_top = px
	icon_rect.offset_right = -px
	icon_rect.offset_bottom = -px


## From ui_scale.gd, in a window: a place with a frame of its own.
func scaled_to(k: float) -> void:
	if _frame != null:
		fit_stone(k / 1.6, true)


## The gold along the edge and, with `framed`, a frame of its own round the place, both for this size of the picture.
func fit_stone(k: float, framed := false) -> void:
	var gold := StyleBoxFlat.new()
	gold.bg_color = Color(UiTheme.GOLD_ACTIVE, 0.10)
	gold.border_color = Color(UiTheme.GOLD_ACTIVE, 0.95)
	gold.set_border_width_all(maxi(roundi(3.5 * k), 2))
	gold.set_corner_radius_all(roundi(3.0 * k))
	_ring.add_theme_stylebox_override("panel", gold)
	if framed:
		if _frame == null:
			_frame = Panel.new()
			_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
			_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_frame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			add_child(_frame)
			move_child(_frame, icon_rect.get_index() + 1)
		_frame.add_theme_stylebox_override("panel", StoneArt.nine("frame", k))


func _make_label(color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", UiTheme.font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func set_icon(tex: Texture2D) -> void:
	if icon_rect.icon == tex and icon_rect.visible == (tex != null):
		return
	change_count += 1
	icon_rect.icon = tex
	icon_rect.visible = tex != null

func set_key_label(text: String) -> void:
	if key_label.text == text and key_label.visible == (text != ""):
		return
	change_count += 1
	key_label.text = text
	key_label.visible = text != ""

func set_count(n: int) -> void:
	var t := str(n) if n > 0 else ""
	if count_label.visible == (n > 0) and (n <= 0 or count_label.text == t):
		return
	change_count += 1
	count_label.visible = n > 0
	if n > 0:
		count_label.text = t

func set_badge(text: String) -> void:
	if badge_label.visible == (text != "") and (text == "" or badge_label.text == text):
		return
	change_count += 1
	badge_label.visible = text != ""
	if text != "":
		badge_label.text = text

## What a spell costs, as get_available_spells() and the spellbook give it: mana, or a Warlock's life (item 105).
func set_price(mana: int, life: int) -> void:
	set_badge(str(maxi(life, mana)) if maxi(life, mana) > 0 else "")
	badge_label.add_theme_color_override("font_color", UiTheme.LIFE_TEXT if life > 0 else UiTheme.COUNT_TEXT)

func set_highlight(on: bool) -> void:
	if highlighted == on:
		return
	change_count += 1
	highlighted = on
	if _ring != null:
		_ring.visible = on or _under_mouse
	else:
		add_theme_stylebox_override("panel", _sb_highlight if on else _sb_plain)

func set_usable(on: bool) -> void:
	if usable == on:
		return
	change_count += 1
	usable = on
	icon_rect.modulate = Color(1, 1, 1) if on else Color(1, 0.35, 0.35)

## The cells of a grid leave no gap between them where a click is lost.
func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(size.x * _reach).has_point(point)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		pressed_at = event.position
		pressed.emit((event as InputEventMouseButton).button_index)
		accept_event()

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		_under_mouse = what == NOTIFICATION_MOUSE_ENTER
		if _ring != null and answers:
			_ring.visible = highlighted or _under_mouse
		hovered.emit(_under_mouse)
