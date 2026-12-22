extends RefCounted
## Deterministic fight simulation. No nodes and no visuals: simulate() returns the total, a log of
## events and one frame per tick, and the screen plays those back.

const CardDB := preload("res://minigame/data/card_db.gd")


class Unit:
	var uid: int
	var inst: Dictionary
	var card: Dictionary
	var abil: Array
	var size: int
	var remote := false
	var progress := 0 # ticks into the current swing
	var meeting := 0 # ticks of Meeting left
	var meeting_elapsed := 0
	var meet_bonus := 0.0
	var credit_tick := -1
	var last_credit := 0 # sequence number, so Forms can observe same-tick ordering
	var last_forms_check := 0
	var next_ticket := 0
	var jam := 0
	var forms := 0
	var fight_atk := 0
	var attacks := 0
	var onboard_until := 0
	var burned := false
	var sticky_left := 2
	var returned := 0 # overtime ticks after coming back from Burnout
	var eaten := 0
	var doubled := false
	var halved := false
	var seconds_helping := false
	var sync_count := -1
	var timer_add := 0.0
	var is_empty_desk := false
	var mutes := false

	func set_abilities(list: Array) -> void:
		abil = list
		is_empty_desk = list.any(func(a: Dictionary) -> bool: return a.type == "empty_desk")
		mutes = list.any(func(a: Dictionary) -> bool: return a.type == "mute")


var cfg: Dictionary
var rng := RandomNumberGenerator.new()
var items: Array = [] # board, left to right: a Unit, or null for one empty slot
var remotes: Array = []
var policies: Array = []
var globals := {}
var snacks := 0
var meals := 0
var total := 0
var early_damage := 0
var late_damage := 0
var credit_sequence := 0
var now := 0
var end_tick := 0
var tick := 0.05
var last_attacker: Unit = null
var leftovers_used := {}
# Whether any card mutes; without one, neighbors needn't be checked on every ability lookup.
var _any_mute := false
# uids whose natural swings landed on this tick, when there are two or more (Sync).
var _synced := {}
# Extra attacks already handed out in the current chain.
var _triggered := {}
var events: Array = []
var record := true
# Atk and swing time only change when something happens, so both are cached until then.
var _atk_cache := {}
var _period_cache := {}


## setup: board (one entry per slot: an instance or null, repeated across a big card's slots),
## reserves (instances), policies (ids), globals (birthday, retreat, overtime_voucher, day_atk,
## snacks), seed.
func simulate(setup: Dictionary) -> Dictionary:
	cfg = CardDB.config()
	tick = cfg.tick
	rng.seed = int(setup.get("seed", 1))
	policies = setup.get("policies", [])
	globals = setup.get("globals", {})
	_build(setup)
	end_tick = _ticks(cfg.fight_seconds)
	if globals.get("rush", false):
		end_tick = _ticks(cfg.fight_seconds - 10)
	if globals.get("overtime_voucher", false):
		end_tick += _ticks(cfg.overtime_voucher_seconds)
	if int(globals.get("long_day", 0)) > 0:
		end_tick += _ticks(globals.long_day)
	_fight_start()
	var last := end_tick
	for u: Unit in _everyone():
		var ot := _find(u, "overtime")
		if not ot.is_empty():
			last = maxi(last, end_tick + _ticks(ot.n))
	if "unpaid_overtime" in policies:
		last = maxi(last, end_tick + _ticks(4))
	var frames: Array = []
	if record:
		frames.append(_frame())
	while now < last:
		now += 1
		_step()
		if record:
			frames.append(_frame())
	var day := {}
	for u: Unit in _everyone():
		day[u.uid] = u.inst
	var info := {}
	for u: Unit in _everyone():
		info[u.uid] = {"id": u.inst.id, "size": u.size, "remote": u.remote}
	return {"total": total, "events": events, "frames": frames, "day": day, "units": info,
			"end_tick": end_tick, "early_damage": early_damage, "late_damage": late_damage}


## What the setup looks like as the fight starts, without running it: the same setup as
## simulate(). Returns the live numbers per unit and every Credit link as [giver, target, times].
## Random Credit has no link.
func preview(setup: Dictionary) -> Dictionary:
	cfg = CardDB.config()
	tick = cfg.tick
	policies = setup.get("policies", [])
	globals = setup.get("globals", {})
	_build(setup)
	end_tick = _ticks(cfg.fight_seconds)
	_apply_gossip()
	_count_syncs()
	var links: Array = []
	for u: Unit in _units():
		for a: Dictionary in _abilities(u):
			if a.type != "credit" or a.has("sync"):
				continue
			for target: Unit in _credit_targets(u, a):
				var times := int(a.get("times", 1)) * (2 if _echoes(u) else 1)
				links.append([u.uid, _redirect(u, target).uid, times])
	var units: Dictionary = _frame().units
	for u: Unit in _units():
		if u.sync_count >= 0:
			units[u.uid]["sync"] = u.sync_count
	return {"units": units, "links": links}


