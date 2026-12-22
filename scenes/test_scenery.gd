extends Node2D

const FLOOR := Color8(165, 143, 133)
const COUCH := preload("res://art/objects/couch.png")
# The couch art is 6400x3600 and shares the character's scale.
# This centers it on the 2600x3600 character canvas.
const COUCH_POSITION := Vector2(-1900.0, 0.0)


func _draw() -> void:
	draw_rect(Rect2(-10000, 2940, 22600, 10000), FLOOR)
	draw_rect(Rect2(-10000, 2905, 22600, 35), Color8(187, 176, 166))
	draw_line(Vector2(-10000, 2905), Vector2(12600, 2905), Color8(159, 151, 145), 8.0)

	_frame(Rect2(-1100, -180, 1550, 1300), Color8(183, 199, 205))
	draw_line(Vector2(-325, -145), Vector2(-325, 1085), Color8(235, 230, 219), 20.0)
	draw_line(Vector2(-1065, 470), Vector2(415, 470), Color8(235, 230, 219), 20.0)
	_frame(Rect2(2150, 100, 1050, 820), Color8(194, 179, 177))
	draw_circle(Vector2(2675, 390), 190.0, Color8(218, 204, 185))
	draw_rect(Rect2(2400, 650, 550, 65), Color8(155, 146, 151))

	draw_texture(COUCH, COUCH_POSITION)


func _frame(rect: Rect2, fill: Color) -> void:
	draw_rect(rect, Color8(134, 116, 105))
	draw_rect(rect.grow(-22.0), Color8(241, 233, 220))
	draw_rect(rect.grow(-42.0), fill)
