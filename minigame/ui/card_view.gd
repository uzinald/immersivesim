extends Control
## Draws one card at any size: shadow, art, frame, tribe plate, then text. The art is laid out on
## a 500x900 canvas per card; bigger minions stretch the middle of the size 1 frame until they get
## their own. Also shows live fight state (swing line, atk, statuses) when given some.
## Every motion (hover float, lunge, shake, flip) is done in the drawing, so the Control itself
## stays put and the mouse never slides off it.

signal clicked(view: Control)
signal hovered(view: Control, over: bool)

const CardDB := preload("res://minigame/data/card_db.gd")
const CardText := preload("res://minigame/ui/card_text.gd")
const FONT := preload("res://art/fonts/komika_title.ttf")
const FRAME := preload("res://art/cards/frames/commonSize1.png")
const PLATE := preload("res://art/cards/frames/commonSize1Tribe.png")
const PLACEHOLDER := preload("res://art/cards/size1/placeholder.png")
const SHADER := preload("res://minigame/ui/card_fx.gdshader")

# Stand-in tints until Rare, Epic and Legendary have their own frames.
const RARITY_TINT := {"R": Color(0.74, 0.86, 1.0), "E": Color(0.88, 0.74, 1.0), "L": Color(1.0, 0.86, 0.52)}
const RARITY_FILE := {"C": "common", "R": "rare", "E": "epic", "L": "legendary"}
const CANVAS := Vector2(500.0, 900.0)
const EDGE_LEFT := 220 # parts of the frame that keep their shape when it widens
const EDGE_RIGHT := 210
const PIPS := [Rect2(339, 799, 27, 25), Rect2(382, 799, 27, 25), Rect2(425, 799, 27, 25)]
const PIP_ON := Color(0.98, 0.89, 0.37)
# Where each size's frame art puts its name plate and tribe plate.
const NAME_WIDTH := [345.0, 415.0, 595.0]
const TRIBE_X := [120.0, 148.0, 215.0]
const INK := Color(0.04, 0.03, 0.05)
const BUFFED := Color(0.36, 1.0, 0.45)
const NERFED := Color(1.0, 0.42, 0.36)
const CREDIT := Color(1.0, 0.78, 0.18)

var id := ""
var uid := 0
var data: Dictionary
var kind := "minion"
var size_slots := 1
var live := {} # atk, timer, fill, jam, forms, meeting, burned, waiting
var selected := false
var stars := 1 # copies merged into this minion
var item := "" # id of the equipped item
static var _icons := {}
var footer := "" # price or note drawn under the text on policies and consumables
var tags: Array = [] # attachment and round effects, shown as chips
var credit_bonus := 0 # extra attacks Credit will give this card, shown before a fight
var dealt := -1 # damage done this fight; -1 hides the badge
var urgent := false # a Deadline bonus is running
var floats := true # whether hovering lifts the card

var flash := 0.0
var flash_color := Color.WHITE
var glow := 0.0
var glow_color := CREDIT
var flip := 1.0 # 0 is face down, 1 is face up
var _lunge := 0.0
var _lunge_to := Vector2.ZERO
var _shake := 0.0
var _bump := 0.0 # the atk badge swelling when its number changes
var _last_atk := -999999
var _over := false
var _hover := 0.0
var _burn := 0.0
var _clock := 0.0

var _frame_box: StyleBoxTexture
var _art_box: StyleBoxTexture
var _tint := Color.WHITE
var _plate: Texture2D # held here: a texture freed after _draw paints as a solid block
var _art: Texture2D
var _material: ShaderMaterial


