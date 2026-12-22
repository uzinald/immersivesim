extends SceneTree
## Card balance simulator. Bot players of three skill levels play whole days with the real shop
## and fight code; every card is then measured two ways. See docs/card_balance.md.
##
##   godot --headless --path . --script res://tools/balance/balance_sim.gd -- [options]
##   --days=150 --pairs=14 --samples=40 --seconds=0 (0 = no time limit) --out=res://balance_runs
##
## Results are appended to <out>/results.jsonl and finished jobs are skipped, so a stopped run
## carries on where it left off. Delete the folder after changing any card.

const RunState := preload("res://minigame/run/run_state.gd")
const FightSim := preload("res://minigame/sim/fight_sim.gd")
const CardDB := preload("res://minigame/data/card_db.gd")

## noise: how badly the bot misjudges a board. spots: positions it tries. moves: rearrangements.
const TIERS := {
	"random": {"noise": 0.0, "spots": 0, "moves": 0, "rerolls": 0},
	"expert": {"noise": 0.0, "spots": 8, "moves": 24, "rerolls": 2},
	"novice": {"noise": 0.0, "spots": 0, "moves": 0, "rerolls": 0},
	"average": {"noise": 0.2, "spots": 3, "moves": 2, "rerolls": 1},
	"sharp": {"noise": 0.05, "spots": 5, "moves": 8, "rerolls": 2},
}
## Out of 20 days: 5 novice, 11 average, 4 sharp.
const MIX := "ananasaansaanasaanas"
## Vanilla bodies cards are compared against: size -> [atk, timer].
const FILLERS := {1: [3, 3], 2: [6, 3], 3: [9, 3]}

var opt := {"days": 150, "pairs": 14, "samples": 40, "seconds": 0, "out": "res://balance_runs"}
var rng := RandomNumberGenerator.new()
var done := {} # job key -> result
var samples: Array = []
var filler_cache := {}
var file: FileAccess
var real_ids: Array = [] # every minion, without the fillers and controls


func _init() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		opt[parts[0]] = parts[1] if parts[0] == "out" else int(parts[1])
	real_ids = CardDB.cards().keys()
	for size: int in FILLERS:
		_add_dummy("_filler%d" % size, size, FILLERS[size][0], FILLERS[size][1])
	# Controls: the report should put these at the bottom and top. If not, run more days.
	_add_dummy("_control_weak", 1, 1, 3)
	_add_dummy("_control_strong", 1, 8, 3)
	DirAccess.make_dir_recursive_absolute(opt.out)
	var path: String = opt.out + "/results.jsonl"
	if FileAccess.file_exists(path):
		for line: String in FileAccess.get_file_as_string(path).split("\n", false):
			var row: Variant = JSON.parse_string(line)
			if row != null:
				done[row.key] = row
		file = FileAccess.open(path, FileAccess.READ_WRITE)
		file.seek_end()
	else:
		file = FileAccess.open(path, FileAccess.WRITE)
	var finished := _work()
	print("jobs done: %d%s" % [done.size(), "  ALL COMPLETE" if finished else "  (run again to continue)"])
	quit()


func _add_dummy(id: String, size: int, atk: int, timer: int) -> void:
	CardDB.cards()[id] = {"id": id, "name": id, "tribe": "", "depts": [], "size": size, "rarity": "C",
			"atk": atk, "timer": timer, "text": "", "abilities": []}


func _out_of_time() -> bool:
	return opt.seconds > 0 and Time.get_ticks_msec() > opt.seconds * 1000


## Runs a job once and saves it. False when time is up.
func _job(key: String, make: Callable) -> bool:
	if done.has(key):
		return true
	if _out_of_time():
		return false
	var row: Dictionary = make.call()
	row["key"] = key
	file.store_line(JSON.stringify(row))
	file.flush()
	done[key] = row
	return true


func _work() -> bool:
	if opt.has("skill"):
		for i in opt.skill:
			for tier: String in ["random", "expert"]:
				if not _job("%s:%d" % [tier, i], _day.bind(i, "@" + tier)):
					return false
		return true
	for i in opt.days:
		if not _job("base:%d" % i, _day.bind(i, "")):
			return false
	_pick_samples()
	var minions := real_ids + ["_control_weak", "_control_strong"]
	for id: String in minions + CardDB.policies().keys() + CardDB.consumables().keys():
		if not _job("lab:" + id, _lab.bind(id)):
			return false
	# Seed by seed, so a partial run still covers every card evenly.
	for seed_index in opt.pairs:
		for id: String in ["_filler1", "_filler2", "_filler3"] + minions + CardDB.policies().keys() \
				+ CardDB.consumables().keys():
			if not _job("grant:%s:%d" % [id, seed_index], _day.bind(seed_index, id)):
				return false
	return true


