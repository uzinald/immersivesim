extends SceneTree

const SCALE := 0.25
const SIZE := Vector2i(650, 900)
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
	character.scale = Vector2.ONE * SCALE
	viewport.add_child(character)
	character.set_process(false)
	var skeleton := character.get_node("Skeleton2D") as Skeleton2D
	for index in range(skeleton.get_bone_count()):
		skeleton.get_bone(index).apply_rest()
	await _settle()
	var baseline := viewport.get_texture().get_image()

	var belly := character.get_node("belly") as Polygon2D
	var belly_material := belly.material as ShaderMaterial
	belly_material.set_shader_parameter("use_belly_art", false)
	await _settle()
	var without_belly_shadow := viewport.get_texture().get_image()
	var belly_changes := _difference(baseline, without_belly_shadow, Vector2.ZERO, INF)
	_check(belly_changes[0] > 1000 and belly_changes[2] == 0,
		"Painted belly shading should be visible without changing the silhouette")
	var overlay := belly.duplicate() as Polygon2D
	overlay.material = null
	overlay.texture = load("res://art/parts/belly/belly_base_w1_shading.png") as Texture2D
	var overlay_uv := overlay.uv
	for index in range(overlay_uv.size()):
		overlay_uv[index] += belly.position
	overlay.uv = overlay_uv
	character.add_child(overlay)
	character.move_child(overlay, belly.get_index() + 1)
	await _settle()
	var reference := viewport.get_texture().get_image()
	var reference_changes := _difference(baseline, reference, Vector2.ZERO, INF)
	print("Painted shading vs separately skinned layer at rest: ", reference_changes)
	_check(reference_changes[0] < 100 and reference_changes[2] < 100,
		"Painted belly shading does not match the aligned artwork at rest")
	overlay.visible = false
	belly_material.set_shader_parameter("use_belly_art", true)
	await _settle()

	for part in ["head", "neck"]:
		var polygon := character.get_node(part) as Polygon2D
		var material := polygon.material as ShaderMaterial
		material.set_shader_parameter("use_cast", false)
		await _settle()
		var without_cast := viewport.get_texture().get_image()
		var changes := _difference(baseline, without_cast, Vector2.ZERO, INF)
		_check(changes[0] > 5 and changes[2] == 0, "Missing visible cast shadow on " + part)
		material.set_shader_parameter("use_cast", true)
		await _settle()

	var face_material := (character.get_node("head") as Polygon2D).material as ShaderMaterial
	face_material.set_shader_parameter("cast_angle_a", 0.12)
	await _settle()
	var moved_shadow := viewport.get_texture().get_image()
	_check(_difference(baseline, moved_shadow, Vector2.ZERO, INF)[0] > 5,
		"Hair shadow did not respond to caster movement")
	face_material.set_shader_parameter("cast_angle_a", 0.0)
	await _settle()

	var cases := {
		"belly": Vector2(0.5, 0.55),
		"chest": Vector2(0.25, 0.52),
		"leg_right": Vector2(0.48, 0.20),
		"leg_left": Vector2(0.52, 0.20),
	}
	for part in cases:
		var polygon := character.get_node(part) as Polygon2D
		var uv: Vector2 = cases[part]
		var center := (polygon.position + uv * Vector2(polygon.texture.get_size())) * SCALE
		_check(character.call("set_surface_pressure", part, uv, 120.0, 0.8), "Pressure was rejected for " + part)
		await _settle()
		var pressed := viewport.get_texture().get_image()
		var changes := _difference(baseline, pressed, center, 120.0 * SCALE * 2.5)
		print(part, " pressure: ", changes)
		_check(changes[0] > 30 and changes[1] <= changes[0] / 100 + 8 and changes[2] == 0,
			"Pressure did not produce localized, alpha-preserving shading on " + part)
		if part == "belly":
			var light_changes := _painted_light_changes(baseline, pressed, overlay.texture.get_image())
			_check(light_changes[0] > 10 and light_changes[1] > 10,
				"Pressure must both lighten and darken the painted belly shading")
		var output := OS.get_environment("RIG_TEST_OUTPUT")
		if not output.is_empty():
			pressed.save_png(output.path_join("pressure_" + part + ".png"))
		character.call("set_surface_pressure", part, uv, 120.0, 0.0)
		await _settle()
		var cleared := viewport.get_texture().get_image()
		_check(_difference(baseline, cleared, Vector2.ZERO, INF)[0] == 0,
			"Clearing pressure did not restore " + part)

	character.call("_process", 1.3)
	overlay.polygon = belly.polygon
	var belly_fx := character.get_node("%belly_root_fx") as Bone2D
	belly_fx.rotation = deg_to_rad(8.0)
	belly_fx.scale *= Vector2(1.08, 0.94)
	await _settle()
	var posed := viewport.get_texture().get_image()
	belly_material.set_shader_parameter("use_belly_art", false)
	overlay.visible = true
	await _settle()
	var posed_reference := viewport.get_texture().get_image()
	var posed_changes := _difference(posed, posed_reference, Vector2.ZERO, INF)
	print("Painted shading vs separately skinned layer while posed: ", posed_changes)
	_check(posed_changes[0] < 100 and posed_changes[2] < 100,
		"Painted belly shading did not follow the skeletal mesh")
	overlay.visible = false
	belly_material.set_shader_parameter("use_belly_art", true)
	await _settle()
	var bangs := character.get_node("%bangs1_fx") as Bone2D
	_check(is_equal_approx(face_material.get_shader_parameter("cast_angle_a"), bangs.rotation * 0.5),
		"Hair shadow did not follow the animated hair")
	character.call("set_surface_pressure", "belly", Vector2(0.5, 0.55), 120.0, 0.8)
	await _settle()
	var posed_pressed := viewport.get_texture().get_image()
	_check(_difference(posed, posed_pressed, Vector2.ZERO, INF)[0] > 30,
		"Pressure did not shade the animated belly")
	character.call("set_surface_pressure", "belly", Vector2(0.5, 0.55), 120.0, 0.0)
	await _settle()
	_check(_difference(posed, viewport.get_texture().get_image(), Vector2.ZERO, INF)[0] == 0,
		"Clearing pressure did not restore the animated belly")

	var params: RigParams = character.get("params")
	params.body_weight = 1.0
	params.stomach_fullness = 1.0
	character.call("_process", 0.0)
	var front_belly := character.get_node("belly_transition_front") as Polygon2D
	front_belly.visible = false
	belly_material.set_shader_parameter("split_reveal", false)
	(front_belly.material as ShaderMaterial).set_shader_parameter("split_reveal", false)
	overlay.texture = load("res://art/parts/belly/belly_base_w2_shading.png") as Texture2D
	overlay.polygon = belly.polygon
	var expanded_uv := PackedVector2Array()
	for vertex in belly.polygon:
		expanded_uv.append(vertex + belly.position)
	overlay.uv = expanded_uv
	await _settle()
	var expanded := viewport.get_texture().get_image()
	belly_material.set_shader_parameter("use_belly_art", false)
	overlay.visible = true
	await _settle()
	var expanded_changes := _difference(expanded, viewport.get_texture().get_image(), Vector2.ZERO, INF)
	print("Painted shading vs separately skinned layer while expanded: ", expanded_changes)
	_check(expanded_changes[0] < 300 and expanded_changes[2] < 100,
		"Painted belly shading did not follow the expanded mesh")
	overlay.visible = false
	belly_material.set_shader_parameter("use_belly_art", true)

	var second := (load("res://scenes/idle_character.tscn") as PackedScene).instantiate()
	viewport.add_child(second)
	var first_material := (character.get_node("belly") as Polygon2D).material
	var second_material := (second.get_node("belly") as Polygon2D).material
	_check(first_material != second_material, "Characters share mutable shading materials")
	viewport.queue_free()
	quit(0 if failures == 0 else 1)


