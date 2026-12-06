@tool
extends SceneTree
const ExportPanel = preload("../addons/ipa_exporter/ui/export_panel.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _frames(count := 6) -> void:
	for index in count:
		await process_frame

func _run() -> void:
	var surface := VBoxContainer.new()
	root.add_child(surface)
	var cases := [
		[Vector2(320, 568), 1.0, 1], [Vector2(390, 844), 1.0, 1], [Vector2(844, 390), 1.0, 2],
		[Vector2(768, 1024), 1.0, 2], [Vector2(1024, 768), 1.0, 2],
		[Vector2(844, 260), 1.0, 2],
		[Vector2(780, 1688), 2.0, 1], [Vector2(1688, 780), 2.0, 2]
	]
	for scenario in cases:
		var inherited := Theme.new()
		inherited.default_base_scale = scenario[1]
		inherited.default_font_size = roundi(14 * scenario[1])
		surface.theme = inherited
		surface.size = scenario[0]
		var panel := ExportPanel.new()
		panel.host.mobile = true
		surface.add_child(panel)
		await _frames()
		var view = panel._mobile_view
		var scroll := panel.get_scroll_container()
		_check(view.form_grid.columns == scenario[2], "Unexpected phone/tablet form columns")
		_check(panel.size.is_equal_approx(surface.size), "Panel lost editor container size")
		_check(scroll.size.y > 80 * scenario[1], "Form viewport collapsed")
		_check(panel.dialog == null, "Desktop file dialog exists in mobile UI")
		_check(not _has_popup(panel), "Mobile UI created a Window/Popup/OptionButton")
		_check(panel.fields.size() == 7, "Settings fields missing")
		_check(panel.button.size.y >= 44 * scenario[1], "Export touch target too small")
		_check(panel.get_global_rect().encloses(panel.button.get_global_rect()), "Export action is not on screen")
		for input in panel.fields.values():
			_check(input.size.y >= 44 * scenario[1], "Input touch target too small")
			_check(input.get_global_rect().position.x >= panel.global_position.x and input.get_global_rect().end.x <= panel.get_global_rect().end.x + 1, "Form overflows horizontally")
		for index in 3:
			panel.orientation.buttons[index].pressed.emit()
			_check(panel.collect_options().orientation == index, "Orientation payload changed")
			var pressed := 0
			for control in panel.orientation.buttons:
				pressed += int(control.button_pressed)
				_check(control.size.y >= 44 * scenario[1], "Orientation touch target too small")
			_check(pressed == 1, "Orientation selection is not mutually exclusive")
		_check(panel.orientation.buttons[2].text == "Device Orientation", "Device Orientation label missing")
		panel.set_export_busy(true)
		_check(panel.button.disabled and panel.orientation.disabled, "Export busy state not applied")
		for input in panel.fields.values():
			_check(not input.editable, "Field editable during export")
		panel.orientation.buttons[0].pressed.emit()
		_check(panel.orientation.selected == 2, "Disabled orientation changed")
		panel.set_export_busy(false)
		_check(not panel.button.disabled and not panel.orientation.disabled, "Busy state not restored")
		scroll.ensure_control_visible(panel.log_view)
		await _frames(3)
		_check(scroll.get_global_rect().intersects(panel.log_view.get_global_rect()), "Log is not scroll-accessible")
		_check(panel.get_global_rect().encloses(panel.button.get_global_rect()), "Export action scrolled off screen")
		# Rotate the same live panel, preserving the in-progress form and orientation.
		panel.fields.app_name.text = "Unsaved Name"
		surface.size = Vector2(scenario[0].y, scenario[0].x)
		await _frames()
		_check(panel.fields.app_name.text == "Unsaved Name" and panel.orientation.selected == 2, "Rotation reset form state")
		_check(panel.get_global_rect().encloses(panel.button.get_global_rect()), "Export action lost on rotation")
		print("MOBILE_UI_CASE_OK: size=", scenario[0], " scale=", scenario[1], " after_rotation_columns=", view.form_grid.columns)
		surface.remove_child(panel)
		panel.queue_free()
		await _frames(2)
	# Settings migration and inline file browser, using the same public controls.
	surface.theme = null
	surface.size = Vector2(390, 844)
	var mobile := ExportPanel.new()
	mobile.host.mobile = true
	surface.add_child(mobile)
	await _frames()
	var config := ConfigFile.new()
	var saved := {"app_name": "Saved Game", "bundle_identifier": "org.test.saved", "version": "2.3.4", "build_number": "9", "app_icon": "res://tests/hello_2d/texture.png", "runtime_template": mobile.Service.DEFAULT_RUNTIME, "output_directory": "res://build"}
	for key in saved:
		config.set_value("export", key, saved[key])
	for index in 3:
		config.set_value("export", "orientation", index)
		mobile.apply_saved_settings(config)
		var values := mobile.collect_options()
		for key in saved:
			_check(values[key] == saved[key], "Saved setting changed: " + key)
		_check(values.orientation == index, "Old orientation index was not restored")
	var light := Theme.new()
	light.set_color("base_color", "Editor", Color(0.95, 0.95, 0.95))
	surface.theme = light
	await _frames()
	_check(mobile._mobile_view._appearance == "light", "Host light theme was not applied")
	_check(mobile.fields.app_name.text == saved.app_name and mobile.orientation.selected == 2, "Theme change reset form state")
	mobile._browse("runtime_template", "runtime")
	await _frames()
	var picker = mobile._mobile_view.picker
	_check(picker.visible and not _has_popup(mobile), "Runtime picker used a popup")
	var selected := false
	for item in picker._items:
		if not item.directory and str(item.path).ends_with(".runtime.zip"):
			picker._activate(item)
			selected = true
			break
	_check(selected and not picker.visible, "Included runtime not selectable")
	mobile._browse("app_icon", "icon")
	await _frames()
	_check(not picker._items.is_empty(), "Icon picker did not find project icons")
	var reset_icon_found := false
	for child in mobile._mobile_view._field_boxes.app_icon.get_children():
		if child is Button and child.text == "Use Project Icon":
			reset_icon_found = true
			child.pressed.emit()
	_check(reset_icon_found, "Project icon reset button missing")
	_check(mobile.fields.app_icon.text.is_empty() and mobile.collect_options().app_icon.is_empty(), "Project icon reset must preserve automatic mode")
	for item in picker._items:
		if not item.directory:
			_check(str(item.path).get_extension() in ["png", "jpg", "jpeg", "webp", "svg"], "Icon filter exposed an unsupported file")
	var previous: String = picker.current_directory
	picker.navigate("/Users/outside-project")
	_check(picker.current_directory == previous, "Picker escaped sandbox roots")
	mobile._browse("output_directory", "directory")
	picker.navigate("res://build")
	picker.choose_button.pressed.emit()
	_check(mobile.fields.output_directory.text == "res://build" and not picker.visible, "Directory selection failed")
	mobile.set_export_busy(true)
	_check(not picker.visible, "Picker remained active while exporting")
	mobile.set_export_busy(false)
	surface.remove_child(mobile)
	mobile.queue_free()
	await _frames(2)
	# Desktop retains its dropdown and editor file dialog.
	var desktop := ExportPanel.new()
	desktop.host.mobile = false
	surface.size = Vector2(1100, 800)
	surface.add_child(desktop)
	await _frames()
	_check(desktop.orientation is OptionButton and desktop.dialog is EditorFileDialog, "Desktop controls were replaced")
	_check(desktop.orientation.item_count == 3, "Desktop orientation items changed")
	_check(desktop.fields.app_icon.placeholder_text == "Project icon (automatic)", "Desktop automatic icon hint missing")
	surface.remove_child(desktop)
	desktop.queue_free()
	surface.queue_free()
	if failures.is_empty():
		print("MOBILE_UI_CHECKS_OK: ", checks, " checks, responsive layouts, inline controls, persistence, desktop compatibility")
		quit(0)
	else:
		for failure in failures:
			printerr("MOBILE_UI_FAILURE: ", failure)
		quit(1)

func _has_popup(node: Node) -> bool:
	for child in node.get_children():
		if child is Window or child is OptionButton or _has_popup(child):
			return true
	return false

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