# --- a whole day ------------------------------------------------------------

## One day. grant is a card handed over free at the start; the same seed without it (or with a
## vanilla body, for minions) is what it is compared to.
func _day(seed_index: int, grant: String) -> Dictionary:
	# "@tier" forces a skill level, for measuring how much skill matters.
	var tier: String = str({"n": "novice", "a": "average", "s": "sharp"}[MIX[seed_index % MIX.length()]])
	if grant.begins_with("@"):
		tier = grant.substr(1)
		grant = ""
	var skill: Dictionary = TIERS[tier]
	var run := RunState.new(1000 + seed_index)
	rng.seed = 5000 + seed_index
	_start_day(run, grant)
	var keep := 0
	if grant != "":
		match RunState.kind_of(grant):
			"minion":
				if run.add_minion(grant):
					keep = run.last_added
					run.hiring_bonus(grant)
			"policy":
				run.add_policy(grant)
			"consumable":
				run.pocket.append(grant)
				run._take(grant)
	run.choose_starter_bundle(rng.randi_range(0, run.starter_bundles.size() - 1))
	var offered := {}
	var bought := {}
	var rounds: Array = []
	while run.phase != RunState.Phase.RESULT:
		_events(run, skill)
		_use_consumables(run, skill, true)
		if run.phase == RunState.Phase.SHOP:
			_shop(run, skill, keep, offered, bought)
			run.leave_shop()
		_arrange(run, skill, keep)
		_use_consumables(run, skill, false)
		if tier == "random":
			_scramble(run)
		_events(run, skill) # the final assignment's early or late objective
		if grant == "":
			rounds.append(_snapshot(run))
		if run.fight().is_empty():
			push_error("Stuck at hour %d, phase %d" % [run.round_index, run.phase])
			break
		run.finish_round()
	var out := {"tier": tier, "score": run.day_score(), "rounds_scores": run.scores}
	if grant == "":
		out.merge({"rounds": rounds, "offered": offered, "bought": bought})
	return out


## Starts the day with the simulator's dummy cards kept out of starter bundles and shops.
func _start_day(run: RefCounted, grant: String) -> void:
	var cards: Dictionary = CardDB.cards()
	var dummies := {}
	for id: String in cards.keys():
		if id.begins_with("_"):
			dummies[id] = cards[id]
			cards.erase(id)
	run.start_day()
	cards.merge(dummies)
	# No stock left for dummies, except one copy of a granted one.
	for id: String in dummies:
		run.taken[id] = int(run.cfg.copies_per_card) - int(id == grant)


func _snapshot(run: RefCounted) -> Dictionary:
	var cards: Array = []
	var seen := {}
	for slot in run.board.size():
		var inst: Variant = run.board[slot]
		if inst != null and not seen.has(inst.uid):
			seen[inst.uid] = true
			cards.append({"id": inst.id, "slot": slot, "level": inst.level, "day_atk": inst.day_atk,
					"attachment": inst.attachment})
	return {"round": run.round_index, "board": cards, "policies": run.policies.duplicate(),
			"reserves": run.reserves.filter(_is_remote).map(func(i: Dictionary) -> String: return i.id)}


# --- bot decisions ------------------------------------------------------------

func _is_remote(inst: Dictionary) -> bool:
	return CardDB.cards()[inst.id].abilities.any(func(a: Dictionary) -> bool: return a.get("remote", false))


func _copy(run: RefCounted) -> RefCounted:
	var out := RunState.new(1)
	var map := {}
	for inst: Dictionary in run.minions():
		map[inst.uid] = inst.duplicate(true)
	out.board = run.board.map(func(i: Variant) -> Variant: return null if i == null else map[i.uid])
	out.reserves = run.reserves.map(func(i: Dictionary) -> Dictionary: return map[i.uid])
	for key: String in ["pocket", "policies", "globals", "offers", "rerolls", "event_choices",
			"legacy", "taken", "stops", "blocks", "depts", "queue", "memos", "flags",
			"used_events", "interrupts"]:
		out.set(key, run.get(key).duplicate(true))
	for key: String in ["money", "next_uid", "rank", "phase", "round_index", "last_added", "block",
			"market", "pinned", "reserved", "borrowed", "transfer_ready", "payouts", "objective",
			"building", "hour_shop", "triple_pending", "exit_double", "next_double"]:
		out.set(key, run.get(key))
	return out


