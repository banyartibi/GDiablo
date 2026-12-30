extends RefCounted

## Where the thing on the mouse comes to lie in the bag or in the stash (plan item 162): its picture hangs on the mouse by its
## middle, and it takes the cells that it covers most. The engine did that from the mouse's place in the cell (inv.cpp,
## FindTargetSlotUnderItemCursor); from here it is only told a cell, so a thing two cells wide or high came to lie a cell too far
## left or up in the bag, and too far right or down in the stash, in half of all clicks.


## Its size in cells. (0, 0): nothing on the mouse, or gold, which goes where it finds room.
static func cells(bridge: Object) -> Vector2i:
	if bridge == null or not bridge.has_method("get_player_hold_item") or not bridge.has_method("has_held_item") or not bridge.has_held_item():
		return Vector2i.ZERO
	var it: Dictionary = bridge.get_player_hold_item()
	return Vector2i(int(it.get("cell_w", 1)), int(it.get("cell_h", 1))) if not it.is_empty() else Vector2i.ZERO


## Its top left cell. `at`: the mouse, counted in cells from the grid's corner. Never over the edge.
static func corner(at: Vector2, size: Vector2i, grid: Vector2i) -> Vector2i:
	return Vector2i((at - Vector2(size) / 2.0 + Vector2(0.5, 0.5)).floor()).clamp(Vector2i.ZERO, grid - size)


## The mouse in cells, from the slot that was clicked and the place in it.
static func place_of(slot: Control, first: Control, next_row: Control) -> Vector2:
	var pitch := next_row.position - first.position       # one cell to the right and one down
	return (slot.position + slot.pressed_at - first.position + (pitch - first.size) / 2.0) / pitch


## The cell to tell the bag: a click on its middle puts the thing there (of two cells in a thing's middle the second).
static func middle(from: Vector2i, size: Vector2i) -> Vector2i:
	return from + size / 2
