extends SceneTree
## Drives the card game screen from the test stage. Needs a rendering device (not --headless).
## Pass a folder after -- to save screenshots.

const CardDB := preload("res://minigame/data/card_db.gd")
const CardView := preload("res://minigame/ui/card_view.gd")

var _failures := 0
var _shots := ""


func _init() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL " + what)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	if _shots != "":
		root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _check_shop_faces(game: CanvasLayer) -> void:
	for i in game.run.offers.size():
		var offer: Dictionary = game.run.offers[i]
		if offer.section != "cards" or offer.sold:
			continue
		var face: Variant = null
		for candidate in game._views.values():
			if candidate.get_meta("offer", -1) == i:
				face = candidate
				break
		_check("visible offer card exists", face != null)
		if face == null:
			continue
		var home: Rect2 = face.get_meta("home")
		_check("visible card ID matches Buy index", face.id == offer.id)
		_check("visible card size matches data", face.size_slots == int(CardDB.cards()[offer.id].size))
		_check("multi-slot hire stays in shop area", home.position.x >= 60.0 and home.end.x <= 1055.0)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _press(node: Node, text: String) -> bool:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text.begins_with(text) and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_shots = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1920, 1080)
	var stage: Node = load("res://scenes/test_stage.tscn").instantiate()
	root.add_child(stage)
	await process_frame
	await _shot("0_stage")
	_check("playtest button", _press(stage, "Playtest Card Game"))
	var game: CanvasLayer = stage.get_node("CardGame")
	# The rig underneath is slow to simulate and can't be seen; pause it so the run stays short.
	for child in stage.get_children():
		if child != game:
			child.process_mode = Node.PROCESS_MODE_DISABLED
			if child is Node2D or child is Control:
				child.visible = false
			elif child is CanvasLayer:
				child.visible = false
	stage.set_process(false)
	await _shot("1_collection")
	_check("start day", _press(game, "Start day"))
	_check("three starting bundles", game.run.starter_bundles.size() == 3)
	var starter_cards: Array = game._modal.get_children().filter(func(node: Node) -> bool:
		return node.get_script() == CardView)
	var expected_starter_cards: int = game.run.starter_bundles.reduce(
		func(total: int, bundle: Array) -> int: return total + bundle.size(), 0)
	_check("starting bundle contents are rendered as card views", starter_cards.size() == expected_starter_cards)
	if not starter_cards.is_empty():
		var starter_card: Control = starter_cards[0]
		_check("starting bundle cards accept hover input", starter_card.mouse_filter == Control.MOUSE_FILTER_STOP)
		_check("starting bundle cards use the normal hover lift", starter_card.floats)
		starter_card.hovered.emit(starter_card, true)
		_check("starting bundle cards use the enlarged hover preview", game._preview != null and game._preview.get_parent() == game._modal)
		game._hide_preview()
	await _shot("1b_starter_choices")
	_check("choose starting bundle", _press(game, "CHOOSE THIS BUNDLE"))
	_check("shop is hidden while choosing a path", game._views.keys().filter(
			func(key: String) -> bool: return key.begins_with("o")).is_empty())
	await _shot("2a_calendar")
	_check("inspect cards", _press(game, "View cards"))
	_check("picker hidden", game._modal == null)
	_check("return", _press(game, "Return to choices"))
	_check("pick a featured hire", _press(game, game.MARKETS[game.run.markets[0]]))
	await _shot("2_shop")
	# Force one card of each size to exercise wide-card layout and identity after a path choice.
	var forced_offers: Array = []
	for desired_size in [1, 2, 3]:
		var pool: Array = CardDB.cards().keys().filter(func(id: String) -> bool:
			return int(CardDB.cards()[id].size) == desired_size)
		_check("card size %d exists in test library" % desired_size, not pool.is_empty())
		if not pool.is_empty():
			forced_offers.append({"section": "cards", "id": pool[0], "sold": false})
	for id: String in [CardDB.policies().keys()[0], CardDB.consumables().keys()[0]]:
		forced_offers.append({"section": "extras", "id": id, "sold": false})
	game.run.offers = forced_offers
	game.refresh()
	_check_shop_faces(game)
	var buys := 0
	for button: Button in game.find_children("*", "Button", true, false):
		if button.text.begins_with("Buy") or button.text == "Sold":
			buys += 1
			_check("buy button on screen", button.position.y + button.size.y <= 1080.0)
	_check("three cards, a policy and a consumable", buys == 5)
	await _wait(2.5)
	await _shot("2b_shop_dealt")
	# Buying the policy shows it in its slot; a bought minion flies to reserves.
	game.run.money = 40
	game.refresh()
	for i in game.run.offers.size():
		if game.run.offers[i].section == "cards":
			_check("buy a minion", game._buy(i) > 0)
			break
	_check("buy the policy", game._buy(3) != 0)
	await _wait(0.15)
	await _shot("2c_buying")
	await _wait(0.8)
	_check("reroll", _press(game, "Reroll"))
	_check_shop_faces(game)
	_check("reroll gets dearer", game.run.reroll_cost("cards") == 2 and game.run.reroll_cost("extras") == 1)
	await _wait(1.0)
	_check("done shopping", _press(game, "CLOCK IN"))
	for inst: Dictionary in game.run.minions():
		for slot in 8:
			if game.run.board[slot] == null and game.run.move_to_board(inst.uid, slot):
				break
	game.refresh()
	await _wait(0.6)
	await _shot("3_prep")
	_check("start fight", _press(game, "START WORK"))
	await _wait(5.0)
	await _shot("4_fight")
	_check("skip", _press(game, "Skip"))
	await _wait(1.2)
	await _shot("5_payday")
	_check("to the shop", _press(game, "NEXT HOUR"))
	_check("calendar advances", not game.run.event_choices.is_empty() and game.run.round_index == 1)
	await _wait(1.6)
	await _shot("5b_shop_2")
	# Exercise the card-choice version of the break picker (the Job Interview result screen).
	game.run.phase = game.RunState.Phase.PREP
	game.run.event_choices = ["hire:donut_bringer", "hire:consultant", "training"]
	game.refresh()
	var candidate_cards: Array = game._modal.get_children().filter(func(node: Node) -> bool:
		return node.get_script() == CardView)
	_check("card-based event options render as actual cards", candidate_cards.size() == 2)
	_check("non-card event options remain text choices", game.find_children("*", "Button", true, false).any(
			func(button: Button) -> bool: return button.tooltip_text.begins_with("Training day")))
	if not candidate_cards.is_empty():
		var candidate: Control = candidate_cards[0]
		candidate.hovered.emit(candidate, true)
		_check("event candidate preview is layered above the picker", game._preview != null and game._preview.get_parent() == game._modal)
		candidate.clicked.emit(candidate)
		_check("clicking an event card chooses that candidate", game.run.minions().any(
				func(inst: Dictionary) -> bool: return inst.id == "donut_bringer"))
		_check("choosing an event card clears the remaining options", game.run.event_choices.is_empty())
	# Inspect each of the nested pickers remaining in this day, including lunch and the finale.
	var hours := 0
	while game.run.phase != game.RunState.Phase.RESULT and hours < 40:
		hours += 1
		if not game.run.event_choices.is_empty():
			var saved: Array = game.run.event_choices.duplicate()
			_check("view board during choice", _press(game, "View cards"))
			_check("no clock-in while inspecting", game._modal == null and not _press(game, "START WORK"))
			_check("return preserves options", _press(game, "Return to choices") and game.run.event_choices == saved)
			if game.run.event_choices.has("transfer"):
				await _shot("5c_lunch")
			if game.run.event_choices.has("early"):
				await _shot("5d_final")
			if not game.run.choose_event(0):
				game.run.choose_event(game.run.event_choices.size() - 1)
		elif game.run.phase == game.RunState.Phase.SHOP:
			game.run.leave_shop()
		elif game.run.phase == game.RunState.Phase.PREP:
			game._result = game.run.fight()
		elif game.run.phase == game.RunState.Phase.REVIEW:
			game.run.finish_round()
		game.refresh()
		await process_frame
	_check("eight results", game.run.scores.size() == 8)
	await _wait(1.8)
	await _shot("5e_day_score")
	game.new_game()
	_check("sandbox", _press(game, "Sandbox"))
	for id in ["team_lead", "hard_worker", "my_idea_vp", "whiteboard", "printer", "it_guy"]:
		game.run.add_minion(id)
	var slot := 0
	for inst: Dictionary in game.run.minions():
		if game.run.move_to_board(inst.uid, slot):
			slot += load("res://minigame/run/run_state.gd").size_of(inst)
	game.run.add_policy("corner_offices")
	game.run.pocket.append("standing_desk")
	game.refresh()
	await _shot("6_sandbox")
	await _wait(0.8)
	var views: Array = game._views.values().filter(func(n: Node) -> bool: return n.uid > 0)
	views[0]._over = true
	views[0].live = {"atk": 999, "timer": 0.01}
	views[0].tags = ["Energy Drink"]
	game._on_hover(views[0], true)
	var preview_card: Variant = game._preview.get_child(0)
	_check("hover preview excludes temporary buffs", preview_card.live.is_empty() and preview_card.tags.is_empty())
	await _wait(0.5)
	await _shot("7_hover")
	views[0]._over = false
	game._on_hover(views[0], false)
	game.start_fight()
	await _wait(6.2)
	await _shot("8_fight_credit")
	game._speed = 4.0
	await _wait(8.0)
	await _shot("8b_fight_late")
	game.skip_fight()
	await _wait(1.0)
	await _shot("9_sandbox_report")
	game.close()
	_check("closes", not game.visible)
	print("card game: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures else 0)
