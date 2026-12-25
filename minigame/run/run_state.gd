extends RefCounted
## One workday: binder, shops, six rounds and money. Holds no nodes, so it can be tested
## headlessly. In sandbox mode cards are free and fights don't advance the day.

const CardDB := preload("res://minigame/data/card_db.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")

enum Phase { BINDER, STARTER_PICK, SHOP, PREP, REVIEW, RESULT }

var cfg: Dictionary = CardDB.config()
var rng := RandomNumberGenerator.new()
var phase := Phase.BINDER
var sandbox := false
var rank := 1
var binder: Array = [] # ids of minions, policies and consumables
var board: Array = [] # one entry per slot: an instance (repeated for big cards) or null
var reserves: Array = []
var pocket: Array = [] # consumable ids
var policies: Array = []
var globals := {}
var offers: Array = [] # {section, id, sold}; section is "cards" or "extras"
var rerolls := {"cards": 0, "extras": 0} # per section, reset every shop
var money := 0
var round_index := 0 # 0 to 5
var scores: Array = []
var shops_done := 0
var next_uid := 1
var last_added := 0 # uid that the latest add_minion() created or merged into
var invites: Array = [] # {dept, block}; this shop's calendar, empty once one is picked
var event_choices: Array = [] # ids of break events on offer, empty once one is picked
var starter_bundles: Array = [] # three size/rarity-budgeted opening choices
var event_rounds_for_day: Array = [] # variable break timing, selected once per day
var _hiring_chain_depth := 0
var dept := "general" # whose candidates this shop sells
var block := "normal" # key into cfg.blocks for the next fight

## Which abilities put a card in a department's shop.
const STARTER_POWER_BUDGET := 5.0
const STARTER_POWER_RARITY := {"C": 1.0, "R": 1.65, "E": 2.6, "L": 4.0}
const STARTER_MAX_CARDS := 6

const DEPARTMENTS := {
	"management": ["credit", "steals_credit", "atk_when_credited", "base_highest_exec", "atk_if_only_exec"],
	"records": ["forms", "take_forms", "pass_forms_left", "shred", "double_forms", "deadline_forms"],
	"breakroom": ["snack", "snack_per_tribe", "eat", "leftovers", "atk_on_eat", "snack_on_fix"],
	"it": ["fix", "fix_or_haste", "jam_self", "cant_jam", "jam_random_start", "jam_bonus_all"],
	"scheduling": ["match_timer", "meeting", "haste", "runs_in_meeting", "end_meetings", "meeting_rate", "fire_drill", "reply_all"],
	"hr": ["burnout", "handover", "promote", "onboarding", "overtime", "hiring", "all_atk_per_burned", "copy_burned_left"],
}


func _init(run_seed := 0) -> void:
	if run_seed == 0:
		rng.randomize()
	else:
		rng.seed = run_seed
	board.resize(int(cfg.board_slots))
	binder = CardDB.cards().keys() + CardDB.policies().keys() + CardDB.consumables().keys()


static func kind_of(id: String) -> String:
	if CardDB.cards().has(id):
		return "minion"
	return "policy" if CardDB.policies().has(id) else "consumable"


static func info(id: String) -> Dictionary:
	match kind_of(id):
		"minion":
			return CardDB.cards()[id]
		"policy":
			return CardDB.policies()[id]
	return CardDB.consumables()[id]


func base_price(id: String) -> int:
	var data := info(id)
	return int(cfg.rarity_cost[data.rarity]) if kind_of(id) == "minion" else int(data.cost)


## What the shop asks now, after any Onboarding Buddy discount.
func price(id: String) -> int:
	var off := int(globals.get("discount", 0)) if kind_of(id) == "minion" else 0
	return maxi(base_price(id) - off, 0)


func sell_price(id: String) -> int:
	return ceili(base_price(id) / 2.0)


## A Tripled minion is worth all three copies.
func sell_value(uid: int) -> int:
	var inst := find(uid)
	return ceili(base_price(inst.id) * (3 if inst.tripled else 1) / 2.0)


