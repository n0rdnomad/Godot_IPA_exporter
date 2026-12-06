@tool
extends Node
## Local gesture fallback for Xogot. Does not change project input settings.
## ScrollContainer relies on mouse emulation/touchscreen detection; Xogot can
## forward raw touch events or mouse events which child controls consume.
var scroll: ScrollContainer
var nested: Array[Control] = []
var ui_scale := 1.0
var _source := ""
var _finger := -1
var _start := Vector2.ZERO
var _last := Vector2.ZERO
var _dragging := false
var _targets: Array[Control] = []
var _velocity := 0.0
var _last_time := 0
var _touch_mouse_until := 0

func _input(event: InputEvent) -> void:
	if not is_instance_valid(scroll) or not scroll.is_visible_in_tree():
		_cancel()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _source.is_empty():
				_begin(event.position, "touch", event.index)
		elif _source == "touch" and event.index == _finger:
			_finish(event.canceled)
			# Let the original GUI recipient receive release and clear its state.
			_touch_mouse_until = Time.get_ticks_msec() + 150
	elif event is InputEventScreenDrag:
		if _source == "touch" and event.index == _finger:
			_move(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if _source == "touch" or Time.get_ticks_msec() < _touch_mouse_until:
			return
		if event.pressed:
			_begin(event.position, "mouse", -1)
		elif _source == "mouse":
			_finish(event.canceled)
	elif event is InputEventMouseMotion:
		if _source == "mouse" and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_move(event.position)
		elif _source == "touch" and _dragging:
			get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture and _source.is_empty():
		if not is_zero_approx(event.delta.y):
			_begin(event.position, "pan", -1)
			if _source == "pan":
				scroll.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
				# Same units as Godot ScrollContainer's native pan gesture.
				var target := _targets[0]
				var unit := float(target.get_line_height()) if target is TextEdit else 1.0
				_scroll_by(_bar(target).page * unit * event.delta.y / 8.0)
				scroll.propagate_notification(Control.NOTIFICATION_SCROLL_END)
				_source = ""
				get_viewport().set_input_as_handled()

func _begin(position: Vector2, source: String, finger: int) -> void:
	_velocity = 0.0
	if not _inside(scroll, position) or _on_scrollbar(scroll, position):
		return
	_targets.clear()
	for control in nested:
		if is_instance_valid(control) and _inside(control, position):
			if _on_scrollbar(control, position):
				return
			_targets.append(control)
	_targets.append(scroll)
	_source = source
	_finger = finger
	_start = position
	_last = position
	_last_time = Time.get_ticks_usec()
	_dragging = false

func _move(position: Vector2) -> void:
	var distance := position - _start
	if not _dragging:
		# Horizontal gestures remain available for editing text.
		if absf(distance.y) < 10.0 * ui_scale or absf(distance.y) <= absf(distance.x):
			return
		_dragging = true
		# Godot's own scroll cancellation prevents a swipe on a button from
		# changing orientation or activating a file/folder on release.
		scroll.propagate_notification(Control.NOTIFICATION_SCROLL_BEGIN)
	var now := Time.get_ticks_usec()
	var seconds := maxf(float(now - _last_time) / 1000000.0, 1.0 / 120.0)
	var movement := _last.y - position.y
	var moved := _scroll_by(movement)
	_velocity = clampf(moved / seconds, -2200.0 * ui_scale, 2200.0 * ui_scale)
	_last = position
	_last_time = now
	get_viewport().set_input_as_handled()

func _finish(canceled: bool) -> void:
	if _dragging:
		scroll.propagate_notification(Control.NOTIFICATION_SCROLL_END)
	if canceled or not _dragging or Time.get_ticks_usec() - _last_time > 120000:
		_velocity = 0.0
	_source = ""
	_finger = -1
	_dragging = false

func _cancel() -> void:
	if not _source.is_empty():
		_finish(true)
	_velocity = 0.0

func _process(delta: float) -> void:
	if not is_instance_valid(scroll) or not scroll.is_visible_in_tree():
		_cancel()
		return
	if not _source.is_empty() or is_zero_approx(_velocity):
		return
	var movement := _velocity * minf(delta, 0.05)
	var moved := _scroll_by(movement)
	_velocity = move_toward(_velocity, 0.0, 6500.0 * ui_scale * delta)
	if absf(moved) < 0.01:
		_velocity = 0.0

func _scroll_by(pixels: float) -> float:
	var remaining := pixels
	for control in _targets:
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			continue
		var bar := _bar(control)
		var unit := float(control.get_line_height()) if control is TextEdit else 1.0
		var before := bar.value
		bar.value = clampf(before + remaining / unit, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))
		remaining -= (bar.value - before) * unit
		if absf(remaining) < 0.01:
			break
	return pixels - remaining

func _bar(control: Control) -> VScrollBar:
	return control.get_v_scroll_bar()

func _on_scrollbar(control: Control, position: Vector2) -> bool:
	return _inside(_bar(control), position) or _inside(control.get_h_scroll_bar(), position)

func _inside(control: Control, position: Vector2) -> bool:
	if not control.is_visible_in_tree():
		return false
	var local := control.get_global_transform_with_canvas().affine_inverse() * position
	return Rect2(Vector2.ZERO, control.size).has_point(local)
