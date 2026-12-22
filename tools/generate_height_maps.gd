extends SceneTree

const SIZE := 256
const MAPS := {
	# belly.png is built from the belly silhouette; it is not regenerated here.
	# Two bust highlights, in chest piece UV.
	"chest": [
		[Vector2(0.25, 0.52), Vector2(0.22, 0.38), 0.85],
		[Vector2(0.75, 0.52), Vector2(0.22, 0.38), 0.85],
	],
	"leg_right": [[Vector2(0.48, 0.20), Vector2(0.43, 0.21), 1.0]],
	"leg_left": [[Vector2(0.52, 0.20), Vector2(0.43, 0.21), 1.0]],
}


func _initialize() -> void:
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://art/height_maps"))
	if directory_error != OK:
		push_error("Cannot create height map directory: %s" % error_string(directory_error))
		quit(1)
		return
	for part in MAPS:
		var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_L8)
		for y in range(SIZE):
			for x in range(SIZE):
				var uv := Vector2(float(x) / (SIZE - 1), float(y) / (SIZE - 1))
				var height := 0.0
				for feature in MAPS[part]:
					var relative: Vector2 = (uv - feature[0]) / feature[1]
					height = maxf(height, float(feature[2]) * exp(-1.5 * relative.length_squared()))
				image.set_pixel(x, y, Color(height, height, height))
		var path := "res://art/height_maps/%s.png" % part
		var error := image.save_png(path)
		if error != OK:
			push_error("Cannot save height map %s: %s" % [path, error_string(error)])
			quit(1)
			return
		print("Generated ", path)
	quit()