func setup(card_id: String, width_per_slot: float, instance_uid := 0) -> void:
	id = card_id
	uid = instance_uid
	if CardDB.cards().has(id):
		data = CardDB.cards()[id]
		kind = "minion"
		size_slots = int(data.size)
	else:
		kind = "policy" if CardDB.policies().has(id) else "consumable"
		data = CardDB.policies()[id] if kind == "policy" else CardDB.consumables()[id]
		size_slots = 1
	size = size_for(width_per_slot)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var path := "res://art/cards/size%d/%s.png" % [size_slots, id]
	_art = load(path) if ResourceLoader.exists(path) else null
	# Dedicated art is used as soon as the file exists: frames/<rarity>Size<n>.png and
	# size<n>/placeholder.png. Otherwise the size 1 art stretches, tinted by rarity.
	var rarity: String = data.get("rarity", "C")
	var own := "res://art/cards/frames/%sSize%d.png" % [RARITY_FILE[rarity], size_slots]
	var common := "res://art/cards/frames/commonSize%d.png" % size_slots
	var drawn := ResourceLoader.exists(own)
	_tint = Color.WHITE if drawn else RARITY_TINT.get(rarity, Color.WHITE)
	_frame_box = _nine(load(own) if drawn else (load(common) if ResourceLoader.exists(common) else FRAME))
	_frame_box.modulate_color = _tint
	var blank := "res://art/cards/size%d/placeholder.png" % size_slots
	_art_box = _nine(load(blank) if ResourceLoader.exists(blank) else PLACEHOLDER)
	_art_box.modulate_color = _tint
	var plate := "res://art/cards/frames/commonSize%dTribe.png" % size_slots
	_plate = load(plate) if ResourceLoader.exists(plate) else PLATE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_clock = randf() * 10.0
	queue_redraw()


func size_for(width_per_slot: float) -> Vector2:
	return Vector2(CANVAS.x * size_slots, CANVAS.y) * (width_per_slot / CANVAS.x)


func _nine(texture: Texture2D) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	box.texture_margin_left = EDGE_LEFT
	box.texture_margin_right = EDGE_RIGHT
	return box


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_over = true
		hovered.emit(self, true))
	mouse_exited.connect(func() -> void:
		_over = false
		hovered.emit(self, false))


func _gui_input(event: InputEvent) -> void:
	# On release, so that pressing and moving can still start a drag.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if Rect2(Vector2.ZERO, size).has_point(event.position):
			clicked.emit(self)


# --- animation --------------------------------------------------------------

func lunge(toward: Vector2) -> void:
	_lunge = 1.0
	_lunge_to = (toward - (position + size / 2.0)).normalized()


func shake() -> void:
	_shake = 1.0


func pop(color: Color) -> void:
	flash = 1.0
	flash_color = color


func shine(color: Color) -> void:
	glow = 1.0
	glow_color = color


func _process(delta: float) -> void:
	_clock += delta
	var want := 1.0 if _over and floats else 0.0
	_hover = lerpf(_hover, want, minf(delta * 12.0, 1.0))
	if _hover < 0.004 and want == 0.0:
		_hover = 0.0
	flash = maxf(flash - delta * 3.5, 0.0)
	glow = maxf(glow - delta * 1.6, 0.0)
	_lunge = maxf(_lunge - delta * 4.5, 0.0)
	_shake = maxf(_shake - delta * 3.0, 0.0)
	_bump = maxf(_bump - delta * 3.0, 0.0)
	_burn = move_toward(_burn, 1.0 if live.get("burned", false) else 0.0, delta * 1.5)
	var atk: int = int(live.get("atk", data.get("atk", 0)))
	if atk != _last_atk:
		if _last_atk != -999999 and atk > _last_atk:
			_bump = 1.0
		_last_atk = atk
	z_index = 3 if _hover > 0.05 or _lunge > 0.0 else 0
	if _hover > 0.0 or _burn > 0.0:
		if _material == null:
			_material = ShaderMaterial.new()
			_material.shader = SHADER
			_material.set_shader_parameter("seed", randf() * 100.0)
		material = _material
		_material.set_shader_parameter("sheen", _hover)
		_material.set_shader_parameter("burn", _burn)
		_material.set_shader_parameter("card_size", size)
	else:
		material = null
	queue_redraw()


