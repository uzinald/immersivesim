extends RefCounted
## Three openings with a working interaction and room to take the team in a new direction.

const CardDB := preload("res://minigame/data/card_db.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")
const RARITY_POWER := {"C": 1.0, "R": 1.65, "E": 2.6, "L": 4.0}
const MIN_POWER := 3.5
const MAX_POWER := 6.5
const MIN_SCORE := 105
const MAX_SCORE := 205

# Order matters. Keep the enabler and its recipient together when adding other hires.
const PAIRS := [
	["team_lead", "employee_month"],
	["triplicate_clerk", "dave"],
	["carbon_copy", "shredder"],
	["donut_bringer", "office_goblin"],
	["donut_bringer", "coffee_addict"],
	["microwave", "bella"],
	["printer", "it_guy"],
	["quick_sync", "muncher_mia"],
	["unpaid_intern", "hr_rep"],
	["new_girl", "mute_button"],
	["hole_punch", "shredder"],
	["eager_temp", "night_owl"],
	["consultant", "time_clock"],
	["triple_monitor", "consultant"],
	["quick_sync", "hard_stop"],
	["calendar_wizard", "bella"],
]


static func _cost(id: String) -> float:
	var card: Dictionary = CardDB.cards()[id]
	return float(card.size) * float(RARITY_POWER[card.rarity])


static func power(bundle: Array) -> float:
	var value := 0.0
	for id: String in bundle:
		value += _cost(id)
	return value


static func generate(rng: RandomNumberGenerator, allowed: Array) -> Array:
	var pairs := PAIRS.filter(func(p: Array) -> bool: return p[0] in allowed and p[1] in allowed)
	# Days with few of the listed pairs pair up whatever the departments offer.
	var spare := allowed.duplicate()
	while pairs.size() < 3 and spare.size() >= 2:
		var pair := []
		for i in 2:
			pair.append(spare.pop_at(rng.randi_range(0, spare.size() - 1)))
		pairs.append(pair)
	var bundles := []
	while bundles.size() < 3 and not pairs.is_empty():
		var pair: Array = pairs.pop_at(rng.randi_range(0, pairs.size() - 1))
		var bundle := pair.duplicate()
		_fill(bundle, rng, MIN_POWER, allowed)
		var score := _score(bundle)
		# A low immediate score (e.g. Burnout) can afford one more hire. Try each pair
		# at most once, reserving enough choices even after future changes to card stats.
		if score < MIN_SCORE and power(bundle) + 1.0 <= MAX_POWER:
			_fill(bundle, rng, power(bundle) + 1.0, allowed)
			score = _score(bundle)
		if (score >= MIN_SCORE and score <= MAX_SCORE) or pairs.size() < 3 - bundles.size():
			bundles.append(bundle)
	return bundles


static func _fill(bundle: Array, rng: RandomNumberGenerator, target: float, allowed: Array) -> void:
	var spent := power(bundle)
	var pool := allowed.duplicate()
	while spent < target and not pool.is_empty():
		var id: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		var card: Dictionary = CardDB.cards()[id]
		# Reserve-only/passive cards and Recruiter's unknown extra hire cannot be scored here.
		if id in bundle or card.atk == 0 or id == "recruiter":
			continue
		var cost := _cost(id)
		if spent + cost <= MAX_POWER:
			bundle.append(id)
			spent += cost


static func _score(bundle: Array) -> int:
	var board := []
	var globals := {}
	for id: String in bundle:
		var inst := CardDB.new_instance(id, board.size() + 1)
		for slot in int(CardDB.cards()[id].size):
			board.append(inst)
		for effect: Dictionary in CardDB.cards()[id].abilities:
			if effect.type == "hiring" and effect.give == "snacks":
				globals["snacks"] = int(globals.get("snacks", 0)) + int(effect.n)
	board.resize(int(CardDB.config().board_slots))
	var sim := FightSim.new()
	sim.record = false
	return sim.simulate({"board": board, "globals": globals}).total
