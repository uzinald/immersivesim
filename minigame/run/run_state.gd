extends RefCounted
## One workday: eight assignments, recruiting and payday. Holds no nodes, so it can be tested
## headlessly. In sandbox mode cards are free and fights don't advance the day.

const CardDB := preload("res://minigame/data/card_db.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")

const Starters := preload("res://minigame/run/starter_bundles.gd")

enum Phase { START, STARTER_PICK, SHOP, PREP, REVIEW, RESULT }

var cfg: Dictionary = CardDB.config()
var rng := RandomNumberGenerator.new()
var phase := Phase.START
var sandbox := false
var rank := 1
var board: Array = [] # one entry per slot: an instance (repeated for big cards) or null
var reserves: Array = []
var pocket: Array = [] # consumable ids
var policies: Array = []
var globals := {}
var offers: Array = [] # {section, id, sold}; section is "cards" or "extras"
var rerolls := {"cards": 0, "extras": 0} # per section, reset every shop
var money := 0
var round_index := 0 # 0 to 7
var scores: Array = []
var shops_done := 0
var next_uid := 1
var last_added := 0 # uid that the latest add_minion() created or merged into
var event_choices: Array = [] # Either a text action or an action:card_id pair.
var event_title := ""
var choice_error := ""
var starter_bundles: Array = []
var stops: Array = []
var blocks: Array = []
var block := "normal"
var markets: Array = []
var market := ""
var pinned := ""
var reserved := ""
var borrowed := ""
var transfer_ready := false
var rival_won := false
var rival_reward := false
var objective := ""
var taken := {}
var payouts := 0
var _hiring_chain_depth := 0
var depts: Array = [] # departments in today's pool, besides neutral cards
var queue: Array = [] # steps left before this hour's shop
var building := false # true until this hour's shop opens
var hour_shop := "general"
var interrupts := {} # hour index -> event id
var used_events := {}
var memos: Array = []
var triple_pending := ""
var flags := {} # this hour's one-off rules: stretch, bet, volunteer, crunch, locked, goal, vendor, keyword
var exit_double := false
var next_double := false # Severance Sam: the next Handover counts twice
var legacy := {} # desk -> atk left behind by whoever was sold from it


func _init(run_seed := 0) -> void:
	if run_seed == 0:
		rng.randomize()
	else:
		rng.seed = run_seed
	board.resize(int(cfg.board_slots))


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
	return ceili(base_price(inst.id) * copies_in(inst) / 2.0)


# --- day flow ---------------------------------------------------------------

func start_day() -> bool:
	if phase != Phase.START:
		return false
	money = int(cfg.start_money)
	stops = ["shop", "shop", "memo", "rival", "lunch", "memo", "shop", "final"]
	depts = _shuffled(cfg.departments.keys()).slice(0, int(cfg.active_departments))
	var hours := _shuffled([1, 2, 5, 6])
	var events := _shuffled(["fire_drill", "printer_outage", "surprise_meeting", "birthday", "temp_agency"])
	interrupts = {hours[0]: events[0], hours[1]: events[1]}
	# Assignments are scheduled before the player sees a single offer.
	var twists := _shuffled(cfg.blocks.keys().filter(func(id: String) -> bool: return id not in ["normal", "rival"]))
	blocks = ["normal", twists[0], twists[1], "rival", "normal", twists[2], twists[3], "normal"]
	starter_bundles = Starters.generate(rng, pool_of(CardDB.cards()))
	_pocket_add(_uniform(pool_of(CardDB.consumables())))
	phase = Phase.STARTER_PICK
	return true


## Ids from a collection that today's departments allow.
func pool_of(collection: Dictionary) -> Array:
	return available(collection).filter(func(id: String) -> bool:
		var mine: Array = collection[id].get("depts", [])
		return sandbox or mine.is_empty() or mine.any(func(d: String) -> bool: return d in depts))


func _uniform(ids: Array) -> String:
	return "" if ids.is_empty() else ids[rng.randi_range(0, ids.size() - 1)]


func choose_starter_bundle(index: int) -> bool:
	if phase != Phase.STARTER_PICK or index < 0 or index >= starter_bundles.size():
		return false
	for id: String in starter_bundles[index]:
		obtain_minion(id)
	starter_bundles.clear()
	_begin_hour()
	return true


func start_sandbox() -> void:
	sandbox = true
	phase = Phase.PREP


func leave_shop() -> void:
	if phase != Phase.SHOP or not event_choices.is_empty():
		return
	shops_done += 1
	exit_double = false
	offers.clear()
	phase = Phase.PREP
	if stops[round_index] == "final":
		_ask("Final assignment", ["early", "late"])


func goal_for(index: int) -> int:
	var eased: float = flags.get("goal", 1.0) if index == round_index else 1.0
	return roundi(eased * float(cfg.quotas[index]) * float(cfg.blocks[block if blocks.is_empty() else blocks[index]].quota)
			* (1.0 + float(cfg.rank_quota_step) * (rank - 1)))


func quota(index := -1) -> int:
	if index < 0:
		return goal_for(round_index)
	return roundi(float(cfg.quotas[index]) * (1.0 + float(cfg.rank_quota_step) * (rank - 1)))


func next_rating() -> String:
	var next := "S earned"
	for entry: Array in cfg.ratings:
		var need := ceili(total_quota() * float(entry[1])) - day_score()
		if need <= 0:
			break
		next = "%d to %s" % [need, entry[0]]
	return next


