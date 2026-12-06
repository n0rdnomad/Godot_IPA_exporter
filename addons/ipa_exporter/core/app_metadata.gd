@tool
extends RefCounted

const ORIENTATIONS := [
	["UIInterfaceOrientationPortrait"],
	["UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"],
	["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
]

static func resolve_icon_path(override_path: String) -> Dictionary:
	var path := override_path.strip_edges()
	var source := "IPA Exporter > App Icon"
	if path.is_empty():
		path = str(ProjectSettings.get_setting("application/config/icon", "")).strip_edges()
		source = "Project Settings > Application > Config > Icon"
	if path.is_empty():
		source = "Built-in default (no project icon configured)"
	elif path.begins_with("uid://"):
		var id := ResourceUID.text_to_id(path)
		if id == ResourceUID.INVALID_ID or not ResourceUID.has_id(id):
			return {"error": "Cannot resolve App Icon resource UID from %s: %s" % [source, path]}
		path = ResourceUID.get_id_path(id)
	return {"path": path, "source": source}

static func validate(options: Dictionary) -> String:
	for key in ["app_name", "bundle_identifier", "version", "build_number", "runtime_template", "output_directory"]:
		if str(options.get(key, "")).strip_edges().is_empty():
			return "Required field: " + key
	var pattern := RegEx.new()
	pattern.compile("^[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+$")
	if pattern.search(str(options.bundle_identifier)) == null:
		return "Bundle Identifier must use reverse DNS notation (com.example.game)."
	pattern.compile("^[0-9]+(\\.[0-9]+){0,2}$")
	for key in ["version", "build_number"]:
		if pattern.search(str(options[key])) == null:
			return key + " must contain one to three numeric components."
	var name := str(options.app_name)
	for character in name:
		if character.unicode_at(0) < 32:
			return "App Name contains control characters."
	if int(options.get("orientation", 0)) not in [0, 1, 2]:
		return "Invalid screen orientation."
	return ""

static func xml(value: String) -> String:
	return value.xml_escape(true)

static func plist(options: Dictionary) -> PackedByteArray:
	var orientations := ""
	for orientation in ORIENTATIONS[int(options.get("orientation", 0))]:
		orientations += "<string>" + orientation + "</string>"
	var content := '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict>\n'
	var strings := {
		"CFBundleDevelopmentRegion": "en", "CFBundleDisplayName": options.app_name,
		"CFBundleName": options.app_name, "CFBundleExecutable": "Game",
		"CFBundleIdentifier": options.bundle_identifier, "CFBundleInfoDictionaryVersion": "6.0",
		"CFBundlePackageType": "APPL", "CFBundleShortVersionString": options.version,
		"CFBundleVersion": options.build_number, "MinimumOSVersion": "16.0"
	}
	for key in strings:
		content += "<key>%s</key><string>%s</string>\n" % [key, xml(str(strings[key]))]
	content += '<key>CFBundleSupportedPlatforms</key><array><string>iPhoneOS</string></array>\n'
	content += '<key>LSRequiresIPhoneOS</key><true/><key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>\n'
	content += '<key>UIRequiredDeviceCapabilities</key><array><string>arm64</string></array>\n'
	content += '<key>UIStatusBarHidden</key><true/><key>UIRequiresFullScreen</key><true/>\n'
	content += '<key>CADisableMinimumFrameDurationOnPhone</key><true/>\n'
	content += '<key>ITSAppUsesNonExemptEncryption</key><false/>\n'
	content += '<key>UILaunchScreen</key><dict/>\n'
	content += '<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/><key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict><key>UISceneConfigurationName</key><string>Default Configuration</string></dict></array></dict></dict>\n'
	content += '<key>UISupportedInterfaceOrientations</key><array>%s</array>\n' % orientations
	content += '<key>UISupportedInterfaceOrientations~ipad</key><array>%s</array>\n' % orientations
	for suffix in ["", "~ipad"]:
		content += '<key>CFBundleIcons%s</key><dict><key>CFBundlePrimaryIcon</key><dict><key>CFBundleIconFiles</key><array>' % suffix
		for icon in (["Icon60"] if suffix.is_empty() else ["Icon76", "Icon83.5"]):
			content += '<string>%s</string>' % icon
		content += '</array><key>UIPrerenderedIcon</key><false/></dict></dict>\n'
	content += '</dict></plist>\n'
	return content.to_utf8_buffer()

static func icons(path: String) -> Dictionary:
	var source := Image.new()
	if not path.is_empty():
		var error := source.load(ProjectSettings.globalize_path(path))
		if error != OK:
			return {"error": "Cannot load App Icon '%s': %s" % [path, error_string(error)]}
		if source.get_width() != source.get_height():
			return {"error": "App Icon must be square."}
	else:
		source = Image.create(1024, 1024, false, Image.FORMAT_RGB8)
		source.fill(Color("3976c5"))
		source.fill_rect(Rect2i(256, 256, 512, 512), Color("e5eefb"))
	source.convert(Image.FORMAT_RGB8) # iOS icons must be opaque.
	var result := {}
	var sizes := {"Icon20@2x.png": 40, "Icon20@3x.png": 60, "Icon29@2x.png": 58,
		"Icon29@3x.png": 87, "Icon40@2x.png": 80, "Icon40@3x.png": 120,
		"Icon60@2x.png": 120, "Icon60@3x.png": 180, "Icon20.png": 20,
		"Icon29.png": 29, "Icon40.png": 40, "Icon76.png": 76,
		"Icon76@2x.png": 152, "Icon83.5@2x.png": 167, "Icon1024.png": 1024}
	for name in sizes:
		var resized := source.duplicate()
		resized.resize(sizes[name], sizes[name], Image.INTERPOLATE_LANCZOS)
		result[name] = resized.save_png_to_buffer()
	return result