## For the preview: how many swings of each Sync card would line up, ignoring Haste and delays.
func _count_syncs() -> void:
	var list := _units()
	for u: Unit in list:
		if not _abilities(u).any(func(a: Dictionary) -> bool:
				return a.has("sync") or a.type == "sync_atk" or a.has("sync_count")):
			continue
		u.sync_count = 0
		var period := _period(u)
		for at in range(period, end_tick + 1, period):
			if list.any(func(v: Unit) -> bool: return v != u and at % _period(v) == 0):
				u.sync_count += 1


func _build(setup: Dictionary) -> void:
	items = []
	remotes = []
	var seen := {}
	for inst: Variant in setup.get("board", []):
		if inst == null:
			items.append(null)
		elif not seen.has(inst.uid):
			seen[inst.uid] = true
			items.append(_unit(inst))
	_any_mute = items.any(func(v: Variant) -> bool: return v != null and v.mutes)
	for inst: Dictionary in setup.get("reserves", []):
		var u := _unit(inst)
		if u.abil.any(func(a: Dictionary) -> bool: return a.get("remote", false)):
			u.remote = true
			remotes.append(u)


func _unit(inst: Dictionary) -> Unit:
	var u := Unit.new()
	u.inst = inst.duplicate(true)
	u.uid = inst.uid
	u.card = CardDB.card(u.inst)
	u.set_abilities(u.card.abilities.duplicate(true) + u.inst.get("learned", []).duplicate(true))
	u.forms = mini(int(u.inst.get("day_forms", 0)), int(cfg.forms_cap))
	u.size = u.card.size
	return u


func _fight_start() -> void:
	if globals.get("fridge", false):
		snacks += 3
	if "snack_budget" in policies:
		snacks += 3
	if globals.get("birthday", false):
		snacks += 6
	snacks += int(globals.get("snacks", 0))
	if globals.get("twist", "") == "slow_start":
		for u: Unit in _units():
			u.onboard_until = _ticks(6)
	_apply_gossip()
	if not _units().is_empty():
		if globals.get("printer", false):
			_apply_jam(_pick(_units(), 1)[0], 1)
		if globals.get("fridge", false):
			_leftovers(_pick(_units(), 1)[0])
	for u: Unit in _everyone():
		if globals.get("late_start", false):
			u.onboard_until = maxi(u.onboard_until, _ticks(3))
		var onboard := _find(u, "onboarding")
		if not onboard.is_empty():
			u.onboard_until = maxi(u.onboard_until, _ticks(onboard.n))
		if "daily_standup" in policies:
			u.progress = _period(u) / 2
	for u: Unit in _units():
		for a: Dictionary in _abilities(u):
			if a.type == "jam_random_start":
				var jammed_any := false
				for v: Unit in _pick(_targets(u, "others"), int(a.count)):
					var before := v.jam
					_apply_jam(v, a.n)
					jammed_any = jammed_any or v.jam > before
					# Buzz is once per successful Jam keyword use, not once per target
					# selection attempt. Immune targets and empty target lists do nothing.
				if jammed_any:
					_buzz()


# Left to right, so a chain of Gossips passes keywords along.
func _apply_gossip() -> void:
	for u: Unit in _units():
		if _has(u, "gossip"):
			var left := _neighbor(u, -1)
			if left != null:
				for a: Dictionary in _abilities(left):
					if a.has("kw"):
						u.set_abilities(u.abil + [a.duplicate(true)])
						_changed()


func _changed() -> void:
	_atk_cache.clear()
	_period_cache.clear()


func _step() -> void:
	# Deadlines start just after a whole second; other changes come from attacks and Meetings.
	if now % roundi(1.0 / tick) <= 1:
		_changed()
	if now == end_tick + 1 and "unpaid_overtime" in policies:
		for u: Unit in _units_all():
			if u.burned:
				u.burned = false
				u.returned = _ticks(4)
				u.progress = 0
				_changed()
	for u: Unit in _everyone():
		if not _active(u):
			continue
		if u.meeting > 0:
			u.meeting -= 1
			u.meeting_elapsed += 1
			u.meet_bonus += _meeting_rate(u) * tick
			if u.meeting == 0:
				_end_meeting(u)
			_changed()
			if not _has(u, "runs_in_meeting"):
				continue
		u.progress += 1
	var ready: Array = _everyone().filter(_ready_to_swing)
	_synced = {}
	# Snapshot the whole natural swing group before resolving any attack chains. Sync must
	# not depend on which simultaneous attacker happens to be processed first.
	var synced_uids := {}
	var swinging := ready.filter(func(u: Unit) -> bool: return not u.remote)
	if swinging.size() > 1:
		for u: Unit in swinging:
			_synced[u.uid] = true
			synced_uids[u.uid] = true
	for u: Unit in ready:
		# An earlier attack this tick may have restarted, moved or removed this one.
		if _ready_to_swing(u):
			u.progress = 0
			_run_chain(u, synced_uids.has(u.uid))


func _active(u: Unit) -> bool:
	if u.burned or now <= u.onboard_until or (not u.remote and not _present(u)):
		return false
	if now <= end_tick:
		return true
	if now - end_tick <= u.returned:
		return true
	var ot := _find(u, "overtime")
	return not ot.is_empty() and now - end_tick <= _ticks(ot.n)


