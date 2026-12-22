extends RefCounted
const INK := Color("#472f38")
const PAPER := Color("#fff7df")
const PEACH := Color("#ffb094")
const MINT := Color("#abd8bb")
const GOLD := Color("#ffdc80")


static func style(fill: Color, radius: int, border := 3) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.border_color = INK
	box.set_border_width_all(border)
	box.shadow_color = Color("#341c3159")
	box.shadow_size = 3
	box.shadow_offset = Vector2(0,4)
	return box


static func button(parent: Node, id: String, rect: Rect2, caption: String, action: Callable, fill := PAPER, radius := 14, pixels := 16) -> Button:
	var b := Button.new()
	b.name = id.replace("/","_")
	b.position = rect.position
	b.size = rect.size
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",pixels)
	for state in ["normal","hover","pressed","hover_pressed"]:
		b.add_theme_stylebox_override(state,style(fill if state == "normal" else GOLD,radius))
		b.add_theme_color_override("font" + ("" if state == "normal" else "_" + state) + "_color",INK)
	b.pressed.connect(action)
	parent.add_child(b)
	return b