func _adopt(run: RefCounted, from: RefCounted) -> void:
	for key: String in ["board", "reserves", "pocket", "policies", "globals", "offers", "money",
			"next_uid", "last_added", "taken", "pinned", "reserved", "borrowed", "triple_pending", "next_double"]:
		run.set(key, from.get(key))


func _fight_total(run: RefCounted) -> int:
	var sim := FightSim.new()
	sim.record = false
	return sim.simulate({"board": run.board, "reserves": run.reserves, "policies": run.policies,
			"globals": run.globals, "seed": 99}).total


## What the bot thinks a board is worth.
func _judge(run: RefCounted, skill: Dictionary) -> float:
	return _fight_total(run) * (1.0 + rng.randf_range(-skill.noise, skill.noise))


func _dps(inst: Dictionary) -> float:
	var card := CardDB.card(inst)
	return (card.atk + inst.day_atk) / float(card.timer)


## Puts a reserve minion on the board in the best of a few free-or-shifting positions.
func _place(run: RefCounted, uid: int, skill: Dictionary) -> bool:
	var inst: Dictionary = run.find(uid)
	if inst.is_empty() or run.board_slot(uid) >= 0 or _is_remote(inst):
		return true
	var best: RefCounted = null
	var best_value := -1.0
	var last: int = 8 - RunState.size_of(inst)
	for i in maxi(skill.spots, 1):
		var slot := rng.randi_range(0, last) if skill.spots > 0 else maxi(run._free_run(RunState.size_of(inst)), 0)
		var trial := _copy(run)
		if trial.move_to_board(uid, slot):
			var value := _judge(trial, skill) if skill.spots > 0 else 0.0
			if value > best_value:
				best = trial
				best_value = value
	if best == null:
		return false
	_adopt(run, best)
	return true


func _sell_to_best(run: RefCounted, uid: int) -> void:
	var heir := 0
	var top := -1.0
	for inst: Dictionary in run.minions():
		if inst.uid != uid and run.board_slot(inst.uid) >= 0 and _dps(inst) > top:
			heir = inst.uid
			top = _dps(inst)
	run.sell(uid, heir)


## A copy of the run with offer i bought and fielded, selling weak cards to make room.
func _try_buy(run: RefCounted, i: int, skill: Dictionary, keep: int) -> RefCounted:
	var trial := _copy(run)
	trial.last_added = 0
	if not trial.buy(i):
		return null
	var uid: int = trial.last_added
	for attempt in 3:
		if _place(trial, uid, skill):
			return trial
		var weakest := 0
		var low := INF
		for inst: Dictionary in trial.minions():
			if inst.uid != uid and inst.uid != keep and trial.board_slot(inst.uid) >= 0 and _dps(inst) < low:
				weakest = inst.uid
				low = _dps(inst)
		if weakest == 0:
			break
		_sell_to_best(trial, weakest)
	return null


## Value a player sees that one fight can't show: money, growth and pairs toward a Tripled card.
func _promise(run: RefCounted, id: String) -> float:
	var worth := 0.0
	for a: Dictionary in CardDB.cards()[id].abilities:
		if a.type in ["hiring", "promote", "grow_day"]:
			worth += 0.05
	if CardDB.cards()[id].has("triple") and run.minions().any(func(i: Dictionary) -> bool: return i.id == id):
		worth += 0.12
	var hours: int = run.cfg.quotas.size()
	return worth * (hours - run.round_index) / float(hours)


