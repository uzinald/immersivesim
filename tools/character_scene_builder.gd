@tool
extends RefCounted

const OUTPUT := "res://scenes/character_generated.tscn"
const ARMPIT_SEAM_Y := 1180.0
const ARMPIT_TORSO_CENTERS := {
	"R": Vector2(1016.0, 1105.0),
	"L": Vector2(1563.0, 1105.0),
}
const ARMPIT_TORSO_RADII := Vector2(110.0, 130.0)
const BONE_CONFIG := [
	["root", "", Vector2(1300, 3600), false],
	["hips", "root", Vector2(1300, 2000), true],
	["spine_lower", "hips", Vector2(1300, 1780), false],
	["spine_chest", "spine_lower", Vector2(1300, 1250), true],
	["chest_R", "spine_chest", Vector2(1100, 1250), true],
	["chest_L", "spine_chest", Vector2(1500, 1250), true],
	["belly_root", "spine_lower", Vector2(1300, 1750), true],
	["belly_R", "belly_root", Vector2(1130, 1750), false],
	["belly_L", "belly_root", Vector2(1470, 1750), false],
	["belly_low", "belly_root", Vector2(1300, 1900), false],
	["neck", "spine_chest", Vector2(1300, 900), true],
	["head", "neck", Vector2(1300, 830), true],
	["jaw", "head", Vector2(1290, 800), false],
	["eye_R", "head", Vector2(1180, 610), false],
	["eye_L", "head", Vector2(1385, 610), false],
	["shoulder_R", "spine_chest", Vector2(930, 1000), true],
	["shoulder_L", "spine_chest", Vector2(1670, 1000), true],
	["arm_R_upper", "shoulder_R", Vector2(930, 1000), true],
	["arm_L_upper", "shoulder_L", Vector2(1670, 1000), true],
	["elbow_R", "arm_R_upper", Vector2(915, 1845), true],
	["elbow_L", "arm_L_upper", Vector2(1685, 1845), true],
	["wrist_R", "elbow_R", Vector2(785, 2090), true],
	["wrist_L", "elbow_L", Vector2(1815, 2090), true],
	["hip_R", "hips", Vector2(1060, 2050), true],
	["hip_L", "hips", Vector2(1540, 2050), true],
	["thigh_R", "hip_R", Vector2(1060, 2280), true],
	["thigh_L", "hip_L", Vector2(1540, 2280), true],
	["knee_R", "hip_R", Vector2(1176, 2506), true],
	["knee_L", "hip_L", Vector2(1424, 2506), true],
	["ankle_R", "knee_R", Vector2(1090, 3160), true],
	["ankle_L", "knee_L", Vector2(1510, 3160), true],
	["hair_back_R1", "head", Vector2(1080, 300), true],
	["hair_back_R2", "hair_back_R1", Vector2(1000, 540), false],
	["hair_back_R3", "hair_back_R2", Vector2(920, 800), false],
	["hair_back_L1", "head", Vector2(1510, 300), true],
	["hair_back_L2", "hair_back_L1", Vector2(1590, 540), false],
	["hair_back_L3", "hair_back_L2", Vector2(1670, 800), false],
	["hair_side_R1", "head", Vector2(1100, 300), true],
	["hair_side_R2", "hair_side_R1", Vector2(1090, 650), true],
	["hair_side_R3", "hair_side_R2", Vector2(1080, 1000), false],
	["hair_side_L1", "head", Vector2(1490, 300), true],
	["hair_side_L2", "hair_side_L1", Vector2(1500, 650), true],
	["hair_side_L3", "hair_side_L2", Vector2(1510, 1000), false],
	["bangs1", "head", Vector2(1290, 300), true],
	["bangs2", "bangs1", Vector2(1290, 450), false],
	["bangs3", "bangs2", Vector2(1290, 610), false],
	["ahoge1", "head", Vector2(1260, 300), true],
	["ahoge2", "ahoge1", Vector2(1260, 150), false],
	["ahoge3", "ahoge2", Vector2(1260, 30), false],
]

