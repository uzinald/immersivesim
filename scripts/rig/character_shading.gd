extends RefCounted

const SHADER := preload("res://shaders/character_shading.gdshader")
const BELLY_SHADING := preload("res://art/parts/belly/belly_base_w1_shading.png")
const ART_TRANSITION_SHADER := preload("res://shaders/art_transition.gdshader")
const BELLY_LINES_FIRST := preload("res://art/line_maps/belly_lines_1.png")
const BELLY_LINES_NEXT := preload("res://art/line_maps/belly_lines_2.png")
# Weight-2 artwork and landmark maps used by enable_art_transition().
const W2_NEXT := {
	"chest": "res://art/parts/chest/chest_base_w2.png",
	"belly": "res://art/parts/belly/belly_base_w2.png",
	"belly_shading": "res://art/parts/belly/belly_base_w2_shading.png",
	"torso": "res://art/parts/torso/torso_base_w2.png",
	"hips": "res://art/parts/hips/hips_base_w2.png",
	"leg_right": "res://art/parts/leg_right/leg_right_base_w2.png",
	"leg_left": "res://art/parts/leg_left/leg_left_base_w2.png",
}
const W2_LANDMARKS := {
	"chest": "res://art/morph_maps/chest.png",
	"belly": "res://art/morph_maps/belly.png",
	"torso": "res://art/morph_maps/torso.png",
	"hips": "res://art/morph_maps/hips.png",
	"leg_right": "res://art/morph_maps/leg_right.png",
	"leg_left": "res://art/morph_maps/leg_left.png",
}
const W2_REVEAL := "res://art/morph_maps/belly_reveal.png"
const BELLY_INK := preload("res://art/ink/belly_ink.png")
const INK_META := "res://art/ink/meta.json"
# Parts whose lines are blended by shaders/ink_morph.gdshaderinc. The belly has its own atlas.
const INK_PARTS := ["torso", "hips", "leg_right", "leg_left", "chest"]
# Weight-3 artwork and the stage 2 -> 3 maps (tools/make_stage3_maps.py).
const BELLY_LINES_THIRD := preload("res://art/line_maps/belly_lines_3.png")
const W3_NEXT := {
	"chest": "res://art/parts/chest/chest_base_w3.png",
	"belly": "res://art/parts/belly/belly_base_w3.png",
	"belly_shading": "res://art/parts/belly/belly_base_w3_shading.png",
	"torso": "res://art/parts/torso/torso_base_w3.png",
	"hips": "res://art/parts/hips/hips_base_w3.png",
	"leg_right": "res://art/parts/leg_right/leg_right_base_w3.png",
	"leg_left": "res://art/parts/leg_left/leg_left_base_w3.png",
}
const W3_LANDMARKS := {
	"chest": "res://art/morph_maps/chest_2.png",
	"belly": "res://art/morph_maps/belly_2.png",
	"torso": "res://art/morph_maps/torso_2.png",
	"hips": "res://art/morph_maps/hips_2.png",
	"leg_right": "res://art/morph_maps/leg_right_2.png",
	"leg_left": "res://art/morph_maps/leg_left_2.png",
}
# Direction toward the light: overhead and slightly in front of the character.
const BELLY_LIGHT := Vector3(0.0, -0.8, 0.6)
const HEIGHT_MAPS := {
	"belly": preload("res://art/height_maps/belly.png"),
	"chest": preload("res://art/height_maps/chest.png"),
	"leg_right": preload("res://art/height_maps/leg_right.png"),
	"leg_left": preload("res://art/height_maps/leg_left.png"),
}

var _character: Node2D
var _materials: Dictionary = {}
var _front_belly: Polygon2D
var _waist_node: Node2D
var _front_active := false
var _transition_value := 0.0 # stage position, 0 to 2


