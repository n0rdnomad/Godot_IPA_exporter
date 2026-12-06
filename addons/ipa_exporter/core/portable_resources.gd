@tool
extends RefCounted
## Xogot/iOS adapter. Uses core Godot APIs only, no EditorExportPlatform/Plugin.
## Keeps GDScript as source and packages already imported resources with iOS remaps.
signal message(text: String)
const Files = preload("project_files.gd")
const IOS_FEATURES := ["iOS", "mobile", "arm64", "etc2", "astc", "release", "template_release"]
var _files: Dictionary = {} # target -> absolute/res:// source or PackedByteArray
var _logical_paths: Array[String] = []
var _rules: RefCounted
var _error := ""

func export_pck(path: String, output_directory: String, orientation: int) -> Dictionary:
	_files.clear()
	_logical_paths.clear()
	_error = ""
	_rules = Files.new()
	_rules.output_directory = output_directory
	message.emit("Portable PCK: source GDScript + imported iOS assets; no desktop exporter or export callbacks.")
	_scan("res://")
	if not _error.is_empty():
		return {"error": _error}
	if _logical_paths.is_empty():
		return {"error": "No game resources found in the project."}
	_expand_dependencies()
	if not _error.is_empty():
		return {"error": _error}
	_add_caches()
	var settings_path := path + ".project.binary"
	var settings_error := _save_settings(settings_path, orientation)
	if settings_error != OK:
		DirAccess.remove_absolute(settings_path)
		return {"error": "Cannot serialize project settings: " + error_string(settings_error)}
	_files["res://project.binary"] = settings_path
	var packer := PCKPacker.new()
	var error := packer.pck_start(path)
	if error == OK:
		var names := _files.keys()
		names.sort()
		for target in names:
			var source: Variant = _files[target]
			if source is PackedByteArray:
				error = packer.add_file_from_buffer(target, source)
			else:
				error = packer.add_file(target, source)
			if error != OK:
				_error = "Cannot pack %s: %s" % [target, error_string(error)]
				break
			message.emit("PCK file: " + target)
		var close_error := packer.flush()
		if error == OK:
			error = close_error
	# PCKPacker flushes at destruction as well; release it before outer cleanup.
	packer = null
	DirAccess.remove_absolute(settings_path)
	if error != OK:
		return {"error": _error if not _error.is_empty() else "PCKPacker failed: " + error_string(error)}
	message.emit("Portable PCK complete: %d files, %d project resources." % [_files.size(), _logical_paths.size()])
	return {"file_count": _files.size()}

func _scan(directory: String) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		_error = "Cannot read project directory: " + directory
		return
	if directory != "res://" and FileAccess.file_exists(directory.path_join(".gdignore")):
		return
	var names := dir.get_files()
	names.sort()
	for name in names:
		var source := directory.path_join(name)
		if name.begins_with(".") or _rules.excluded(source) or name in ["project.godot", "project.binary", "export_presets.cfg", "export_credentials.cfg", "override.cfg"]:
			continue
		if name.get_extension().to_lower() in ["import", "uid", "remap", "gdc", "gde"]:
			continue
		if FileAccess.file_exists(source + ".import"):
			_imported(source)
		elif ResourceLoader.exists(source) or name.get_extension().to_lower() in ["json", "csv", "txt", "cfg", "ini", "bin", "dat", "xml"]:
			_files[source] = source
			_logical_paths.append(source)
		if not _error.is_empty():
			return
	for name in dir.get_directories():
		var child := directory.path_join(name)
		if name.begins_with(".") or name == "godot":
			continue
		var exclusion: String = _rules.exclusion_reason(child + "/")
		if not exclusion.is_empty():
			message.emit("Skipped directory: %s (%s)" % [child, exclusion])
			continue
		if dir.is_link(name):
			_error = "Symlink directories are not supported: " + child
			return
		_scan(child)
		if not _error.is_empty():
			return

