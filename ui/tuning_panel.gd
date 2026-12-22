class_name TuningPanel
extends CanvasLayer
# F1 rig tuning. Every body part has its own expandable section holding that part's sliders; parts
# that change with body weight split into a section per weight stage inside it.

const PANEL_WIDTH := 390.0
# Top to bottom of the body. Parts missing here are added after these.
const PART_ORDER := ["head", "cheeks", "neck", "chest", "arms", "torso", "belly", "hips", "thighs", "lower_legs"]

var panel: PanelContainer
var scroll: ScrollContainer
var rows: VBoxContainer
var sliders := {} # property name -> HSlider


func _ready() -> void:
	panel = PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_WIDTH
	panel.offset_right = 0.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0
	add_child(panel)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)

	var title := Label.new()
	title.text = "Rig Tuning"
	rows.add_child(title)
	var params := get_parent().get_node("Character").get("params") as RigParams

	var general := _section(rows, "General", true)
	_build_weight_slider(general, params)

	for part in _ordered_parts():
		var section := _section(rows, str(part).capitalize(), false)
		if part == "belly":
			_build_slider(section, "Stomach fullness", "stomach_fullness", params)
		elif part == "cheeks":
			_build_slider(section, "Cheek fullness", "cheek_fullness", params)
		if RigParams.STAGE_PARTS.has(part):
			for stage in range(1, params.stage_count() + 1):
				var stage_section := _section(section, "Weight %d lbs (stage %d)" % [roundi(params.stage_weight_lbs(stage)), stage], stage == 1)
				for effect in RigParams.EFFECTS:
					var property := "%s_%s_stage_%d" % [part, effect, stage]
					if params.get(property) != null:
						_build_slider(stage_section, str(effect).capitalize(), property, params)
				if part == "belly" and params.get("belly_shadow_stage_%d" % stage) != null:
					_build_slider(stage_section, "Shadow", "belly_shadow_stage_%d" % stage, params)
		else:
			for effect in RigParams.EFFECTS:
				_build_slider(section, str(effect).capitalize(), "%s_%s" % [part, effect], params)


func _ordered_parts() -> Array:
	var result: Array = []
	for part in PART_ORDER:
		if RigParams.STAGE_PARTS.has(part) or RigParams.STATIC_PARTS.has(part):
			result.append(part)
	for part in RigParams.STAGE_PARTS + RigParams.STATIC_PARTS:
		if not result.has(part):
			result.append(part)
	return result


# An expandable section; returns the box to put its controls in.
func _section(parent: Control, title_text: String, expanded: bool) -> VBoxContainer:
	var fold := FoldableContainer.new()
	fold.title = title_text
	fold.folded = not expanded
	fold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(fold)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fold.add_child(body)
	return body


func _build_weight_slider(parent: Control, params: RigParams) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var label := Label.new()
	label.text = "Body weight"
	label.custom_minimum_size.x = 112.0
	label.add_theme_font_size_override("font_size", 14)
	row.add_child(label)
	var slider := HSlider.new()
	slider.name = "body_weight"
	slider.min_value = params.min_weight_lbs()
	slider.max_value = params.max_weight_lbs()
	slider.step = 1.0
	slider.value = params.weight_lbs()
	slider.custom_minimum_size.x = 90.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := SpinBox.new()
	number.name = "body_weight_value"
	number.min_value = slider.min_value
	number.max_value = slider.max_value
	number.step = 1.0
	number.suffix = " lbs"
	number.value = roundf(slider.value)
	row.add_child(number)
	sliders["body_weight"] = slider
	slider.value_changed.connect(func(value: float) -> void:
		params.set_weight_lbs(value)
		number.set_value_no_signal(roundf(value)))
	number.value_changed.connect(func(value: float) -> void: slider.value = value)
	var buttons := HBoxContainer.new()
	buttons.name = "stage_buttons"
	parent.add_child(buttons)
	for stage in range(1, params.stage_count() + 1):
		var button := Button.new()
		button.name = "stage_%d" % stage
		button.text = "Stage %d" % stage
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pounds := params.stage_weight_lbs(stage)
		button.pressed.connect(func() -> void: slider.value = pounds)
		buttons.add_child(button)


func _build_slider(parent: Control, label_text: String, property: String, params: RigParams) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 112.0
	label.add_theme_font_size_override("font_size", 14)
	row.add_child(label)
	var slider := HSlider.new()
	slider.name = property
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = params.get(property)
	slider.custom_minimum_size.x = 90.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := SpinBox.new()
	number.name = property + "_value"
	number.min_value = 0.0
	number.max_value = 100.0
	number.step = 1.0
	number.suffix = "%"
	number.value = roundf(slider.value * 100.0)
	row.add_child(number)
	sliders[property] = slider
	slider.value_changed.connect(func(value: float) -> void:
		params.set(property, value)
		number.set_value_no_signal(roundf(value * 100.0)))
	number.value_changed.connect(func(value: float) -> void: slider.value = value / 100.0)
