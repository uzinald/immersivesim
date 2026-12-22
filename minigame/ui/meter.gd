extends Control
## "Who's doing the work": damage per card this fight, split into its own atk and taken Credit.

const FONT := preload("res://art/fonts/komika_title.ttf")
const INK := Color(0.04, 0.03, 0.05)
const OWN := Color(0.35, 0.68, 1.0)
const CREDIT := Color(1.0, 0.78, 0.18)
const ROWS := 7

var rows := {} # uid -> {name, own, credit}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add(uid: int, name: String, own: int, credit: int) -> void:
	if not rows.has(uid):
		rows[uid] = {"name": name, "own": 0, "credit": 0}
	rows[uid].own += own
	rows[uid].credit += credit
	queue_redraw()


func _text(text: String, at: Vector2, font_size: int, color := Color.WHITE, width := -1.0) -> void:
	draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, 6, INK)
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, color)


func _draw() -> void:
	draw_style_box(_panel(), Rect2(Vector2.ZERO, size))
	_text("Who's doing the work", Vector2(16, 34), 28)
	draw_rect(Rect2(16, 46, 14, 14), OWN)
	_text("own atk", Vector2(36, 60), 18)
	draw_rect(Rect2(140, 46, 14, 14), CREDIT)
	_text("Credit", Vector2(160, 60), 18, CREDIT)
	var list: Array = rows.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.own + a.credit > b.own + b.credit)
	var top := 1.0
	for row: Dictionary in list:
		top = maxf(top, row.own + row.credit)
	var y := 72.0
	for row: Dictionary in list.slice(0, ROWS):
		var wide := size.x - 100.0
		var own: float = wide * row.own / top
		var credit: float = wide * row.credit / top
		draw_rect(Rect2(16, y, wide, 34), Color(1, 1, 1, 0.07))
		draw_rect(Rect2(16, y, own, 34), OWN.darkened(0.25))
		draw_rect(Rect2(16 + own, y, credit, 34), CREDIT.darkened(0.2))
		_text(row.name, Vector2(22, y + 25), 20, Color.WHITE, wide - 10)
		_text(str(row.own + row.credit), Vector2(size.x - 76, y + 27), 26)
		y += 40.0


func _panel() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.06, 0.11, 0.85)
	box.set_corner_radius_all(16)
	return box
