extends CanvasLayer
## Lighting controls for 3D June, with a panel toggled by L. "Save as default"
## writes june_look.json, which is loaded on the next start.

signal opened(open: bool)

const Wheel = preload("res://life_sim/intent_panel.gd")
const PATH := "res://life_sim/june_look.json"

# [key, label, minimum, maximum, default]. A Color default makes a colour picker.
# Keys are "group/uniform". "scene" entries change the whole picture.
const CONTROLS := [
	["Skin"],
	["skin/intensity", "Light intensity", 0.0, 2.5, 1.0],
	["skin/lit_color", "Lit color", Color(0.88, 0.80, 0.76)],
	["skin/shade_color", "Shadow color", Color(0.66, 0.44, 0.43)],
	["skin/contrast", "Contrast", 0.3, 2.0, 1.0],
	["skin/saturation", "Saturation", 0.0, 2.0, 1.1],
	["skin/brightness", "Brightness", 0.5, 1.5, 0.96],
	["skin/warmth", "Warmth", -1.0, 1.0, 0.0],
	["skin/color_depth", "Color depth", 0.0, 1.0, 0.35],
	["skin/highlight", "Highlight", 0.0, 0.8, 0.14],
	["skin/shadow_edge", "Shadow size", -0.5, 0.7, 0.1],
	["skin/softness", "Shadow softness", 0.0, 0.5, 0.08],
	["skin/light_tint", "Room color tint", 0.0, 1.5, 0.75],
	["skin/ambient", "Ambient light", 0.0, 1.0, 1.0],
	["skin/fill", "Fill light", 0.0, 0.5, 0.0],
	["skin/rim", "Rim light", 0.0, 1.0, 0.06],
	["skin/detail", "Surface detail", 0.0, 2.0, 0.8],
	["skin/creases", "Creases", 0.0, 2.0, 1.0],
	["Clothes and hair"],
	["cloth/intensity", "Light intensity", 0.0, 2.5, 1.0],
	["cloth/lit_color", "Lit color", Color(0.851, 0.834, 0.851)],
	["cloth/shade_color", "Shadow color", Color(0.404, 0.341, 0.418)],
	["cloth/contrast", "Contrast", 0.3, 2.0, 1.0],
	["cloth/saturation", "Saturation", 0.0, 2.0, 1.0],
	["cloth/color_depth", "Color depth", 0.0, 1.0, 1.0],
	["Whole scene"],
	["scene/exposure", "Exposure", 0.3, 1.5, 0.69],
	["scene/banding", "Color banding", 0.0, 1.0, 0.74],
	["scene/shadow_tint", "Purple shadows", 0.0, 2.0, 1.0],
]
# The skin as it was before these controls existed, for comparison.
const ORIGINAL := {"skin/lit_color": Color(0.880, 0.822, 0.787),
	"skin/shade_color": Color(0.528, 0.359, 0.323), "skin/brightness": 1.0,
	"skin/color_depth": 1.0, "skin/highlight": 0.24, "skin/shadow_edge": 0.16,
	"skin/softness": 0.0, "skin/light_tint": 1.0, "skin/rim": 0.0, "skin/detail": 1.0}

var values := {}
var june: Node3D
var environment: Environment
var grade: ShaderMaterial
var panel := PanelContainer.new()
var _refresh: Array[Callable] = []


func setup(actor: Node3D, env: Environment, screen: ShaderMaterial) -> void:
	june = actor
	environment = env
	grade = screen
	# Above the wardrobe drawer.
	layer = 10
	values = _defaults()
	_load()
	_build()
	apply()


func toggle() -> void:
	panel.visible = not panel.visible
	opened.emit(panel.visible)


func close() -> void:
	panel.hide()


## On the left while dressing her, where the right side shows June.
func dock(left: bool) -> void:
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE if left else Control.PRESET_RIGHT_WIDE)
	panel.offset_left = 20 if left else -402
	panel.offset_right = 402 if left else -20
	panel.offset_top = 18
	panel.offset_bottom = -18


func apply() -> void:
	for material: ShaderMaterial in june.materials:
		var group := "skin/" if material.get_shader_parameter("skin") else "cloth/"
		for key: String in values:
			if key.begins_with(group):
				material.set_shader_parameter(key.trim_prefix(group), values[key])
	environment.tonemap_exposure = values["scene/exposure"]
	grade.set_shader_parameter("banding", values["scene/banding"])
	grade.set_shader_parameter("shadow_tint", values["scene/shadow_tint"])