func _ready_to_swing(u: Unit) -> bool:
	# Cheapest test first: most units aren't due on most ticks.
	if u.meeting <= 0 and u.progress < _period(u):
		return false
	if not _active(u) or u.is_empty_desk:
		return false
	if u.meeting > 0 and not _has(u, "runs_in_meeting"):
		return false
	return u.progress >= _period(u)


## One natural attack and everything it sets off. natural_synced is captured before
## any of the simultaneous natural attackers resolves its own chain.
func _run_chain(first: Unit, natural_synced := false) -> void:
	var queue: Array = [{"u": first, "depth": 0, "natural_synced": natural_synced}]
	if first.seconds_helping:
		queue.append({"u": first, "depth": 1, "from": first.uid, "nth": -1})
	_triggered = {}
	while not queue.is_empty():
		var job: Dictionary = queue.pop_front()
		var u: Unit = job.u
		if job.has("jam"):
			_apply_jam(u, job.jam)
			continue
		if job.depth > 0 and not job.get("free", false):
			# Each card can give a minion one extra attack per source effect.
			var key := "%d:%d:%d" % [u.uid, job.from, job.nth]
			if _triggered.has(key) or job.depth > int(cfg.chain_limit):
				continue
			_triggered[key] = true
		_changed()
		_attack(u, job, queue)
		_changed()


## Queues an extra attack for v, caused by u.
func _again(u: Unit, v: Unit, depth: int, queue: Array, extra := {}) -> void:
	var job := {"u": v, "depth": depth + 1, "from": u.uid, "nth": 0}
	job.merge(extra, true)
	queue.append(job)


func _attack(u: Unit, job: Dictionary, queue: Array) -> void:
	if not _active(u) or _has(u, "empty_desk"):
		return
	var depth: int = job.depth
	if u.jam > 0:
		u.jam -= 1
		_log(u, "Jammed!", 0)
		for v: Unit in _units():
			var sign_bonus := _find(v, "jam_bonus_all")
			if not sign_bonus.is_empty():
				for w: Unit in _units():
					w.fight_atk += int(sign_bonus.n)
		if u.inst.attachment == "stress_ball":
			u.fight_atk += 5
		return

	var echoes := 2 if _echoes(u) else 1
	var extra := 0
	var synced: bool = job.depth == 0 and bool(job.get("natural_synced", false))
	if synced:
		var bonus := _find(u, "sync_atk")
		if not bonus.is_empty():
			extra += int(bonus.n)
			_buzz()
	var rewards: Array = [] # Eat abilities that paid off
	var good := 0 # random good Leftovers effects earned
	for a: Dictionary in _abilities(u):
		if a.type != "eat" or u.remote or job.get("no_eat", false):
			continue
		var leftovers: Unit = null
		for v in _neighbors(u):
			if _has(v, "leftovers") and not leftovers_used.has(v.uid):
				leftovers = v
				break
		var all: bool = a.then == "all_atk"
		if leftovers == null and (snacks <= 0 if all else snacks < int(a.n)):
			continue
		var reward: Dictionary = a
		if all:
			var meal := snacks
			var meal_bonus := int(a.amount) * meal
			u.fight_atk += meal_bonus
			# Hannah's Eat reward is applied before her swing, unlike the post-swing
			# rewards below. Echo must repeat the atk bonus, but it must not spend
			# the same Snacks or advance her eaten counter a second time.
			if echoes > 1:
				reward = a.duplicate(true)
				reward["_echo_all_atk_bonus"] = meal_bonus
			if a.has("good_every"):
				good += (u.eaten + meal) / int(a.good_every) - u.eaten / int(a.good_every)
			u.eaten += meal
		rewards.append(reward)
		if leftovers != null:
			leftovers_used[leftovers.uid] = true
			_leftovers(u, false)
		else:
			snacks = 0 if all else snacks - int(a.n)
		_log(u, "Eats", 0)
		if "catering_contract" in policies:
			meals += 1
			if meals % 4 == 0 and snacks > 0:
				var spare := mini(3, snacks)
				snacks -= spare
				_score(u, spare * 12, "Catering")
		for v: Unit in _units():
			var watch := _find(v, "atk_on_eat")
			if v != u and not watch.is_empty():
				v.fight_atk += int(watch.n)
		_buzz()
	for i in good:
		_leftovers(u, true)

	_changed()
	var amount := _atk(u) + extra
	var doubled: bool = u.inst.attachment == "sticky_note" and u.sticky_left > 0
	if doubled:
		u.sticky_left -= 1
		amount *= 2
	u.meet_bonus = 0.0

	if not u.remote:
		var cat: Unit = null
		for v in _neighbors(u):
			if _has(v, "cat") and now <= v.onboard_until:
				cat = v
				break
		if cat != null:
			cat.fight_atk += amount
			_fx(u, cat, "absorb", amount)
			_log(cat, "+%d atk" % amount, 0)
		else:
			var twist: String = globals.get("twist", "")
			var first_slot := _slot_of(u)
			var board_slots := int(cfg.board_slots)
			if (twist == "edges_half" and (first_slot == 0 or first_slot + u.size == board_slots)) \
					or (twist == "center_half" and first_slot <= 4 and first_slot + u.size > 3):
				amount /= 2
			# Damage from a Credited attack is attributed to Credit in the meter.
			_score(u, amount, "", [[job.from, amount]] if job.get("credit", false) else [])

	if echoes > 1:
		_buzz()
	var nth := 0 # separates the Credits this attack gives out
	for round_index in echoes:
		for a: Dictionary in rewards:
			match a.then:
				"all_atk":
					if round_index > 0:
						u.fight_atk += int(a.get("_echo_all_atk_bonus", 0))
				"attack_again":
					_again(u, u, depth, queue, {"nth": round_index})
				"attack_twice":
					for i in 2:
						_again(u, u, depth, queue, {"free": true, "no_eat": true})
				"haste_self":
					_haste(u, a.amount)
					_buzz()
		for a: Dictionary in _abilities(u):
			if a.get("remote", false) != u.remote or (a.has("sync") and not synced):
				continue
			if a.type == "credit":
				if depth > 0 and a.get("natural_only", false):
					continue
				for i in int(a.get("times", 1)):
					for target: Unit in _credit_targets(u, a):
						if a.get("exclude_email", false) and target.inst.id == "per_my_last_email":
							continue
						_credit(u, _redirect(u, target), depth, queue, nth)
						nth += 1
			elif _effect(u, a, depth, queue, round_index) and a.has("kw"):
				_buzz()

	# Echo repeats the same Forms reward; only advance the checkpoint after both effects.
	u.last_forms_check = credit_sequence
	# Preserve the previous attacker until "Credit whoever attacked last" has resolved.
	# Otherwise this card would overwrite the target with itself before asking for it.
	if not u.remote:
		last_attacker = u

	u.attacks += 1
	var growth := _find(u, "promote")
	var promote_steps := int(growth.get("sync_count", 1)) if synced else 1
	u.inst.day_attacks += promote_steps
	if synced and promote_steps > 1:
		_log(u, "Triple!", 0, {"promote_steps": promote_steps})
	_promote(u)
	_changed()
	var limit := 0
	var burnout := _find(u, "burnout")
	if not burnout.is_empty():
		limit = int(burnout.n)
	if globals.get("crunch", false):
		limit = 5 if limit <= 0 else mini(limit, 5)
	if u.inst.pip:
		limit = 8 if limit == 0 else mini(limit, 8)
	if limit > 0 and u.attacks >= limit and not u.remote and not u.burned:
		_burn_out(u, depth, queue)


