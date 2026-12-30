extends RefCounted

## Floor items where the engine draws them (plan item 78). Pure functions, engine-free (test_floor_item_placement.gd).
##
## DevilutionX `DrawItem()` (scrollrt.cpp) draws the item's whole animation frame with its bottom-left corner at
## (targetBufferPosition.x - CalculateWidth2(w), targetBufferPosition.y): the frame's bottom edge on the cell's south
## vertex, centred on the cell (CalculateWidth2(w) = (w - 64) / 2). The item art sits near the bottom of a tall,
## mostly transparent frame (96x160), so the item rests on the cell. `AddItemToLabelQueue()` (qol/itemlabels.cpp)
## puts the name label's bottom 4 px above the frame's top edge, centred on the art's horizontal extent.
##
## In the 2.5D view a floor item's node stands on the cell's south vertex: ((x - y) * 32, (x + y) * 16 + 16). Until
## 2026-12-15 the cropped sprite was centred on that node, so every floor item sat about half a cell too low.

## Left edge of a `frame_w` px wide engine frame, relative to the cell's south vertex (engine px, C++ int division).
static func frame_left(frame_w: int) -> float:
	return -32.0 - float((frame_w - 64) / 2)

## The Sprite2D offset (centered = false) for a texture that holds `used_rect` of an engine frame of `frame_size`
## px; the texture is cropped to the art, or is the whole frame.
static func sprite_offset(frame_size: Vector2, used_rect: Rect2) -> Vector2:
	return Vector2(frame_left(int(round(frame_size.x))) + used_rect.position.x, used_rect.position.y - frame_size.y)

## The middle of the art in the same terms: there its light stands (plan item 164).
static func middle(frame_size: Vector2, used_rect: Rect2) -> Vector2:
	return sprite_offset(frame_size, used_rect) + used_rect.size * 0.5

## Gap between the visible art's top and the label's bottom edge, world px (plan item 79).
const LABEL_GAP := 3.0

## The label's anchor relative to the cell's south vertex, in world px: x is the label's centre, y its bottom edge.
## Plan item 79: anchored to the VISIBLE art's top, not the frame's (the frame is 96x160 with the art near the bottom,
## so the engine's "4 px above the frame" floated the label ~130 px over the item). `frame_size_world` is the frame
## and `used_rect_world` the art's crop inside it, both in world px.
static func label_anchor(frame_size_world: Vector2, used_rect_world: Rect2) -> Vector2:
	var cx := used_rect_world.position.x + used_rect_world.size.x * 0.5
	return Vector2(frame_left(int(round(frame_size_world.x))) + cx, used_rect_world.position.y - frame_size_world.y - LABEL_GAP)
