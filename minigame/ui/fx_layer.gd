extends Control
## Everything that flies over the table: attacks, Credit streams, numbers, paper scraps, the lines
## that show who takes Credit from whom, and the consumable aiming arrow.

const FONT := preload("res://art/fonts/komika_title.ttf")
const INK := Color(0.04, 0.03, 0.05)
const CREDIT := Color(1.0, 0.78, 0.18)

var links: Array = [] # {from, to, text, strong}: standing Credit lines
var aim_from := Vector2.INF
var _shots: Array = []
var _streams: Array = []
var _texts: Array = []
var _bits: Array = []
var _clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func clear() -> void:
	links = []
	aim_from = Vector2.INF
	_shots = []
	_streams = []
	_texts = []
	_bits = []
	queue_redraw()


## A ball of work arcing to its target; landed is called when it arrives.
func shoot(from: Vector2, to: Vector2, color: Color, radius: float, duration: float, landed: Callable) -> void:
	var bend := (from + to) / 2.0 + Vector2(randf_range(-160, 160), randf_range(-110, -20))
	_shots.append({"a": from, "b": bend, "c": to, "color": color, "r": radius, "t": 0.0,
			"d": maxf(duration, 0.05), "landed": landed})


## Something passing from one card to another, with a label riding it.
func stream(from: Vector2, to: Vector2, color: Color, text: String, duration: float, coins := false) -> void:
	_streams.append({"a": from, "c": to, "color": color, "text": text, "t": 0.0, "d": maxf(duration, 0.1),
			"coins": coins})


func say(text: String, at: Vector2, color: Color, font_size: int, duration := 0.8) -> void:
	_texts.append({"text": text, "at": at, "color": color, "size": font_size, "t": 0.0, "d": duration,
			"vx": randf_range(-20, 20)})


func burst(at: Vector2, color: Color, count: int, force := 320.0, square := true) -> void:
	for i in count:
		if _bits.size() > 400:
			return
		var way := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.0) * force
		_bits.append({"p": at, "v": way + Vector2(0, -force * 0.35), "color": color, "s": randf_range(5, 13),
				"a": randf() * TAU, "spin": randf_range(-9, 9), "t": 0.0, "d": randf_range(0.45, 0.9),
				"square": square})


func _process(delta: float) -> void:
	_clock += delta
	var landed: Array = []
	for shot: Dictionary in _shots:
		shot.t += delta / shot.d
		if shot.t >= 1.0:
			landed.append(shot)
	_shots = _shots.filter(func(s: Dictionary) -> bool: return s.t < 1.0)
	for shot: Dictionary in landed:
		if shot.landed.is_valid():
			shot.landed.call()
	for list: Array in [_streams, _texts, _bits]:
		for item: Dictionary in list:
			item.t += delta / item.d
	_streams = _streams.filter(func(s: Dictionary) -> bool: return s.t < 1.0)
	_texts = _texts.filter(func(s: Dictionary) -> bool: return s.t < 1.0)
	_bits = _bits.filter(func(s: Dictionary) -> bool: return s.t < 1.0)
	for bit: Dictionary in _bits:
		bit.v.y += 900.0 * delta
		bit.p += bit.v * delta
		bit.a += bit.spin * delta
	queue_redraw()


func _curve(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


func _arch(a: Vector2, c: Vector2) -> Vector2:
	return (a + c) / 2.0 + Vector2(0, -60.0 - absf(c.x - a.x) * 0.14)


func _text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	at.x -= FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2.0
	draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(font_size * 0.28), Color(INK, color.a))
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _head(tip: Vector2, way: Vector2, color: Color, length: float) -> void:
	way = way.normalized()
	var side := way.orthogonal() * length * 0.6
	draw_colored_polygon(PackedVector2Array([tip, tip - way * length + side, tip - way * length - side]), color)


