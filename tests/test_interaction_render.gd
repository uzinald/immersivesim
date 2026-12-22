extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	viewport.add_child(stage)
	stage.set_process(false)
	var character := stage.get_node("Character") as Node2D
	character.set_process(false)
	await _finish_menu_slide(stage)
	var params: RigParams = character.get("params")
	params.idle_breath_strength = 0.0
	params.idle_shift_strength = 0.0
	_settle_state(character)
	stage.call("_zoom_at", Vector2(640, 350), 2.0)
	await _settle()
	var baseline := viewport.get_texture().get_image()
	var point := character.get_global_transform_with_canvas() * Vector2(1300, 1740)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = point
	stage.call("_unhandled_input", press)
	_step(character, 12)
	await _settle()
	var pressed := viewport.get_texture().get_image()
	var result := _difference(baseline, pressed, point, 155.0)
	print("Rendered belly slap changes: ", result)
	_check(result[0] > 100 and result[1] == 0, "Slap did not produce a localized visible response")
	var output := OS.get_environment("RIG_TEST_OUTPUT")
	if not output.is_empty():
		baseline.save_png(output.path_join("interaction_rest.png"))
		pressed.save_png(output.path_join("interaction_poke.png"))

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = point
	stage.call("_input", release)
	_step(character, 180)
	await _settle()
	var restored := viewport.get_texture().get_image()
	_check(_difference(baseline, restored, point, INF)[0] == 0, "Released poke did not restore the artwork")

	(character.get_node("%belly_root_fx") as Bone2D).rotation = 0.1
	(character.get_node("%chest_R_fx") as Bone2D).rotation = 0.08
	(character.get_node("%hip_R_fx") as Bone2D).rotation = 0.07
	_settle_state(character)
	await _settle()
	var posed := viewport.get_texture().get_image()
	var interaction = character.get("_interaction")
	for sample in [
		[Vector2(1300, 1740), "belly"],
		[Vector2(1100, 1250), "chest"],
		[Vector2(1100, 2250), "leg_right"],
	]:
		var position: Vector2 = sample[0]
		var hits: Array = interaction.call("_hit_test", position)
		_check(not hits.is_empty() and str(hits[0]["surface"].polygon.name) == sample[1],
			"Hit testing missed the posed " + str(sample[1]))
		var polygon := character.get_node(sample[1]) as Polygon2D
		polygon.visible = false
		await _settle()
		var hidden := viewport.get_texture().get_image()
		_check(_difference(posed, hidden, Vector2.ZERO, INF)[0] > 0,
			"Hit testing selected an invisible part: " + str(sample[1]))
		polygon.visible = true
		await _settle()
	character.call("_process", 0.0)
	await _settle()

	params.body_weight = 1.0
	params.stomach_fullness = 1.0
	params.cheek_fullness = 1.0
	_settle_state(character)
	await _settle()
	var fuller := viewport.get_texture().get_image()
	_check(_difference(baseline, fuller, point, INF)[0] > 100, "Body state did not visibly change the character")
	if not output.is_empty():
		fuller.save_png(output.path_join("interaction_fuller.png"))
		stage.set("_view_center", Vector2(1300, 1000))
		stage.call("_fit_character")
		await _settle()
		viewport.get_texture().get_image().save_png(output.path_join("interaction_fuller_face.png"))
		stage.set("_view_center", Vector2(1300, 1850))
		stage.call("_fit_character")
	params.body_weight = 0.0
	params.stomach_fullness = 0.0
	params.cheek_fullness = 0.0
	_settle_state(character)
	await _settle()
	if not output.is_empty():
		viewport.get_texture().get_image().save_png(output.path_join("interaction_leaner.png"))
		stage.get_node("TuningPanel").visible = true
		await _settle()
		viewport.get_texture().get_image().save_png(output.path_join("interaction_tuning.png"))

	stage.queue_free()
	await process_frame
	await _test_preview_contact(viewport)
	viewport.queue_free()
	quit(0 if failures == 0 else 1)


