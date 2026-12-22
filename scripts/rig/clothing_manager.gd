extends Node
# Equips and unequips clothing (art/clothing.json). See docs/clothing.md.
#
# An item occupies body slots (equipping one removes any worn item sharing a slot) and is made of
# pieces:
#   replace: swaps a body part's polygon for another manifest variant of that part (hips ->
#            jeanshorts). Unequipping puts the "base" variant back.
#   overlay: adds a new skinned Polygon2D. It reuses a body slot's bone weighting, can be made more
#            rigid, can pin an edge (e.g. a collar) to a bone, and can follow the deformation of
#            the body parts under it (belly pressed, weight growth) with a bit of lag.

signal equipment_changed(item_id: String, equipped: bool, displaced: Array)

const CLOTHING_PATH := "res://art/clothing.json"
const LAYOUT_PATH := "res://art/layout.json"
const MANIFEST_PATH := "res://art/manifest.json"
const MAP_CONVENTION := "res://art/morph_maps/%s_%s.png" # <part>_<variant>.png
const SceneBuilder := preload("res://tools/character_scene_builder.gd")
const ART_TRANSITION_SHADER := preload("res://shaders/art_transition.gdshader")
const TRIM_PADDING := 2
# Overlays weighted from an arm follow that arm's rubbing and slapping unless the piece has its own
# "follow" list.
const ARM_PARTS := ["arm_right", "arm_left"]
const FRONT_BELLY := "belly_transition_front"
# Texture keys a replace piece may set (all paths, see docs/clothing.md).
const CONFIG_KEYS := ["next_art", "landmark_map", "height_map", "reveal_map", "shading", "next_shading",
	"line_first", "line_next",
	"next_art_2", "landmark_map_2", "next_shading_2", "line_third"]

# Wardrobe tab an item is listed under unless the item sets "category" itself.
const CATEGORY_BY_SLOT := {
	"torso": "tops", "chest": "tops", "arms": "tops", "belly": "tops",
	"hips": "bottoms", "thighs": "bottoms", "lower_legs": "legs",
}

var slots: Array = []
var _items: Dictionary = {}
var _order: Array = []
var _available: Dictionary = {} # "slot|variant" -> layout entry
var _manifest_slots: Dictionary = {}
var _equipped: Array = []
var _inventory: Array = []
var _overlays: Dictionary = {} # item id -> overlay records
var _replaced: Dictionary = {} # item id -> body parts whose variant it replaced
var _covers: Dictionary = {} # item id -> {node, reveal_map} for waist-covering pieces
var _staged: Array = [] # nodes whose layer depends on the weight stage
var _grid_cache: Dictionary = {}
var _stage := 1
var _character: Node2D
var _shading
var _interaction
var _params: RigParams
var _builder := SceneBuilder.new()


func setup(character: Node2D, shading, interaction, params: RigParams) -> void:
	_character = character
	_shading = shading
	_interaction = interaction
	_params = params
	if not _load_layout() or not _load_items():
		return
	_prewarm_art()
	_stage = _current_stage()
	_detect_equipped()
	for id in _order:
		if _items[id].get("default_equipped", false) and not is_equipped(id):
			equip(id)


# The nearest drawn stage; per-stage layers switch halfway between two of them.
func _current_stage() -> int:
	return clampi(roundi(_params.stage_position()) + 1, 1, _params.stage_count())


# --- Public API ---

func item_label(id: String) -> String:
	return str(_items.get(id, {}).get("label", id))


func item_slots(id: String) -> Array:
	return _items.get(id, {}).get("slots", []).duplicate()


func is_equipped(id: String) -> bool:
	return _equipped.has(id)


func equipped() -> Array:
	return _equipped.duplicate()


func inventory_ids() -> Array:
	var result: Array = []
	for id in _order:
		if _inventory.has(id):
			result.append(id)
	return result


func occupant(slot: String) -> String:
	for id in _equipped:
		if item_slots(id).has(slot):
			return id
	return ""


# The slot that shows the item at full strength in the equipment screen; the item's other slots show
# a greyed copy. Defaults to the first entry of "slots"; set "primary_slot" on an item to override.
func item_primary_slot(id: String) -> String:
	var item: Dictionary = _items.get(id, {})
	var slot_list: Array = item.get("slots", [])
	var primary := str(item.get("primary_slot", ""))
	if slot_list.has(primary):
		return primary
	return str(slot_list[0]) if not slot_list.is_empty() else ""


# Wardrobe tab: "tops", "bottoms", "legs" or "accessories". An item's own "category" wins; otherwise
# it follows the item's primary slot.
func item_category(id: String) -> String:
	var explicit := str(_items.get(id, {}).get("category", ""))
	if explicit != "":
		return explicit
	return str(CATEGORY_BY_SLOT.get(item_primary_slot(id), "accessories"))


