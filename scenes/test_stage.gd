extends Node2D

const CANVAS_SIZE := Vector2(2600.0, 3600.0)
const PAN_BOUNDS := Rect2(-1250.0, 0.0, 5100.0, 3600.0)
const VIEWPORT_MARGIN := 0.9
const ZOOM_STEP := 1.2
const MAX_ZOOM := 8.0
const EDGE_SIZE := 48.0
const PAN_SPEED := 0.65
const IdleCharacter := preload("res://scripts/rig/idle_character.gd")
const ClothingMenu := preload("res://ui/clothing_menu.gd")
const CardGame := preload("res://minigame/ui/card_game.gd")

@onready var character: Node2D = $Character
@onready var scenery: Node2D = $Scenery

var _zoom := 1.0
var _view_center := CANVAS_SIZE / 2.0
var _mouse_inside := false
var _dragging := false
var _touching := false
var _menu_amount := 0.0 # 0 = wardrobe drawer closed, 1 = open (character panned right)
var _menu_tween: Tween
var _card_game: CanvasLayer # made on first use, then hidden rather than freed so a run is kept


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_character)
	get_window().mouse_exited.connect(_on_mouse_exited)
	get_window().focus_exited.connect(_cancel_drag)
	_build_animation_controls()
	_build_clothing_menu()
	_build_card_game_button()
	_fit_character()


func _build_animation_controls() -> void:
	var layer := CanvasLayer.new()
	layer.name = "AnimationControls"
	layer.layer = 2
	add_child(layer)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 12.0
	panel.offset_top = -52.0
	panel.offset_right = 320.0
	panel.offset_bottom = -12.0
	layer.add_child(panel)
	var row := HBoxContainer.new()
	row.name = "Buttons"
	panel.add_child(row)
	var group := ButtonGroup.new()
	for entry in [
		["Static", IdleCharacter.AnimationMode.STILL],
		["Breathing", IdleCharacter.AnimationMode.BREATHING],
		["Bounce", IdleCharacter.AnimationMode.BOUNCING],
	]:
		var button := Button.new()
		button.name = entry[0]
		button.text = entry[0]
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = entry[1] == IdleCharacter.AnimationMode.BREATHING
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_set_animation_mode.bind(entry[1]))
		row.add_child(button)


func _build_clothing_menu() -> void:
	var manager: Node = character.call("get_clothing")
	if manager == null:
		return
	var menu := ClothingMenu.new()
	menu.name = "ClothingMenu"
	add_child(menu)
	menu.opened_changed.connect(_on_menu_opened)
	menu.setup(manager)


func _build_card_game_button() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CardGameEntry"
	layer.layer = 2
	add_child(layer)
	var button := Button.new()
	button.name = "Playtest"
	button.text = "Playtest Card Game"
	button.focus_mode = Control.FOCUS_NONE
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -230.0
	button.offset_right = -20.0
	button.offset_top = 20.0
	button.offset_bottom = 60.0
	button.pressed.connect(_open_card_game)
	layer.add_child(button)


func _open_card_game() -> void:
	_cancel_drag()
	if _card_game == null:
		_card_game = CardGame.new()
		_card_game.name = "CardGame"
		add_child(_card_game)
	_card_game.open()


func _set_animation_mode(mode: int) -> void:
	character.call("set_animation_mode", mode)


func _fit_character() -> void:
	var viewport_rect := _view_area()
	var fit_scale: float = minf(
		viewport_rect.size.x / CANVAS_SIZE.x,
		viewport_rect.size.y / CANVAS_SIZE.y
	) * VIEWPORT_MARGIN
	var view_scale: float = fit_scale * _zoom
	var half_view := viewport_rect.size / (2.0 * view_scale)
	if _zoom <= 1.0:
		_view_center = CANVAS_SIZE / 2.0
	else:
		_view_center.x = _clamp_axis(_view_center.x, half_view.x, PAN_BOUNDS.position.x, PAN_BOUNDS.end.x)
		_view_center.y = _clamp_axis(_view_center.y, half_view.y, PAN_BOUNDS.position.y, PAN_BOUNDS.end.y)
	character.scale = Vector2.ONE * view_scale
	character.position = viewport_rect.get_center() - _view_center * view_scale
	scenery.scale = character.scale
	scenery.position = character.position


