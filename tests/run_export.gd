@tool
extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for i in 120:
		await process_frame
		if not EditorInterface.get_resource_filesystem().is_scanning() and not EditorInterface.get_resource_filesystem().is_importing():
			break
	var args := OS.get_cmdline_user_args()
	var portable := args.size() > 1 and args[1] == "portable"
	var service = load("res://.test/portable_service.gd" if portable else "res://addons/ipa_exporter/core/export_service.gd").new()
	root.add_child(service)
	service.log_message.connect(func(message: String): print("EXPORT: ", message))
	var name: String = ProjectSettings.get_setting("application/config/name")
	var output: String = args[0]
	var old_orientation: Variant = ProjectSettings.get_setting("display/window/handheld/orientation")
	var project_icon: Variant = ProjectSettings.get_setting("application/config/icon")
	var options := {
		"app_name": "Hello & <2D>" if name == "hello_2d" else "Orbit 3D",
		"bundle_identifier": "org.godotipa." + name.replace("_", ""),
		"version": "1.2.3", "build_number": "7", "orientation": 0 if name == "hello_2d" else 1,
		"app_icon": "" if name == "hello_2d" else "res://texture.png", "runtime_template": service.DEFAULT_RUNTIME,
		"output_directory": output
	}
	var result: Dictionary = await service.export_unsigned(options)
	assert(ProjectSettings.get_setting("display/window/handheld/orientation") == old_orientation)
	assert(ProjectSettings.get_setting("application/config/icon") == project_icon)
	assert(options.app_icon == ("" if name == "hello_2d" else "res://texture.png"))
	if result.has("error"):
		push_error(result.error)
		quit(1)
	else:
		var repeated: Dictionary = await service.export_unsigned(options)
		assert(repeated.has("error") and "already exists" in repeated.error)
		var invalid := options.duplicate()
		invalid.bundle_identifier = "invalid identifier"
		var rejected: Dictionary = await service.export_unsigned(invalid)
		assert(rejected.has("error") and "Bundle Identifier" in rejected.error)
		assert(not service.busy)
		assert(result.backend == ("portable_pck" if portable else "native_ios"))
		assert(FileAccess.file_exists(result.log_path))
		print("IPA_RESULT=", result.path)
		quit(0)
