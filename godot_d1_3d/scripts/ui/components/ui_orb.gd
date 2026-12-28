extends Control
# R-5 new HUD: life/mana orb. Glass, liquid and the riveted metal ring are one shader on a full-rect
# ColorRect (item 92). Colours are applied from _ready() and again
# from set_values(), so kind may be set any time before add_child().

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const ORB_SHADER = preload("res://shaders/ui/ui_orb.gdshader")

@export var kind := "life": # "life" | "mana"
	set(v):
		kind = v
		if liquid != null:
			_apply_colors()
var fill: float = 1.0                     # of the whole glass
var held: float = 0.0                     # the top part that a Warlock's demons lock (item 105): dead, dark glass
var _free: float = 1.0                    # of what is not locked
var top_color: Color = UiTheme.LIFE_TOP   # mirrors of the shader params (headless runs keep no shader params)
var liquid: ColorRect
var value_label: Label
var reach := 0.0                          # in the stone: the radius of all that takes a click, with the ring round the glass

func _init() -> void:
	custom_minimum_size = Vector2(64, 64)   # HUD_SCALE 0.7 (2026-12-09): 80 px orbs at 720p must not be clamped up
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_NONE

	liquid = ColorRect.new()
	liquid.set_anchors_preset(Control.PRESET_FULL_RECT)
	liquid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = ORB_SHADER
	liquid.material = mat
	add_child(liquid)

	value_label = Label.new()
	value_label.anchor_left = 0.0
	value_label.anchor_right = 1.0
	value_label.anchor_top = 1.0
	value_label.anchor_bottom = 1.0
	value_label.offset_top = 4.0
	value_label.offset_bottom = 24.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_label.add_theme_font_override("font", UiTheme.font())
	value_label.add_theme_font_size_override("font_size", 14)
	value_label.add_theme_color_override("font_color", UiTheme.TEXT)
	add_child(value_label)

## In the stone bar (plan item 145): the glass alone, the ring round it is in the bar's picture.
func into_stone() -> void:
	custom_minimum_size = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_STOP
	(liquid.material as ShaderMaterial).set_shader_parameter("glass", 1.0)


func _has_point(p: Vector2) -> bool:
	return p.distance_to(size / 2.0) <= reach if reach > 0.0 else Rect2(Vector2.ZERO, size).has_point(p)


func _ready() -> void:
	_apply_colors()

func _apply_colors() -> void:
	var mat := liquid.material as ShaderMaterial
	var top: Color = UiTheme.MANA_TOP if kind == "mana" else UiTheme.LIFE_TOP
	var bottom: Color = UiTheme.MANA_BOTTOM if kind == "mana" else UiTheme.LIFE_BOTTOM
	top_color = top
	mat.set_shader_parameter("top_color", top)
	mat.set_shader_parameter("bottom_color", bottom)
	mat.set_shader_parameter("fill", fill)
	mat.set_shader_parameter("held", held)

func set_values(current: int, maximum: int) -> void:
	_free = clampf(float(current) / maximum, 0.0, 1.0) if maximum > 0 else 1.0
	fill = _free * (1.0 - held)
	_apply_colors()
	value_label.text = "%d / %d" % [current, maximum]

func set_held(part: float) -> void:
	held = clampf(part, 0.0, 1.0)
	fill = _free * (1.0 - held)
	_apply_colors()
