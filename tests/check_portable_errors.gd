@tool
extends SceneTree
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	for index in 120:
		await process_frame
		if not EditorInterface.get_resource_filesystem().is_scanning():
			break
	var script = load("res://addons/ipa_exporter/core/portable_resources.gd")
	var sidecar := "res://texture.png.import"
	var original := FileAccess.get_file_as_bytes(sidecar)
	var output := ProjectSettings.globalize_path("res://build/should-not-exist.pck")
	for mode in ["missing", "desktop_only", "disabled"]:
		var config := ConfigFile.new()
		assert(config.parse(original.get_string_from_utf8()) == OK)
		for key in config.get_section_keys("remap"):
			if key == "path" or key.begins_with("path."):
				config.erase_section_key("remap", key)
		if mode == "missing":
			config.set_value("remap", "path", "res://.godot/imported/ipa-missing.ctex")
		elif mode == "desktop_only":
			config.set_value("remap", "path.s3tc", "res://.godot/imported/desktop-only.ctex")
		else:
			config.set_value("remap", "importer", "skip")
		assert(config.save(sidecar) == OK)
		var result: Dictionary = script.new().export_pck(output, ProjectSettings.globalize_path("res://build"), 0)
		# Restore before assertions so a failing test cannot leave corrupt import metadata.
		var restore := FileAccess.open(sidecar, FileAccess.WRITE)
		restore.store_buffer(original)
		restore.close()
		assert(result.has("error"), "Exporter accepted invalid import: " + mode)
		assert(not FileAccess.file_exists(output), "Failure left a fake completed pack")
		print("PORTABLE_REJECTED: ", mode, ": ", result.error)
	print("PORTABLE_ERROR_CHECKS_OK")
	quit()