## The drawing transform: canvas units to this control, with all current motion applied.
func _pose(lift := Vector2.ZERO) -> Transform2D:
	var offset := Vector2.ZERO
	var angle := 0.0
	var zoom := 1.0
	if _hover > 0.0:
		offset += Vector2(sin(_clock * 1.1) * 2.5, -14.0 + sin(_clock * 2.0) * 4.0) * _hover
		var tilt := clampf((get_local_mouse_position().x - size.x / 2.0) / maxf(size.x, 1.0), -0.5, 0.5)
		angle += (sin(_clock * 1.4) * 0.018 + tilt * 0.06) * _hover
		zoom += 0.06 * _hover
	offset += _lunge_to * sin(_lunge * PI) * 46.0
	zoom += sin(_lunge * PI) * 0.05
	if _shake > 0.0:
		offset.x += sin(_clock * 70.0) * 9.0 * _shake
	var s := size.y / CANVAS.y
	var turn := maxf(absf(cos((1.0 - flip) * PI)), 0.04)
	var centre := Vector2(CANVAS.x * size_slots, CANVAS.y) / 2.0
	return Transform2D(angle, Vector2(s * zoom * turn, s * zoom), 0.0, size / 2.0 + offset + lift) \
			* Transform2D(0.0, -centre)


# --- drawing ----------------------------------------------------------------

func _draw() -> void:
	var width := CANVAS.x * size_slots
	var full := Rect2(0, 0, width, CANVAS.y)
	# The shadow stays low while the card lifts.
	draw_set_transform_matrix(_pose(Vector2(5, 8 + 20 * _hover)))
	_round(Rect2(24, 24, width - 48, CANVAS.y - 48), Color(0, 0, 0, 0.34 - 0.08 * _hover), 40)
	draw_set_transform_matrix(_pose())
	if glow > 0.0 or urgent:
		var color := glow_color if glow > 0.0 else Color(1.0, 0.3, 0.2)
		var strength := glow if glow > 0.0 else 0.55 + 0.35 * sin(_clock * 7.0)
		for ring in 4:
			_round(Rect2(10 - ring * 12, 10 - ring * 12, width - 20 + ring * 24, CANVAS.y - 20 + ring * 24),
					Color(color, strength * (0.55 - ring * 0.12)), 50 + ring * 10, 14)
	if flip < 0.5:
		_draw_back(width)
		return
	if _art != null:
		draw_texture_rect(_art, full, false)
	else:
		draw_style_box(_art_box, full)
	if kind == "minion":
		_draw_minion(width)
	else:
		_draw_other()
	if selected:
		_round(Rect2(16, 16, width - 32, CANVAS.y - 32), Color(1.0, 0.85, 0.2, 0.75 + 0.25 * sin(_clock * 6.0)), 40, 20)
	if flash > 0.0:
		_round(Rect2(30, 30, width - 60, CANVAS.y - 60), Color(flash_color, flash * 0.45), 34)


# One box per shape, recoloured for each draw; cards redraw every frame.
static var _boxes := {}


func _round(rect: Rect2, color: Color, radius: int, border := 0) -> void:
	var key := Vector2i(radius, border)
	if not _boxes.has(key):
		var made := StyleBoxFlat.new()
		made.set_corner_radius_all(radius)
		if border > 0:
			made.draw_center = false
			made.set_border_width_all(border)
		_boxes[key] = made
	var box: StyleBoxFlat = _boxes[key]
	box.bg_color = color
	box.border_color = color
	draw_style_box(box, rect)


func _draw_back(width: float) -> void:
	_round(Rect2(24, 24, width - 48, CANVAS.y - 48), Color(0.20, 0.34, 0.42), 44)
	_round(Rect2(56, 56, width - 112, CANVAS.y - 112), Color(0.98, 0.88, 0.78), 34, 14)
	for i in 9:
		draw_line(Vector2(80, 130 + i * 80), Vector2(width - 80, 90 + i * 80), Color(0.98, 0.88, 0.78, 0.22), 14)
	draw_circle(Vector2(width / 2.0, 450), 110, Color(0.98, 0.88, 0.78))
	_white_text("9-5", Vector2(width / 2.0, 485), 100, true)


