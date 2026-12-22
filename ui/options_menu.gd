extends CanvasLayer
## Esc menu. Add further tabs in _ready.

const Sfx = preload("res://life_sim/sfx.gd")
const SAVE := "user://audio.cfg"
var config := ConfigFile.new()


func _ready() -> void:
	layer = 50
	Sfx.setup_buses()
	config.load(SAVE)
	var dim := ColorRect.new()
	dim.color = Color(0,0,0,0.45)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(420,220)
	column.add_child(tabs)
	var audio := VBoxContainer.new()
	audio.name = "Audio"
	audio.add_theme_constant_override("separation",14)
	tabs.add_child(audio)
	for bus: String in ["Master","Effects","Ambience"]:
		_slider(audio,bus)
	var close := Button.new()
	close.text = "Resume"
	close.pressed.connect(hide)
	column.add_child(close)
	hide()


func _slider(parent: Control, bus: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title := Label.new()
	title.text = bus
	title.custom_minimum_size.x = 100
	row.add_child(title)
	var slider := HSlider.new()
	slider.max_value = 100
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size.x = 52
	row.add_child(number)
	var apply := func(value: float) -> void:
		var index := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_volume_db(index,linear_to_db(value/100.0))
		AudioServer.set_bus_mute(index,value <= 0.0)
		number.text = "%d%%" % int(value)
	slider.value = config.get_value("audio",bus,100.0)
	apply.call(slider.value)
	slider.value_changed.connect(func(value: float) -> void:
		apply.call(value)
		config.set_value("audio",bus,value)
		config.save(SAVE))


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
