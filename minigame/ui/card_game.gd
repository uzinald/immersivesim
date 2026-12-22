extends CanvasLayer
## The card minigame's screen: collection, shop, board, fight playback, payday and results, plus a
## sandbox for trying any card. Game rules live in run/ and sim/; this only shows and drives them.
## Everything is laid out on a 1920x1080 canvas that scales to the window: reserves along the
## bottom, the active board above them, and the shop or the assignment being attacked on top.
##
## Panels and buttons are rebuilt on every change. Cards are not: they live in their own layer and
## are moved to where they belong, so buying, moving and dealing animate.

signal closed

const CardDB := preload("res://minigame/data/card_db.gd")
const RunState := preload("res://minigame/run/run_state.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")
const ChoiceTile := preload("res://minigame/ui/choice_tile.gd")
const CardView := preload("res://minigame/ui/card_view.gd")
const CardText := preload("res://minigame/ui/card_text.gd")
const EnemyView := preload("res://minigame/ui/enemy_view.gd")
const FxLayer := preload("res://minigame/ui/fx_layer.gd")
const Meter := preload("res://minigame/ui/meter.gd")
const Timeline := preload("res://minigame/ui/timeline.gd")
const BACKDROP := preload("res://minigame/ui/backdrop.gdshader")

const DESIGN := Vector2(1920, 1080)
const BOARD_AT := Vector2(256, 506)
const SLOT := Vector2(176, 317)
const RESERVE_AT := Vector2(330, 845)
const RESERVE_SLOT := Vector2(126, 227)
const SHOP_W := 180.0
const SHOP_Y := 112.0
const ENEMY_AT := Vector2(580, 70)
const DECK_AT := Vector2(870, 110)
const PRIMARY := Rect2(1606, 944, 298, 124)
const INTRO := 0.9 # seconds of banner before a fight starts
const TEXT := Color(0.96, 0.93, 0.86)
const GOLD := Color(0.98, 0.86, 0.32)
const CREDIT := Color(1.0, 0.78, 0.18)

var run: RefCounted
var _root: Control
var _origin := Vector2.ZERO
var _screen: Control # rebuilt on every change
var _cards: Control
var _fx: Control
var _top: Control
var _preview: Control
var _backdrop: ShaderMaterial
var _views := {} # key -> card view; "u<uid>" for owned cards, "o..." for shop offers
var _cells: Array = [] # [panel, slot] for drag highlighting
var _selected := 0
var _using := -1 # pocket index being aimed
var _targets: Array = []
var _heir_for := 0 # minion being sold, waiting for who receives its Handover
var _message := ""
var _choices_hidden := false
var _transfer_from := 0
var _modal: Control # temporary choice overlay
var _library_open := false
var _report_open := false # the payday panel of a sandbox fight
var _dealing := false
var _spawn_from := {} # uid -> Rect2 a newly bought card flies out of
var _shown_money := -1
var _shown_stop := -1
var _quake := 0.0

# fight playback
var _result := {}
var _time := 0.0
var _speed := 1.0
var _event := 0
var _log: Array = []
var _hud: Label
var _snack_label: Label
var _log_label: RichTextLabel
var _time_bar: ProgressBar
var _enemy: Control
var _meter: Control
var _dealt := {}
var _playing := false
var _ending := 0.0


func _ready() -> void:
	layer = 10
	var shade := ColorRect.new()
	_backdrop = ShaderMaterial.new()
	_backdrop.shader = BACKDROP
	shade.material = _backdrop
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_root = Control.new()
	_root.size = DESIGN
	_root.theme = _theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_screen = _layer_node()
	_cards = _layer_node()
	_fx = FxLayer.new()
	_fx.size = DESIGN
	_root.add_child(_fx)
	_top = _layer_node()
	get_viewport().size_changed.connect(_fit)
	_fit()
	new_game()


func _layer_node() -> Control:
	var node := Control.new()
	node.size = DESIGN
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)
	return node


func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = CardView.FONT
	theme.default_font_size = 24
	theme.set_stylebox("normal", "Button", _style(Color(0.24, 0.25, 0.36), 12, 4))
	theme.set_stylebox("hover", "Button", _style(Color(0.34, 0.36, 0.52), 12, 4, Color(1.0, 0.86, 0.45)))
	theme.set_stylebox("pressed", "Button", _style(Color(0.17, 0.18, 0.27), 12, 4))
	theme.set_stylebox("disabled", "Button", _style(Color(0.15, 0.14, 0.19, 0.85), 12, 3))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.55, 0.53, 0.56))
	theme.set_stylebox("panel", "PanelContainer", _style(Color(0.08, 0.07, 0.12, 0.97), 14, 3))
	theme.set_font("bold_font", "RichTextLabel", CardText.bold_font())
	theme.set_color("default_color", "RichTextLabel", TEXT)
	return theme


func _style(color: Color, radius: int, border: int, edge := Color(0.04, 0.03, 0.05)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(border)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(10)
	return box


func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	var s := minf(view.x / DESIGN.x, view.y / DESIGN.y)
	_root.scale = Vector2(s, s)
	_origin = (view - DESIGN * s) / 2.0
	_root.position = _origin


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	if event.pressed and event.keycode == KEY_ESCAPE:
		if _choices_hidden and _using < 0 and _heir_for == 0 and _selected == 0 and _transfer_from == 0:
			_toggle_choices()
		elif _library_open:
			_library_open = false
			refresh()
		elif _using >= 0 or _heir_for != 0 or _selected != 0 or _transfer_from != 0:
			_clear_modes()
			refresh()
		else:
			close()
	get_viewport().set_input_as_handled() # keep the stage's shortcuts quiet underneath


func open() -> void:
	visible = true


func close() -> void:
	visible = false
	closed.emit()


func new_game() -> void:
	_fx.clear() # shots in flight must not land on a screen that is going away
	run = RunState.new()
	_clear_modes()
	_playing = false
	_choices_hidden = false
	_report_open = false
	_library_open = false
	_shown_money = -1
	_shown_stop = -1
	_spawn_from = {}
	_clear_cards()
	refresh()


func _clear_modes() -> void:
	_selected = 0
	_using = -1
	_targets = []
	_heir_for = 0
	_transfer_from = 0
	_message = ""


# --- building blocks --------------------------------------------------------

func _label(text: String, at: Vector2, font_size := 24, color := TEXT, width := 0.0,
		align := HORIZONTAL_ALIGNMENT_LEFT, parent: Node = null) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	if width > 0.0:
		label.size.x = width
		label.horizontal_alignment = align
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _screen).add_child(label)
	return label


## Text with bold keywords and coloured numbers.
func _rich(bbcode: String, rect: Rect2, font_size: int, parent: Node = null) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.scroll_active = false
	label.text = bbcode
	label.position = rect.position
	label.size = rect.size
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_font_size_override("bold_font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _screen).add_child(label)
	return label


func _button(text: String, rect: Rect2, action: Callable, enabled := true, tint := Color.TRANSPARENT,
		font_size := 24, parent: Node = null) -> Button:
	var button := Button.new()
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.disabled = not enabled
	button.focus_mode = Control.FOCUS_NONE
	button.clip_text = true
	button.add_theme_font_size_override("font_size", font_size)
	if tint.a > 0.0:
		button.add_theme_stylebox_override("normal", _style(tint, 16, 5))
		button.add_theme_stylebox_override("hover", _style(tint.lightened(0.18), 16, 5, Color.WHITE))
		button.add_theme_stylebox_override("pressed", _style(tint.darkened(0.25), 16, 5))
	button.pressed.connect(action)
	button.pivot_offset = rect.size / 2.0
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			button.create_tween().tween_property(button, "scale", Vector2(1.04, 1.04), 0.08))
	button.mouse_exited.connect(func() -> void:
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0.12))
	(parent if parent != null else _screen).add_child(button)
	return button


func _panel(rect: Rect2, color := Color(0.06, 0.05, 0.10, 0.62), radius := 18, parent: Node = null) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel", _style(color, radius, 0))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else _screen).add_child(panel)
	return panel


