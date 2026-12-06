@tool
extends SceneTree
func _initialize():
 for c in ClassDB.get_class_list():
  if "EditorExportPlatform" in c:
   print(c, " instantiate=", ClassDB.can_instantiate(c))
 var p = ClassDB.instantiate("EditorExportPlatformIOS")
 print("PLATFORM ", p)
 if p:
  print(p.create_preset().get_property_list())
 quit()
