extends Button
## One option on a choice screen: a colored banner saying what kind of thing it is, a drawn
## icon, the name, what it does and a reward chip. Everything is vector art.

const FONT := preload("res://art/fonts/komika_title.ttf")
const INK := Color(0.04, 0.03, 0.05)
const CATEGORIES := {
	"shop": ["SHOP", Color(0.20, 0.55, 0.38)],
	"dept": ["SPECIALTY SHOP", Color(0.16, 0.47, 0.72)],
	"luxury": ["LUXURY SHOP", Color(0.80, 0.60, 0.12)],
	"perk": ["SHOP", Color(0.20, 0.55, 0.38)],
	"break": ["BREAK", Color(0.36, 0.38, 0.76)],
	"gamble": ["CHALLENGE", Color(0.78, 0.36, 0.14)],
	"alert": ["UH OH", Color(0.72, 0.18, 0.18)],
	"lunch": ["LUNCH BREAK", Color(0.56, 0.30, 0.64)],
	"memo": ["MEMO", Color(0.10, 0.55, 0.58)],
	"skip": ["NO THANKS", Color(0.38, 0.40, 0.46)],
	"goal": ["FINAL PUSH", Color(0.66, 0.22, 0.22)],
}
const DEPT_COLORS := {
	"exec": Color(0.83, 0.55, 0.16), "records": Color(0.24, 0.52, 0.80), "break": Color(0.80, 0.34, 0.45),
	"it": Color(0.30, 0.60, 0.60), "sched": Color(0.45, 0.40, 0.80), "hr": Color(0.62, 0.34, 0.68),
	"mkt": Color(0.86, 0.42, 0.18), "sales": Color(0.30, 0.62, 0.34), "night": Color(0.28, 0.33, 0.55),
}

var info := {}


func setup(data: Dictionary) -> void:
	info = data
	flat = true
	focus_mode = Control.FOCUS_NONE
	for style: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _box(rect: Rect2, color: Color, radius: int, border := 0, edge := INK) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(border)
	style.border_color = edge
	draw_style_box(style, rect)


func _text(text: String, y: float, font_size: int, color: Color, lines := 1) -> void:
	var width := size.x - 36.0
	while font_size > 14 and FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width,
			font_size).y > lines * FONT.get_height(font_size) + 1.0:
		font_size -= 1
	var at := Vector2(18, y + FONT.get_ascent(font_size))
	draw_multiline_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, lines, 5, INK)
	draw_multiline_string(FONT, at, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, lines, color)


func _draw() -> void:
	var category: Array = CATEGORIES[info.category]
	var accent: Color = category[1]
	var icon: String = info.icon
	if icon.begins_with("dept_"):
		accent = DEPT_COLORS[icon.trim_prefix("dept_")]
	var hover := is_hovered()
	var rect := Rect2(Vector2.ZERO, size)
	_box(rect.grow(6), accent.lightened(0.35) if hover else INK, 30)
	_box(rect, accent.darkened(0.68), 26)
	_box(Rect2(0, 0, size.x, 58), accent, 26)
	draw_rect(Rect2(0, 34, size.x, 24), accent)
	_text(category[0], 13, 22, Color.WHITE)
	if info.category == "luxury": # gilt frame
		_box(rect.grow(-10), Color.TRANSPARENT, 20, 3, Color(1.0, 0.85, 0.4))
	var center := Vector2(size.x / 2.0, 154)
	draw_circle(center, 78, accent.darkened(0.25))
	draw_arc(center, 78, 0, TAU, 48, accent.lightened(0.45), 5.0, true)
	_icon(icon, center, Color.WHITE, accent.darkened(0.45))
	_text(info.title, 250, 36, Color(1.0, 0.88, 0.45))
	_text(info.text, 308, 23, Color(0.94, 0.94, 0.98), 4)
	if info.tag != "":
		var chip := Rect2(30, size.y - 66, size.x - 60, 46)
		_box(chip, accent.darkened(0.15), 23, 3, accent.lightened(0.4))
		_text(info.tag, chip.position.y + 9, 22, Color.WHITE)