func _shop(run: RefCounted, skill: Dictionary, keep: int, offered: Dictionary, bought: Dictionary) -> void:
	var rerolls := 0
	while true:
		for offer: Dictionary in run.offers:
			if not offer.sold:
				offered[offer.id] = offered.get(offer.id, 0) + 1
		if skill.spots == 0:
			_shop_randomly(run, keep, bought)
			return
		for purchase in 6:
			var now := maxf(_judge(run, skill), 1.0)
			var best: RefCounted = null
			var best_id := ""
			var best_gain := 0.01
			for i in run.offers.size():
				var offer: Dictionary = run.offers[i]
				if offer.sold or run.money < run.offer_price(offer):
					continue
				var kind := RunState.kind_of(offer.id)
				var trial: RefCounted
				var gain := 0.0
				if kind == "minion":
					trial = _try_buy(run, i, skill, keep)
					if trial == null:
						continue
					gain = _judge(trial, skill) / now - 1.0 + _promise(run, offer.id)
				else:
					trial = _copy(run)
					if not trial.buy(i):
						continue
					if kind == "policy":
						gain = _judge(trial, skill) / now - 1.05
					else: # worth it when there is money to spare
						gain = 0.03 if run.money >= run.offer_price(offer) + 4 and rng.randf() < 0.5 else 0.0
				if gain > best_gain:
					best = trial
					best_id = offer.id
					best_gain = gain
			if best == null:
				break
			_adopt(run, best)
			if run.triple_pending != "":
				run._ask_triple()
				_events(run, skill)
			bought[best_id] = bought.get(best_id, 0) + 1
			_use_consumables(run, skill, true)
		if rerolls >= skill.rerolls or run.money < 7 or not run.reroll("cards"):
			return
		rerolls += 1


func _shop_randomly(run: RefCounted, keep: int, bought: Dictionary) -> void:
	var order: Array = range(run.offers.size())
	while not order.is_empty():
		var i: int = order.pop_at(rng.randi_range(0, order.size() - 1))
		var offer: Dictionary = run.offers[i]
		var trial: RefCounted = _try_buy(run, i, TIERS.novice, keep) \
				if RunState.kind_of(offer.id) == "minion" else _copy(run)
		if trial == null or (RunState.kind_of(offer.id) != "minion" and not trial.buy(i)):
			continue
		_adopt(run, trial)
		bought[offer.id] = bought.get(offer.id, 0) + 1


func _arrange(run: RefCounted, skill: Dictionary, keep: int) -> void:
	if keep != 0:
		_place(run, keep, skill)
	for inst: Dictionary in run.reserves.duplicate():
		if run._free_run(RunState.size_of(inst)) >= 0:
			_place(run, inst.uid, skill)
	if skill.moves == 0:
		return
	var best := _judge(run, skill)
	# Cash in Handover cards when that helps.
	for inst: Dictionary in run.minions():
		if inst.uid != keep and run.handover_amount(inst.uid) > 0:
			var trial := _copy(run)
			_sell_to_best(trial, inst.uid)
			var value := _judge(trial, skill)
			if value > best:
				_adopt(run, trial)
				best = value
	for move in skill.moves:
		var fielded: Array = run.minions().filter(func(i: Dictionary) -> bool: return run.board_slot(i.uid) >= 0)
		if fielded.size() < 2:
			return
		var trial := _copy(run)
		if trial.move_to_board(fielded[rng.randi_range(0, fielded.size() - 1)].uid, rng.randi_range(0, 7)):
			var value := _judge(trial, skill)
			if value > best:
				_adopt(run, trial)
				best = value


## Targets worth trying for a consumable: the hardest hitters on the board.
func _targets(run: RefCounted, count: int) -> Array:
	var list: Array = run.minions().filter(func(i: Dictionary) -> bool: return run.board_slot(i.uid) >= 0)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _dps(a) > _dps(b))
	return list.slice(0, count)


func _use_consumables(run: RefCounted, skill: Dictionary, in_shop: bool) -> void:
	for index in range(run.pocket.size() - 1, -1, -1):
		if index >= run.pocket.size():
			continue
		var data: Dictionary = CardDB.consumables()[run.pocket[index]]
		if (data.duration == "instant") != in_shop:
			continue
		if data.target == "none":
			run.use_consumable(index)
			continue
		var best: RefCounted = null
		var best_value := -1.0
		for inst: Dictionary in _targets(run, 1 if skill.spots == 0 else skill.spots):
			var trial := _copy(run)
			if trial.use_consumable(index, [inst.uid]):
				var value := 0.0 if skill.spots == 0 else _judge(trial, skill)
				if value > best_value:
					best = trial
					best_value = value
		if best != null:
			_adopt(run, best)


## Answers every pending choice: doors, events, memos, lunch and the final objective.
func _events(run: RefCounted, skill: Dictionary) -> void:
	for guard in 30:
		if run.event_choices.is_empty():
			return
		var order: Array = range(run.event_choices.size())
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var held: int = order[i]
			order[i] = order[j]
			order[j] = held
		# Passing is the last resort; skilled bots take free hires.
		var front: Array = []
		var back: Array = []
		for i: int in order:
			var option: String = run.event_choices[i]
			if option == "pass":
				back.append(i)
			elif skill.spots > 0 and option.ends_with(":interview"):
				front.push_front(i)
			else:
				front.append(i)
		for i: int in front + back:
			if run.choose_event(i):
				break