# The art that makes up an item's picture, back to front: [{texture, offset, layer}]. Textures are
# full-canvas (offset zero) unless the piece supplies already trimmed art placed at x, y.
func item_icon_layers(id: String) -> Array:
	var result: Array = []
	for piece in _items.get(id, {}).get("pieces", []):
		var texture: Texture2D = null
		var offset := Vector2.ZERO
		var layer := 0.0
		match str(piece.get("kind", "")):
			"overlay":
				texture = _load_texture(str(piece.get("texture", "")))
				if piece.has("x") and piece.has("y"):
					offset = Vector2(float(piece["x"]), float(piece["y"]))
				var from := str(piece.get("weights", {}).get("from", "torso"))
				var body: Dictionary = _available.get(from + "|base", {})
				layer = float(_layer_table(piece.get("layer"), float(body.get("layer", 50.0)) + 0.5)[1])
			"replace":
				var target := str(piece.get("target", ""))
				var variant := str(piece.get("variant", id))
				var entry: Dictionary = _available.get("%s|%s" % [target, variant], {})
				if entry.is_empty():
					continue
				var stages: Dictionary = _manifest_slots.get(target, {}).get("variants", {}).get(variant, {}).get("stages", {})
				if stages.has("w1"):
					texture = _load_texture(str(stages["w1"]))
				else:
					texture = _load_texture(str(entry.get("texture", "")))
					offset = Vector2(float(entry.get("x", 0)), float(entry.get("y", 0)))
				layer = float(_layer_table(piece.get("layer"), float(entry.get("layer", 50.0)))[1])
		if texture != null:
			result.append({"texture": texture, "offset": offset, "layer": layer})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["layer"] < b["layer"])
	return result


# Adds an item definition at runtime (same shape as an entry of art/clothing.json "items").
func register_item(id: String, definition: Dictionary) -> bool:
	for slot in definition.get("slots", []):
		if not slots.has(slot):
			push_error("Clothing item %s uses unknown slot: %s" % [id, slot])
			return false
	if not _items.has(id):
		_order.append(id)
		_inventory.append(id)
	_items[id] = definition
	return true


func toggle(id: String) -> void:
	if is_equipped(id):
		unequip(id)
	else:
		equip(id)


# Returns the ids of the items that had to come off to make room.
func equip(id: String) -> Array:
	if not _items.has(id):
		push_error("Unknown clothing item: " + id)
		return []
	if is_equipped(id):
		return []
	var displaced: Array = []
	for other in _equipped.duplicate():
		if _slots_overlap(other, id):
			displaced.append(other)
			_remove_item(other)
	if not _add_item(id):
		_remove_item(id)
		for other in displaced:
			if _add_item(other):
				_equipped.append(other)
		push_error("Could not equip clothing item: " + id)
		return []
	_equipped.append(id)
	_finish_change()
	for other in displaced:
		equipment_changed.emit(other, false, [])
	equipment_changed.emit(id, true, displaced)
	return displaced


func unequip(id: String) -> bool:
	if not is_equipped(id):
		return false
	_remove_item(id)
	_finish_change()
	equipment_changed.emit(id, false, [])
	return true


# --- Loading ---

func _read_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Cannot open " + path)
		return null
	return JSON.parse_string(file.get_as_text())


func _load_layout() -> bool:
	var layout = _read_json(LAYOUT_PATH)
	if not layout is Dictionary or not layout.has("available"):
		push_error("art/layout.json has no 'available' variants. Run tools/prepare_pieces.py.")
		return false
	for entry in layout["available"]:
		_available["%s|%s" % [entry["slot"], entry["variant"]]] = entry
	var manifest = _read_json(MANIFEST_PATH)
	if manifest is Dictionary:
		_manifest_slots = manifest.get("slots", {})
	return true


func _load_items() -> bool:
	var data = _read_json(CLOTHING_PATH)
	if not data is Dictionary:
		push_error("Invalid art/clothing.json")
		return false
	slots = data.get("slots", [])
	var items: Dictionary = data.get("items", {})
	for id in items:
		register_item(str(id), items[id])
	return true


# The generated scene already shows whichever outfit prepare_pieces.py baked in, so an item whose
# replace pieces are all visible right now counts as worn.
func _detect_equipped() -> void:
	for id in _order:
		var targets: Array = []
		var matches := true
		for piece in _items[id].get("pieces", []):
			if piece.get("kind") != "replace":
				continue
			var node := _character.get_node_or_null(str(piece["target"])) as Polygon2D
			if node == null or str(node.get_meta("variant", "base")) != str(piece.get("variant", id)):
				matches = false
			targets.append(str(piece["target"]))
		if matches and not targets.is_empty():
			_equipped.append(id)
			_replaced[id] = targets
			for piece in _items[id]["pieces"]:
				if piece.get("kind") == "replace":
					var node := _character.get_node(str(piece["target"])) as Polygon2D
					_register_staged(node, _layer_table(piece.get("layer"), float(node.get_meta("layer", 0.0))))


func _slots_overlap(first: String, second: String) -> bool:
	var other_slots := item_slots(second)
	for slot in item_slots(first):
		if other_slots.has(slot):
			return true
	return false


# --- Adding and removing ---

func _set_parts_hidden(id: String, hidden: bool) -> void:
	# Optional item key "hide_parts": body parts not drawn while the item is worn. They are made
	# transparent instead of invisible so they keep deforming (overlays follow them) and stay
	# touchable (the interaction hit test skips invisible polygons).
	var replaced: Array = _replaced.get(id, [])
	for part in _items[id].get("hide_parts", []):
		if replaced.has(str(part)):
			continue
		var node := _character.get_node_or_null(str(part)) as CanvasItem
		if node != null:
			node.self_modulate.a = 0.0 if hidden else 1.0


