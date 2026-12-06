@tool
extends SceneTree
const ExportPanel = preload("../addons/ipa_exporter/ui/export_panel.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Reproduce the editor: a container controls the plugin panel's size.
	var surface := VBoxContainer.new()
	surface.name = "EditorMainScreenFixture"
	surface.size = Vector2(1100, 800)
	root.add_child(surface)
	for mobile in [false, true]:
		var panel := ExportPanel.new()
		panel.host.mobile = mobile
		surface.size = Vector2(390, 720) if mobile else Vector2(1100, 800)
		surface.add_child(panel)
		panel.show()
		for index in 8:
			await process_frame
		var scroll := panel.get_scroll_container()
		print("PANEL_LAYOUT: mobile=", mobile, " parent=", surface.size, " panel=", panel.size, " scroll=", scroll.size)
		_check(panel.size.y >= surface.size.y - 1, "Panel did not expand vertically")
		_check(scroll != null and scroll.size.y > (100 if mobile else 400), "Scrollable viewport collapsed")
		_check(panel.fields.size() == 7 and panel.button != null, "Export controls missing")
		_check(panel.fields.app_name.get_global_rect().intersects(scroll.get_global_rect()), "First input is outside visible viewport")
		# Content may be taller than the viewport; the final control must be reachable.
		scroll.ensure_control_visible(panel.log_view)
		for index in 3:
			await process_frame
		_check(panel.log_view.get_global_rect().intersects(scroll.get_global_rect()), "Log cannot be reached by scrolling")
		_check(panel.button.get_global_rect().size.y >= 42, "Export button collapsed")
		surface.remove_child(panel)
		panel.queue_free()
		await process_frame
	surface.queue_free()
	if failures.is_empty():
		print("PANEL_LAYOUT_CHECKS_OK: desktop and narrow mobile container layouts")
		quit(0)
	else:
		for failure in failures:
			printerr("PANEL_LAYOUT_FAILURE: ", failure)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