## Credit: the target attacks again.
func _credit(u: Unit, target: Unit, depth: int, queue: Array, nth: int) -> void:
	var bonus := _find(target, "atk_when_credited")
	if not bonus.is_empty() and target.credit_tick != now:
		target.fight_atk += int(bonus.n)
	target.credit_tick = now
	credit_sequence += 1
	target.last_credit = credit_sequence
	_fx(u, target, "credit", 0)
	_buzz()
	_again(u, target, depth, queue, {"credit": true, "nth": nth})


## The Big Boss takes every Credit aimed at someone else.
func _redirect(u: Unit, target: Unit) -> Unit:
	var boss := _boss()
	return target if boss == null or boss == u else boss


func _echoes(u: Unit) -> bool:
	return u.inst.mods.get("echo", false) or u.inst.attachment == "meeting_agenda" or _has(u, "echo")


## A keyword just triggered: every Buzz card gains atk.
func _buzz() -> void:
	for v: Unit in _units():
		var a := _find(v, "buzz")
		var gain := int(a.get("n", 1 if v.inst.attachment == "megaphone" else 0))
		if gain > 0:
			v.fight_atk += gain
			_changed()


## Resolves one ability. Returns whether it did anything (a keyword that did counts for Buzz).
func _effect(u: Unit, a: Dictionary, depth: int, queue: Array, echo_round: int) -> bool:
	if a.has("window") and not _deadline(a.window):
		return false
	match a.type:
		"haste", "meeting", "forms", "forms_if_credited", "double_forms":
			var targets := _targets(u, a.to)
			var did_effect := false
			for v: Unit in targets:
				match a.type:
					"haste":
						_haste(v, a.n)
						_fx(u, v, "haste", a.n)
						did_effect = true
					"meeting":
						if v.inst.attachment != "headphones":
							v.meeting += _ticks(a.n)
							_log(v, "Meeting", 0)
							_fx(u, v, "meeting", a.n)
							did_effect = true
					"forms", "forms_if_credited":
						var forms_before := v.forms
						var count := int(a.n)
						if a.type == "forms_if_credited" and v.last_credit > u.last_forms_check:
							count += int(a.bonus)
						_add_forms(v, count)
						if v.forms > forms_before:
							_fx(u, v, "forms", v.forms - forms_before)
							did_effect = true
					"double_forms":
						var doubled_before := v.forms
						_add_forms(v, v.forms)
						if v.forms > doubled_before:
							_fx(u, v, "forms", v.forms - doubled_before)
							did_effect = true
			return did_effect
		"take_forms":
			for v in _neighbors(u):
				var moved := mini(v.forms, int(cfg.forms_cap) - u.forms)
				if moved > 0 and not _has(u, "no_forms"):
					v.forms -= moved
					u.forms += moved
					_fx(v, u, "forms", moved)
		"pass_forms_left":
			var left := _neighbor(u, -1)
			if u.forms > 0 and left != null and not _has(left, "no_forms"):
				_add_forms(left, u.forms + int(a.extra))
				_fx(u, left, "forms", u.forms + int(a.extra))
				u.forms = 0
		"shred":
			for v: Unit in _targets(u, "most_forms"):
				_fx(v, u, "shred", v.forms)
				_score(u, v.forms * int(a.n), "Shreds")
				v.forms = 0
		"snack":
			snacks += int(a.n)
			_fx(u, u, "snack", a.n)
			return true
		"snack_per_tribe":
			var tribes := {}
			for v: Unit in _units():
				for t: String in _tribes(v):
					tribes[t] = true
			snacks += tribes.size() * int(a.n)
			_fx(u, u, "snack", tribes.size() * int(a.n))
			return not tribes.is_empty()
		"jam_self":
			if (u.attacks + 1) % int(a.every) == 0:
				var before := u.jam
				_apply_jam(u, a.n)
				return u.jam > before
		"fix":
			var fixed := false
			for v in _targets(u, a.to):
				if v.jam > 0:
					_fx(u, v, "fix", 0)
					_fix(u, v, int(a.get("gain", 0)), depth, queue)
					fixed = true
			return fixed
		"fix_or_haste":
			var jammed: Array = _targets(u, "highest_jammed")
			if not jammed.is_empty():
				for v: Unit in jammed:
					_fx(u, v, "fix", 0)
					_fix(u, v, 0, depth, queue, echo_round)
				return true
			var hasted := _targets(u, "slowest_other")
			for v: Unit in hasted:
				_haste(v, a.n)
				_fx(u, v, "haste", a.n)
			return not hasted.is_empty()
		"swap_random":
			var near := _neighbors(u)
			if not near.is_empty():
				var v: Unit = near[rng.randi_range(0, near.size() - 1)]
				var i := items.find(u)
				var j := items.find(v)
				items[i] = v
				items[j] = u
		"reply_all":
			for v in _targets(u, "others"):
				v.fight_atk += int(a.atk)
				v.progress -= _ticks(a.delay)
				_fx(u, v, "buff", a.atk)
		"fish":
			var left := _neighbor(u, -1)
			var right := _neighbor(u, 1)
			if left != null:
				items.erase(left)
				items.push_front(left)
				_again(u, left, depth, queue, {"nth": echo_round})
			if right != null:
				items.erase(right)
				items.append(right)
				_again(u, right, depth, queue, {"nth": echo_round})
		"end_meetings":
			for v in _neighbors(u):
				_end_meeting(v)
		"buff":
			for v: Unit in _targets(u, a.to):
				v.fight_atk += int(a.n)
				_fx(u, v, "buff", a.n)
		"swap_next":
			var near := _neighbor(u, 1)
			if near == null:
				near = _neighbor(u, -1)
			if near != null:
				var i := items.find(u)
				var j := items.find(near)
				items[i] = near
				items[j] = u
		"commons_attack":
			for v in _neighbors(u):
				if v.card.rarity == "C":
					_again(u, v, depth, queue, {"nth": echo_round})
		"mandatory_fun":
			var others := _targets(u, "others")
			for v: Unit in others:
				_again(u, v, depth, queue, {"nth": echo_round})
			for v: Unit in others:
				queue.append({"u": v, "depth": depth + 1, "jam": 1})
		"fire_drill":
			for v in _targets(u, "others"):
				v.progress = 0
				_end_meeting(v)
				v.fight_atk += int(a.n)
			_log(u, "FIRE DRILL", 0)
		"grow_day":
			u.inst.day_atk += int(a.n)
			u.inst.gained += int(a.n)
	return false