## A player who doesn't think about placement: the board cards end up anywhere.
func _scramble(run: RefCounted) -> void:
	for n in 16:
		var fielded: Array = run.minions().filter(func(i: Dictionary) -> bool: return run.board_slot(i.uid) >= 0)
		if not fielded.is_empty():
			run.move_to_board(fielded[rng.randi_range(0, fielded.size() - 1)].uid, rng.randi_range(0, 7))


# --- the board lab ----------------------------------------------------------

## The same boards are used for every card, so differences between cards aren't board luck.
func _pick_samples() -> void:
	var all: Array = []
	for i in opt.days:
		for snap: Dictionary in done["base:%d" % i].rounds:
			if not snap.board.is_empty():
				all.append(snap)
	var pick := RandomNumberGenerator.new()
	pick.seed = 11
	for n in mini(opt.samples, all.size()):
		samples.append(all.pop_at(pick.randi_range(0, all.size() - 1)))


func _board_run(snap: Dictionary) -> RefCounted:
	var run := RunState.new(1)
	run.policies = snap.policies.duplicate()
	for c: Dictionary in snap.board:
		var inst := CardDB.new_instance(c.id, run.next_uid)
		for key: String in ["level", "day_atk", "attachment"]:
			inst[key] = c[key]
		inst.day_atk = int(inst.day_atk)
		run._put(inst, int(c.slot))
		run.next_uid += 1
	for id: String in snap.reserves:
		run.reserves.append(CardDB.new_instance(id, run.next_uid))
		run.next_uid += 1
	return run


## Best total with the card added at the left, right or a random spot.
func _with_card(snap: Dictionary, n: int, id: String, tripled: bool) -> int:
	var card: Dictionary = CardDB.cards()[id]
	var size := int(card.size)
	var spot := RandomNumberGenerator.new()
	spot.seed = n
	var best := 0
	for slot: int in [0, 8 - size, spot.randi_range(0, 8 - size)]:
		var run := _board_run(snap)
		var inst := CardDB.new_instance(id, 500)
		inst.level = 2 if tripled else 1
		run.reserves.append(inst)
		if not _is_remote(inst):
			# Make room the same way for card and filler: the weakest leave.
			while run.board.count(null) < size:
				var low: Dictionary = {}
				for other: Dictionary in run.minions():
					if run.board_slot(other.uid) >= 0 and (low.is_empty() or _dps(other) < _dps(low)):
						low = other
				run._remove(low)
			run.move_to_board(500, slot)
		best = maxi(best, _fight_total(run))
		if _is_remote(inst):
			break
	return best


func _lab(id: String) -> Dictionary:
	var kind := RunState.kind_of(id)
	var rows: Array = []
	var tripled_rows: Array = []
	for n in samples.size():
		var snap: Dictionary = samples[n]
		var quota: int = RunState.new(1).quota(int(snap.round))
		var here: Array = snap.board.map(func(c: Dictionary) -> String: return c.id)
		if kind == "minion":
			var card: Dictionary = CardDB.cards()[id]
			var cache_key := "%d:%d" % [n, int(card.size)]
			if not filler_cache.has(cache_key):
				filler_cache[cache_key] = _with_card(snap, n, "_filler%d" % int(card.size), false)
			var base: int = filler_cache[cache_key]
			if _is_remote({"id": id}):
				base = _fight_total(_board_run(snap))
			rows.append([(_with_card(snap, n, id, false) - base) / float(quota), here])
			if card.has("triple"):
				tripled_rows.append((_with_card(snap, n, id, true) - base) / float(quota))
			continue
		var run := _board_run(snap)
		var base := _fight_total(run)
		var with := base
		if kind == "policy":
			if not id in run.policies:
				run.policies.append(id)
				with = _fight_total(run)
		else:
			if CardDB.consumables()[id].duration == "instant":
				return {"rows": []}
			for inst: Dictionary in ([{}] if CardDB.consumables()[id].target == "none" else _targets(run, 3)):
				var trial := _copy(run)
				trial.pocket = [id]
				trial.use_consumable(0, [] if inst.is_empty() else [inst.uid])
				with = maxi(with, _fight_total(trial))
		rows.append([(with - base) / float(quota), here])
	return {"rows": rows, "tripled": tripled_rows}