func _init(character: Node2D) -> void:
	_character = character
	for part in ["head", "neck", "belly", "chest", "leg_right", "leg_left"]:
		var polygon := _character.get_node(part) as Polygon2D
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("surface_origin", polygon.position)
		material.set_shader_parameter("surface_size", Vector2(polygon.texture.get_size()))
		if HEIGHT_MAPS.has(part):
			material.set_shader_parameter("use_height", true)
			material.set_shader_parameter("height_map", HEIGHT_MAPS[part])
		if part == "belly":
			material.set_shader_parameter("use_press_model", true)
			material.set_shader_parameter("light_dir", BELLY_LIGHT)
			if BELLY_SHADING.get_size() != Vector2(2600, 3600):
				push_error("Belly shading must use the original 2600x3600 canvas.")
			else:
				material.set_shader_parameter("use_belly_art", true)
				material.set_shader_parameter("belly_shading", BELLY_SHADING)
				material.set_shader_parameter("belly_art_size", Vector2(BELLY_SHADING.get_size()))
				material.set_shader_parameter("use_line_maps", true)
				material.set_shader_parameter("belly_line_first", BELLY_LINES_FIRST)
				material.set_shader_parameter("belly_line_next", BELLY_LINES_NEXT)
		elif part == "chest":
			material.set_shader_parameter("shadow_color", Color8(204, 179, 174))
		polygon.material = material
		_materials[part] = material

	_set_cast("head", "hair_front", "a")
	_set_cast("head", "hair_side_locks", "b")
	_materials["head"].set_shader_parameter("use_second_cast", true)
	_materials["head"].set_shader_parameter("split_second_cast", true)
	_materials["head"].set_shader_parameter("cast_pivot_a", Vector2(1290, 300))
	_materials["head"].set_shader_parameter("cast_pivot_b", Vector2(1100, 300))
	_materials["head"].set_shader_parameter("cast_pivot_b_right", Vector2(1490, 300))
	_materials["head"].set_shader_parameter("cast_strength", 1.0)
	_materials["head"].set_shader_parameter("cast_blur", 18.0)
	_set_cast("neck", "head", "a")
	_materials["neck"].set_shader_parameter("cast_pivot_a", Vector2(1300, 830))
	_materials["neck"].set_shader_parameter("cast_offset", Vector2(3, 38))
	_materials["neck"].set_shader_parameter("cast_blur", 22.0)
	_materials["neck"].set_shader_parameter("cast_strength", 1.0)


func enable_art_transition() -> Dictionary:
	var belly := _character.get_node("belly") as Polygon2D
	var material: ShaderMaterial = _materials["belly"]
	var landmarks := {}
	for part in W2_LANDMARKS:
		landmarks[part] = load(W2_LANDMARKS[part])
	material.set_shader_parameter("use_belly_transition", true)
	material.set_shader_parameter("belly_next_art", load(W2_NEXT["belly"]))
	material.set_shader_parameter("belly_next_shading", load(W2_NEXT["belly_shading"]))
	material.set_shader_parameter("belly_landmark_map", landmarks["belly"])
	material.set_shader_parameter("belly_reveal_map", load(W2_REVEAL))
	material.set_shader_parameter("split_reveal", false)
	for part in ["leg_right", "leg_left", "chest"]:
		var leg_material: ShaderMaterial = _materials[part]
		leg_material.set_shader_parameter("use_art_transition", true)
		leg_material.set_shader_parameter("next_art", load(W2_NEXT[part]))
		leg_material.set_shader_parameter("landmark_map", landmarks[part])
	for part in ["torso", "hips"]:
		var polygon := _character.get_node(part) as Polygon2D
		_materials[part] = _make_transition_material(polygon, load(W2_NEXT[part]) as Texture2D, landmarks[part])
	material.set_shader_parameter("has_belly_step_2", true)
	material.set_shader_parameter("use_belly_ink", true)
	material.set_shader_parameter("belly_ink", BELLY_INK)
	material.set_shader_parameter("belly_next_art_2", load(W3_NEXT["belly"]))
	material.set_shader_parameter("belly_next_shading_2", load(W3_NEXT["belly_shading"]))
	material.set_shader_parameter("belly_landmark_map_2", load(W3_LANDMARKS["belly"]))
	material.set_shader_parameter("belly_line_third", BELLY_LINES_THIRD)
	for part in ["leg_right", "leg_left", "chest", "torso", "hips"]:
		_set_second_step(_materials[part], load(W3_NEXT[part]), load(W3_LANDMARKS[part]))
		apply_ink(_materials[part], part)
	_rebuild_front_belly()
	return landmarks