func _add_item(id: String) -> bool:
	_set_parts_hidden(id, true)
	return _apply_item_pieces(id)


func _apply_item_pieces(id: String) -> bool:
	for piece in _items[id].get("pieces", []):
		if not _piece_active(piece):
			continue
		match str(piece.get("kind", "")):
			"replace":
				if not _apply_replace(id, piece):
					return false
			"overlay":
				if not _apply_overlay(id, piece):
					return false
			_:
				push_error("Unknown clothing piece kind in %s: %s" % [id, piece.get("kind")])
				return false
	return true


func _remove_item(id: String) -> void:
	_set_parts_hidden(id, false)
	_clear_item_pieces(id)
	_equipped.erase(id)


func _clear_item_pieces(id: String) -> void:
	for record in _overlays.get(id, []):
		var node: Polygon2D = record["node"]
		_unregister_staged(node)
		_character.remove_child(node)
		node.queue_free()
	_overlays.erase(id)
	_covers.erase(id)
	for target in _replaced.get(id, []):
		var base = _available.get(str(target) + "|base")
		if base == null:
			push_error("No base variant to restore for: " + str(target))
			continue
		_swap_piece(str(target), base, {})
	_replaced.erase(id)


func _resync_item(id: String) -> void:
	_clear_item_pieces(id)
	if not _apply_item_pieces(id):
		push_error("Could not reapply clothing item at the new weight stage: " + id)
	_set_parts_hidden(id, true)


func _piece_active(piece: Dictionary) -> bool:
	return not piece.has("stage") or int(piece["stage"]) == _stage


func _has_stage_pieces(id: String) -> bool:
	for piece in _items[id].get("pieces", []):
		if piece.has("stage"):
			return true
	return false


func _finish_change() -> void:
	_interaction.resort_surfaces()
	var cover := _waist_cover()
	_shading.configure_waist_cover(cover.get("node"), cover.get("reveal_map"))
	if cover.has("reveal_map"):
		_interaction.set_belly_reveal(cover["reveal_map"])
	_shading.place_front_belly()
	_rebuild_follows()


func _waist_cover() -> Dictionary:
	for id in _equipped:
		var cover = _covers.get(id)
		if cover is Dictionary and is_instance_valid(cover.get("node")):
			return cover
	return {}


func _apply_replace(id: String, piece: Dictionary) -> bool:
	var target := str(piece.get("target", ""))
	var variant := str(piece.get("variant", id))
	var entry = _available.get("%s|%s" % [target, variant])
	if entry == null:
		push_error("Clothing %s: no variant '%s' for part '%s' in art/layout.json." % [id, variant, target])
		return false
	var parts: Array = _replaced.get(id, [])
	parts.append(target)
	_replaced[id] = parts
	var ok := _swap_piece(target, entry, piece, id)
	if ok and piece.get("reveal_map") != null:
		var node := _character.get_node_or_null(target) as Node2D
		var reveal_map := _load_texture(str(piece["reveal_map"]))
		if node != null and reveal_map != null:
			_covers[id] = {"node": node, "reveal_map": reveal_map}
	return ok


# Replaces a body part's polygon with another variant of the same slot.
func _swap_piece(target: String, entry: Dictionary, piece: Dictionary, item_id: String = "") -> bool:
	var old := _character.get_node_or_null(target) as Polygon2D
	if old == null:
		push_error("Character has no part named: " + target)
		return false
	var old_variant := str(old.get_meta("variant", "base"))
	var new_variant := str(entry["variant"])
	var table := _layer_table(piece.get("layer"), float(entry["layer"]))
	if old_variant == new_variant:
		_place(old, table[_stage])
		return true
	var data: Dictionary = entry.duplicate(true)
	data["layer"] = table[_stage]
	data["item"] = item_id
	if piece.has("traits"):
		data["traits"] = piece["traits"]
	if piece.has("response_scale"):
		data["response_scale"] = piece["response_scale"]
	_character.remove_child(old)
	var polygon: Polygon2D = _builder.create_piece(_character, data)
	if polygon == null:
		_character.add_child(old)
		return false
	polygon.material = old.material # shaded parts keep their material; _configure_part repoints it
	_unregister_staged(old)
	old.queue_free()
	_place(polygon, table[_stage])
	_register_staged(polygon, table)
	_interaction.rebuild_surface(target)
	_configure_part(target, _part_config(target, new_variant, piece, piece.is_empty()))
	_interaction.resort_surfaces()
	return true


