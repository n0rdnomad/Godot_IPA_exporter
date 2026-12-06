@tool
extends MarginContainer

const Service = preload("../core/export_service.gd")
const MobileView = preload("mobile_view.gd")
const Host = preload("../core/host_environment.gd")
var host := Host.detect()
var service: Node
var fields: Dictionary = {}
var orientation
var button: Button
var progress: ProgressBar
var status: Label
var log_view: TextEdit
var dialog: EditorFileDialog
var _mobile_view: Control
var _desktop_scroll: ScrollContainer
const SETTINGS_PATH := "res://.godot/ipa_exporter.cfg"

func _init() -> void:
	# Editor main screens are container children: anchors do not allocate space.
	# ScrollContainer hides its content minimum, so without EXPAND the panel
	# shrinks to its margins and the scroll viewport has zero height.
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if host.mobile:
		_build_mobile()
	else:
		_build_desktop()
	service = Service.new()
	add_child(service)
	service.progress_changed.connect(func(percent: float, message: String):
		progress.value = percent
		status.text = message)
	service.log_message.connect(_log)
	_load_settings()
	_log("Host: %s; export backend: %s" % [host.os, host.backend])
	if host.has("error"):
		_log(host.error)

func _build_mobile() -> void:
	_mobile_view = MobileView.new({
		"app_name": str(ProjectSettings.get_setting("application/config/name", "Game")),
		"runtime_template": Service.DEFAULT_RUNTIME
	})
	_mobile_view.browse_requested.connect(_browse)
	add_child(_mobile_view)
	fields = _mobile_view.fields
	orientation = _mobile_view.orientation
	button = _mobile_view.button
	button.pressed.connect(_export)
	progress = _mobile_view.progress
	status = _mobile_view.status
	log_view = _mobile_view.log_view
	resized.connect(_update_mobile_margins)
	_update_mobile_margins()

func _update_mobile_margins() -> void:
	var factor := clampf(get_theme_default_base_scale(), 0.75, 3.0)
	var horizontal := roundi(maxf(12 * factor, (size.x - 1040 * factor) * 0.5))
	for side in ["left", "right"]:
		add_theme_constant_override("margin_" + side, horizontal)
	for side in ["top", "bottom"]:
		add_theme_constant_override("margin_" + side, roundi(12 * factor))

func get_scroll_container() -> ScrollContainer:
	return _mobile_view.scroll if host.mobile else _desktop_scroll

func _build_desktop() -> void:
	for side in ["left", "top", "right", "bottom"]:
		add_theme_constant_override("margin_" + side, 20)
	var scroll := ScrollContainer.new()
	_desktop_scroll = scroll
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)
	var title := Label.new()
	title.text = "Godot IPA Exporter 0.3.2"
	title.add_theme_font_size_override("font_size", 26)
	column.add_child(title)
	var description := Label.new()
	description.text = "Local unsigned IPA · Godot 4.7.2 · %s · %s" % [host.os, host.backend]
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description)
	var grid := GridContainer.new()
	grid.columns = 1 if host.mobile else 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	_field(grid, "app_name", "App Name", str(ProjectSettings.get_setting("application/config/name", "Game")))
	_field(grid, "bundle_identifier", "Bundle Identifier", "com.example.game")
	_field(grid, "version", "Version", "1.0.0")
	_field(grid, "build_number", "Build Number", "1")
	_field(grid, "app_icon", "App Icon", "", "icon")
	var label := Label.new()
	label.text = "Screen Orientation"
	grid.add_child(label)
	orientation = OptionButton.new()
	for item in ["Portrait", "Landscape", "Sensor (all orientations)"]:
		orientation.add_item(item)
	grid.add_child(orientation)
	_field(grid, "runtime_template", "Runtime Template", Service.DEFAULT_RUNTIME, "runtime")
	_field(grid, "output_directory", "Output Directory", "res://build", "directory")
	var project_output := Button.new()
	project_output.text = "Use project build folder"
	project_output.pressed.connect(func(): fields.output_directory.text = "res://build")
	column.add_child(project_output)
	var hint := Label.new()
	hint.text = "The IPA is saved in the project build folder. Sign it with SideStore and test manually. In Xogot, copy runtime/icon files into the project before selecting them."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	button = Button.new()
	button.text = "Export Unsigned IPA"
	button.custom_minimum_size.y = 42
	button.pressed.connect(_export)
	column.add_child(button)
	progress = ProgressBar.new()
	progress.value = 0
	column.add_child(progress)
	status = Label.new()
	status.text = "Ready"
	column.add_child(status)
	log_view = TextEdit.new()
	log_view.editable = false
	log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_view.custom_minimum_size.y = 140
	column.add_child(log_view)
	dialog = EditorFileDialog.new()
	dialog.access = EditorFileDialog.ACCESS_RESOURCES if host.mobile else EditorFileDialog.ACCESS_FILESYSTEM
	add_child(dialog)

