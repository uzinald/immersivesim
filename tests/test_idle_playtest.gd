extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	await process_frame

	var character := stage.get_node("Character") as Node2D
	var skeleton := character.get_node("Skeleton2D") as Skeleton2D
	var chest_fx := character.get_node("%spine_chest_fx") as Bone2D
	var initial_position := chest_fx.position
	await create_timer(0.3).timeout
	_check(not chest_fx.position.is_equal_approx(initial_position), "Breathing did not advance during play")
	character.set_process(false)

	var layout_file := FileAccess.open("res://art/layout.json", FileAccess.READ)
	var layout: Dictionary = JSON.parse_string(layout_file.get_as_text())
	var pieces: Array = layout["pieces"]
	for index in range(pieces.size()):
		var piece: Dictionary = pieces[index]
		var polygon := character.get_node_or_null(piece["slot"]) as Polygon2D
		if not _check(polygon != null, "Missing weighted polygon: " + str(piece["slot"])):
			continue
		_check(polygon.visible and polygon.texture != null, "Invisible or missing texture: " + str(piece["slot"]))
		if index + 1 < pieces.size():
			_check(polygon.get_index() < character.get_node(pieces[index + 1]["slot"]).get_index(),
				"Wrong draw order: " + str(piece["slot"]))
		_check(polygon.position == Vector2(piece["x"], piece["y"]), "Wrong placement: " + str(piece["slot"]))
		_check(polygon.get_node_or_null(polygon.skeleton) == skeleton, "Missing skeleton: " + str(piece["slot"]))
		_check(polygon.polygon.size() == polygon.uv.size() and polygon.polygons.size() > 0, "Invalid mesh: " + str(piece["slot"]))
		_check(polygon.internal_vertex_count == (int(piece["grid"][0]) - 2) * (int(piece["grid"][1]) - 2), "Invalid internal vertices: " + str(piece["slot"]))
		var sums := PackedFloat32Array()
		var influences := PackedInt32Array()
		sums.resize(polygon.polygon.size())
		influences.resize(polygon.polygon.size())
		for bone_index in range(polygon.get_bone_count()):
			var bone := polygon.get_node_or_null(polygon.get_bone_path(bone_index))
			var weights := polygon.get_bone_weights(bone_index)
			_check(bone is Bone2D and skeleton.is_ancestor_of(bone), "Invalid bone path: " + str(piece["slot"]))
			if not _check(weights.size() == polygon.polygon.size(), "Invalid weight count: " + str(piece["slot"])):
				continue
			for vertex in range(weights.size()):
				_check(weights[vertex] >= 0.0, "Negative weight: " + str(piece["slot"]))
				sums[vertex] += weights[vertex]
				if weights[vertex] > 0.0:
					influences[vertex] += 1
		for vertex in range(sums.size()):
			_check(absf(sums[vertex] - 1.0) < 0.001 and influences[vertex] <= 4, "Invalid vertex weights: " + str(piece["slot"]))

	var viewport_rect := root.get_visible_rect()
	var canvas_size := Vector2(2600, 3600) * character.scale
	_check(character.scale.x > 0.0 and canvas_size.x <= viewport_rect.size.x and canvas_size.y <= viewport_rect.size.y, "Character does not fit viewport")
	_check((character.position + canvas_size / 2.0).distance_to(viewport_rect.get_center()) < 0.01, "Character is not centered")

	var torso := character.get_node("torso") as Polygon2D
	var belly := character.get_node("belly") as Polygon2D
	var torso_transform := torso.transform
	var belly_transform := belly.transform
	var params: RigParams = character.get("params")
	params.idle_shift_strength = 0.0
	character.set("_breath_phase", 0.0)
	character.call("_process", 0.0)
	var chest_rest := chest_fx.position
	character.call("_process", 60.0 / 14.0 * 0.42)
	var chest_r := character.get_node("%chest_R_fx") as Bone2D
	var chest_l := character.get_node("%chest_L_fx") as Bone2D
	var belly_fx := character.get_node("%belly_root_fx") as Bone2D
	var shoulder_r := character.get_node("%shoulder_R_fx") as Bone2D
	var hair_r := character.get_node("%hair_back_R1_fx") as Bone2D
	var delayed := 2.0 * smoothstep(0.0, 0.42, 0.39)
	_check(is_equal_approx(chest_rest.y - chest_fx.position.y, 12.8), "Chest translation did not follow breathing")
	_check(is_equal_approx(chest_r.position.x - chest_r.rest.origin.x, -14.0), "Chest sides did not expand")
	_check(is_equal_approx(shoulder_r.position.y - shoulder_r.rest.origin.y, -5.2), "Shoulder translation did not double")
	_check(is_equal_approx(hair_r.rotation, deg_to_rad(-0.2 * delayed)), "Hair rotation did not double")
	_check(chest_r.scale.is_equal_approx(Vector2(1.06, 1.036)) and chest_l.scale.is_equal_approx(Vector2(1.06, 1.036)), "Chest breathing scale changed")
	_check(belly_fx.scale.is_equal_approx(Vector2.ONE + Vector2(0.006, 0.004) * delayed), "Belly breathing scale changed")
	_check(is_equal_approx(belly_fx.position.y - belly_fx.rest.origin.y, 1.6 * delayed), "Belly translation did not double")
	_check(torso.transform == torso_transform and belly.transform == belly_transform, "Breathing moved a polygon instead of its bones")
	character.call("_process", 60.0 / 14.0 * 0.58)
	_check(chest_fx.position.is_equal_approx(chest_rest), "Breathing did not return to rest")

	params.idle_breath_strength = 0.0
	params.idle_shift_strength = 1.0
	for phase in ["_head_phase", "_arm_r_phase", "_arm_l_phase", "_leg_r_phase", "_leg_l_phase"]:
		character.set(phase, 0.0)
	character.call("_process", 0.0)
	character.call("_process", 60.0 / 14.0)
	var head := character.get_node("%head_fx") as Bone2D
	var arm_r := character.get_node("%arm_R_upper_fx") as Bone2D
	var shoulder_l := character.get_node("%shoulder_L_fx") as Bone2D
	var hip_r := character.get_node("%hip_R_fx") as Bone2D
	var hip_l := character.get_node("%hip_L_fx") as Bone2D
	var waves := [
		head.rotation / deg_to_rad(0.4 * params.idle_head_tilt_degrees),
		-(shoulder_r.position.x - shoulder_r.rest.origin.x) / (2.0 * params.idle_arm_shift_degrees * params.idle_sleeve_shift_per_degree),
		(shoulder_l.position.x - shoulder_l.rest.origin.x) / (2.0 * params.idle_arm_shift_degrees * params.idle_sleeve_shift_per_degree),
		hip_r.rotation / deg_to_rad(2.0 * params.idle_leg_shift_degrees),
		hip_l.rotation / deg_to_rad(2.0 * params.idle_leg_shift_degrees)
	]
	var periods := [params.idle_head_period, params.idle_arm_r_period, params.idle_arm_l_period, params.idle_leg_r_period, params.idle_leg_l_period]
	for index in range(waves.size()):
		_check(absf(waves[index]) > 0.01, "An idle body shift did not move")
		_check(is_equal_approx(waves[index], sin(TAU * (60.0 / 14.0) / periods[index])), "An idle shift did not double")
		for other in range(index):
			_check(absf(waves[index] - waves[other]) > 0.01, "Idle body shifts are synchronized")
	params.idle_shift_strength = 0.0
	character.call("_process", 0.0)
	_check(is_zero_approx(head.rotation) and is_zero_approx(arm_r.rotation) and is_zero_approx(hip_r.rotation), "Disabling shifts did not restore their control bones")

	stage.queue_free()
	if failures == 0:
		print("Weighted idle playtest checks passed.")
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		failures += 1
	return condition