func _banner(text: String, sub: String, color: Color) -> void:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = Vector2(-DESIGN.x, 196)
	_top.add_child(holder)
	_panel(Rect2(0, 0, DESIGN.x, 140), Color(color, 0.92), 0, holder)
	for row: Array in [[text, 8, 66], [sub, 92, 28]]:
		var label := Label.new()
		label.text = row[0]
		label.position = Vector2(0, row[1])
		label.size.x = DESIGN.x
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", row[2])
		label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05))
		label.add_theme_constant_override("outline_size", 10)
		holder.add_child(label)
	var tween := holder.create_tween()
	tween.tween_property(holder, "position:x", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.55)
	tween.tween_property(holder, "position:x", DESIGN.x, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(holder.queue_free)


# --- cards on the table -----------------------------------------------------

## Puts the card for key at a place, making it or gliding it there.
## spawn: {from: Rect2, delay: float, flip: bool} for a card that isn't on the table yet.
func _place(key: String, id: String, width: float, at: Vector2, uid := 0, spawn := {}) -> Control:
	var view: Control = _views.get(key)
	if view == null:
		view = CardView.new()
		view.setup(id, width, uid)
		view.position = at
		view.hovered.connect(_on_hover)
		view.clicked.connect(_on_card_clicked)
		_cards.add_child(view)
		_views[key] = view
		view.set_meta("home", Rect2(at, view.size))
		var goal: Vector2 = view.size
		if spawn.has("from"):
			var from: Rect2 = spawn.from
			var delay: float = spawn.get("delay", 0.0)
			view.position = from.position
			view.size = from.size
			var tween := _tween_of(view)
			tween.tween_property(view, "position", at, 0.42).set_delay(delay)
			tween.tween_property(view, "size", goal, 0.42).set_delay(delay)
			if spawn.get("flip", false):
				view.flip = 0.0
				tween.tween_property(view, "flip", 1.0, 0.34).set_delay(delay + 0.1)
			if delay > 0.0:
				view.modulate.a = 0.0
				tween.tween_property(view, "modulate:a", 1.0, 0.05).set_delay(delay)
		else:
			view.modulate.a = 0.0
			_tween_of(view).tween_property(view, "modulate:a", 1.0, 0.2)
	else:
		view.data = RunState.info(view.id)
		_glide(view, at, view.size_for(width))
	view.live = {}
	view.selected = false
	view.tags = []
	view.credit_bonus = 0
	view.dealt = -1
	view.urgent = false
	view.footer = ""
	view.floats = true
	view.self_modulate = Color.WHITE
	return view


func _tween_of(view: Control) -> Tween:
	if view.has_meta("tween"):
		var old: Tween = view.get_meta("tween")
		if old != null and old.is_valid():
			old.kill()
	var tween := view.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	view.set_meta("tween", tween)
	return tween


func _glide(view: Control, at: Vector2, size: Vector2, duration := 0.26) -> void:
	var home: Rect2 = view.get_meta("home")
	if home.is_equal_approx(Rect2(at, size)):
		return
	view.set_meta("home", Rect2(at, size))
	var tween := _tween_of(view)
	tween.tween_property(view, "position", at, duration)
	tween.tween_property(view, "size", size, duration)
	tween.tween_property(view, "flip", 1.0, duration)
	tween.tween_property(view, "modulate:a", 1.0, duration)


## Takes away every card whose key is not wanted, with a little exit.
func _sweep(wanted: Dictionary) -> void:
	for key: String in _views.keys():
		if wanted.has(key):
			continue
		var view: Control = _views[key]
		_views.erase(key)
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tween := _tween_of(view)
		var way := Vector2(0, -90) if key.begins_with("o") else Vector2(0, 70)
		tween.tween_property(view, "position", view.position + way, 0.22)
		tween.tween_property(view, "modulate:a", 0.0, 0.22)
		tween.chain().tween_callback(view.queue_free)


func _clear_cards() -> void:
	for view: Control in _views.values():
		view.queue_free()
		_cards.remove_child(view)
	_views = {}


func _view_of(uid: int) -> Control:
	return _views.get("u%d" % uid)


## Where Credit lines and attacks leave a card.
func _anchor(view: Control) -> Vector2:
	var home: Rect2 = view.get_meta("home")
	return home.position + Vector2(home.size.x / 2.0, home.size.y * 0.58)


func _reset_screen() -> void:
	_screen.queue_free()
	_root.remove_child(_screen)
	_screen = Control.new()
	_screen.size = DESIGN
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_screen)
	_root.move_child(_screen, 0)
	_hide_preview()
	_cells = []
	_fx.links = []
	_fx.aim_from = Vector2.INF


# --- screens ----------------------------------------------------------------

func refresh() -> void:
	_reset_screen()
	_backdrop.set_shader_parameter("alarm", 0.0)
	match run.phase:
		RunState.Phase.START:
			_clear_cards()
			_fx.clear()
			_collection_screen()
		RunState.Phase.STARTER_PICK:
			_clear_cards()
			_fx.clear()
			_table_screen()
		RunState.Phase.RESULT:
			_clear_cards()
			_fx.clear()
			_result_screen()
		_:
			_table_screen()
	_picker()
	_button("Close [Esc]", Rect2(1748, 10, 160, 44), close, true, Color.TRANSPARENT, 20)





func _choose_event(index: int) -> void:
	run.choose_event(index)
	_choices_hidden = false
	_clear_modes()
	refresh()


func _choose_picker_card(_view: Control, index: int) -> void:
	_choose_event(index)


func _on_picker_card_hover(view: Control, over: bool, layer: Control) -> void:
	if over:
		_show_preview(view.id, view, view, layer)
	else:
		_hide_preview()


func _toggle_choices() -> void:
	_clear_modes()
	_choices_hidden = not _choices_hidden
	refresh()


func _picker() -> void:
	if _modal != null:
		_modal.hide()
		_modal.queue_free()
		_modal = null
	var opening: bool = run.phase == RunState.Phase.STARTER_PICK
	if not opening and run.event_choices.is_empty():
		return
	if _choices_hidden:
		_button("Return to choices", PRIMARY, _toggle_choices, true, Color(0.18, 0.48, 0.34), 26)
		return
	_modal = Control.new()
	_modal.size = DESIGN
	_root.add_child(_modal)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.06, 0.98)
	shade.size = DESIGN
	_modal.add_child(shade)
	_button("View cards", Rect2(1524, 12, 208, 50), _toggle_choices, true,
			Color(0.14, 0.28, 0.40), 22, _modal)
	if opening:
		_starter_pick_screen()
		return
	var title: String = run.event_title
	_label(title, Vector2(0, 92), 54, GOLD, DESIGN.x, HORIZONTAL_ALIGNMENT_CENTER, _modal)
	_label("Hour %d   /   %s   /   Quota %d   /   $%d" % [run.round_index + 1, run.cfg.blocks[run.block].name,
			run.quota(), run.money], Vector2(0, 180), 26, TEXT, DESIGN.x, HORIZONTAL_ALIGNMENT_CENTER, _modal)
	if run.block != "normal":
		_label(run.cfg.blocks[run.block].text, Vector2(0, 222), 21, GOLD, DESIGN.x, HORIZONTAL_ALIGNMENT_CENTER, _modal)
	var col := minf(540.0, DESIGN.x / float(run.event_choices.size()))
	var start: float = (DESIGN.x - col * run.event_choices.size()) / 2.0
	for i in run.event_choices.size():
		var option: String = run.event_choices[i]
		var data: Dictionary = run.choice_info(option)
		var id: String = data.card
		var center: float = start + col * (i + 0.5)
		if id == "":
			var tile := ChoiceTile.new()
			tile.setup(data)
			var width := minf(420.0, col - 40.0)
			tile.position = Vector2(center - width / 2.0, 290)
			tile.size = Vector2(width, 520)
			tile.pressed.connect(_choose_event.bind(i))
			_modal.add_child(tile)
			continue
		var kind: String = RunState.kind_of(id)
		var slots: int = int(RunState.info(id).get("size", 1))
		var card := CardView.new()
		card.setup(id, minf(264.0, (col - 48) / slots))
		card.position = Vector2(center, 522) - card.size * 0.5
		card.hovered.connect(_on_picker_card_hover.bind(_modal))
		card.clicked.connect(_choose_picker_card.bind(i))
		_modal.add_child(card)
		var banner := "HIRE"
		var tint := Color(0.16, 0.47, 0.72)
		if data.uid != 0:
			card.data = CardDB.card(run.find(data.uid))
			banner = "PERFORMANCE REVIEW" if option.begins_with("perk") else "YOUR TEAM"
		if kind == "policy":
			banner = "POLICY"
			tint = Color(0.10, 0.55, 0.58)
		elif kind == "consumable":
			var equip: bool = RunState.info(id).use == "equip"
			banner = "EQUIP" if equip else "ONE USE"
			tint = Color(0.14, 0.52, 0.48) if equip else Color(0.78, 0.40, 0.12)
		var head := _panel(Rect2(center - 200, 268, 400, 46), tint, 14, _modal)
		_label(banner, Vector2(0, 8), 20, Color.WHITE, 400, HORIZONTAL_ALIGNMENT_CENTER, head)
		head.visible = data.uid == 0 # your own cards need no label under the title
		var caption: String = data.caption
		var usable: bool = data.uid != 0 or run.remaining(id) > 0
		if not usable:
			caption = "Out of stock"
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			card.modulate.a = 0.45
		_button(caption, Rect2(center - 200, 793, 400, 68), _choose_event.bind(i), usable,
				Color(0.18, 0.45, 0.33), 21, _modal)
	if run.choice_error != "":
		_label(run.choice_error, Vector2(0, 880), 24, GOLD, DESIGN.x, HORIZONTAL_ALIGNMENT_CENTER, _modal)
	if run.event_choices[0].begins_with("door:"):
		var names: Array = run.depts.map(func(d: String) -> String: return run.cfg.departments[d])
		_label("Hiring today:  " + "  ·  ".join(names), Vector2(0, 932), 24, TEXT, DESIGN.x,
				HORIZONTAL_ALIGNMENT_CENTER, _modal)


