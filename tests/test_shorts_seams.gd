extends SceneTree

const OFFSET := Vector2(750, 1500)
const SIZE := Vector2i(1100, 800)
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var character := (load("res://scenes/idle_character.tscn") as PackedScene).instantiate()
	character.position = -OFFSET
	viewport.add_child(character)
	character.set_process(false)
	var params: RigParams = character.get("params")
	params.idle_breath_strength = 0.0
	params.idle_shift_strength = 0.0
	character.call("_process", 0.0)
	await _settle()
	var rest := viewport.get_texture().get_image()
	var interaction = character.get("_interaction")
	var output := OS.get_environment("RIG_TEST_OUTPUT")
	for sample in [
		[Vector2(1060, 1770), Vector2(-40, 35), "belly", 2],
		[Vector2(1540, 1770), Vector2(40, 35), "belly", 3],
		[Vector2(1010, 1980), Vector2(40, -40), "leg_right", 0],
		[Vector2(1600, 1980), Vector2(-40, -40), "leg_left", 0],
		[Vector2(1300, 2050), Vector2(-30, -40), "hips", 0],
	]:
		var point: Vector2 = sample[0]
		var movement: Vector2 = sample[1]
		var hits: Array = interaction.call("_hit_test", point)
		if hits.is_empty() or str(hits[0]["surface"].polygon.name) != sample[2]:
			push_error("Expected %s at seam test position %s" % [sample[2], point])
			failures += 1
			continue
		character.call("begin_surface_interaction", point)
		_step(character, 12)
		character.call("move_surface_interaction", point + movement)
		_step(character, 1)
		await _settle()
		var pressed := viewport.get_texture().get_image()
		var gaps := _new_gaps(rest, pressed)
		if gaps > sample[3]:
			push_error("Contact at %s created %d interior transparent pixels" % [point, gaps])
			failures += 1
		if not output.is_empty():
			pressed.save_png(output.path_join("seam_%d_%d.png" % [int(point.x), int(point.y)]))
		character.call("end_surface_interaction")
		_step(character, 180)
		await _settle()
		if viewport.get_texture().get_image().get_data() != rest.get_data():
			push_error("Artwork did not return to rest after contact at " + str(point))
			failures += 1
	if not output.is_empty():
		rest.save_png(output.path_join("seam_rest.png"))
	for state in [[0.5, 1.0], [1.0, 0.0], [1.0, 1.0]]:
		params.body_weight = state[0]
		params.stomach_fullness = state[1]
		_settle_state(character)
		await _settle()
		var gaps := _new_gaps(rest, viewport.get_texture().get_image())
		if gaps > 0:
			push_error("Body state %s created %d interior transparent pixels" % [state, gaps])
			failures += 1
	for state in [[0.0, 0.0], [1.0, 1.0]]:
		params.body_weight = state[0]
		params.stomach_fullness = state[1]
		_settle_state(character)
		await _settle()
		var shaped_rest := viewport.get_texture().get_image()
		for sample in [
			[Vector2(1060, 1770), "belly", Vector2(-30, 20)],
			[Vector2(1010, 1980), "leg_right", Vector2(30, -30)],
			[Vector2(1600, 1980), "leg_left", Vector2(-30, -30)],
		]:
			var point := _find_part_near(interaction, sample[0], sample[1])
			if point.x < 0:
				push_error("No %s near the shaped seam" % sample[1])
				failures += 1
				continue
			character.call("begin_surface_interaction", point)
			_step(character, 12)
			character.call("move_surface_interaction", point + sample[2])
			_step(character, 1)
			await _settle()
			var gaps := _new_gaps(shaped_rest, viewport.get_texture().get_image())
			if gaps > 0:
				push_error("Shaped contact at %s created %d interior transparent pixels" % [point, gaps])
				failures += 1
			character.call("end_surface_interaction")
			_step(character, 180)
			await _settle()
			if viewport.get_texture().get_image().get_data() != shaped_rest.get_data():
				push_error("Shaped artwork did not return to rest after contact")
				failures += 1
	viewport.queue_free()
	if failures == 0:
		print("Rendered shorts seam checks passed.")
	quit(0 if failures == 0 else 1)


func _new_gaps(rest: Image, current: Image) -> int:
	rest.convert(Image.FORMAT_RGBA8)
	current.convert(Image.FORMAT_RGBA8)
	var before := rest.get_data()
	var after := current.get_data()
	var gaps := 0
	for y in range(5, SIZE.y - 5):
		for x in range(5, SIZE.x - 5):
			var i := (y * SIZE.x + x) * 4 + 3
			if before[i] != 255 or after[i] >= 32:
				continue
			var interior := true
			for offset in [Vector2i(-4, 0), Vector2i(4, 0), Vector2i(0, -4), Vector2i(0, 4),
					Vector2i(-4, -4), Vector2i(4, -4), Vector2i(-4, 4), Vector2i(4, 4)]:
				var neighbor: int = ((y + offset.y) * SIZE.x + x + offset.x) * 4 + 3
				if before[neighbor] <= 245:
					interior = false
					break
			if interior:
				gaps += 1
	return gaps


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _step(character: Node, frames: int) -> void:
	var clothing: Node = character.get("_clothing")
	for i in range(frames):
		character.call("_process", 1.0 / 60.0)
		clothing.call("_process", 1.0 / 60.0)


func _settle_state(character: Node) -> void:
	_step(character, 60)


func _find_part_near(interaction: RefCounted, center: Vector2, part: String) -> Vector2:
	for radius in [0, 20, 40, 60, 80]:
		for y in range(-radius, radius + 1, 20):
			for x in range(-radius, radius + 1, 20):
				var point := center + Vector2(x, y)
				var hits: Array = interaction.call("_hit_test", point)
				if not hits.is_empty() and str(hits[0]["surface"].polygon.name) == part:
					return point
	return Vector2(-1, -1)
