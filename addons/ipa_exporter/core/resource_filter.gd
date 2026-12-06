@tool
extends EditorExportPlugin
## Scoped to our export only. Godot 4.7.2 exposes preset getters but no filter setters.
## Use the supported export-plugin callbacks to exclude tools and add project data.
const Files = preload("project_files.gd")
var output_directory := ""
var error := ""
var messages: Array[String] = []

func _get_name() -> String:
	return "000_IPAExporterResourceFilter" # Godot sorts filters by name, before GDScript remapping.

func excluded(path: String) -> bool:
	var rules := Files.new()
	rules.output_directory = output_directory
	return rules.excluded(path)

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if excluded(path):
		skip()

func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
	_add_data_files("res://")

func _add_data_files(directory: String) -> void:
	if directory != "res://" and FileAccess.file_exists(directory.path_join(".gdignore")):
		return
	var dir := DirAccess.open(directory)
	if dir == null:
		error = "Cannot read data directory: " + directory
		return
	for name in dir.get_files():
		var path := directory.path_join(name)
		if name.begins_with(".") or excluded(path):
			continue
		if name.get_extension().to_lower() in ["json", "csv", "txt"]:
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null:
				error = "Cannot read data file: " + path
			else:
				add_file(path, file.get_buffer(file.get_length()), false)
	for name in dir.get_directories():
		var path := directory.path_join(name)
		if name.begins_with(".") or dir.is_link(name):
			continue
		if excluded(path + "/"):
			messages.append("Skipped directory: " + path)
			continue
		_add_data_files(path)
