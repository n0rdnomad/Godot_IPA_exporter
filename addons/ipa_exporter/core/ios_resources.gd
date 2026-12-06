@tool
extends RefCounted
## Desktop adapter, loaded safely even if the optional iOS export class is absent.

static func export_pck(path: String, output_directory: String, orientation: int) -> Dictionary:
	var platform: Object = ClassDB.instantiate("EditorExportPlatformIOS")
	if platform == null:
		return {"error": "Native iOS resource exporter is unavailable in this editor build."}
	var preset: Object = platform.create_preset()
	preset.set("architectures/arm64", true)
	preset.set("shader_baker/enabled", false)
	preset.set("modules/camera", false)
	var filter: Object = load("res://addons/ipa_exporter/core/resource_filter.gd").new()
	filter.output_directory = output_directory
	var registration := EditorPlugin.new()
	# Only in-memory settings change. No project.godot write, no asynchronous work
	# between registration and cleanup, and the user's export presets stay untouched.
	var replacements := {
		"display/window/handheld/orientation": [0, 1, 6][orientation],
		"display/window/handheld/orientation.ios": [0, 1, 6][orientation]
	}
	var previous := {}
	for key in replacements:
		previous[key] = ProjectSettings.get_setting(key) if ProjectSettings.has_setting(key) else null
		ProjectSettings.set_setting(key, replacements[key])
	registration.add_export_plugin(filter)
	var error: int = platform.export_pack(preset, false, path)
	registration.remove_export_plugin(filter)
	registration.free()
	for key in previous:
		ProjectSettings.set_setting(key, previous[key])
	var messages: Array[String] = []
	messages.append_array(filter.messages)
	for index in platform.get_message_count():
		messages.append(platform.get_message_text(index))
	if not filter.error.is_empty():
		return {"error": filter.error, "messages": messages}
	if error != OK or platform.get_worst_message_type() == 3:
		return {"error": "iOS PCK export failed: " + error_string(error), "messages": messages}
	return {"messages": messages}
