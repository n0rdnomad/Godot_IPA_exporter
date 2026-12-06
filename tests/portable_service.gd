@tool
extends "res://addons/ipa_exporter/core/export_service.gd"
## Test harness only: exercise the real mobile backend on the macOS test host.
## The resulting PCK/IPA are real; this is not evidence of an on-device Xogot run.
func _host_info() -> Dictionary:
	return Host.classify("iOS", {"EditorExportPlatformIOS": false, "PCKPacker": true, "ZIPReader": true, "ZIPPacker": true})
