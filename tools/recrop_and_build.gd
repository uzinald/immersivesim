@tool
extends EditorScript
## Re-crops edited w1 art from art/parts into art/pieces using the EXISTING
## bounds in art/layout.json (so UVs/maps/rigs stay aligned), reimports only the
## pieces that changed, then rebuilds the character scene.
## Run: File > Run in the script editor (Ctrl+Shift+X).

const MANIFEST := "res://art/manifest.json"
const LAYOUT := "res://art/layout.json"
const REBUILD := false  # set false to only recrop + reimport


func _run() -> void:
	var manifest: Dictionary = _read_json(MANIFEST)
	var layout: Dictionary = _read_json(LAYOUT)
	if manifest.is_empty() or layout.is_empty():
		return

	# Active + available entries, de-duplicated by texture path.
	var entries := {}
	for key in ["pieces", "available"]:
		for p in layout.get(key, []):
			entries[p["texture"]] = p

	var changed := PackedStringArray()
	for tex_path: String in entries:
		var p: Dictionary = entries[tex_path]
		var variant = manifest["slots"].get(p["slot"], {}).get("variants", {}).get(p["variant"], {})
		var src_path: String = variant.get("stages", {}).get("w1", "")
		if src_path == "" or not FileAccess.file_exists(src_path):
			push_warning("Missing source for %s_%s (%s)" % [p["slot"], p["variant"], src_path])
			continue
		var src := Image.load_from_file(ProjectSettings.globalize_path(src_path))
		if src == null:
			continue
		src.convert(Image.FORMAT_RGBA8)
		var rect := Rect2i(int(p["x"]), int(p["y"]), int(p["w"]), int(p["h"]))
		if not Rect2i(Vector2i.ZERO, src.get_size()).encloses(rect):
			push_error("%s: layout rect %s is outside source %s, skipped" % [tex_path, rect, src.get_size()])
			continue
		var crop := src.get_region(rect)

		var out_abs := ProjectSettings.globalize_path(tex_path)
		if FileAccess.file_exists(tex_path):
			var old := Image.load_from_file(out_abs)
			if old != null:
				old.convert(Image.FORMAT_RGBA8)
				if old.get_size() == crop.get_size() and old.get_data() == crop.get_data():
					continue  # unchanged
		var err := crop.save_png(out_abs)
		if err != OK:
			push_error("Failed to save %s: %s" % [tex_path, error_string(err)])
			continue
		changed.append(tex_path)
		print("Recropped ", tex_path)

	if changed.is_empty():
		print("No piece changes detected.")
	else:
		var fs := EditorInterface.get_resource_filesystem()
		fs.update_file(changed[0])  # make sure the scanner knows about the files
		fs.reimport_files(changed)
		print("Reimported %d piece(s)." % changed.size())

	if REBUILD:
		var builder = preload("res://tools/character_scene_builder.gd").new()
		var error: Error = builder.build(EditorInterface.get_base_control())
		if error != OK:
			push_error("Character scene generation failed: %s" % error_string(error))
		else:
			print("Character scene rebuilt. Reopen character_generated.tscn / idle_character.tscn if open.")


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cannot open " + path)
		return {}
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}
