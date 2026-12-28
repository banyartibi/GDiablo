extends Control
## A mouse with the button that is meant filled in gold, for the plates of the PC's bar (plan item 145).

const UiTheme = preload("res://scripts/ui/ui_theme.gd")

var right := false


func _init(which := false) -> void:
	right = which
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Its middle, and how high it is, in px.
func put(at: Vector2, high: float) -> void:
	size = Vector2(maxf(roundf(high * 0.74), 6.0), maxf(roundf(high), 8.0))
	position = (at - size / 2.0).round()
	queue_redraw()


func _draw() -> void:
	var line := maxf(size.y * 0.085, 1.0)
	var button := StyleBoxFlat.new()
	button.bg_color = UiTheme.GOLD_ACTIVE
	button.set("corner_radius_top_right" if right else "corner_radius_top_left", roundi(size.x / 2.0))
	var half := Rect2(size.x / 2.0 if right else 0.0, 0.0, size.x / 2.0, size.y * 0.46)
	draw_style_box(button, half)
	var body := StyleBoxFlat.new()
	body.draw_center = false
	body.border_color = UiTheme.TEXT
	body.set_border_width_all(ceili(line))
	body.set_corner_radius_all(roundi(size.x / 2.0))
	draw_style_box(body, Rect2(Vector2.ZERO, size))
	draw_line(Vector2(0, size.y * 0.46), Vector2(size.x, size.y * 0.46), UiTheme.TEXT, line)
	draw_line(Vector2(size.x / 2.0, 0), Vector2(size.x / 2.0, size.y * 0.46), UiTheme.TEXT, line)
