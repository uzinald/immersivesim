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
	print("card run: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures else 0)


func _check(what: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL " + what)


func _play_day(run_seed: int) -> void:
	var run := RunState.new(run_seed)
	_check("short binder refused", not run.start_day([]))
	_check("day starts", run.start_day(run.binder))
	_check("three starter bundles", run.starter_bundles.size() == 3)
	var choice := run_seed % 3
	var selected_bundle: Array = run.starter_bundles[choice].duplicate()
	_check("starter bundle power is bounded", run.starter_bundle_power(selected_bundle) >= 3.5
			and run.starter_bundle_power(selected_bundle) <= 6.5)
	_check("starter bundle chosen", run.choose_starter_bundle(choice))
	_check("opening bundle and consumable", selected_bundle.all(func(id: String) -> bool:
			return run.minions().any(func(inst: Dictionary) -> bool: return inst.id == id))
			and run.pocket.size() == 1 and run.money == 10)
	var guard := 0
	while run.phase != RunState.Phase.RESULT and guard < 40:
		guard += 1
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
	_check("six rounds, a shop before each", run.scores.size() == 6 and run.shops_done == 6)
	print("seed %d: %s, total %d of %d, rating %s" % [run_seed, run.scores, run.day_score(), run.total_quota(), run.rating()])


func _ids(run: RefCounted, section: String) -> Array:
	return run.offers.filter(func(o: Dictionary) -> bool: return o.section == section) \
			.map(func(o: Dictionary) -> String: return o.id)


func _shop() -> void:
	var run := RunState.new(3)
	run.start_day(run.binder)
	_check("starter picker precedes the shop", run.phase == RunState.Phase.STARTER_PICK)
	run.choose_starter_bundle(0)
	var kinds: Array = run.offers.map(func(o: Dictionary) -> String: return RunState.kind_of(o.id))
	_check("three hires, a policy, a consumable", kinds == ["minion", "minion", "minion", "policy", "consumable"])
	run.money = 100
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
	_check("prices reset next shop", run.reroll_cost("cards") == 1 and run.reroll_cost("extras") == 1)


func _triplets_and_bonuses() -> void:
	var run := RunState.new(2)
	for i in 3:
		run.add_minion("team_lead")
	_check("three copies merge", run.minions().size() == 1 and run.minions()[0].tripled)
	_check("tripled value", run.sell_value(run.minions()[0].uid) == 5)
	run.globals["referral"] = true
	run.hiring_bonus("marge")
	_check("referral doubles", run.globals.round_pay == 2 and not run.globals.has("referral"))
	run.hiring_bonus("onboarding_buddy")
	_check("discount", run.price("marge") == 3 and run.sell_price("marge") == 3)
	run.hiring_bonus("recruiter")
	_check("recruit", run.minions().size() == 2)
	run.pocket = ["headhunter"]
	_check("headhunter", run.use_consumable(0, [run.minions()[1].uid]))


func _calendar() -> void:
	var run := RunState.new(3)
	run.start_day(run.binder)
	run.choose_starter_bundle(0)
	_check("three invites", run.invites.size() == 3 and run.invites[0].block == "normal")
	run.choose_invite(1)
	_check("department shop", run.offers.filter(func(o: Dictionary) -> bool: return o.section == "cards").all(
			func(o: Dictionary) -> bool: return RunState.in_department(o.id, run.dept)))
	_check("block sets quota", run.quota() == roundi(run.quota(0) * float(run.cfg.blocks[run.block].quota)))
	run.event_choices = ["interview"]
	run.choose_event(0)
	_check("interview", run.event_choices.size() == 3)
	var before := run.minions().size()
	run.choose_event(0)
	_check("hired", run.minions().size() >= before and run.event_choices.is_empty())


func _free_hiring_bonus() -> void:
	var run := RunState.new(6)
	run.globals["referral"] = true
	_check("free hire succeeds", run.obtain_minion("marge"))
	_check("free hires trigger Hiring Bonus", run.globals.get("round_pay", 0) == 2)
	var recruiter := RunState.new(7)
	_check("free Recruiter succeeds", recruiter.obtain_minion("recruiter"))
	_check("Recruiter bonus recruits a free minion", recruiter.minions().size() == 2)


func _layout(run: RefCounted) -> Array:
	return run.board.map(func(i: Variant) -> String: return "-" if i == null else i.id)


func _moves() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var ids := ["team_lead", "printer", "orientation", "it_guy", "veteran", "dave"]
	for trial in 200:
		var run := RunState.new(trial + 1)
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
	run.add_minion("veteran")
	run.add_minion("dave")
	var heir: int = run.minions()[1].uid
	run.sell(run.minions()[0].uid, heir)
	_check("handover", run.find(heir).day_atk == 7)
	_triplets_and_bonuses()
	_calendar()
