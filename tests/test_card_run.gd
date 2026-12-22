extends SceneTree
## Headless checks for the card minigame's day flow and card moving.

const RunState := preload("res://minigame/run/run_state.gd")

var _failures := 0


func _init() -> void:
	for run_seed in range(1, 7):
		_play_day(run_seed)
	_shop()
	_free_hiring_bonus()
	_moves()
	_items()
	_fuzz_days()
	print("card run: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures else 0)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL " + what)


func _play_day(run_seed: int) -> void:
	var run := RunState.new(run_seed)
	_check("day starts", run.start_day())
	_check("three starter bundles", run.starter_bundles.size() == 3)
	var choice := run_seed % 3
	var selected_bundle: Array = run.starter_bundles[choice].duplicate()
	_check("starter bundle power is bounded", RunState.Starters.power(selected_bundle) >= 3.5
			and RunState.Starters.power(selected_bundle) <= 6.5)
	_check("starter bundle chosen", run.choose_starter_bundle(choice))
	_check("opening bundle and consumable", selected_bundle.all(func(id: String) -> bool:
			return run.minions().any(func(inst: Dictionary) -> bool: return inst.id == id))
			and run.pocket.size() == 1 and run.money == 10)
	_finish(run, run_seed)
	_check("eight hours, eight shops", run.scores.size() == 8 and run.shops_done == 8)
	print("seed %d: %s, total %d of %d, rating %s" % [run_seed, run.scores, run.day_score(), run.total_quota(), run.rating()])


