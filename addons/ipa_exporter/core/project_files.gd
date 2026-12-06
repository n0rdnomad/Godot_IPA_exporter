@tool
extends RefCounted
## Shared filtering; no editor export-plugin dependency on the portable path.
var output_directory := ""

func excluded(path: String) -> bool:
	return not exclusion_reason(path).is_empty()

func exclusion_reason(path: String) -> String:
	var relative := path.simplify_path().trim_prefix("res://").trim_suffix("/")
	if relative.begins_with("addons/ipa_exporter/"):
		return "IPA Exporter addon"
	if relative == "addons/ipa_exporter":
		return "IPA Exporter addon"
	# Both the active output folder and previous build trees are generated data.
	# Match complete root components, so assets/buildings remains a game asset.
	if relative.get_slice("/", 0).to_lower() in ["build", "builds"]:
		return "generated project build directory"
	for component in relative.split("/", false):
		var name := component.to_lower()
		if name == "deriveddata" or name in ["intermediates.noindex", "modulecache.noindex", "index.noindex"]:
			return "Xcode generated cache/intermediates"
		for suffix in [".app", ".framework", ".xcframework", ".xcarchive", ".xcodeproj", ".xcworkspace", ".xcassets", ".dsym", ".build"]:
			if name.ends_with(suffix):
				return "Apple build bundle/intermediates"
	for prefix in ["tests/", "tools/", "research/", "dist/"]:
		if relative == prefix.trim_suffix("/") or relative.begins_with(prefix):
			return "reserved development directory"
	if path.get_extension().to_lower() in ["ipa", "pck", "part", "log"] or path.ends_with(".runtime.zip"):
		return "export artifact or log"
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	if not output_directory.is_empty() and (absolute == output_directory or absolute.begins_with(output_directory + "/")):
		return "current output directory"
	return ""