func _poly(center: Vector2, points: Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p: Array in points:
		out.append(center + Vector2(p[0], p[1]))
	draw_colored_polygon(out, color)


func _icon(icon: String, c: Vector2, fg: Color, bg: Color) -> void:
	var line := func(a: Vector2, b: Vector2, color := fg, width := 8.0) -> void:
		draw_line(c + a, c + b, color, width, true)
	var rect := func(x: float, y: float, w: float, h: float, color := fg) -> void:
		draw_rect(Rect2(c + Vector2(x, y), Vector2(w, h)), color)
	var dot := func(x: float, y: float, r: float, color := fg) -> void:
		draw_circle(c + Vector2(x, y), r, color)
	var ring := func(r: float, from := 0.0, to := TAU, width := 8.0) -> void:
		draw_arc(c, r, from, to, 40, fg, width, true)
	match icon:
		"dept_mkt": # megaphone
			_poly(c, [[-42, -10], [30, -40], [30, 40], [-42, 10]], fg)
			rect.call(-30, 8, 16, 34)
			dot.call(40, 0, 10)
		"dept_sales":
			dot.call(0, 0, 42)
			draw_string(FONT, c + Vector2(-16, 18), "$", HORIZONTAL_ALIGNMENT_CENTER, 32, 52, bg)
		"dept_night": # crescent moon
			dot.call(0, 0, 40)
			dot.call(18, -12, 34, bg)
		"bag":
			draw_arc(c + Vector2(0, -20), 20, PI, TAU, 20, fg, 8.0, true)
			_poly(c, [[-36, -20], [36, -20], [44, 40], [-44, 40]], fg)
		"diamond":
			_poly(c, [[-46, -12], [-24, -38], [24, -38], [46, -12], [0, 44]], fg)
			line.call(Vector2(-46, -12), Vector2(46, -12), bg, 4.0)
			line.call(Vector2(-18, -36), Vector2(0, 40), bg, 4.0)
			line.call(Vector2(18, -36), Vector2(0, 40), bg, 4.0)
		"tag":
			_poly(c, [[-44, -34], [6, -34], [46, 6], [6, 46], [-44, -4]], fg)
			dot.call(-24, -14, 9, bg)
		"cycle":
			ring.call(32, 0.5, TAU - 0.4, 11.0)
			_poly(c, [[14, -24], [50, -30], [40, 6]], fg)
		"coin":
			dot.call(0, 0, 42)
			dot.call(0, 0, 32, bg)
			draw_string(FONT, c + Vector2(-16, 18), "$", HORIZONTAL_ALIGNMENT_CENTER, 32, 52, fg)
		"chart":
			for i in 3:
				rect.call(-40 + i * 30, 16 - i * 22, 20, 24 + i * 22)
			line.call(Vector2(-42, -4), Vector2(30, -42))
			_poly(c, [[16, -46], [44, -48], [36, -20]], fg)
		"person", "dept_hr":
			dot.call(0, -22, 20)
			_poly(c, [[-18, 4], [18, 4], [38, 42], [-38, 42]], fg)
			if icon == "dept_hr":
				line.call(Vector2(28, -24), Vector2(52, -24))
				_poly(c, [[46, -36], [62, -24], [46, -12]], fg)
		"box":
			rect.call(-40, -14, 80, 52)
			_poly(c, [[-48, -30], [48, -30], [40, -14], [-40, -14]], fg)
			rect.call(-7, -30, 14, 68, bg)
		"book", "paper", "dept_records":
			if icon == "dept_records":
				rect.call(-22, -44, 58, 70)
				rect.call(-30, -34, 58, 70, bg)
			rect.call(-36, -28, 56, 68)
			for i in 4:
				rect.call(-26, -16 + i * 13, 36, 5, bg)
			if icon == "book":
				line.call(Vector2(30, -28), Vector2(30, 40))
		"door":
			rect.call(-30, -42, 60, 84)
			rect.call(-20, -32, 40, 74, bg)
			dot.call(10, 6, 6)
		"arrow":
			_poly(c, [[0, -46], [38, -4], [14, -4], [14, 42], [-14, 42], [-14, -4], [-38, -4]], fg)
		"die":
			rect.call(-36, -36, 72, 72)
			for p: Vector2 in [Vector2(-18, -18), Vector2(18, -18), Vector2.ZERO, Vector2(-18, 18), Vector2(18, 18)]:
				dot.call(p.x, p.y, 7, bg)
		"desk":
			rect.call(-46, -8, 92, 14)
			rect.call(-40, 6, 10, 36)
			rect.call(30, 6, 10, 36)
			rect.call(-18, -40, 36, 26)
		"bolt":
			_poly(c, [[8, -48], [-28, 8], [-4, 8], [-12, 48], [30, -12], [6, -12]], fg)
		"donut", "dept_break":
			ring.call(30, 0.0, TAU, 26.0)
			for i in 6:
				dot.call(cos(i * 1.05) * 30, sin(i * 1.05) * 30, 4, bg)
		"warn":
			_poly(c, [[0, -48], [50, 38], [-50, 38]], fg)
			rect.call(-6, -18, 12, 32, bg)
			dot.call(0, 26, 7, bg)
		"wrench", "dept_it":
			ring.call(26, 0.0, TAU, 14.0)
			for i in 8:
				var dir := Vector2.from_angle(i * TAU / 8.0)
				line.call(dir * 28, dir * 44, fg, 13.0)
		"clock", "dept_sched":
			ring.call(40)
			line.call(Vector2.ZERO, Vector2(0, -28))
			line.call(Vector2.ZERO, Vector2(20, 10))
		"cake":
			rect.call(-40, 0, 80, 40)
			rect.call(-40, 14, 80, 7, bg)
			for i in 3:
				rect.call(-25 + i * 22, -28, 7, 28)
				dot.call(-21.5 + i * 22, -36, 7)
		"cup":
			rect.call(-34, -22, 56, 60)
			draw_arc(c + Vector2(24, 4), 18, -PI / 2.0, PI / 2.0, 20, fg, 9.0, true)
			line.call(Vector2(-18, -46), Vector2(-12, -32), fg, 5.0)
			line.call(Vector2(8, -46), Vector2(2, -32), fg, 5.0)
		"fork":
			for x: float in [-30, -20, -10]:
				line.call(Vector2(x, -42), Vector2(x, -12), fg, 5.0)
			line.call(Vector2(-20, -14), Vector2(-20, 44), fg, 10.0)
			_poly(c, [[18, -44], [36, -30], [34, 4], [24, 4], [24, 44], [16, 44]], fg)
		"dept_exec":
			var star := []
			for i in 10:
				var r := 46.0 if i % 2 == 0 else 20.0
				var a := -PI / 2.0 + i * PI / 5.0
				star.append([cos(a) * r, sin(a) * r])
			_poly(c, star, fg)
