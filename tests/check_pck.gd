extends SceneTree
## Run against extracted PCKs, with no source project present.
func _initialize() -> void:
	_check.call_deferred()
func _check() -> void:
	var name: String = ProjectSettings.get_setting("application/config/name")
	var arguments := OS.get_cmdline_user_args()
	var expected_orientation := int(arguments[0]) if not arguments.is_empty() else (1 if name == "orbit_3d" else 0)
	var scene: PackedScene = load("res://main.tscn")
	assert(scene != null)
	var node := scene.instantiate()
	assert(node.get_script() != null)
	if name == "hello_2d":
		assert(node.get("counter") != null, "Global GDScript class cache failed")
	var texture: Texture2D = load("res://texture.png")
	var audio: AudioStream = load("res://tone.wav")
	assert(texture != null and texture.get_width() == 64)
	assert(audio != null and audio.get_length() > 0.1)
	if name == "orbit_3d":
		var model: PackedScene = load("res://triangle.gltf")
		assert(model != null)
		var instance := model.instantiate()
		var players := instance.find_children("*", "AnimationPlayer", true, false)
		assert(not players.is_empty())
		var found := false
		for player in players:
			for animation in player.get_animation_list():
				if "Bounce" in animation:
					found = true
		assert(found, "Imported glTF animation missing")
		var material: StandardMaterial3D = load("res://material.tres")
		assert(material != null and material.albedo_texture != null)
		assert(ProjectSettings.get_setting("display/window/handheld/orientation.ios") == expected_orientation)
		instance.free()
	else:
		assert(ProjectSettings.get_setting("display/window/handheld/orientation.ios") == expected_orientation)
	node.free()
	print("PCK_LOAD_OK: ", name, " scenes, GDScript, textures, audio, settings", " + glTF/material/animation" if name == "orbit_3d" else "")
	quit()