func _field(grid: GridContainer, key: String, caption: String, value: String, picker := "") -> void:
	var label := Label.new()
	label.text = caption
	grid.add_child(label)
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(row)
	var input := LineEdit.new()
	input.text = value
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields[key] = input
	row.add_child(input)
	if key == "app_icon":
		input.placeholder_text = "Project icon (automatic)"
		input.tooltip_text = "Leave empty to use Project Settings > Application > Config > Icon. A selected file overrides the project icon."
	if not picker.is_empty():
		var browse := Button.new()
		browse.text = "Browse…"
		browse.pressed.connect(_browse.bind(key, picker))
		row.add_child(browse)

func _browse(key: String, picker: String) -> void:
	if host.mobile:
		_mobile_view.open_picker(key, picker)
		return
	for connection in dialog.file_selected.get_connections():
		dialog.file_selected.disconnect(connection.callable)
	for connection in dialog.dir_selected.get_connections():
		dialog.dir_selected.disconnect(connection.callable)
	dialog.clear_filters()
	if picker == "directory":
		dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
		dialog.dir_selected.connect(func(path: String): fields[key].text = path, CONNECT_ONE_SHOT)
	else:
		dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		dialog.add_filter("*.zip", "Runtime ZIP") if picker == "runtime" else dialog.add_filter("*.png,*.jpg,*.jpeg,*.webp,*.svg", "App Icon")
		dialog.file_selected.connect(func(path: String): fields[key].text = path, CONNECT_ONE_SHOT)
	dialog.popup_centered_ratio(0.65)

func _export() -> void:
	if service.busy:
		return
	EditorInterface.save_all_scenes()
	var options := collect_options()
	var config := ConfigFile.new()
	for key in fields:
		options[key] = fields[key].text.strip_edges()
		config.set_value("export", key, options[key])
	config.set_value("export", "orientation", orientation.selected)
	config.save(SETTINGS_PATH)
	set_export_busy(true)
	progress.value = 0
	log_view.text = ""
	var result: Dictionary = await service.export_unsigned(options)
	if result.has("error"):
		status.text = "Export failed: " + str(result.error)
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		status.text = result.path
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if result.has("log_path"):
		_log("Saved log: " + result.log_path)
	set_export_busy(false)

func collect_options() -> Dictionary:
	var options := {"orientation": orientation.selected}
	for key in fields:
		options[key] = fields[key].text.strip_edges()
	return options

func set_export_busy(value: bool) -> void:
	button.disabled = value
	for key in fields:
		fields[key].editable = not value
	orientation.disabled = value
	if host.mobile:
		_mobile_view.set_busy(value)

func _log(message: String) -> void:
	log_view.text += "[%s] %s\n" % [Time.get_time_string_from_system(), message]
	log_view.set_caret_line(maxi(0, log_view.get_line_count() - 1))

func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	apply_saved_settings(config)

func apply_saved_settings(config: ConfigFile) -> void:
	for key in fields:
		fields[key].text = str(config.get_value("export", key, fields[key].text))
	if fields.output_directory.text == "res://build/ipa" or (host.mobile and not Host.validate_path(fields.output_directory.text, true).is_empty()):
		fields.output_directory.text = "res://build"
	orientation.select(clampi(int(config.get_value("export", "orientation", 0)), 0, 2))
