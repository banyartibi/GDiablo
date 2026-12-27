extends Control
# R-5 new HUD: a thin progress line (experience bar). Dark background, gold
# fill up to `ratio`, 1 px gold top line.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

var ratio: float = 0.0

func _init() -> void:
	custom_minimum_size = Vector2(0, 3)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_ratio(r: float) -> void:
	ratio = clampf(r, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	if ratio > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * ratio, size.y)), UiTheme.XP_FILL)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, 1.0)), UiTheme.GOLD)