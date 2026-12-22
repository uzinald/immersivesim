extends Control
## The workday as a row of stops: a shop before every round, with lunch in the middle.

const FONT := preload("res://art/fonts/komika_title.ttf")
const INK := Color(0.04, 0.03, 0.05)
const STOPS := ["$", "1", "$", "2", "$", "3", "LUNCH", "4", "$", "5", "$", "6"]
const GAP := 66.0

var current := 0
var _clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(GAP * STOPS.size(), 56)


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _draw() -> void:
	draw_line(Vector2(GAP / 2.0, 28), Vector2(size.x - GAP / 2.0, 28), Color(1, 1, 1, 0.18), 5)
	draw_line(Vector2(GAP / 2.0, 28), Vector2(GAP / 2.0 + current * GAP, 28), Color(0.95, 0.72, 0.2), 5)
	for i in STOPS.size():
		var at := Vector2(GAP / 2.0 + i * GAP, 28)
		var round_stop: bool = STOPS[i].is_valid_int()
		var radius := 21.0 if round_stop or STOPS[i] == "LUNCH" else 15.0
		var fill := Color(0.62, 0.22, 0.22) if round_stop else Color(0.20, 0.45, 0.33)
		if i < current:
			fill = fill.darkened(0.45)
		if i == current:
			radius += 4.0 + sin(_clock * 4.0) * 2.0
			draw_circle(at, radius + 6, Color(1.0, 0.82, 0.3, 0.9))
		draw_circle(at, radius + 3, INK)
		draw_circle(at, radius, fill)
		var text: String = STOPS[i]
		var font_size := 15 if text == "LUNCH" else 24
		var wide := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var base := at + Vector2(-wide / 2.0, font_size * 0.36)
		draw_string_outline(FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, INK)
		draw_string(FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