func duration() -> int:
	var seconds := int(cfg.fight_seconds)
	if globals.get("rush", false):
		seconds -= 10
	if globals.get("overtime_voucher", false):
		seconds += int(cfg.overtime_voucher_seconds)
	return seconds + (5 if "long_day" in memos else 0)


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
	if not event_choices.is_empty() or (not sandbox and phase != Phase.PREP):
		return {}
	var result: Dictionary = FightSim.new().simulate({
		"board": fight_board(), "money": money, "reserves": reserves, "policies": policies, "globals": globals,
		"seed": rng.randi()})
	for inst: Dictionary in minions():
		if result.day.has(inst.uid):
			for key: String in ["day_atk", "day_attacks", "promoted", "gained", "burned_today"]:
				if result.day[inst.uid].has(key):
					inst[key] = result.day[inst.uid][key]
	for inst: Dictionary in minions():
		inst.mods = {}
		inst["fights"] = int(inst.get("fights", 0)) + 1
	for key: String in ["crunch", "printer", "late_start", "fridge"]:
		globals.erase(key)
	for inst: Dictionary in minions():
		if inst.get("temp", false):
			_remove(inst)
			_return_copies(inst.id)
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
	var base := quota(round_index)
	var credited := roundi(float(made) * base / goal)
	var bonus := 0
	if is_final():
		var window: int = result.early_damage if objective == "early" else result.late_damage
		var target := 35 if objective == "early" else 45
		result["window"] = window
		if made > 0 and window * 100 >= made * target:
			bonus = roundi(base * 0.15)
	scores.append(credited + bonus)
	result["progress"] = scores.back()
	result["bonus"] = bonus
	result["quota"] = goal
	result["pay"] = {}
	if not is_final():
		var pay: Dictionary = result.pay
		pay["Salary"] = int(cfg.round_income)
		var steps := floori((float(made) / goal - 1.0) / float(cfg.over_quota_step) + 0.0001)
		if steps > 0:
			pay["Over quota"] = mini(steps, int(cfg.over_quota_max))
		if "performance_bonus" in policies and made * 2 >= goal * 3 and payouts < 3:
			pay["Performance Bonus"] = 2
			payouts += 1
		if globals.get("round_pay", 0) > 0:
			pay["Accounting"] = globals.round_pay
		if made >= goal and cfg.blocks[block].pay > 0:
			pay["Contract"] = int(cfg.blocks[block].pay)
		if CardDB.tier("sales", int(dept_counts().get("sales", 0))) >= 1:
			pay["Commission"] = 2
		if "budget" in memos:
			pay["Bigger Budget"] = 2
		if flags.get("stretch", false) and made * 4 >= goal * 5:
			pay["Stretch target"] = 6
		if flags.get("bet", false) and made * 10 >= goal * 13:
			pay["Office pool"] = 8
		if flags.get("volunteer", false):
			pay["Volunteer"] = 6
		if flags.get("crunch", false):
			pay["Crunch time"] = pay.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	result["income"] = result.pay.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	money += result.income
	rival_won = block == "rival" and made * 5 >= goal * 8
	flags = {}
	transfer_ready = false
	exit_double = false
	phase = Phase.REVIEW
	return result


func is_final() -> bool:
	return round_index == cfg.quotas.size() - 1


func finish_round() -> void:
	if phase != Phase.REVIEW:
		return
	if is_final():
		phase = Phase.RESULT
		return
	round_index += 1
	_begin_hour()


# The rarity odds are slot shares for this hour; within a rarity, remaining stock decides.
func _odds() -> Dictionary:
	if market == "luxury" and phase == Phase.SHOP:
		if round_index >= 4:
			return cfg.luxury_odds
		var early: Dictionary = cfg.luxury_odds.duplicate()
		early.L = 0
		return early
	return cfg.hour_odds[clampi(round_index, 0, cfg.hour_odds.size() - 1)]


func _weighted(ids: Array) -> String:
	if ids.is_empty():
		return ""
	var odds := _odds()
	var stock := func(id: String) -> int:
		return int(cfg.copies_per_card) if remaining(id) > 0 else 0
	var totals := {}
	for id: String in ids:
		var rarity: String = info(id).get("rarity", "")
		totals[rarity] = int(totals.get(rarity, 0)) + stock.call(id)
	var weights: Array = ids.map(func(id: String) -> float:
		var rarity: String = info(id).get("rarity", "")
		if rarity == "":
			return float(stock.call(id))
		return float(odds[rarity]) * stock.call(id) / float(totals[rarity]))
	var sum: float = weights.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
	if sum <= 0.0:
		return _uniform(ids)
	var roll := rng.randf() * sum
	for i in ids.size():
		roll -= weights[i]
		if roll <= 0.0 and weights[i] > 0.0:
			return ids[i]
	return ids.back()


func _shuffled(list: Array) -> Array:
	var left := list.duplicate()
	var out: Array = []
	while not left.is_empty():
		out.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return out


# --- calendar and choices ---------------------------------------------------

func _reward_items(ids: Array) -> Array:
	var list := []
	for item: String in ids:
		if remaining(item) > 0:
			list.append("gift:" + item)
	return list + ["pass"]


