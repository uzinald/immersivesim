extends Control
## The assignment being attacked: a drawn-in-code piece of office work with a face, and the bar of
## effort it still needs. Damage past zero fills a gold overtime bar with a coin per bonus dollar.

const FONT := preload("res://art/fonts/komika_title.ttf")
const INK := Color(0.04, 0.03, 0.05)
const PAPER := Color(0.97, 0.94, 0.86)
const SIZE := Vector2(760, 408)
const HEART := Vector2(380, 150) # where attacks land
const BAR := Rect2(40, 356, 680, 44)

var title := ""
var note := ""
var look := "report"
var quota := 100 # 0 is the sandbox dummy, which cannot be finished
var damage := 0
var bonus_step := 0.2
var bonus_max := 4
var show_bar := true

var _ghost := 0.0
var _squash := 0.0
var _white := 0.0
var _clock := 0.0
var _done := 0.0 # the DONE stamp landing


func _ready() -> void:
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_assignment(data: Dictionary, goal: int) -> void:
	title = data.name
	note = data.note
	look = data.look
	quota = goal
	set_damage(0)
	_ghost = 0.0
	_done = 0.0


func set_damage(value: int) -> void:
	damage = value
	queue_redraw()


func hit(amount: int) -> void:
	damage += amount
	var weight := clampf(float(amount) / maxf(quota if quota > 0 else 100, 1.0) * 6.0, 0.25, 1.0)
	_squash = maxf(_squash, weight)
	_white = maxf(_white, weight)


func beaten() -> bool:
	return quota > 0 and damage >= quota


func _process(delta: float) -> void:
	_clock += delta
	_squash = maxf(_squash - delta * 4.0, 0.0)
	_white = maxf(_white - delta * 5.0, 0.0)
	_ghost = lerpf(_ghost, float(damage), minf(delta * 3.0, 1.0))
	_done = move_toward(_done, 1.0 if beaten() else 0.0, delta * 3.5)
	queue_redraw()


func _box(rect: Rect2, color: Color, radius := 12, border := 6) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = INK
	box.set_border_width_all(border)
	box.set_corner_radius_all(radius)
	draw_style_box(box, rect)


func _text(text: String, at: Vector2, font_size: int, color := Color.WHITE, centred := true) -> void:
	if centred:
		at.x -= FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2.0
	draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(font_size * 0.25), INK)
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw() -> void:
	var breathe := sin(_clock * 1.8)
	var lean := sin(_clock * 0.9) * 0.015 + sin(_clock * 55.0) * 0.05 * _squash
	var stretch := Vector2(1.0 + _squash * 0.10, 1.0 - _squash * 0.09 + breathe * 0.008)
	# Shadow, then the body pivoting about its base.
	draw_set_transform(Vector2(380, 270), 0.0, Vector2(1.0, 0.16))
	draw_circle(Vector2.ZERO, 165 - breathe * 4, Color(0, 0, 0, 0.35))
	var pose := Transform2D(lean, stretch, 0.0, Vector2(380, 264 - _squash * 6)) * Transform2D(0.0, Vector2(-380, -264))
	draw_set_transform_matrix(pose)
	match look:
		"inbox":
			_inbox()
		"receipt":
			_receipt()
		"deck":
			_deck()
		"sheet":
			_sheet()
		"audit":
			_audit()
		_:
			_report()
	_scars()
	_face()
	if _white > 0.0:
		_box(Rect2(235, 28, 290, 238), Color(1, 1, 1, _white * 0.45), 20, 0)
	draw_set_transform(Vector2.ZERO)
	if _done > 0.0:
		var scale_by := 1.0 + (1.0 - _done) * 1.6
		draw_set_transform(Vector2(380, 170), -0.22, Vector2(scale_by, scale_by))
		var red := Color(0.86, 0.12, 0.10, _done)
		draw_rect(Rect2(-150, -52, 300, 104), Color(PAPER, _done * 0.93))
		draw_rect(Rect2(-150, -52, 300, 104), red, false, 12)
		draw_string(FONT, Vector2(-150, 30), "DONE!", HORIZONTAL_ALIGNMENT_CENTER, 300, 84, red)
		draw_set_transform(Vector2.ZERO)
	_text(title, Vector2(380, 306), 46)
	_text(note, Vector2(380, 342), 22, Color(0.75, 0.78, 0.9))
	if show_bar:
		_bar()