# --- day flow ---------------------------------------------------------------

func binder_minimum() -> int:
	var collection := CardDB.cards().size() + CardDB.policies().size() + CardDB.consumables().size()
	return mini(int(cfg.binder_min), collection)


func start_day(chosen: Array) -> bool:
	if chosen.size() < binder_minimum():
		return false
	binder = chosen.duplicate()
	money = int(cfg.start_money)
	starter_bundles = []
	_make_starter_bundles()
	var possible_breaks := _shuffled([1, 2, 3, 4, 5])
	event_rounds_for_day = possible_breaks.slice(0, rng.randi_range(2, 3))
	event_rounds_for_day.sort()
	var consumables := binder.filter(func(id: String) -> bool: return kind_of(id) == "consumable")
	if not consumables.is_empty():
		pocket.append(consumables[rng.randi_range(0, consumables.size() - 1)])
	if starter_bundles.is_empty():
		phase = Phase.SHOP
		_open_shop()
	else:
		phase = Phase.STARTER_PICK
	return true


## Opening bundle strength is based on card size and rarity, not simulated win rate.
func starter_card_power(id: String) -> float:
	var data: Dictionary = info(id)
	return float(data.get("size", 1)) * float(STARTER_POWER_RARITY.get(str(data.get("rarity", "C")), 1.0))


func starter_bundle_power(bundle: Array) -> float:
	var power := 0.0
	for id: String in bundle:
		power += starter_card_power(id)
	return power


func _make_starter_bundles() -> void:
	starter_bundles = []
	var pool := binder.filter(func(id: String) -> bool:
		return kind_of(id) == "minion" and _unlocked(id))
	if pool.is_empty():
		return
	for option in 3:
		var bundle := _make_starter_bundle(pool)
		var attempts := 0
		while starter_bundles.has(bundle) and attempts < 8:
			bundle = _make_starter_bundle(pool)
			attempts += 1
		starter_bundles.append(bundle)


func _make_starter_bundle(pool: Array) -> Array:
	var candidates := pool.duplicate()
	var bundle: Array = []
	var target := STARTER_POWER_BUDGET + rng.randf_range(-0.45, 0.45)
	var power := 0.0
	while not candidates.is_empty() and bundle.size() < STARTER_MAX_CARDS:
		var remaining := target - power
		var fitting := candidates.filter(func(id: String) -> bool:
			return starter_card_power(id) <= remaining + 0.7)
		if fitting.is_empty():
			break
		var pick := _weighted(fitting)
		bundle.append(pick)
		candidates.erase(pick)
		power += starter_card_power(pick)
		if power >= target * 0.88:
			break
	if bundle.is_empty():
		var fallback := pool.duplicate()
		fallback.sort_custom(func(a: String, b: String) -> bool:
			return starter_card_power(a) < starter_card_power(b))
		bundle.append(fallback[0])
	return bundle


func choose_starter_bundle(index: int) -> bool:
	if phase != Phase.STARTER_PICK or index < 0 or index >= starter_bundles.size():
		return false
	var chosen: Array = starter_bundles[index].duplicate()
	for id: String in chosen:
		if not obtain_minion(id):
			return false
	starter_bundles = []
	phase = Phase.SHOP
	_open_shop()
	return true


func start_sandbox() -> void:
	sandbox = true
	phase = Phase.PREP


func leave_shop() -> void:
	invites = []
	event_choices = []
	shops_done += 1
	phase = Phase.PREP


## The listed quota for a round; without an index, this round's, adjusted for the block picked.
func quota(index := -1) -> int:
	var base: float = cfg.quotas[round_index if index < 0 else index]
	if index < 0:
		base *= float(cfg.blocks[block].quota)
	return roundi(base * (1.0 + float(cfg.rank_quota_step) * (rank - 1)))


func total_quota() -> int:
	var sum := 0
	for i in cfg.quotas.size():
		sum += quota(i)
	return sum


func day_score() -> int:
	return scores.reduce(func(a: int, b: int) -> int: return a + b, 0)