static var _ink_meta := {}


# Turns line morphing on for a material, or off when `ink_name` is empty.
static func apply_ink(material: ShaderMaterial, ink_name: String) -> void:
	if _ink_meta.is_empty():
		_ink_meta = JSON.parse_string(FileAccess.get_file_as_string(INK_META))
	var entry: Dictionary = _ink_meta.get(ink_name, {})
	material.set_shader_parameter("use_ink", not entry.is_empty())
	if entry.is_empty():
		return
	material.set_shader_parameter("ink_atlas", load("res://art/ink/%s.png" % ink_name))
	material.set_shader_parameter("ink_origin", Vector2(entry["origin"][0], entry["origin"][1]))
	material.set_shader_parameter("ink_size", Vector2(entry["size"][0], entry["size"][1]))
	material.set_shader_parameter("ink_color", Vector3(entry["color"][0], entry["color"][1], entry["color"][2]))


# Stage 2 -> 3 art and map of a part; without both, the part holds its stage-2 look.
func _set_second_step(material: ShaderMaterial, next_art: Texture2D, landmark_map: Texture2D) -> void:
	var has_step := next_art != null and landmark_map != null
	material.set_shader_parameter("has_step_2", has_step)
	if has_step:
		material.set_shader_parameter("next_art_2", next_art)
		material.set_shader_parameter("landmark_map_2", landmark_map)


func second_step_landmarks() -> Dictionary:
	var landmarks := {}
	for part in W3_LANDMARKS:
		landmarks[part] = load(W3_LANDMARKS[part])
	return landmarks


# The front belly pass is a copy of the belly polygon, so it is rebuilt whenever the belly changes.
func _rebuild_front_belly() -> void:
	if _front_belly != null:
		_character.remove_child(_front_belly)
		_front_belly.queue_free()
	var belly := _character.get_node("belly") as Polygon2D
	_front_belly = belly.duplicate() as Polygon2D
	_front_belly.name = "belly_transition_front"
	_front_belly.material = (_materials["belly"] as ShaderMaterial).duplicate()
	(_front_belly.material as ShaderMaterial).set_shader_parameter("front_reveal", true)
	_character.add_child(_front_belly)
	place_front_belly()


func _make_transition_material(polygon: Polygon2D, next_art: Texture2D, landmark_map: Texture2D) -> ShaderMaterial:
	var transition_material := ShaderMaterial.new()
	transition_material.shader = ART_TRANSITION_SHADER
	transition_material.set_shader_parameter("next_art", next_art)
	transition_material.set_shader_parameter("landmark_map", landmark_map)
	transition_material.set_shader_parameter("surface_origin", polygon.position)
	transition_material.set_shader_parameter("surface_size", Vector2(polygon.texture.get_size()))
	transition_material.set_shader_parameter("transition", _transition_value)
	polygon.material = transition_material
	return transition_material


# Weight-2 art and maps of the original (base) body parts; the clothing manager restores these
# when a variant comes off. Parts without an entry have no weight-2 art.
func base_config(part: String) -> Dictionary:
	var config := _stage_2_config(part)
	if W3_LANDMARKS.has(part):
		config["next_art_2"] = load(W3_NEXT[part])
		config["landmark_map_2"] = load(W3_LANDMARKS[part])
	if part == "belly":
		config["next_shading_2"] = load(W3_NEXT["belly_shading"])
		config["line_third"] = BELLY_LINES_THIRD
		config["ink"] = BELLY_INK
	if part in INK_PARTS:
		config["ink_name"] = part
	return config


