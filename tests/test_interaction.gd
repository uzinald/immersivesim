extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	var character := stage.get_node("Character") as Node2D
	character.set_process(false)
	var params: RigParams = character.get("params")
	params.idle_breath_strength = 0.0
	params.idle_shift_strength = 0.0
	character.call("_process", 0.0)
	var interaction = character.get("_interaction")
	var belly = interaction.get("_by_name")["belly"]
	var leg = interaction.get("_by_name")["leg_right"]
	var torso = interaction.get("_by_name")["chest"]
	var belly_rest: PackedVector2Array = belly.polygon.polygon.duplicate()
	var torso_rest: PackedVector2Array = torso.polygon.polygon.duplicate()

	var actual_press := InputEventMouseButton.new()
	actual_press.button_index = MOUSE_BUTTON_LEFT
	actual_press.pressed = true
	actual_press.position = character.get_global_transform_with_canvas() * Vector2(1300, 1740)
	root.push_input(actual_press, true)
	_check(bool(stage.get("_touching")), "Viewport input did not start a poke")
	var actual_release := actual_press.duplicate() as InputEventMouseButton
	actual_release.pressed = false
	root.push_input(actual_release, true)
	_check(not bool(stage.get("_touching")), "Viewport input did not release a poke")
	for i in range(180):
		character.call("_process", 1.0 / 60.0)

	_press(stage, character, Vector2(1300, 1740))
	_check(bool(stage.get("_touching")) and belly.slap_time >= 0.0, "A click on the visible belly did not start a slap")
	for i in range(4):
		character.call("_process", 1.0 / 60.0)
	_check(belly.amount > 0.1 and belly.polygon.polygon != belly_rest, "Slapping did not deform the belly")
	_check(torso.polygon.polygon == torso_rest, "A belly slap changed the unrelated torso")
	_release(stage, character, Vector2(1300, 1740))
	for i in range(180):
		character.call("_process", 1.0 / 60.0)
	_check(belly.polygon.polygon == belly_rest and belly.amount == 0.0, "Belly did not return to rest after release")

	_press(stage, character, Vector2(1300, 1740))
	_release(stage, character, Vector2(1300, 1740))
	var maximum := 0.0
	var minimum := 0.0
	var rebounded := false
	for i in range(48):
		character.call("_process", 1.0 / 60.0)
		maximum = maxf(maximum, belly.amount)
		minimum = minf(minimum, belly.amount)
		if minimum < -0.05 and belly.amount > 0.05:
			rebounded = true
	_check(maximum > 0.4 and minimum < -0.1 and rebounded,
		"A quick slap did not compress, recoil, and jiggle")
	for i in range(180):
		character.call("_process", 1.0 / 60.0)

	_press(stage, character, Vector2(1100, 1250))
	for i in range(12):
		character.call("_process", 1.0 / 60.0)
	_check(torso.polygon.polygon != torso_rest, "Chest contact did not deform the touched area")
	var far_vertex_unchanged := false
	for i in range(torso.uvs.size()):
		if torso.uvs[i].x > 700.0 and torso.uvs[i].y > 350.0:
			# The flesh spring has a vanishing tail far from the finger; anything under 0.05px is unmoved.
			far_vertex_unchanged = (torso.polygon.polygon[i] - torso_rest[i]).length() < 0.05
	_check(far_vertex_unchanged and belly.polygon.polygon == belly_rest,
		"Chest contact affected a distant or unrelated body region")
	_release(stage, character, Vector2(1100, 1250))
	for i in range(180):
		character.call("_process", 1.0 / 60.0)

	_press(stage, character, Vector2(1300, 1740))
	_move(stage, character, Vector2(1350, 1750))
	character.call("_process", 1.0 / 60.0)
	_check(belly.target > 0.0 and belly.drag.length() > 0.0 and belly.slap_time < 0.0,
		"Dragging did not switch from slap to rub")
	for i in range(90):
		character.call("_process", 1.0 / 60.0)
	_check(belly.amount > 0.95 and belly.amount <= 1.0 and absf(belly.velocity) < 0.05,
		"Rub did not settle into a firm, stable deformation")
	_move(stage, character, Vector2(1100, 2250))
	character.call("_process", 1.0 / 60.0)
	_check(leg.target > 0.0 and belly.target == 0.0, "Rubbing did not transfer to the part under the cursor")
	_release(stage, character, Vector2(1100, 2250))
	for i in range(180):
		character.call("_process", 1.0 / 60.0)

	_press(stage, character, Vector2(1300, 1740))
	for i in range(12):
		character.call("_process", 1.0 / 60.0)
	stage.call("_on_mouse_exited")
	_check(not bool(stage.get("_touching")) and not interaction.call("is_active"), "Losing the mouse did not end contact")
	for i in range(180):
		character.call("_process", 1.0 / 60.0)
	var shorts_hits: Array = interaction.call("_hit_test", Vector2(1155, 1951))
	_check(_has_part(shorts_hits, "hips") and _has_part(shorts_hits, "leg_right"), "Shorts contact did not reach the leg beneath")
	var shorts = interaction.get("_by_name")["hips"]
	var shorts_rest: PackedVector2Array = shorts.polygon.polygon.duplicate()
	for sample in [
		[Vector2(1060, 1770), "belly"],
		[Vector2(1010, 1980), "leg_right"],
		[Vector2(1600, 1980), "leg_left"],
		[Vector2(1155, 1951), "hips"],
	]:
		var point: Vector2 = sample[0]
		var hits: Array = interaction.call("_hit_test", point)
		_check(not hits.is_empty() and str(hits[0]["surface"].polygon.name) == sample[1],
			"Seam test did not touch " + str(sample[1]))
		_press(stage, character, point)
		for i in range(12):
			character.call("_process", 1.0 / 60.0)
		# The shorts move only as the hips do: thigh contact leaves them alone.
		var should_move: bool = sample[1] in ["belly", "hips"]
		_check((shorts.polygon.polygon != shorts_rest) == should_move, "Unexpected shorts motion at " + str(point))
		_release(stage, character, point)
		for i in range(180):
			character.call("_process", 1.0 / 60.0)
		_check(shorts.polygon.polygon == shorts_rest, "Shorts did not return to rest after contact")
	_press(stage, character, Vector2(1100, 2800))
	for i in range(12):
		character.call("_process", 1.0 / 60.0)
	_check(shorts.polygon.polygon == shorts_rest, "Distant leg contact moved the shorts")
	_release(stage, character, Vector2(1100, 2800))
	for i in range(180):
		character.call("_process", 1.0 / 60.0)
	params.body_weight = 0.5
	params.stomach_fullness = 0.0
	character.call("_process", 0.0)
	params.idle_breath_strength = 1.0
	params.idle_shift_strength = 1.0
	character.call("_process", 0.7)
	var animated_point := _find_part_near(interaction, Vector2(1010, 1980), "leg_right")
	_check(animated_point.x >= 0.0, "Animated seam test did not find the left thigh")
	if animated_point.x >= 0.0:
		_press(stage, character, animated_point)
		for i in range(12):
			character.call("_process", 1.0 / 60.0)
		_check(shorts.polygon.polygon == shorts_rest, "Animated thigh contact moved the shorts")
		_release(stage, character, animated_point)
		for i in range(180):
			character.call("_process", 1.0 / 60.0)
		_check(shorts.polygon.polygon == shorts_rest, "Animated shorts did not return to rest")
	params.idle_breath_strength = 0.0
	params.idle_shift_strength = 0.0
	character.call("_process", 0.0)
	_check_face_contact(character, interaction, params)
	_press(stage, character, Vector2(50, 1500))
	_check(not bool(stage.get("_touching")), "Empty background started an interaction")

	var panel := stage.get_node("TuningPanel")
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_F1
	toggle.pressed = true
	stage.call("_unhandled_input", toggle)
	_check(panel.visible, "F1 did not open the body-state panel")
	stage.call("_unhandled_input", toggle)
	_check(not panel.visible, "F1 did not close the body-state panel")
	var rows: VBoxContainer = panel.get("rows")
	var fullness_slider := rows.get_node("stomach_fullness") as HSlider
	var cheek_slider := rows.get_node("cheek_fullness") as HSlider
	var second := (load("res://scenes/idle_character.tscn") as PackedScene).instantiate()
	root.add_child(second)
	second.set_process(false)
	var second_params: RigParams = second.get("params")
	fullness_slider.value = 1.0
	cheek_slider.value = 1.0
	character.call("_process", 0.0)
	var head = interaction.get("_by_name")["head"]
	_check(params.stomach_fullness == 1.0 and params.cheek_fullness == 1.0, "Body state sliders did not update parameters")
	_check(second_params.stomach_fullness == 0.0 \
		and second_params.cheek_fullness == 0.0, "Body states leaked between character instances")
	_check(head.polygon.polygon != head.base_vertices, "Cheek fullness did not change the head mesh")
	var full_softness: float = interaction.call("_softness", belly, Vector2(0.5, 0.5))
	fullness_slider.value = 0.0
	var heavy_softness: float = interaction.call("_softness", belly, Vector2(0.5, 0.5))
	cheek_slider.value = 0.0
	character.call("_process", 0.0)
	var empty_softness: float = interaction.call("_softness", belly, Vector2(0.5, 0.5))
	_check(full_softness < empty_softness, "A full stomach did not become firmer")
	_check(head.polygon.polygon == head.base_vertices, "Cheeks did not return to their original shape")

	var original_texture: Texture2D = belly.polygon.texture
	var replacement_image := Image.create_empty(original_texture.get_width(), original_texture.get_height(), false, Image.FORMAT_RGBA8)
	var replacement := ImageTexture.create_from_image(replacement_image)
	_check(character.call("replace_surface_art", "belly", replacement), "Matching replacement art was rejected")
	_check(not _has_part(interaction.call("_hit_test", Vector2(1300, 1740)), "belly"),
		"Hit testing did not use replacement art transparency")
	_check(character.call("replace_surface_art", "belly", original_texture), "Original art could not be restored")
	_check(_has_part(interaction.call("_hit_test", Vector2(1300, 1740)), "belly"), "Restored art did not receive interactions")
	var hair := character.get_node("hair_front") as Polygon2D
	var old_hair := hair.texture
	var hair_image := Image.create_empty(old_hair.get_width(), old_hair.get_height(), false, Image.FORMAT_RGBA8)
	var new_hair := ImageTexture.create_from_image(hair_image)
	_check(character.call("replace_surface_art", "hair_front", new_hair), "Matching hair art was rejected")
	var face_material := (character.get_node("head") as Polygon2D).material as ShaderMaterial
	_check(face_material.get_shader_parameter("cast_texture_a") == new_hair,
		"Replacement hair did not update its cast shadow")
	character.call("replace_surface_art", "hair_front", old_hair)

	second.queue_free()
	stage.queue_free()
	if failures == 0:
		print("Interaction checks passed.")
	quit(0 if failures == 0 else 1)