func rating() -> String:
	var share := float(day_score()) / total_quota()
	for entry: Array in cfg.ratings:
		if share >= entry[1]:
			return entry[0]
	return "D"


## Runs the fight and settles the round. Returns the simulation result for playback.
func fight() -> Dictionary:
	var result: Dictionary = FightSim.new().simulate({
		"board": board, "reserves": reserves, "policies": policies, "globals": globals,
		"seed": rng.randi()})
	for inst: Dictionary in minions():
		if result.day.has(inst.uid):
			for key: String in ["day_atk", "day_attacks", "promoted", "gained"]:
				inst[key] = result.day[inst.uid][key]
	for inst: Dictionary in minions():
		inst.mods = {}
	globals.erase("birthday")
	globals.erase("twist")
	globals.erase("rush")
	globals.erase("overtime_voucher")
	if sandbox:
		result["quota"] = 0
		result["income"] = 0
		return result
	var made: int = result.total
	var goal := quota()
	scores.append(made)
	var income := int(cfg.round_income)
	if made > goal:
		income += mini(int(floor((float(made) / goal - 1.0) / float(cfg.over_quota_step) + 0.0001)),
				int(cfg.over_quota_max))
	if "performance_bonus" in policies and made >= goal * 1.5:
		income += 3
	var extra_pay := int(globals.get("round_pay", 0))
	income += extra_pay
	if made >= goal:
		income += int(cfg.blocks[block].pay)
	money += income
	result["extra_pay"] = extra_pay
	result["quota"] = goal
	result["income"] = income
	phase = Phase.REVIEW
	return result


## Leaves the payday screen: a shop follows every round, and lunch adds money before the fourth.
func finish_round() -> void:
	if phase != Phase.REVIEW:
		return
	if round_index >= cfg.quotas.size() - 1:
		phase = Phase.RESULT
		return
	round_index += 1
	if round_index == 3:
		money += int(cfg.lunch_money)
	_open_shop()


func _unlocked(id: String) -> bool:
	return kind_of(id) != "minion" or rank >= int(cfg.rarity_min_rank[info(id).rarity])


func _weighted(ids: Array) -> String:
	var weights: Array = ids.map(func(id: String) -> float:
		return float(cfg.rarity_weight[info(id).rarity]) if kind_of(id) == "minion" else float(cfg.rarity_weight.R))
	var sum: float = weights.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	var roll := rng.randf() * sum
	for i in ids.size():
		roll -= weights[i]
		if roll <= 0.0:
			return ids[i]
	return ids.back()


func _open_shop() -> void:
	phase = Phase.SHOP
	rerolls = {"cards": 0, "extras": 0}
	offers = []
	dept = "general"
	block = "normal"
	_make_calendar()
	_roll_section("cards")
	_roll_section("extras")


## Replaces one section's offers: three minions, or one policy and one consumable.
func _roll_section(section: String) -> void:
	var fresh: Array = []
	if section == "cards":
		var minion_ids := binder.filter(func(id: String) -> bool: return kind_of(id) == "minion" and _unlocked(id))
		var from_dept := minion_ids.filter(func(id: String) -> bool: return in_department(id, dept))
		if not from_dept.is_empty():
			minion_ids = from_dept
		for i in int(cfg.shop_cards):
			if not minion_ids.is_empty():
				fresh.append({"section": section, "id": _weighted(minion_ids), "sold": false})
	else:
		for kind: String in ["policy", "consumable"]:
			var pool := binder.filter(func(id: String) -> bool: return kind_of(id) == kind and not id in policies)
			if not pool.is_empty():
				fresh.append({"section": section, "id": pool[rng.randi_range(0, pool.size() - 1)], "sold": false})
	var others := offers.filter(func(o: Dictionary) -> bool: return o.section != section)
	offers = fresh + others if section == "cards" else others + fresh


static func in_department(id: String, which: String) -> bool:
	if which == "general":
		return true
	return CardDB.cards()[id].abilities.any(func(a: Dictionary) -> bool: return a.type in DEPARTMENTS[which])