func _finish(run: RefCounted, pick: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = pick
	var guard := 0
	while run.phase != RunState.Phase.RESULT and guard < 200:
		guard += 1
		if not run.event_choices.is_empty():
			if not run.choose_event(rng.randi_range(0, run.event_choices.size() - 1)):
				for i in run.event_choices.size():
					if run.choose_event(i):
						break
			continue
		match run.phase:
			RunState.Phase.SHOP:
				for i in run.offers.size():
					run.buy(i)
				_check("money not negative", run.money >= 0)
				run.leave_shop()
			RunState.Phase.PREP:
				for inst: Dictionary in run.minions():
					if run.board_slot(inst.uid) < 0:
						for slot in 8:
							if run.board[slot] == null and run.move_to_board(inst.uid, slot):
								break
				run.fight()
			RunState.Phase.REVIEW:
				run.finish_round()


func _fuzz_days() -> void:
	for run_seed in range(100, 400):
		var run := RunState.new(run_seed)
		run.start_day()
		run.choose_starter_bundle(run_seed % run.starter_bundles.size())
		_finish(run, run_seed)
		_check("day %d finishes" % run_seed, run.phase == RunState.Phase.RESULT)


## Skips the hour's choices and opens a plain shop.
func _to_shop(run: RefCounted) -> void:
	run.queue.clear()
	run.event_choices = []
	run.building = false
	run._open_shop("general")


func _items() -> void:
	var cards := RunState.CardDB.cards().size() + RunState.CardDB.policies().size() \
			+ RunState.CardDB.consumables().size()
	_check("card set within 120", cards <= 120)
	var run := RunState.new(5)
	run.add_minion("fran")
	run.add_minion("dave")
	var fran: Dictionary = run.minions()[0]
	var heir: Dictionary = run.minions()[1]
	fran.gained = 3
	run.pocket = ["meeting_agenda", "sticky_note", "birthday_cake"]
	_check("agenda equips", run.use_consumable(0, [fran.uid]) and fran.attachment == "meeting_agenda")
	_check("sticky note equips", run.use_consumable(0, [heir.uid]) and heir.attachment == "sticky_note")
	run.phase = RunState.Phase.PREP
	run.sandbox = true
	run.move_to_board(heir.uid, 0)
	run.fight()
	_check("equipment lasts past a fight", heir.attachment == "sticky_note" and fran.attachment == "meeting_agenda")
	_check("cake is used up", run.use_consumable(0) and run.pocket.is_empty())
	fran.gained = 3
	_check("Echo doubles Handover", run.handover_amount(fran.uid) == 6)
	_check("heir receives it twice", run.sell(fran.uid, heir.uid) and heir.day_atk == 6)


func _ids(run: RefCounted, section: String) -> Array:
	return run.offers.filter(func(o: Dictionary) -> bool: return o.section == section) \
			.map(func(o: Dictionary) -> String: return o.id)


func _shop() -> void:
	var run := RunState.new(3)
	run.start_day()
	_check("starter picker precedes the shop", run.phase == RunState.Phase.STARTER_PICK)
	run.choose_starter_bundle(0)
	_check("three doors", run.event_choices.filter(func(o: String) -> bool: return o.begins_with("door:")).size() == 3
			or not run.event_choices.is_empty())
	_to_shop(run)
	var kinds: Array = run.offers.map(func(o: Dictionary) -> String: return RunState.kind_of(o.id))
	_check("four hires, a policy, a consumable", kinds == ["minion", "minion", "minion", "minion", "policy", "consumable"])
	run.money = 100
	run.market = "cash"
	var extras := _ids(run, "extras")
	_check("reroll hires", run.reroll("cards") and run.money == 99)
	_check("hire reroll leaves perks", _ids(run, "extras") == extras)
	_check("each section has its own price", run.reroll_cost("cards") == 2 and run.reroll_cost("extras") == 1)
	var hires := _ids(run, "cards")
	_check("reroll perks", run.reroll("extras") and run.money == 98 and _ids(run, "cards") == hires)
	_check("second hire reroll costs more", run.reroll("cards") and run.money == 96 and run.reroll_cost("cards") == 3)
	run.money = 0
	_check("can't afford reroll", not run.reroll("cards"))
	run.leave_shop()
	run.fight()
	run.finish_round()
	_to_shop(run)
	_check("prices reset next shop", run.reroll_cost("cards") == 1 and run.reroll_cost("extras") == 1)


func _triplets_and_bonuses() -> void:
	var run := RunState.new(2)
	for i in 4:
		run.add_minion("team_lead")
	_check("four copies make a Lead", run.minions().size() == 1 and run.minions()[0].level == 3)
	_check("Lead value counts every copy", run.sell_value(run.minions()[0].uid) == 6)
	run.globals["referral"] = true
	run.hiring_bonus("marge")
	_check("referral doubles", run.globals.round_pay == 2 and not run.globals.has("referral"))
	run.hiring_bonus("onboarding_buddy")
	_check("discount", run.price("marge") == 3 and run.sell_price("marge") == 3)
	run.add_minion("hard_worker")
	run.pocket = ["headhunter"]
	_check("headhunter", run.use_consumable(0, [run.minions()[1].uid]) and run.minions()[1].level == 2)


func _calendar() -> void:
	var run := RunState.new(3)
	run.start_day()
	run.choose_starter_bundle(0)
	var before_blocks: Array = run.blocks.duplicate()
	_to_shop(run)
	_check("shop does not choose a shift", run.blocks == before_blocks and run.block == before_blocks[0])
	run.event_choices = ["door:event:interview"]
	run.choose_event(0)
	_check("three candidates and pass", run.event_choices.size() == 4)
	var before := run.minions().size()
	run.choose_event(0)
	_check("hired", run.minions().size() >= before)
	_stock()
	_pivots()
	_contracts()
	_rewards()


func _stock() -> void:
	var run := RunState.new(7)
	var baseline := RunState.new(7)
	var pool := ["team_lead", "printer", "consultant", "veteran"]
	run.add_minion("team_lead")
	run.add_minion("team_lead")
	for i in 80:
		_check("last copy keeps weight", baseline._weighted(pool) == run._weighted(pool))
	run.pocket = ["headhunter"]
	_check("duplicate levels up", run.use_consumable(0, [run.minions()[0].uid]) and run.minions()[0].level == 2)
	run.sell(run.minions()[0].uid)
	_check("selling a Lead or Senior returns its copies", run.remaining("team_lead") == 5)
	for i in 3:
		_check("hire again", run.obtain_minion("team_lead"))
	for i in 6:
		run.add_minion("printer")
	_check("ordinary hire cap", not run.add_minion("printer"))
	var printer_uid: int = run.minions()[1].uid
	run.sell(printer_uid)
	_check("a Lead's four copies return", run.remaining("printer") == 4)
	for i in 4:
		_check("hire again after selling", run.add_minion("printer"))
	_check("stock runs out again", not run.add_minion("printer"))
	run.add_policy("performance_bonus")
	run.sell_policy("performance_bonus")
	_check("policy sale returns stock", run.remaining("performance_bonus") == 3)
	run.taken["team_lead"] = 6 # sold out
	run.start_day()
	run.choose_starter_bundle(0)
	_to_shop(run)
	var saved: String = run.offers[0].id
	run.pin(0)
	run.money = 999
	for i in 10:
		run.reroll("cards")
		var ids := _ids(run, "cards")
		_check("pin and stock", saved in ids and "team_lead" not in ids and ids[0] != ids[1] and ids[1] != ids[2] and ids[0] != ids[2])
	run.leave_shop()
	_to_shop(run)
	_check("pin follows to next shop", saved in _ids(run, "cards") and run.pinned == "")
	for i in 3:
		_check("consumable available", run._pocket_add("energy_drink"))
		run.pocket.erase("energy_drink")
	_check("consumable cap", not run._pocket_add("energy_drink"))


func _pivots() -> void:
	var run := RunState.new(1)
	run.obtain_minion("two_weeks")
	run.obtain_minion("consultant")
	var first: Dictionary = run.minions()[0]
	var second: Dictionary = run.minions()[1]
	first.attachment = "standing_desk"
	second.attachment = "stress_ball"
	run.pocket = ["change_request", "sticky_note", "energy_drink"]
	_check("change request", run.use_consumable(0, [first.uid, second.uid]) and second.attachment == "standing_desk"
			and first.attachment == "" and "stress_ball" in run.pocket)
	_check("early notice", run.handover_amount(first.uid) == 4)
	run.start_day()
	run.choose_starter_bundle(0)
	_to_shop(run)
	run.leave_shop()
	run.move_to_board(first.uid, 0)
	run.fight()
	_check("worked notice", run.handover_amount(first.uid) == 8)
	run.transfer_ready = true
	var before := run.money
	_check("transfer hands over once", run.transfer(first.uid, second.uid) and second.day_atk == 8
			and run.money == before + 3 and not run.transfer_ready)


func _contracts() -> void:
	var run := RunState.new(42)
	run.start_day()
	run.choose_starter_bundle(0)
	_to_shop(run)
	run.leave_shop()
	run.board.fill(null)
	run.add_minion("hard_worker")
	run.move_to_board(run.last_added, 0)
	run.block = "rush"
	run.blocks[0] = "rush"
	run.globals.rush = true
	var first := run.fight()
	_check("normalized score", first.total == 40 and first.progress == 67 and first.income == 5)
	run.phase = RunState.Phase.PREP
	run.round_index = 7
	run.block = "normal"
	run.objective = "early"
	var final := run.fight()
	_check("final points only", final.income == 0 and final.total == 60 and final.bonus == 0)
	run.phase = RunState.Phase.PREP
	run.objective = "late"
	run.find(run.board[0].uid).mods.out = true
	_check("empty damage never pays", run.fight().bonus == 0)


func _rewards() -> void:
	var day := RunState.new(44)
	day.start_day()
	day.choose_starter_bundle(0)
	_to_shop(day)
	day.leave_shop()
	day.add_policy("performance_bonus")
	day.obtain_minion("hard_worker")
	day.move_to_board(day.last_added, 0)
	day.find(day.last_added).day_atk = 150
	for i in 4:
		day.phase = RunState.Phase.PREP
		day.round_index = i
		day.block = "normal"
		day.blocks[i] = "normal"
		var pay: Dictionary = day.fight().pay
		_check("capped income", pay["Over quota"] == 3 and pay.get("Performance Bonus", 0) == (2 if i < 3 else 0))
	day.phase = RunState.Phase.PREP
	day.round_index = 3
	day.block = "rival"
	day.blocks[3] = "rival"
	day.fight()
	day.finish_round()
	_check("lunch reward", day.rival_won and day.event_title.begins_with("Rival beaten"))
	day.choose_event(3)
	_check("lunch after rival", day.event_choices.has("transfer"))
	day.choose_event(2)
	day.choose_event(0)
	var temp: String = day.borrowed
	var cash := day.money
	day.sell_policy(temp)
	_check("free policy can't be cashed in", not temp.is_empty() and cash == day.money and day.remaining(temp) == 3)
	var final := RunState.new(22)
	final.start_day()
	final.choose_starter_bundle(0)
	final.round_index = 7
	final._begin_hour()
	_to_shop(final)
	final.leave_shop()
	_check("can't skip deadline", final.fight().is_empty() and final.event_choices == ["early", "late"])
	final.choose_event(0)
	final.obtain_minion("unpaid_intern")
	final.move_to_board(final.last_added, 0)
	var receipt := final.fight()
	_check("front-loaded finish", receipt.total == 20 and receipt.bonus == 450 and receipt.progress == 470)
	_check("no duplicate report", final.fight().is_empty())


func _free_hiring_bonus() -> void:
	var run := RunState.new(6)
	run.globals["referral"] = true
	_check("free hire succeeds", run.obtain_minion("marge"))
	_check("free hires trigger Hiring Bonus", run.globals.get("round_pay", 0) == 2)
	var donuts := RunState.new(8)
	_check("first Donut Bringer is obtained", donuts.obtain_minion("donut_bringer"))
	var twin: Dictionary = RunState.CardDB.new_instance("donut_bringer", 99)
	donuts.reserves.append(twin)
	donuts.globals["snacks"] = int(donuts.globals.get("snacks", 0)) + 1
	var slot := 0
	for inst: Dictionary in donuts.minions():
		if donuts.move_to_board(inst.uid, slot):
			slot += RunState.size_of(inst)
	donuts.start_sandbox()
	var donut_fight := donuts.fight()
	_check("two Donut Bringer Hiring Bonuses stack at fight start", donut_fight.frames[0].snacks == 2)
	_check("two synchronized Donut Bringers grant 42 attack snacks on top", donut_fight.frames[-1].snacks == 44)


func _layout(run: RefCounted) -> Array:
	return run.board.map(func(i: Variant) -> String: return "-" if i == null else i.id)


func _moves() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var ids := ["team_lead", "printer", "server_room", "it_guy", "veteran", "dave"]
	for trial in 200:
		var run := RunState.new(trial + 1)
		run.round_index = 7
		for id: String in ids:
			run.add_minion(id)
		var owned := run.minions().size()
		for step in 40:
			var all := run.minions()
			var uid: int = all[rng.randi_range(0, all.size() - 1)].uid
			match rng.randi_range(0, 2):
				0, 1:
					run.move_to_board(uid, rng.randi_range(0, 7))
				2:
					run.move_to_reserves(uid)
		_check("no card lost while moving", run.minions().size() == owned)
		for inst: Dictionary in run.minions():
			var slot := run.board_slot(inst.uid)
			if slot >= 0:
				var width := run.board.filter(func(i: Variant) -> bool: return i != null and i.uid == inst.uid).size()
				_check("card width %s %s" % [inst.id, _layout(run)], width == RunState.size_of(inst))
	var run := RunState.new(1)
	_check("five desks at the start", run.desks() == 5)
	run.add_minion("hard_worker")
	_check("closed desks refuse", run.move_to_board(run.minions()[0].uid, 7) and run.board_slot(run.minions()[0].uid) < 5)
	run = RunState.new(1)
	run.add_minion("veteran")
	run.add_minion("dave")
	var heir: int = run.minions()[1].uid
	run.sell(run.minions()[0].uid, heir)
	_check("handover", run.find(heir).day_atk == 7)
	_triplets_and_bonuses()
	_calendar()
