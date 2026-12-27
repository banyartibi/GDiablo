extends RefCounted

## Gives every finger to exactly one part of the touch HUD, from the moment it comes down until it lifts.

## In the order they are asked; the first one hit gets the finger.
var parts: Array = []

var _held := {}   # finger -> its part; null: does nothing until it is lifted


## True when the finger belongs to the touch HUD.
func down(finger: int, at: Vector2) -> bool:
	_held.erase(finger)       # the system may have kept its lifting to itself
	for part in parts:
		if not part.visible or not part.hit(at):
			continue
		if part in _held.values():
			if part.shares:
				continue
			_held[finger] = null
		else:
			_held[finger] = part
			part.press(at)
		return true
	return false


func move(finger: int, at: Vector2) -> bool:
	if not _held.has(finger):
		return false
	if _held[finger] != null:
		_held[finger].drag(at)
	return true


func up(finger: int, at: Vector2) -> bool:
	if not _held.has(finger):
		return false
	var part = _held[finger]
	_held.erase(finger)
	if part != null:
		part.release(at)
	return true


## The finger does nothing until it is lifted.
func swallow(finger: int) -> void:
	_held[finger] = null


## A part that is gone lets go of its finger, which is dead until it lifts.
func release_hidden() -> void:
	for finger in _held:
		var part = _held[finger]
		if part != null and not part.visible:
			_held[finger] = null
			part.cancel()


## Nothing is held any more; fingers still on the glass are dead until they lift.
func release_all() -> void:
	for finger in _held:
		var part = _held[finger]
		_held[finger] = null
		if part != null:
			part.cancel()