func _shuffled(list: Array) -> Array:
	var left := list.duplicate()
	var out: Array = []
	while not left.is_empty():
		out.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return out


## Three invites, each a department to hire from and a kind of work block. One block is always normal.
func _make_calendar() -> void:
	var departments := _shuffled(DEPARTMENTS.keys())
	var blocks := _shuffled(cfg.blocks.keys().filter(func(k: String) -> bool: return k != "normal"))
	invites = [{"dept": "general", "block": "normal"}, {"dept": departments[0], "block": blocks[0]},
			{"dept": departments[1], "block": blocks[1]}]
	event_choices = []
	if round_index in event_rounds_for_day:
		event_choices = _shuffled(["interview", "training", "cross_training", "lost_found", "expenses"]).slice(0, 3)


func choose_invite(index: int) -> void:
	if index >= invites.size():
		return
	var invite: Dictionary = invites[index]
	invites = []
	dept = invite.dept
	block = invite.block
	if block == "rush":
		globals["rush"] = true
	elif block == "overtime":
		globals["overtime_voucher"] = true
	elif block in ["edges_half", "center_half", "slow_start"]:
		globals["twist"] = block
	if dept != "general":
		_roll_section("cards")


## Takes a break event. Interview swaps the choices for three candidates ("hire:<id>").
func choose_event(index: int) -> void:
	if index >= event_choices.size():
		return
	var id: String = event_choices[index]
	event_choices = []
	if id.begins_with("hire:"):
		obtain_minion(id.trim_prefix("hire:"))
		return
	match id:
		"interview":
			var pool := binder.filter(func(c: String) -> bool:
				return kind_of(c) == "minion" and _unlocked(c) and info(c).rarity != "L")
			for i in 3:
				if not pool.is_empty():
					var pick := _weighted(pool)
					pool.erase(pick)
					event_choices.append("hire:" + pick)
		"training":
			_pocket_add("training_manual")
		"cross_training":
			_pocket_add(["megaphone", "meeting_agenda"][rng.randi_range(0, 1)])
		"lost_found":
			var all: Array = CardDB.consumables().keys()
			for i in 2:
				_pocket_add(all[rng.randi_range(0, all.size() - 1)])
		"expenses":
			money += 5


func _pocket_add(id: String) -> void:
	if pocket.size() < int(cfg.pocket_slots):
		pocket.append(id)


func reroll_cost(section: String) -> int:
	return int(cfg.reroll_cost) + int(cfg.reroll_step) * int(rerolls[section])


func reroll(section: String) -> bool:
	var cost := reroll_cost(section)
	if phase != Phase.SHOP or money < cost:
		return false
	money -= cost
	rerolls[section] += 1
	_roll_section(section)
	return true


func buy(index: int) -> bool:
	if index < 0 or index >= offers.size():
		return false
	var offer: Dictionary = offers[index]
	var cost := price(offer.id)
	if offer.sold or money < cost:
		return false
	match kind_of(offer.id):
		"minion":
			if not obtain_minion(offer.id):
				return false
			globals.erase("discount")
		"policy":
			if not add_policy(offer.id):
				return false
		"consumable":
			if pocket.size() >= int(cfg.pocket_slots):
				return false
			pocket.append(offer.id)
	money -= cost
	offer.sold = true
	return true


## Runs a newly hired minion's Hiring Bonus.
func hiring_bonus(id: String) -> void:
	for a: Dictionary in CardDB.cards()[id].abilities:
		if a.type != "hiring":
			continue
		var times := 2 if globals.get("referral", false) else 1
		globals.erase("referral")
		for i in times:
			if a.give == "recruit":
				_recruit()
			else:
				globals[a.give] = int(globals.get(a.give, 0)) + int(a.n)


## Adds a minion from any source and runs its Hiring Bonus exactly once.
func obtain_minion(id: String) -> bool:
	if not add_minion(id):
		return false
	var obtained_uid := last_added
	if _hiring_chain_depth < 8:
		_hiring_chain_depth += 1
		hiring_bonus(id)
		_hiring_chain_depth -= 1
	last_added = obtained_uid
	return true


