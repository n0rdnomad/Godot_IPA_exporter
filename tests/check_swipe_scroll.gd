@tool
extends SceneTree
## Exercise the viewport input pipeline, not direct handler/signal calls.
const ExportPanel = preload("../addons/ipa_exporter/ui/export_panel.gd")
var failures: Array[String] = []
var checks := 0
var activations := 0

func _initialize() -> void:
	_run.call_deferred()

func _frames(count := 3) -> void:
	for index in count:
		await process_frame

func _send(event: InputEvent) -> void:
	root.push_input(event, true)
	await _frames(1)

func _touch(position: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	await _send(event)

func _touch_drag(position: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 0
	event.position = position
	event.relative = relative
	await _send(event)

func _mouse(position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	await _send(event)

func _mouse_drag(position: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	await _send(event)

func _swipe(start: Vector2, movement: Vector2, mouse := false, canceled := true) -> void:
	if mouse:
		await _mouse(start, true)
	else:
		await _touch(start, true)
	for index in range(1, 5):
		var position := start + movement * float(index) / 4.0
		if mouse:
			await _mouse_drag(position, movement / 4.0)
		else:
			await _touch_drag(position, movement / 4.0)
	if mouse:
		await _mouse(start + movement, false)
	else:
		await _touch(start + movement, false, canceled)
	await _frames()

func _run() -> void:
	for scale_value in [1.0, 2.0]:
		root.size = Vector2i(Vector2(390, 844) * scale_value)
		var surface := VBoxContainer.new()
		surface.size = Vector2(390, 844) * scale_value
		var ui_theme := Theme.new()
		ui_theme.default_base_scale = scale_value
		surface.theme = ui_theme
		root.add_child(surface)
		var panel := ExportPanel.new()
		panel.host.mobile = true
		surface.add_child(panel)
		await _frames(8)
		var view = panel._mobile_view
		var scroll: ScrollContainer = view.scroll
		var bar := scroll.get_v_scroll_bar()
		var point: Vector2 = scroll.global_position + Vector2(60, 280) * scale_value
		await _swipe(point, Vector2(0, -150) * scale_value)
		_check(scroll.scroll_vertical >= 140 * scale_value, "Raw touch did not scroll form")
		var before := scroll.scroll_vertical
		await _swipe(point - Vector2(0, 150) * scale_value, Vector2(0, 100) * scale_value)
		_check(scroll.scroll_vertical < before - 90 * scale_value, "Reverse swipe did not scroll up")
		# Xogot can also forward touches as mouse events without a touchscreen flag.
		await create_timer(0.16).timeout
		before = scroll.scroll_vertical
		await _swipe(point, Vector2(0, -150) * scale_value, true)
		_check(scroll.scroll_vertical > before + 140 * scale_value, "Forwarded mouse drag did not scroll form")
		# Start on a real orientation button: drag cancels its pending action.
		var choice: Button = panel.orientation.buttons[2]
		scroll.scroll_vertical += roundi(choice.global_position.y - scroll.global_position.y - 180 * scale_value)
		await _frames()
		var center := choice.get_global_rect().get_center()
		var selected: int = panel.orientation.selected
		before = scroll.scroll_vertical
		await _swipe(center, Vector2(0, -120) * scale_value)
		_check(panel.orientation.selected == selected, "Swipe accidentally changed orientation")
		_check(scroll.scroll_vertical > before + 110 * scale_value, "Swipe starting on button was swallowed")
		scroll.scroll_vertical -= 120 * scale_value
		await _frames()
		center = choice.get_global_rect().get_center()
		await _touch(center, true)
		await _touch(center, false)
		_check(panel.orientation.selected == 2, "Short touch no longer selects orientation")
		# A second, emulated mouse stream must not scroll twice or click.
		before = scroll.scroll_vertical
		await _touch(center, true)
		await _mouse(center, true)
		await _touch_drag(center - Vector2(0, 60) * scale_value, Vector2(0, -60) * scale_value)
		await _mouse_drag(center - Vector2(0, 60) * scale_value, Vector2(0, -60) * scale_value)
		await _touch(center - Vector2(0, 60) * scale_value, false, true)
		await _mouse(center - Vector2(0, 60) * scale_value, false)
		_check(absf(scroll.scroll_vertical - before - 60 * scale_value) < 3, "Touch and mouse streams scrolled twice")
		_check(panel.orientation.selected == 2, "Emulated release clicked orientation")
		# Vertical drag on a LineEdit scrolls, horizontal editing remains available.
		scroll.scroll_vertical = 0
		await _frames()
		center = panel.fields.app_name.get_global_rect().get_center()
		var original_text: String = panel.fields.app_name.text
		before = scroll.scroll_vertical
		await _swipe(center, Vector2(70, 0) * scale_value)
		_check(scroll.scroll_vertical == before, "Horizontal text gesture scrolled form")
		await _swipe(center, Vector2(0, -100) * scale_value)
		_check(scroll.scroll_vertical >= 90 * scale_value, "Vertical drag on input was swallowed")
		_check(panel.fields.app_name.text == original_text, "Swipe edited field text")
		before = scroll.scroll_vertical
		var pan := InputEventPanGesture.new()
		pan.position = point
		pan.delta = Vector2(0, 1)
		await _send(pan)
		_check(scroll.scroll_vertical > before, "Pan gesture was swallowed by a child control")
		# Footer is outside gesture surface and still receives ordinary taps.
		for connection in panel.button.pressed.get_connections():
			panel.button.pressed.disconnect(connection.callable)
		panel.button.pressed.connect(func(): activations += 1)
		center = panel.button.get_global_rect().get_center()
		await _touch(center, true)
		await _touch(center, false)
		_check(activations == int(scale_value), "Export footer tap was swallowed")
		_check(view.swipe._source.is_empty(), "Footer captured a form gesture")
		# Independent log scroll, then hand off at its boundary to the form.
		panel.log_view.text = "Log line\n".repeat(100)
		scroll.ensure_control_visible(panel.log_view)
		await _frames()
		center = panel.log_view.get_global_rect().get_center()
		before = scroll.scroll_vertical
		await _swipe(center, Vector2(0, -80) * scale_value)
		_check(panel.log_view.get_v_scroll_bar().value > 0, "Log did not scroll independently")
		_check(scroll.scroll_vertical == before, "Form moved before log reached boundary")
		var log_bar := panel.log_view.get_v_scroll_bar()
		log_bar.value = log_bar.max_value - log_bar.page
		scroll.scroll_vertical -= 60 * scale_value
		await _frames()
		center = panel.log_view.get_global_rect().get_center()
		before = scroll.scroll_vertical
		await _swipe(center, Vector2(0, -40) * scale_value)
		_check(scroll.scroll_vertical > before + 30 * scale_value, "Log boundary did not hand remaining swipe to form")
		# File list uses the same gesture router, without activating an entry.
		view.open_picker("runtime_template", "runtime")
		await _frames()
		var picker = view.picker
		for child in picker.entries.get_children():
			picker.entries.remove_child(child)
			child.queue_free()
		for index in 30:
			var entry := Button.new()
			entry.text = "Test Runtime %d" % index
			entry.custom_minimum_size.y = 46 * scale_value
			entry.pressed.connect(func(): activations += 100)
			picker.entries.add_child(entry)
		scroll.ensure_control_visible(picker.list_scroll)
		await _frames(6)
		center = picker.list_scroll.get_global_rect().get_center()
		before = scroll.scroll_vertical
		await _swipe(center, Vector2(0, -80) * scale_value)
		_check(picker.list_scroll.scroll_vertical >= 70 * scale_value, "File picker did not swipe-scroll")
		_check(scroll.scroll_vertical == before, "Form moved instead of file list")
		_check(activations == int(scale_value), "Swipe activated a file entry")
		picker.hide()
		# No overshoot; a new press stops inertia immediately.
		scroll.scroll_vertical = 0
		await _frames()
		await _swipe(point, Vector2(0, -150) * scale_value, false, false)
		_check(view.swipe._velocity > 0, "Swipe release did not start inertia")
		await _touch(point, true)
		_check(is_zero_approx(view.swipe._velocity), "New touch did not stop inertia")
		await _touch(point, false, true)
		scroll.scroll_vertical = roundi(bar.max_value - bar.page - 10)
		await _frames()
		await _swipe(point, Vector2(0, -200) * scale_value)
		_check(bar.value <= bar.max_value - bar.page, "Swipe overshot bottom")
		scroll.scroll_vertical = 0
		await _frames()
		await _swipe(point, Vector2(0, 200) * scale_value)
		_check(scroll.scroll_vertical == 0, "Swipe overshot top")
		print("SWIPE_INPUT_CASE_OK: scale=", scale_value)
		surface.queue_free()
		await _frames()
	var report := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "input_pipeline": "Viewport.push_input", "physical_xogot_test": "pending user check"}
	var file := FileAccess.open("res://build/swipe-input-report.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ") + "\n")
	if failures.is_empty():
		print("SWIPE_INPUT_CHECKS_OK: ", checks)
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)
