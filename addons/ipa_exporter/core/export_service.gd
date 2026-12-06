@tool
extends Node
## Export boundary: Godot's in-process iOS resource exporter + ZIPReader/ZIPPacker.
## Never invoke full platform export_project(): that path builds/signs via Apple tools.
signal progress_changed(percent: float, message: String)
signal log_message(message: String)

const Runtime = preload("runtime_template.gd")
const Archive = preload("ipa_archive.gd")
const IOSResources = preload("ios_resources.gd")
const Host = preload("host_environment.gd")
const PortableResources = preload("portable_resources.gd")
const ProjectFiles = preload("project_files.gd")
const Metadata = preload("app_metadata.gd")
const DEFAULT_RUNTIME := "res://addons/ipa_exporter/runtime/godot-4.7.2-ios-arm64.runtime.zip"
var busy := false
var _temporary_files: Array[String] = []
var _log_lines: Array[String] = []
var _log_path := ""
var _stage := "startup"

func _host_info() -> Dictionary:
	return Host.detect()

func _log(message: String) -> void:
	var line := "[%s] [%s] %s" % [Time.get_datetime_string_from_system(), _stage, message]
	_log_lines.append(line)
	log_message.emit(line)
	if not _log_path.is_empty():
		var file := FileAccess.open(_log_path, FileAccess.READ_WRITE)
		if file:
			file.seek_end()
			file.store_line(line)
			file.flush()

func export_unsigned(options: Dictionary) -> Dictionary:
	if busy:
		return {"error": "An export is already running."}
	busy = true
	_log_lines.clear()
	_log_path = ""
	_stage = "startup"
	_temporary_files.clear()
	var result := await _export(options)
	for path in _temporary_files:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_temporary_files.clear()
	busy = false
	if result.has("error"):
		_log("ERROR: " + result.error)
		result.stage = _stage
	else:
		progress_changed.emit(100.0, "Unsigned IPA created")
		_log("SUCCESS: " + result.path)
	if not _log_path.is_empty():
		result.log_path = _log_path
	return result

