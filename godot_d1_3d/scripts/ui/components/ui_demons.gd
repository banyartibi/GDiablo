extends Control
## A Warlock's demons beside the life orb (plan item 122, on the PC since 0.2.7): how many are bound of how many he may have, and
## as the ring the life of his own. The picture is the phone's button, so both show the same; hidden for everybody else.

const TouchDemons = preload("res://scripts/ui/touch/touch_demons.gd")
const CharacterPanel = preload("res://scripts/ui/panels/character_panel.gd")
const KeyMap = preload("res://scripts/platform/key_map.gd")
const StoneArt = preload("res://scripts/ui/stone_art.gd")
const UiLetters = preload("res://scripts/ui/ui_letters.gd")
const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const RADIUS_MM := 3.25          # what the picture's lines and letters are drawn for (TouchLayout's small button)
const SIDE := 100.0              # of the medallion round it, at 1440p (plan item 145)
const HOLE := 33.0               # and the radius of its hole

signal pressed

var picture := TouchDemons.new()
var ring := TextureRect.new()
var _fine := SubViewport.new()   # the head is drawn twice as large and shown at half of that: smooth edges
var _shown := TextureRect.new()
var _k := 1.0
var number := Label.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	visible = false
	picture.badge = false
	_fine.transparent_bg = true
	_fine.disable_3d = true
	_fine.msaa_2d = Viewport.MSAA_4X
	_fine.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_fine)
	_fine.add_child(picture)
	picture.draw.connect(func(): _fine.render_target_update_mode = SubViewport.UPDATE_ONCE)
	_shown.texture = _fine.get_texture()
	_shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shown.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shown)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ring)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	number.add_theme_font_override("font", UiTheme.font())
	number.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(number)
	mouse_entered.connect(picture.light.bind(true))
	mouse_exited.connect(picture.light.bind(false))
	gui_input.connect(_on_input)


## `k`: how much larger or smaller than at 1440p.
func fit(k: float) -> void:
	_k = k
	size = Vector2.ONE * roundf(SIDE * k)
	_fine.size = Vector2i(size) * 2
	_shown.size = size
	picture.put({"at": size, "r": HOLE * k * 2.0}, HOLE * k * 2.0 / RADIUS_MM)
	queue_redraw()
	ring.texture = StoneArt.picture("medal", k)
	number.add_theme_constant_override("outline_size", maxi(roundi(6.0 * k), 3))
	_write()


func _write() -> void:
	UiLetters.write(number, size / 2.0 + Vector2(0, 21.0 * _k), 18.0 * _k, 60.0 * _k)


func _draw() -> void:
	draw_circle(size / 2.0, (HOLE + 4.0) * _k, Color8(17, 13, 12))


## `pact`: get_pact_state(), {} for a hero without one.
func apply(pact: Dictionary) -> void:
	visible = not pact.is_empty()
	picture.show_pact(pact)
	number.text = picture.words
	_write()
	number.add_theme_color_override("font_color", UiTheme.COUNT_TEXT if not picture.faint else Color(UiTheme.COUNT_TEXT, 0.6))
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