func _imported(source: String) -> void:
	var config := ConfigFile.new()
	if config.load(source + ".import") != OK or not config.has_section("remap"):
		_error = "Invalid import metadata: " + source + ".import. Reimport this resource in Xogot."
		return
	var importer := str(config.get_value("remap", "importer", ""))
	if importer == "skip":
		message.emit("Skipped disabled import: " + source)
		return
	if importer == "keep":
		_files[source] = source
		_logical_paths.append(source)
		return
	var targets: Array[String] = []
	var preferred := ""
	var preference := -1
	for key in config.get_section_keys("remap"):
		if key == "path" or key.begins_with("path."):
			var enabled := key == "path"
			if key.begins_with("path."):
				enabled = true
				for feature in key.trim_prefix("path.").split("."):
					if feature not in IOS_FEATURES:
						enabled = false
			if enabled:
				var target := str(config.get_value("remap", key))
				if not target.begins_with("res://") or target.contains("..") or _rules.excluded(target):
					_error = "Unsafe or excluded import destination: " + target
					return
				if not FileAccess.file_exists(target):
					_error = "Missing imported asset: %s (from %s). Finish/repeat the import in Xogot before exporting." % [target, source]
					return
				targets.append(target)
				var score := 30 if key.ends_with(".astc") else (20 if key.ends_with(".etc2") else (0 if key == "path" else 10))
				if score > preference:
					preferred = target
					preference = score
			else:
				config.erase_section_key("remap", key)
	if targets.is_empty():
		_error = "No iOS-compatible import for %s. Enable ETC2/ASTC texture import and reimport; desktop S3TC/BPTC-only assets cannot be used on iOS." % source
		return
	# Resolve platform variants at export time, keeping a single deterministic iOS path.
	# This also makes the pack independently loadable for verification on desktop.
	for key in config.get_section_keys("remap"):
		if key.begins_with("path."):
			config.erase_section_key("remap", key)
	config.set_value("remap", "path", preferred)
	_files[preferred] = preferred
	# Preserve importer/type/UID and compatible paths, omit editor-only import options.
	for section in ["deps", "params"]:
		if config.has_section(section):
			config.erase_section(section)
	_files[source + ".import"] = config.encode_to_text().to_utf8_buffer()
	_logical_paths.append(source)
	message.emit("iOS import: %s -> %s" % [source, preferred])

func _expand_dependencies() -> void:
	var pending: Array = _files.keys()
	var visited := {}
	while not pending.is_empty():
		var source: String = pending.pop_back()
		if visited.has(source) or _files.get(source) is PackedByteArray:
			continue
		visited[source] = true
		if not ResourceLoader.exists(source):
			continue
		for encoded in ResourceLoader.get_dependencies(source):
			var dependency: String = encoded.get_slice("::", encoded.get_slice_count("::") - 1)
			if dependency.begins_with("uid://"):
				var id := ResourceUID.text_to_id(dependency)
				dependency = ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else ""
			if not dependency.begins_with("res://") or dependency.contains("..") or _rules.excluded(dependency):
				_error = "Unresolved or excluded dependency of %s: %s. Fix resource references before export." % [source, encoded]
				return
			if _files.has(dependency) or _files.has(dependency + ".import"):
				continue
			if not FileAccess.file_exists(dependency):
				_error = "Missing resource dependency of %s: %s" % [source, dependency]
				return
			if FileAccess.file_exists(dependency + ".import"):
				_imported(dependency)
				if not _error.is_empty():
					return
				if not _files.has(dependency) and not _files.has(dependency + ".import"):
					_error = "Referenced resource has a disabled import: " + dependency
					return
				pending.assign(_files.keys())
			else:
				_files[dependency] = dependency
				_logical_paths.append(dependency)
				pending.append(dependency)
			message.emit("Added dependency: " + dependency)

func _add_caches() -> void:
	var data_root := "res://.godot" if ProjectSettings.get_setting("application/config/use_hidden_project_data_directory", true) else "res://godot"
	var classes: Array = []
	for entry in ProjectSettings.get_global_class_list():
		if str(entry.get("path", "")) in _logical_paths:
			classes.append(entry)
	var class_config := ConfigFile.new()
	class_config.set_value("", "list", classes)
	_files[data_root.path_join("global_script_class_cache.cfg")] = class_config.encode_to_text().to_utf8_buffer()
	# Rebuild the 4.7 UID cache from packed logical resource paths, not the editor cache.
	var uid_data := PackedByteArray()
	uid_data.resize(4)
	var count := 0
	for source in _logical_paths:
		var uid := ResourceLoader.get_resource_uid(source)
		if uid < 0:
			continue
		var utf8 := source.to_utf8_buffer()
		var offset := uid_data.size()
		uid_data.resize(offset + 12 + utf8.size())
		uid_data.encode_s64(offset, uid)
		uid_data.encode_u32(offset + 8, utf8.size())
		for index in utf8.size():
			uid_data[offset + 12 + index] = utf8[index]
		count += 1
	uid_data.encode_u32(0, count)
	_files[data_root.path_join("uid_cache.bin")] = uid_data
	message.emit("Rebuilt runtime caches: %d global classes, %d resource UIDs." % [classes.size(), count])

static func _save_settings(path: String, orientation: int) -> Error:
	var replacements := {
		"display/window/handheld/orientation": [0, 1, 6][orientation],
		"display/window/handheld/orientation.ios": [0, 1, 6][orientation],
		"editor_plugins/enabled": PackedStringArray(),
		"application/config/features": ProjectSettings.get_setting("application/config/features", PackedStringArray())
	}
	var previous := {}
	for key in replacements:
		previous[key] = ProjectSettings.get_setting(key) if ProjectSettings.has_setting(key) else null
		ProjectSettings.set_setting(key, replacements[key])
	var error := ProjectSettings.save_custom(path)
	for key in previous:
		ProjectSettings.set_setting(key, previous[key])
	return error