# Textures for the variant now on a part. Restoring the base variant uses the original art; a
# clothing variant only morphs to weight 2 if it names both next_art and landmark_map (it never
# inherits the base's, which would turn pants back into bare legs). Optional keys such as
# height_map fall back to the base part's.
# Defaults come from art/manifest.json (the variant's w2 art and shading) and the naming
# convention art/morph_maps/<part>_<variant>.png; anything in the piece overrides them.
func _part_config(target: String, variant: String, piece: Dictionary, restoring: bool) -> Dictionary:
	var base: Dictionary = _shading.base_config(target)
	if restoring:
		return base
	var defaults := {}
	var entry: Dictionary = _manifest_slots.get(target, {}).get("variants", {}).get(variant, {})
	var stages: Dictionary = entry.get("stages", {})
	if stages.has("w2"):
		defaults["next_art"] = stages["w2"]
	if stages.has("w3"):
		defaults["next_art_2"] = stages["w3"]
	var second_convention := "res://art/morph_maps/%s_%s_2.png" % [target, variant]
	if ResourceLoader.exists(second_convention):
		defaults["landmark_map_2"] = second_convention
	var shading: Dictionary = entry.get("shading", {})
	if shading.has("w1"):
		defaults["shading"] = shading["w1"]
	if shading.has("w2"):
		defaults["next_shading"] = shading["w2"]
	if shading.has("w3"):
		defaults["next_shading_2"] = shading["w3"]
	var convention := MAP_CONVENTION % [target, variant]
	if ResourceLoader.exists(convention):
		defaults["landmark_map"] = convention
	var config := {}
	if base.has("height_map"):
		config["height_map"] = base["height_map"]
	for key in CONFIG_KEYS:
		var path = piece.get(key, defaults.get(key))
		if path != null:
			config[key] = _load_texture(str(path))
	if config.get("next_art") != null and config.get("landmark_map") == null:
		push_warning("%s/%s has weight-2 art but no landmark map (%s); it will not morph." % [target, variant, convention])
	return config


# Repoints the weight-2 morph, shader material and interaction data at the variant's textures.
func _configure_part(target: String, config: Dictionary) -> void:
	var next_art: Texture2D = config.get("next_art")
	var landmark_map: Texture2D = config.get("landmark_map")
	var positions: Texture2D = _interaction.configure_part_transition(target, landmark_map, next_art,
		config.get("landmark_map_2"), config.get("next_art_2"))
	if config.get("reveal_map") != null:
		_interaction.set_belly_reveal(config["reveal_map"])
	_shading.configure_part(target, config, positions)


func _load_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if not ResourceLoader.exists(path):
		push_warning("Missing clothing texture: " + path)
		return null
	return load(path) as Texture2D


# --- Trimmed art cache ---
# Decoding a full 2600x3600 canvas and trimming it used to happen on every equip (the main cause
# of the equip hitch). The trimmed art is now prepared once, on worker threads right after setup,
# and reused for every later equip.
var _art_cache: Dictionary = {} # texture path -> {image, texture, origin}
var _art_jobs: Dictionary = {} # texture path -> {id, result}


func _prewarm_art() -> void:
	for id in _order:
		for piece in _items[id].get("pieces", []):
			if str(piece.get("kind", "")) != "overlay" or piece.has("x"):
				continue
			var path := str(piece.get("texture", ""))
			if path.is_empty() or _art_cache.has(path) or _art_jobs.has(path):
				continue
			var result: Array = []
			_art_jobs[path] = {"id": WorkerThreadPool.add_task(_trim_art_task.bind(path, result)),
				"result": result}


# Worker thread: file decode + trim only (no scene or rendering access).
func _trim_art_task(path: String, result: Array) -> void:
	if not FileAccess.file_exists(path):
		return # exported build: the source PNG is not shipped; _get_art falls back to the texture
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	if used.size == Vector2i.ZERO:
		return
	used = used.grow(TRIM_PADDING).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	result.append({"image": image.get_region(used), "origin": Vector2(used.position)})


func _get_art(path: String) -> Dictionary:
	if _art_cache.has(path):
		return _art_cache[path]
	var data := {}
	if _art_jobs.has(path):
		var job: Dictionary = _art_jobs[path]
		WorkerThreadPool.wait_for_task_completion(job["id"])
		_art_jobs.erase(path)
		if not job["result"].is_empty():
			data = job["result"][0]
	if data.is_empty():
		var source := _load_texture(path)
		if source == null:
			return {}
		var image := source.get_image()
		if image == null or image.is_empty():
			return {}
		if image.is_compressed():
			image.decompress()
		var used := image.get_used_rect()
		if used.size == Vector2i.ZERO:
			return {}
		used = used.grow(TRIM_PADDING).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		data = {"image": image.get_region(used), "origin": Vector2(used.position)}
	data["texture"] = ImageTexture.create_from_image(data["image"])
	_art_cache[path] = data
	return data


func _exit_tree() -> void:
	for path in _art_jobs:
		WorkerThreadPool.wait_for_task_completion(_art_jobs[path]["id"])
	_art_jobs.clear()


# --- Overlays ---