func _draw() -> void:
	for link: Dictionary in links:
		var a: Vector2 = link.from
		var c: Vector2 = link.to
		var b := _arch(a, c)
		var alpha := 1.0 if link.strong else 0.8
		var points := PackedVector2Array()
		for i in 25:
			points.append(_curve(a, b, c, i / 24.0))
		draw_polyline(points, Color(INK, alpha * 0.8), 12.0, true)
		draw_polyline(points, Color(CREDIT, alpha * 0.55), 6.0, true)
		# Coins walk from the worker to whoever takes the credit.
		for i in 5:
			var at := _curve(a, b, c, fposmod(_clock * 0.45 + i / 5.0, 1.0))
			draw_circle(at, 8, Color(INK, alpha))
			draw_circle(at, 5, Color(CREDIT.lightened(0.3), alpha))
		_head(c, c - b, Color(CREDIT, alpha), 24)
		_text(link.text, _curve(a, b, c, 0.5) + Vector2(0, -8), 24, Color(CREDIT, alpha))
	for s: Dictionary in _streams:
		var a: Vector2 = s.a
		var c: Vector2 = s.c
		var b := _arch(a, c)
		var head := minf(s.t * 1.8, 1.0)
		var fade := 1.0 - clampf((s.t - 0.65) / 0.35, 0.0, 1.0)
		var points := PackedVector2Array()
		for i in 21:
			points.append(_curve(a, b, c, head * i / 20.0))
		draw_polyline(points, Color(INK, fade * 0.7), 15.0, true)
		draw_polyline(points, Color(s.color, fade), 8.0, true)
		if s.coins:
			for i in 6:
				var at := _curve(a, b, c, clampf(head - i * 0.09, 0.0, 1.0))
				draw_circle(at, 11, Color(INK, fade))
				draw_circle(at, 7, Color(1.0, 0.93, 0.55, fade))
		draw_circle(points[-1], 12, Color(1, 1, 1, fade))
		if s.text != "":
			_text(s.text, _curve(a, b, c, 0.5) + Vector2(0, -12), 30, Color(s.color.lightened(0.2), fade))
	for shot: Dictionary in _shots:
		var t: float = shot.t * shot.t * 0.6 + shot.t * 0.4
		for i in range(7, -1, -1):
			var at := _curve(shot.a, shot.b, shot.c, maxf(t - i * 0.035, 0.0))
			draw_circle(at, shot.r * (1.0 - i * 0.1), Color(shot.color, 1.0 - i * 0.12))
		draw_circle(_curve(shot.a, shot.b, shot.c, t), shot.r * 0.5, Color.WHITE)
	for bit: Dictionary in _bits:
		var color := Color(bit.color, 1.0 - bit.t * bit.t)
		if bit.square:
			draw_set_transform(bit.p, bit.a, Vector2(1.0, absf(cos(bit.a * 1.7)) * 0.8 + 0.2))
			draw_rect(Rect2(-bit.s / 2.0, -bit.s / 2.0, bit.s, bit.s), color)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_circle(bit.p, bit.s * 0.5, color)
	for t: Dictionary in _texts:
		var rise := 1.0 - pow(1.0 - t.t, 3.0)
		var punch := 1.0 + maxf(0.18 - t.t, 0.0) * 3.0
		var color := Color(t.color, 1.0 - clampf((t.t - 0.65) / 0.35, 0.0, 1.0))
		_text(t.text, t.at + Vector2(t.vx * t.t, -70.0 * rise), int(t.size * punch), color)
	if aim_from != Vector2.INF:
		var to := get_local_mouse_position()
		var b := _arch(aim_from, to)
		for i in 14:
			var at := _curve(aim_from, b, to, fposmod(i / 14.0 + _clock * 0.3, 1.0))
			draw_circle(at, 9, INK)
			draw_circle(at, 6, Color(1.0, 0.45, 0.6))
		_head(to, to - b, Color(1.0, 0.45, 0.6), 34)