func _begin_hour() -> void:
	phase = Phase.PREP
	building = true
	hour_shop = "general"
	flags = {}
	offers.clear()
	block = blocks[round_index]
	if block == "rush":
		globals["rush"] = true
	elif block == "overtime":
		globals["overtime_voucher"] = true
	elif block in ["edges_half", "center_half", "slow_start"]:
		globals["twist"] = block
	queue = []
	if interrupts.has(round_index):
		queue.append("interrupt")
	if stops[round_index] == "memo":
		queue.append("memo")
	if stops[round_index] == "rival":
		queue.append("rival")
	if stops[round_index] == "lunch":
		money += int(cfg.lunch_money)
		if rival_won:
			queue.append("upgrade")
		queue.append_array(["pivot", "lunch_event"])
	if round_index in [3, 6]:
		queue.append("review")
	queue.append("doors")
	_advance()


## Runs steps until one needs an answer; with none left, the hour's shop opens.
func _advance() -> void:
	while not queue.is_empty():
		_step_hour(queue.pop_front())
		if not event_choices.is_empty():
			return
	building = false
	_open_shop(hour_shop)


func _step_hour(step: String) -> void:
	match step:
		"interrupt":
			_interrupt(interrupts[round_index])
		"memo":
			_memo()
		"rival":
			_ask("The rivals left something", _reward_items(["energy_drink", "meeting_agenda", "birthday_cake"]))
		"upgrade":
			_ask("Rival beaten!", _reward_items(["training_manual", "standing_desk", "retreat"]))
		"pivot":
			_ask("Lunch break  +$%d" % cfg.lunch_money, ["transfer", "specialize", "reorganize"])
		"lunch_event":
			_ask("Over lunch", ["vendor", "potluck_lunch", "pass"])
		"review":
			_review()
		"doors":
			_ask("Where to this hour?", _doors())


func _interrupt(id: String) -> void:
	match id:
		"fire_drill":
			_ask("Fire drill!", ["drill_stay"] + (["drill_pay"] if money >= 2 else []))
		"printer_outage":
			globals["printer"] = true
			money += 4
			_ask("Hang on...", ["ok:printer_outage"])
		"surprise_meeting":
			globals["late_start"] = true
			flags["goal"] = 0.8
			_ask("Hang on...", ["ok:surprise_meeting"])
		"birthday":
			if not _pocket_add("birthday_cake"):
				globals["birthday"] = true
			_ask("Hang on...", ["ok:birthday"])
		"temp_agency":
			var pool := pool_of(CardDB.cards()).filter(func(c: String) -> bool: return info(c).rarity != "L")
			_ask("Temp Agency", _pick_three(pool, "temp") + ["pass"])


## The department you own most of, or "" with none.
func top_dept() -> String:
	var counts := dept_counts()
	var best := ""
	for dept: String in counts:
		if dept in depts and (best == "" or counts[dept] > counts[best]):
			best = dept
	return best


## Different minions per department on the desks.
func dept_counts() -> Dictionary:
	return CardDB.dept_counts(board.slice(0, desks()), policies)


func _memo() -> void:
	var pool := ["all_hands", "budget", "casual_friday", "wide_net", "free_coffee", "free_reroll",
			"third_policy", "referrals", "long_day"].filter(func(m: String) -> bool: return not m in memos)
	var picks := _shuffled(pool).slice(0, 3)
	var dept := top_dept()
	# The second memo answers to what the board is already doing.
	if round_index >= 4 and dept != "":
		picks = ["dept_budget:" + dept, "headcount:" + dept, picks[0]]
	_ask("Company memo", picks.map(func(m: String) -> String: return "memo:" + m))


## One permanent perk for one minion: three pairings to choose from.
func _review() -> void:
	var picks := _shuffled(minions()).slice(0, 3)
	var perks := _shuffled(["echo", "quick", "raise"])
	var list: Array = []
	for i in picks.size():
		list.append("perk:%d:%s" % [picks[i].uid, perks[i]])
	if not list.is_empty():
		_ask("Performance Review", list)


func _give_perk(uid: int, perk: String) -> bool:
	var inst := find(uid)
	if inst.is_empty():
		return false
	match perk:
		"echo":
			inst["learned"] = inst.get("learned", []) + [{"kw": "echo", "type": "echo"}]
		"quick":
			inst.quick += 1
		"raise":
			inst.day_atk += 8
	return true


## Three doors: always one special shop and one event, then a wildcard.
func _doors() -> Array:
	var shops := ["discount", "reroll", "cash"]
	var roll := rng.randf()
	var special: String = "dept:" + _uniform(depts)
	if round_index >= 2 and roll < 0.25:
		special = "luxury"
	elif roll > 0.75:
		special = _uniform(shops)
	var events := ["interview", "lost_found", "exchange", "training", "cross_training", "expenses",
			"exit_interview", "reorg", "job_posting", "poached", "mentorship", "office_pool", "volunteer",
			"crunch", "mystery_fridge"].filter(_event_fits)
	events = _shuffled(events)
	var third: String
	roll = rng.randf()
	if roll < 0.4 and events.size() > 1:
		third = "event:" + events[1]
	elif roll < 0.6:
		third = "stretch"
	else:
		var others := shops.duplicate() + depts.map(func(d: String) -> String: return "dept:" + d)
		if round_index >= 2:
			others.append_array(["luxury", "luxury"])
		others.erase(special)
		third = _uniform(others)
	var list := [special, "event:" + events[0], third]
	return _shuffled(list).map(func(d: String) -> String: return "door:" + d)


