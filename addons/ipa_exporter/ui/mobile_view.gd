@tool
extends VBoxContainer
## Touch-first presentation only. All export data stays in the existing panel/service.
signal browse_requested(key: String, kind: String)
const OrientationSelector = preload("orientation_selector.gd")
const PathPicker = preload("inline_path_picker.gd")
const SwipeScroll = preload("swipe_scroll.gd")
var fields: Dictionary = {}
var orientation: Control
var button: Button
var progress: ProgressBar
var status: Label
var log_view: TextEdit
var scroll: ScrollContainer
var picker: PanelContainer
var form_grid: GridContainer
var page: VBoxContainer
var _defaults: Dictionary
var _field_boxes: Dictionary = {}
var _buttons: Array[Button] = []
var _cards: Array[PanelContainer] = []
var _headings: Array[Label] = []
var _picker_key := ""
var ui_scale := 1.0
var _appearance := ""
var swipe: Node

func _init(defaults: Dictionary = {}) -> void:
	_defaults = defaults
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

func _ready() -> void:
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	page = VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page)
	var title := Label.new()
	title.text = "IPA Exporter"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_headings.append(title)
	page.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Create an unsigned IPA on this device."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(subtitle)
	var app := _card("App Details")
	form_grid = GridContainer.new()
	form_grid.columns = 1
	app.add_child(form_grid)
	_field(form_grid, "app_name", "App Name", str(_defaults.get("app_name", "Game")))
	_field(form_grid, "bundle_identifier", "Bundle Identifier", "com.example.game")
	_field(form_grid, "version", "Version", "1.0.0")
	_field(form_grid, "build_number", "Build Number", "1")
	fields.version.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	fields.build_number.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	fields.bundle_identifier.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	var display := _card("Screen Orientation")
	orientation = OrientationSelector.new()
	display.add_child(orientation)
	var orientation_hint := Label.new()
	orientation_hint.text = "Device Orientation follows how the device is held."
	orientation_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	display.add_child(orientation_hint)
	var files := _card("Files & Output")
	_field(files, "app_icon", "App Icon", "", "icon")
	fields.app_icon.placeholder_text = "Project icon (automatic)"
	fields.app_icon.tooltip_text = "Leave empty to use Project Settings > Application > Config > Icon. A selected file overrides the project icon."
	var clear_icon := _button("Use Project Icon")
	clear_icon.pressed.connect(func(): fields.app_icon.text = "")
	_field_boxes.app_icon.add_child(clear_icon)
	_field(files, "runtime_template", "Runtime Template", str(_defaults.get("runtime_template", "")), "runtime")
	var default_runtime := _button("Use Included Runtime")
	default_runtime.pressed.connect(func(): fields.runtime_template.text = str(_defaults.get("runtime_template", "")))
	_field_boxes.runtime_template.add_child(default_runtime)
	_field(files, "output_directory", "Output Directory", "res://build", "directory")
	var project_output := _button("Use Project build Folder")
	project_output.pressed.connect(func(): fields.output_directory.text = "res://build")
	_field_boxes.output_directory.add_child(project_output)
	var file_hint := Label.new()
	file_hint.text = "Choose files stored in your project or app storage. The IPA and export log are saved in the project build folder by default."
	file_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	files.add_child(file_hint)
	picker = PathPicker.new()
	files.add_child(picker)
	picker.path_selected.connect(_path_selected)
	var logs := _card("Export Log")
	log_view = TextEdit.new()
	log_view.editable = false
	log_view.context_menu_enabled = false
	log_view.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	logs.add_child(log_view)
	var signing := Label.new()
	signing.text = "Sign the exported IPA with SideStore, then test it on your device."
	signing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(signing)
	# The export action stays reachable while the form and log scroll independently.
	var footer := PanelContainer.new()
	_cards.append(footer)
	add_child(footer)
	var actions := VBoxContainer.new()
	footer.add_child(actions)
	button = _button("Export Unsigned IPA")
	actions.add_child(button)
	progress = ProgressBar.new()
	progress.value = 0
	actions.add_child(progress)
	status = Label.new()
	status.text = "Ready"
	status.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	status.max_lines_visible = 2
	actions.add_child(status)
	swipe = SwipeScroll.new()
	swipe.scroll = scroll
	swipe.nested.assign([picker.list_scroll, log_view])
	add_child(swipe)
	resized.connect(_layout)
	theme_changed.connect(_refresh_metrics.call_deferred)
	_refresh_metrics()

