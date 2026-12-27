extends PanelContainer
## R-5b gold split / withdraw dialog with a typed amount (design decision 6): the prompt strings
## and the clamping mirror the engine's own — control.cpp:1372-1373 (ngettext split prompt) and
## qol/stash.cpp:712 (withdraw prompt). The engine still applies the value (Rule #8): Enter pushes
## gold_dialog_set_value + gold_dialog_confirm, Esc pushes gold_dialog_cancel; this panel only
## collects digits.
##
## Data rule: never reads the bridge; apply(info) receives the reader's dict as-is.

const UiTheme = preload("res://scripts/ui/ui_theme.gd")
const MAX_DIGITS := 10

signal confirm_requested
signal cancel_requested

var bridge = null
var prompt_label: Label
var input_label: Label
var confirm_button: Button
var cancel_button: Button

var _text := ""
var _max_gold := 0

func set_bridge(b) -> void:
	bridge = b

func _init() -> void:
	name = "GoldDialogPanel"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	add_theme_stylebox_override("panel", UiTheme.panel_style())

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("v_separation", 12)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	prompt_label = Label.new()
	prompt_label.custom_minimum_size = Vector2(420, 0)
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_override("font", UiTheme.font())
	prompt_label.add_theme_font_size_override("font_size", 16)
	prompt_label.add_theme_color_override("font_color", UiTheme.TEXT)
	prompt_label.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(prompt_label)

	var separator := ColorRect.new()
	separator.color = UiTheme.GOLD
	separator.custom_minimum_size = Vector2(0, 1)
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(separator)

	input_label = Label.new()
	input_label.name = "GoldInput"
	input_label.custom_minimum_size = Vector2(420, 48)
	input_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	input_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	input_label.add_theme_font_override("font", UiTheme.font())
	input_label.add_theme_font_size_override("font_size", 30)
	input_label.add_theme_color_override("font_color", UiTheme.GOLD_ACTIVE)
	input_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(input_label)

	var hint_label := Label.new()
	hint_label.text = "Enter confirms - Esc cancels"
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_override("font", UiTheme.font())
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.add_theme_color_override("font_color", UiTheme.KEY_TEXT)
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(hint_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("h_separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(buttons)

	confirm_button = Button.new()
	confirm_button.name = "GoldConfirm"
	confirm_button.text = "Confirm [Enter]"
	confirm_button.custom_minimum_size = Vector2(200, 38)
	confirm_button.focus_mode = Control.FOCUS_NONE
	confirm_button.add_theme_font_size_override("font_size", 16)
	confirm_button.pressed.connect(func(): confirm_requested.emit())
	buttons.add_child(confirm_button)

	cancel_button = Button.new()
	cancel_button.name = "GoldCancel"
	cancel_button.text = "Cancel [Esc]"
	cancel_button.custom_minimum_size = Vector2(200, 38)
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.add_theme_font_size_override("font_size", 16)
	cancel_button.pressed.connect(func(): cancel_requested.emit())
	buttons.add_child(cancel_button)

func apply(info: Dictionary) -> void:
	_max_gold = int(info.get("max", 0))
	var v := int(info.get("value", 0))
	_text = str(v) if v > 0 else ""
	prompt_label.text = _prompt_text(int(info.get("kind", 0)), _max_gold)
	_refresh()

## The engine's exact strings: the split prompt is control.cpp's ngettext (singular for 1), the
## withdraw prompt is stash.cpp's fixed sentence.
func _prompt_text(kind: int, max_gold: int) -> String:
	if kind == 2:
		return tr("How many gold pieces do you want to withdraw?")
	if max_gold == 1:
		return tr("You have 1 gold piece. How many do you want to remove?")
	return tr("You have %s gold pieces. How many do you want to remove?") % _format_number(max_gold)

func append_digit(d: int) -> void:
	if _text.length() >= MAX_DIGITS:
		return
	_text += str(d)
	_refresh()

func backspace() -> void:
	if _text.length() > 0:
		_text = _text.substr(0, _text.length() - 1)
	_refresh()

## The typed text for display and for the value pushed on confirm: above the maximum it shows the
## maximum (the engine clamps on set anyway — GoldDropSetInputValue / GoldWithdrawSetInputValue).
func current_text() -> String:
	if _text.is_empty():
		return ""
	var v := _text.to_int()
	if _max_gold > 0 and v > _max_gold:
		v = _max_gold
	return str(v)

func _refresh() -> void:
	input_label.text = current_text()

func _format_number(n: int) -> String:
	var s := str(n)
	var res := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		res = s[i] + res
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			res = "," + res
	return res