func _event_fits(id: String) -> bool:
	if used_events.has(id):
		return false
	match id:
		"training":
			return remaining("training_manual") > 0
		"cross_training":
			return remaining("megaphone") + remaining("meeting_agenda") > 0
		"office_pool":
			return money >= 3
		"reorg", "poached":
			return not minions().is_empty()
		"mentorship":
			return minions().any(func(i: Dictionary) -> bool: return not mentor_options(i.uid).is_empty())
		"exit_interview":
			return minions().size() > 1
	return true


## Keyword abilities a minion's neighbors could teach it.
func mentor_options(uid: int) -> Array:
	var at := board_slot(uid)
	var out := []
	if at < 0:
		return out
	var inst := find(uid)
	var own: Array = CardDB.card(inst).abilities.map(func(a: Dictionary) -> String: return a.type)
	for slot: int in [at - 1, at + size_of(inst)]:
		if slot >= 0 and slot < board.size() and board[slot] != null:
			for a: Dictionary in CardDB.card(board[slot]).abilities:
				if a.has("kw") and not a.type in own and not inst.has("learned"):
					out.append(a)
	return out


func _ask(title: String, choices: Array) -> void:
	event_title = title
	event_choices = choices
	choice_error = ""


func _after_event() -> void:
	event_choices = []
	choice_error = ""
	if triple_pending != "":
		_ask_triple()
	elif building:
		_advance()


## Merging three copies earns a pick of rarer hires.
func _ask_triple() -> void:
	var better: String = {"C": "R", "R": "E", "E": "L", "L": "L"}[triple_pending]
	triple_pending = ""
	var pool := pool_of(CardDB.cards()).filter(func(c: String) -> bool: return info(c).rarity == better)
	var picks := _pick_three(pool, "hire")
	if picks.is_empty():
		_after_event()
	else:
		_ask("Three stars! Pick a bonus", picks + ["pass"])


func _pick_three(pool: Array, prefix: String) -> Array:
	var out := []
	for i in 3:
		if pool.is_empty():
			break
		var pick := _weighted(pool)
		pool.erase(pick)
		out.append(prefix + ":" + pick)
	return out


## What an option shows: its event entry, or the card it offers.
func choice_info(option: String) -> Dictionary:
	var parts := option.split(":")
	var kind := parts[0]
	var out := {"card": "", "uid": 0, "caption": "Choose", "title": "", "text": "", "category": "perk",
			"icon": "bag", "tag": ""}
	match kind:
		"hire", "temp", "gift", "loan", "reserve":
			out.card = parts[1]
			out.caption = {"hire": "Hire free", "temp": "Borrow for one fight", "gift": "Take it",
					"loan": "Borrow", "reserve": "Reserve for $%d" % maxi(0, price(parts[1]) - 3)}[kind]
			return out
		"perk":
			var chosen := find(int(parts[1]))
			if chosen.is_empty():
				return out
			out.card = chosen.id
			out.uid = chosen.uid
			out.caption = {"echo": "Give Echo", "quick": "Attacks 1s sooner", "raise": "+8 atk"}[parts[2]]
			return out
		"reorg", "poach", "mentor":
			var inst := find(int(parts[1]))
			if inst.is_empty():
				return out
			out.card = inst.id
			out.uid = inst.uid
			out.caption = {"reorg": "Swap out", "poach": "Let go for an upgrade", "mentor": "Mentor this one"}[kind]
			return out
		"kw":
			out.merge({"title": parts[1], "text": "Two applicants with %s." % parts[1],
					"category": "break", "icon": "paper", "tag": ""}, true)
			return out
	var id := kind
	var dept := ""
	if kind == "door":
		id = parts[1] if parts[1] != "event" else parts[2]
		dept = parts[2] if parts[1] == "dept" else ""
	elif kind in ["memo", "ok"]:
		id = parts[1]
		dept = parts[2] if parts.size() > 2 else ""
	var entry: Dictionary = CardDB.events()[id]
	out.merge(entry, true)
	out.card = ""
	if dept != "":
		var name: String = cfg.departments[dept]
		for key: String in ["title", "text"]:
			out[key] = str(out[key]).replace("%s", name)
		out.icon = "dept_" + dept
	if kind == "ok":
		out.caption = "Got it"
	return out


