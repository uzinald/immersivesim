extends SceneTree

const RENDER_SCALE := 0.25
const RENDER_SIZE := Vector2i(650, 900)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = RENDER_SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var character := (load("res://scenes/character_generated.tscn") as PackedScene).instantiate()
	character.scale = Vector2.ONE * RENDER_SCALE
	viewport.add_child(character)
	character.set_process(false)
	_restore_bones(character)
	var shading := {}
	for part in ["head", "neck", "belly", "chest", "leg_right", "leg_left"]:
		var polygon := character.get_node(part) as Polygon2D
		shading[part] = polygon.material
		polygon.material = null
	var clothing: Node = character.get("_clothing")
	var hidden: Array[Node2D] = []
	for id in clothing.get("_overlays"):
		for record in clothing.get("_overlays")[id]:
			var node: Node2D = record["node"]
			if node.visible:
				node.visible = false
				hidden.append(node)
	await _settle()
	var unshaded_rest := viewport.get_texture().get_image()
	for node in hidden:
		node.visible = true
	for part in shading:
		(character.get_node(part) as Polygon2D).material = shading[part]
	await _settle()
	var rest := viewport.get_texture().get_image()

	character.set("_breath_phase", 0.0)
	character.call("_process", 60.0 / 14.0 * 0.42)
	await _settle()
	var inhale := viewport.get_texture().get_image()

	var params: RigParams = character.get("params")
	params.idle_breath_strength = 0.0
	character.call("_process", 0.0)
	await _settle()
	var shift_start := viewport.get_texture().get_image()
	character.call("_process", 3.0)
	await _settle()
	var shift_end := viewport.get_texture().get_image()

	viewport.remove_child(character)
	character.queue_free()
	var reference := Node2D.new()
	reference.scale = Vector2.ONE * RENDER_SCALE
	viewport.add_child(reference)
	var layout_file := FileAccess.open("res://art/layout.json", FileAccess.READ)
	var layout: Dictionary = JSON.parse_string(layout_file.get_as_text())
	var pieces: Array = layout["pieces"]
	for index in range(pieces.size()):
		var piece: Dictionary = pieces[index]
		var sprite := Sprite2D.new()
		sprite.texture = load(piece["texture"]) as Texture2D
		sprite.centered = false
		sprite.position = Vector2(piece["x"], piece["y"])
		reference.add_child(sprite)
	await _settle()
	var expected := viewport.get_texture().get_image()

	viewport.remove_child(reference)
	reference.queue_free()
	var isolated := (load("res://scenes/character_generated.tscn") as PackedScene).instantiate()
	isolated.scale = Vector2.ONE * RENDER_SCALE
	for child in isolated.get_children():
		if child is Polygon2D and child.name != "chest":
			child.visible = false
	viewport.add_child(isolated)
	isolated.set_process(false)
	_restore_bones(isolated)
	await _settle()
	var torso_rest := viewport.get_texture().get_image()
	var left_chest := isolated.get_node("%chest_R_fx") as Bone2D
	left_chest.rotation = deg_to_rad(3.0)
	await _settle()
	var torso_moved := viewport.get_texture().get_image()

	var output := OS.get_environment("RIG_TEST_OUTPUT")
	if not output.is_empty():
		rest.save_png(output.path_join("rig_rest.png"))
		inhale.save_png(output.path_join("rig_inhale.png"))
		expected.save_png(output.path_join("rig_reference.png"))
		shift_start.save_png(output.path_join("rig_shift_start.png"))
		shift_end.save_png(output.path_join("rig_shift_end.png"))

	rest.convert(Image.FORMAT_RGBA8)
	unshaded_rest.convert(Image.FORMAT_RGBA8)
	inhale.convert(Image.FORMAT_RGBA8)
	expected.convert(Image.FORMAT_RGBA8)
	torso_rest.convert(Image.FORMAT_RGBA8)
	torso_moved.convert(Image.FORMAT_RGBA8)
	shift_start.convert(Image.FORMAT_RGBA8)
	shift_end.convert(Image.FORMAT_RGBA8)
	var rest_data := rest.get_data()
	var unshaded_rest_data := unshaded_rest.get_data()
	var inhale_data := inhale.get_data()
	var expected_data := expected.get_data()
	var torso_rest_data := torso_rest.get_data()
	var torso_moved_data := torso_moved.get_data()
	var shift_start_data := shift_start.get_data()
	var shift_end_data := shift_end.get_data()
	var visible_pixels := 0
	var changed := [0, 0, 0]
	var rest_error := 0
	var left_change := 0
	var right_change := 0
	var shift_changes := [0, 0, 0, 0]
	for y in range(RENDER_SIZE.y):
		for x in range(RENDER_SIZE.x):
			var offset := (y * RENDER_SIZE.x + x) * 4
			var pixel_change := 0
			var torso_change := 0
			var shift_change := 0
			for channel in range(4):
				var i := offset + channel
				rest_error += absi(int(unshaded_rest_data[i]) - int(expected_data[i]))
				pixel_change += absi(int(rest_data[i]) - int(inhale_data[i]))
				torso_change += absi(int(torso_rest_data[i]) - int(torso_moved_data[i]))
				shift_change += absi(int(shift_start_data[i]) - int(shift_end_data[i]))
			if expected_data[offset + 3] > 0:
				visible_pixels += 1
			if pixel_change > 5:
				changed[0 if y < 300 else (1 if y < 550 else 2)] += 1
			if torso_change > 5:
				if x < 1260 * RENDER_SCALE:
					left_change += 1
				elif x > 1340 * RENDER_SCALE:
					right_change += 1
			if shift_change > 5:
				if y < 200:
					shift_changes[0] += 1
				elif y >= 300 and y < 570 and x < 225:
					shift_changes[1] += 1
				elif y >= 300 and y < 570 and x > 425:
					shift_changes[2] += 1
				elif y >= 550:
					shift_changes[3] += 1
	var mean_error := float(rest_error) / float(RENDER_SIZE.x * RENDER_SIZE.y * 4)
	print("Visible pixels: ", visible_pixels, "; rest mean channel error: ", mean_error, "; changed pixels by body region: ", changed, "; left/right torso changes: ", left_change, "/", right_change, "; head/arms/legs shifts: ", shift_changes)
	var passed: bool = visible_pixels > 10000 and mean_error < 0.5 and changed[0] > 100 and changed[1] > 100 and changed[2] > 20 and left_change > 100 and right_change < 10 and shift_changes[0] > 50 and shift_changes[1] > 50 and shift_changes[2] > 50 and shift_changes[3] > 50
	if not passed:
		push_error("Skeletal render did not match the rest art or move across the body.")
	viewport.queue_free()

	params.idle_breath_strength = 2.0
	var stage_view := SubViewport.new()
	stage_view.size = Vector2i(1280, 720)
	stage_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage_view)
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	stage_view.add_child(stage)
	stage.set_process(false)
	var stage_character := stage.get_node("Character") as Node2D
	stage_character.set_process(false)
	await _settle()
	var stage_image := stage_view.get_texture().get_image()
	var back := _stage_pixel(stage_image, stage_character, Vector2(-500, 1400))
	var seat := _stage_pixel(stage_image, stage_character, Vector2(-500, 2050))
	var deep_seat := _stage_pixel(stage_image, stage_character, Vector2(-500, 2500))
	var opposite_seat := _stage_pixel(stage_image, stage_character, Vector2(3100, 2500))
	var front := _stage_pixel(stage_image, stage_character, Vector2(-500, 2700))
	var floor_color := _stage_pixel(stage_image, stage_character, Vector2(-500, 3150))
	if not seat.is_equal_approx(deep_seat) or not seat.is_equal_approx(opposite_seat) \
			or seat.is_equal_approx(back) or seat.is_equal_approx(front) \
			or front.is_equal_approx(floor_color):
		push_error("Couch render does not have the expected wide, deep seat and back.")
		passed = false
	if not output.is_empty():
		stage_image.save_png(output.path_join("stage_preview.png"))
		stage_character.call("_process", 3.0)
		await _settle()
		stage_view.get_texture().get_image().save_png(output.path_join("stage_preview_motion.png"))
		stage.call("_zoom_at", Vector2(640, 300), 2.0)
		await _settle()
		stage_view.get_texture().get_image().save_png(output.path_join("stage_preview_zoom.png"))
	stage_view.queue_free()
	quit(0 if passed else 1)


func _stage_pixel(image: Image, character: Node2D, canvas_position: Vector2) -> Color:
	var position := character.position + canvas_position * character.scale
	return image.get_pixelv(Vector2i(position.round()))


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _restore_bones(character: Node2D) -> void:
	var skeleton := character.get_node("Skeleton2D") as Skeleton2D
	for index in range(skeleton.get_bone_count()):
		skeleton.get_bone(index).apply_rest()