func _export(options: Dictionary) -> Dictionary:
	# Keep the caller's empty icon setting as automatic, rather than persisting
	# today's project icon path as a manual override.
	options = options.duplicate()
	_step(2, "Validating export settings")
	await get_tree().process_frame
	var reason := Metadata.validate(options)
	if not reason.is_empty():
		return {"error": reason}
	var icon_source := Metadata.resolve_icon_path(str(options.get("app_icon", "")))
	if icon_source.has("error"):
		return icon_source
	options.app_icon = icon_source.path
	var host := _host_info()
	_log("IPA Exporter 0.3.2 | OS=%s | engine=%s | backend=%s" % [host.os, Engine.get_version_info().string, host.backend])
	_log("Capabilities: " + JSON.stringify(host.capabilities))
	if host.has("error"):
		return {"error": host.error}
	if not Engine.is_editor_hint():
		return {"error": "Resource export requires the Godot editor."}
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem == null:
		return {"error": "Xogot does not expose the editor resource filesystem. Finish importing and use a build with EditorInterface support."}
	if filesystem.is_scanning() or filesystem.is_importing():
		return {"error": "Wait for the editor to finish scanning and importing resources."}
	if str(ProjectSettings.get_setting("application/run/main_scene", "")).is_empty():
		return {"error": "Set a project main scene before exporting."}
	# Third-party editor/export plugins can execute arbitrary code in export callbacks.
	# Only this addon is permitted, so the no-process boundary stays reviewable.
	for plugin in ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray()):
		if plugin != "res://addons/ipa_exporter/plugin.cfg":
			return {"error": "Disable other editor plugins before export: " + plugin}
	var scan_rules := ProjectFiles.new()
	scan_rules.output_directory = ProjectSettings.globalize_path(str(options.output_directory)).simplify_path()
	reason = _unsupported_files("res://", scan_rules)
	if not reason.is_empty():
		return {"error": reason}
	for key in ["runtime_template", "output_directory", "app_icon"]:
		if not str(options.get(key, "")).is_empty():
			reason = Host.validate_path(str(options[key]), host.mobile)
			if not reason.is_empty():
				return {"error": key + ": " + reason}
	var output := ProjectSettings.globalize_path(str(options.output_directory)).simplify_path()
	if ProjectSettings.localize_path(output) == "res://":
		return {"error": "Choose the build subdirectory, not the project root: res://build"}
	reason = Host.probe_output(output)
	if not reason.is_empty():
		return {"error": reason}
	_log_path = output.path_join("ipa-export-%s.log" % Time.get_ticks_usec())
	var log_file := FileAccess.open(_log_path, FileAccess.WRITE)
	if log_file == null:
		return {"error": "Cannot create export log in " + output}
	for line in _log_lines:
		log_file.store_line(line)
	log_file.close()
	_log("Project: " + ProjectSettings.globalize_path("res://"))
	_log("Output: " + output)
	_log("Runtime: " + ProjectSettings.globalize_path(str(options.runtime_template)))
	_log("App Icon source: " + str(icon_source.source))
	if not str(options.app_icon).is_empty():
		_log("App Icon: " + str(options.app_icon))
	_log("No compilation/signing/processes. Runtime is copied; SideStore signing is a separate user step.")
	var runtime := Runtime.new()
	_step(8, "Checking runtime hashes and ARM64 Mach-O")
	await get_tree().process_frame
	if not runtime.open(str(options.runtime_template)):
		return {"error": runtime.error}
	_log("Runtime validated: iOS ARM64, Godot %s, executable SHA-256=%s" % [runtime.manifest.godot_version, runtime.manifest.sha256.Game])
	var error := OK
	var base := str(options.app_name).validate_filename().strip_edges()
	if base.is_empty():
		base = "Game"
	var final_path := output.path_join("%s-%s-%s-unsigned.ipa" % [base, options.version, options.build_number])
	if FileAccess.file_exists(final_path):
		runtime.close()
		return {"error": "Output already exists. Change Build Number or Output Directory: " + final_path}
	var token := str(Time.get_ticks_usec())
	var pck_path := output.path_join(".ipa-export-" + token + ".pck")
	var partial := output.path_join(".ipa-export-" + token + ".part")
	_temporary_files.assign([pck_path, partial])
	_step(25, "Exporting iOS resources to Game.pck (no build)")
	await get_tree().process_frame
	var resource_result: Dictionary
	if host.backend == "portable_pck":
		var portable := PortableResources.new()
		portable.message.connect(_log)
		resource_result = portable.export_pck(pck_path, output, int(options.get("orientation", 0)))
	else:
		resource_result = IOSResources.export_pck(pck_path, output, int(options.get("orientation", 0)))
	for message in resource_result.get("messages", []):
		_log(message)
	if resource_result.has("error"):
		runtime.close()
		return resource_result
	var pck := FileAccess.open(pck_path, FileAccess.READ)
	if pck == null or pck.get_length() < 16 or pck.get_32() != 0x43504447:
		runtime.close()
		return {"error": "Godot did not produce a valid PCK."}
	var pack_format := pck.get_32()
	var major := pck.get_32()
	var minor := pck.get_32()
	if major != 4 or minor != 7:
		pck.close()
		runtime.close()
		return {"error": "Unexpected PCK engine version: %d.%d" % [major, minor]}
	_log("PCK validated: format=%d, engine=%d.%d, bytes=%d" % [pack_format, major, minor, pck.get_length()])
	if pck.get_length() >= 0xffffffff:
		pck.close()
		runtime.close()
		return {"error": "PCK exceeds the ZIP size limit (4 GiB)."}
	pck.close()
	_step(60, "Creating app metadata and icons")
	await get_tree().process_frame
	var icons := Metadata.icons(str(options.get("app_icon", "")))
	if icons.has("error"):
		runtime.close()
		return icons
	var zip := ZIPPacker.new()
	error = zip.open(partial)
	if error != OK:
		runtime.close()
		return {"error": "Cannot create IPA archive: " + error_string(error)}
	var prefix := "Payload/Game.app/"
	for relative in runtime.manifest.sha256:
		if error == OK:
			error = Archive.add_bytes(zip, prefix + str(relative), runtime.archive.read_file("Game.app/" + str(relative)))
	runtime.close()
	if error == OK:
		error = Archive.add_bytes(zip, prefix + "Info.plist", Metadata.plist(options))
	for name in icons:
		if error == OK:
			error = Archive.add_bytes(zip, prefix + name, icons[name])
	_step(80, "Packing Game.pck into IPA")
	await get_tree().process_frame
	if error == OK:
		error = Archive.add_file(zip, prefix + "Game.pck", pck_path)
	var close_error := zip.close()
	if error == OK:
		error = close_error
	if error != OK:
		return {"error": "IPA write failed: " + error_string(error)}
	_step(95, "Setting UNIX executable permissions and checking archive")
	await get_tree().process_frame
	error = Archive.set_unix_permissions(partial, prefix + "Game")
	if error != OK:
		return {"error": "Could not set IPA executable permissions: " + error_string(error)}
	var verify := ZIPReader.new()
	error = verify.open(partial)
	if error != OK:
		return {"error": "Cannot reopen the completed IPA."}
	var valid := verify.file_exists(prefix + "Game") and verify.file_exists(prefix + "Info.plist") and verify.file_exists(prefix + "Game.pck")
	verify.close()
	if not valid:
		return {"error": "IPA structure verification failed."}
	if FileAccess.file_exists(final_path):
		return {"error": "Output appeared during export; refusing to overwrite: " + final_path}
	error = DirAccess.rename_absolute(partial, final_path)
	if error != OK:
		return {"error": "Cannot publish completed IPA: " + error_string(error)}
	return {"path": final_path, "backend": host.backend}

func _step(percent: float, message: String) -> void:
	progress_changed.emit(percent, message)
	_stage = message
	_log(message)

func _unsupported_files(directory: String, rules: RefCounted = null) -> String:
	if rules == null:
		rules = ProjectFiles.new()
	if directory != "res://" and FileAccess.file_exists(directory.path_join(".gdignore")):
		return ""
	var dir := DirAccess.open(directory)
	if dir == null:
		return "Cannot scan project: " + directory
	for name in dir.get_files():
		if rules.excluded(directory.path_join(name)):
			continue
		if name.get_extension().to_lower() in ["cs", "csproj", "gdextension", "gdip", "blend"]:
			return "IPA Exporter supports GDScript and built-in resources only; unsupported file: " + directory.path_join(name) + ". Convert .blend to glTF before export. Native plugins require a separate runtime."
	for name in dir.get_directories():
		if name.begins_with(".") or rules.excluded(directory.path_join(name) + "/"):
			continue
		if dir.is_link(name):
			return "Symlink directories are not supported: " + directory.path_join(name)
		var reason := _unsupported_files(directory.path_join(name), rules)
		if not reason.is_empty():
			return reason
	return ""
