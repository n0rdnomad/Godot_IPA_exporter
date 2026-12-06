@tool
extends RefCounted
## Capability discovery must not statically reference optional desktop export classes.
static func detect() -> Dictionary:
	var capabilities := {}
	for name in ["EditorExportPlatformIOS", "PCKPacker", "ZIPReader", "ZIPPacker"]:
		capabilities[name] = ClassDB.class_exists(name) and ClassDB.can_instantiate(name)
	return classify(OS.get_name(), capabilities)

static func classify(os_name: String, capabilities: Dictionary) -> Dictionary:
	var mobile := os_name in ["iOS", "iPadOS"]
	var supported := mobile or os_name == "macOS"
	var native := bool(capabilities.get("EditorExportPlatformIOS", false))
	var backend := "portable_pck" if mobile or not native else "native_ios"
	var info := {"os": os_name, "mobile": mobile, "backend": backend, "capabilities": capabilities}
	if not supported:
		info.error = "Unsupported editor host: %s. Use Godot on macOS or Xogot on iOS/iPadOS." % os_name
	for name in ["PCKPacker", "ZIPReader", "ZIPPacker"]:
		if not capabilities.get(name, false):
			info.error = "This editor build does not expose %s. An Xogot build with the built-in Godot pack/ZIP APIs is required." % name
	return info

static func inside(path: String, directory: String) -> bool:
	var root := directory.trim_suffix("/")
	return path == root or path.begins_with(root + "/")

static func validate_path(path: String, mobile: bool) -> String:
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	if not absolute.is_absolute_path():
		return "Use res://, user://, or an absolute accessible path: " + path
	if mobile and not inside(absolute, ProjectSettings.globalize_path("res://")) and not inside(absolute, ProjectSettings.globalize_path("user://")):
		return "iOS sandbox: choose a path inside this project (res://) or app storage (user://). Copy the runtime/icon into the project using Files first. Desktop paths and arbitrary Files-provider URLs do not grant sandbox access: " + path
	return ""

static func probe_output(directory: String) -> String:
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		return "Cannot create output directory (%s): %s. Copy the project into local Xogot storage, then use res://build." % [error_string(error), directory]
	var path := directory.path_join(".ipa-write-probe-" + str(Time.get_ticks_usec()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "Output directory is not writable (%s): %s. Copy the project into local Xogot storage so res://build is writable." % [error_string(FileAccess.get_open_error()), directory]
	file.store_8(0x49)
	file.flush()
	error = file.get_error()
	file.close()
	var renamed := path + ".renamed"
	if error == OK:
		error = DirAccess.rename_absolute(path, renamed)
	for temporary in [path, renamed]:
		if FileAccess.file_exists(temporary):
			var cleanup := DirAccess.remove_absolute(temporary)
			if error == OK:
				error = cleanup
	return "" if error == OK else "Output storage does not support reliable write/rename/delete (%s): %s. Use local project/app storage." % [error_string(error), directory]
