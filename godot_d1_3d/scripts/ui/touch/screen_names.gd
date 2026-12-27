extends CanvasLayer

## The names of townsmen and of things on the floor, on a phone (plan item 88, stage 5). They lie on the screen itself and not in
## the game view, which at Low has half of the screen's lines: a name is sharp at every quality. Over the picture, under the controls.

const SHADER := preload("res://shaders/view_name.gdshader")

var material := ShaderMaterial.new()
var _names := Node2D.new()


func _init() -> void:
	name = "ScreenNames"
	layer = 1
	material.shader = SHADER
	_names.y_sort_enabled = true      # of two that overlap the nearer one is on top
	add_child(_names)


func take(label: Label) -> void:
	label.material = material
	_names.add_child(label)


## As bright as the picture under them: `pass_` is the brightness pass's material.
func follow(pass_: ShaderMaterial) -> void:
	for p in ["brightness", "gamma", "color_profile", "is_town"]:
		var v = pass_.get_shader_parameter(p)
		if v != null and material.get_shader_parameter(p) != v:
			material.set_shader_parameter(p, v)