func _test_preview_contact(viewport: SubViewport) -> void:
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	viewport.add_child(stage)
	stage.set_process(false)
	var character := stage.get_node("Character") as Node2D
	character.set_process(false)
	await _finish_menu_slide(stage)
	character.call("set_animation_mode", 0)
	var params: RigParams = character.get("params")
	var interaction = character.get("_interaction")
	var belly = interaction.get("_by_name")["belly"]
	stage.call("_zoom_at", Vector2(640, 350), 2.0)
	for weight in [0.0, 0.9, 1.0]:
		params.body_weight = weight
		_settle_state(character)
		await _settle()
		var baseline := viewport.get_texture().get_image()
		var shape_vertices: PackedVector2Array = belly.polygon.polygon.duplicate()
		var artwork_positions: PackedByteArray = belly.position_texture.get_image().get_data()
		var point := Vector2(1300, 1740)
		_check(character.call("begin_surface_interaction", point),
			"Could not touch the belly at weight %s" % weight)
		_check(belly.active and belly.slap_time >= 0.0, "Touch did not select the belly at weight %s" % weight)
		_step(character, 12)
		character.call("move_surface_interaction", point + Vector2(70, 30))
		_step(character, 1)
		_check(belly.polygon.polygon != shape_vertices \
			and belly.position_texture.get_image().get_data() == artwork_positions,
			"Contact must deform the mesh without moving its artwork sampling coordinates")
		var material := (character.get_node("belly") as Polygon2D).material as ShaderMaterial
		var front := (character.get_node("belly_transition_front") as Polygon2D).material as ShaderMaterial
		material.set_shader_parameter("pressure_depth", 0.0)
		front.set_shader_parameter("pressure_depth", 0.0)
		await _settle()
		var changed := _difference(baseline, viewport.get_texture().get_image(),
			character.get_global_transform_with_canvas() * point, 155.0)
		_check(changed[0] > 50 and changed[1] <= 5,
			"Belly artwork did not visibly deform locally at weight %s: %s" % [weight, changed])
		character.call("end_surface_interaction")
		_step(character, 180)
		await _settle()
		_check(_difference(baseline, viewport.get_texture().get_image(), Vector2.ZERO, INF)[0] == 0,
			"Belly artwork did not return to rest at weight %s" % weight)
	stage.set("_view_center", Vector2(1300, 2050))
	stage.call("_fit_character")
	var output := OS.get_environment("RIG_TEST_OUTPUT")
	for weight in [0.0, 0.5, 1.0]:
		params.body_weight = weight
		_settle_state(character)
		await _settle()
		if not output.is_empty():
			viewport.get_texture().get_image().save_png(output.path_join("preview_legs_%s.png" % int(weight * 100)))
		if weight == 1.0:
			for sample in [["leg_right", Vector2(820, 2300)], ["leg_left", Vector2(1778, 2300)]]:
				var hits: Array = interaction.call("_hit_test", sample[1])
				_check(not hits.is_empty() and str(hits[0]["surface"].polygon.name) == sample[0],
					"Stage-two outer thigh is clipped or cannot be touched: " + sample[0])
		for sample in [["leg_right", Vector2(930, 2260)], ["leg_left", Vector2(1690, 2260)]]:
			var leg = interaction.get("_by_name")[sample[0]]
			var positions: PackedByteArray = leg.position_texture.get_image().get_data()
			var baseline := viewport.get_texture().get_image()
			_check(character.call("begin_surface_interaction", sample[1]) and leg.active,
				"Could not touch %s at weight %s" % [sample[0], weight])
			_step(character, 3)
			_check(leg.position_texture.get_image().get_data() == positions \
				and (leg.polygon.material as ShaderMaterial).get_shader_parameter("pressure_depth") > 0.0,
				"Leg contact lost its artwork coordinates or pressure shading")
			if weight == 1.0:
				await _settle()
				var screen_point: Vector2 = character.get_global_transform_with_canvas() * sample[1]
				var changed := _difference(baseline, viewport.get_texture().get_image(), screen_point, 155.0)
				_check(changed[0] > 20, "Stage-two leg contact was not visibly rendered: " + sample[0])
			character.call("end_surface_interaction")
			_step(character, 180)
			await _settle()
	stage.queue_free()


func _difference(first: Image, second: Image, center: Vector2, radius: float) -> Array[int]:
	first.convert(Image.FORMAT_RGBA8)
	second.convert(Image.FORMAT_RGBA8)
	var a := first.get_data()
	var b := second.get_data()
	var changed := 0
	var outside := 0
	for y in range(first.get_height()):
		for x in range(first.get_width()):
			var offset := (y * first.get_width() + x) * 4
			var difference := 0
			for channel in range(4):
				difference += absi(int(a[offset + channel]) - int(b[offset + channel]))
			if difference > 6:
				changed += 1
				if Vector2(x, y).distance_to(center) > radius:
					outside += 1
	return [changed, outside]


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _finish_menu_slide(stage: Node) -> void:
	var menu := stage.get_node_or_null("ClothingMenu")
	if menu == null:
		return
	for i in range(120):
		if float(menu.get("_slide")) >= 0.999:
			return
		await process_frame


func _step(character: Node, frames: int) -> void:
	var clothing: Node = character.get("_clothing")
	for i in range(frames):
		character.call("_process", 1.0 / 60.0)
		clothing.call("_process", 1.0 / 60.0)


func _settle_state(character: Node) -> void:
	_step(character, 60)


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