func _promote(u: Unit) -> void:
	var a := _find(u, "promote")
	if a.is_empty() or u.inst.promoted or u.inst.day_attacks < maxi(1, int(a.n) - (3 if "fast_track" in policies else 0)):
		return
	u.inst.promoted = true
	u.inst.day_atk += int(a.get("atk", 0))
	_log(u, "Promoted!", 0)
	_buzz()


func _burn_out(u: Unit, depth: int, queue: Array) -> void:
	var right := _neighbor(u, 1)
	for side in [-1, 1]:
		var supervisor := _neighbor(u, side)
		if supervisor == null:
			continue
		var shift := _find(supervisor, "on_neighbor_burnout")
		if shift.is_empty():
			continue
		var teammate := _neighbor(supervisor, side)
		if teammate != null:
			teammate.fight_atk += int(shift.n)
			_fx(supervisor, teammate, "buff", shift.n)
			_again(supervisor, teammate, depth, queue)
	u.burned = true
	u.inst.burned_today = true
	_log(u, "Burned out", 0)
	_buzz()
	if "exit_interviews" in policies:
		for v: Unit in _units():
			_haste(v, 2.0)
	if right != null and _has(right, "copy_burned_left"):
		right.card = u.card
		right.fight_atk = u.fight_atk
		right.set_abilities(u.card.abilities.duplicate(true))
		_any_mute = _any_mute or right.mutes
		right.fight_atk += maxi(u.fight_atk - right.fight_atk, 0)
		_log(right, "Now: " + u.card.name, 0)