var _bones: Dictionary = {}
var _last_polygon: Polygon2D


func build(parent: Node) -> Error:
	var file := FileAccess.open("res://art/layout.json", FileAccess.READ)
	if file == null:
		push_error("Cannot open art/layout.json. Run tools/prepare_pieces.py.")
		return FileAccess.get_open_error()
	var layout = JSON.parse_string(file.get_as_text())
	if not layout is Dictionary or not layout.has("pieces"):
		push_error("Invalid character layout.")
		return ERR_FILE_CORRUPT

	_bones.clear()
	var character := Node2D.new()
	character.name = "Character"
	parent.add_child(character)
	var skeleton := Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	character.add_child(skeleton)
	skeleton.owner = character
	_build_bones(character, skeleton)

	# layout.json lists the active outfit's pieces back to front (see tools/prepare_pieces.py).
	var pieces: Array = layout["pieces"]
	for index in range(pieces.size()):
		var error := _build_polygon(character, pieces[index])
		if error != OK:
			character.free()
			return error

	var animation_player := AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	character.add_child(animation_player)
	animation_player.owner = character
	var library := AnimationLibrary.new()
	library.add_animation("RESET", Animation.new())
	animation_player.add_animation_library("", library)
	character.set_script(preload("res://scripts/rig/idle_character.gd"))

	var scene := PackedScene.new()
	var result := scene.pack(character)
	if result == OK:
		result = ResourceSaver.save(scene, OUTPUT)
	character.free()
	if result == OK:
		print("Built ", OUTPUT)
	return result


func _build_bones(character: Node2D, skeleton: Skeleton2D) -> void:
	for entry in BONE_CONFIG:
		var bone_name: String = entry[0]
		var parent_name: String = entry[1]
		var canvas_pos: Vector2 = entry[2]
		var parent: Node = skeleton if parent_name.is_empty() else _bones[parent_name]
		var parent_canvas := Vector2.ZERO if parent_name.is_empty() else _bone_canvas_position(parent_name)
		if entry[3]:
			var fx := Bone2D.new()
			fx.name = bone_name + "_fx"
			parent.add_child(fx)
			fx.owner = character
			fx.unique_name_in_owner = true
			fx.position = canvas_pos - parent_canvas
			fx.rest = fx.transform
			fx.set_autocalculate_length_and_angle(false)
			fx.set_length(50.0)
			parent = fx
			parent_canvas = canvas_pos
		var bone := Bone2D.new()
		bone.name = bone_name
		parent.add_child(bone)
		bone.owner = character
		bone.unique_name_in_owner = true
		bone.position = canvas_pos - parent_canvas
		bone.rest = bone.transform
		bone.set_autocalculate_length_and_angle(false)
		bone.set_length(50.0)
		_bones[bone_name] = bone


func _bone_canvas_position(bone_name: String) -> Vector2:
	for entry in BONE_CONFIG:
		if entry[0] == bone_name:
			return entry[2]
	assert(false, "Unknown bone: " + bone_name)
	return Vector2.ZERO