func choose_event(index: int) -> bool:
	if index < 0 or index >= event_choices.size():
		return false
	choice_error = ""
	var option: String = event_choices[index]
	var parts := option.split(":")
	var id := parts[1] if parts.size() > 1 else ""
	match parts[0]:
		"door":
			return _enter(parts)
		"early", "late":
			objective = option
		"transfer":
			transfer_ready = true
		"specialize":
			var hires := pool_of(CardDB.cards()).filter(func(c: String) -> bool: return info(c).rarity != "L")
			_ask("Hold a hire", _pick_three(hires, "reserve") + ["pass"])
			return true
		"hire":
			if not obtain_minion(id):
				choice_error = "No room. Sell someone first."
				return false
		"temp":
			if not add_minion(id):
				choice_error = "No room. Sell someone first."
				return false
			find(last_added)["temp"] = true
		"reserve":
			reserved = id
		"reorganize":
			var pool := pool_of(CardDB.policies()).filter(func(p: String) -> bool: return p not in policies)
			_ask("Borrow a policy", _pick_three(pool, "loan") + ["pass"])
			return true
		"loan":
			if not add_policy(id):
				choice_error = "Sell a policy first."
				return false
			borrowed = id
		"gift":
			if not _pocket_add(id):
				choice_error = "Your drawer is full."
				return false
		"drill_stay":
			money += 4
			_shuffle_board()
			flags["locked"] = true
		"drill_pay":
			money -= 2
		"vendor":
			flags["vendor"] = true
		"potluck_lunch":
			if not _potluck():
				choice_error = "Not enough money."
				return false
		"memo":
			if not _adopt_memo(id, parts[2] if parts.size() > 2 else ""):
				return false
		"kw":
			flags["keyword"] = id
		"reorg", "poach":
			if not _swap(int(id), parts[0] == "poach"):
				choice_error = "Nobody to swap them with."
				return false
		"perk":
			if not _give_perk(int(id), parts[2]):
				return false
		"mentor":
			var lessons := mentor_options(int(id))
			if lessons.is_empty():
				return false
			find(int(id))["learned"] = [lessons[0].duplicate(true)]
		"ok", "pass":
			pass
		_:
			return false
	_after_event()
	return true


## Walks through a door: a shop type, a challenge, or an event before the regular shop.
func _enter(parts: PackedStringArray) -> bool:
	match parts[1]:
		"dept":
			hour_shop = "dept:" + parts[2]
		"stretch":
			flags["stretch"] = true
		"event":
			return _event(parts[2])
		_:
			hour_shop = parts[1]
	_after_event()
	return true


func _event(id: String) -> bool:
	match id:
		"interview":
			used_events[id] = true
			var hires := pool_of(CardDB.cards()).filter(func(c: String) -> bool: return info(c).rarity != "L")
			_ask("Pick a free hire", _pick_three(hires, "hire") + ["pass"])
			return true
		"exchange":
			used_events[id] = true
			_ask("Supply Exchange", _pick_three(pool_of(CardDB.consumables()), "gift") + ["pass"])
			return true
		"job_posting":
			used_events[id] = true
			var words := ["Forms", "Snack", "Meeting", "Credit", "Jam", "Burnout", "Haste", "Handover"]
			_ask("Job Posting", _shuffled(words).slice(0, 3).map(
					func(w: String) -> String: return "kw:" + w))
			return true
		"reorg", "poached", "mentorship":
			used_events[id] = true
			var prefix: String = {"reorg": "reorg", "poached": "poach", "mentorship": "mentor"}[id]
			var owned := minions().filter(func(i: Dictionary) -> bool:
				return id != "mentorship" or not mentor_options(i.uid).is_empty())
			var picks := _shuffled(owned).slice(0, 3).map(func(i: Dictionary) -> String: return "%s:%d" % [prefix, i.uid])
			_ask(CardDB.events()[id].title, picks + ["pass"])
			return true
		"lost_found":
			if pocket.size() + 2 > int(cfg.pocket_slots):
				choice_error = "You need two empty drawer spots."
				return false
			for i in 2:
				_pocket_add(_uniform(pool_of(CardDB.consumables())))
		"training", "cross_training":
			var item := "training_manual"
			if id == "cross_training":
				item = _uniform(["megaphone", "meeting_agenda"].filter(
						func(c: String) -> bool: return remaining(c) > 0))
			if item == "" or not _pocket_add(item):
				choice_error = "Your drawer is full."
				return false
		"expenses":
			money += 5
		"exit_interview":
			transfer_ready = true
			exit_double = true
		"office_pool":
			money -= 3
			flags["bet"] = true
		"volunteer":
			flags["volunteer"] = true
		"crunch":
			flags["crunch"] = true
			globals["crunch"] = true
		"mystery_fridge":
			globals["fridge"] = true
	used_events[id] = true
	_after_event()
	return true


func _adopt_memo(id: String, dept: String) -> bool:
	match id:
		"all_hands":
			globals["day_atk"] = int(globals.get("day_atk", 0)) + 2
		"free_coffee":
			globals["snacks"] = int(globals.get("snacks", 0)) + 3
		"dept_budget":
			globals["dept_atk"] = {dept: 3}
		"headcount":
			var pool := pool_of(CardDB.cards()).filter(func(c: String) -> bool:
				return dept in info(c).depts and info(c).rarity in ["R", "E"])
			if pool.is_empty() or not obtain_minion(_weighted(pool)):
				choice_error = "No room for a new hire."
				return false
	if id == "long_day":
		globals["long_day"] = 5
	memos.append(id)
	return true


func _potluck() -> bool:
	var seated := dept_counts()
	if money < seated.size():
		return false
	money -= seated.size()
	for inst: Dictionary in minions():
		if CardDB.depts_of(inst).any(func(d: String) -> bool: return seated.has(d)):
			inst.day_atk += 2
	return true


