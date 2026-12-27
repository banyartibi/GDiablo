extends Node

# R-5 panel manager (spec 2026-12-06-r5-remake-hud-design.md, decision 4): one left panel (character, quest log,
# spellbook or stash) and the right panel (inventory), open independently. Each local change pushes exactly one
# queued bridge action (set_ui_panels) and shows/hides the panel nodes; hidden panels stop their model topics
# themselves (visibility_changed -> HudModel.want). The engine's own changes (a level change closing the
# inventory, the stash object opening the stash) arrive through HudModel.panels_changed and are adopted, except
# while a push of ours has not been drained yet (the engine still reports the old state for a frame or two).

const LEFT_NONE := 0
const LEFT_CHARACTER := 1
const LEFT_QUESTS := 2
const LEFT_SPELLBOOK := 3
const LEFT_STASH := 4
const RIGHT_NONE := 0
const RIGHT_INVENTORY := 1
const PENDING_TIMEOUT_MS := 1000

signal changed(left: int, right: int)

var bridge = null
var left := LEFT_NONE
var right := RIGHT_NONE
var left_views := {}       # left id -> Control, or Callable(on: bool) for a view the old HUD still draws
var right_view: Control = null
var _pending := Vector2i(-1, -1)
var _pending_until := 0
var _engine := Vector2i(0, 0)   # last state the engine reported

func register_left(which: int, view) -> void:
	left_views[which] = view
	_show(view, which == left)

func toggle_left(which: int) -> void:
	_set_panels(LEFT_NONE if left == which else which, right)

func toggle_right(which: int) -> void:
	_set_panels(left, RIGHT_NONE if right == which else which)

func set_left(which: int) -> void:
	_set_panels(which, right)

func set_right(which: int) -> void:
	_set_panels(left, which)

## Both at once, in one push: a tab of the touch HUD.
func show_both(l: int, r: int) -> void:
	_set_panels(l, r)

func close_all() -> void:
	_set_panels(LEFT_NONE, RIGHT_NONE)

func any_open() -> bool:
	return left != LEFT_NONE or right != RIGHT_NONE

func _set_panels(l: int, r: int) -> void:
	if l == left and r == right:
		return
	left = l
	right = r
	if bridge != null and bridge.has_method("set_ui_panels"):
		bridge.set_ui_panels(l, r)
	_pending = Vector2i(l, r)
	_pending_until = Time.get_ticks_msec() + PENDING_TIMEOUT_MS
	_apply()

# HudModel.panels_changed: what the engine reports.
func on_engine_panels(l: int, r: int) -> void:
	_engine = Vector2i(l, r)
	if _pending.x >= 0:
		if _engine == _pending:
			_pending = Vector2i(-1, -1)
			return   # our own echo
		if Time.get_ticks_msec() <= _pending_until:
			return   # stale state from before the push
		_pending = Vector2i(-1, -1)   # the engine kept its own state: adopt it below
	if l == left and r == right:
		return
	left = l
	right = r
	_apply()

# Called every frame by the HUD root: a push the engine never echoed (it refused or changed it) times out and
# the engine's last report wins, so the HUD never shows a panel the engine has closed.
func tick() -> void:
	if _pending.x >= 0 and Time.get_ticks_msec() > _pending_until:
		on_engine_panels(_engine.x, _engine.y)

# Re-show the panel nodes for the current state (after the HUD hid them, e.g. back from the main menu).
func refresh() -> void:
	_apply()

func _apply() -> void:
	for which in left_views:
		_show(left_views[which], which == left)
	if right_view != null:
		right_view.visible = right == RIGHT_INVENTORY
	changed.emit(left, right)

func _show(view, on: bool) -> void:
	if view is Callable:
		view.call(on)
	elif view is Control:
		view.visible = on
