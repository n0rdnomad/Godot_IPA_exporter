@tool
extends PanelContainer
## Sandboxed project/app-storage browser made entirely of in-tree Controls.
signal path_selected(path: String)
signal cancelled
const Host = preload("../core/host_environment.gd")
const PAGE_SIZE := 40
var current_directory := "res://"
var kind := "directory"
var ui_scale := 1.0
var location: Label
var notice: Label
var entries: VBoxContainer
var up_button: Button
var choose_button: Button
var more_button: Button
var list_scroll: ScrollContainer
var _items: Array[Dictionary] = []
var _shown := 0
var _controls: Array[Button] = []

func _ready() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var roots := HBoxContainer.new()
	column.add_child(roots)
	for item in [["Project", "res://"], ["App Storage", "user://"]]:
		var control := _button(item[0])
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.pressed.connect(navigate.bind(item[1]))
		roots.add_child(control)
	location = Label.new()
	location.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	column.add_child(location)
	up_button = _button("Parent Folder")
	up_button.pressed.connect(_go_up)
	column.add_child(up_button)
	list_scroll = ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.follow_focus = true
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(list_scroll)
	entries = VBoxContainer.new()
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(entries)
	more_button = _button("Show More")
	more_button.pressed.connect(_show_more)
	column.add_child(more_button)
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(notice)
	choose_button = _button("Use This Folder")
	choose_button.pressed.connect(func(): path_selected.emit(current_directory))
	column.add_child(choose_button)
	var cancel := _button("Cancel")
	cancel.pressed.connect(func(): cancelled.emit(); hide())
	column.add_child(cancel)
	set_ui_scale(ui_scale)
	hide()

func _button(caption: String) -> Button:
	var control := Button.new()
	control.text = caption
	control.clip_text = true
	control.custom_minimum_size.y = 44 * ui_scale
	_controls.append(control)
	return control

func set_ui_scale(value: float) -> void:
	ui_scale = value
	for control in _controls:
		if is_instance_valid(control):
			control.custom_minimum_size.y = 44 * value
	if list_scroll:
		list_scroll.custom_minimum_size.y = 200 * value

func open_for(picker_kind: String, initial: String) -> void:
	kind = picker_kind
	choose_button.visible = kind == "directory"
	var path := virtual_path(initial)
	if path.is_empty():
		path = "res://"
	if not DirAccess.dir_exists_absolute(path):
		path = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(path):
		path = "res://"
	navigate(path)
	show()

static func virtual_path(candidate: String) -> String:
	if candidate.is_empty():
		return ""
	var absolute := ProjectSettings.globalize_path(candidate).simplify_path()
	for prefix in ["res://", "user://"]:
		var root := ProjectSettings.globalize_path(prefix).simplify_path().trim_suffix("/")
		if Host.inside(absolute, root):
			return prefix if absolute.trim_suffix("/") == root else prefix + absolute.trim_prefix(root + "/")
	return ""

func navigate(path: String) -> void:
	var safe := virtual_path(path)
	if safe.is_empty():
		notice.text = "Choose a folder inside the project or app storage."
		return
	var directory := DirAccess.open(safe)
	if directory == null:
		notice.text = "Cannot open this folder. Copy the files into the project first."
		return
	current_directory = safe
	location.text = current_directory
	up_button.disabled = current_directory in ["res://", "user://"]
	_items.clear()
	for name in directory.get_directories():
		if not name.begins_with(".") and not directory.is_link(name):
			_items.append({"name": name, "path": current_directory.path_join(name), "directory": true})
	if kind != "directory":
		for name in directory.get_files():
			var extension := name.get_extension().to_lower()
			if (kind == "runtime" and extension == "zip") or (kind == "icon" and extension in ["png", "jpg", "jpeg", "webp", "svg"]):
				_items.append({"name": name, "path": current_directory.path_join(name), "directory": false})
	_items.sort_custom(func(a: Dictionary, b: Dictionary):
		if a.directory != b.directory:
			return a.directory
		return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	for child in entries.get_children():
		entries.remove_child(child)
		_controls.erase(child)
		child.queue_free()
	_shown = 0
	_show_more()
	notice.text = "No matching files here. You can edit the path directly in the form." if _items.is_empty() else "Tap a folder to open it." if kind == "directory" else "Tap a file to select it."
	list_scroll.set_deferred("scroll_vertical", 0)

func _show_more() -> void:
	var limit := mini(_shown + PAGE_SIZE, _items.size())
	for index in range(_shown, limit):
		var item := _items[index]
		var control := _button(("Folder · " if item.directory else "") + str(item.name))
		control.alignment = HORIZONTAL_ALIGNMENT_LEFT
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control.pressed.connect(_activate.bind(item))
		entries.add_child(control)
	_shown = limit
	more_button.visible = _shown < _items.size()

func _activate(item: Dictionary) -> void:
	if item.directory:
		navigate(item.path)
	else:
		path_selected.emit(item.path)
		hide()

func _go_up() -> void:
	if current_directory not in ["res://", "user://"]:
		navigate(current_directory.trim_suffix("/").get_base_dir())