func _stage_2_config(part: String) -> Dictionary:
	match part:
		"belly":
			return {"next_art": load(W2_NEXT["belly"]), "landmark_map": load(W2_LANDMARKS["belly"]),
				"shading": BELLY_SHADING, "next_shading": load(W2_NEXT["belly_shading"]),
				"line_first": BELLY_LINES_FIRST, "line_next": BELLY_LINES_NEXT, "height_map": HEIGHT_MAPS["belly"]}
		"torso", "hips":
			return {"next_art": load(W2_NEXT[part]), "landmark_map": load(W2_LANDMARKS[part])}
		"leg_right", "leg_left":
			return {"next_art": load(W2_NEXT[part]), "landmark_map": load(W2_LANDMARKS[part]),
				"height_map": HEIGHT_MAPS[part]}
		"chest":
			return {"next_art": load(W2_NEXT[part]), "landmark_map": load(W2_LANDMARKS[part]),
				"height_map": HEIGHT_MAPS[part]}
	return {}


# Points a shaded part's material at a (new) variant's art and weight-2 data. config holds Textures:
#   next_art + landmark_map   weight-2 art and its morph map; both or the part stops morphing
#   height_map                relief for pressure shading
#   belly only: shading, next_shading (full-canvas painted shading), line_first/line_next
#   (line maps limiting the touch warp)
# positions is the part's new position texture from the interaction (null if it doesn't morph).
func configure_part(part: String, config: Dictionary, positions: Texture2D) -> void:
	var polygon := _character.get_node(part) as Polygon2D
	var morphs: bool = config.get("next_art") != null and config.get("landmark_map") != null and positions != null
	if part == "hips" or part == "torso":
		if morphs:
			var transition_material: ShaderMaterial = _materials.get(part)
			if transition_material == null or transition_material.shader != ART_TRANSITION_SHADER:
				transition_material = _make_transition_material(polygon, config["next_art"], config["landmark_map"])
				_materials[part] = transition_material
			else:
				transition_material.set_shader_parameter("next_art", config["next_art"])
				transition_material.set_shader_parameter("landmark_map", config["landmark_map"])
				transition_material.set_shader_parameter("surface_origin", polygon.position)
				transition_material.set_shader_parameter("surface_size", Vector2(polygon.texture.get_size()))
				transition_material.set_shader_parameter("transition", _transition_value)
			transition_material.set_shader_parameter("surface_positions", positions)
			_set_second_step(transition_material, config.get("next_art_2"), config.get("landmark_map_2"))
			apply_ink(transition_material, config.get("ink_name", ""))
			polygon.material = transition_material
		else:
			polygon.material = null
			_materials.erase(part)
		return
	if not _materials.has(part):
		return
	var targets: Array = [_materials[part]]
	if part == "belly":
		_rebuild_front_belly_if_active()
		if _front_belly != null:
			targets.append(_front_belly.material)
	for material: ShaderMaterial in targets:
		material.set_shader_parameter("surface_origin", polygon.position)
		material.set_shader_parameter("surface_size", Vector2(polygon.texture.get_size()))
		if config.get("height_map") != null:
			material.set_shader_parameter("use_height", true)
			material.set_shader_parameter("height_map", config["height_map"])
		if part == "belly":
			_configure_belly_material(material, config, morphs, positions)
		elif part.begins_with("leg_") or part == "chest":
			material.set_shader_parameter("use_art_transition", morphs)
			if morphs:
				material.set_shader_parameter("next_art", config["next_art"])
				material.set_shader_parameter("landmark_map", config["landmark_map"])
				material.set_shader_parameter("surface_positions", positions)
				_set_second_step(material, config.get("next_art_2"), config.get("landmark_map_2"))
			apply_ink(material, config.get("ink_name", "") if morphs else "")


