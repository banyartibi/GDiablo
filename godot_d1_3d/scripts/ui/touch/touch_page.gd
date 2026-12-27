extends "res://scripts/ui/touch/touch_pane.gd"

## One of the full screens on the sheet. It draws in screen coordinates, as its places from TouchLayout.sheet() are; its
## buttons and grids are children. A hidden page asks HudModel for nothing.

var layout := {}
var bridge: Object = null
var hud: Node = null
var topics: Array[StringName] = []     # of HudModel, wanted while the page is shown


func _init() -> void:
	super()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	visibility_changed.connect(_on_shown)


func setup(p_bridge: Object, p_hud: Node) -> void:
	bridge = p_bridge
	hud = p_hud


func place(p_layout: Dictionary) -> void:
	layout = p_layout
	mm = layout["mm"]
	_arrange()
	queue_redraw()


## The children's places, from `layout`.
func _arrange() -> void:
	pass


func _on_shown() -> void:
	for topic in topics:
		hud.model.want(topic, visible)
