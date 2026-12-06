@tool
extends SceneTree
const ExportPanel = preload("../addons/ipa_exporter/ui/export_panel.gd")
func _initialize() -> void:
	root.title = "IPA Exporter Mobile UI Preview"
	root.size = Vector2i(430, 900)
	root.content_scale_size = Vector2i.ZERO
	root.min_size = Vector2i(320, 330)
	var panel := ExportPanel.new()
	panel.host.mobile = true
	panel.host.os = "iOS UI preview"
	root.add_child(panel)
