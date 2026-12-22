extends SceneTree
## Drives the card game screen from the test stage. Needs a rendering device (not --headless).
## Pass a folder after -- to save screenshots.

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
	await _shot("1_binder")
	_check("start day", _press(game, "Start day"))
	await _shot("2a_calendar")
	_check("pick an invite", _press(game, "Hiring: General"))
	await _shot("2_shop")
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
	_check("to the shop", _press(game, "TO THE SHOP"))
	_check("a shop follows the round", game.run.offers.size() == 5 and game.run.round_index == 1)
	await _wait(1.6)
	await _shot("5b_shop_2")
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
	game._on_hover(views[0], true)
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
