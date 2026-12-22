extends CanvasLayer
# Wardrobe drawer (press I). A frosted-glass panel on the left third of the screen with slanted
# category tabs and a two-column list of item cards. The stage listens to opened_changed and pans
# the character into the free two thirds on the right (see test_stage.gd). Click a card to put the
# item on or take it off; hovering a card says what it would swap out.

signal opened_changed(open: bool)

const ItemIcon := preload("res://ui/item_icon.gd")
const FROST_SHADER := preload("res://shaders/frosted_panel.gdshader")

const WIDTH_FRACTION := 1.0 / 3.0 # share of the screen width the drawer reserves; the stage pans by it
const EDGE := 20.0 # gap between the glass and the screen edges
const SLIDE_DISTANCE := 70.0
const SLIDE_TIME := 0.45
const PANEL_RADIUS := 26
const ICON_SIZE := 192
const TAB_SKEW := -0.2 # slant of the tabs; flip the sign to lean the other way
const CATEGORIES := [
	["tops", "Tops"],
	["bottoms", "Bottoms"],
	["legs", "Socks/Legs"],
	["accessories", "Accessories"],
]

const CREAM := Color(0.96, 0.93, 0.86)
const MUTED := Color(0.72, 0.70, 0.70)
const GOLD := Color(0.91, 0.78, 0.52)
const GOOD := Color(0.55, 0.82, 0.60)
const SWAP := Color(0.92, 0.55, 0.50)
const INK := Color(0.10, 0.09, 0.13)

var _manager: Node
var _toggle: Button
var _panel: Control
var _card_grid: GridContainer
var _empty_label: Label
var _count_label: Label
var _footer: Label
var _open := false
var _slide := 0.0
var _slide_tween: Tween
var _category := "tops"
var _hover_id := ""
var _message := ""
var _icons := {} # item id -> ImageTexture (null when the item has no art)