func _recruit() -> void:
	var fits := func(id: String) -> bool:
		return kind_of(id) == "minion" and int(info(id).size) == 1 and info(id).rarity == "C"
	var pool := binder.filter(fits)
	if pool.is_empty():
		pool = CardDB.cards().keys().filter(fits)
	obtain_minion(pool[rng.randi_range(0, pool.size() - 1)])


# --- cards ------------------------------------------------------------------

## Every minion the player owns, board first, each once.
func minions() -> Array:
	var out: Array = []
	for inst: Variant in board + reserves:
		if inst != null and not out.any(func(o: Dictionary) -> bool: return o.uid == inst.uid):
			out.append(inst)
	return out


func find(uid: int) -> Dictionary:
	for inst: Dictionary in minions():
		if inst.uid == uid:
			return inst
	return {}


static func size_of(inst: Dictionary) -> int:
	return int(CardDB.cards()[inst.id].size)


func board_slot(uid: int) -> int:
	for i in board.size():
		if board[i] != null and board[i].uid == uid:
			return i
	return -1


func reserve_used() -> int:
	return reserves.reduce(func(sum: int, i: Dictionary) -> int: return sum + size_of(i), 0)


## Adds a copy. A third copy of a Triplets card merges with the other two instead.
func add_minion(id: String) -> bool:
	if _merge_triplet(id):
		return true
	var inst := CardDB.new_instance(id, next_uid)
	if reserve_used() + size_of(inst) <= int(cfg.reserve_slots):
		reserves.append(inst)
	else:
		var free := _free_run(size_of(inst))
		if free < 0:
			return false
		_put(inst, free)
	last_added = next_uid
	next_uid += 1
	return true


## The survivor is the first copy (board before reserves) and keeps the others' day bonuses.
func _merge_triplet(id: String) -> bool:
	if not CardDB.cards()[id].has("triple"):
		return false
	var copies := minions().filter(func(i: Dictionary) -> bool: return i.id == id and not i.tripled)
	if copies.size() < 2:
		return false
	var kept: Dictionary = copies[0]
	var other: Dictionary = copies[1]
	_remove(other)
	kept.tripled = true
	for key: String in ["day_atk", "gained"]:
		kept[key] += other[key]
	kept.day_attacks = maxi(kept.day_attacks, other.day_attacks)
	kept.promoted = kept.promoted or other.promoted
	kept.pip = kept.pip or other.pip
	if kept.attachment == "":
		kept.attachment = other.attachment
	kept.mods.merge(other.mods)
	last_added = kept.uid
	return true


func add_policy(id: String) -> bool:
	if id in policies or policies.size() >= int(cfg.policy_slots):
		return false
	policies.append(id)
	return true


func _free_run(size: int) -> int:
	for start in board.size() - size + 1:
		if range(size).all(func(k: int) -> bool: return board[start + k] == null):
			return start
	return -1


func _put(inst: Dictionary, slot: int) -> void:
	for k in size_of(inst):
		board[slot + k] = inst


func _remove(inst: Dictionary) -> void:
	for i in board.size():
		if board[i] != null and board[i].uid == inst.uid:
			board[i] = null
	for i in reserves.size():
		if reserves[i].uid == inst.uid:
			reserves.remove_at(i)
			return