func _draw_minion(width: float) -> void:
	draw_style_box(_frame_box, Rect2(0, 0, width, CANVAS.y))
	var extra := width - CANVAS.x
	_fit_text(data.name, Rect2(70, 44, NAME_WIDTH[size_slots - 1], 108), 88, INK)
	if data.tribe != "":
		draw_texture(_plate, Vector2.ZERO, _tint)
		_fit_text(data.tribe, Rect2(TRIBE_X[size_slots - 1], 160, 210, 48), 46, INK, HORIZONTAL_ALIGNMENT_CENTER)
	CardText.draw(self, data.text, Rect2(60, 634, 376 + extra, 124), 46, INK)
	# Each frame has its pips painted in; only a stretched stand-in frame needs them drawn.
	for i in (size_slots if _frame_box.texture.get_width() < width else 0):
		draw_rect(Rect2(PIPS[i].position + Vector2(extra, 0), PIPS[i].size), PIP_ON)

	var atk := int(live.get("atk", data.atk))
	var atk_color := BUFFED if atk > int(data.atk) else (NERFED if atk < int(data.atk) else Color.WHITE)
	_white_text(str(atk), Vector2(104, 832 + 8 * _bump), int(84 + 46 * _bump), true, atk_color)

	var timer: float = live.get("timer", data.timer)
	var timer_color := BUFFED if timer < data.timer - 0.001 else (NERFED if timer > data.timer + 0.001 else Color.WHITE)
	var seconds := String.num(timer, 2).trim_suffix(".0")
	# Long times shrink so they stop short of the size squares on a single-slot card.
	var digits := 82
	var room := 70.0 + extra
	var wide := FONT.get_string_size(seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, digits).x
	if wide > room:
		digits = int(digits * room / wide)
	_white_text(seconds, Vector2(242, 832), digits, false, timer_color)
	var x := 242.0 + FONT.get_string_size(seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, digits).x
	_white_text("s", Vector2(x, 832), 46, false, timer_color)
	_draw_live(width)
	_draw_chips(width)
	_draw_marks(width)


static func _icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://art/ui/%s.png" % name)
	return _icons[name]


## Star rank along the foot of the art, and a clip when something is equipped.
func _draw_marks(width: float) -> void:
	var star := 70.0
	var left := width / 2.0 - stars * star / 2.0
	for i in stars:
		draw_texture_rect(_icon("star"), Rect2(left + i * star, 448, star, star), false)
	if item != "":
		draw_texture_rect(_icon("equip"), Rect2(width - 138, 320, 112, 112), false)


func _draw_live(width: float) -> void:
	if live.has("fill") and dealt >= 0 and not live.get("burned", false):
		# The swing timer sweeps up the card; it attacks when the line reaches the top.
		var fill: float = live.fill
		var y := lerpf(628.0, 222.0, fill)
		draw_rect(Rect2(40, y, width - 80, 628.0 - y), Color(0.45, 0.95, 0.6, 0.16))
		draw_rect(Rect2(36, y - 9, width - 72, 18), INK)
		draw_rect(Rect2(40, y - 5, width - 80, 10), Color(0.55, 1.0, 0.65).lerp(Color.WHITE, pow(fill, 4.0)))
	if live.get("burned", false):
		_white_text("BURNED OUT", Vector2(width / 2.0, 450), 74, true, Color(1.0, 0.6, 0.3))
		return
	var y := 300.0
	var badges: Array = []
	if live.get("waiting", 0.0) > 0.0:
		badges.append(["ONBOARDING %.0fs" % ceilf(live.waiting), Color(0.35, 0.35, 0.4)])
	if live.get("jam", 0) > 0:
		badges.append(["JAM %d" % live.jam, Color(0.85, 0.2, 0.15)])
	if live.get("meeting", 0.0) > 0.0:
		badges.append(["MEETING %.1fs" % live.meeting, Color(0.2, 0.4, 0.85)])
	if live.get("forms", 0) > 0:
		badges.append(["FORMS %d" % live.forms, Color(0.75, 0.55, 0.1)])
	if urgent:
		badges.append(["DEADLINE!", Color(0.85, 0.15, 0.1)])
	for badge: Array in badges:
		_round(Rect2(55, y - 58, width - 110, 76), Color(badge[1], 0.93), 22)
		_white_text(badge[0], Vector2(width / 2.0, y), 58, true)
		y += 88.0


