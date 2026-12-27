extends Control
## A Warlock's demons beside the life orb (plan item 122, on the PC since 0.2.7): how many are bound of how many he may have, and
## as the ring the life of his own. The picture is the phone's button, so both show the same; hidden for everybody else.

const TouchDemons = preload("res://scripts/ui/touch/touch_demons.gd")
const CharacterPanel = preload("res://scripts/ui/panels/character_panel.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const RADIUS_MM := 3.25          # what the picture's lines and letters are drawn for (TouchLayout's small button)

signal pressed

var picture := TouchDemons.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	visible = false
	add_child(picture)
	mouse_entered.connect(picture.light.bind(true))
	mouse_exited.connect(picture.light.bind(false))
	gui_input.connect(_on_input)


func fit(side: float) -> void:
	size = Vector2(side, side)
	picture.put({"at": size / 2.0, "r": side / 2.0}, side / 2.0 / RADIUS_MM)


## `pact`: get_pact_state(), {} for a hero without one.
func apply(pact: Dictionary) -> void:
	visible = not pact.is_empty()
	picture.show_pact(pact)
	if not visible:
		return
	var state := CharacterPanel.demon_words(pact)
	if state == "":
		state = tr("Life %d / %d") % [pact.get("demon_hp", 0), pact.get("demon_max_hp", 0)]
	tooltip_text = "%s: %d / %d\n%s: %s\n%s%s" % [tr("Bound demons"), pact.get("bound", []).size(), pact.get("limit", 0),
			pact.get("demon_name", ""), state, KeyMap.title("character"), KeyMap.behind("character")]


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
