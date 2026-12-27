extends CanvasLayer
class_name VideoScreen

## Shows the engine's videos (intro, Lazarus, ending). Neither the Godot main menu nor the Definitive view draws the
## engine's picture, so this covers them, HUD included, while a video plays. The engine scales the video and adds the
## black borders. Keys and clicks go to the engine alone: it decides which of them skip the video.

const LINGER_S := 0.15 # the ending is three videos in a row; without it the menu would flash between them

var picture := TextureRect.new()

var _bridge: Object = null
var _frame_id := -1
var _idle_s := 0.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE


func _init() -> void:
	name = "VideoScreen"
	layer = 145 # above the main menu (130) and the loading screen (140), below the OSD (150)
	visible = false
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(picture)


func setup(bridge: Object) -> void:
	_bridge = bridge if bridge != null and bridge.has_method("is_video_playing") else null


## On a phone: fingers do not reach the engine, whose videos end at any touch; `fingers` (touch_video.gd) says when.
func use_fingers(fingers: Control) -> void:
	add_child(fingers)
	fingers.skipped.connect(skip)


func skip() -> void:
	for pressed in [true, false]:
		_bridge.send_key_event(KEY_ESCAPE, pressed)


func _process(delta: float) -> void:
	if _bridge != null and _bridge.is_video_playing():
		_idle_s = 0.0
		if not visible:
			_open()
		_update_picture()
	elif visible:
		_idle_s += delta
		if _idle_s >= LINGER_S or _bridge == null:
			_close()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		if not event.echo and _bridge != null:
			_bridge.send_key_event(event.keycode, event.pressed)
	elif event is InputEventMouseButton:
		if _bridge != null and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var frame := Vector2(_bridge.get_frame_width(), _bridge.get_frame_height())
			var at: Vector2 = event.position / get_viewport().get_visible_rect().size * frame
			_bridge.send_input(2, 1 if event.button_index == MOUSE_BUTTON_LEFT else 3, 1 if event.pressed else 0, int(at.x), int(at.y))
	elif not event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()


func _open() -> void:
	visible = true
	_frame_id = int(_bridge.get_frame_id()) # still the menu's or the game's last picture
	_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _close() -> void:
	visible = false
	picture.texture = null
	Input.mouse_mode = _mouse_mode


func _update_picture() -> void:
	var id := int(_bridge.get_frame_id())
	if id == _frame_id:
		return
	_frame_id = id
	var bytes: PackedByteArray = _bridge.get_frame_bytes()
	var w := int(_bridge.get_frame_width())
	var h := int(_bridge.get_frame_height())
	if w <= 0 or h <= 0 or bytes.size() != w * h * 4:
		return
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes)
	var tex := picture.texture as ImageTexture
	if tex != null and tex.get_size() == Vector2(w, h):
		tex.update(img)
	else:
		picture.texture = ImageTexture.create_from_image(img)
