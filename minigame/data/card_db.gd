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
	var base: Dictionary = cards()[inst.id]
	if not inst.get("tripled", false):
		return base
	var out := base.duplicate()
	out.merge(base.triple, true)
	return out


## The assignments to attack, one per round.
static func enemies() -> Array:
	return _load("enemies")


## A minion's state that lasts for the day.
static func new_instance(card_id: String, uid: int) -> Dictionary:
	return {"uid": uid, "id": card_id, "day_atk": 0, "day_attacks": 0, "promoted": false,
			"gained": 0, "attachment": "", "mods": {}, "tripled": false, "pip": false}