## Puts a minion on the board starting at slot. A same-size card there swaps places with it;
## otherwise the others slide along to make room.
func move_to_board(uid: int, slot: int) -> bool:
	var inst := find(uid)
	if inst.is_empty():
		return false
	var size := size_of(inst)
	slot = clampi(slot, 0, board.size() - size)
	var from := board_slot(uid)
	var others: Array = []
	for other: Dictionary in minions():
		if other.uid != uid and board_slot(other.uid) >= 0:
			others.append([board_slot(other.uid), other])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if others.reduce(func(sum: int, o: Array) -> int: return sum + size_of(o[1]), size) > board.size():
		return false
	var target: Variant = board[slot]
	if target != null and target.uid != uid and size_of(target) == size:
		var there := board_slot(target.uid)
		_remove(target)
		_remove(inst)
		_put(inst, there)
		if from >= 0:
			_put(target, from)
		else:
			reserves.append(target)
		return true
	# Slide: cards left of the drop keep left of it, the rest right of it.
	var left: Array = others.filter(func(o: Array) -> bool: return o[0] < slot)
	var right: Array = others.filter(func(o: Array) -> bool: return o[0] >= slot)
	_remove(inst)
	board.fill(null)
	var room := board.size() - size
	for o: Array in right:
		room -= size_of(o[1])
	var left_width: int = left.reduce(func(sum: int, o: Array) -> int: return sum + size_of(o[1]), 0)
	# The dropped card starts at slot, unless its neighbours force it over.
	var at := clampi(slot, left_width, maxi(room, left_width))
	var limit := at
	for i in range(left.size() - 1, -1, -1):
		var start := mini(left[i][0], limit - size_of(left[i][1]))
		left[i][0] = start
		limit = start
	var edge := 0
	for o: Array in left:
		var start := maxi(o[0], edge)
		_put(o[1], start)
		edge = start + size_of(o[1])
	_put(inst, at)
	var after := at + size
	var end := board.size()
	for i in range(right.size() - 1, -1, -1):
		var start := mini(right[i][0], end - size_of(right[i][1]))
		right[i][0] = start
		end = start
	for o: Array in right:
		var start := maxi(o[0], after)
		_put(o[1], start)
		after = start + size_of(o[1])
	return true


func move_to_reserves(uid: int) -> bool:
	var inst := find(uid)
	if inst.is_empty() or board_slot(uid) < 0:
		return false
	if reserve_used() + size_of(inst) > int(cfg.reserve_slots):
		return false
	_remove(inst)
	reserves.append(inst)
	return true


## What a minion would hand over if sold now; 0 when it has no Handover.
func handover_amount(uid: int) -> int:
	var inst := find(uid)
	for a: Dictionary in CardDB.card(inst).abilities:
		if a.type == "handover":
			return int(inst.gained) if a.give == "gained" else int(CardDB.card(inst).atk + inst.day_atk)
	return 0


func sell(uid: int, heir := 0) -> bool:
	var inst := find(uid)
	if inst.is_empty():
		return false
	var amount := handover_amount(uid)
	var value := sell_value(uid)
	var target := find(heir)
	_remove(inst)
	if not target.is_empty() and heir != uid:
		target.day_atk += amount
	if not sandbox:
		money += value
	return true


func sell_policy(id: String) -> void:
	if id in policies:
		policies.erase(id)
		if not sandbox:
			money += sell_price(id)


## Uses the pocket consumable at index on a minion, or on uid 0 for those without a target.
func use_consumable(index: int, targets: Array = []) -> bool:
	var id: String = pocket[index]
	var data: Dictionary = CardDB.consumables()[id]
	var needed := 0 if data.target == "none" else 1
	if targets.size() != needed:
		return false
	var inst: Dictionary = find(targets[0]) if needed > 0 else {}
	if needed > 0 and inst.is_empty():
		return false
	match id:
		"birthday_cake":
			globals["birthday"] = true
		"overtime_voucher":
			globals["overtime_voucher"] = true
		"retreat":
			globals["retreat"] = true
		"referral":
			globals["referral"] = true
		"headhunter":
			if not info(inst.id).rarity in ["C", "R"] or not obtain_minion(inst.id):
				return false
		"training_manual":
			inst.day_atk += 5
		"pip":
			inst.pip = true
		"sticky_note":
			inst.mods["sticky"] = true
		"energy_drink":
			inst.mods["energy"] = true
		"out_of_office":
			inst.mods["out"] = true
		"meeting_agenda":
			inst.mods["echo"] = true
		_:
			inst.attachment = id
	pocket.remove_at(index)
	return true
