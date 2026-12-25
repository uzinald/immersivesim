extends SceneTree
## Headless checks for the card minigame's fight simulation.

const CardDB := preload("res://minigame/data/card_db.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")

var _failures := 0
var _uid := 0


func _init() -> void:
	_basics()
	_credit()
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
	_check("per empty slot", short.total, 270)
	var floor_case := _fight(["last_one"], {"last_one": {"attachment": "standing_desk"}})
	_check("0.25s floor", floor_case.frames[0].units.values()[0].timer, 0.25)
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
	_check("echo credits twice", _attacks(_fight(["great_job_boss", "printer"],
			{"printer": {"attachment": "headphones"}}), "printer"), 16) # 10 own + 3 x 2
	var tripled := _fight(["team_lead", "hard_worker"], {"team_lead": {"tripled": true}})
	_check("tripled credits twice", _attacks(tripled, "hard_worker"), 27)
	var poster := _fight(["linkedin_poster", "hard_worker"])
	_check("promoted poster credits", _attacks(poster, "hard_worker") > 15, true)
	_check("mutual credit ends", _fight(["my_idea_vp", "my_idea_vp", "my_idea_vp"]).total > 0, true)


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
	_check("leftovers once", _fight(["leftovers", "office_goblin"]).events.filter(
			func(e: Dictionary) -> bool: return e.text == "Eats").size(), 1)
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
	var shift := _fight(["hard_worker"], {"globals": {"rush": true}})
	_check("rush is 20s", _attacks(shift, "hard_worker"), 10)
	_check("window client", _fight(["hard_worker"], {"globals": {"twist": "edges_half"}}).total, 30)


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
	_check("attack boost applies through the stacked Credit chain", _scored(layered, "hard_worker"), 498)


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