func _press(stage: Node, character: Node2D, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = character.get_global_transform_with_canvas() * point
	stage.call("_unhandled_input", event)


func _move(stage: Node, character: Node2D, point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = character.get_global_transform_with_canvas() * point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	stage.call("_input", event)


func _release(stage: Node, character: Node2D, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	event.position = character.get_global_transform_with_canvas() * point
	stage.call("_input", event)


func _has_part(hits: Array, part: String) -> bool:
	for hit in hits:
		if hit["surface"].polygon.name == part:
			return true
	return false


func _find_part_near(interaction: RefCounted, center: Vector2, part: String) -> Vector2:
	for radius in [0, 20, 40, 60, 80]:
		for y in range(-radius, radius + 1, 20):
			for x in range(-radius, radius + 1, 20):
				var point := center + Vector2(x, y)
				var hits: Array = interaction.call("_hit_test", point)
				if not hits.is_empty() and str(hits[0]["surface"].polygon.name) == part:
					return point
	return Vector2(-1, -1)


func _check_face_contact(character: Node2D, interaction: RefCounted, params: RigParams) -> void:
	var surfaces: Dictionary = interaction.get("_by_name")
	var head = surfaces["head"]
	params.cheek_fullness = 0.8
	character.call("_process", 0.0)
	_check_features_attached(interaction, surfaces)
	for name in ["eyes", "mouth"]:
		var feature = surfaces[name]
		var point := Vector2(-1, -1)
		for y in range(0, feature.image.get_height(), 4):
			for x in range(0, feature.image.get_width(), 4):
				if feature.image.get_pixel(x, y).a < 0.5:
					continue
				var candidate: Vector2 = feature.polygon.position + Vector2(x, y)
				var uv: Vector2 = interaction.call("_surface_uv", feature, candidate, {})
				if uv.x < 0.0 or interaction.call("_surface_alpha", feature, uv) < 0.5:
					continue
				var hits: Array = interaction.call("_hit_test", candidate)
				if not hits.is_empty() and hits[0]["surface"] == head:
					point = candidate
					break
			if point.x >= 0.0:
				break
		_check(point.x >= 0.0, "Could not find a visible " + name + " point that hits the head")
		if point.x < 0.0:
			continue
		_check(character.call("begin_surface_interaction", point), "Face slap did not start")
		character.call("end_surface_interaction")
		for i in range(4):
			character.call("_process", 1.0 / 60.0)
		_check(head.amount > 0.0 and head.amount < 0.2 and not feature.active,
			"Face slap should be soft and affect the head rather than the feature")
		_check_features_attached(interaction, surfaces)
		for i in range(60):
			character.call("_process", 1.0 / 60.0)
		_check(character.call("begin_surface_interaction", point), "Face rub did not start")
		character.call("move_surface_interaction", point + Vector2(16, 0))
		for i in range(10):
			character.call("_process", 1.0 / 60.0)
		_check_features_attached(interaction, surfaces)
		character.call("end_surface_interaction")
		for i in range(90):
			character.call("_process", 1.0 / 60.0)
	params.cheek_fullness = 0.0
	character.call("_process", 0.0)
	_check_features_attached(interaction, surfaces)


func _check_features_attached(interaction: RefCounted, surfaces: Dictionary) -> void:
	var head = surfaces["head"]
	for name in ["eyes", "mouth"]:
		var feature = surfaces[name]
		var posed := _posed_vertices(interaction, feature)
		for i in range(posed.size()):
			var expected: Vector2 = (head.polygon.transform.affine_inverse() \
				* (feature.polygon.transform * feature.base_vertices[i])) / Vector2(head.image.get_size())
			var actual: Vector2 = interaction.call("_surface_uv", head, posed[i], {})
			_check(actual.distance_to(expected) < 0.0001, name + " slipped relative to the head")


func _posed_vertices(interaction: RefCounted, surface) -> PackedVector2Array:
	var result := PackedVector2Array()
	var transforms := {}
	for i in range(surface.polygon.polygon.size()):
		var skin: Transform2D = interaction.call("_skin_transform", surface, i, transforms)
		result.append(skin * (surface.polygon.transform * surface.polygon.polygon[i]))
	return result


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