func setup(manager: Node) -> void:
	_manager = manager
	layer = 2
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_toggle = Button.new()
	_toggle.name = "Toggle"
	_toggle.text = "Wardrobe  [I]"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.position = Vector2(EDGE, EDGE)
	_style_button(_toggle, _glass(Color(0.098, 0.098, 0.137, 0.75), Color(GOLD, 0.7), 1, 18))
	_toggle.pressed.connect(_set_open.bind(true))
	root.add_child(_toggle)

	_panel = Control.new()
	_panel.name = "Panel"
	_panel.anchor_right = WIDTH_FRACTION
	_panel.anchor_bottom = 1.0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP # keep clicks on the glass off the character
	root.add_child(_panel)

	var shadow := Panel.new() # soft drop shadow; the frost sits on top of it
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shadow_style := StyleBoxFlat.new()
	shadow_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	shadow_style.set_corner_radius_all(PANEL_RADIUS)
	shadow_style.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	shadow_style.shadow_size = 30
	shadow_style.shadow_offset = Vector2(0.0, 8.0)
	shadow.add_theme_stylebox_override("panel", shadow_style)
	_panel.add_child(shadow)
	shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var frost := ColorRect.new()
	frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frost_material := ShaderMaterial.new()
	frost_material.shader = FROST_SHADER
	frost_material.set_shader_parameter("radius", float(PANEL_RADIUS))
	frost.material = frost_material
	frost.resized.connect(func() -> void: frost_material.set_shader_parameter("rect_size", frost.size))
	_panel.add_child(frost)
	frost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	_panel.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)

	var header := HBoxContainer.new()
	content.add_child(header)
	var title := Label.new()
	title.text = "WARDROBE"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_count_label = Label.new()
	_count_label.add_theme_color_override("font_color", MUTED)
	_count_label.add_theme_font_size_override("font_size", 13)
	header.add_child(_count_label)
	var close := Button.new()
	close.name = "Close"
	close.text = "✕"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close (I)"
	close.add_theme_color_override("font_color", MUTED)
	close.add_theme_color_override("font_hover_color", GOLD)
	close.pressed.connect(_set_open.bind(false))
	header.add_child(close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	content.add_child(body)

	var tabs := VBoxContainer.new()
	tabs.custom_minimum_size.x = 100.0
	tabs.add_theme_constant_override("separation", 8)
	body.add_child(tabs)
	var group := ButtonGroup.new()
	for entry in CATEGORIES:
		var key: String = entry[0]
		var tab := Button.new()
		tab.name = "tab_" + key
		tab.text = entry[1]
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = key == _category
		tab.focus_mode = Control.FOCUS_NONE
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.custom_minimum_size = Vector2(0.0, 44.0)
		_style_tab(tab)
		tab.toggled.connect(func(on: bool) -> void:
			if on:
				_select_category(key))
		tabs.add_child(tab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var scroll_content := VBoxContainer.new()
	scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(scroll_content)
	_card_grid = GridContainer.new()
	_card_grid.columns = 2
	_card_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_grid.add_theme_constant_override("h_separation", 10)
	_card_grid.add_theme_constant_override("v_separation", 10)
	scroll_content.add_child(_card_grid)
	_empty_label = Label.new()
	_empty_label.text = "Nothing here yet."
	_empty_label.add_theme_color_override("font_color", MUTED)
	scroll_content.add_child(_empty_label)

	_footer = Label.new()
	_footer.name = "Status"
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.custom_minimum_size.y = 40.0
	_footer.add_theme_font_size_override("font_size", 13)
	content.add_child(_footer)

	_manager.equipment_changed.connect(_on_equipment_changed)
	_apply_slide(0.0)
	_refresh()
	_set_open(true)


# --- Content ---

func _select_category(key: String) -> void:
	_category = key
	_refresh()


func _refresh() -> void:
	for child in _card_grid.get_children():
		_card_grid.remove_child(child)
		child.queue_free()
	_hover_id = ""
	var shown := 0
	for raw_id in _manager.inventory_ids():
		var id := str(raw_id)
		if str(_manager.item_category(id)) == _category:
			_card_grid.add_child(_make_card(id))
			shown += 1
	_empty_label.visible = shown == 0
	_count_label.text = "%d worn" % _manager.equipped().size()
	_update_footer()


func _make_card(id: String) -> Button:
	var worn: bool = _manager.is_equipped(id)
	var card := Button.new()
	card.name = "item_" + id
	card.custom_minimum_size = Vector2(0.0, 164.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_NONE
	var rest := _glass(Color(GOLD, 0.14), Color(GOLD, 0.95), 2, 16) if worn \
			else _glass(Color(1.0, 1.0, 1.0, 0.07), Color(1.0, 1.0, 1.0, 0.2), 1, 16)
	var hover := _glass(Color(GOLD, 0.2) if worn else Color(1.0, 1.0, 1.0, 0.14), Color(GOLD, 0.9), 2, 16)
	card.add_theme_stylebox_override("normal", rest)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.add_theme_stylebox_override("hover_pressed", hover)
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(_on_card_pressed.bind(id))
	card.mouse_entered.connect(_on_card_hover.bind(id))
	card.mouse_exited.connect(_on_card_hover.bind(""))

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	var texture := _icon_for(id)
	if texture != null:
		var thumb := TextureRect.new()
		thumb.texture = texture
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		thumb.custom_minimum_size.y = 84.0
		thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(thumb)
	else:
		var initials := Label.new()
		initials.text = str(_manager.item_label(id)).left(2).to_upper()
		initials.mouse_filter = Control.MOUSE_FILTER_IGNORE
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initials.size_flags_vertical = Control.SIZE_EXPAND_FILL
		initials.add_theme_font_size_override("font_size", 30)
		initials.add_theme_color_override("font_color", MUTED)
		box.add_child(initials)
	var name_label := Label.new()
	name_label.text = _manager.item_label(id)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", CREAM)
	box.add_child(name_label)
	var covers := Label.new()
	covers.text = _covers_text(id)
	covers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	covers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	covers.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	covers.add_theme_font_size_override("font_size", 11)
	covers.add_theme_color_override("font_color", MUTED)
	box.add_child(covers)

	if worn:
		var badge := Label.new()
		badge.text = "WORN"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", INK)
		var pill := _glass(GOLD, GOLD, 0, 9)
		pill.content_margin_top = 1.0
		pill.content_margin_bottom = 1.0
		pill.content_margin_left = 7.0
		pill.content_margin_right = 7.0
		badge.add_theme_stylebox_override("normal", pill)
		card.add_child(badge)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 8)
	return card


func _covers_text(id: String) -> String:
	var names: Array = []
	for slot in _manager.item_slots(id):
		names.append(str(slot).capitalize())
	return " · ".join(names)


func _icon_for(id: String) -> Texture2D:
	if not _icons.has(id):
		_icons[id] = ItemIcon.build(_manager.item_icon_layers(id), ICON_SIZE)
	return _icons[id]


# --- Interaction ---

func _on_card_pressed(id: String) -> void:
	_manager.toggle(id)


func _on_card_hover(id: String) -> void:
	_hover_id = id
	_update_footer()


# Worn items that would have to come off to make room for this item.
func _displaced_by(id: String) -> Array:
	var result: Array = []
	var wanted: Array = _manager.item_slots(id)
	for other in _manager.equipped():
		if other == id:
			continue
		for slot in _manager.item_slots(other):
			if wanted.has(slot):
				result.append(other)
				break
	return result


func _update_footer() -> void:
	var color := MUTED
	var text := "Pick something to wear."
	if _hover_id != "":
		if _manager.is_equipped(_hover_id):
			text = "Worn. Click to take it off."
		else:
			var displaced := _displaced_by(_hover_id)
			if displaced.is_empty():
				text = "Click to put it on."
				color = GOOD
			else:
				var names: Array = []
				for other in displaced:
					names.append(_manager.item_label(other))
				text = "Putting it on takes off: " + ", ".join(names) + "."
				color = SWAP
	elif _message != "":
		text = _message
		color = GOLD
	_footer.text = text
	_footer.add_theme_color_override("font_color", color)


func _on_equipment_changed(item_id: String, equipped: bool, displaced: Array) -> void:
	_message = "%s %s." % [_manager.item_label(item_id), "put on" if equipped else "taken off"]
	if not displaced.is_empty():
		var names: Array = []
		for other in displaced:
			names.append(_manager.item_label(other))
		_message += " Swapped out: " + ", ".join(names) + "."
	_refresh()


# --- Open / close ---

func _set_open(value: bool) -> void:
	if value == _open and _slide_tween != null:
		return
	_open = value
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.tween_method(_apply_slide, _slide, 1.0 if value else 0.0, SLIDE_TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	opened_changed.emit(value)


func _apply_slide(amount: float) -> void:
	_slide = amount
	_panel.visible = amount > 0.001
	_panel.modulate.a = amount
	var shift := (amount - 1.0) * SLIDE_DISTANCE
	_panel.offset_left = EDGE + shift
	_panel.offset_right = -10.0 + shift
	_panel.offset_top = EDGE
	_panel.offset_bottom = -EDGE
	_toggle.visible = amount < 0.5
	_toggle.modulate.a = 1.0 - amount


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_I:
		_set_open(not _open)
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and _open:
		_set_open(false)
		get_viewport().set_input_as_handled()


# --- Styling ---

func _glass(background: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


func _style_button(button: Button, style: StyleBoxFlat) -> void:
	var hover := style.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.17, 0.16, 0.22, 0.85)
	hover.border_color = GOLD
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", CREAM)
	button.add_theme_color_override("font_hover_color", GOLD)


func _style_tab(tab: Button) -> void:
	var rest := _glass(Color(1.0, 1.0, 1.0, 0.07), Color(1.0, 1.0, 1.0, 0.18), 1, 8)
	var hover := _glass(Color(1.0, 1.0, 1.0, 0.14), Color(GOLD, 0.8), 1, 8)
	var active := _glass(Color(GOLD, 0.95), Color(1.0, 1.0, 1.0, 0.55), 1, 8)
	for style in [rest, hover, active]:
		style.skew = Vector2(TAB_SKEW, 0.0)
		style.content_margin_left = 14.0
	tab.add_theme_stylebox_override("normal", rest)
	tab.add_theme_stylebox_override("hover", hover)
	tab.add_theme_stylebox_override("pressed", active)
	tab.add_theme_stylebox_override("hover_pressed", active)
	tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	tab.add_theme_font_size_override("font_size", 14)
	tab.add_theme_color_override("font_color", CREAM)
	tab.add_theme_color_override("font_hover_color", GOLD)
	tab.add_theme_color_override("font_pressed_color", INK)
	tab.add_theme_color_override("font_hover_pressed_color", INK)