func _draw_chips(width: float) -> void:
	var y := 222.0 if data.tribe != "" else 172.0
	for tag: String in tags:
		var wide := minf(FONT.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x + 36, width - 80)
		_round(Rect2(44, y, wide, 58), Color(0.10, 0.36, 0.24, 0.95), 18)
		draw_string(FONT, Vector2(62, y + 45), tag, HORIZONTAL_ALIGNMENT_LEFT, wide - 30, 46, Color(0.75, 1.0, 0.8))
		y += 66.0
	if credit_bonus > 0:
		var text := "CREDIT x%d" % credit_bonus
		_round(Rect2(width / 2.0 - 170, 530, 340, 88), Color(0.12, 0.08, 0.02, 0.95), 30)
		_round(Rect2(width / 2.0 - 170, 530, 340, 88), CREDIT, 30, 8)
		_white_text(text, Vector2(width / 2.0, 596), 62, true, CREDIT)
	if dealt > 0:
		var wide := maxf(FONT.get_string_size(str(dealt), HORIZONTAL_ALIGNMENT_LEFT, -1, 70).x + 60, 130.0)
		var at := Rect2(width - wide - 20, 196, wide, 94)
		_round(at, Color(0.55, 0.08, 0.08, 0.95), 40)
		_round(at, Color(1.0, 0.85, 0.7), 40, 7)
		_white_text(str(dealt), Vector2(at.get_center().x, 268), 70, true)


func _draw_other() -> void:
	var paper := Color(0.98, 0.91, 0.82)
	var equip: bool = data.get("use", "") == "equip"
	var body := Color(0.19, 0.40, 0.44) if kind == "policy" \
			else (Color(0.07, 0.46, 0.42) if equip else Color(0.72, 0.34, 0.08))
	_round(Rect2(28, 28, 444, 844), body, 44)
	_round(Rect2(28, 28, 444, 844), INK, 44, 14)
	_round(Rect2(50, 56, 400, 180), paper, 24)
	_wrap_text(data.name, Rect2(66, 70, 368, 156), 70, INK)
	_white_text("POLICY" if kind == "policy" else ("EQUIP" if equip else "ONE USE"), Vector2(250, 312), 64, true)
	_round(Rect2(50, 340, 400, 400), paper, 24)
	CardText.draw(self, data.text, Rect2(68, 362, 364, 360), 60, INK)
	if footer != "":
		_white_text(footer, Vector2(250, 825), 54, true)


## Outlined lettering. at is the baseline, centred or left aligned.
func _white_text(text: String, at: Vector2, font_size: int, centred: bool, color := Color.WHITE) -> void:
	if centred:
		at.x -= FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2.0
	draw_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(font_size * 0.22), INK)
	draw_string(FONT, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## One line, shrunk to fit; very long names wrap instead of getting tiny.
func _fit_text(text: String, box: Rect2, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var fitted := mini(font_size, int(font_size * box.size.x / maxf(width, 1.0)))
	if fitted < font_size * 0.6:
		_wrap_text(text, box, int(font_size * 0.6), color)
		return
	var baseline := box.position.y + box.size.y / 2.0 + fitted * 0.36
	draw_string(FONT, Vector2(box.position.x, baseline), text, align, box.size.x, fitted, color)


func _wrap_text(text: String, box: Rect2, font_size: int, color: Color) -> void:
	var at := font_size
	while at > 16 and FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x, at).y > box.size.y:
		at -= 2
	draw_multiline_string(FONT, box.position + Vector2(0, FONT.get_ascent(at)), text,
			HORIZONTAL_ALIGNMENT_LEFT, box.size.x, at, -1, color)
