@tool
extends VBoxContainer
## Inline radio buttons; selected indices intentionally match the existing exporter.
signal item_selected(index: int)
const OPTIONS := ["Portrait", "Landscape", "Device Orientation"]
var selected := 0
var disabled := false:
	set(value):
		disabled = value
		for control in buttons:
			control.disabled = value
var buttons: Array[Button] = []
var choices: GridContainer
var _ui_scale := 1.0

func _ready() -> void:
	choices = GridContainer.new()
	choices.columns = 1
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(choices)
	var group := ButtonGroup.new()
	for index in OPTIONS.size():
		var control := Button.new()
		control.text = OPTIONS[index]
		control.toggle_mode = true
		control.button_group = group
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.clip_text = true
		control.pressed.connect(_choose.bind(index))
		choices.add_child(control)
		buttons.append(control)
	resized.connect(_layout)
	set_ui_scale(_ui_scale)
	select(selected)

func select(index: int) -> void:
	selected = clampi(index, 0, OPTIONS.size() - 1)
	for item in buttons.size():
		buttons[item].set_pressed_no_signal(item == selected)

func set_ui_scale(value: float) -> void:
	_ui_scale = value
	if choices == null:
		return
	choices.add_theme_constant_override("h_separation", roundi(8 * value))
	choices.add_theme_constant_override("v_separation", roundi(8 * value))
	for control in buttons:
		control.custom_minimum_size.y = 48 * value
	_layout()

func _choose(index: int) -> void:
	if disabled:
		return
	select(index)
	item_selected.emit(selected)

func _layout() -> void:
	if choices:
		choices.columns = 3 if size.x >= 620 * _ui_scale else 1