func _page(rect: Rect2, color := PAPER) -> void:
	_box(rect, color, 10, 6)
	draw_colored_polygon(PackedVector2Array([Vector2(rect.end.x - 40, rect.position.y + 6),
			Vector2(rect.end.x - 6, rect.position.y + 40), Vector2(rect.end.x - 40, rect.position.y + 40)]),
			color.darkened(0.2))


func _report() -> void:
	_box(Rect2(270, 52, 250, 214), Color(0.82, 0.80, 0.74))
	_page(Rect2(255, 38, 250, 224))
	for i in 3:
		draw_rect(Rect2(278, 58 + i * 16, 150 - i * 30, 7), Color(0.4, 0.4, 0.5))
	for i in 5:
		var tall := 20.0 + ((i * 37) % 50)
		draw_rect(Rect2(292 + i * 38, 248 - tall, 24, tall), Color.from_hsv(0.58 - i * 0.04, 0.6, 0.85))


func _inbox() -> void:
	for i in 6:
		var at := Vector2(268 + (i * 53) % 40, 40 + i * 30 + sin(_clock * 2.0 + i) * 2.0)
		_box(Rect2(at, Vector2(196, 56)), PAPER if i % 2 == 0 else Color(0.95, 0.84, 0.55), 6, 5)
		draw_polyline(PackedVector2Array([at + Vector2(4, 4), at + Vector2(98, 32), at + Vector2(192, 4)]), INK, 4)
	_box(Rect2(240, 212, 280, 54), Color(0.32, 0.45, 0.55))
	draw_circle(Vector2(500, 56), 30, Color(0.88, 0.18, 0.15))
	_text("99+", Vector2(500, 66), 26)


func _receipt() -> void:
	var points := PackedVector2Array([Vector2(285, 34), Vector2(475, 34), Vector2(475, 256)])
	for i in range(9, -1, -1):
		points.append(Vector2(285 + i * 19 + 9.5, 266))
		points.append(Vector2(285 + i * 19, 254))
	draw_colored_polygon(points, PAPER)
	points.append(points[0])
	draw_polyline(points, INK, 6)
	for i in 5:
		draw_rect(Rect2(305, 56 + i * 15, 80 + (i * 29) % 50, 6), Color(0.45, 0.45, 0.5))
		_text("$%d" % (13 + i * 17), Vector2(450, 64 + i * 15), 16, Color(0.95, 0.75, 0.3))
	_box(Rect2(245, 180, 62, 40), Color(0.98, 0.92, 0.55), 4, 4)
	_box(Rect2(455, 214, 62, 40), Color(0.98, 0.92, 0.55), 4, 4)


func _deck() -> void:
	draw_line(Vector2(380, 30), Vector2(380, 270), INK, 12)
	draw_line(Vector2(380, 220), Vector2(330, 268), INK, 10)
	draw_line(Vector2(380, 220), Vector2(430, 268), INK, 10)
	_box(Rect2(228, 36, 304, 196), Color(0.20, 0.22, 0.30), 8)
	_box(Rect2(242, 50, 276, 168), PAPER, 4, 0)
	draw_circle(Vector2(290, 92), 28, Color(0.95, 0.45, 0.30))
	draw_colored_polygon(PackedVector2Array([Vector2(290, 92), Vector2(290, 62), Vector2(318, 92)]), Color(0.3, 0.6, 0.9))
	for i in 3:
		draw_rect(Rect2(340, 72 + i * 18, 150 - i * 24, 8), Color(0.4, 0.4, 0.5))


func _sheet() -> void:
	_box(Rect2(232, 40, 296, 226), PAPER, 8)
	draw_rect(Rect2(238, 46, 284, 28), Color(0.16, 0.55, 0.32))
	for i in 7:
		draw_line(Vector2(238, 74 + i * 27), Vector2(522, 74 + i * 27), Color(0.65, 0.68, 0.7), 2)
	for i in 5:
		draw_line(Vector2(238 + i * 57, 74), Vector2(238 + i * 57, 260), Color(0.65, 0.68, 0.7), 2)
	draw_rect(Rect2(296, 210, 56, 26), Color(0.95, 0.35, 0.30, 0.7 + 0.3 * sin(_clock * 4.0)))
	_text("#REF!", Vector2(324, 230), 18)


