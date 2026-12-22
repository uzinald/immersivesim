extends Control
## One stop and assignment per work hour. Hover an hour to plan around its assignment.

const CardDB := preload("res://minigame/data/card_db.gd")
const FONT := preload("res://art/fonts/komika_title.ttf")
const INK := Color(0.04, 0.03, 0.05)
const GOLD := Color(1.0, 0.82, 0.3)
const STEP := 100.0
const STOP_NAMES := {
	"shop": "Shop", "memo": "Memo", "rival": "Rival", "lunch": "Lunch", "final": "Final",
}

var current := 0
var _stops: Array = []
var _details: Array[String] = []
var _clock := 0.0


func configure(run: RefCounted) -> void:
	current = run.round_index
	_stops = run.stops
	size = Vector2(STEP * _stops.size(), 56)
	_details.clear()
	for i in _stops.size():
		var block: Dictionary = run.cfg.blocks[run.blocks[i]]
		var detail := "Hour %d · %s\n%s\n%s · Quota %d" % [
				i + 1, STOP_NAMES[_stops[i]], CardDB.enemies()[i].name, block.name, run.goal_for(i)]
		if run.blocks[i] != "normal":
			detail += "\n" + block.text
		_details.append(detail)
	queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	var index := floori(at_position.x / STEP)
	return _details[index] if index >= 0 and index < _details.size() else ""


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _draw() -> void:
	for i in _stops.size():
		var at := Vector2(STEP * i + 22, 28)
		var fill := Color(0.20, 0.45, 0.33)
		match _stops[i]:
			"memo": fill = Color(0.23, 0.39, 0.65)
			"lunch": fill = Color(0.52, 0.31, 0.62)
			"rival", "final": fill = Color(0.66, 0.22, 0.22)
		var radius := 17.0
		if i == current:
			draw_circle(at, radius + 6.0 + sin(_clock * 4.0) * 1.5, GOLD)
		elif i < current:
			fill = fill.darkened(0.45)
		draw_circle(at, radius + 3, INK)
		draw_circle(at, radius, fill)
		var color := Color(0.68, 0.68, 0.74) if i < current else Color.WHITE
		draw_string_outline(FONT, at + Vector2(-15, 8), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 30, 22, 4, INK)
		draw_string(FONT, at + Vector2(-15, 8), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 30, 22, color)
		draw_string(FONT, at + Vector2(25, 6), STOP_NAMES[_stops[i]], HORIZONTAL_ALIGNMENT_LEFT,
				-1, 16, GOLD if i == current else color)