func _card(caption: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	_cards.append(panel)
	page.add_child(panel)
	var body := VBoxContainer.new()
	panel.add_child(body)
	var heading := Label.new()
	heading.text = caption
	_headings.append(heading)
	body.add_child(heading)
	return body

func _field(parent: Container, key: String, caption: String, value: String, kind := "") -> void:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	_field_boxes[key] = box
	var label := Label.new()
	label.text = caption
	box.add_child(label)
	var row := HBoxContainer.new()
	box.add_child(row)
	var input := LineEdit.new()
	input.text = value
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.context_menu_enabled = false
	row.add_child(input)
	fields[key] = input
	if not kind.is_empty():
		var choose := _button("Choose")
		choose.pressed.connect(func(): browse_requested.emit(key, kind))
		row.add_child(choose)

func _button(caption: String) -> Button:
	var control := Button.new()
	control.text = caption
	control.clip_text = true
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons.append(control)
	return control

func open_picker(key: String, kind: String) -> void:
	_picker_key = key
	if picker.get_parent() != _field_boxes[key]:
		picker.reparent(_field_boxes[key])
	picker.open_for(kind, fields[key].text)
	scroll.ensure_control_visible(picker)

func _path_selected(path: String) -> void:
	if fields.has(_picker_key):
		fields[_picker_key].text = path
	picker.hide()

func set_busy(value: bool) -> void:
	for control in _buttons:
		control.disabled = value
	if value:
		picker.hide()

func _box(color: Color, padding: float, radius: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(roundi(radius * ui_scale))
	box.content_margin_left = padding * ui_scale
	box.content_margin_right = padding * ui_scale
	box.content_margin_top = 10 * ui_scale
	box.content_margin_bottom = 10 * ui_scale
	return box

func _refresh_metrics() -> void:
	if not is_node_ready():
		return
	var parent := get_parent_control()
	var scale_value := clampf(parent.get_theme_default_base_scale(), 0.75, 3.0)
	var base := parent.get_theme_color("base_color", "Editor") if parent.has_theme_color("base_color", "Editor") else Color("202124")
	var dark := base.get_luminance() < 0.45
	var appearance := "dark" if dark else "light"
	if is_equal_approx(ui_scale, scale_value) and _appearance == appearance:
		return
	ui_scale = scale_value
	swipe.ui_scale = ui_scale
	_appearance = appearance
	var accent := Color("0a84ff") if dark else Color("007aff")
	var card := Color("242529") if dark else Color("ffffff")
	var neutral := Color("35363c") if dark else Color("e9e9ef")
	var text := Color("f5f5f7") if dark else Color("1c1c1e")
	var ui_theme := Theme.new()
	ui_theme.default_base_scale = ui_scale
	ui_theme.default_font = parent.get_theme_default_font()
	ui_theme.default_font_size = roundi(16 * ui_scale)
	for type in ["Label", "LineEdit", "TextEdit", "Button"]:
		ui_theme.set_color("font_color", type, text)
	ui_theme.set_stylebox("normal", "Button", _box(neutral, 12, 10))
	ui_theme.set_stylebox("hover", "Button", _box(neutral.lightened(0.06), 12, 10))
	ui_theme.set_stylebox("pressed", "Button", _box(accent, 12, 10))
	ui_theme.set_stylebox("disabled", "Button", _box(neutral.darkened(0.08), 12, 10))
	ui_theme.set_color("font_pressed_color", "Button", Color.WHITE)
	ui_theme.set_color("font_disabled_color", "Button", text * Color(1, 1, 1, 0.45))
	ui_theme.set_stylebox("normal", "LineEdit", _box(neutral, 12, 9))
	ui_theme.set_stylebox("read_only", "LineEdit", _box(neutral.darkened(0.08), 12, 9))
	theme = ui_theme
	for panel in _cards:
		panel.add_theme_stylebox_override("panel", _box(card, 16, 16))
	picker.add_theme_stylebox_override("panel", _box(neutral.darkened(0.06), 10, 12))
	for heading in _headings:
		heading.add_theme_font_size_override("font_size", roundi((24 if heading == _headings[0] else 17) * ui_scale))
	for input in fields.values():
		input.custom_minimum_size.y = 48 * ui_scale
	for control in _buttons:
		control.custom_minimum_size.y = 46 * ui_scale
	button.custom_minimum_size.y = 54 * ui_scale
	button.add_theme_stylebox_override("normal", _box(accent, 16, 12))
	button.add_theme_stylebox_override("hover", _box(accent.lightened(0.06), 16, 12))
	button.add_theme_stylebox_override("pressed", _box(accent.darkened(0.12), 16, 12))
	button.add_theme_color_override("font_color", Color.WHITE)
	progress.custom_minimum_size.y = 24 * ui_scale
	status.custom_minimum_size.y = 40 * ui_scale
	log_view.custom_minimum_size.y = 180 * ui_scale
	log_view.add_theme_font_size_override("font_size", roundi(14 * ui_scale))
	orientation.set_ui_scale(ui_scale)
	picker.set_ui_scale(ui_scale)
	add_theme_constant_override("separation", roundi(12 * ui_scale))
	page.add_theme_constant_override("separation", roundi(16 * ui_scale))
	form_grid.add_theme_constant_override("h_separation", roundi(16 * ui_scale))
	form_grid.add_theme_constant_override("v_separation", roundi(14 * ui_scale))
	for box in _field_boxes.values():
		box.add_theme_constant_override("separation", roundi(6 * ui_scale))
	_layout()

func _layout() -> void:
	if form_grid:
		form_grid.columns = 2 if size.x >= 680 * ui_scale else 1
	# Xogot's toolbars and the keyboard can leave a short landscape viewport.
	# Keep a usable form area while retaining the export action and status.
	if progress and status:
		var compact := size.y > 0 and size.y < 380 * ui_scale
		progress.custom_minimum_size.y = (12 if compact else 24) * ui_scale
		progress.show_percentage = not compact
		status.custom_minimum_size.y = (24 if compact else 40) * ui_scale
		status.max_lines_visible = 1 if compact else 2