func _apply_overlay(id: String, piece: Dictionary) -> bool:
	var path := str(piece.get("texture", ""))
	var image: Image
	var art_texture: Texture2D
	var origin := Vector2.ZERO
	if piece.has("x") and piece.has("y"):
		# Already trimmed art placed at x, y.
		var source := _load_texture(path)
		if source == null:
			push_error("Clothing %s: missing texture %s" % [id, path])
			return false
		image = source.get_image()
		if image == null or image.is_empty():
			push_error("Clothing %s: cannot read %s" % [id, path])
			return false
		if image.is_compressed():
			image.decompress()
		origin = Vector2(piece["x"], piece["y"])
	else:
		var art := _get_art(path)
		if art.is_empty():
			push_error("Clothing %s: cannot read or empty texture %s" % [id, path])
			return false
		image = art["image"]
		art_texture = art["texture"]
		origin = art["origin"]
	var plan: Dictionary = piece.get("weights", {})
	var body_slot := str(plan.get("from", "torso"))
	var body = _available.get(body_slot + "|base")
	if body == null:
		push_error("Clothing %s: unknown weighting slot %s" % [id, body_slot])
		return false
	var table := _layer_table(piece.get("layer"), float(body["layer"]) + 0.5)
	var node_name := "%s_%s" % [id, piece.get("id", "overlay")]
	var definition := {
		"slot": body_slot,
		"name": node_name,
		"item": id,
		"texture_resource": art_texture if art_texture != null else ImageTexture.create_from_image(image),
		"grid": piece.get("grid", body["grid"]),
		"x": origin.x, "y": origin.y, "w": image.get_width(), "h": image.get_height(),
		"layer": table[_stage],
		"response_scale": 1.0,
		"traits": piece.get("traits", []),
		"weight_plan": {
			"slot": body_slot,
			"body_rect": [body["x"], body["y"], body["w"], body["h"]],
			"freedom": plan.get("freedom", 1.0),
			"rigid_bone": plan.get("rigid_bone", "spine_chest"),
			"pin": plan.get("pin"),
		},
	}
	var polygon: Polygon2D = _builder.create_piece(_character, definition)
	if polygon == null:
		return false
	var follow_specs = piece.get("follow", [])
	if not piece.has("follow") and ARM_PARTS.has(body_slot):
		follow_specs = [{"part": body_slot, "strength": 1.0}]
	if follow_specs is Dictionary:
		follow_specs = [follow_specs]
	var vertices := polygon.polygon
	var size := Vector2(image.get_width(), image.get_height())
	var mask := PackedFloat32Array()
	mask.resize(vertices.size())
	for i in range(vertices.size()):
		mask[i] = 1.0 - _builder.pin_hold(plan.get("pin"), vertices[i] / size)
	var smoothed := PackedVector2Array()
	smoothed.resize(vertices.size())
	var records: Array = _overlays.get(id, [])
	var record := {
		"node": polygon,
		"rest": vertices.duplicate(),
		"mask": mask,
		"smoothed": smoothed,
		"lag": float(piece.get("lag", 0.0)),
		"specs": follow_specs,
		"touch_only": bool(piece.get("touch_only", false)),
		"follow": [],
		"slack_up": clampf(float(piece.get("slack", {}).get("up", 0.0)), 0.0, 1.0),
		"slack_mask": PackedFloat32Array(),
		"skin": [],
	}
	if record["slack_up"] > 0.0:
		# Slack fades to 0 toward the left and right edges (fraction "edge" of the width), where a
		# curled rim has to keep holding the body part in.
		var edge := float(piece.get("slack", {}).get("edge", 0.0))
		var slack_mask := PackedFloat32Array()
		slack_mask.resize(vertices.size())
		for i in range(vertices.size()):
			var across := vertices[i].x / size.x
			slack_mask[i] = 1.0 if edge <= 0.0 else smoothstep(0.0, edge, minf(across, 1.0 - across))
		record["slack_mask"] = slack_mask
		for bone_index in range(polygon.get_bone_count()):
			record["skin"].append({
				"bone": polygon.get_node(polygon.get_bone_path(bone_index)) as Bone2D,
				"weights": polygon.get_bone_weights(bone_index),
			})
		record["ref_bone"] = _character.get_node("Skeleton2D").find_child(
			str(plan.get("rigid_bone", "spine_chest")), true, false) as Bone2D
	record["follow"] = _build_follows(polygon, follow_specs, record["rest"])
	var next_texture := _load_texture(str(piece.get("next_texture", "")))
	var landmark_map := _load_texture(str(piece.get("landmark_map", "")))
	var reveal_map := _load_texture(str(piece.get("reveal_map", "")))
	record["reveal_map"] = reveal_map
	if reveal_map != null:
		_covers[id] = {"node": polygon, "reveal_map": reveal_map}
	if next_texture != null and landmark_map != null:
		var columns := {}
		var rows := {}
		var uvs := polygon.uv
		for uv in uvs:
			columns[snappedf(uv.x / size.x, 0.001)] = true
			rows[snappedf(uv.y / size.y, 0.001)] = true
		var position_image := Image.create(columns.size(), rows.size(), false, Image.FORMAT_RGBAF)
		var position_texture := ImageTexture.create_from_image(position_image)
		var transition_material := ShaderMaterial.new()
		transition_material.shader = ART_TRANSITION_SHADER
		transition_material.set_shader_parameter("next_art", next_texture)
		transition_material.set_shader_parameter("landmark_map", landmark_map)
		transition_material.set_shader_parameter("surface_origin", origin)
		transition_material.set_shader_parameter("surface_size", size)
		transition_material.set_shader_parameter("surface_positions", position_texture)
		transition_material.set_shader_parameter("transition", _params.stage_position())
		polygon.material = transition_material
		record["material"] = transition_material
		record["position_image"] = position_image
		record["position_texture"] = position_texture
		record["uvs"] = uvs.duplicate()
		record["size"] = size
		# The garment's own map moves its mesh, so from the body it only takes touch.
		record["morph"] = _sample_morph(landmark_map, uvs, size)
		var next_texture_2 := _load_texture(str(piece.get("next_texture_2", "")))
		var landmark_map_2 := _load_texture(str(piece.get("landmark_map_2", "")))
		if next_texture_2 != null and landmark_map_2 != null:
			transition_material.set_shader_parameter("has_step_2", true)
			transition_material.set_shader_parameter("next_art_2", next_texture_2)
			transition_material.set_shader_parameter("landmark_map_2", landmark_map_2)
			record["morph_2"] = _sample_morph(landmark_map_2, uvs, size)
			# Line morphing needs both steps; see art/ink/meta.json for the names.
			_shading.apply_ink(transition_material, str(piece.get("ink", "")))
		record["touch_only"] = true
		_update_overlay_positions(record, vertices)
	elif next_texture != null:
		push_warning("Clothing %s: overlay %s has next_texture but no landmark_map; it will not morph."
			% [id, piece.get("id", "overlay")])
	records.append(record)
	_overlays[id] = records
	_place(polygon, table[_stage])
	_register_staged(polygon, table)
	return true