func _audit() -> void:
	for i in 3:
		var x := 232.0 + i * 100.0
		_box(Rect2(x, 44 - (12 if i == 1 else 0), 98, 222 + (12 if i == 1 else 0)),
				Color(0.45, 0.14, 0.18).lightened(i * 0.06), 10)
		_box(Rect2(x + 20, 190, 58, 44), PAPER, 4, 3)
		draw_circle(Vector2(x + 49, 250), 8, INK)


## Red pen strikes pile up as the work gets done.
func _scars() -> void:
	var share := clampf(float(damage) / (quota if quota > 0 else 400), 0.0, 1.0)
	for i in int(share * 9.0):
		var y := 62.0 + (i * 71) % 180
		var x := 262.0 + (i * 113) % 160
		var from := Vector2(x, y)
		draw_polyline(PackedVector2Array([from, from + Vector2(34, -12), from + Vector2(40, 4), from + Vector2(82, -14)]),
				Color(0.88, 0.14, 0.12, 0.85), 7)


func _face() -> void:
	var hurt := _squash > 0.25
	var look_at_mouse := (get_local_mouse_position() - HEART).limit_length(200) / 200.0 * 7.0
	for side: float in [-1.0, 1.0]:
		var eye := Vector2(380 + side * 44, 132)
		if beaten():
			for flip: float in [-1.0, 1.0]:
				draw_line(eye + Vector2(-18, -18 * flip), eye + Vector2(18, 18 * flip), INK, 10)
			continue
		draw_circle(eye, 29, INK)
		if hurt:
			draw_circle(eye, 23, Color.WHITE)
			draw_line(eye + Vector2(-20 * side, -14), eye + Vector2(12 * side, 0), INK, 9)
			draw_line(eye + Vector2(12 * side, 0), eye + Vector2(-20 * side, 14), INK, 9)
		else:
			draw_circle(eye, 23, Color.WHITE)
			draw_circle(eye + look_at_mouse, 10, INK)
		draw_line(eye + Vector2(side * 36, -42), eye + Vector2(-side * 20, -24), INK, 12)
	var mouth := PackedVector2Array()
	var open := 6.0 + _squash * 22.0
	for i in 9:
		mouth.append(Vector2(340 + i * 10, 184 + (open if i % 2 == 1 else -3.0) - sin(i / 8.0 * PI) * 10))
	draw_polyline(mouth, INK, 8)


func _bar() -> void:
	_box(BAR, Color(0.10, 0.08, 0.12), 14, 5)
	var inner := BAR.grow(-7)
	if quota <= 0:
		_text("%d damage dealt" % damage, BAR.get_center() + Vector2(0, 11), 30)
		return
	var left := clampf(1.0 - float(damage) / quota, 0.0, 1.0)
	var late := clampf(1.0 - _ghost / quota, 0.0, 1.0)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * late, inner.size.y)), Color(1.0, 0.92, 0.7))
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * left, inner.size.y)), Color(0.86, 0.20, 0.22))
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * left, inner.size.y * 0.4)), Color(1, 1, 1, 0.18))
	if not beaten():
		_text("%d / %d effort left" % [quota - mini(damage, quota), quota], BAR.get_center() + Vector2(0, 11), 30)
		return
	var over := float(damage) / quota - 1.0
	if bonus_max == 0:
		_text("%d damage · quota met" % damage, BAR.get_center() + Vector2(0, 11), 30)
		return
	var full := bonus_step * bonus_max
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(over / full, 0.0, 1.0), inner.size.y)),
			Color(0.95, 0.72, 0.15))
	for i in bonus_max:
		var earned := over >= bonus_step * (i + 1) - 0.0001
		var at := Vector2(inner.end.x - 24 - (bonus_max - 1 - i) * 42, BAR.get_center().y)
		draw_circle(at, 18, INK)
		draw_circle(at, 14, Color(1.0, 0.86, 0.3) if earned else Color(0.35, 0.33, 0.3))
		_text("$", at + Vector2(0, 8), 22, Color.WHITE if earned else Color(0.6, 0.6, 0.6))
	_text("Overtime pay  +%d%%" % int(over * 100.0), Vector2(inner.position.x + 14, BAR.get_center().y + 11), 30,
			Color.WHITE, false)