func _build_polygon(character: Node2D, piece: Dictionary) -> Error:
	# Runtime clothing passes an already-trimmed ImageTexture; generated scenes load from disk.
	var texture := piece.get("texture_resource") as Texture2D
	if texture == null:
		texture = load(piece["texture"]) as Texture2D
	if texture == null:
		push_error("Missing texture: %s" % piece["texture"])
		return ERR_FILE_NOT_FOUND
	var polygon := Polygon2D.new()
	polygon.name = piece.get("name", piece["slot"])
	polygon.set_meta("variant", piece.get("variant", "base"))
	polygon.set_meta("layer", piece.get("layer", 0))
	polygon.set_meta("response_scale", piece.get("response_scale", 1.0))
	polygon.set_meta("traits", PackedStringArray(piece.get("traits", [])))
	polygon.set_meta("clothing_item", str(piece.get("item", "")))
	character.add_child(polygon)
	polygon.owner = character
	polygon.position = Vector2(piece["x"], piece["y"])
	polygon.texture = texture
	polygon.skeleton = NodePath("../Skeleton2D")

	var columns: int = piece["grid"][0]
	var rows: int = piece["grid"][1]
	var vertices := PackedVector2Array()
	var triangles: Array[PackedInt32Array] = []
	var weights_by_bone: Dictionary = {}
	var grid_indices: Array[PackedInt32Array] = []
	for row in range(rows):
		var grid_row := PackedInt32Array()
		grid_row.resize(columns)
		grid_indices.append(grid_row)
	# Polygon2D expects the outline before the internal vertices.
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
	for cell in order:
		var uv := Vector2(float(cell.x) / (columns - 1), float(cell.y) / (rows - 1))
		var point := uv * Vector2(piece["w"], piece["h"])
		var grid_row := grid_indices[cell.y]
		grid_row[cell.x] = vertices.size()
		grid_indices[cell.y] = grid_row
		vertices.append(point)
		weights_by_bone[vertices.size() - 1] = _piece_weights(piece, point + polygon.position, uv)
	for row in range(rows - 1):
		for column in range(columns - 1):
			var top_left := grid_indices[row][column]
			var top_right := grid_indices[row][column + 1]
			var bottom_left := grid_indices[row + 1][column]
			var bottom_right := grid_indices[row + 1][column + 1]
			triangles.append(PackedInt32Array([top_left, top_right, bottom_left]))
			triangles.append(PackedInt32Array([top_right, bottom_right, bottom_left]))
	polygon.polygon = vertices
	polygon.internal_vertex_count = (columns - 2) * (rows - 2)
	polygon.uv = vertices
	polygon.polygons = triangles

	var bone_arrays: Dictionary = {}
	for vertex in weights_by_bone:
		var weights: Dictionary = weights_by_bone[vertex]
		for bone_name in weights:
			if not bone_arrays.has(bone_name):
				var values := PackedFloat32Array()
				values.resize(vertices.size())
				bone_arrays[bone_name] = values
			var values: PackedFloat32Array = bone_arrays[bone_name]
			values[vertex] = weights[bone_name]
			bone_arrays[bone_name] = values
	for bone_name in bone_arrays:
		var bone: Bone2D = _bones[bone_name]
		polygon.add_bone(polygon.get_path_to(bone), bone_arrays[bone_name])
	_last_polygon = polygon
	return OK


# Builds one skinned piece at runtime (clothing equip) and returns it, already a child of the
# character. Bones are looked up in the live skeleton instead of being created.
func create_piece(character: Node2D, piece: Dictionary) -> Polygon2D:
	_bones.clear()
	var skeleton := character.get_node("Skeleton2D")
	for entry in BONE_CONFIG:
		var bone := skeleton.find_child(entry[0], true, false) as Bone2D
		if bone != null:
			_bones[entry[0]] = bone
	_last_polygon = null
	if _build_polygon(character, piece) != OK:
		return null
	return _last_polygon


# Overlay clothing reuses a body slot's weighting plan. "weight_plan" keys: slot, body_rect (x, y,
# w, h of that body piece, so the plan's UV lines up), freedom (0 = rigid on rigid_bone, 1 = full
# body plan), rigid_bone, and pin {edge, extent, bone} which holds an edge fixed to a bone.
func _piece_weights(piece: Dictionary, point: Vector2, uv: Vector2) -> Dictionary:
	var plan = piece.get("weight_plan")
	if not plan is Dictionary:
		return _vertex_weights(piece["slot"], point, uv)
	var rect: Array = plan["body_rect"]
	var body_uv := ((point - Vector2(rect[0], rect[1])) / Vector2(rect[2], rect[3])).clamp(Vector2.ZERO, Vector2.ONE)
	var weights := _vertex_weights(plan["slot"], point, body_uv)
	var freedom := clampf(float(plan.get("freedom", 1.0)), 0.0, 1.0)
	var rigid: String = plan.get("rigid_bone", "spine_chest")
	if freedom < 1.0:
		for bone_name in weights.keys():
			weights[bone_name] *= freedom
		weights[rigid] = weights.get(rigid, 0.0) + (1.0 - freedom)
	var hold := pin_hold(plan.get("pin"), uv)
	if hold > 0.0:
		for bone_name in weights.keys():
			weights[bone_name] *= 1.0 - hold
		var pin_bone: String = plan["pin"].get("bone", rigid)
		weights[pin_bone] = weights.get(pin_bone, 0.0) + hold
	return weights