# Per-vertex offsets of a garment's own morph map.
func _sample_morph(landmark_map: Texture2D, uvs: PackedVector2Array, size: Vector2) -> PackedVector2Array:
	var map_image := landmark_map.get_image()
	var morph := PackedVector2Array()
	for uv in uvs:
		var pixel := Vector2i(uv / size * Vector2(map_image.get_size())) \
			.clamp(Vector2i.ZERO, map_image.get_size() - Vector2i.ONE)
		var value := map_image.get_pixelv(pixel)
		morph.append((Vector2(value.r, value.g) * 255.0 - Vector2(128.0, 128.0)) * 0.8)
	return morph


func _update_overlay_positions(record: Dictionary, vertices: PackedVector2Array) -> void:
	var image: Image = record.get("position_image")
	if image == null:
		return
	var grid := image.get_size()
	var uvs: PackedVector2Array = record["uvs"]
	var size: Vector2 = record["size"]
	for i in range(vertices.size()):
		var uv := uvs[i] / size
		var x := clampi(roundi(uv.x * (grid.x - 1)), 0, grid.x - 1)
		var y := clampi(roundi(uv.y * (grid.y - 1)), 0, grid.y - 1)
		image.set_pixel(x, y, Color(vertices[i].x, vertices[i].y, 0.0, 1.0))
	(record["position_texture"] as ImageTexture).update(image)


func _build_follows(polygon: Polygon2D, specs: Array, rest: PackedVector2Array) -> Array:
	var follows: Array = []
	for spec in specs:
		var follow := _build_follow(polygon, spec, rest)
		if not follow.is_empty():
			follows.append(follow)
	return follows


func _rebuild_follows() -> void:
	for id in _overlays:
		for record in _overlays[id]:
			record["follow"] = _build_follows(record["node"], record["specs"], record["rest"])
			record["last_inputs"] = []


# Maps every overlay vertex onto the grid cell of a body part it covers, so the part's current
# displacement can be sampled bilinearly each frame.
func _build_follow(polygon: Polygon2D, spec: Dictionary, rest: PackedVector2Array) -> Dictionary:
	var part := str(spec.get("part", ""))
	var body := _character.get_node_or_null(part) as Polygon2D
	if body == null:
		return {}
	var entry = _available.get("%s|%s" % [part, str(body.get_meta("variant", "base"))])
	if entry == null:
		return {}
	var columns := int(entry["grid"][0])
	var rows := int(entry["grid"][1])
	var table := _grid_table(columns, rows)
	var size := Vector2(float(entry["w"]), float(entry["h"]))
	var fade := maxf(float(spec.get("fade", 80.0)), 0.001)
	# Always the overlay's rest vertices: polygon.polygon is deformed while the body is scaled or
	# touched, which used to shift the mapping when it was rebuilt (equip, weight stage change).
	var vertices := rest
	var count := vertices.size()
	var indices := PackedInt32Array()
	indices.resize(count * 4)
	var weights := PackedFloat32Array()
	weights.resize(count * 4)
	var inside := PackedFloat32Array()
	inside.resize(count)
	for i in range(count):
		var local := polygon.position + vertices[i] - body.position
		var outside := Vector2(maxf(maxf(-local.x, local.x - size.x), 0.0),
			maxf(maxf(-local.y, local.y - size.y), 0.0)).length()
		inside[i] = 1.0 - smoothstep(0.0, fade, outside)
		var cell := Vector2(clampf(local.x / size.x, 0.0, 1.0) * (columns - 1),
			clampf(local.y / size.y, 0.0, 1.0) * (rows - 1))
		var cx := mini(int(cell.x), columns - 2)
		var cy := mini(int(cell.y), rows - 2)
		var t := cell - Vector2(cx, cy)
		var upper: PackedInt32Array = table[cy]
		var lower: PackedInt32Array = table[cy + 1]
		indices[i * 4] = upper[cx]
		indices[i * 4 + 1] = upper[cx + 1]
		indices[i * 4 + 2] = lower[cx]
		indices[i * 4 + 3] = lower[cx + 1]
		weights[i * 4] = (1.0 - t.x) * (1.0 - t.y)
		weights[i * 4 + 1] = t.x * (1.0 - t.y)
		weights[i * 4 + 2] = (1.0 - t.x) * t.y
		weights[i * 4 + 3] = t.x * t.y
	return {
		"part": part,
		"strength": float(spec.get("strength", 1.0)),
		"indices": indices,
		"weights": weights,
		"inside": inside,
	}