## Trades a hire for another of the same size; an upgrade goes one rarity up.
func _swap(uid: int, upgrade: bool) -> bool:
	var inst := find(uid)
	if inst.is_empty():
		return false
	var rarity: String = info(inst.id).rarity
	if upgrade:
		rarity = {"C": "R", "R": "E", "E": "L", "L": "L"}[rarity]
	var old: String = inst.id
	var pool := pool_of(CardDB.cards()).filter(func(c: String) -> bool:
		return c != old and info(c).rarity == rarity and int(info(c).size) == size_of(inst))
	if pool.is_empty():
		return false
	var slot := board_slot(uid)
	var item: String = inst.attachment
	_remove(inst)
	_return_copies(old, copies_in(inst))
	var pick := _weighted(pool)
	var fresh := CardDB.new_instance(pick, next_uid)
	fresh.attachment = item
	next_uid += 1
	if slot >= 0:
		_put(fresh, slot)
	else:
		reserves.append(fresh)
	_take(pick)
	hiring_bonus(pick)
	return true


func _shuffle_board() -> void:
	var seated := minions().filter(func(i: Dictionary) -> bool: return board_slot(i.uid) >= 0)
	seated = _shuffled(seated)
	board.fill(null)
	var at := 0
	for inst: Dictionary in seated:
		_put(inst, at)
		at += size_of(inst)


## The desks as they fight: volunteering takes the two on the right.
func fight_board() -> Array:
	var out := board.slice(0, desks())
	if flags.get("volunteer", false):
		var gone := {}
		for i in [out.size() - 2, out.size() - 1]:
			if out[i] != null:
				gone[out[i].uid] = true
		out = out.map(func(i: Variant) -> Variant: return null if i == null or gone.has(i.uid) else i)
	return out


# --- full collection, three copies per card per day --------------------------

func remaining(id: String) -> int:
	return int(cfg.copies_per_card if CardDB.cards().has(id) else cfg.item_copies) - int(taken.get(id, 0))


func available(collection: Dictionary) -> Array:
	return collection.keys().filter(func(id: String) -> bool: return remaining(id) > 0)


func _return_copies(id: String, copies := 1) -> void:
	taken[id] = maxi(0, int(taken.get(id, 0)) - copies)


func _take(id: String) -> void:
	if sandbox:
		return
	taken[id] = int(taken.get(id, 0)) + 1
	if remaining(id) == 0 or kind_of(id) == "policy":
		if pinned == id:
			pinned = ""
		if reserved == id:
			reserved = ""
		for offer: Dictionary in offers:
			if offer.id == id:
				offer.sold = true


## Throws out a drawer item and puts its copy back in stock.
func discard(index: int) -> bool:
	if index < 0 or index >= pocket.size():
		return false
	_return_copies(pocket.pop_at(index))
	choice_error = ""
	return true


func _pocket_add(id: String) -> bool:
	if pocket.size() >= int(cfg.pocket_slots) or remaining(id) <= 0:
		return false
	pocket.append(id)
	_take(id)
	return true


# --- shops ------------------------------------------------------------------

func shop_name() -> String:
	if market.begins_with("dept:"):
		return "%s Shop" % cfg.departments[market.get_slice(":", 1)]
	return CardDB.events()[market].title if market != "" else ""


func _open_shop(kind: String) -> void:
	market = kind
	phase = Phase.SHOP
	rerolls = {"cards": 0, "extras": 0}
	offers = []
	event_choices = []
	if market == "cash":
		money += 3
	if not pinned.is_empty():
		offers.append(_offer(pinned))
		pinned = ""
	if not reserved.is_empty():
		offers.append(_offer(reserved, 3))
		reserved = ""
	_roll_section("cards", true)
	_roll_section("extras")


func _offer(id: String, discount := 0) -> Dictionary:
	return {"section": "cards" if kind_of(id) == "minion" else "extras", "id": id,
			"discount": discount, "sold": false}


func offer_price(offer: Dictionary) -> int:
	var off := int(offer.get("discount", 0))
	if offer.section == "cards":
		off += int(market == "discount") + int("casual_friday" in memos)
	return maxi(1, price(offer.id) - off)


func pin(index: int) -> void:
	if phase != Phase.SHOP or is_final() or index < 0 or index >= offers.size() or offers[index].sold:
		return
	pinned = "" if pinned == offers[index].id else offers[index].id


## Draw distinct faces, weighting regular cards by remaining stock. Triplets
## keep full weight until the last copy is claimed.
func _roll_section(section: String, opening := false) -> void:
	var keep := offers.filter(func(o: Dictionary) -> bool:
		return o.section == section and (opening or o.id == pinned))
	var existing := keep.map(func(o: Dictionary) -> String: return o.id)
	var fresh := keep.duplicate()
	if section == "cards":
		var pool := pool_of(CardDB.cards()).filter(func(id: String) -> bool: return not id in existing)
		var count := int(cfg.shop_cards) + int("wide_net" in memos)
		# Guaranteed slots first: a named keyword, the department, or what you already run.
		var wanted: Array = []
		if flags.has("keyword"):
			var word: String = flags.keyword
			wanted = [2, func(id: String) -> bool: return word in str(info(id).text)]
		elif market.begins_with("dept:"):
			var dept := market.get_slice(":", 1)
			wanted = [3, func(id: String) -> bool: return dept in info(id).depts]
		elif top_dept() != "":
			var mine := top_dept()
			wanted = [1, func(id: String) -> bool: return mine in info(id).depts]
		if not wanted.is_empty():
			var narrow := pool.filter(wanted[1])
			for i in int(wanted[0]):
				if fresh.size() >= count or narrow.is_empty():
					break
				var pick := _weighted(narrow)
				fresh.append(_offer(pick))
				narrow.erase(pick)
				pool.erase(pick)
		while fresh.size() < count and not pool.is_empty():
			var pick := _weighted(pool)
			fresh.append(_offer(pick))
			pool.erase(pick)
	else:
		var kinds: Array = [CardDB.policies(), CardDB.consumables()]
		if flags.get("vendor", false):
			kinds = [CardDB.consumables(), CardDB.consumables(), CardDB.consumables(), CardDB.consumables()]
		for collection: Dictionary in kinds:
			if not flags.get("vendor", false) and existing.any(func(id: String) -> bool: return collection.has(id)):
				continue
			var pool := pool_of(collection).filter(func(id: String) -> bool:
				return not id in policies and not fresh.any(func(o: Dictionary) -> bool: return o.id == id))
			if not pool.is_empty() and fresh.size() < (4 if flags.get("vendor", false) else 2):
				fresh.append(_offer(_uniform(pool), 1 if flags.get("vendor", false) else 0))
	var others := offers.filter(func(o: Dictionary) -> bool: return o.section != section)
	offers = fresh + others if section == "cards" else others + fresh