# The part of the screen the character is framed in: all of it, minus the strip the wardrobe drawer
# covers on the left while it is open.
func _view_area() -> Rect2:
	var full := get_viewport_rect()
	var inset := full.size.x * ClothingMenu.WIDTH_FRACTION * _menu_amount
	return Rect2(full.position + Vector2(inset, 0.0), full.size - Vector2(inset, 0.0))


func _on_menu_opened(open: bool) -> void:
	if _menu_tween != null and _menu_tween.is_valid():
		_menu_tween.kill()
	_menu_tween = create_tween()
	_menu_tween.tween_method(_set_menu_amount, _menu_amount, 1.0 if open else 0.0, ClothingMenu.SLIDE_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_menu_amount(amount: float) -> void:
	_menu_amount = amount
	_fit_character()


func _clamp_axis(center: float, half_view: float, start: float, end: float) -> float:
	if half_view * 2.0 >= end - start:
		return (start + end) / 2.0
	return clampf(center, start + half_view, end - half_view)


func _process(delta: float) -> void:
	if _zoom <= 1.0 or _dragging or _touching or not _mouse_inside or not get_window().has_focus():
		return
	if get_viewport().gui_get_hovered_control() != null:
		return
	_pan_from_mouse(get_viewport().get_mouse_position(), delta)


func _pan_from_mouse(mouse: Vector2, delta: float) -> void:
	var viewport_rect := get_viewport_rect()
	if not viewport_rect.has_point(mouse):
		return
	var edge := minf(EDGE_SIZE, minf(viewport_rect.size.x, viewport_rect.size.y) / 2.0)
	var direction := Vector2.ZERO
	direction.x = clampf((mouse.x - (viewport_rect.end.x - edge)) / edge, 0.0, 1.0) \
		- clampf((viewport_rect.position.x + edge - mouse.x) / edge, 0.0, 1.0)
	direction.y = clampf((mouse.y - (viewport_rect.end.y - edge)) / edge, 0.0, 1.0) \
		- clampf((viewport_rect.position.y + edge - mouse.y) / edge, 0.0, 1.0)
	if direction != Vector2.ZERO:
		_view_center += direction * minf(viewport_rect.size.x, viewport_rect.size.y) * PAN_SPEED * delta / character.scale.x
		_fit_character()


func _zoom_at(mouse: Vector2, factor: float) -> void:
	var new_zoom := clampf(_zoom * factor, 1.0, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom):
		return
	var point_on_canvas := (mouse - character.position) / character.scale.x
	_zoom = new_zoom
	var viewport_rect := _view_area()
	var fit_scale := minf(
		viewport_rect.size.x / CANVAS_SIZE.x,
		viewport_rect.size.y / CANVAS_SIZE.y
	) * VIEWPORT_MARGIN
	_view_center = point_on_canvas + (viewport_rect.get_center() - mouse) / (fit_scale * _zoom)
	_fit_character()


func _on_mouse_exited() -> void:
	_mouse_inside = false
	_cancel_drag()


func _cancel_drag() -> void:
	_dragging = false
	if _touching:
		character.call("end_surface_interaction")
		_touching = false


func _input(event: InputEvent) -> void:
	if _touching:
		if event is InputEventMouseMotion:
			character.call("move_surface_interaction", _character_point(event.position))
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			character.call("end_surface_interaction")
			_touching = false
			get_viewport().set_input_as_handled()
		return
	if not _dragging:
		return
	if event is InputEventMouseMotion:
		_view_center -= event.relative / character.scale.x
		_fit_character()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		_cancel_drag()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse_inside = true
	if _touching:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and not _dragging:
			_touching = character.call("begin_surface_interaction", _character_point(event.position))
			if _touching:
				get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = true
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 1.0 / ZOOM_STEP)
			get_viewport().set_input_as_handled()
	if event.is_action_pressed("toggle_tuning"):
		$TuningPanel.visible = not $TuningPanel.visible


func _character_point(viewport_position: Vector2) -> Vector2:
	return character.get_global_transform_with_canvas().affine_inverse() * viewport_position