# Vertex index of every grid cell, in the order tools/character_scene_builder.gd creates them
# (outline first, then the interior).
func _grid_table(columns: int, rows: int) -> Array:
	var key := Vector2i(columns, rows)
	if _grid_cache.has(key):
		return _grid_cache[key]
	var table: Array = []
	for grid_row in range(rows):
		var blank := PackedInt32Array()
		blank.resize(columns)
		table.append(blank)
	var order: Array[Vector2i] = []
	for column in range(columns):
		order.append(Vector2i(column, 0))
	for row in range(1, rows):
		order.append(Vector2i(columns - 1, row))
	for column in range(columns - 2, -1, -1):
		order.append(Vector2i(column, rows - 1))
	for row in range(rows - 2, 0, -1):
		order.append(Vector2i(0, row))
	for row in range(1, rows - 1):
		for column in range(1, columns - 1):
			order.append(Vector2i(column, row))
	for n in range(order.size()):
		var cell := order[n]
		var cells: PackedInt32Array = table[cell.y]
		cells[cell.x] = n
		table[cell.y] = cells
	_grid_cache[key] = table
	return table


func _process(delta: float) -> void:
	if _params == null:
		return
	var stage := _current_stage()
	if stage != _stage:
		_stage = stage
		for id in _equipped:
			if _has_stage_pieces(id):
				_resync_item(id)
		for record in _staged:
			_place(record["node"], record["table"][_stage])
		_finish_change()
	if not _overlays.is_empty():
		var weight := _params.stage_position()
		for id in _overlays:
			for record in _overlays[id]:
				var material: ShaderMaterial = record.get("material")
				if material != null:
					material.set_shader_parameter("transition", weight)
		_update_overlays(delta)


func _update_overlays(delta: float) -> void:
	var offsets_by_part := {}
	for id in _overlays:
		for record in _overlays[id]:
			var follows: Array = record["follow"]
			var slack_up: float = record["slack_up"]
			if follows.is_empty() and slack_up <= 0.0 and not record.has("morph"):
				continue
			var rest: PackedVector2Array = record["rest"]
			var count := rest.size()
			if float(record["lag"]) <= 0.0:
				# Nothing to animate when the followed parts and (for slack) the bones are
				# exactly as last frame, so skip the per-vertex work and the mesh re-upload.
				var inputs := _overlay_inputs(record, follows, offsets_by_part)
				if inputs == record.get("last_inputs", []):
					continue
				record["last_inputs"] = inputs
			var total := PackedVector2Array()
			total.resize(count)
			var norm := PackedFloat32Array()
			norm.resize(count)
			for follow in follows:
				var part: String = follow["part"]
				if not offsets_by_part.has(part):
					offsets_by_part[part] = _interaction.surface_offsets(part)
				var offsets: PackedVector2Array = offsets_by_part[part]
				if record["touch_only"]:
					offsets = _interaction.surface_offsets(part, true)
				var indices: PackedInt32Array = follow["indices"]
				var weights: PackedFloat32Array = follow["weights"]
				var inside: PackedFloat32Array = follow["inside"]
				var strength: float = follow["strength"]
				if offsets.is_empty() or indices.size() != count * 4 or indices.is_empty():
					continue
				for i in range(count):
					var b := i * 4
					if indices[b + 3] >= offsets.size():
						break
					var sample := offsets[indices[b]] * weights[b] + offsets[indices[b + 1]] * weights[b + 1] \
						+ offsets[indices[b + 2]] * weights[b + 2] + offsets[indices[b + 3]] * weights[b + 3]
					total[i] += sample * (strength * inside[i])
					norm[i] += inside[i]
			var mask: PackedFloat32Array = record["mask"]
			var smoothed: PackedVector2Array = record["smoothed"]
			var lag: float = record["lag"]
			var alpha := 1.0 if lag <= 0.0 else 1.0 - exp(-delta / lag)
			var vertices := rest.duplicate()
			var slack := _slack_correction(record) if slack_up > 0.0 else PackedVector2Array()
			var slack_mask: PackedFloat32Array = record["slack_mask"]
			for i in range(count):
				var target := total[i] / maxf(1.0, norm[i]) * mask[i]
				if slack_up > 0.0 and target.y < 0.0:
					target.y *= 1.0 - slack_up * slack_mask[i]
				smoothed[i] = smoothed[i].lerp(target, alpha)
				vertices[i] += smoothed[i]
				if slack_up > 0.0:
					vertices[i] += slack[i]
			record["smoothed"] = smoothed
			# Stage-2 art is sampled from the shape without touch, or it would look pinned in place.
			var art_vertices := vertices
			if record.has("morph"):
				var first_step := _params.step_progress(0)
				var second_step := _params.step_progress(1)
				var morph: PackedVector2Array = record["morph"]
				var morph_2: PackedVector2Array = record.get("morph_2", PackedVector2Array())
				art_vertices = rest.duplicate()
				for i in range(count):
					var grown := morph[i] * first_step
					if not morph_2.is_empty():
						grown += morph_2[i] * second_step
					art_vertices[i] += grown
					vertices[i] += grown
			(record["node"] as Polygon2D).polygon = vertices
			_update_overlay_positions(record, art_vertices)


