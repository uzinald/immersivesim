extends SceneTree
## Headless checks for the card minigame's fight simulation.

const CardDB := preload("res://minigame/data/card_db.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")

var _failures := 0
var _uid := 0


func _init() -> void:
	_basics()
	_credit()
	_crossovers()
	_forms_and_food()
	_jam_meetings_turnover()
	_sync()
	_three_month_temp_sync()
	_stacked_effects()
	_random_boards()
	print("card sim: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures else 0)


## Ids left to right; "" is one empty slot.
func _fight(ids: Array, extra := {}) -> Dictionary:
	var board: Array = []
	for id: String in ids:
		if id == "":
			board.append(null)
			continue
		_uid += 1
		var inst := CardDB.new_instance(id, _uid)
		inst.merge(extra.get(id, {}), true)
		for i in int(CardDB.cards()[id].size):
			board.append(inst)
	while board.size() < 8:
		board.append(null)
	var setup := {"board": board, "policies": extra.get("policies", []), "seed": extra.get("seed", 1),
			"globals": extra.get("globals", {}), "reserves": []}
	for id: String in extra.get("reserves", []):
		_uid += 1
		setup.reserves.append(CardDB.new_instance(id, _uid))
	return FightSim.new().simulate(setup)


func _check(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		_failures += 1
		printerr("FAIL %s: got %s, want %s" % [what, got, want])


func _scored(result: Dictionary, id: String) -> int:
	var sum := 0
	for e: Dictionary in result.events:
		if e.attack and result.units[e.uid].id == id:
			sum += e.amount
	return sum


func _attacks(result: Dictionary, id: String) -> int:
	return result.events.filter(func(e: Dictionary) -> bool:
			return e.attack and e.text == "" and result.units[e.uid].id == id).size()


func _basics() -> void:
	print("basics")
	_check("plain attacker 3/2", _fight(["hard_worker"]).total, 60) # 15 swings x 4
	_check("overtime", _fight(["night_owl"]).total, 48) # 10 + 2 swings
	_check("onboarding", _fight(["new_girl"]).total, 54) # first swing at 15s
	_check("haste doubled", _scored(_fight(["calendar_wizard", "bella"]), "bella"), 80) # 5 swings
	var short := _fight(["last_one"]) # 8s - 7 empty = 1s
	_check("per empty slot", short.total, 150)
	var floor_case := _fight(["last_one"], {"last_one": {"attachment": "standing_desk"}})
	_check("Last One with Standing Desk still takes 1s", floor_case.frames[0].units.values()[0].timer, 1.0)
	_check("Last One with Volunteer still takes 1s", _fight(["last_one", "empty_desk"]).total, 150)
	_check("Last One keeps floor after all modifiers", _fight(["last_one", "empty_desk"], {
			"last_one": {"attachment": "standing_desk", "mods": {"energy": true}},
			"policies": ["open_door"]}).total, 150)
	_check("other minions keep subsecond speed", is_equal_approx(_fight(["hard_worker"], {
			"hard_worker": {"attachment": "standing_desk", "mods": {"energy": true}},
			"policies": ["open_door"]}).frames[0].units.values()[0].timer, 0.3), true)
	_check("first ten seconds include the swing at 10", _fight(["hard_worker"]).early_damage, 20)
	_check("last ten seconds exclude the swing at 20", _fight(["hard_worker"]).late_damage, 20)
	var rush := _fight(["hard_worker"], {"globals": {"rush": true}})
	_check("20s windows do not overlap", rush.early_damage + rush.late_damage, rush.total)
	_check("Overtime scores count toward late goal", _fight(["night_owl"]).late_damage, 24)
	_check("Overtime Voucher moves last window", _fight(["night_owl"], {
			"globals": {"overtime_voucher": true}}).late_damage, 20)
	_check("deadline timer", _scored(_fight(["procrastinator"]), "procrastinator") > 24, true)
	var a := _fight(["shirley", "fish", "dave"], {"seed": 7})
	var b := _fight(["shirley", "fish", "dave"], {"seed": 7})
	_check("same seed", a.events.map(func(e: Dictionary) -> String: return "%d %d" % [e.t, e.amount]),
			b.events.map(func(e: Dictionary) -> String: return "%d %d" % [e.t, e.amount]))


func _credit() -> void:
	print("credit")
	# Third-in-Command swings 6 times; each Credit is an extra Hard Worker attack.
	var r := _fight(["team_lead", "hard_worker"])
	_check("credit attacks again", _attacks(r, "hard_worker"), 21) # 15 own + 6
	var boss := _fight(["team_lead", "hard_worker", "big_boss"])
	_check("boss takes credit", _attacks(boss, "big_boss"), 11) # 5 own + 6
	_check("hard worker loses it", _attacks(boss, "hard_worker"), 15)
	var last_email := _fight(["hard_worker", "per_my_last_email"])
	var hard_worker_uid := int(last_email.units.keys().filter(func(uid: int) -> bool:
		return last_email.units[uid].id == "hard_worker")[0])
	var last_email_uid := int(last_email.units.keys().filter(func(uid: int) -> bool:
		return last_email.units[uid].id == "per_my_last_email")[0])
	var previous_attacker_credit_found: bool = last_email.events.any(
		func(e: Dictionary) -> bool:
			return e.get("fx", "") == "credit" and e.uid == last_email_uid and e.to == hard_worker_uid
	)
	_check("Per My Last Email Credits the previous attacker",
		previous_attacker_credit_found, true)
	_check("previous-attacker Credit grants an extra Hard Worker attack",
		_attacks(last_email, "hard_worker") > 15, true)
	_check("echo credits twice", _attacks(_fight(["great_job_boss", "printer"],
			{"printer": {"attachment": "headphones"}}), "printer"), 16) # 10 own + 3 x 2
	var tripled := _fight(["team_lead", "hard_worker"], {"team_lead": {"tripled": true}})
	_check("tripled credits twice", _attacks(tripled, "hard_worker"), 27)
	var poster := _fight(["linkedin_poster", "hard_worker"])
	_check("promoted poster credits", _attacks(poster, "hard_worker") > 15, true)
	_check("mutual credit ends", _fight(["my_idea_vp", "my_idea_vp", "my_idea_vp"]).total > 0, true)
	var engine := ["team_lead", "hard_worker", "per_my_last_email"]
	_check("Credit bonus once per tick with Email", _fight(engine).total, 420)
	_check("no repeat Emails on extra attacks", _fight(engine + ["per_my_last_email"]).total, 618)
	var bosses := _fight(["team_lead", "team_lead", "big_boss"])
	_check("Big Boss keeps all the swings", _attacks(bosses, "big_boss"), 17)
	_check("Big Boss grows once per tick", bosses.frames[-1].units.values()[2].atk, 38)


func _crossovers() -> void:
	print("crossovers")
	var plain := _fight(["carbon_copy", "hard_worker"])
	_check("ordinary carbon copies", plain.frames[-1].units.values()[1].forms, 7)
	var credited := _fight(["payroll_pat", "carbon_copy", "hard_worker"])
	_check("credited since previous swing", credited.frames[-1].units.values()[2].forms, 17)
	var ticket := _fight(["printer", "service_ticket", "it_guy"])
	# Printer re-Jams on the extra swing from Fix, then loses its next natural attack.
	_check("fixed Printer receives Forms", ticket.frames[-1].units.values()[0].forms, 10)
	_check("successful ticket adds Snacks", ticket.frames[-1].snacks, 5)
	var double_fix := _fight(["printer", "service_ticket", "printer", "wendy"])
	_check("one ticket per second", double_fix.frames[-1].snacks, 3)
	var minutes := _fight(["quick_sync", "hard_worker", "minutes_taker"])
	_check("Meeting Forms on exit", minutes.frames[-1].units.values()[1].forms, 28)
	var left := _fight(["night_owl", "quick_sync", "hard_worker"])
	_check("Cindy only schedules to her right", _scored(left, "night_owl"), 48)
	_check("Extension Cord Hastes its slowest teammate", _attacks(_fight(
			["extension_cord", "bella"]), "bella") > 3, true)
	var shift := _fight(["unpaid_intern", "shift_supervisor", "hard_worker"])
	_check("Supervisor grants one extra attack", _attacks(shift, "hard_worker"), 16)
	_check("Supervisor grants +3 atk", shift.frames[-1].units.values()[2].atk, 7)
	_check("burnout recorded for handover", _fight(["two_weeks"]).day.values()[0].burned_today, true)
	var catering := _fight(["office_goblin"], {"globals": {"snacks": 10}, "policies": ["catering_contract"]})
	_check("fourth Eat spends up to three extra Snacks", catering.frames[-1].snacks, 0)
	_check("Catering scores for each spare Snack", catering.total, 11 * 5 + 36)


func _forms_and_food() -> void:
	print("forms")
	var r := _fight(["dave", "middle_manager", "sue"])
	_check("forms capped", r.frames[-1].units.values()[0].forms <= 40, true)
	_check("eat again", _attacks(_fight(["donut_bringer", "office_goblin"]), "office_goblin"), 14)
	var triple := _fight(["donut_bringer", "office_goblin"], {"office_goblin": {"tripled": true}})
	_check("tripled goblin", _attacks(triple, "office_goblin") > 14, true)
	var hannah := _fight(["hungry_hannah"], {"globals": {"snacks": 10}})
	_check("hannah good effect", hannah.events.any(func(e: Dictionary) -> bool:
			return e.text in ["Best Thing Ever!", "Sugar Rush!", "Sharing Is Caring!", "Second Helping!"]), true)
	var echo_hannah := _fight(["hungry_hannah"], {
			"globals": {"snacks": 10}, "hungry_hannah": {"mods": {"echo": true}}})
	_check("Echo repeats Hannah's Eat attack bonus without spending Snacks twice",
			echo_hannah.frames[-1].units.values()[0].atk, 68)
	_check("Echo does not spend Hannah's Snacks twice", echo_hannah.frames[-1].snacks, 0)
	_check("leftovers once", _fight(["leftovers", "office_goblin"]).events.filter(
			func(e: Dictionary) -> bool: return e.text == "Eats").size(), 1)
	var effects: Array = CardDB.config().leftovers_effects.map(func(e: Array) -> String: return e[1] + "!")
	for seed in range(1, 13):
		var meal := _fight(["leftovers", "office_goblin"], {
				"seed": seed, "globals": {"snacks": 10}})
		var leftovers_results: Array = meal.events.filter(func(e: Dictionary) -> bool:
			return e.text in effects)
		_check("Mystery Leftovers resolves once (seed %d)" % seed, leftovers_results.size(), 1)
		var meal_bonus := _fight(["hungry_hannah"], {"seed": seed, "globals": {"snacks": 8}})
		_check("Hannah earns a good effect (seed %d)" % seed,
			meal_bonus.events.any(func(e: Dictionary) -> bool: return e.text in effects.slice(0, 4)), true)
	var buzz := _fight(["hype_guy", "donut_bringer"])
	_check("buzz grows", buzz.frames[-1].units.values()[0].atk, 2 + 14) # snack and sync snack, 7 times


func _jam_meetings_turnover() -> void:
	print("jam")
	_check("printer jams", _fight(["printer"]).total, 65)
	_check("IT fixes", _fight(["it_guy", "printer"]).total > 100, true)
	_check("headphones", _fight(["printer"], {"printer": {"attachment": "headphones"}}).total, 160)
	_check("meeting bonus", _scored(_fight(["quick_sync", "night_owl"]), "night_owl") > 48, true)
	_check("burnout", _fight(["unpaid_intern"]).total, 20)
	_check("pip burnout", _attacks(_fight(["hard_worker"], {"hard_worker": {"pip": true}}), "hard_worker"), 8)
	var copy := _fight(["unpaid_intern", "shadowing_intern"])
	_check("shadow copies", _scored(copy, "shadowing_intern") > 0, true)
	var cat := _fight(["hard_worker", "office_cat"])
	_check("cat cashes in", _scored(cat, "office_cat") > 15, true)
	var day := _fight(["fran"]).day.values()[0] as Dictionary
	_check("day growth", day.gained, 10)


func _sync() -> void:
	print("sync")
	var apart := _fight(["consultant", "fish"])
	var together := _fight(["consultant", "triple_monitor"])
	_check("sync only when timers line up", _scored(together, "consultant") > _scored(apart, "consultant"), true)
	var fed := _fight(["hungry_hannah"], {"globals": {"snacks": 3}})
	_check("hannah keeps atk", fed.frames[-1].units.values()[0].atk, 8 + 9)
	var solo_donut := _fight(["donut_bringer"])
	_check("a solo Donut Bringer does not get its Sync snack", solo_donut.frames[-1].snacks, 7)
	var paired_donuts := _fight(["donut_bringer", "donut_bringer"])
	var donut_snack_fx: Array = paired_donuts.events.filter(func(e: Dictionary) -> bool:
		return e.get("fx", "") == "snack")
	var donut_sync_fx: Array = donut_snack_fx.filter(func(e: Dictionary) -> bool:
		return int(e.get("n", 0)) == 2)
	_check("two simultaneous Donut Bringers each trigger base and Sync snacks", donut_snack_fx.size(), 28)
	_check("two simultaneous Donut Bringers each receive seven +2 Sync triggers", donut_sync_fx.size(), 14)
	_check("two simultaneous Donut Bringers generate 42 snacks", paired_donuts.frames[-1].snacks, 42)
	var sync_counts := {}
	for event: Dictionary in donut_sync_fx:
		sync_counts[event.uid] = int(sync_counts.get(event.uid, 0)) + 1
	for uid: int in paired_donuts.units:
		if paired_donuts.units[uid].id == "donut_bringer":
			_check("each Donut Bringer gets its own Sync bonus", sync_counts.get(uid, 0), 7)
	var vending_snack := _fight(["vending_machine", "hype_guy"])
	var vending_uid := int(vending_snack.units.keys().filter(func(uid: int) -> bool:
		return vending_snack.units[uid].id == "vending_machine")[0])
	var hype_uid := int(vending_snack.units.keys().filter(func(uid: int) -> bool:
		return vending_snack.units[uid].id == "hype_guy")[0])
	_check("Snack-on-Jam produces its own Snack feedback and Buzz trigger",
		vending_snack.events.any(func(e: Dictionary) -> bool:
			return e.get("fx", "") == "snack" and e.uid == vending_uid and int(e.n) == 4), true)
	_check("Buzz cards benefit from both Jam and its Snack reward",
		vending_snack.frames[-1].units[hype_uid].atk, 4)
	var vending_fix := _fight(["it_guy", "vending_machine", "hype_guy"])
	var fixed_vending_uid := int(vending_fix.units.keys().filter(func(uid: int) -> bool:
		return vending_fix.units[uid].id == "vending_machine")[0])
	_check("Snack-on-Fix produces its own visible Snack feedback",
		vending_fix.events.any(func(e: Dictionary) -> bool:
			return e.get("fx", "") == "snack" and e.uid == fixed_vending_uid and int(e.n) == 5), true)
	var fixed_hype_uid := int(vending_fix.units.keys().filter(func(uid: int) -> bool:
		return vending_fix.units[uid].id == "hype_guy")[0])
	_check("Fix and Snack-on-Fix both trigger Buzz", vending_fix.frames[-1].units[fixed_hype_uid].atk, 10)
	var blocked_start_jam := _fight(["works_on_my_machine"], {
			"works_on_my_machine": {"attachment": "megaphone"}})
	_check("an unsuccessful start-of-fight Jam does not trigger Buzz",
			blocked_start_jam.frames[0].units.values()[0].atk, 6)
	var solo_extension := _fight(["extension_cord"], {
			"extension_cord": {"attachment": "megaphone"}})
	_check("Extension Cord only triggers Buzz for its actual Echo when solo",
			solo_extension.frames[-1].units.values()[0].atk, 10)
	var blocked_meeting := _fight(["quick_sync", "mute_mona"], {
			"quick_sync": {"attachment": "megaphone"},
			"mute_mona": {"attachment": "headphones"}})
	_check("a Meeting blocked by Headphones does not trigger Buzz",
			blocked_meeting.frames[-1].units.values()[0].atk, 12)
	var blocked_forms := _fight(["triplicate_clerk", "nephew"], {
			"triplicate_clerk": {"attachment": "megaphone"}})
	_check("Forms blocked by No Forms does not trigger Buzz",
			blocked_forms.frames[-1].units.values()[0].atk, 2)
	var shift := _fight(["hard_worker"], {"globals": {"rush": true}})
	_check("rush is 20s", _attacks(shift, "hard_worker"), 10)
	_check("window client", _fight(["hard_worker"], {"globals": {"twist": "edges_half"}}).total, 30)
	_check("edge desks include a large minion in the rightmost physical slots",
		_fight(["", "", "", "", "", "", "procrastinator"],
			{"globals": {"twist": "edges_half"}}).total, 48)
	_check("centre desks include large cards at their physical slot positions",
		_fight(["nap_pod", "procrastinator"],
			{"globals": {"twist": "center_half"}}).total, 128)


func _three_month_temp_sync() -> void:
	var r := _fight(["eager_temp", "muncher_mia"], {"eager_temp": {"day_atk": 2}})
	var temp_uid := int(r.units.keys().filter(func(uid: int) -> bool:
		return r.units[uid].id == "eager_temp")[0])
	var instance: Dictionary = r.day[temp_uid]
	var triple_events: Array = r.events.filter(func(e: Dictionary) -> bool:
		return e.uid == temp_uid and e.text == "Triple!")
	_check("Three-Month Temp makes ten natural swings", _attacks(r, "eager_temp"), 10)
	_check("Sync counts three Promote steps per natural swing", instance.day_attacks, 30)
	_check("Three-Month Temp promotes", instance.promoted, true)
	_check("boosted damage is scored once per swing, not tripled", _scored(r, "eager_temp"), 74)
	_check("triple promotion events are explicit", triple_events.size(), 10)
	_check("triple event records the three steps", triple_events.all(func(e: Dictionary) -> bool:
		return int(e.get("promote_steps", 0)) == 3), true)


func _stacked_effects() -> void:
	var layered := _fight(["team_lead", "hard_worker"], {
		"team_lead": {"tripled": true, "attachment": "headphones"},
		"hard_worker": {"day_atk": 2}})
	_check("Tripled plus Echo stacks its Credit effects", _attacks(layered, "hard_worker"), 27)
	_check("attack boost grows once per tick through stacked Credit", _scored(layered, "hard_worker"), 330)


func _random_boards() -> void:
	print("random")
	var ids: Array = CardDB.cards().keys()
	var policy_ids: Array = CardDB.policies().keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var best := 0
	var best_board: Array = []
	for i in 400:
		var board: Array = []
		var used := 0
		while used < 8:
			var id: String = ids[rng.randi_range(0, ids.size() - 1)]
			var size := int(CardDB.cards()[id].size)
			if used + size > 8:
				break
			board.append(id)
			used += size
		var r := _fight(board, {"seed": i, "reserves": ["meal_prepper", "mute_mona"],
				"policies": [policy_ids[i % policy_ids.size()]]})
		if r.total > best:
			best = r.total
			best_board = board
	print("best of 400 random boards: %d %s" % [best, best_board])
