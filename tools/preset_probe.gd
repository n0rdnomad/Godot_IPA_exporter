@tool
extends SceneTree
func _initialize() -> void:
 for method in ClassDB.class_get_method_list("EditorExportPreset", true):
  print(method.name)
 quit()