func _collection_screen() -> void:
	_label("Full collection", Vector2(40, 16), 40, GOLD)
	_panel(Rect2(24, 76, 1872, 876))
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(40, 90)
	scroll.size = Vector2(1840, 850)
	_screen.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	scroll.add_child(grid)
	_button("Start day", Rect2(1620, 960, 280, 90), func() -> void:
		if run.start_day():
			refresh(), true, Color(0.78, 0.36, 0.12), 36)
	var all: Array = CardDB.cards().keys() + CardDB.policies().keys() + CardDB.consumables().keys()
	for id: String in all:
		var data: Dictionary = RunState.info(id)
		var button := Button.new()
		var tag: String = data.rarity if RunState.kind_of(id) == "minion" else RunState.kind_of(id)
		button.text = "%s (%s)" % [data.name, tag]
		button.custom_minimum_size = Vector2(300, 38)
		button.clip_text = true
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 19)
		button.mouse_entered.connect(_show_preview.bind(id, button))
		button.mouse_exited.connect(_hide_preview)
		grid.add_child(button)
	var rank := SpinBox.new()
	rank.prefix = "Rank"
	rank.min_value = 1
	rank.max_value = 10
	rank.value = run.rank
	rank.position = Vector2(900, 972)
	rank.size = Vector2(180, 46)
	rank.value_changed.connect(func(v: float) -> void: run.rank = int(v))
	_screen.add_child(rank)
	_button("Sandbox", Rect2(1240, 960, 340, 90), func() -> void:
		run.start_sandbox()
		refresh())


func _choose_starter_bundle(index: int) -> void:
	if run.choose_starter_bundle(index):
		_dealing = true
		refresh()
		_dealing = false


func _starter_pick_screen() -> void:
	_label("PICK YOUR CREW", Vector2(0, 72), 58, GOLD, DESIGN.x, HORIZONTAL_ALIGNMENT_CENTER, _modal)
	for i in run.starter_bundles.size():
		var at := Vector2(54 + i * 620, 218)
		_panel(Rect2(at, Vector2(570, 688)), Color(0.07, 0.09, 0.16, 0.92), 24, _modal)
		var bundle: Array = run.starter_bundles[i]
		var total_slots := 0
		for id: String in bundle:
			total_slots += int(CardDB.cards()[id].size)
		var per_slot := minf(112.0, 510.0 / maxf(float(total_slots) + maxf(float(bundle.size() - 1), 0.0) * 0.12, 1.0))
		var gap := 10.0
		var row_width := per_slot * total_slots + gap * maxf(float(bundle.size() - 1), 0.0)
		var x := at.x + (570.0 - row_width) / 2.0
		for id: String in bundle:
			var card := CardView.new()
			card.setup(id, per_slot)
			card.position = Vector2(x, 290)
			card.floats = true
			card.mouse_filter = Control.MOUSE_FILTER_STOP
			card.hovered.connect(_on_picker_card_hover.bind(_modal))
			_modal.add_child(card)
			x += per_slot * int(CardDB.cards()[id].size) + gap
		_button("HIRE THEM", Rect2(at.x + 55, 810, 460, 72),
				_choose_starter_bundle.bind(i), true, Color(0.18, 0.48, 0.34), 28, _modal)
	_label("Starting item: %s" % CardDB.consumables()[run.pocket[0]].name, Vector2(0, 930), 22,
			Color(1, 1, 1, 0.68), DESIGN.x, HORIZONTAL_ALIGNMENT_CENTER, _modal)


func _result_screen() -> void:
	_panel(Rect2(360, 90, 1200, 900), Color(0.06, 0.05, 0.10, 0.85), 30)
	_label("Day complete", Vector2(360, 120), 60, TEXT, 1200, HORIZONTAL_ALIGNMENT_CENTER)
	var rating: String = run.rating()
	var grade := _label(rating, Vector2(1150, 250), 280, GOLD if rating in ["S", "A"] else TEXT)
	grade.pivot_offset = Vector2(90, 180)
	grade.scale = Vector2(3, 3)
	grade.modulate.a = 0.0
	var tween := grade.create_tween().set_parallel()
	tween.tween_property(grade, "scale", Vector2.ONE, 0.35).set_delay(1.1).set_trans(Tween.TRANS_BACK)
	tween.tween_property(grade, "modulate:a", 1.0, 0.2).set_delay(1.1)
	for i in run.scores.size():
		var y: float = 223.0 + i * 64
		var share: float = float(run.scores[i]) / run.quota(i)
		_label(CardDB.enemies()[i].name, Vector2(420, y), 24)
		_panel(Rect2(420, y + 34, 620, 26), Color(0, 0, 0, 0.6), 8)
		var bar := _panel(Rect2(420, y + 34, 1, 26),
				Color(0.25, 0.66, 0.36) if share >= 1.0 else Color(0.78, 0.24, 0.22), 8)
		bar.create_tween().tween_property(bar, "size:x", 620.0 * clampf(share / 2.0, 0.02, 1.0), 0.5) \
				.set_delay(i * 0.15).set_trans(Tween.TRANS_CUBIC)
		_label("%d / %d" % [run.scores[i], run.quota(i)], Vector2(760, y), 24, TEXT, 280, HORIZONTAL_ALIGNMENT_RIGHT)
	_label("Day score  %d / %d" % [run.day_score(), run.total_quota()], Vector2(420, 750), 40)
	_button("New day", Rect2(810, 860, 300, 90), new_game, true, Color(0.78, 0.36, 0.12), 34)


# --- the table --------------------------------------------------------------

func _table_screen() -> void:
	var shop: bool = run.phase == RunState.Phase.SHOP
	var report: bool = run.phase == RunState.Phase.REVIEW or _report_open
	var planning := not report
	var wanted := {}
	_top_bar()
	_side_columns(planning)
	_table_cells(planning)
	var preview: Dictionary = FightSim.new().preview({"board": run.board, "reserves": run.reserves,
			"policies": run.policies, "globals": run.globals})
	_owned_cards(wanted, preview)
	if not run.event_choices.is_empty() or run.phase == RunState.Phase.STARTER_PICK:
		_label("Your cards", Vector2(100, 145), 38, GOLD, 1720, HORIZONTAL_ALIGNMENT_CENTER)
	elif shop:
		_shop_stage(wanted)
	elif report:
		_report_stage()
	else:
		_prep_stage()
	_bottom_corners(shop, report)
	_sweep(wanted)
	if planning:
		_credit_lines(preview.links)

	var hint := _message
	if _transfer_from != 0:
		hint = "Who takes over?  (Esc to cancel)"
	elif _using >= 0:
		hint = "Use %s on...  (Esc to cancel)" % CardDB.consumables()[run.pocket[_using]].name
		_fx.aim_from = Vector2(1790, 512 + _using * 104 + 48)
	elif _heir_for != 0:
		hint = "Who gets +%d %s?  (Esc to cancel)" % [run.handover_amount(_heir_for),
				run.handover_unit(_heir_for)]
	if hint != "":
		_label(hint, Vector2(260, 478), 24, GOLD, 1400, HORIZONTAL_ALIGNMENT_CENTER)
	if run.transfer_ready and not report and hint.is_empty():
		_label("Transfer ready", Vector2(260, 478), 20, GOLD, 1400, HORIZONTAL_ALIGNMENT_CENTER)
	if _library_open:
		_library()