func _leftovers(u: Unit, good_only := false) -> void:
	var pool: Array = cfg.leftovers_effects
	if good_only:
		pool = pool.filter(func(e: Array) -> bool: return e[0] in ["best", "sugar", "sharing", "seconds"])
	var pick: Array = pool[rng.randi_range(0, pool.size() - 1)]
	_log(u, pick[1] + "!", 0)
	match pick[0]:
		"best":
			u.doubled = true
		"sugar":
			u.halved = true
		"sharing":
			for v in _neighbors(u):
				v.fight_atk += 3
		"seconds":
			u.seconds_helping = true
		"coma":
			_apply_jam(u, 2)
		"smell":
			for v in _neighbors(u):
				v.fight_atk -= 2
		"indigestion":
			u.timer_add += 2.0
		"restroom":
			items.erase(u)
			items.append(u)
			if u.inst.attachment != "headphones":
				u.meeting += _ticks(5.0)


# --- board queries ----------------------------------------------------------

## Whether a unit occupies its slots. Burned out, sitting out and Volunteers count as empty.
func _present(u: Unit) -> bool:
	return not u.burned and not u.is_empty_desk and not u.inst.mods.get("out", false)


## Every unit on the board, burned out or not.
func _units_all() -> Array:
	return items.filter(func(v: Variant) -> bool: return v != null)


func _units() -> Array:
	return items.filter(func(v: Variant) -> bool: return v != null and _present(v))


## Board units (Volunteers included, so they are listed), then Remote reserves.
func _everyone() -> Array:
	return items.filter(func(v: Variant) -> bool: return v != null) + remotes


func _neighbor(u: Unit, side: int) -> Unit:
	var i := items.find(u)
	var j := i + side
	if i < 0 or j < 0 or j >= items.size() or items[j] == null or not _present(items[j]):
		return null
	return items[j]


## Physical slot offset of a minion in the compacted fight order. Large cards are stored once,
## so their occupied slots must be included when checking edge/centre desk positions.
func _slot_of(u: Unit) -> int:
	var index := items.find(u)
	if index < 0:
		return -1
	var slot := 0
	for i in range(index):
		var preceding: Variant = items[i]
		slot += 1 if preceding == null else preceding.size
	return slot


func _neighbors(u: Unit) -> Array:
	return [_neighbor(u, -1), _neighbor(u, 1)].filter(func(v: Variant) -> bool: return v != null)


func _targets(u: Unit, to: String) -> Array:
	match to:
		"right", "left":
			var v := _neighbor(u, 1 if to == "right" else -1)
			return [] if v == null else [v]
		"neighbors":
			return _neighbors(u)
		"others":
			return _units().filter(func(v: Unit) -> bool: return v != u)
		"all":
			return _units()
		"self":
			return [u]
		"random":
			return _pick(_units(), 1)
		"random2":
			return _pick(_units(), 2)
		"random_other":
			return _pick(_targets(u, "others"), 1)
		"highest":
			return _highest(_targets(u, "others"), 1)
		"highest2":
			return _highest(_targets(u, "others"), 2)
		"highest_jammed":
			return _highest(_units().filter(func(v: Unit) -> bool: return v.jam > 0), 1)
		"most_forms":
			var best: Array = []
			for v: Unit in _units():
				if v.forms > 0 and (best.is_empty() or v.forms > best[0].forms):
					best = [v]
			return best
		"leftmost":
			return _targets(u, "others").slice(0, 1)
		"rightmost":
			var row := _targets(u, "others")
			return row.slice(row.size() - 1)
		"ends":
			var row := _targets(u, "others")
			return row if row.size() < 2 else [row.front(), row.back()]
		"synced":
			return _targets(u, "others").filter(func(v: Unit) -> bool: return _synced.has(v.uid))
		"slowest_other":
			var rest := _targets(u, "others")
			rest.sort_custom(func(a: Unit, b: Unit) -> bool: return _period(a) > _period(b))
			return rest.slice(0, 1)
		"slowest":
			var slow: Array = []
			for v: Unit in _units():
				if slow.is_empty() or _period(v) > _period(slow[0]):
					slow = [v]
			return slow
	return []


## Up to count different units, at random.
func _pick(pool: Array, count: int) -> Array:
	var left := pool.duplicate()
	var out: Array = []
	while out.size() < count and not left.is_empty():
		out.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return out


## The count units with the most atk; ties go to the leftmost.
func _highest(pool: Array, count: int) -> Array:
	var left := pool.duplicate()
	var out: Array = []
	while out.size() < count and not left.is_empty():
		var best: Unit = left[0]
		for v: Unit in left:
			if _atk(v) > _atk(best):
				best = v
		out.append(best)
		left.erase(best)
	return out