func save() -> Error:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if not file:
		push_error("Could not save June's lighting: " + error_string(FileAccess.get_open_error()))
		return FileAccess.get_open_error()
	var data := {}
	for key: String in values:
		data[key] = "#" + values[key].to_html(false) if values[key] is Color else values[key]
	file.store_string(JSON.stringify(data, "\t") + "\n")
	return OK


func _defaults() -> Dictionary:
	var found := {}
	for control: Array in CONTROLS:
		if control.size() > 1:
			found[control[0]] = control[-1]
	return found


func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var saved = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not saved is Dictionary:
		return
	for key: String in values:
		if not saved.has(key):
			continue
		if values[key] is Color:
			values[key] = Color.from_string(str(saved[key]), values[key])
		else:
			values[key] = float(saved[key])


func _use(found: Dictionary) -> void:
	values.merge(found, true)
	for refresh in _refresh:
		refresh.call()
	apply()


func _build() -> void:
	panel.add_theme_stylebox_override("panel", Wheel.style(Wheel.INK, 24, 0))
	add_child(panel)
	dock(false)
	panel.hide()
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	column.add_child(_label("June lighting    (L to close)", 17))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for control: Array in CONTROLS:
		if control.size() == 1:
			var heading := _label(control[0], 16)
			heading.add_theme_color_override("font_color", Wheel.MINT)
			rows.add_child(heading)
		else:
			_row(rows, control)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	var keep := _button(buttons, "Save as default")
	keep.pressed.connect(func() -> void:
		keep.text = "Saved" if save() == OK else "Save failed"
		get_tree().create_timer(1.2).timeout.connect(func() -> void: keep.text = "Save as default")
	)
	_button(buttons, "Revert").pressed.connect(func() -> void:
		var found := _defaults()
		var current := values
		values = found
		_load()
		found = values
		values = current
		_use(found)
	)
	var more := HBoxContainer.new()
	column.add_child(more)
	_button(more, "Built-in look").pressed.connect(func() -> void: _use(_defaults()))
	_button(more, "Old look").pressed.connect(func() -> void:
		var found := _defaults()
		found.merge(ORIGINAL, true)
		_use(found)
	)


func _row(rows: VBoxContainer, control: Array) -> void:
	var key: String = control[0]
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 30
	rows.add_child(row)
	var caption := _label(control[1], 14)
	caption.custom_minimum_size.x = 125
	row.add_child(caption)
	if control.size() == 3:
		var picker := ColorPickerButton.new()
		picker.name = key.replace("/", "_")
		picker.edit_alpha = false
		picker.focus_mode = Control.FOCUS_NONE
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.color = values[key]
		row.add_child(picker)
		picker.color_changed.connect(func(color: Color) -> void:
			values[key] = color
			apply()
		)
		_refresh.append(func() -> void: picker.color = values[key])
		return
	var slider := HSlider.new()
	slider.name = key.replace("/", "_")
	slider.focus_mode = Control.FOCUS_NONE
	# The wheel scrolls the list instead of nudging values.
	slider.scrollable = false
	slider.mouse_filter = Control.MOUSE_FILTER_PASS
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = control[2]
	slider.max_value = control[3]
	slider.step = 0.01
	slider.value = values[key]
	row.add_child(slider)
	var number := _label("%.2f" % values[key], 14)
	number.custom_minimum_size.x = 44
	row.add_child(number)
	slider.value_changed.connect(func(value: float) -> void:
		values[key] = value
		number.text = "%.2f" % value
		apply()
	)
	_refresh.append(func() -> void:
		slider.set_value_no_signal(values[key])
		number.text = "%.2f" % values[key]
	)


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Wheel.PAPER)
	return label


func _button(row: HBoxContainer, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_stylebox_override("normal", Wheel.style(Wheel.PAPER, 16))
	button.add_theme_stylebox_override("hover", Wheel.style(Wheel.MINT, 16))
	button.add_theme_stylebox_override("pressed", Wheel.style(Wheel.MINT, 16))
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Wheel.INK)
	row.add_child(button)
	return button
