extends Node

## Shows the engine's error messages (DiabloBridge.take_fatal_error()) as a dialog, one at a time. After most of them
## the engine asks to quit, and bridge_receiver.gd does that once the player has closed the dialog. After the others
## (a language whose fonts.mpq is missing falls back to English) the game goes on.

var bridge = null

var _dialog: AcceptDialog = null


## Call once per frame. True while a dialog is up: the caller then does nothing else in that frame.
func poll() -> bool:
	if _dialog != null:
		return true
	if bridge == null or not bridge.has_method("take_fatal_error"):
		return false
	var text := String(bridge.take_fatal_error())
	if text.is_empty():
		return false
	push_error("Engine error: " + text)
	_dialog = AcceptDialog.new()
	_dialog.title = "Diablo: Definitive Edition"
	_dialog.dialog_text = text
	_dialog.confirmed.connect(_close)
	_dialog.canceled.connect(_close)
	add_child(_dialog)
	_dialog.popup_centered()
	return true


func _close() -> void:
	if _dialog == null:
		return
	_dialog.queue_free()
	_dialog = null