func _abilities(u: Unit) -> Array:
	var list := u.abil
	if u.inst.promoted:
		for a: Dictionary in u.abil:
			if a.has("grant"):
				list = list + a.grant
	if not _any_mute:
		return list
	for v in _neighbors(u):
		if v.mutes:
			return list.filter(func(a: Dictionary) -> bool: return not a.has("kw"))
	return list


func _find(u: Unit, type: String) -> Dictionary:
	for a: Dictionary in _abilities(u):
		if a.type == type:
			return a
	return {}


func _has(u: Unit, type: String) -> bool:
	return not _find(u, type).is_empty()


func _tribes(u: Unit) -> Array:
	var out: Array = []
	var near: Array = [u]
	if "open_floor_plan" in policies:
		near.append_array(_neighbors(u))
	for v: Unit in near:
		if v.card.tribe != "" and not v.card.tribe in out:
			out.append(v.card.tribe)
		if v.inst.attachment == "exec_lanyard" and not "Exec" in out:
			out.append("Exec")
	return out


func _empty_slots() -> int:
	var used := 0
	for v: Unit in _units():
		used += v.size
	# Each Empty Desk counts as two empty slots, so one more than it takes up.
	for v: Variant in items:
		if v != null and _has(v, "empty_desk"):
			used -= v.size
	return int(cfg.board_slots) - used


func _boss() -> Unit:
	for v: Unit in _units():
		if _has(v, "steals_credit"):
			return v
	return null


func _credit_targets(u: Unit, a: Dictionary) -> Array:
	if a.to == "last":
		if last_attacker == null or last_attacker == u or not _present(last_attacker):
			return []
		return [last_attacker]
	return _targets(u, a.to)


# --- numbers ----------------------------------------------------------------

## Current atk.
func _atk(u: Unit, depth := 0) -> int:
	if not _atk_cache.has(u.uid):
		_atk_cache[u.uid] = _atk_now(u, depth)
	return _atk_cache[u.uid]


func _atk_now(u: Unit, depth: int) -> int:
	var value: int = u.card.atk
	for base: String in ["base_highest_exec", "base_highest"]:
		if not _has(u, base):
			continue
		value = 0
		if depth < 4:
			for v: Unit in _units():
				if v != u and not _has(v, base) and (base == "base_highest" or "Exec" in _tribes(v)):
					value = maxi(value, _atk(v, depth + 1))
	var per_form := 1
	var filing := _find(u, "deadline_forms")
	if not filing.is_empty() and _deadline(filing.window):
		per_form = int(filing.n)
	value += int(u.inst.day_atk) + u.forms * per_form + u.fight_atk + int(u.meet_bonus)
	value += int(globals.get("day_atk", 0))
	value += int(globals.get("dept_atk", {}).get(u.card.get("dept", ""), 0))
	value += int({"headphones": 3, "exec_lanyard": 2}.get(u.inst.attachment, 0))
	if u.inst.pip:
		value += 10
	if globals.get("birthday", false):
		value += 2
	if globals.get("retreat", false):
		value += 2
	if u.remote:
		return maxi(value, 0)

	var present := _units()
	for a: Dictionary in _abilities(u):
		match a.type:
			"atk_if_only_exec":
				if not present.any(func(v: Unit) -> bool: return v != u and "Exec" in _tribes(v)):
					value += int(a.n)
			"atk_per_empty":
				value += int(a.n) * _empty_slots()
	for v: Unit in present:
		var burned := _find(v, "all_atk_per_burned")
		if not burned.is_empty():
			value += int(burned.n) * _everyone().filter(func(w: Unit) -> bool: return w.burned).size()
	for v: Variant in items:
		if v != null and v != u and v.inst.mods.get("out", false) and not u.inst.mods.get("out", false):
			value += 4
	var near := _neighbors(u)
	if near.any(func(v: Unit) -> bool: return v.mutes):
		value += 5
	if "corner_offices" in policies and not present.is_empty() and (u == present.front() or u == present.back()):
		value += 3
	if "cross_training" in policies and near.size() == 2:
		var mine := _tribes(u)
		if near.all(func(v: Unit) -> bool:
				var theirs := _tribes(v)
				return theirs != mine and not theirs.any(func(t: String) -> bool: return t in mine)):
			value += 2
	if "clean_desk" in policies:
		value += _empty_slots()
	if "hot_desking" in policies and present.any(func(v: Unit) -> bool: return v != u and _period(v) == _period(u)):
		value += 3
	if u.doubled:
		value *= 2
	if "lean_staffing" in policies and present.size() <= 4:
		value = int(value * 1.5)
	return maxi(value, 0)


## Swing timer in ticks: overrides, then flat changes, then percentages, then the floor.
func _period(u: Unit) -> int:
	if not _period_cache.has(u.uid):
		_period_cache[u.uid] = _period_now(u)
	return _period_cache[u.uid]


