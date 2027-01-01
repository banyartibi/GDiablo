extends RefCounted

## Which rows about the picture the settings show, and in which order: only those that do something in the look on screen (plan
## item 144, owner 2026-12-28). One answer for the PC's two pages and the phone's. The ids are the engine's keys in diablo.ini and
## our own names.

const Upscaler3D = preload("res://scripts/platform/upscaler_3d.gd")

const ORDER := ["look", "Upscaler Mode", "upscaler", "quality_3d", "mist", "Definitive Effects", "Soft Torchlight", "Surface Relief Mode",
	"Wet Floor", "Atmospheric Fog", "Color Profile", "HDR Glow Level", "map"]


## `upscaler`: the 3D picture's (upscaler_3d.gd), below 0 where there is none to choose.
static func shows(id: String, definitive: bool, effects: bool, upscaler := -1) -> bool:
	match id:
		"Upscaler Mode":               # smooths the 1996 pixels
			return not definitive
		"Soft Torchlight", "Surface Relief Mode", "Wet Floor":
			return not definitive and effects
		"mist":
			return definitive
		"upscaler":
			return definitive and upscaler >= 0
		"quality_3d":
			return definitive and upscaler == Upscaler3D.FSR2
	return true
