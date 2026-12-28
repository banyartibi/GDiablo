extends Panel
## A thing in the bag or the stash (plan item 145): its picture over all the cells it takes, on a ground of its own whose edge
## tells plain, magic and unique apart; red when he cannot use it.

const UiPicture = preload("res://scripts/ui/components/ui_picture.gd")

const GROUND := Color8(31, 27, 25)
const USELESS := Color8(58, 20, 18)
const EDGES := [Color8(98, 78, 48), Color8(86, 108, 190), Color8(214, 170, 88)]   # plain, magic, unique

var picture := UiPicture.new()
var ground := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false
	ground.set_border_width_all(1)
	add_theme_stylebox_override("panel", ground)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	add_child(picture)


func show_item(item: Dictionary, tex: Texture2D) -> void:
	var can: bool = item.get("can_use", true)
	ground.bg_color = GROUND if can else USELESS
	ground.border_color = EDGES[clampi(int(item.get("quality", 0)), 0, EDGES.size() - 1)]
	picture.icon = tex
	picture.modulate = Color.WHITE if can else Color(1, 0.35, 0.35)
	visible = true
