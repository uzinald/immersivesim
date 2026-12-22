extends SceneTree


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	await process_frame
	stage.set_process(false)
	var character := stage.get_node("Character") as Node2D
	character.set_process(false)
	var left_wrist := character.get_node("%wrist_R_fx") as Bone2D
	var right_wrist := character.get_node("%wrist_L_fx") as Bone2D
	var left_elbow := character.get_node("%elbow_R_fx") as Bone2D
	var right_elbow := character.get_node("%elbow_L_fx") as Bone2D
	var left_shoulder := character.get_node("%shoulder_R_fx") as Bone2D
	var right_shoulder := character.get_node("%shoulder_L_fx") as Bone2D
	var left_anchor: Vector2 = character.get("_wrist_r_anchor")
	var right_anchor: Vector2 = character.get("_wrist_l_anchor")
	var left_angle: float = character.get("_wrist_r_angle")
	var right_angle: float = character.get("_wrist_l_angle")
	var max_drift := Vector2.ZERO
	var max_hand_angle := 0.0
	var elbow_min := Vector2(INF, INF)
	var elbow_max := Vector2(-INF, -INF)
	var sleeve_outward := Vector2.ZERO
	for frame in range(600):
		character.call("_process", 0.1)
		max_drift.x = maxf(max_drift.x, character.to_local(left_wrist.global_position).distance_to(left_anchor))
		max_drift.y = maxf(max_drift.y, character.to_local(right_wrist.global_position).distance_to(right_anchor))
		var left_current := (character.global_transform.affine_inverse() * left_wrist.global_transform).get_rotation()
		var right_current := (character.global_transform.affine_inverse() * right_wrist.global_transform).get_rotation()
		max_hand_angle = maxf(max_hand_angle, absf(angle_difference(left_angle, left_current)))
		max_hand_angle = maxf(max_hand_angle, absf(angle_difference(right_angle, right_current)))
		elbow_min = elbow_min.min(Vector2(left_elbow.rotation, right_elbow.rotation))
		elbow_max = elbow_max.max(Vector2(left_elbow.rotation, right_elbow.rotation))
		sleeve_outward.x = maxf(sleeve_outward.x, left_shoulder.rest.origin.x - left_shoulder.position.x)
		sleeve_outward.y = maxf(sleeve_outward.y, right_shoulder.position.x - right_shoulder.rest.origin.x)
	var bend_range := (elbow_max - elbow_min) * 180.0 / PI
	print("Maximum wrist drift: ", max_drift, "; elbow bend range in degrees: ", bend_range, "; outward shoulder movement: ", sleeve_outward)
	var passed := max_drift.x < 2.0 and max_drift.y < 2.0 and max_hand_angle < 0.001 \
		and bend_range.x > 0.5 and bend_range.y > 0.5 \
		and sleeve_outward.x > 5.0 and sleeve_outward.y > 5.0
	if not passed:
		push_error("Arm motion did not keep hands planted while bending at the sleeves.")
	stage.queue_free()
	quit(0 if passed else 1)
