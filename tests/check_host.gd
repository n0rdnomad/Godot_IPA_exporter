@tool
extends SceneTree
const Host = preload("../addons/ipa_exporter/core/host_environment.gd")
func _initialize() -> void:
	var capabilities := {"EditorExportPlatformIOS": true, "PCKPacker": true, "ZIPReader": true, "ZIPPacker": true}
	assert(Host.classify("macOS", capabilities).backend == "native_ios")
	assert(Host.classify("iOS", capabilities).backend == "portable_pck")
	assert(Host.classify("iPadOS", capabilities).backend == "portable_pck")
	capabilities.EditorExportPlatformIOS = false
	assert(Host.classify("macOS", capabilities).backend == "portable_pck")
	capabilities.PCKPacker = false
	assert(Host.classify("iOS", capabilities).has("error"))
	assert(not Host.validate_path("/Users/desktop/export", true).is_empty())
	assert(not Host.validate_path("res://../outside", true).is_empty())
	assert(Host.validate_path("res://build", true).is_empty())
	assert(Host.validate_path("user://ipa_exports", true).is_empty())
	assert(not Host.inside("/project-other/build", "/project"))
	print("HOST_CHECKS_OK: macOS, iOS/iPadOS, optional classes, sandbox boundaries")
	quit()
