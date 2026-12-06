@tool
extends SceneTree
const Files = preload("../addons/ipa_exporter/core/project_files.gd")
func _initialize() -> void:
	var rules := Files.new()
	for path in [
		"res://build", "res://builds/ios/DerivedData/Build/Intermediates.noindex/AFTERLIGHT.build/AppIcon60x60@2x.png",
		"res://platform/ios/DerivedData/Build/file.png", "res://native/OldGame.app/file.png",
		"res://native/Engine.xcframework/ios-arm64/file.png", "res://native/Engine.framework/file.png",
		"res://native/OldGame.xcodeproj/project.pbxproj", "res://native/OldGame.xcworkspace/contents.xcworkspacedata",
		"res://native/Images.xcassets/AppIcon.appiconset/Contents.json", "res://native/OldGame.xcarchive/file.png"
	]:
		assert(rules.excluded(path), path)
		assert(not rules.exclusion_reason(path).is_empty(), path)
	for path in ["res://assets/buildings/house.png", "res://assets/build_icons/door.png", "res://buildings/house.tscn", "res://assets/main.tscn"]:
		assert(not rules.excluded(path), "Real game resource excluded: " + path)
	rules.output_directory = ProjectSettings.globalize_path("res://custom_output")
	assert(rules.excluded("res://custom_output/file.json"))
	assert(not rules.excluded("res://custom_output_assets/file.json"))
	print("PROJECT_FILTER_CHECKS_OK: old build trees, Apple bundles, real game assets")
	quit()