func _overlay_inputs(record: Dictionary, follows: Array, offsets_by_part: Dictionary) -> Array:
	var inputs: Array = []
	if record.has("morph"):
		inputs.append(_params.stage_position())
	for follow in follows:
		var part: String = follow["part"]
		if not offsets_by_part.has(part):
			offsets_by_part[part] = _interaction.surface_offsets(part)
		inputs.append(offsets_by_part[part])
	if float(record["slack_up"]) > 0.0:
		inputs.append(_character.global_transform)
		for entry in record["skin"]:
			inputs.append((entry["bone"] as Bone2D).global_transform)
		var reference: Bone2D = record["ref_bone"]
		if reference != null:
			inputs.append(reference.global_transform)
	return inputs


# "slack": {"up": f}: the body part may rise out of the cloth. The part's own upward motion
# relative to the rigid reference bone (jiggle, squish) is mostly not followed by the cloth, so it
# stays put while the part comes up through it. Down and sideways motion is always followed, so
# the cloth stretches with the part instead of letting it clip underneath. Returns a rest-space
# push-down that cancels the ignored share of the skinning's upward motion.
func _slack_correction(record: Dictionary) -> PackedVector2Array:
	var node: Polygon2D = record["node"]
	var rest: PackedVector2Array = record["rest"]
	var skin: Array = record["skin"]
	var reference: Bone2D = record["ref_bone"]
	var result := PackedVector2Array()
	result.resize(rest.size())
	if reference == null or skin.is_empty():
		return result
	var to_character := _character.global_transform.affine_inverse()
	var transforms: Array[Transform2D] = []
	for entry in skin:
		var bone: Bone2D = entry["bone"]
		transforms.append(to_character * bone.global_transform * bone.get_skeleton_rest().affine_inverse())
	var reference_transform := to_character * reference.global_transform * reference.get_skeleton_rest().affine_inverse()
	var slack_up: float = record["slack_up"]
	var slack_mask: PackedFloat32Array = record["slack_mask"]
	for i in range(rest.size()):
		var point := node.position + rest[i]
		var skinned := Vector2.ZERO
		for bone_index in range(skin.size()):
			var weights: PackedFloat32Array = skin[bone_index]["weights"]
			if weights[i] > 0.0:
				skinned += (transforms[bone_index] * point) * weights[i]
		var relative_y := skinned.y - (reference_transform * point).y
		result[i] = Vector2(0.0, -slack_up * slack_mask[i] * minf(relative_y, 0.0))
	return result


# --- Layers ---

# Layers are a number, {above: part}, {below: part}, or per stage {w1: ..., w2: ..., w3: ...}; a
# missing stage keeps the previous one's layer.
func _layer_table(spec, fallback: float) -> Dictionary:
	if spec is Dictionary and (spec.has("w1") or spec.has("w2") or spec.has("w3")):
		var first := _resolve_layer(spec.get("w1"), fallback)
		var second := _resolve_layer(spec.get("w2"), first)
		return {1: first, 2: second, 3: _resolve_layer(spec.get("w3"), second)}
	var layer := _resolve_layer(spec, fallback)
	return {1: layer, 2: layer, 3: layer}


func _resolve_layer(spec, fallback: float) -> float:
	if typeof(spec) == TYPE_FLOAT or typeof(spec) == TYPE_INT:
		return float(spec)
	if spec is Dictionary:
		if spec.has("above"):
			return _part_layer(str(spec["above"]), fallback) + 0.25
		if spec.has("below"):
			return _part_layer(str(spec["below"]), fallback) - 0.25
	return fallback


func _part_layer(part: String, fallback: float) -> float:
	var node := _character.get_node_or_null(part)
	if node != null and node.has_meta("layer"):
		return float(node.get_meta("layer"))
	return fallback


func _register_staged(node: Node2D, table: Dictionary) -> void:
	if not is_equal_approx(table[1], table[2]) or not is_equal_approx(table[2], table[3]):
		_staged.append({"node": node, "table": table})


func _unregister_staged(node: Node2D) -> void:
	_staged = _staged.filter(func(record: Dictionary) -> bool: return record["node"] != node)


# Draw order is child order: put the node before the first polygon with a higher layer.
func _place(node: Node2D, layer: float) -> void:
	node.set_meta("layer", layer)
	var others: Array = []
	for child in _character.get_children():
		if child != node:
			others.append(child)
	var slot_index := others.size()
	var last_polygon := -1
	for index in range(others.size()):
		var child: Node = others[index]
		if not child is Polygon2D or child.name == FRONT_BELLY:
			continue
		last_polygon = index
		if child.has_meta("layer") and float(child.get_meta("layer")) > layer:
			slot_index = index
			break
	if slot_index == others.size() and last_polygon >= 0:
		slot_index = last_polygon + 1
	_character.move_child(node, slot_index)