func reroll_cost(section: String) -> int:
	if (market == "reroll" or "free_reroll" in memos) and section == "cards" and rerolls.cards == 0:
		return 0
	return int(cfg.reroll_cost) + int(cfg.reroll_step) * int(rerolls[section])


func reroll(section: String) -> bool:
	var cost := reroll_cost(section)
	if phase != Phase.SHOP or not event_choices.is_empty() or money < cost:
		return false
	money -= cost
	rerolls[section] += 1
	_roll_section(section)
	return true


func buy(index: int) -> bool:
	if phase != Phase.SHOP or not event_choices.is_empty() or index < 0 or index >= offers.size():
		return false
	var offer: Dictionary = offers[index]
	var cost := offer_price(offer)
	if offer.sold or money < cost or remaining(offer.id) <= 0:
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
			if not _pocket_add(offer.id):
				return false
	money -= cost
	offer.sold = true
	if pinned == offer.id:
		pinned = ""
	if triple_pending != "":
		_ask_triple()
	return true


## Runs a newly hired minion's Hiring Bonus.
func hiring_bonus(id: String) -> void:
	for a: Dictionary in CardDB.cards()[id].abilities:
		if a.type != "hiring":
			continue
		var times := 2 if globals.get("referral", false) or "referrals" in memos \
				or CardDB.tier("sales", int(dept_counts().get("sales", 0))) >= 3 else 1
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
	var pool := pool_of(CardDB.cards()).filter(fits)
	if not pool.is_empty():
		obtain_minion(_weighted(pool))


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
	if not sandbox and remaining(id) <= 0:
		return false
	var inst := CardDB.new_instance(id, next_uid)
	var twin := minions().filter(func(i: Dictionary) -> bool: return i.id == id and i.level == 1)
	if not twin.is_empty():
		next_uid += 1
		_take(id)
		_merge(twin[0], inst)
		return true
	if reserve_used() + size_of(inst) <= int(cfg.reserve_slots):
		reserves.append(inst)
	else:
		var free := _free_run(size_of(inst))
		if free < 0:
			return false
		_put(inst, free)
	last_added = next_uid
	next_uid += 1
	_take(id)
	return true


## Two copies of a level merge into the next one; the survivor keeps both day bonuses.
func _merge(kept: Dictionary, other: Dictionary) -> void:
	kept.level += 1
	for key: String in ["day_atk", "gained"]:
		kept[key] += other[key]
	kept.day_attacks = maxi(kept.day_attacks, other.day_attacks)
	kept.quick = maxi(kept.quick, other.quick)
	kept.promoted = kept.promoted or other.promoted
	kept.pip = kept.pip or other.pip
	for d: String in other.extra_depts:
		if not d in kept.extra_depts:
			kept.extra_depts.append(d)
	if kept.attachment == "":
		kept.attachment = other.attachment
	kept.mods.merge(other.mods)
	if other.has("learned"):
		kept["learned"] = kept.get("learned", []) + other.learned
	last_added = kept.uid
	# Reaching three stars earns a rarer hire for free.
	if kept.level == 3 and not sandbox:
		triple_pending = info(kept.id).rarity
	var twin := minions().filter(func(i: Dictionary) -> bool:
		return i.uid != kept.uid and i.id == kept.id and i.level == kept.level)
	if kept.level < 3 and not twin.is_empty():
		var partner: Dictionary = twin[0]
		_remove(partner)
		_merge(kept, partner)


## Copies of a card a minion is made of.
func copies_in(inst: Dictionary) -> int:
	return 1 << (int(inst.level) - 1)


func policy_slots() -> int:
	return int(cfg.policy_slots) + int("third_policy" in memos)


func add_policy(id: String) -> bool:
	if id in policies or policies.size() >= policy_slots() or remaining(id) <= 0:
		return false
	policies.append(id)
	_take(id)
	return true


## Desks open as the day goes on.
func desks() -> int:
	return board.size() if sandbox else int(cfg.desks_by_hour[clampi(round_index, 0, cfg.desks_by_hour.size() - 1)])