# 1 on the pinned edge, easing to 0 over "extent" (fraction of the piece).
func pin_hold(pin, uv: Vector2) -> float:
	if not pin is Dictionary:
		return 0.0
	var distance := 1.0
	match str(pin.get("edge", "top")):
		"top":
			distance = uv.y
		"bottom":
			distance = 1.0 - uv.y
		"left":
			distance = uv.x
		"right":
			distance = 1.0 - uv.x
	return 1.0 - _blend(0.0, maxf(float(pin.get("extent", 0.3)), 0.001), distance)


func _blend(start: float, end: float, value: float) -> float:
	return smoothstep(start, end, value)


func _armpit_binding(part: String, point: Vector2) -> float:
	if part == "torso":
		var side := "R" if point.x < 1300.0 else "L"
		var center: Vector2 = ARMPIT_TORSO_CENTERS[side]
		var offset := (point - center) / ARMPIT_TORSO_RADII
		return 1.0 - _blend(0.72, 1.05, offset.length())
	if part == "arm_right" or part == "arm_left":
		return 1.0 if point.y <= ARMPIT_SEAM_Y else 0.0
	return 0.0


func _vertex_weights(slot: String, point: Vector2, uv: Vector2) -> Dictionary:
	var weights := {}
	var right := _blend(1260.0, 1340.0, point.x)
	match slot:
		"eyes", "mouth", "head":
			weights["head"] = 1.0
		"neck":
			var lower := _blend(0.35, 1.0, uv.y)
			weights["head"] = 1.0 - lower
			weights["spine_chest"] = lower
		"torso":
			# Body, shoulders and upper back. The chest slot carries the bust bones.
			var bottom := _blend(0.62, 1.0, uv.y) * 0.5
			var upper := 1.0 - _blend(0.05, 0.4, uv.y)
			var shoulder := upper * _blend(0.05, 0.38, absf(uv.x - 0.5))
			weights["spine_lower"] = bottom
			weights["spine_chest"] = (1.0 - bottom) * (1.0 - shoulder)
			weights["shoulder_R"] = (1.0 - bottom) * shoulder * (1.0 - right)
			weights["shoulder_L"] = (1.0 - bottom) * shoulder * right
			var side := "L" if point.x >= 1300.0 else "R"
			var seam := _armpit_binding("torso", point)
			if seam > 0.0:
				for bone_name in weights.keys():
					weights[bone_name] *= 1.0 - seam
				weights["shoulder_" + side] = weights.get("shoulder_" + side, 0.0) + seam
		"chest":
			# Each breast follows its own chest bone; the top blends into the collarbone.
			var top := 1.0 - _blend(0.0, 0.35, uv.y)
			var spine := 0.1 + 0.6 * top
			# Fully pin the top seam to the torso so the bust hangs from it instead of detaching.
			spine += (1.0 - spine) * (1.0 - _blend(0.0, 0.45, uv.y))
			weights["spine_chest"] = spine
			weights["chest_R"] = (1.0 - spine) * (1.0 - right)
			weights["chest_L"] = (1.0 - spine) * right
		"belly":
			var top := 1.0 - _blend(0.0, 0.3, uv.y)
			var bottom := _blend(0.5, 1.0, uv.y)
			weights["spine_lower"] = top * 0.75
			weights["belly_R"] = (1.0 - top * 0.75) * (1.0 - right) * (1.0 - bottom * 0.5)
			weights["belly_L"] = (1.0 - top * 0.75) * right * (1.0 - bottom * 0.5)
			weights["belly_low"] = (1.0 - top * 0.75) * bottom * 0.5
		"hips":
			var sides := _blend(0.1, 0.6, uv.y) * 0.35
			weights["hips"] = 1.0 - sides
			weights["hip_R"] = sides * (1.0 - right)
			weights["hip_L"] = sides * right
		"arm_right", "arm_left", "leg_right", "leg_left":
			# Slots use the character's own left and right. Bones do too: *_L sits on the viewer's right.
			var side := "L" if slot.ends_with("_left") else "R"
			var is_arm := slot.begins_with("arm")
			var upper := "arm_" + side + "_upper" if is_arm else "hip_" + side
			var middle := "elbow_" + side if is_arm else "knee_" + side
			var lower := "wrist_" + side if is_arm else "ankle_" + side
			var joint_y := 1845.0 if is_arm else 2506.0
			var end_y := 2090.0 if is_arm else 3160.0
			var first := _blend(joint_y - 120.0, joint_y + 120.0, point.y)
			var second := _blend(end_y - 100.0, end_y + 100.0, point.y)
			var attachment := 0.0 if is_arm else 1.0 - _blend(2160.0, 2340.0, point.y)
			if not is_arm:
				var hips_uv_y := (point.y - 1687.0) / 539.0
				var sides := _blend(0.1, 0.6, hips_uv_y) * 0.35
				weights["hips"] = attachment * (1.0 - sides)
				weights["hip_R"] = attachment * sides * (1.0 - right)
				weights["hip_L"] = attachment * sides * right
			var thigh := 0.0 if is_arm else _blend(2160.0, 2290.0, point.y) * (1.0 - first)
			weights[upper] = weights.get(upper, 0.0) + (1.0 - attachment) * (1.0 - first - thigh)
			if not is_arm:
				weights["thigh_" + side] = (1.0 - attachment) * thigh
			weights[middle] = (1.0 - attachment) * first * (1.0 - second)
			var fingertip := 0.0
			if is_arm:
				fingertip = _blend(1750.0, 1950.0, point.x) if side == "L" \
					else 1.0 - _blend(650.0, 850.0, point.x)
				weights["root"] = second * fingertip
			weights[lower] = (1.0 - attachment) * second * (1.0 - fingertip)
			if is_arm:
				# The shoulder cap shares the torso's armpit seam binding; below it the arm moves on its own.
				if point.y <= ARMPIT_SEAM_Y:
					weights = {}
					weights["shoulder_" + side] = 1.0
				else:
					var shoulder_share := 1.0 - _blend(ARMPIT_SEAM_Y, ARMPIT_SEAM_Y + 140.0, point.y)
					for bone_name in weights.keys():
						weights[bone_name] = weights[bone_name] * (1.0 - shoulder_share)
					weights["shoulder_" + side] = shoulder_share
		"hair_back", "hair_side_locks":
			var prefix := "hair_back_" if slot == "hair_back" else "hair_side_"
			var loose := _blend(0.05, 0.55, uv.y) * 0.65
			var lower := _blend(0.45, 0.85, uv.y)
			weights["head"] = 1.0 - loose
			weights[prefix + "L1"] = loose * (1.0 - right) * (1.0 - lower)
			weights[prefix + "R1"] = loose * right * (1.0 - lower)
			weights[prefix + "L2"] = loose * (1.0 - right) * lower
			weights[prefix + "R2"] = loose * right * lower
		"hair_front":
			var tuft := (1.0 - _blend(0.15, 0.45, uv.y)) * 0.4
			var bangs := _blend(0.35, 0.9, uv.y) * 0.5
			weights["head"] = 1.0 - tuft - bangs
			weights["ahoge1"] = tuft
			weights["bangs1"] = bangs
		_:
			push_error("No weighting plan for " + slot)
			weights["root"] = 1.0
	var names := weights.keys()
	names.sort_custom(func(a, b): return weights[a] > weights[b])
	var result := {}
	var total := 0.0
	for bone_name in names:
		var weight: float = weights[bone_name]
		if weight >= 0.02 and result.size() < 4:
			result[bone_name] = weight
			total += weight
	for bone_name in result:
		result[bone_name] /= total
	return result
