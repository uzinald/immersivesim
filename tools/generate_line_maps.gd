extends SceneTree

# Builds distance-to-line maps for the belly art. The shading shader uses them to keep the painted
# shadow attached to every drawn line (silhouette outline, navel) while the rest of the shading
# stretches freely. Re-run after changing the belly art:
#   godot --headless --path . --script res://tools/generate_line_maps.gd
#
# Each map covers MAP_RECT in canvas (2600x3600) pixels. A pixel stores sqrt(distance / MAX_DISTANCE)
# in all channels, where distance is the pixel distance to the nearest dark stroke or art edge.
const MAP_RECT := Rect2i(900, 1450, 800, 560)
const MAX_DISTANCE := 256.0
const DARK_LINE := 0.45 # luminance below this counts as ink
const ALPHA_EDGE := 0.5
const SOURCES := {
	"belly_lines_1": ["res://art/parts/belly/belly_base_w1.png", Vector2i(0, 0)],
	"belly_lines_2": ["res://art/parts/belly/belly_base_w2.png", Vector2i(0, 0)],
	"belly_lines_3": ["res://art/parts/belly/belly_base_w3.png", Vector2i(0, 0)],
}


func _initialize() -> void:
	var directory_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://art/line_maps"))
	if directory_error != OK:
		push_error("Cannot create line map directory: %s" % error_string(directory_error))
		quit(1)
		return
	for map_name in SOURCES:
		var source: Array = SOURCES[map_name]
		var art := Image.load_from_file(ProjectSettings.globalize_path(source[0]))
		if art == null:
			push_error("Cannot load " + str(source[0]))
			quit(1)
			return
		art.convert(Image.FORMAT_RGBA8)
		var distance := _distance_to_lines(art, source[1])
		var image := Image.create_empty(MAP_RECT.size.x, MAP_RECT.size.y, false, Image.FORMAT_L8)
		for y in range(MAP_RECT.size.y):
			for x in range(MAP_RECT.size.x):
				var value := sqrt(clampf(distance[y * MAP_RECT.size.x + x] / MAX_DISTANCE, 0.0, 1.0))
				image.set_pixel(x, y, Color(value, value, value))
		var path := "res://art/line_maps/%s.png" % map_name
		var error := image.save_png(path)
		if error != OK:
			push_error("Cannot save line map %s: %s" % [path, error_string(error)])
			quit(1)
			return
		print("Generated ", path)
	quit()


func _is_line(art: Image, art_origin: Vector2i, canvas: Vector2i) -> bool:
	var local := canvas - art_origin
	if local.x < 0 or local.y < 0 or local.x >= art.get_width() or local.y >= art.get_height():
		return true
	var pixel := art.get_pixelv(local)
	if pixel.a < ALPHA_EDGE:
		return true
	if pixel.get_luminance() < DARK_LINE:
		return true
	for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var neighbor: Vector2i = local + step
		if neighbor.x < 0 or neighbor.y < 0 or neighbor.x >= art.get_width() or neighbor.y >= art.get_height():
			return true
		if art.get_pixelv(neighbor).a < ALPHA_EDGE:
			return true
	return false


# Two-pass chamfer distance transform (axis step 1, diagonal step sqrt(2)).
func _distance_to_lines(art: Image, art_origin: Vector2i) -> PackedFloat32Array:
	var width := MAP_RECT.size.x
	var height := MAP_RECT.size.y
	var far := 100000.0
	var distance := PackedFloat32Array()
	distance.resize(width * height)
	for y in range(height):
		for x in range(width):
			var canvas := Vector2i(MAP_RECT.position.x + x, MAP_RECT.position.y + y)
			distance[y * width + x] = 0.0 if _is_line(art, art_origin, canvas) else far
	var diagonal := sqrt(2.0)
	for y in range(height):
		for x in range(width):
			var index := y * width + x
			var best := distance[index]
			if x > 0:
				best = minf(best, distance[index - 1] + 1.0)
			if y > 0:
				best = minf(best, distance[index - width] + 1.0)
				if x > 0:
					best = minf(best, distance[index - width - 1] + diagonal)
				if x < width - 1:
					best = minf(best, distance[index - width + 1] + diagonal)
			distance[index] = best
	for y in range(height - 1, -1, -1):
		for x in range(width - 1, -1, -1):
			var index := y * width + x
			var best := distance[index]
			if x < width - 1:
				best = minf(best, distance[index + 1] + 1.0)
			if y < height - 1:
				best = minf(best, distance[index + width] + 1.0)
				if x < width - 1:
					best = minf(best, distance[index + width + 1] + diagonal)
				if x > 0:
					best = minf(best, distance[index + width - 1] + diagonal)
			distance[index] = best
	return distance
