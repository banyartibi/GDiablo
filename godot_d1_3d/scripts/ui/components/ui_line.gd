extends Control
# R-5 new HUD: a thin progress line (experience bar). Dark background, gold
# fill up to `ratio`, 1 px gold top line.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

var ratio: float = 0.0
var parts := 0             # in the stone bar (plan item 145): a groove full of gold, in ten parts

func _init() -> void:
	custom_minimum_size = Vector2(0, 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_ratio(r: float) -> void:
	ratio = clampf(r, 0.0, 1.0)
	queue_redraw()

const SHINE := [0.55, 0.80, 1.0, 1.0, 0.90, 0.78, 0.66, 0.55, 0.45, 0.40]
const GOLD := Color8(255, 190, 78)

func _draw() -> void:
	if parts > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color8(10, 9, 10))
		var step := size.y / SHINE.size()
		for i in SHINE.size():
			draw_rect(Rect2(0, i * step, size.x * ratio, step), Color((GOLD * SHINE[i]).lerp(Color.WHITE, 0.10), 1.0))
		var wide := maxf(roundf(size.y * 0.2), 1.0)
		for i in range(1, parts):
			draw_rect(Rect2(roundf(size.x * i / parts), 0, wide, size.y), Color8(24, 18, 14))
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	if ratio > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * ratio, size.y)), UiTheme.XP_FILL)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 1.0)), UiTheme.GOLD)
