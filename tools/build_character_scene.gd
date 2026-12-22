@tool
extends EditorScript


func _run() -> void:
	var builder = preload("res://tools/character_scene_builder.gd").new()
	var error: Error = builder.build(get_editor_interface().get_base_control())
	if error != OK:
		push_error("Character scene generation failed: %s" % error_string(error))