func _top_bar() -> void:
	_panel(Rect2(0, 0, DESIGN.x, 64), Color(0.05, 0.04, 0.09, 0.85), 0)
	if run.sandbox:
		_label("SANDBOX", Vector2(24, 8), 36)
		_button("Leave sandbox", Rect2(1540, 10, 196, 44), new_game, true, Color.TRANSPARENT, 20)
		return
	_label("Hour %d / %d" % [run.round_index + 1, run.cfg.quotas.size()], Vector2(24, 8), 34)
	var timeline := Timeline.new()
	timeline.configure(run)
	timeline.position = Vector2(300, 4)
	_screen.add_child(timeline)
	var money := _label("$%d" % run.money, Vector2(1160, 6), 40, GOLD)
	if _shown_money >= 0 and run.money != _shown_money:
		var change: int = run.money - _shown_money
		_fx.say("%s$%d" % ["+" if change > 0 else "-", absi(change)], Vector2(1200, 148),
				Color(0.5, 1.0, 0.55) if change > 0 else Color(1.0, 0.55, 0.45), 34, 1.0)
		money.pivot_offset = Vector2(30, 28)
		money.scale = Vector2(1.5, 1.5)
		money.create_tween().tween_property(money, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	_shown_money = run.money
	_label("Day score %d / %d" % [run.day_score(), run.total_quota()], Vector2(1510, 17), 21)

	_label(run.next_rating(), Vector2(1248, 17), 22, TEXT, 254, HORIZONTAL_ALIGNMENT_CENTER)


func _side_columns(planning: bool) -> void:
	_label("POLICIES", Vector2(16, 478), 24, Color(0.6, 0.9, 0.88))
	for i in run.policy_slots():
		var step := 160 if run.policy_slots() < 3 else 122
		var at := Rect2(16, 512 + i * step, 228, step - 10)
		if i >= run.policies.size():
			_panel(at, Color(1, 1, 1, 0.05), 14)
			_label("(empty)", at.position + Vector2(0, 58), 22, Color(1, 1, 1, 0.35), 228, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var id: String = run.policies[i]
		var data: Dictionary = CardDB.policies()[id]
		var tile := _panel(at, Color(0.13, 0.30, 0.33, 0.96), 14)
		tile.mouse_filter = Control.MOUSE_FILTER_STOP
		tile.mouse_entered.connect(_show_preview.bind(id, tile))
		tile.mouse_exited.connect(_hide_preview)
		_rich("[b]%s[/b]\n%s" % [data.name, CardText.bbcode(data.text)], Rect2(at.position + Vector2(10, 6), Vector2(208, step - 52)), 17 if step > 130 else 14)
		if planning:
			var sell := _button("Sell" if run.sandbox else ("Return" if id == run.borrowed else "Sell $%d" % run.sell_price(id)),
					Rect2(at.position + Vector2(120, step - 46), Vector2(100, 30)), func() -> void:
				run.sell_policy(id)
				refresh(), true, Color.TRANSPARENT, 17)
			sell.mouse_entered.connect(_hide_preview)

	_label("DESK DRAWER", Vector2(1676, 478), 24, Color(1.0, 0.7, 0.85))
	for i in int(run.cfg.pocket_slots):
		var at := Rect2(1676, 512 + i * 104, 228, 96)
		if i >= run.pocket.size():
			_panel(at, Color(1, 1, 1, 0.05), 14)
			_label("(empty)", at.position + Vector2(0, 32), 22, Color(1, 1, 1, 0.35), 228, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var id: String = run.pocket[i]
		var data: Dictionary = CardDB.consumables()[id]
		var tile := _button("", at, _aim.bind(i), planning,
				Color(0.62, 0.42, 0.12) if _using == i else Color(0.36, 0.20, 0.32))
		tile.mouse_entered.connect(_show_preview.bind(id, tile))
		tile.mouse_exited.connect(_hide_preview)
		var equip: bool = data.use == "equip"
		_rich("[b]%s[/b]  [color=#%s]%s[/color]\n%s" % [data.name, "6ff0d8" if equip else "ffb060",
				"EQUIP" if equip else "ONE USE", CardText.bbcode(data.text)], Rect2(10, 4, 208, 90), 14, tile)
		if planning and _choices_hidden and run.phase != RunState.Phase.STARTER_PICK:
			_button("Discard", Rect2(at.end.x - 78, at.end.y - 30, 78, 30), func() -> void:
				run.discard(i)
				_clear_modes()
				refresh(), true, Color(0.58, 0.16, 0.19), 15)


func _table_cells(planning: bool) -> void:
	_panel(Rect2(BOARD_AT - Vector2(8, 6), Vector2(SLOT.x * 8 + 16, SLOT.y + 12)))
	_panel(Rect2(RESERVE_AT - Vector2(8, 6), Vector2(RESERVE_SLOT.x * 10 + 16, RESERVE_SLOT.y + 12)),
			Color(0.02, 0.02, 0.05, 0.7))
	for slot in int(run.cfg.board_slots):
		var open: bool = slot < run.desks()
		var cell := _panel(Rect2(BOARD_AT + Vector2(slot * SLOT.x + 4, 2), SLOT - Vector2(8, 4)),
				Color(1, 1, 1, 0.07) if open else Color(0, 0, 0, 0.45), 14)
		if not open:
			var hour: int = run.cfg.desks_by_hour.find_custom(func(n: float) -> bool: return n > slot) + 1
			_label("Opens\nhour %d" % hour, Vector2(0, SLOT.y / 2.0 - 34), 22, Color(1, 1, 1, 0.35), SLOT.x - 8,
					HORIZONTAL_ALIGNMENT_CENTER, cell)
		elif planning:
			cell.mouse_filter = Control.MOUSE_FILTER_STOP
			cell.gui_input.connect(_on_cell_input.bind(slot))
			cell.set_drag_forwarding(Callable(), _can_drop, _drop_board.bind(slot))
			_cells.append(cell)
	for slot in int(run.cfg.reserve_slots):
		var cell := _panel(Rect2(RESERVE_AT + Vector2(slot * RESERVE_SLOT.x + 3, 2), RESERVE_SLOT - Vector2(6, 4)),
				Color(1, 1, 1, 0.05), 10)
		if planning:
			cell.mouse_filter = Control.MOUSE_FILTER_STOP
			cell.gui_input.connect(_on_cell_input.bind(-1))
			cell.set_drag_forwarding(Callable(), _can_drop, _drop_reserves)
			_cells.append(cell)


func _owned_cards(wanted: Dictionary, preview: Dictionary) -> void:
	var list: Array = []
	var drawn := {}
	for slot in run.board.size():
		var inst: Variant = run.board[slot]
		if inst != null and not drawn.has(inst.uid):
			drawn[inst.uid] = true
			list.append([inst, BOARD_AT + Vector2(slot * SLOT.x, 0), SLOT.x])
	var x := 0
	for inst: Dictionary in run.reserves:
		list.append([inst, RESERVE_AT + Vector2(x * RESERVE_SLOT.x, 0), RESERVE_SLOT.x])
		x += RunState.size_of(inst)

	var dealt := 0
	for entry: Array in list:
		var inst: Dictionary = entry[0]
		var key := "u%d" % inst.uid
		var spawn := {}
		if not _views.has(key):
			if _spawn_from.has(inst.uid):
				spawn = {"from": _spawn_from[inst.uid]}
			elif _dealing:
				spawn = {"from": Rect2(DECK_AT, Vector2(SHOP_W, SHOP_W * 1.8)), "delay": 0.3 + dealt * 0.32, "flip": true}
				dealt += 1
		var view := _place(key, inst.id, entry[2], entry[1], inst.uid, spawn)
		wanted[key] = true
		var data: Dictionary = CardDB.card(inst)
		view.data = data
		view.stars = inst.level
		view.item = inst.attachment
		if inst.pip:
			view.tags.append("On a PIP")
		var numbers := {"atk": int(data.atk) + int(inst.day_atk), "timer": float(data.timer)}
		if preview.has("units") and preview.units.has(inst.uid):
			numbers = {"atk": preview.units[inst.uid].atk, "timer": preview.units[inst.uid].timer}
		view.live = numbers
		view.selected = inst.uid == _selected or inst.uid in _targets
		view.set_drag_forwarding(_drag_from.bind(view), _can_drop, _drop_on_card.bind(view))
		for mod: String in inst.mods:
			view.tags.append({"sticky": "Sticky Note", "energy": "Energy Drink", "out": "Out of Office", "echo": "Meeting Agenda"}[mod])
		if inst.promoted:
			view.tags.append("Promoted")
		for dept: String in inst.extra_depts:
			view.tags.append(run.cfg.departments[dept])
	_spawn_from = {}
	if _dealing:
		_deck_prop(dealt)


## Departments on the desks, most staffed first, with the desk counts that unlock each bonus.
func _department_list() -> void:
	var counts: Dictionary = run.dept_counts()
	var order: Array = counts.keys()
	order.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	var row := minf(26.0, 224.0 / maxf(order.size(), 1.0))
	for i in order.size():
		var dept: String = order[i]
		var have: int = counts[dept]
		var active: bool = CardDB.tier(dept, have) > 0
		var line := _panel(Rect2(1668, 242 + i * row, 240, row - 2),
				Color(ChoiceTile.DEPT_COLORS[dept], 0.9 if active else 0.25), 6)
		var font := 16 if row > 23 else 14
		_label("%s %d" % [run.cfg.departments[dept], have], Vector2(8, 0), font,
				Color.WHITE if active else Color(1, 1, 1, 0.7), 140, HORIZONTAL_ALIGNMENT_LEFT, line)
		var tiers: Array = run.cfg.bonuses[dept]
		for t in tiers.size():
			_label(str(int(tiers[t][0])), Vector2(166 + t * 24, 0), font,
					GOLD if have >= int(tiers[t][0]) else Color(1, 1, 1, 0.35), 22, HORIZONTAL_ALIGNMENT_CENTER, line)
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		line.tooltip_text = "\n".join(tiers.map(func(b: Array) -> String: return "%d:  %s" % [b[0], b[1]]))


## A department's bonuses for the hover panel; the ones in effect are lit.
func _department_text(dept: String, have: int) -> String:
	var out := "[b][color=#%s]%s[/color][/b]  %d" % [ChoiceTile.DEPT_COLORS[dept].lightened(0.35).to_html(false),
			run.cfg.departments[dept], have]
	for bonus: Array in run.cfg.bonuses[dept]:
		out += "\n[color=#%s]%d: %s[/color]" % ["ffe27a" if have >= int(bonus[0]) else "8d8a99", bonus[0], bonus[1]]
	return out


## The collection is read-only. Rank affects quotas.
func _deck_prop(count: int) -> void:
	for i in 3:
		var back := CardView.new()
		back.setup("hard_worker", SHOP_W)
		back.flip = 0.0
		back.floats = false
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.position = DECK_AT + Vector2(i * 5, -i * 5)
		_top.add_child(back)
		var tween := back.create_tween()
		tween.tween_interval(0.35 + count * 0.32)
		tween.tween_property(back, "modulate:a", 0.0, 0.25)
		tween.tween_callback(back.queue_free)


func _credit_lines(links: Array) -> void:
	var totals := {}
	for link: Array in links:
		var giver := _view_of(link[0])
		var target := _view_of(link[1])
		if giver == null or target == null:
			continue
		totals[link[1]] = totals.get(link[1], 0) + link[2]
		_fx.links.append({"from": _anchor(giver), "to": _anchor(target), "text": "x%d" % link[2], "strong": true})
	for uid: int in totals:
		_view_of(uid).credit_bonus = totals[uid]


# --- the top of the screen ---------------------------------------------------

func _shop_stage(wanted: Dictionary) -> void:
	_panel(Rect2(60, 74, 995, 404), Color(0.07, 0.16, 0.22, 0.85), 24)
	_panel(Rect2(1070, 74, 575, 404), Color(0.19, 0.09, 0.17, 0.85), 24)
	_label("NEW HIRES", Vector2(86, 80), 30, Color(0.6, 0.85, 1.0))
	_label("OFFICE PERKS", Vector2(1096, 80), 30, Color(1.0, 0.7, 0.85))
	_label(run.shop_name(), Vector2(338, 86), 18, GOLD)
	for side: Array in [["cards", 78.0], ["extras", 1086.0]]:
		var section: String = side[0]
		var cost: int = run.reroll_cost(section)
		_button("Reroll\n$%d" % cost, Rect2(side[1], 196, 132, 140), func() -> void:
			if run.reroll(section):
				refresh(), run.money >= cost, Color(0.16, 0.48, 0.30), 32)

	# Hires share one row: wide cards take more of it, and all shrink together if they must.
	var slots := 0
	var hires := 0
	for offer: Dictionary in run.offers:
		if offer.section == "cards":
			slots += int(RunState.info(offer.id).size)
			hires += 1
	var per_slot := minf(SHOP_W, (806.0 - 18.0 * (hires - 1)) / maxf(slots, 1.0))
	var x := 228.0 + (806.0 - per_slot * slots - 18.0 * (hires - 1)) / 2.0
	var extra_x := 1236.0
	var fresh := 0
	for i in run.offers.size():
		var offer: Dictionary = run.offers[i]
		var section: String = offer.section
		var id: String = offer.id
		var width := per_slot if section == "cards" else SHOP_W
		var wide: float = width * (int(RunState.info(id).size) if section == "cards" else 1)
		var at := Vector2(x if section == "cards" else extra_x, SHOP_Y + (SHOP_W - width) * 0.9)
		if section == "cards":
			x += wide + 18.0
		else:
			extra_x += wide + 18.0
		var button := Rect2(at.x + 4, 440, wide - 8, 34)
		if offer.sold:
			_panel(Rect2(at, Vector2(wide, width * 1.8)), Color(0, 0, 0, 0.35), 16)
			_label("SOLD", at + Vector2(0, width * 0.75), 34, Color(1, 1, 1, 0.4), wide, HORIZONTAL_ALIGNMENT_CENTER)
			_button("Sold", button, func() -> void: pass, false)
			continue
		# Include card identity so rerolls/path changes cannot recycle a stale card face.
		var key := "o%d_%d_%d_%d_%s" % [run.shops_done, run.rerolls[section], i, run.round_index, id]
		var spawn := {}
		if not _views.has(key):
			spawn = {"from": Rect2(at - Vector2(0, 420), Vector2(wide, width * 1.8)), "flip": true,
					"delay": fresh * 0.09 + (1.3 if _dealing else 0.0)}
			fresh += 1
		var view := _place(key, id, width, at, 0, spawn)
		wanted[key] = true
		view.set_meta("offer", i)
		view.set_drag_forwarding(_drag_from.bind(view), Callable(), Callable())
		var cost: int = run.offer_price(offer)
		var can_pin: bool = not run.is_final()
		var pin_width := 47 if can_pin else 0
		if wide < 130 and can_pin:
			button.position.x -= 7
			button.size.x += 14
		_button("Buy $%d" % cost, Rect2(button.position, button.size - Vector2(pin_width, 0)), _buy.bind(i),
				run.money >= cost, Color(0.70, 0.45, 0.08), 14 if wide < 135 else 19)
		if can_pin:
			_button("Held" if run.pinned == id else "Pin", Rect2(button.end.x - 43, 440, 43, 34), func() -> void:
				run.pin(i)
				refresh(), true, Color(0.15, 0.38, 0.55), 13).tooltip_text = "Hold for the next shop"

	# What the next fight is, so the shopping has something to aim at.
	if not run.sandbox:
		var enemy: Dictionary = CardDB.enemies()[run.round_index]
		_panel(Rect2(1660, 74, 244, 400), Color(0.24, 0.08, 0.09, 0.85), 24)
		_label("NEXT UP", Vector2(1660, 84), 30, Color(1.0, 0.65, 0.6), 244, HORIZONTAL_ALIGNMENT_CENTER)
		var mini := EnemyView.new()
		_screen.add_child(mini)
		mini.show_assignment(enemy, run.quota())
		mini.title = ""
		mini.note = ""
		mini.show_bar = false
		mini.scale = Vector2(0.27, 0.27)
		mini.position = Vector2(1782 - 380 * 0.27, 112)
		_label(enemy.name, Vector2(1670, 192), 18, TEXT, 224, HORIZONTAL_ALIGNMENT_CENTER)
		_label("%s  ·  %d" % [run.cfg.blocks[run.block].name, run.quota()], Vector2(1664, 214), 18, GOLD, 236, HORIZONTAL_ALIGNMENT_CENTER)
		_department_list()


func _new_enemy() -> Control:
	var enemy := EnemyView.new()
	_screen.add_child(enemy)
	enemy.position = ENEMY_AT
	enemy.bonus_step = run.cfg.over_quota_step
	enemy.bonus_max = 0 if run.is_final() else run.cfg.over_quota_max
	if run.sandbox:
		enemy.show_assignment({"name": "Practice Paperwork", "note": "It never ends.", "look": "report"}, 0)
	else:
		enemy.show_assignment(CardDB.enemies()[run.round_index], run.quota())
	return enemy


func _prep_stage() -> void:
	_enemy = _new_enemy()
	_panel(Rect2(60, 90, 440, 360))
	if run.sandbox:
		_button("Add cards", Rect2(84, 164, 392, 74), func() -> void:
			_library_open = true
			refresh(), true, Color(0.16, 0.48, 0.30), 32)
		_button("Clear board", Rect2(84, 254, 392, 60), func() -> void:
			run.board.fill(null)
			run.reserves.clear()
			_clear_modes()
			refresh())
		_button("Reset day buffs", Rect2(84, 330, 392, 60), func() -> void:
			for i: Dictionary in run.minions():
				var fresh := CardDB.new_instance(i.id, i.uid)
				fresh.level = i.level
				i.merge(fresh, true)
			run.globals.clear()
			refresh())
	else:
		_label("THE DEADLINE", Vector2(84, 104), 34, Color(1.0, 0.65, 0.6))
		_rich(CardText.bbcode("Deal %d damage in %d seconds." % [run.quota(), run.duration()]),
				Rect2(84, 154, 400, 74), 26)
		var details: String = run.cfg.blocks[run.block].text
		if run.is_final():
			details = CardDB.events()[run.objective].text
		elif run.block == "rival":
			details = "Hit %d for a lunch upgrade." % ceili(run.quota() * 1.6)
		else:
			details += "\n$%d pay, +$1 per %d%% over (up to $%d)" % [run.cfg.round_income,
					int(run.cfg.over_quota_step * 100), run.cfg.over_quota_max]
		_rich("[b]%s[/b]\n%s" % [run.cfg.blocks[run.block].name, details.strip_edges()], Rect2(84, 235, 400, 164), 22)


func _report_stage() -> void:
	_enemy = _new_enemy()
	_enemy.set_damage(_result.total)
	_enemy._ghost = float(_result.total)
	var meter := Meter.new()
	meter.position = Vector2(60, 90)
	meter.size = Vector2(480, 370)
	_screen.add_child(meter)
	for event: Dictionary in _result.events:
		if event.attack:
			_count(meter, event)
	_panel(Rect2(1380, 90, 500, 370), Color(0.06, 0.05, 0.10, 0.85))
	var made: int = _result.total
	if run.sandbox:
		_label("%d damage" % made, Vector2(1380, 210), 60, GOLD, 500, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var goal: int = _result.quota
	var done := made >= goal
	_label("FINISHED!" if done else "MISSED IT", Vector2(1380, 104), 52,
			Color(0.55, 1.0, 0.6) if done else Color(1.0, 0.55, 0.45), 500, HORIZONTAL_ALIGNMENT_CENTER)
	_label("%d damage on %d effort" % [made, goal], Vector2(1380, 178), 26, TEXT, 500, HORIZONTAL_ALIGNMENT_CENTER)
	_label("+%d day points   ·   %s" % [_result.progress, run.next_rating()], Vector2(1380, 216), 23,
			GOLD, 500, HORIZONTAL_ALIGNMENT_CENTER)
	if run.is_final():
		_label("%s  ·  %d damage" % [CardDB.events()[run.objective].title, _result.window],
				Vector2(1380, 288), 23, TEXT, 500, HORIZONTAL_ALIGNMENT_CENTER)
		_label("Deadline bonus  +%d" % _result.bonus, Vector2(1380, 348), 30, GOLD, 500, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var y := 256.0
	for source: String in _result.pay:
		_label(source, Vector2(1420, y), 22)
		_label("+$%d" % _result.pay[source], Vector2(1640, y), 22, TEXT, 200, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 32
	_label("Total   +$%d" % _result.income, Vector2(1416, 408), 28, GOLD)
	if run.rival_won:
		_label("Upgrade earned!", Vector2(1630, 411), 20, GOLD)


func _bottom_corners(shop: bool, report: bool) -> void:
	_panel(Rect2(16, 839, 298, 233), Color(0.06, 0.05, 0.10, 0.75))
	_label("Reserves %d / %d" % [run.reserve_used(), int(run.cfg.reserve_slots)], Vector2(30, 846), 28)
	var inst: Dictionary = run.find(_selected) if _selected != 0 else {}
	if not report:
		var zone := _panel(Rect2(30, 896, 270, 162), Color(0.35, 0.10, 0.10, 0.55), 14)
		zone.mouse_filter = Control.MOUSE_FILTER_STOP
		zone.set_drag_forwarding(Callable(), _can_sell_drop, _drop_sell)
		if inst.is_empty():
			_label("Drag a card\nhere to sell", Vector2(30, 938), 24, Color(1, 0.75, 0.7, 0.8), 270,
					HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_button("Sell" if run.sandbox else "Sell $%d" % run.sell_value(inst.uid), Rect2(44, 903, 242, 46 if run.transfer_ready else 68),
					_sell.bind(inst.uid), true, Color(0.62, 0.18, 0.16), 25 if run.transfer_ready else 32)
			if run.transfer_ready:
				_button("Transfer $%d" % run.base_price(inst.id), Rect2(44, 953, 242, 46), func() -> void:
					_clear_modes()
					_transfer_from = inst.uid
					refresh(), run.minions().size() > 1, Color(0.13, 0.44, 0.35), 23)
			_button("To reserves", Rect2(44, 1004 if run.transfer_ready else 986, 242, 46 if run.transfer_ready else 60), func() -> void:
				if not run.move_to_reserves(inst.uid):
					_message = "No room in reserves."
				_selected = 0
				refresh(), run.board_slot(inst.uid) >= 0)

	var orange := Color(0.78, 0.36, 0.12)
	if not run.event_choices.is_empty() or run.phase == RunState.Phase.STARTER_PICK:
		return
	if report:
		var last: bool = not run.sandbox and run.round_index >= run.cfg.quotas.size() - 1
		_button("BACK TO THE TABLE" if run.sandbox else ("SEE RESULTS" if last else "NEXT HOUR"), PRIMARY, func() -> void:
			_report_open = false
			run.finish_round()
			refresh(), true, orange, 24 if run.sandbox else 36)
	elif shop:
		_button("CLOCK IN\nHour %d" % (run.round_index + 1), PRIMARY, func() -> void:
			run.leave_shop()
			_clear_modes()
			refresh(), true, orange, 36)
	else:
		_button("START WORK", PRIMARY, start_fight, true, orange, 40)


func _library() -> void:
	_panel(Rect2(40, 70, 1840, 420), Color(0.07, 0.06, 0.11, 0.98)).mouse_filter = Control.MOUSE_FILTER_STOP
	_label("Add any card (click):", Vector2(64, 82), 28)
	_button("Done", Rect2(1700, 78, 160, 44), func() -> void:
		_library_open = false
		refresh())
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(60, 134)
	scroll.size = Vector2(1800, 346)
	_screen.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 7
	scroll.add_child(grid)
	for id: String in CardDB.cards().keys() + CardDB.policies().keys() + CardDB.consumables().keys():
		var button := Button.new()
		var kind: String = RunState.kind_of(id)
		button.text = RunState.info(id).name
		button.custom_minimum_size = Vector2(250, 38)
		button.clip_text = true
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 17)
		if kind != "minion":
			button.modulate = Color(0.7, 1.0, 0.95) if kind == "policy" else Color(1.0, 0.8, 0.9)
		button.mouse_entered.connect(_show_preview.bind(id, button))
		button.mouse_exited.connect(_hide_preview)
		button.pressed.connect(_add_free.bind(id, scroll))
		grid.add_child(button)
	scroll.set_deferred("scroll_vertical", int(get_meta("library_scroll", 0)))


func _add_free(id: String, scroll: ScrollContainer) -> void:
	set_meta("library_scroll", scroll.scroll_vertical)
	var added := true
	match RunState.kind_of(id):
		"minion":
			added = run.obtain_minion(id)
		"policy":
			added = run.add_policy(id)
		"consumable":
			added = run.pocket.size() < int(run.cfg.pocket_slots)
			if added:
				run.pocket.append(id)
	_message = "" if added else "No room for %s." % RunState.info(id).name
	refresh()


# --- actions ----------------------------------------------------------------

func _can_act() -> bool:
	return not _playing and not _report_open and (run.event_choices.is_empty() or _choices_hidden) and run.phase in [RunState.Phase.SHOP, RunState.Phase.PREP]


## Buys a shop offer. Returns the new minion's uid, -1 for other goods, 0 if it could not.
func _buy(index: int) -> int:
	if index < 0 or index >= run.offers.size():
		return 0
	var id: String = run.offers[index].id
	var from := Rect2()
	for view: Control in _views.values():
		if view.get_meta("offer", -1) == index and view.id == id:
			from = view.get_meta("home")
	run.last_added = 0
	if not run.buy(index):
		if run.money < run.offer_price(run.offers[index]):
			_message = "Not enough money."
		elif RunState.kind_of(id) == "policy":
			_message = "Sell a policy first."
		else:
			_message = "No room for that."
		refresh.call_deferred()
		return 0
	_message = ""
	var uid := -1
	if run.last_added != 0:
		uid = run.last_added
		_spawn_from[uid] = from
	_fx.burst(from.get_center(), GOLD, 24, 340.0)
	refresh.call_deferred()
	return uid


func _sell(uid: int) -> void:
	if run.handover_amount(uid) > 0 and run.minions().size() > 1:
		_heir_for = uid
	else:
		_puff(uid)
		run.sell(uid)
		_selected = 0
	refresh.call_deferred()


func _puff(uid: int) -> void:
	var view := _view_of(uid)
	if view != null:
		_fx.burst(view.position + view.size / 2.0, GOLD, 30, 380.0)


func _aim(index: int) -> void:
	_heir_for = 0
	_targets = []
	_selected = 0
	if CardDB.consumables()[run.pocket[index]].target == "none":
		if run.use_consumable(index):
			for view: Control in _views.values():
				if view.uid > 0:
					_boost(view)
		_using = -1
	else:
		_using = index if _using != index else -1
	refresh.call_deferred()


func _boost(view: Control) -> void:
	view.shine(Color(1.0, 0.5, 0.75))
	_fx.burst(view.position + view.size / 2.0, Color(1.0, 0.65, 0.85), 14)


func _on_card_clicked(view: Control) -> void:
	if not _can_act() or view.uid == 0:
		return
	_message = ""
	if _transfer_from != 0:
		if run.transfer(_transfer_from, view.uid):
			_boost(view)
			_clear_modes()
		else:
			_message = "They already have something equipped."
			_transfer_from = 0
	elif _heir_for != 0:
		if view.uid != _heir_for:
			_puff(_heir_for)
			run.sell(_heir_for, view.uid)
			_boost(view)
			_clear_modes()
	elif _using >= 0:
		if not view.uid in _targets:
			_targets.append(view.uid)
		var needed := 2 if CardDB.consumables()[run.pocket[_using]].target == "two" else 1
		if _targets.size() == needed:
			var used: Array = _targets.duplicate()
			var ok: bool = run.use_consumable(_using, used)
			_clear_modes()
			_message = "" if ok else "Can't use that on them."
			if ok:
				for uid: int in used:
					if _view_of(uid) != null:
						_boost(_view_of(uid))
	elif _selected == view.uid:
		_selected = 0
	elif _selected != 0 and run.board_slot(view.uid) >= 0:
		run.move_to_board(_selected, run.board_slot(view.uid))
		_selected = 0
	else:
		_selected = view.uid
	refresh.call_deferred()


func _on_cell_input(event: InputEvent, slot: int) -> void:
	if _selected == 0 or not (event is InputEventMouseButton) or event.pressed \
			or event.button_index != MOUSE_BUTTON_LEFT:
		return
	var ok: bool = run.move_to_board(_selected, slot) if slot >= 0 else run.move_to_reserves(_selected)
	_message = "" if ok or slot < 0 else "No room there."
	_selected = 0
	refresh.call_deferred()


func _drag_from(_at: Vector2, view: Control) -> Variant:
	if not _can_act() or _using >= 0 or _heir_for != 0:
		return null
	var ghost := CardView.new()
	ghost.setup(view.id, view.size.x / view.size_slots * _root.scale.x)
	ghost.modulate.a = 0.75
	view.set_drag_preview(ghost)
	_hide_preview()
	if view.uid == 0:
		return {"offer": view.get_meta("offer")}
	return {"uid": view.uid}


func _can_drop(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and (data.has("uid") or data.has("offer"))


func _can_sell_drop(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("uid")


func _drop_sell(_at: Vector2, data: Variant) -> void:
	_sell(data.uid)


## A dragged shop card is bought where it lands. Returns the uid to place, or 0.
func _dropped_uid(data: Variant) -> int:
	if data.has("uid"):
		return data.uid
	return maxi(_buy(data.offer), 0)


func _drop_board(_at: Vector2, data: Variant, slot: int) -> void:
	var uid := _dropped_uid(data)
	if uid > 0:
		run.move_to_board(uid, slot)
	_selected = 0
	refresh.call_deferred()


func _drop_reserves(_at: Vector2, data: Variant) -> void:
	var uid := _dropped_uid(data)
	if uid > 0:
		run.move_to_reserves(uid)
	_selected = 0
	refresh.call_deferred()


func _drop_on_card(at: Vector2, data: Variant, view: Control) -> void:
	var slot: int = run.board_slot(view.uid)
	if slot < 0:
		_drop_reserves(at, data)
	else:
		_drop_board(at, data, slot + int(at.x / (view.size.x / view.size_slots)))


# --- hover preview ----------------------------------------------------------

func _on_hover(view: Control, over: bool) -> void:
	if over:
		_show_preview(view.id, view, view)
	else:
		_hide_preview()


## A big copy of the card beside whatever is hovered, with its keywords explained.
func _show_preview(id: String, beside: Control, source: Control = null, preview_parent: Control = null) -> void:
	_hide_preview()
	if get_viewport().gui_is_dragging():
		return
	var card := CardView.new()
	var slots: int = RunState.info(id).get("size", 1)
	var area: Rect2 = beside.get_meta("home") if beside.has_meta("home") else Rect2(
			(beside.get_global_rect().position - _root.position) / _root.scale, beside.size)
	# Cards on the table get their preview above them, so their neighbours stay readable.
	var above: bool = source != null and source.uid > 0 and area.position.y >= BOARD_AT.y - 1.0
	card.setup(id, minf(240.0 if above else 300.0, 560.0 / slots), source.uid if source != null else 0)
	if source != null:
		# Keep the intrinsic form (including its stars), but don't copy temporary combat buffs.
		card.data = source.data
		card.stars = source.stars
		card.item = source.item
	card.floats = false
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lines: Array = []
	var text: String = card.data.text
	if not run.sandbox and source != null and source.has_meta("offer"):
		lines.append("%d of %d left" % [run.remaining(id), run.cfg.copies_per_card])
	for word: String in CardText.KEYWORDS:
		if text.containsn(word):
			lines.append("[b][color=#85d6ff]%s[/color][/b]: %s" % [word, CardText.KEYWORDS[word]])

	if card.item != "":
		var gear: Dictionary = CardDB.consumables()[card.item]
		lines.append("[b][color=#6ff0d8]%s[/color][/b]: %s" % [gear.name, CardText.bbcode(gear.text)])
	if RunState.kind_of(id) == "minion":
		var owned: Dictionary = run.find(source.uid) if source != null and source.uid > 0 else {}
		var departments: Array = card.data.get("depts", []) if owned.is_empty() else CardDB.depts_of(owned)
		var counts: Dictionary = run.dept_counts()
		for dept: String in departments:
			lines.append(_department_text(dept, int(counts.get(dept, 0))))

	var x: float
	var y: float
	var right: bool
	if above:
		x = clampf(area.get_center().x - card.size.x / 2.0, 10, DESIGN.x - card.size.x - 10)
		y = maxf(area.position.y - card.size.y - 22, 68)
		right = x + card.size.x + 328 < DESIGN.x
	else:
		right = area.end.x + 16 + card.size.x < DESIGN.x
		x = area.end.x + 16 if right else area.position.x - card.size.x - 16
		y = clampf(area.get_center().y - card.size.y / 2.0, 70, DESIGN.y - card.size.y - 10)
	_preview = Control.new()
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.position = Vector2(x, y)
	_preview.add_child(card)
	if not lines.is_empty():
		var panel := PanelContainer.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var help := _rich("\n".join(lines), Rect2(), 19, panel)
		help.fit_content = true
		help.custom_minimum_size.x = 300
		# Tall panels slide up so they stay on screen.
		panel.resized.connect(func() -> void: panel.position.y = minf(20.0, DESIGN.y - y - panel.size.y - 8.0))
		var beyond := x + card.size.x + 8 if right else x - 328
		if beyond < 0.0 or beyond + 320 > DESIGN.x:
			beyond = x - 328 if right else x + card.size.x + 8
		panel.position = Vector2(beyond - x, 20)
		_preview.add_child(panel)
	_preview.z_index = 50
	_preview.modulate.a = 0.0
	(preview_parent if preview_parent != null else _top).add_child(_preview)
	_preview.create_tween().tween_property(_preview, "modulate:a", 1.0, 0.1)


func _hide_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null


# --- fight playback ---------------------------------------------------------

func start_fight() -> void:
	if _playing or not run.event_choices.is_empty() or run.phase != RunState.Phase.PREP:
		return
	_clear_modes()
	var reserve_ids: Array = run.reserves.map(func(i: Dictionary) -> int: return i.uid)
	var seconds: int = run.duration()
	var goal_look: Dictionary = {} if run.sandbox else CardDB.enemies()[run.round_index]
	_reset_screen()
	_enemy = null
	# The enemy and labels are made before the sim settles the round, so they show this round.
	_top_bar()
	_side_columns(false)
	_table_cells(false)
	_enemy = _new_enemy()
	_result = run.fight()
	_time = -INTRO
	_event = 0
	_ending = 0.0
	_log = []
	_dealt = {}
	_playing = true

	for uid: int in _result.units:
		var view := _view_of(uid)
		if view == null:
			continue
		view.selected = false
		view.credit_bonus = 0
		view.dealt = 0
	for uid: int in reserve_ids:
		var view := _view_of(uid)
		if view != null and not (_result.units.has(uid) and _result.units[uid].remote):
			view.self_modulate = Color(0.45, 0.45, 0.55)

	_meter = Meter.new()
	_meter.position = Vector2(60, 76)
	_meter.size = Vector2(480, 396)
	_screen.add_child(_meter)

	_panel(Rect2(1380, 76, 500, 396), Color(0.06, 0.05, 0.10, 0.85))
	_hud = _label("", Vector2(1380, 82), 54, TEXT, 500, HORIZONTAL_ALIGNMENT_CENTER)
	_time_bar = ProgressBar.new()
	_time_bar.position = Vector2(1404, 158)
	_time_bar.size = Vector2(452, 16)
	_time_bar.show_percentage = false
	_time_bar.max_value = _result.frames.size() - 1
	_time_bar.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.6), 6, 0))
	_time_bar.add_theme_stylebox_override("fill", _style(Color(0.95, 0.72, 0.2), 6, 0))
	_screen.add_child(_time_bar)
	_snack_label = _label("", Vector2(1404, 182), 24, Color(1.0, 0.75, 0.45))
	_log_label = _rich("", Rect2(1404, 220, 460, 244), 18)

	_panel(Rect2(16, 839, 298, 233), Color(0.06, 0.05, 0.10, 0.75))
	_label("Work speed", Vector2(30, 846), 28)
	var speeds := [1.0, 2.0, 4.0]
	for i in speeds.size():
		var speed: float = speeds[i]
		_button("%dx" % speed, Rect2(30 + i * 92, 900, 84, 70), func() -> void: _speed = speed, true, Color.TRANSPARENT, 30)
	_button("Skip", Rect2(30, 984, 268, 68), skip_fight)
	_button("Close [Esc]", Rect2(1748, 10, 160, 44), close, true, Color.TRANSPARENT, 20)
	_banner("DUE IN %ds" % seconds,
			goal_look.name if not goal_look.is_empty() else "Practice Paperwork", Color(0.45, 0.10, 0.12))
	_apply_frame(0)


func skip_fight() -> void:
	if _playing:
		_time = (_result.frames.size() - 1) * float(run.cfg.tick)
		_advance(0.0)
		_finish_playback()


func _finish_playback() -> void:
	_playing = false
	_fx.clear()
	_report_open = run.sandbox
	refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	if _quake > 0.0:
		_quake = maxf(_quake - delta * 40.0, 0.0)
		_root.position = _origin + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _quake * _root.scale.x
	var dragging := get_viewport().gui_is_dragging()
	var mouse := _root.get_local_mouse_position()
	for cell: Panel in _cells:
		var hot := dragging and Rect2(cell.position, cell.size).has_point(mouse)
		cell.modulate = Color(3.0, 2.4, 1.2) if hot else (Color(1.5, 1.5, 1.8) if dragging else Color.WHITE)
	if _playing:
		_advance(delta)


func _advance(delta: float) -> void:
	_time += delta * (_speed if _time >= 0.0 else 1.0)
	var last: int = _result.frames.size() - 1
	var index := clampi(int(_time / float(run.cfg.tick) + 0.001), 0, last)
	while _time >= 0.0 and _event < _result.events.size() and _result.events[_event].t <= index:
		_play_event(_result.events[_event], delta > 0.0)
		_event += 1
	_apply_frame(index)
	if index >= last and delta > 0.0:
		_ending += delta
		if _ending > 1.1:
			_finish_playback()


## Adds an attack to the damage meter, split into own atk and Credit.
func _count(meter: Control, event: Dictionary) -> int:
	var credit := 0
	for source: Array in event.sources:
		credit += source[1]
	credit = mini(credit, event.amount)
	meter.add(event.uid, CardDB.cards()[_result.units[event.uid].id].name, event.amount - credit, credit)
	return credit


func _play_event(event: Dictionary, animate: bool) -> void:
	var view := _view_of(event.uid)
	var name: String = CardDB.cards()[_result.units[event.uid].id].name
	var stamp := "[color=#8a88a0]%4.1f[/color] " % (event.t * float(run.cfg.tick))
	if event.attack:
		var credit := _count(_meter, event)
		var own: int = event.amount - credit
		_dealt[event.uid] = _dealt.get(event.uid, 0) + event.amount
		if view != null:
			view.dealt = _dealt[event.uid]
		_note(stamp + "%s [color=#ffc23a]%d[/color]%s" % [name, event.amount,
				" [color=#ffc72e](%d [b]Credit[/b])[/color]" % credit if credit > 0 else ""])
		if not animate or view == null:
			_enemy.set_damage(_enemy.damage + event.amount)
			return
		var heart: Vector2 = _enemy.position + _enemy.HEART
		view.lunge(heart)
		view.pop(CREDIT if credit > 0 else Color.WHITE)
		var color := Color(0.75, 0.75, 0.8) if event.text == "Shreds" else Color(0.40, 0.72, 1.0)
		if own > 0:
			_shoot(view, heart, color, own, "%d" % own, Color.WHITE, Vector2(-34, 0))
		if credit > 0:
			_shoot(view, heart, CREDIT, credit, "%d CREDIT" % credit, CREDIT, Vector2(52, 36))
		if event.amount == 0:
			_fx.say("0", view.position + view.size * Vector2(0.5, 0.3), Color(0.7, 0.7, 0.7), 30)
		return

	if event.has("fx"):
		if animate:
			_play_fx(event)
		return
	var text: String = event.text
	if text == "":
		return
	if text != "Eats":
		_note(stamp + "%s: %s" % [name, CardText.bbcode(text)])
	if not animate or view == null:
		return
	var middle := view.position + view.size * Vector2(0.5, 0.35)
	match text:
		"Jammed!":
			view.shake()
			view.pop(Color(1.0, 0.2, 0.15))
			_fx.burst(middle, Color(1.0, 0.35, 0.2), 12, 260.0)
			_fx.say(text, middle, Color(1.0, 0.45, 0.4), 34)
		"Burned out":
			view.shake()
			_fx.burst(middle, Color(0.35, 0.33, 0.33), 40, 240.0)
			_fx.say("BURNOUT", middle, Color(1.0, 0.6, 0.3), 36)
		"Promoted!":
			view.shine(CREDIT)
			_fx.burst(middle, CREDIT, 36, 420.0)
			_fx.say(text, middle, CREDIT, 40, 1.2)
		"Triple!":
			view.shine(GOLD)
			view.shake()
			_fx.burst(middle, GOLD, 20, 300.0)
			var steps := int(event.get("promote_steps", 3))
			_fx.say("TRIPLE!", middle + Vector2(0, -62), GOLD, 48, 1.1)
			for step in steps:
				var offset := (float(step) - float(steps - 1) / 2.0) * 66.0
				_fx.say("+1 PROMOTE", middle + Vector2(offset, 18), Color(0.72, 1.0, 0.72), 23, 0.95)
		"Eats":
			view.pop(Color(1.0, 0.7, 0.4))
			_fx.burst(middle, Color(0.95, 0.72, 0.42), 14, 220.0, false)
			_fx.say("MUNCH", middle, Color(1.0, 0.75, 0.45), 28)
		"Meeting", "Fixed":
			pass # shown by the line from whoever did it
		_:
				_fx.say(text, middle, Color.WHITE, 30, 1.1)


func _play_fx(event: Dictionary) -> void:
	var from := _view_of(event.uid)
	var to := _view_of(event.to)
	if from == null or to == null:
		return
	var n := int(event.n)
	var looks := {
		"credit": [CREDIT, "CREDIT"],
		"haste": [Color(0.40, 1.0, 0.55), "HASTE %ss" % String.num(event.n, 1).trim_suffix(".0")],
		"meeting": [Color(0.35, 0.55, 1.0), "MEETING %ss" % String.num(event.n, 1).trim_suffix(".0")],
		"forms": [Color(0.95, 0.65, 0.20), "+%d FORMS" % n],
		"fix": [Color(0.35, 0.95, 0.95), "FIXED"],
		"shred": [Color(0.75, 0.75, 0.80), "SHRED %d" % n],
		"absorb": [Color(0.80, 0.50, 1.0), "+%d atk" % n],
		"buff": [Color(0.65, 1.0, 0.35), "+%d atk" % n],
		"snack": [Color(1.0, 0.75, 0.45), "+%d SNACK" % n],
	}
	var look: Array = looks[event.fx]
	to.shine(look[0])
	if from == to:
		_fx.say(look[1], to.position + to.size * Vector2(0.5, 0.3), look[0], 28)
		return
	if event.fx == "credit":
		from.shine(look[0])
	_fx.stream(_anchor(from), _anchor(to), look[0], look[1], 0.75 / sqrt(_speed), event.fx == "credit")


func _shoot(view: Control, heart: Vector2, color: Color, amount: int, text: String, ink: Color, nudge: Vector2) -> void:
	var enemy := _enemy
	var from := view.position + view.size * Vector2(0.5, 0.15)
	var to := heart + Vector2(randf_range(-55, 55), randf_range(-45, 45))
	var big := clampf(sqrt(float(amount)) * 3.0 + 7.0, 9.0, 30.0)
	_fx.shoot(from, to, color, big, 0.34 / sqrt(_speed), func() -> void:
		enemy.hit(amount)
		_fx.say(text, to + nudge, ink, int(30 + big * 1.4), 0.9)
		_fx.burst(to, Color(0.97, 0.94, 0.86), mini(4 + amount / 2, 24), 200.0 + big * 8.0)
		_fx.burst(to, color, 6, 260.0, false)
		if amount >= 10:
			_quake = maxf(_quake, minf(amount * 0.35, 14.0)))


func _note(line: String) -> void:
	_log.append(line)
	if _log.size() > 10:
		_log.pop_front()
	_log_label.text = "\n".join(_log)


func _apply_frame(index: int) -> void:
	var frame: Dictionary = _result.frames[index]
	var slot := 0
	var placed := {}
	for uid: int in frame.order:
		if uid == 0:
			slot += 1
		elif _result.units.has(uid) and not placed.has(uid):
			placed[uid] = true
			var view := _view_of(uid)
			if view != null:
				_glide(view, BOARD_AT + Vector2(slot * SLOT.x, 0), view.size_for(SLOT.x), 0.18)
			slot += _result.units[uid].size
	var tick: float = run.cfg.tick
	var clock := index * tick
	var limit: float = _result.end_tick * tick
	for uid: int in frame.units:
		var view := _view_of(uid)
		if view == null:
			continue
		view.live = frame.units[uid]
		var window := 0.0
		for ability: Dictionary in view.data.abilities:
			if ability.get("kw", "") == "deadline":
				window = ability.window
		view.urgent = window > 0.0 and clock > limit - window and not frame.units[uid].burned
	var left := limit - clock
	_hud.text = "DUE IN %.1fs" % maxf(left, 0.0) if left >= 0.0 else "OVERTIME"
	_hud.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if left <= 8.0 else TEXT)
	_backdrop.set_shader_parameter("alarm", 0.35 if left <= 8.0 and _time > 0.0 else 0.0)
	_snack_label.text = "Snacks: %d" % frame.snacks
	_time_bar.value = index