func _free_run(size: int) -> int:
	for start in desks() - size + 1:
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
	if inst.is_empty() or (flags.get("locked", false) and board_slot(uid) >= 0):
		return false
	var size := size_of(inst)
	if size > desks():
		return false
	slot = clampi(slot, 0, desks() - size)
	var from := board_slot(uid)
	var others: Array = []
	for other: Dictionary in minions():
		if other.uid != uid and board_slot(other.uid) >= 0:
			others.append([board_slot(other.uid), other])
	others.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if others.reduce(func(sum: int, o: Array) -> int: return sum + size_of(o[1]), size) > desks():
		return false
	if from < 0 and legacy.has(slot):
		inst.day_atk += int(legacy[slot])
		legacy.erase(slot)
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
	var room := desks() - size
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
	var end := desks()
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
	if inst.is_empty() or board_slot(uid) < 0 or flags.get("locked", false):
		return false
	if reserve_used() + size_of(inst) > int(cfg.reserve_slots):
		return false
	_remove(inst)
	reserves.append(inst)
	return true


## A minion's Handover ability, or {}.
func handover_of(inst: Dictionary) -> Dictionary:
	for a: Dictionary in CardDB.card(inst).abilities + inst.get("learned", []):
		if a.type == "handover":
			return a
	return {}


## Echo from the card, an equipped item or a lesson doubles Handover too.
func has_echo(inst: Dictionary) -> bool:
	return inst.attachment == "meeting_agenda" or inst.mods.get("echo", false) \
			or (CardDB.card(inst).abilities + inst.get("learned", [])).any(
					func(a: Dictionary) -> bool: return a.type == "echo")


## What a minion would hand over if sold now (atk, or Forms); 0 when it has no Handover.
func handover_amount(uid: int) -> int:
	var inst := find(uid)
	var a := handover_of(inst)
	if a.is_empty():
		return 0
	var amount := 0
	match a.give:
		"notice":
			amount = int(a.n + inst.day_atk) + (int(a.burned_bonus) if inst.get("burned_today", false) else 0)
		"gained":
			amount = int(inst.gained)
		"forms":
			amount = int(a.n) * int(inst.get("fights", 0))
		_:
			amount = int(CardDB.card(inst).atk + inst.day_atk)
	return amount * (2 if has_echo(inst) else 1) * (2 if exit_double and transfer_ready else 1) * (2 if next_double else 1)


func handover_unit(uid: int) -> String:
	return "Forms" if handover_of(find(uid)).get("give", "") == "forms" else "atk"


func transfer(uid: int, heir: int) -> bool:
	var source := find(uid)
	var target := find(heir)
	if not transfer_ready or source.is_empty() or target.is_empty() or uid == heir:
		return false
	if source.attachment != "":
		if target.attachment != "":
			return false
		target.attachment = source.attachment
	var refund := base_price(source.id) * copies_in(source) - sell_value(uid)
	money += refund
	var sold := sell(uid, heir) # while still flagged, so an Exit Interview doubles it
	transfer_ready = false
	exit_double = false
	return sold


func sell(uid: int, heir := 0) -> bool:
	var inst := find(uid)
	if inst.is_empty():
		return false
	var amount := handover_amount(uid)
	var value := sell_value(uid)
	var target := find(heir)
	var forms := handover_unit(uid) == "Forms"
	# Whoever takes the desk inherits half of what was gained there.
	var desk := board_slot(uid)
	if desk >= 0 and int(inst.day_atk) >= 2:
		var kept := 1 if CardDB.tier("hr", int(dept_counts().get("hr", 0))) >= 1 else 2
		legacy[desk] = int(legacy.get(desk, 0)) + int(inst.day_atk) / kept
	if not handover_of(inst).is_empty():
		next_double = false
	if CardDB.card(inst).abilities.any(func(a: Dictionary) -> bool: return a.type == "next_handover"):
		next_double = true
	_remove(inst)
	if not target.is_empty() and heir != uid:
		if forms:
			target["day_forms"] = int(target.get("day_forms", 0)) + amount
		else:
			target.day_atk += amount
	for other: Dictionary in minions():
		for a: Dictionary in CardDB.card(other).abilities:
			if a.type == "on_sell":
				other.day_atk += int(a.n) * (2 if has_echo(other) else 1)
	if not sandbox:
		_return_copies(inst.id, copies_in(inst))
		money += value
	return true


func sell_policy(id: String) -> void:
	if id in policies:
		policies.erase(id)
		_return_copies(id)
		if id == borrowed:
			borrowed = ""
		elif not sandbox:
			money += sell_price(id)


## Uses the pocket consumable at index on a minion, or on uid 0 for those without a target.
func use_consumable(index: int, targets: Array = []) -> bool:
	if index < 0 or index >= pocket.size():
		return false
	var id: String = pocket[index]
	var data: Dictionary = CardDB.consumables()[id]
	var needed := 0 if data.target == "none" else (2 if data.target == "two" else 1)
	if targets.size() != needed:
		return false
	var inst: Dictionary = find(targets[0]) if needed > 0 else {}
	if needed > 0 and inst.is_empty():
		return false
	match id:
		"change_request":
			var target := find(targets[1])
			if target.is_empty() or targets[0] == targets[1] or inst.attachment == "":
				return false
			# Consuming the request itself frees the drawer space for a displaced item.
			if target.attachment != "":
				pocket.append(target.attachment)
			target.attachment = inst.attachment
			inst.attachment = ""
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
		"energy_drink":
			inst.mods["energy"] = true
		"out_of_office":
			inst.mods["out"] = true
		_:
			inst.attachment = id
	pocket.remove_at(index)
	return true
