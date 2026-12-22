extends SceneTree

# Rubbing the belly should carry the flesh along the stroke (shear), not just pinch a circle around
# the cursor, and the flesh should settle back to rest after the finger lifts.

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
	var rest: PackedVector2Array = belly.polygon.polygon.duplicate()

	# Stroke to the right at ~420 px/s across the lower belly.
	var point := Vector2(1150, 1760)
	_press(stage, character, point)
	for i in range(30): # let the press-slap finish so the stroke starts from a calm belly
		character.call("_process", 1.0 / 60.0)
	_move(stage, character, point + Vector2(20, 0))
	point += Vector2(20, 0)
	for i in range(30):
		point += Vector2(7, 0)
		_move(stage, character, point)
		character.call("_process", 1.0 / 60.0)

	# 1. Flesh near the finger moved with the stroke, not away from it radially.
	var carried := 0
	var against := 0
	var uv_cursor: Vector2 = belly.center * Vector2(belly.polygon.texture.get_size())
	for i in range(belly.base_vertices.size()):
		var distance: float = (belly.uvs[i] - uv_cursor).length()
		if distance > belly.radius * 1.2:
			continue
		var moved: Vector2 = belly.polygon.polygon[i] - rest[i]
		if moved.x > 2.0:
			carried += 1
		elif moved.x < -2.0:
			against += 1
	_check(carried > 3 * maxi(against, 1) and carried > 20,
		"Rubbing did not carry the flesh along the stroke (carried %d, against %d)" % [carried, against])

	# 2. Not left/right symmetric: a radial lump would push both sides outward equally.
	var left_shift := 0.0
	var right_shift := 0.0
	for i in range(belly.base_vertices.size()):
		var offset: Vector2 = belly.uvs[i] - uv_cursor
		if offset.length() > belly.radius * 1.2 or absf(offset.y) > belly.radius * 0.5:
			continue
		var moved_x: float = belly.polygon.polygon[i].x - rest[i].x
		if offset.x < -belly.radius * 0.4:
			left_shift += moved_x
		elif offset.x > belly.radius * 0.4:
			right_shift += moved_x
	_check(left_shift > 0.0 and right_shift > 0.0,
		"Flesh behind and ahead of the finger should both follow the stroke")

	# 3. Release: it wobbles back and ends exactly at rest, with the shorts released too.
	_release(stage, character, point)
	var probe := 0
	var largest := 0.0
	for i in range(belly.base_vertices.size()):
		var shift: float = belly.polygon.polygon[i].x - rest[i].x
		if absf(shift) > absf(largest):
			largest = shift
			probe = i
	var sign_at_release := signf(largest)
	var overshoot := false
	for i in range(240):
		character.call("_process", 1.0 / 60.0)
		var sample: float = belly.polygon.polygon[probe].x - rest[probe].x
		if sample * sign_at_release < -0.2:
			overshoot = true
	_check(overshoot, "Released flesh did not spring back past rest (no jiggle)")
	_check(not belly.active and belly.polygon.polygon == rest, "Belly did not settle back to its rest shape after the rub")

	if failures > 0:
		quit(1)
		return
	print("Belly rub shear checks passed.")
	quit(0)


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


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
