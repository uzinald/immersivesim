extends RefCounted
## Loads the card game's data files once. Cards and numbers live in the JSON, not in code.

const DIR := "res://minigame/data/"

static var _cache := {}


static func _load(file: String) -> Variant:
	if not _cache.has(file):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + file + ".json"))
		assert(parsed != null, "Bad card data file: " + file)
		_cache[file] = parsed
	return _cache[file]


static func _by_id(file: String) -> Dictionary:
	var key := file + "#id"
	if not _cache.has(key):
		var map := {}
		for entry: Dictionary in _load(file):
			map[entry.id] = entry
		_cache[key] = map
	return _cache[key]


static func config() -> Dictionary:
	return _load("config")


static func cards() -> Dictionary:
	return _by_id("cards")


static func policies() -> Dictionary:
	return _by_id("policies")


static func consumables() -> Dictionary:
	return _by_id("consumables")


## Doors, events and memos, by id.
static func events() -> Dictionary:
	return _by_id("events")


## A minion instance's card: the Tripled stats, text and abilities once three copies merged.
static func card(inst: Dictionary) -> Dictionary:
	var level := int(inst.get("level", 1))
	var base: Dictionary = cards()[inst.id]
	if level <= 1:
		return base
	var key := "%s:%d" % [inst.id, level]
	if not _leveled.has(key):
		_leveled[key] = _level_up(base, level)
	return _leveled[key]


static var _leveled := {}
const _LEVEL_ATK := [1.0, 1.0, 1.5, 2.25]
const _LEVEL_EFFECT := [1.0, 1.0, 1.5, 2.0]


## Two and three star copies hit harder and have bigger numbers. A three star with no number
## to grow gets Echo instead.
static func _level_up(base: Dictionary, level: int) -> Dictionary:
	var out := base.duplicate(true)
	out.atk = ceili(base.atk * _LEVEL_ATK[level])
	var changes: Array = []
	for a: Dictionary in out.abilities:
		_grow(a, _LEVEL_EFFECT[level], changes)
	var text: String = out.text
	var pattern := RegEx.create_from_string("(\\+|\\()(\\d+)(?![0-9%])")
	var found := pattern.search_all(text)
	found.reverse()
	for m: RegExMatch in found:
		for change: Array in changes:
			if int(m.get_string(2)) == change[0]:
				text = text.substr(0, m.get_start(2)) + str(change[1]) + text.substr(m.get_end(2))
				break
	if level >= 3 and changes.is_empty():
		out.abilities.append({"kw": "echo", "type": "echo"})
		text += ". Echo"
	out.text = text
	return out


static func _grow(a: Dictionary, factor: float, changes: Array) -> void:
	var type: String = a.type
	for key: String in ["n", "bonus", "amount", "burned_bonus", "atk", "gain"]:
		if not a.has(key):
			continue
		# Costs, targets and drawbacks don't grow.
		if key == "n" and type in ["promote", "onboarding", "eat", "jam_self", "jam_random_start", "deadline_timer",
				"timer_per_empty", "patch"]:
			continue
		var bigger := ceili(float(a[key]) * factor)
		if bigger != int(a[key]):
			changes.append([int(a[key]), bigger])
			a[key] = bigger
	for list: String in ["grant", "grant2"]:
		for g: Dictionary in a.get(list, []):
			_grow(g, factor, changes)


## A minion's departments, including any it picked up today.
static func depts_of(inst: Dictionary) -> Array:
	var out: Array = card(inst).get("depts", []).duplicate()
	var extra: Array = inst.get("extra_depts", []).duplicate()
	if inst.get("attachment", "") == "exec_lanyard":
		extra.append("exec")
	for d: String in extra:
		if not d in out:
			out.append(d)
	return out


## Desks each department fills: a size 3 minion counts 3. Copies of the same minion count once.
static func dept_counts(board: Array, policies: Array) -> Dictionary:
	var seen := {}
	for inst: Variant in board:
		if inst != null:
			for d: String in depts_of(inst):
				if not seen.has(d):
					seen[d] = {}
				seen[d][inst.id] = int(card(inst).size)
	var out := {}
	for d: String in seen:
		out[d] = 0
		for size: int in seen[d].values():
			out[d] += size
	if "open_floor_plan" in policies and not out.is_empty():
		var largest: String = out.keys()[0]
		for d: String in out:
			if out[d] > out[largest]:
				largest = d
		out[largest] += 1
	return out


## How many of a department's bonuses a count has unlocked.
static func tier(dept: String, count: int) -> int:
	return config().bonuses[dept].filter(func(b: Array) -> bool: return count >= int(b[0])).size()


## The assignments to attack, one per round.
static func enemies() -> Array:
	return _load("enemies")


## A minion's state that lasts for the day.
static func new_instance(card_id: String, uid: int) -> Dictionary:
	return {"uid": uid, "id": card_id, "day_atk": 0, "day_attacks": 0, "promoted": false,
			"gained": 0, "attachment": "", "mods": {}, "level": 1, "pip": false, "quick": 0, "extra_depts": []}
