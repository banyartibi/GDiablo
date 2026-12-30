extends SceneTree

# Floor items where the engine draws them (plan item 78): FloorItemPlacement against DevilutionX DrawItem()
# (frame bottom-left at targetBufferPosition.x - (w - 64) / 2, bottom on the cell's south vertex) and
# AddItemToLabelQueue() (label bottom 4 px above the frame top, centred on the art). Engine-free.

const P = preload("res://scripts/floor_item_placement.gd")

var _failed := false

func _check(got, want, msg: String) -> void:
	if got != want:
		print("FAIL: %s: got %s, expected %s" % [msg, str(got), str(want)])
		_failed = true

func _initialize() -> void:
	# The engine's frame left edge: targetBufferPosition is the cell's left x, the cell centre is 32 px right of it.
	_check(P.frame_left(96), -48.0, "96 px frame left edge")
	_check(P.frame_left(64), -32.0, "64 px frame left edge")
	_check(P.frame_left(97), -48.0, "odd width: C++ int division")

	# 1x raster cropped to the art: a 96x160 gold frame whose art is at (36, 133) 24x14 sits 13..27 px above the south
	# vertex (on the cell, whose centre is 16 px up), 12 px left of the cell centre.
	var off := P.sprite_offset(Vector2(96, 160), Rect2(36, 133, 24, 14))
	_check(off, Vector2(-12, -27), "cropped 1x art offset")
	# the art's bottom edge: offset.y + height
	_check(off.y + 14.0, -13.0, "art bottom above the south vertex")

	# The whole frame: bottom-centred on the vertex.
	_check(P.sprite_offset(Vector2(96, 160), Rect2(0, 0, 96, 160)), Vector2(-48, -160), "whole frame offset")

	# Its light (plan item 164) comes out of the art's middle, 20 px above the vertex.
	_check(P.middle(Vector2(96, 160), Rect2(36, 133, 24, 14)), Vector2(0, -20), "middle of the gold art")

	# Labels (plan item 79): LABEL_GAP above the visible art's top, centred on the art. The 96x160 gold frame with art
	# at (36,133) 24x14: art top 27 px above the vertex, label bottom 30 px above (was 164: a 134 px gap, now 3).
	_check(P.label_anchor(Vector2(96, 160), Rect2(36, 133, 24, 14)), Vector2(0, -30), "label over cropped gold art")
	_check(P.label_anchor(Vector2(96, 128), Rect2(10, 100, 20, 20)), Vector2(-28, -31), "art left of centre")

	print("FAIL: floor item placement" if _failed else "PASS: floor item placement")
	quit(1 if _failed else 0)
