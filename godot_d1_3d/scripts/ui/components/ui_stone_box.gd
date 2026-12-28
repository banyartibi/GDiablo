extends PanelContainer
## What the PC's stone HUD puts round things (plan item 145): a window of the bar's own stone in its metal frame, a dark field in
## it for words, or a dark plate for a few of them. Words never lie on the light stone.

const StoneArt = preload("res://scripts/ui/stone_art.gd")

enum { WINDOW, FIELD, PLATE }
const BUILT := 1.6               # the windows are built in the pixels of 900p, the pictures are measured at 1440p

var kind := FIELD
var fine := 1.0                  # a plate for one word has a thinner edge
var art_k := 1.0 / BUILT

static var _shadow: StyleBoxFlat = null


func _init(what := FIELD, room := 10.0) -> void:
	kind = what
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	focus_mode = Control.FOCUS_NONE
	keep_room(room, room, room, room)


## How far what is in it keeps from its edges, in the pixels it was built in.
func keep_room(left: float, top: float, right: float, bottom: float) -> void:
	var room := StyleBoxEmpty.new()
	room.content_margin_left = left
	room.content_margin_top = top
	room.content_margin_right = right
	room.content_margin_bottom = bottom
	add_theme_stylebox_override("panel", room)


## From ui_scale.gd: it is `k` times as large as it was built.
func scaled_to(k: float) -> void:
	art_k = k / BUILT
	queue_redraw()


func _draw() -> void:
	var all := Rect2(Vector2.ZERO, size)
	match kind:
		WINDOW:
			if _shadow == null:
				_shadow = StyleBoxFlat.new()
				_shadow.bg_color = Color8(20, 18, 17)
				_shadow.shadow_color = Color(0, 0, 0, 0.55)
				_shadow.set_corner_radius_all(6)
			_shadow.shadow_size = roundi(18.0 * art_k)
			draw_style_box(_shadow, all.grow(-6.0 * art_k))
			var slab := StoneArt.picture("slab", art_k)
			if slab != null:
				var on := all.grow(-roundf(6.0 * art_k))
				var stretch := maxf(maxf(on.size.x / slab.get_width(), on.size.y / slab.get_height()), 1.0)
				draw_texture_rect_region(slab, on, Rect2(Vector2.ZERO, on.size / stretch))
			draw_style_box(StoneArt.nine("window", art_k), all)
		FIELD:
			draw_rect(all, Color8(17, 15, 15))
			draw_style_box(StoneArt.nine("frame", art_k), all)
		PLATE:
			draw_style_box(StoneArt.nine("plaque", art_k * 0.8 * fine), all)
