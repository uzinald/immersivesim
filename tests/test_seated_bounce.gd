extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := (load("res://scenes/test_stage.tscn") as PackedScene).instantiate()
	root.add_child(stage)
	await process_frame
	var character := stage.get_node("Character") as Node2D
	character.set_process(false)
	var row := stage.get_node("AnimationControls/Panel/Buttons")
	var still := row.get_node("Static") as Button
	var breathing := row.get_node("Breathing") as Button
	var bounce := row.get_node("Bounce") as Button
	_check(breathing.button_pressed and character.get("animation_mode") == 1, "Breathing should be selected initially")

	still.pressed.emit()
	var chest := character.get_node("%spine_chest_fx") as Bone2D
	character.call("_process", 0.0)
	var still_position := chest.position
	character.call("_process", 1.0)
	_check(chest.position.is_equal_approx(still_position), "Static mode did not stop idle animation")
	breathing.pressed.emit()
	character.call("_process", 0.5)
	_check(not chest.position.is_equal_approx(still_position), "Breathing mode did not resume")
	var params: RigParams = character.get("params")
	params.idle_shift_strength = 0.0
	var interaction = character.get("_interaction")
	var surfaces: Dictionary = interaction.get("_by_name")
	character.set("_breath_phase", 0.0)
	character.call("_process", 0.0)
	var rest_width := _posed_point(interaction, surfaces["chest"], Vector2(1550, 1250)).x \
		- _posed_point(interaction, surfaces["chest"], Vector2(1040, 1250)).x
	character.set("_breath_phase", 0.42)
	character.call("_process", 0.0)
	var inhale_width := _posed_point(interaction, surfaces["chest"], Vector2(1550, 1250)).x \
		- _posed_point(interaction, surfaces["chest"], Vector2(1040, 1250)).x
	_check(inhale_width - rest_width > 20.0, "Breathing did not substantially expand the torso")

	bounce.pressed.emit()
	var hips := character.get_node("%hips_fx") as Bone2D
	var belly := character.get_node("%belly_root_fx") as Bone2D
	var chest_side := character.get_node("%chest_R_fx") as Bone2D
	params.idle_breath_strength = 0.0
	params.idle_shift_strength = 0.0
	character.call("_process", 0.0)
	var joins := [
		["torso", "arm_right", Vector2(1000, 970)],
		["torso", "arm_left", Vector2(1600, 970)],
		["hips", "leg_right", Vector2(1030, 2010)],
		["hips", "leg_left", Vector2(1570, 2010)],
	]
	var rest_joins: Array[Vector2] = []
	for join in joins:
		rest_joins.append(_posed_point(interaction, surfaces[join[0]], join[2]) \
			- _posed_point(interaction, surfaces[join[1]], join[2]))
	var wrists := [character.get_node("%wrist_R_fx"), character.get_node("%wrist_L_fx")]
	var ankles := [character.get_node("%ankle_R_fx"), character.get_node("%ankle_L_fx")]
	var fingertip_points := [Vector2(550, 2220), Vector2(2050, 2220)]
	var fingertip_surfaces := [surfaces["arm_right"], surfaces["arm_left"]]
	var fingertip_anchors := [
		_posed_point(interaction, fingertip_surfaces[0], fingertip_points[0]),
		_posed_point(interaction, fingertip_surfaces[1], fingertip_points[1]),
	]
	var wrist_anchors := [character.get("_wrist_r_anchor"), character.get("_wrist_l_anchor")]
	var ankle_anchors := [character.get("_ankle_r_anchor"), character.get("_ankle_l_anchor")]
	var max_lift := 0.0
	var max_jiggle := 0.0
	var max_fingertip_drift := 0.0
	var max_foot_drift := 0.0
	var max_chest_jiggle := 0.0
	var max_join_change := 0.0
	var max_wrist_raise := 0.0
	var shoulder := character.get_node("%shoulder_R_fx") as Bone2D
	var shoulder_start := character.to_local(shoulder.global_position)
	var max_shoulder_raise := 0.0
	var elbow := character.get_node("%elbow_R_fx") as Bone2D
	var elbow_start := elbow.rotation
	var max_elbow_bend := 0.0
	for frame in range(168):
		character.call("_process", 1.0 / 60.0)
		max_lift = maxf(max_lift, hips.rest.origin.y - hips.position.y)
		max_jiggle = maxf(max_jiggle, absf(belly.position.y - belly.rest.origin.y))
		max_chest_jiggle = maxf(max_chest_jiggle, absf(chest_side.position.y - chest_side.rest.origin.y))
		max_wrist_raise = maxf(max_wrist_raise, wrist_anchors[0].y - character.to_local(wrists[0].global_position).y)
		max_shoulder_raise = maxf(max_shoulder_raise, shoulder_start.y - character.to_local(shoulder.global_position).y)
		max_elbow_bend = maxf(max_elbow_bend, absf(angle_difference(elbow_start, elbow.rotation)))
		if frame < 60 and frame % 3 == 0:
			for i in range(joins.size()):
				var join = joins[i]
				var separation := _posed_point(interaction, surfaces[join[0]], join[2]) \
					- _posed_point(interaction, surfaces[join[1]], join[2])
				max_join_change = maxf(max_join_change, separation.distance_to(rest_joins[i]))
		for i in range(2):
			max_fingertip_drift = maxf(max_fingertip_drift, _posed_point(interaction, fingertip_surfaces[i], fingertip_points[i]).distance_to(fingertip_anchors[i]))
			max_foot_drift = maxf(max_foot_drift, character.to_local(ankles[i].global_position).distance_to(ankle_anchors[i]))
	_check(max_lift > 60.0 and max_jiggle > 8.0, "Bounce or body jiggle did not animate")
	_check(max_chest_jiggle > 15.0, "Chest jiggle was not significantly increased")
	_check(max_join_change < 10.0, "Shoulder or thigh attachment separated by %s pixels" % max_join_change)
	_check(max_wrist_raise > 20.0 and max_shoulder_raise > 25.0 and max_elbow_bend > 0.01,
		"The shoulders, arms, or wrists did not move during push-off")
	_check(max_fingertip_drift < 3.0 and max_foot_drift < 8.0,
		"Fingertips or feet moved too far: %s, %s" % [max_fingertip_drift, max_foot_drift])
	_check(character.call("_bounce_lift", 0.6) > 20.0 and character.call("_bounce_lift", 0.85) > 8.0,
		"Bounce did not include two smaller rebounds")
	_check(is_zero_approx(character.call("_bounce_lift", character.get("_bounce_time"))), "Bounce did not settle")
	character.set("_bounce_time", 0.0)
	character.call("_process", 0.0)
	var heavy_joins: Array[Vector2] = []
	for join in joins:
		heavy_joins.append(_posed_point(interaction, surfaces[join[0]], join[2]) \
			- _posed_point(interaction, surfaces[join[1]], join[2]))
	for bounce_time in [0.1, 0.18, 0.35, 0.5]:
		character.set("_bounce_time", bounce_time)
		character.call("_process", 0.0)
		for i in range(joins.size()):
			var join = joins[i]
			var separation := _posed_point(interaction, surfaces[join[0]], join[2]) \
				- _posed_point(interaction, surfaces[join[1]], join[2])
			_check(separation.distance_to(heavy_joins[i]) < 10.0,
				"Stage 2 bounce separated the %s seam" % join[0])
	var side_lock := character.get_node("%hair_side_R1_fx") as Bone2D
	var side_tip := character.get_node("%hair_side_R2_fx") as Bone2D
	var bangs := character.get_node("%bangs1_fx") as Bone2D
	var ahoge := character.get_node("%ahoge1_fx") as Bone2D
	character.set("_bounce_time", 0.53)
	character.call("_process", 0.0)
	_check(absf(bangs.rotation) > deg_to_rad(7.0) \
		and absf(ahoge.rotation) > deg_to_rad(14.0) \
		and absf(ahoge.position.y - ahoge.rest.origin.y) > 8.0,
		"Bangs or ahoge did not move enough")
	character.set("_bounce_time", 0.67)
	character.call("_process", 0.0)
	var neck := character.get_node("%neck_fx") as Bone2D
	var head := character.get_node("%head_fx") as Bone2D
	_check(absf(side_tip.rotation) > deg_to_rad(4.0) \
		and absf(side_tip.rotation) > absf(side_lock.rotation) * 2.0,
		"Side lock tips did not flow independently of the roots")
	_check(absf(neck.rotation) < deg_to_rad(2.0) and absf(head.rotation) < deg_to_rad(2.0) \
		and absf(head.position.y - head.rest.origin.y) > 0.02,
		"Head and neck should move subtly up and down rather than shake")
	var time: float = character.get("_bounce_time")
	character.call("set_animation_paused", true)
	character.call("_process", 1.0)
	_check(is_equal_approx(character.get("_bounce_time"), time), "Paused bounce advanced")
	character.call("set_animation_paused", false)
	character.call("set_animation_mode", 0)
	_check(is_zero_approx(side_lock.rotation) and is_zero_approx(side_tip.rotation) and is_zero_approx(bangs.rotation) \
		and is_zero_approx(ahoge.rotation) and ahoge.position.is_equal_approx(ahoge.rest.origin),
		"Static mode did not restore the hair pose")
	for join in joins:
		var before := _posed_point(interaction, surfaces[join[0]], join[2]) \
			- _posed_point(interaction, surfaces[join[1]], join[2])
		for name in [join[0], join[1]]:
			var surface = surfaces[name]
			surface.active = true
			surface.amount = 0.8
			surface.target = 1.0
			surface.softness = 0.7
			surface.radius = 170.0
			surface.drag = Vector2(30, 30)
			surface.center = (join[2] - surface.polygon.position) / Vector2(surface.image.get_size())
			character.call("_process", 0.0)
			var after := _posed_point(interaction, surfaces[join[0]], join[2]) \
				- _posed_point(interaction, surfaces[join[1]], join[2])
			_check(after.distance_to(before) < 6.0, "Rubbing separated the %s seam by %s" \
				% [name, after.distance_to(before)])
			surface.active = false
			surface.amount = 0.0
			surface.target = 0.0
			surface.drag = Vector2.ZERO
			character.call("_process", 0.0)

	stage.queue_free()
	if failures == 0:
		print("Seated bounce checks passed.")
	quit(1 if failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _posed_point(interaction, surface, point: Vector2) -> Vector2:
	var local: Vector2 = point - surface.polygon.position
	for triangle in surface.triangles:
		var a: Vector2 = surface.uvs[triangle[0]]
		var ab: Vector2 = surface.uvs[triangle[1]] - a
		var ac: Vector2 = surface.uvs[triangle[2]] - a
		var denominator := ab.cross(ac)
		if absf(denominator) < 0.0001:
			continue
		var relative := local - a
		var b := relative.cross(ac) / denominator
		var c := ab.cross(relative) / denominator
		if b >= -0.0001 and c >= -0.0001 and b + c <= 1.0001:
			var posed := PackedVector2Array()
			var transforms := {}
			for index in triangle:
				var skin: Transform2D = interaction.call("_skin_transform", surface, index, transforms)
				posed.append(skin * (surface.polygon.transform * surface.polygon.polygon[index]))
			return posed[0] * (1.0 - b - c) + posed[1] * b + posed[2] * c
	push_error("Attachment sample is outside its mesh: " + str(point))
	failures += 1
	return Vector2.ZERO