func _period_now(u: Unit) -> int:
	var seconds: float = u.card.timer
	for v in _neighbors(u):
		if _has(v, "match_timer"):
			seconds = v.card.timer
	var rush := _find(u, "deadline_timer")
	if not rush.is_empty() and _deadline(rush.window):
		seconds = rush.timer
	seconds += u.timer_add
	if u.inst.attachment == "standing_desk":
		seconds -= 1.0
	var per_empty := _find(u, "timer_per_empty")
	if not per_empty.is_empty():
		seconds -= float(per_empty.n) * _empty_slots()
	var i := items.find(u)
	if "open_door" in policies and i >= 0:
		if i == 0 or i == items.size() - 1 or items[i - 1] == null or items[i + 1] == null:
			seconds -= 0.5
	if u.inst.mods.get("energy", false):
		seconds *= 0.6
	if u.halved:
		seconds *= 0.5
	var minimum := maxf(cfg.min_timer, per_empty.get("minimum", 0.0))
	return maxi(_ticks(seconds), _ticks(minimum))


func _ticks(seconds: float) -> int:
	return roundi(seconds / tick)


func _deadline(window: float) -> bool:
	return now > end_tick - _ticks(window)


func _end_meeting(u: Unit) -> void:
	u.meeting = 0
	var seconds := floori(u.meeting_elapsed * tick)
	u.meeting_elapsed = 0
	if seconds == 0:
		return
	for v in _neighbors(u):
		var treat := _find(v, "on_meeting_snack")
		if not treat.is_empty():
			snacks += int(treat.n)
			_fx(v, v, "snack", treat.n)
			_buzz()
		var minutes := _find(v, "on_meeting_end")
		if not minutes.is_empty():
			var before := u.forms
			_add_forms(u, mini(int(minutes.max), int(minutes.n) * seconds))
			if u.forms > before:
				_fx(v, u, "forms", u.forms - before)
				_buzz()


func _meeting_rate(u: Unit) -> float:
	var rate: float = cfg.meeting_rate
	for v: Unit in _units():
		var a := _find(v, "meeting_rate")
		if not a.is_empty():
			rate = maxf(rate, a.n)
	return rate


func _haste(u: Unit, seconds: float) -> void:
	var a := _find(u, "haste_multiplier")
	u.progress += _ticks(seconds) * (1 if a.is_empty() else int(a.n))


func _apply_jam(u: Unit, stacks: float) -> void:
	if _has(u, "cant_jam") or u.inst.attachment == "headphones":
		return
	u.jam += int(stacks)
	var meal := _find(u, "snack_on_jam")
	if not meal.is_empty():
		snacks += int(meal.n)
		_fx(u, u, "snack", meal.n)
		_buzz()


func _fix(by: Unit, u: Unit, gain: int, depth: int, queue: Array, nth := 0) -> void:
	if u.jam <= 0:
		return
	u.jam = 0
	u.fight_atk += gain
	for v in _neighbors(u):
		var ticket := _find(v, "on_fix")
		if ticket.is_empty() or now < v.next_ticket:
			continue
		v.next_ticket = now + _ticks(1.0)
		var before := u.forms
		_add_forms(u, ticket.n)
		if u.forms > before:
			_fx(v, u, "forms", u.forms - before)
			_buzz()
		snacks += int(ticket.snacks)
		_fx(v, v, "snack", ticket.snacks)
		_buzz()
	var refill := _find(u, "snack_on_fix")
	if not refill.is_empty():
		snacks += int(refill.n)
		_fx(u, u, "snack", refill.n)
		_buzz()
	_log(u, "Fixed", 0)
	_again(by, u, depth, queue, {"nth": nth})


func _add_forms(u: Unit, count: float) -> void:
	if not _has(u, "no_forms"):
		u.forms = mini(u.forms + int(count), int(cfg.forms_cap))


# --- output -----------------------------------------------------------------

func _score(u: Unit, amount: int, text: String, sources: Array = []) -> void:
	total += amount
	if now <= _ticks(10):
		early_damage += amount
	if now > end_tick - _ticks(10):
		late_damage += amount
	events.append({"t": now, "uid": u.uid, "amount": amount, "text": text, "attack": true,
			"sources": sources})


func _log(u: Unit, text: String, amount: int, extra := {}) -> void:
	if record:
		var event := {"t": now, "uid": u.uid, "amount": amount, "text": text, "attack": false}
		event.merge(extra, true)
		events.append(event)


## A visual-only event: something passing from one card to another.
func _fx(from: Unit, to: Unit, kind: String, n: float) -> void:
	if record:
		events.append({"t": now, "uid": from.uid, "to": to.uid, "fx": kind, "n": n, "amount": 0,
				"text": "", "attack": false})


func _frame() -> Dictionary:
	var order: Array = []
	var units := {}
	for v: Variant in items:
		order.append(0 if v == null else v.uid)
	for u: Unit in _everyone():
		units[u.uid] = {
			"fill": clampf(float(u.progress) / _period(u), 0.0, 1.0), "timer": _period(u) * tick,
			"atk": _atk(u), "jam": u.jam, "forms": u.forms, "meeting": u.meeting * tick,
			"burned": u.burned, "waiting": maxf((u.onboard_until - now) * tick, 0.0)}
	return {"order": order, "units": units, "snacks": snacks, "total": total}