func _rebuild_front_belly_if_active() -> void:
	if _front_belly != null:
		_rebuild_front_belly()


func _configure_belly_material(material: ShaderMaterial, config: Dictionary, morphs: bool, positions: Texture2D) -> void:
	var has_shading: bool = config.get("shading") != null
	material.set_shader_parameter("use_belly_art", has_shading)
	if has_shading:
		material.set_shader_parameter("belly_shading", config["shading"])
		material.set_shader_parameter("belly_art_size", Vector2((config["shading"] as Texture2D).get_size()))
	var has_lines: bool = config.get("line_first") != null
	material.set_shader_parameter("use_line_maps", has_lines)
	if has_lines:
		material.set_shader_parameter("belly_line_first", config["line_first"])
		material.set_shader_parameter("belly_line_next", config.get("line_next", config["line_first"]))
	material.set_shader_parameter("use_belly_transition", morphs)
	if morphs:
		material.set_shader_parameter("belly_next_art", config["next_art"])
		material.set_shader_parameter("belly_landmark_map", config["landmark_map"])
		material.set_shader_parameter("belly_positions", positions)
		if config.get("next_shading") != null:
			material.set_shader_parameter("belly_next_shading", config["next_shading"])
		material.set_shader_parameter("belly_transition", _transition_value)
	var has_step: bool = morphs and config.get("next_art_2") != null and config.get("landmark_map_2") != null
	material.set_shader_parameter("has_belly_step_2", has_step)
	var ink: bool = morphs and config.get("ink") != null
	material.set_shader_parameter("use_belly_ink", ink)
	if ink:
		material.set_shader_parameter("belly_ink", config["ink"])
	if has_step:
		material.set_shader_parameter("belly_next_art_2", config["next_art_2"])
		material.set_shader_parameter("belly_landmark_map_2", config["landmark_map_2"])
		material.set_shader_parameter("belly_next_shading_2", config.get("next_shading_2", config.get("next_shading")))
		material.set_shader_parameter("belly_line_third", config.get("line_third", config.get("line_next")))


# Called by the clothing manager after the worn items changed. A waist-covering item with a reveal
# map (jeanshorts) draws the belly's front pass above it and reveals the belly only above the
# waistband; without one the belly stays behind the hips and the split reveal is off.
func configure_waist_cover(node: Node2D, reveal_map: Texture2D = null) -> void:
	_waist_node = node if node != null and is_instance_valid(node) else null
	_front_active = _waist_node != null
	if _front_belly == null:
		return
	var targets: Array = [_materials["belly"], _front_belly.material]
	for material: ShaderMaterial in targets:
		material.set_shader_parameter("split_reveal", _front_active)
		if _front_active and reveal_map != null:
			material.set_shader_parameter("belly_reveal_map", reveal_map)
	var belly := _character.get_node("belly") as Polygon2D
	_front_belly.visible = belly.visible and _transition_value > 0.0 and _front_active
	place_front_belly()


# The front belly pass always sits directly above the waist-covering item, or above the hips when
# nothing covers the waist.
func place_front_belly() -> void:
	if _front_belly == null:
		return
	var anchor: Node2D = _waist_node if _waist_node != null and is_instance_valid(_waist_node) else _character.get_node("hips") as Polygon2D
	var target := anchor.get_index() + 1
	if _front_belly.get_index() < anchor.get_index():
		target = anchor.get_index()
	_character.move_child(_front_belly, target)


func set_art_positions(positions: Dictionary) -> void:
	_materials["belly"].set_shader_parameter("belly_positions", positions["belly"])
	(_front_belly.material as ShaderMaterial).set_shader_parameter("belly_positions", positions["belly"])
	for part in ["torso", "hips", "leg_right", "leg_left", "chest"]:
		if positions.has(part) and _materials.has(part):
			_materials[part].set_shader_parameter("surface_positions", positions[part])