func _difference(first: Image, second: Image, center: Vector2, radius: float) -> Array[int]:
	first.convert(Image.FORMAT_RGBA8)
	second.convert(Image.FORMAT_RGBA8)
	var a := first.get_data()
	var b := second.get_data()
	var changed := 0
	var outside := 0
	var alpha_changed := 0
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			var offset := (y * SIZE.x + x) * 4
			var difference := 0
			for channel in range(3):
				difference += absi(int(a[offset + channel]) - int(b[offset + channel]))
			if difference > 6:
				changed += 1
				if Vector2(x, y).distance_to(center) > radius:
					outside += 1
			if a[offset + 3] != b[offset + 3]:
				alpha_changed += 1
	return [changed, outside, alpha_changed]


func _painted_light_changes(first: Image, second: Image, painted: Image) -> Array[int]:
	var darker := 0
	var brighter := 0
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			var before := first.get_pixel(x, y)
			var after := second.get_pixel(x, y)
			var delta := (after.r + after.g + after.b) - (before.r + before.g + before.b)
			if absf(delta) > 6.0 / 255.0:
				var art_point := Vector2i((Vector2(x, y) + Vector2(0.5, 0.5)) / SCALE)
				if painted.get_pixelv(art_point).a > 0.95:
					if delta < 0.0:
						darker += 1
					else:
						brighter += 1
	return [darker, brighter]


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
