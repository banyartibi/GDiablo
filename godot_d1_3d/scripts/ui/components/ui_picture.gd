extends TextureRect
## A picture that is brought to the size it is shown in and then drawn as it is: sharp on every screen, where the nearest
## point of a much larger one would flicker and a blurred one would be soft.

const IconProvider = preload("res://scripts/ui/icon_provider.gd")

var trim := false:               # without the empty room round the thing
	set(on):
		trim = on
		_fit()
var icon: Texture2D = null:      # as it was given
	set(tex):
		icon = tex
		_fit()


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit)


func _fit() -> void:
	texture = IconProvider.fitted(icon, size, trim)
