extends SceneTree
const Runtime = preload("../addons/ipa_exporter/core/runtime_template.gd")
const Metadata = preload("../addons/ipa_exporter/core/app_metadata.gd")
const Filter = preload("../addons/ipa_exporter/core/resource_filter.gd")
const Archive = preload("../addons/ipa_exporter/core/ipa_archive.gd")
func _initialize() -> void:
	var runtime := Runtime.new()
	assert(runtime.open("res://addons/ipa_exporter/runtime/godot-4.7.2-ios-arm64.runtime.zip"), runtime.error)
	var original := runtime.archive.read_file("Game.app/Game")
	assert(Runtime.validate_executable(original).is_empty())
	assert(not Runtime.validate_executable(PackedByteArray([1, 2, 3])).is_empty())
	var bad_cpu := original.duplicate()
	bad_cpu.encode_u32(4, 0x01000007)
	assert(not Runtime.validate_executable(bad_cpu).is_empty())
	var simulator := original.duplicate()
	var signed_binary := original.duplicate()
	var cursor := 32
	for i in original.decode_u32(16):
		var command := original.decode_u32(cursor)
		if command == 0x32:
			simulator.encode_u32(cursor + 8, 7)
		if command == 0x1b:
			signed_binary.encode_u32(cursor, 0x1d)
		cursor += original.decode_u32(cursor + 4)
	assert(not Runtime.validate_executable(simulator).is_empty())
	assert(not Runtime.validate_executable(signed_binary).is_empty())
	var options := {"app_name": "A & <B>", "bundle_identifier": "com.example.game", "version": "1.2.3", "build_number": "1", "runtime_template": "x", "output_directory": "x"}
	assert(Metadata.validate(options).is_empty())
	options.bundle_identifier = "invalid identifier"
	assert(not Metadata.validate(options).is_empty())
	options.bundle_identifier = "com.example.game"
	options.version = "1.bad"
	assert(not Metadata.validate(options).is_empty())
	var filter := Filter.new()
	filter.output_directory = ProjectSettings.globalize_path("res://build")
	assert(filter.excluded("res://addons/ipa_exporter/plugin.gd"))
	assert(filter.excluded("res://build/old.ipa"))
	assert(not filter.excluded("res://main.gd"))
	var malformed := "res://build/malformed.zip"
	var file := FileAccess.open(malformed, FileAccess.WRITE)
	file.store_string("not a zip")
	file.close()
	assert(Archive.set_unix_permissions(malformed, "Game") != OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(malformed))
	# A manifest hash mismatch must be rejected before any IPA can be produced.
	var bad_zip_path := "res://build/corrupt-runtime.zip"
	var zip := ZIPPacker.new()
	assert(zip.open(bad_zip_path) == OK)
	assert(Archive.add_bytes(zip, "runtime.json", runtime.archive.read_file("runtime.json")) == OK)
	for relative in runtime.manifest.sha256:
		var bytes := runtime.archive.read_file("Game.app/" + str(relative))
		if relative == "Game":
			bytes[0] ^= 1
		assert(Archive.add_bytes(zip, "Game.app/" + str(relative), bytes) == OK)
	assert(zip.close() == OK)
	runtime.close()
	assert(not runtime.open(bad_zip_path))
	print("CORRUPT_RUNTIME_REJECTION: ", runtime.error)
	assert("checksum" in runtime.error.to_lower())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad_zip_path))
	print("CORE_CHECKS_OK: runtime, ARM64, simulator rejection, signature rejection, checksums, metadata, exclusions, malformed ZIP")
	quit()
