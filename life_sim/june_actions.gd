extends Control
## Two sectors around June. While picking a seat, project the pointer onto
## the couch view and highlight the cushion closest to the look ray.
signal chosen(action: String, cushion: int)

const Wheel = preload("res://life_sim/intent_panel.gd")
const RADIUS := 148.0
var seated := false
var camera: Camera3D
var cushions: Array[Vector3] = []
var selected := -1
var pointer := Vector2.ZERO


func open(is_seated: bool) -> void:
	seated = is_seated
	camera = null
	selected = -1
	pointer = size * 0.5
	show()
	get_viewport().warp_mouse(pointer)
	queue_redraw()


func aim(eye: Camera3D, seats: Array[Vector3], initial: int) -> void:
	camera = eye
	cushions = seats
	selected = initial
	pointer = camera.unproject_position(seats[initial])
	get_viewport().warp_mouse(pointer)
	queue_redraw()


func _pick() -> void:
	if camera:
		var direction := camera.project_ray_normal(pointer)
		var best := -INF
		for i in cushions.size():
			var score := direction.dot(camera.global_position.direction_to(cushions[i]))
			if score > best:
				best = score
				selected = i
	else:
		var delta := pointer - size * 0.5
		selected = -1 if delta.length() < 36.0 else int(delta.x > 0.0)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion:
		pointer = event.position
		_pick()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			chosen.emit("cancel", -1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			pointer = event.position
			_pick()
			_confirm()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				chosen.emit("cancel", -1)
			KEY_LEFT, KEY_RIGHT:
				var last := 2 if camera else 1
				selected = clampi(selected + (1 if event.keycode == KEY_RIGHT else -1), 0, last)
				queue_redraw()
			KEY_ENTER, KEY_E, KEY_SPACE:
				_confirm()


func _confirm() -> void:
	if selected < 0:
		chosen.emit("cancel", -1)
	elif camera:
		chosen.emit("sit", selected)
	elif selected == 0:
		chosen.emit("dress", -1)
	else:
		chosen.emit("stand" if seated else "aim", -1)


func _label(at: Vector2, caption: String, color: Color, pixels := 18) -> void:
	draw_string(ThemeDB.fallback_font, at + Vector2(-160, pixels*0.34), caption,
		HORIZONTAL_ALIGNMENT_CENTER, 320, pixels, color)


func _draw() -> void:
	var center := size * 0.5
	if camera:
		for i in cushions.size():
			var pos := camera.unproject_position(cushions[i])
			draw_circle(pos, 27, Wheel.INK)
			draw_circle(pos, 24, Wheel.MINT if selected == i else Wheel.PAPER)
			_label(pos, str(i + 1), Wheel.INK)
		var hint := Vector2(center.x, size.y-64)
		draw_rect(Rect2(hint-Vector2(214,24),Vector2(428,48)), Wheel.INK)
		_label(hint, "Aim at a cushion    ·    Click or E to sit    ·    Esc to cancel", Wheel.PAPER, 15)
		return
	draw_rect(Rect2(Vector2.ZERO,size), Color(0.06,0.04,0.09,0.32))
	draw_circle(center,RADIUS+4,Wheel.INK)
	for index in 2:
		var wedge := PackedVector2Array([center])
		for k in 49:
			var angle := PI * (0.5 + index + k/48.0)
			wedge.append(center + Vector2.from_angle(angle)*RADIUS)
		draw_colored_polygon(wedge, Wheel.MINT if selected == index else Wheel.PAPER)
		var caption := "Dress" if index == 0 else ("Stand up" if seated else "Sit on couch")
		_label(center + Vector2(-88 if index == 0 else 88,0),caption,Wheel.INK,16)
	draw_line(center-Vector2.UP*RADIUS,center+Vector2.UP*RADIUS,Wheel.INK,4)
	draw_circle(center,37,Wheel.INK)
	_label(center,"June",Wheel.PAPER)
	_label(center+Vector2(0,RADIUS+29),"Click to choose    ·    Esc to cancel",Wheel.PAPER,16)
