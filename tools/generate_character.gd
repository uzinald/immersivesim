extends SceneTree


func _initialize() -> void:
	var builder = preload("res://tools/character_scene_builder.gd").new()
	var error: Error = builder.build(root)
	if error != OK:
		push_error("Character scene generation failed: %s" % error_string(error))
	quit(0 if error == OK else 1)