# stage_position: 0 = stage 1, 1 = stage 2, 2 = stage 3 (RigParams.stage_position()).
func update_art_transition(stage_position: float) -> void:
	var value := clampf(stage_position, 0.0, 2.0)
	_transition_value = value
	for part in ["torso", "hips", "leg_right", "leg_left", "chest"]:
		if _materials.has(part):
			_materials[part].set_shader_parameter("transition", value)
	var belly_material: ShaderMaterial = _materials["belly"]
	belly_material.set_shader_parameter("belly_transition", value)
	var front_material := _front_belly.material as ShaderMaterial
	front_material.set_shader_parameter("belly_transition", value)
	var belly := _character.get_node("belly") as Polygon2D
	_front_belly.polygon = belly.polygon
	_front_belly.visible = belly.visible and value > 0.0 and _front_active
	front_material.set_shader_parameter("pressure_uv", belly_material.get_shader_parameter("pressure_uv"))
	front_material.set_shader_parameter("pressure_radius", belly_material.get_shader_parameter("pressure_radius"))
	front_material.set_shader_parameter("pressure_depth", belly_material.get_shader_parameter("pressure_depth"))
	front_material.set_shader_parameter("press_drag", belly_material.get_shader_parameter("press_drag"))


func _set_cast(receiver: String, caster: String, suffix: String) -> void:
	var polygon := _character.get_node(caster) as Polygon2D
	var material: ShaderMaterial = _materials[receiver]
	material.set_shader_parameter("use_cast", true)
	material.set_shader_parameter("cast_texture_" + suffix, polygon.texture)
	material.set_shader_parameter("cast_origin_" + suffix, polygon.position)
	material.set_shader_parameter("cast_size_" + suffix, Vector2(polygon.texture.get_size()))


func update_casts(bangs: float, side_r: float, side_l: float, head: float) -> void:
	var face: ShaderMaterial = _materials["head"]
	face.set_shader_parameter("cast_angle_a", bangs * 0.5)
	face.set_shader_parameter("cast_angle_b", side_r * 0.5)
	face.set_shader_parameter("cast_angle_b_right", side_l * 0.5)
	var neck: ShaderMaterial = _materials["neck"]
	neck.set_shader_parameter("cast_angle_a", head)


func refresh_caster(part: String) -> void:
	match part:
		"head":
			_set_cast("neck", "head", "a")
		"hair_front":
			_set_cast("head", "hair_front", "a")
		"hair_side_locks":
			_set_cast("head", "hair_side_locks", "b")


func set_pressure(part: String, uv: Vector2, radius: float, depth: float, drag: Vector2 = Vector2.ZERO) -> bool:
	if not HEIGHT_MAPS.has(part):
		push_error("No height map for character part: " + part)
		return false
	if not uv.is_finite() or uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0 \
			or not is_finite(radius) or radius <= 0.0 or not is_finite(depth) or depth < 0.0 or depth > 1.0:
		push_error("Pressure requires UV coordinates and depth in [0, 1], and a positive radius.")
		return false
	var material: ShaderMaterial = _materials[part]
	material.set_shader_parameter("pressure_uv", uv)
	material.set_shader_parameter("pressure_radius", radius)
	material.set_shader_parameter("pressure_depth", depth)
	if part == "belly" and drag.is_finite():
		material.set_shader_parameter("press_drag", drag)
	return true


func apply_touch_look(params: RigParams) -> void:
	var targets: Array = [_materials["belly"]]
	if _front_belly != null:
		targets.append(_front_belly.material)
	for target in targets:
		var material := target as ShaderMaterial
		var squish := params.part_effect("belly", "squish")
		var bulge := params.part_effect("belly", "bulge")
		var shadow := params.part_effect("belly", "shadow")
		material.set_shader_parameter("press_dent_depth", lerpf(0.4, 1.2, squish))
		material.set_shader_parameter("press_bulge", bulge)
		material.set_shader_parameter("press_shade_strength", lerpf(0.3, 1.2, shadow))
		material.set_shader_parameter("press_contact_shadow", shadow * 0.5)
