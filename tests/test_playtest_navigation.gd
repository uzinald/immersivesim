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
	var scenery := stage.get_node("Scenery") as Node2D
	var viewport_rect := root.get_visible_rect()
	var center := viewport_rect.get_center()
	var initial_scale := character.scale.x
	_wheel(stage, MOUSE_BUTTON_WHEEL_UP, center)
	_check(character.scale.x > initial_scale, "Scroll up did not zoom in")
	_wheel(stage, MOUSE_BUTTON_WHEEL_DOWN, center)
	_check(is_equal_approx(character.scale.x, initial_scale), "Scroll down did not restore fit")
	_check((character.position + Vector2(2600, 3600) * character.scale / 2.0).distance_to(center) < 0.01, "Fit view is not centered")

	for i in range(12):
		_wheel(stage, MOUSE_BUTTON_WHEEL_UP, center)
	_check(is_equal_approx(float(stage.get("_zoom")), 8.0), "Zoom did not stop at maximum")

	for i in range(3):
		_wheel(stage, MOUSE_BUTTON_WHEEL_DOWN, center)
	var mouse := center + viewport_rect.size * Vector2(0.1, 0.1)
	var point_before := (mouse - character.position) / character.scale.x
	_wheel(stage, MOUSE_BUTTON_WHEEL_UP, mouse)
	var point_after := (mouse - character.position) / character.scale.x
	_check(point_before.distance_to(point_after) < 0.01, "Zoom did not preserve the point under the cursor")

	var drag_start := character.position
	_mouse_button(MOUSE_BUTTON_MIDDLE, true, center)
	_check(bool(stage.get("_dragging")), "Middle press did not start dragging")
	_mouse_motion(center + Vector2(30, -20), Vector2(30, -20), MOUSE_BUTTON_MASK_MIDDLE)
	_check(character.position.distance_to(drag_start + Vector2(30, -20)) < 0.01, "Middle drag did not move the view with the mouse")
	_check(scenery.transform.is_equal_approx(character.transform), "Scenery did not follow camera navigation")
	_mouse_button(MOUSE_BUTTON_MIDDLE, false, center + Vector2(30, -20))
	_check(not bool(stage.get("_dragging")), "Middle release did not end dragging")
	var after_release := character.position
	_mouse_motion(center + Vector2(40, -20), Vector2(10, 0), 0)
	_check(character.position.is_equal_approx(after_release), "Mouse movement panned after release")
	_mouse_button(MOUSE_BUTTON_MIDDLE, true, center)
	stage.call("_on_mouse_exited")
	_check(not bool(stage.get("_dragging")), "Leaving the window did not cancel dragging")

	var before_pan := character.position
	stage.call("_pan_from_mouse", center, 1.0)
	_check(character.position.is_equal_approx(before_pan), "Panning occurred away from the edges")
	stage.call("_pan_from_mouse", viewport_rect.position - Vector2.ONE, 1.0)
	_check(character.position.is_equal_approx(before_pan), "Panning occurred outside the window")
	stage.call("_pan_from_mouse", viewport_rect.position, 10.0)
	var top_left := viewport_rect.position - Vector2(-1250, 0) * character.scale
	_check(character.position.distance_to(top_left) < 0.01, "Top-left pan did not stop at the scene edge")
	stage.call("_pan_from_mouse", viewport_rect.end - Vector2.ONE, 10.0)
	var bottom_right := viewport_rect.end - Vector2(3850, 3600) * character.scale
	_check(character.position.distance_to(bottom_right) < 0.01, "Bottom-right pan did not stop at the scene edge")

	for i in range(20):
		_wheel(stage, MOUSE_BUTTON_WHEEL_DOWN, center)
	_check(is_equal_approx(float(stage.get("_zoom")), 1.0), "Zoom did not stop at minimum")
	_check((character.position + Vector2(2600, 3600) * character.scale / 2.0).distance_to(center) < 0.01, "Zooming out did not recenter the character")

	root.size = Vector2i(360, 720)
	await process_frame
	viewport_rect = root.get_visible_rect()
	center = viewport_rect.get_center()
	_wheel(stage, MOUSE_BUTTON_WHEEL_UP, center + viewport_rect.size * Vector2(0.1, 0.1))
	_wheel(stage, MOUSE_BUTTON_WHEEL_DOWN, center)
	_check((character.position + Vector2(2600, 3600) * character.scale / 2.0).distance_to(center) < 0.01, "Portrait view did not return to centered fit")
	_check(scenery.transform.is_equal_approx(character.transform), "Scenery lost alignment after resizing")

	stage.queue_free()
	if failures == 0:
		print("Playtest navigation checks passed.")
	quit(1 if failures > 0 else 0)


func _wheel(stage: Node, button: MouseButton, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = position
	event.pressed = true
	stage.call("_unhandled_input", event)


func _mouse_button(button: MouseButton, pressed: bool, position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = position
	event.global_position = position
	event.pressed = pressed
	root.push_input(event, true)


func _mouse_motion(position: Vector2, relative: Vector2, buttons: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = relative
	event.button_mask = buttons
	root.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1
