extends RefCounted

const RUB_THRESHOLD := 14.0
const HIT_BOUNDS_MAX_AGE_MS := 150 # re-skin a part at least this often even when the cursor is far
const HIT_BOUNDS_MARGIN := 120.0 # how far a part may move within that time (bounce, deformation)
const RUB_HIT_INTERVAL := 2 # while rubbing, re-run the hit test every Nth frame
const SLAP_DECAY_TIME := 4.0 # a slap lasts this many damping time constants
const SLAP_RECOIL_SCALE := 0.35 # flesh converges on the impact point instead of lifting
const SLAP_RIPPLE_PX := 14.0
const SIZE_REFERENCE := 0.35 # touch size slider value that keeps each part's default contact radius
const RELEASE_EPSILON := 0.001
# How much of a rub or slap actually moves parts with little give (bone and tight skin behind them):
# the touch displacement is multiplied by this. 1.0 = fully soft, 0.0 = immovable.
const RIGID_PARTS := {"torso": 0.12, "neck": 0.08, "head": 0.1}
# Rubbing drags the flesh along with the fingertip, then it springs back and wobbles.
const FLESH_REST_EPSILON := 0.05
const FLESH_MAX_SHEAR := 0.3 # how far flesh can be carried, as a fraction of the touch radius
const FLESH_PRESS_SCALE := 0.25 # pinch under the fingertip while rubbing (the slap keeps full strength)
# Upper-torso growth around the chest bones at full weight, as a fraction of each vertex's offset
# from the bone. The chest itself has drawn stage-2 art instead.
const CHEST_GROWTH := Vector2(0.18, 0.15)
# Weight-2 artwork used by enable_art_transition().
const W2_NEXT := {
	"chest": "res://art/parts/chest/chest_base_w2.png",
	"belly": "res://art/parts/belly/belly_base_w2.png",
	"torso": "res://art/parts/torso/torso_base_w2.png",
	"hips": "res://art/parts/hips/hips_base_w2.png",
	"leg_right": "res://art/parts/leg_right/leg_right_base_w2.png",
	"leg_left": "res://art/parts/leg_left/leg_left_base_w2.png",
}
const W2_REVEAL := "res://art/morph_maps/belly_reveal.png"
const W3_NEXT := {
	"chest": "res://art/parts/chest/chest_base_w3.png",
	"belly": "res://art/parts/belly/belly_base_w3.png",
	"torso": "res://art/parts/torso/torso_base_w3.png",
	"hips": "res://art/parts/hips/hips_base_w3.png",
	"leg_right": "res://art/parts/leg_right/leg_right_base_w3.png",
	"leg_left": "res://art/parts/leg_left/leg_left_base_w3.png",
}
const W3_FOLLOW := {"chest": "res://art/morph_maps/chest_follow_2.png"}
# Parts whose clothing follows a smoother map than their own art morph (silhouette growth only).
const W2_FOLLOW := {"chest": "res://art/morph_maps/chest_follow.png"}
# The torso and arm Y creases share one shoulder transform. Around them the two parts move together,
# taking only part of a touch, so that the overlapping art layers stay attached without going stiff.
const SHOULDER_GIVE := 0.6
const ARMPIT_SEAM_Y := 1180.0
# The waist edge of the hips and shorts barely moves, so it stays put while the belly moves freely.
# Full stiffness above the first height (character space), fading out toward the second.
const WAIST_STIFF_TOP := 1820.0
const WAIST_STIFF_BOTTOM := 1960.0
const WAIST_STIFFNESS := 0.85 # share of touch motion removed
# Where each hip outline meets the belly outline, at weight stages 1, 2 and 3 (character space).
const HIP_JUNCTIONS := [
	[Vector2(1012.0, 1722.0), Vector2(972.0, 1740.0), Vector2(888.0, 1764.0)],
	[Vector2(1588.0, 1720.0), Vector2(1626.0, 1740.0), Vector2(1712.0, 1764.0)],
]
# The hip line bends with the belly fully within x of a junction, fading out by y.
const JUNCTION_BEND := Vector2(80.0, 170.0)
const JUNCTION_FOLLOW := 0.4 # share of the belly's movement the hips take there
# The top of the belly and the bottom of the torso move as one so their line art cannot part.
# Both are fully welded between the middle two heights (character space), fading out beyond them.
const TOP_WELD_Y := Vector4(1440.0, 1520.0, 1575.0, 1650.0)
const TOP_WELD_GIVE := 0.6 # share of the two parts' combined touch motion the seam takes
const ARMPIT_TORSO_CENTERS := {
	"R": Vector2(1016.0, 1105.0),
	"L": Vector2(1563.0, 1105.0),
}
const ARMPIT_CONTACT_RADII := Vector2(62.0, 100.0)
# Touching one of these also touches the parts underneath it. Only hips variants that carry the
# "follows_body" trait (jeanshorts) deform with the body; bare hips just sit behind the legs.
const COUPLED := {
	"hips": ["belly", "leg_right", "leg_left"],
}

class Surface:
	var polygon: Polygon2D
	var posed_bounds := Rect2()   # last skinned bounds, used to skip far-away hit tests
	var posed_bounds_time := -1000000
	var image: Image
	var base_vertices: PackedVector2Array
	var shape_vertices: PackedVector2Array
	var art_vertices: PackedVector2Array
	var uvs: PackedVector2Array
	var triangles: Array[PackedInt32Array]
	var influences: Array = []
	var center := Vector2(0.5, 0.5)
	var radius := 140.0
	var softness := 0.5
	var size := 0.35
	var slap_size := 0.65
	var squish := 0.5
	var bulge := 0.5
	var jiggle := 0.5
	var jiggle_damping := 0.5
	var drag_follow := 0.5
	var elasticity := 0.5
	var amount := 0.0
	var velocity := 0.0
	var target := 0.0
	var slap_time := -1.0
	var drag := Vector2.ZERO
	var active := false
	var changed := false
	var belly_state := INF
	var art_state := INF
	var has_contact_mesh := false
	var flesh := PackedVector2Array()
	var flesh_velocity := PackedVector2Array()
	var flesh_energy := 0.0
	# Caches of values that never change for a surface, so they are not recomputed every frame.
	var located := {} # local point -> [triangle, b, c] in the rest mesh, or [] outside it
	var landmark_offsets := PackedVector2Array() # per vertex; emptied when the morph map changes
	var landmark_offsets_2 := PackedVector2Array() # the same for stage 2 -> 3
	var position_image: Image
	var position_texture: ImageTexture

var _character: Node2D
var _params: RigParams
var _surfaces: Array[Surface] = []
var _by_name: Dictionary = {}
var _held := false
var _rubbing := false
var _press_position := Vector2.ZERO
var _cursor := Vector2.ZERO
var _last_cursor := Vector2.ZERO
var _rub_frame := 0
var _rub_hits: Array = []
var _next_images := {}
var _landmark_images := {}
var _follow_offsets := {} # part -> per-vertex weight-2 offsets that clothing follows
var _belly_reveal: Image
var _next_images_2 := {}
var _landmark_images_2 := {}


func _init(character: Node2D, params: RigParams) -> void:
	_character = character
	_params = params
	for node in character.get_children():
		if not node is Polygon2D:
			continue
		var surface := _make_surface(node as Polygon2D)
		_surfaces.append(surface)
		_by_name[surface.polygon.name] = surface


func _make_surface(polygon: Polygon2D) -> Surface:
	var surface := Surface.new()
	surface.polygon = polygon
	surface.image = polygon.texture.get_image()
	surface.base_vertices = polygon.polygon.duplicate()
	surface.shape_vertices = surface.base_vertices.duplicate()
	surface.art_vertices = surface.base_vertices.duplicate()
	surface.uvs = polygon.uv.duplicate()
	surface.triangles.assign(polygon.polygons)
	for i in range(surface.base_vertices.size()):
		surface.influences.append([])
	for bone_index in range(polygon.get_bone_count()):
		var bone := polygon.get_node(polygon.get_bone_path(bone_index)) as Bone2D
		var weights := polygon.get_bone_weights(bone_index)
		for i in range(weights.size()):
			if weights[i] > 0.0:
				surface.influences[i].append([bone, weights[i]])
	surface.flesh.resize(surface.base_vertices.size())
	surface.flesh_velocity.resize(surface.base_vertices.size())
	return surface


# Share of touch motion to remove from hips or cloth resting at this point.
func waist_stiffness(point: Vector2) -> float:
	return WAIST_STIFFNESS * (1.0 - smoothstep(WAIST_STIFF_TOP, WAIST_STIFF_BOTTOM, point.y))


# --- Hip junctions ---

var _junction_vertices: Array[int] = []
var _junction_progress := -1.0


# For each side: the junction's position and how far touch has moved the belly outline there.
func junction_moves() -> Array:
	var belly: Surface = _by_name["belly"]
	var progress := _params.stage_position()
	if _junction_vertices.is_empty() or progress != _junction_progress:
		_junction_progress = progress
		_junction_vertices.clear()
		var limit := belly.image.get_size() - Vector2i.ONE
		for junction in HIP_JUNCTIONS:
			var anchor := _junction_at(junction, progress)
			var nearest := 0
			var best := INF
			for i in range(belly.uvs.size()):
				var distance := anchor.distance_squared_to(belly.polygon.transform * belly.shape_vertices[i])
				if distance < best \
						and belly.image.get_pixelv(Vector2i(belly.uvs[i]).clamp(Vector2i.ZERO, limit)).a > 0.5:
					best = distance
					nearest = i
			_junction_vertices.append(nearest)
	var moves: Array = []
	for side in range(HIP_JUNCTIONS.size()):
		var index := _junction_vertices[side]
		var anchor := _junction_at(HIP_JUNCTIONS[side], progress)
		moves.append([anchor, belly.polygon.polygon[index] - belly.shape_vertices[index]])
	return moves


func _junction_at(junction: Array, position: float) -> Vector2:
	var index := mini(int(position), junction.size() - 2)
	return (junction[index] as Vector2).lerp(junction[index + 1], position - float(index))


# Bends the hip line toward the belly near each junction.
func follow_junctions(point: Vector2, offset: Vector2, moves: Array) -> Vector2:
	for move in moves:
		var weight := 1.0 - smoothstep(JUNCTION_BEND.x, JUNCTION_BEND.y, point.distance_to(move[0]))
		var moved: Vector2 = move[1]
		offset = offset.lerp(moved * JUNCTION_FOLLOW, weight)
	return offset


# --- Belly to torso weld ---

var _top_weld := {} # surface name -> [vertex, matching vertex on the other part, weight] rows
var _top_weld_progress := -1.0


func _build_top_weld(part: String, other: String) -> Array:
	var surface: Surface = _by_name[part]
	var target: Surface = _by_name[other]
	var candidates := {}
	for i in range(target.shape_vertices.size()):
		var at := target.polygon.transform * target.shape_vertices[i]
		if at.y > TOP_WELD_Y.x - 40.0 and at.y < TOP_WELD_Y.w + 40.0:
			candidates[i] = at
	var rows: Array = []
	for i in range(surface.shape_vertices.size()):
		var point := surface.polygon.transform * surface.shape_vertices[i]
		var weight := smoothstep(TOP_WELD_Y.x, TOP_WELD_Y.y, point.y) \
			* (1.0 - smoothstep(TOP_WELD_Y.z, TOP_WELD_Y.w, point.y))
		if weight <= 0.0:
			continue
		var nearest := -1
		var best := 40.0 * 40.0
		for n in candidates:
			var distance := point.distance_squared_to(candidates[n])
			if distance < best:
				best = distance
				nearest = n
		if nearest >= 0:
			rows.append([i, nearest, weight])
	return rows


# Runs after both parts have deformed. A touch on either one moves both sides of the seam alike.
func _weld_belly_to_torso() -> void:
	var belly: Surface = _by_name["belly"]
	var torso: Surface = _by_name["torso"]
	if not (_has_contact(belly) or _has_contact(torso)):
		return
	var progress := snappedf(_params.stage_position(), 0.05)
	if progress != _top_weld_progress:
		_top_weld_progress = progress
		_top_weld = {"belly": _build_top_weld("belly", "torso"), "torso": _build_top_weld("torso", "belly")}
	var belly_vertices := belly.polygon.polygon
	var torso_vertices := torso.polygon.polygon
	var belly_touch := surface_offsets("belly", true)
	var torso_touch := surface_offsets("torso", true)
	for row in _top_weld["belly"]:
		var i: int = row[0]
		var n: int = row[1]
		var shared: Vector2 = (belly_touch[i] + torso_touch[n]) * TOP_WELD_GIVE
		belly_vertices[i] = belly.shape_vertices[i] + belly_touch[i].lerp(shared, row[2])
	for row in _top_weld["torso"]:
		var i: int = row[0]
		var n: int = row[1]
		var shared: Vector2 = (torso_touch[i] + belly_touch[n]) * TOP_WELD_GIVE
		torso_vertices[i] = torso.shape_vertices[i] + torso_touch[i].lerp(shared, row[2])
	belly.polygon.polygon = belly_vertices
	torso.polygon.polygon = torso_vertices
	# Both must be rebuilt next frame, or the welded offsets would stay behind after release.
	belly.has_contact_mesh = true
	torso.changed = true


# --- Shoulder weld ---

func _shoulder_weight(part: String, surface: Surface, index: int) -> float:
	var point := surface.polygon.transform * surface.base_vertices[index]
	if part != "torso":
		return 1.0 - smoothstep(ARMPIT_SEAM_Y, ARMPIT_SEAM_Y + 80.0, point.y)
	var uv := surface.uvs[index] / Vector2(surface.image.get_size())
	var shoulder := smoothstep(0.18, 0.38, absf(uv.x - 0.5)) * (1.0 - smoothstep(0.12, 0.42, uv.y))
	return maxf(shoulder, _armpit_binding(part, point))


# The shared motion is built on the arm's coarse mesh and the torso samples that same mesh, so both
# sides of the crease bend along identical lines.
func _weld_shoulders() -> void:
	var torso: Surface = _by_name["torso"]
	var torso_touch := surface_offsets("torso", true)
	var torso_vertices := torso.polygon.polygon
	var torso_welded := false
	for part in ["arm_right", "arm_left"]:
		var arm: Surface = _by_name[part]
		if not (_has_contact(arm) or _has_contact(torso)):
			continue
		var arm_touch := surface_offsets(part, true)
		var shared := arm_touch.duplicate()
		var arm_vertices := arm.polygon.polygon
		for i in range(arm_vertices.size()):
			var point := arm.polygon.transform * arm.base_vertices[i]
			var weight := _shoulder_weight(part, arm, i)
			if weight > 0.0: # searching the fine torso mesh is only worth it near the shoulder
				var torso_part := _interpolate_surface_offset(torso, torso_touch, point) \
					if _has_contact(torso) else Vector2.ZERO
				shared[i] = arm_touch[i].lerp((arm_touch[i] + torso_part) * SHOULDER_GIVE, weight)
			arm_vertices[i] = arm.shape_vertices[i] + shared[i]
		arm.polygon.polygon = arm_vertices
		arm.changed = true
		var bounds := Rect2(arm.polygon.position, Vector2(arm.image.get_size()))
		var right: bool = part == "arm_right"
		for i in range(torso_vertices.size()):
			var point := torso.polygon.transform * torso.base_vertices[i]
			var weight := _shoulder_weight("torso", torso, i)
			if weight <= 0.0 or (point.x < 1300.0) != right:
				continue
			var target := _interpolate_surface_offset(arm, shared, point) if bounds.has_point(point) \
				else torso_touch[i] * SHOULDER_GIVE
			torso_vertices[i] = torso.shape_vertices[i] + torso_touch[i].lerp(target, weight)
			torso_welded = true
	if torso_welded:
		torso.polygon.polygon = torso_vertices
		torso.changed = true


# --- Clothing support: swap a surface's polygon (variant replace) and read its deformation. ---

func rebuild_surface(part: String) -> bool:
	var polygon := _character.get_node_or_null(part) as Polygon2D
	if polygon == null or not _by_name.has(part):
		push_error("Cannot rebuild missing surface: " + part)
		return false
	var surface := _make_surface(polygon)
	_surfaces[_surfaces.find(_by_name[part])] = surface
	_by_name[part] = surface
	return true


# Hit testing walks _surfaces back to front, so it must follow the polygons' draw order.
func resort_surfaces() -> void:
	_surfaces.sort_custom(func(a: Surface, b: Surface) -> bool: return a.polygon.get_index() < b.polygon.get_index())


func set_belly_reveal(texture: Texture2D) -> void:
	if texture != null:
		_belly_reveal = texture.get_image()


# How far each vertex of a surface is currently displaced from rest (touch, weight).
# With touch_only the weight shape is left out.
func surface_offsets(part: String, touch_only: bool = false) -> PackedVector2Array:
	var result := PackedVector2Array()
	if not _by_name.has(part):
		return result
	var surface: Surface = _by_name[part]
	var current := surface.polygon.polygon
	var rest := surface.shape_vertices if touch_only else surface.base_vertices
	result.resize(current.size())
	for i in range(current.size()):
		result[i] = current[i] - rest[i]
	if not touch_only and W2_FOLLOW.has(part) and _landmark_images.has(part):
		var first_step := _params.step_progress(0)
		var second_step := _params.step_progress(1)
		var growth := _follow_map_offsets(surface, part, W2_FOLLOW[part])
		var growth_2 := _follow_map_offsets(surface, part, W3_FOLLOW[part])
		for i in range(current.size()):
			result[i] = current[i] - surface.shape_vertices[i] + growth[i] * first_step \
				+ growth_2[i] * second_step
	return result


func _follow_map_offsets(surface: Surface, part: String, path: String) -> PackedVector2Array:
	if not _follow_offsets.has(path):
		var image: Image = (load(path) as Texture2D).get_image()
		var size := Vector2(surface.image.get_size())
		var offsets := PackedVector2Array()
		for uv in surface.uvs:
			offsets.append(_sample_offset(image, uv / size))
		_follow_offsets[path] = offsets
	return _follow_offsets[path]


# Re-points the weight-2 artwork of a part (hips) after its variant changed. Returns the part's
# new position texture for the shader, or null when the variant has no weight-2 art.
func configure_part_transition(part: String, landmark_map: Texture2D, next_art: Texture2D,
		landmark_map_2: Texture2D = null, next_art_2: Texture2D = null) -> Texture2D:
	if not _by_name.has(part):
		return null
	var surface: Surface = _by_name[part]
	surface.landmark_offsets = PackedVector2Array()
	surface.landmark_offsets_2 = PackedVector2Array()
	if landmark_map != null and next_art != null and landmark_map_2 != null and next_art_2 != null:
		_landmark_images_2[part] = landmark_map_2.get_image()
		_next_images_2[part] = next_art_2.get_image()
	else:
		_landmark_images_2.erase(part)
		_next_images_2.erase(part)
	if landmark_map == null or next_art == null:
		_landmark_images.erase(part)
		_next_images.erase(part)
		surface.position_image = null
		surface.position_texture = null
	else:
		_landmark_images[part] = landmark_map.get_image()
		_next_images[part] = next_art.get_image()
		var columns := {}
		var rows := {}
		for uv in surface.uvs:
			columns[snappedf(uv.x, 0.001)] = true
			rows[snappedf(uv.y, 0.001)] = true
		surface.position_image = Image.create(columns.size(), rows.size(), false, Image.FORMAT_RGBAF)
		_fill_position_image(surface, surface.base_vertices)
		surface.position_texture = ImageTexture.create_from_image(surface.position_image)
	surface.art_state = INF
	surface.changed = true
	return surface.position_texture


func begin(point: Vector2) -> bool:
	_cursor = point
	_last_cursor = point
	_press_position = point
	var hits := _hit_test(point)
	if hits.is_empty():
		return false
	_held = true
	_rubbing = false
	_rub_hits = []
	_set_hits(hits, Vector2.ZERO, true)
	return true


func move(point: Vector2) -> void:
	_cursor = point
	if _held and not _rubbing and point.distance_to(_press_position) >= RUB_THRESHOLD:
		_rubbing = true
		for surface in _surfaces:
			if surface.slap_time >= 0.0:
				surface.slap_time = -1.0
				surface.amount = maxf(0.0, surface.amount)
				surface.velocity = 0.0


func end() -> void:
	_held = false
	_rubbing = false
	for surface in _surfaces:
		surface.target = 0.0


func is_active() -> bool:
	return _held


func enable_art_transition(maps: Dictionary, second_maps: Dictionary = {}) -> Dictionary:
	_belly_reveal = (load(W2_REVEAL) as Texture2D).get_image()
	var positions := {}
	for name in maps:
		_landmark_images[name] = maps[name].get_image()
		var surface: Surface = _by_name[name]
		surface.landmark_offsets = PackedVector2Array()
		var columns := {}
		var rows := {}
		for uv in surface.uvs:
			columns[snappedf(uv.x, 0.001)] = true
			rows[snappedf(uv.y, 0.001)] = true
		surface.position_image = Image.create(columns.size(), rows.size(), false, Image.FORMAT_RGBAF)
		_fill_position_image(surface, surface.base_vertices)
		surface.position_texture = ImageTexture.create_from_image(surface.position_image)
		positions[name] = surface.position_texture
	_next_images = {}
	for part in W2_NEXT:
		_next_images[part] = (load(W2_NEXT[part]) as Texture2D).get_image()
	_landmark_images_2 = {}
	_next_images_2 = {}
	for part in second_maps:
		_landmark_images_2[part] = second_maps[part].get_image()
		_next_images_2[part] = (load(W3_NEXT[part]) as Texture2D).get_image()
		(_by_name[part] as Surface).landmark_offsets_2 = PackedVector2Array()
	return positions


func _locate(surface: Surface, local: Vector2) -> Array:
	if surface.located.has(local):
		return surface.located[local]
	var found: Array = []
	for triangle in surface.triangles:
		var a := surface.base_vertices[triangle[0]]
		var ab := surface.base_vertices[triangle[1]] - a
		var ac := surface.base_vertices[triangle[2]] - a
		var denominator := ab.cross(ac)
		if absf(denominator) < 0.0001:
			continue
		var relative := local - a
		var b := relative.cross(ac) / denominator
		var c := ab.cross(relative) / denominator
		if b >= -0.0001 and c >= -0.0001 and b + c <= 1.0001:
			found = [triangle, b, c]
			break
	surface.located[local] = found
	return found


func _interpolate_surface_offset(surface: Surface, offsets: PackedVector2Array, point: Vector2) -> Vector2:
	var local := surface.polygon.transform.affine_inverse() * point
	var found := _locate(surface, local.clamp(Vector2.ZERO, Vector2(surface.image.get_size())))
	if found.is_empty():
		push_error("Cannot locate mesh coordinates on " + str(surface.polygon.name))
		return Vector2.ZERO
	var triangle = found[0]
	var b: float = found[1]
	var c: float = found[2]
	return offsets[triangle[0]] * (1.0 - b - c) + offsets[triangle[1]] * b + offsets[triangle[2]] * c


func _fill_position_image(surface: Surface, vertices: PackedVector2Array) -> void:
	var size := Vector2(surface.image.get_size())
	var grid := surface.position_image.get_size()
	for i in range(vertices.size()):
		var uv := surface.uvs[i] / size
		var x := clampi(roundi(uv.x * (grid.x - 1)), 0, grid.x - 1)
		var y := clampi(roundi(uv.y * (grid.y - 1)), 0, grid.y - 1)
		surface.position_image.set_pixel(x, y, Color(vertices[i].x, vertices[i].y, 0.0, 1.0))


func replace_art(part: String, texture: Texture2D) -> bool:
	if not _by_name.has(part):
		push_error("No character surface named: " + part)
		return false
	var surface: Surface = _by_name[part]
	if texture == null or texture.get_size() != surface.polygon.texture.get_size():
		push_error("Replacement art must match the existing surface dimensions: " + part)
		return false
	var image := texture.get_image()
	if image == null or image.is_empty():
		push_error("Cannot read replacement art: " + part)
		return false
	surface.polygon.texture = texture
	surface.image = image
	surface.belly_state = INF
	return true


func update(delta: float) -> void:
	var finger := Vector2.ZERO
	if _held and _rubbing:
		finger = (_cursor - _last_cursor).limit_length(80.0)
		_rub_frame += 1
		if _rub_frame >= RUB_HIT_INTERVAL or _rub_hits.is_empty():
			_rub_frame = 0
			_rub_hits = _hit_test(_cursor)
		_set_hits(_rub_hits, finger, false)
		_last_cursor = _cursor
	for surface in _surfaces:
		if surface.active:
			if surface.flesh.size() > 0:
				_update_flesh(surface, finger, delta)
			if surface.slap_time >= 0.0:
				surface.slap_time += delta
				if surface.slap_time >= _slap_duration(surface):
					surface.slap_time = -1.0
					surface.amount = 0.0
				else:
					var face_slap := surface.polygon.name == "head"
					var amplitude := 0.25 if face_slap else 1.0
					var damping := _slap_damping(surface)
					surface.amount = amplitude * exp(-damping * surface.slap_time) \
						* sin(TAU * _slap_frequency(surface) * surface.slap_time)
			else:
				var damping_ratio := lerpf(1.0, 0.18, _jiggle(surface)) * _jiggle_damping_factor(surface)
				var lowest := -0.45 * clampf(surface.jiggle, 0.0, 1.0) \
					* _params.elasticity_range(surface.elasticity)
				var remaining := minf(delta, 0.05)
				while remaining > 0.0:
					var step := minf(remaining, 1.0 / 120.0)
					var stiffness := _spring_stiffness(surface)
					var damping := 2.0 * damping_ratio * sqrt(stiffness)
					surface.velocity += ((surface.target - surface.amount) * stiffness - surface.velocity * damping) * step
					surface.amount = clampf(surface.amount + surface.velocity * step, lowest, 1.0)
					remaining -= step
			surface.drag *= exp(-8.0 * delta)
			if surface.slap_time < 0.0 and surface.target == 0.0 \
					and absf(surface.amount) < RELEASE_EPSILON and absf(surface.velocity) < 0.01 \
					and surface.flesh_energy < FLESH_REST_EPSILON:
				surface.amount = 0.0
				surface.velocity = 0.0
				surface.drag = Vector2.ZERO
				if surface.flesh.size() > 0:
					surface.flesh.fill(Vector2.ZERO)
					surface.flesh_velocity.fill(Vector2.ZERO)
					surface.flesh_energy = 0.0
				surface.active = false
			if surface.polygon.name in ["belly", "chest", "leg_right", "leg_left"]:
				_character.call("set_surface_pressure", str(surface.polygon.name), surface.center,
					surface.radius, maxf(0.0, surface.amount) * surface.softness, _drag_for_shader(surface))
		if surface.polygon.name != "hips":
			_apply_deformation(surface)
	# Last, because the hips follow this frame's belly and leg deformation.
	_apply_deformation(_by_name["hips"])
	_weld_shoulders()
	_weld_belly_to_torso()


func _set_hits(hits: Array, movement: Vector2, slap: bool) -> void:
	for surface in _surfaces:
		surface.target = 0.0
	for hit in hits:
		var surface: Surface = hit["surface"]
		surface.center = hit["uv"]
		surface.softness = _softness(surface, surface.center)
		_sample_effects(surface, surface.center)
		surface.radius = _radius(surface, slap)
		surface.active = true
		if slap:
			surface.slap_time = 0.0
			surface.amount = 0.0
			surface.velocity = 0.0
			surface.drag = Vector2.ZERO
		else:
			surface.target = 1.0
			surface.drag = surface.drag.lerp(movement * 0.08, 0.5).limit_length(6.0)


func _softness(surface: Surface, uv: Vector2) -> float:
	var name := str(surface.polygon.name)
	var value := 0.35
	match name:
		"belly":
			value = 0.78 - 0.3 * _params.stomach_fullness
		"chest":
			value = 0.7
		"torso":
			value = 0.35
		"hips":
			value = 0.42 if _has_trait(surface, "follows_body") else 0.6
		"leg_right", "leg_left":
			value = 0.72 if uv.y < 0.35 else 0.28
		"arm_right", "arm_left":
			value = 0.48 if uv.y < 0.75 else 0.3
		"head":
			value = 0.62 - 0.22 * _params.cheek_fullness if uv.y > 0.48 else 0.25
		"hair_back", "hair_front", "hair_side_locks":
			value = 0.3
		"eyes", "mouth", "neck":
			value = 0.22
	var weight_influence := 1.0
	if name in ["head", "neck", "eyes", "mouth", "hair_back", "hair_front", "hair_side_locks"]:
		weight_influence = 0.0
	elif name == "torso":
		weight_influence = 0.0
	return clampf(value + (_params.stage_position() - 0.5) * 0.2 * weight_influence, 0.12, 0.9)


# Samples the part's effect values at a touch point. Head/cheeks and thigh/lower-leg regions blend
# smoothly instead of changing values along a hard seam.
func _sample_effects(surface: Surface, uv: Vector2) -> void:
	var parts: Array = []
	match str(surface.polygon.name):
		"head":
			var cheeks := smoothstep(0.43, 0.53, uv.y)
			parts = [["head", 1.0 - cheeks], ["cheeks", cheeks]]
		"hair_back", "hair_front", "hair_side_locks", "eyes", "mouth":
			parts = [["head", 1.0]]
		"neck":
			parts = [["neck", 1.0]]
		"arm_right", "arm_left":
			parts = [["arms", 1.0]]
		"hips":
			parts = [["hips", 1.0]]
		"leg_right", "leg_left":
			var thigh := 1.0 - smoothstep(0.3, 0.4, uv.y)
			parts = [["thighs", thigh], ["lower_legs", 1.0 - thigh]]
		_:
			parts = [[str(surface.polygon.name), 1.0]]
	# Clothing variants can stiffen or loosen the part they cover (manifest "response_scale").
	var clothing_scale := float(surface.polygon.get_meta("response_scale", 1.0))
	var values := {}
	for effect in RigParams.EFFECTS:
		var value := 0.0
		for entry in parts:
			value += _params.part_effect(str(entry[0]), str(effect)) * float(entry[1])
		values[effect] = value * clothing_scale
	surface.size = values["size"]
	surface.slap_size = values["slap_size"]
	surface.squish = values["squish"]
	surface.bulge = values["bulge"]
	surface.jiggle = values["jiggle"]
	surface.jiggle_damping = values["jiggle_damping"]
	surface.drag_follow = values["drag"]
	surface.elasticity = values["elasticity"]


func _has_trait(surface: Surface, trait_name: String) -> bool:
	var traits: PackedStringArray = surface.polygon.get_meta("traits", PackedStringArray())
	return traits.has(trait_name)


func _jiggle(surface: Surface) -> float:
	return clampf(surface.jiggle, 0.0, 1.0)


func _jiggle_damping_factor(surface: Surface) -> float:
	return _params.jiggle_damping_factor(surface.jiggle_damping)


func _slap_frequency(surface: Surface) -> float:
	return 3.5 * _params.elasticity_speed(surface.elasticity)


func _spring_stiffness(surface: Surface) -> float:
	var speed := _params.elasticity_speed(surface.elasticity)
	return lerpf(180.0, 130.0, surface.softness) * speed * speed


# Slaps ring for longer the more jiggle the part has (damping 8.0 at 0% down to 2.0 at 100%);
# jiggle damping scales how quickly that ring dies down.
func _slap_damping(surface: Surface) -> float:
	return lerpf(8.0, 2.0, _jiggle(surface)) * _jiggle_damping_factor(surface)


func _slap_duration(surface: Surface) -> float:
	return SLAP_DECAY_TIME / _slap_damping(surface)


# The belly radius comes straight from its size values. Other parts keep their own default radius,
# rescaled by how far their size value is from the reference size.
func _radius(surface: Surface, slap: bool = false) -> float:
	var slider := surface.slap_size if slap else surface.size
	if surface.polygon.name == "belly":
		return lerpf(40.0, 130.0, slider)
	var size := Vector2(surface.polygon.texture.get_size())
	var base := clampf(minf(size.x, size.y) * 0.35, 55.0, 170.0)
	return clampf(base * lerpf(40.0, 130.0, slider) / lerpf(40.0, 130.0, SIZE_REFERENCE), 25.0, 260.0)


func _apply_deformation(surface: Surface) -> void:
	var is_head := surface.polygon.name == "head"
	var is_torso := surface.polygon.name == "torso"
	var is_chest := surface.polygon.name == "chest"
	var is_hips := surface.polygon.name == "hips"
	var is_belly := surface.polygon.name == "belly"
	var is_leg := surface.polygon.name in ["leg_right", "leg_left"]
	var is_face_feature := surface.polygon.name in ["eyes", "mouth"]
	var has_flesh := surface.flesh_energy > FLESH_REST_EPSILON
	var following := is_hips and _has_contact(_by_name["belly"])
	var following_head: bool = is_face_feature and _by_name["head"].changed
	var cheek := _params.cheek_fullness if is_head else 0.0
	var progress := _params.stage_position()
	var first_step := _params.step_progress(0)
	var second_step := _params.step_progress(1)
	var cached_belly_shape := is_belly and surface.belly_state == progress
	if cached_belly_shape and not surface.active and not surface.has_contact_mesh:
		return
	var preview_part := _landmark_images.has(str(surface.polygon.name))
	var preview_changed := preview_part and surface.art_state != progress
	var changing := surface.active or preview_changed or (is_head and not is_zero_approx(cheek)) \
		or (is_torso and not is_zero_approx(progress)) \
		or is_belly \
		or (is_leg and progress > 0.0) \
		or following or following_head
	if not changing and not surface.changed:
		return
	var vertices := surface.shape_vertices.duplicate() if cached_belly_shape else surface.base_vertices.duplicate()
	var size := Vector2(surface.polygon.texture.get_size())
	var contact_offsets := PackedVector2Array()
	contact_offsets.resize(vertices.size())
	var transforms := {}
	var polygon_transform := surface.polygon.transform
	var rigidity: float = RIGID_PARTS.get(str(surface.polygon.name), 1.0)
	for i in range(vertices.size()):
		var uv := surface.uvs[i] / size
		if surface.active and (not is_zero_approx(surface.amount) or has_flesh):
			var distance := (uv - surface.center) * size
			# Squish, bulge and ripple are all ~0 beyond ~4 radii; skip their maths there.
			var near := distance.length_squared() <= surface.radius * surface.radius * 16.0
			var influence := 0.0
			if near:
				influence = exp(-0.5 * distance.length_squared() / (surface.radius * surface.radius)) \
					* (1.0 - smoothstep(surface.radius * 0.8, surface.radius * 2.0, distance.length()))
			var slap := surface.slap_time >= 0.0
			var compression := _flesh_squish(distance, surface, slap) if near else Vector2.ZERO
			if not slap:
				# A rub shears the flesh (see _update_flesh); only a light pinch stays under the finger.
				compression *= FLESH_PRESS_SCALE
			var recoil := Vector2.ZERO
			if slap:
				recoil = Vector2(0.0, -24.0) * surface.softness * surface.amount \
					* SLAP_RECOIL_SCALE * surface.jiggle
			contact_offsets[i] = compression + recoil * influence
			contact_offsets[i] += surface.flesh[i]
			contact_offsets[i] *= rigidity
			if is_chest:
				# The top seam stays attached to the torso; only the lower bust moves freely.
				contact_offsets[i] *= smoothstep(0.0, 0.45, uv.y)
			if is_leg or is_hips:
				var point := polygon_transform * surface.base_vertices[i]
				var opening := _leg_opening(point.x, point.x < 1300.0)
				var seam := 1.0 - smoothstep(70.0, 160.0, absf(point.y - opening))
				contact_offsets[i] *= 1.0 - seam
			if is_belly:
				# Keep the upper belly connected to the neighboring arm and shirt silhouettes.
				var edge := smoothstep(0.65, 0.8, absf(uv.x - 0.5) * 2.0)
				# Released at the waist so the belly moves freely there; base hips fill in behind it.
				var upper := 1.0 - smoothstep(1620.0, 1740.0,
					(polygon_transform * surface.base_vertices[i]).y)
				contact_offsets[i] *= 1.0 - 0.5 * edge * upper
		if cached_belly_shape:
			continue
		if is_head and not is_zero_approx(cheek):
			var vertical := smoothstep(0.35, 0.55, uv.y) * (1.0 - smoothstep(0.78, 0.98, uv.y))
			var horizontal := (uv.x - 0.5) * 2.0
			vertices[i].x += horizontal * vertical * 24.0 * cheek
		if is_torso and not is_zero_approx(progress):
			var point := polygon_transform * surface.base_vertices[i]
			var influence := smoothstep(0.25, 0.48, uv.y)
			var wrinkle_center := Vector2(1015.0, 1170.0) if point.x < 1300.0 else Vector2(1585.0, 1170.0)
			var distance := (point - wrinkle_center) / Vector2(130.0, 65.0)
			influence *= 1.0 - 0.9 * exp(-distance.length_squared())
			if influence > 0.0:
				var displacement := Vector2.ZERO
				for bone_influence in surface.influences[i]:
					var bone: Bone2D = bone_influence[0]
					if bone.name in ["chest_R", "chest_L"]:
						var local := bone.get_skeleton_rest().affine_inverse() * point
						var pose := _character.global_transform.affine_inverse() * bone.global_transform
						local.x = point.x - 1300.0
						displacement += pose.basis_xform(local * CHEST_GROWTH * first_step) \
							* float(bone_influence[1]) * influence
				var skin := _skin_transform(surface, i, transforms) * surface.polygon.transform
				if absf(skin.determinant()) > 0.0001:
					vertices[i] += skin.affine_inverse().basis_xform(displacement)
	if not cached_belly_shape:
		if preview_part:
			if surface.landmark_offsets.is_empty():
				for uv in surface.uvs:
					surface.landmark_offsets.append(_landmark_offset(str(surface.polygon.name), uv / size))
			for i in range(vertices.size()):
				vertices[i] += surface.landmark_offsets[i] * first_step
			var name := str(surface.polygon.name)
			if _landmark_images_2.has(name):
				if surface.landmark_offsets_2.is_empty():
					for uv in surface.uvs:
						surface.landmark_offsets_2.append(_sample_offset(_landmark_images_2[name], uv / size))
				for i in range(vertices.size()):
					vertices[i] += surface.landmark_offsets_2[i] * second_step
		surface.art_vertices = vertices.duplicate()
		surface.shape_vertices = vertices.duplicate()
	if is_hips:
		var moves := junction_moves()
		for i in range(vertices.size()):
			var point := surface.polygon.transform * vertices[i]
			contact_offsets[i] = follow_junctions(point,
				contact_offsets[i] * (1.0 - waist_stiffness(point)), moves)
	if is_face_feature:
		_follow_head(surface, vertices)
	for i in range(vertices.size()):
		vertices[i] += contact_offsets[i]
	surface.polygon.polygon = vertices
	if surface.position_texture != null:
		_fill_position_image(surface, surface.art_vertices)
		surface.position_texture.update(surface.position_image)
	surface.changed = changing
	if preview_part:
		surface.art_state = progress
	if is_belly:
		surface.belly_state = progress
		surface.has_contact_mesh = surface.active and (not is_zero_approx(surface.amount) or has_flesh)


func _armpit_binding(part: String, point: Vector2) -> float:
	if part == "torso":
		var side := "R" if point.x < 1300.0 else "L"
		var center: Vector2 = ARMPIT_TORSO_CENTERS[side]
		var offset := (point - center) / ARMPIT_CONTACT_RADII
		return 1.0 - smoothstep(0.72, 1.05, offset.length())
	if part == "arm_right" or part == "arm_left":
		return 1.0 if point.y <= ARMPIT_SEAM_Y else 0.0
	return 0.0


# Tissue model for rubbing. Every belly vertex carries a displacement that the fingertip drags along
# the stroke (strongest under the finger, a weak wide pull elsewhere) and that springs back and
# wobbles once the finger stops. Moving a field like this bunches flesh up ahead of the finger and
# stretches it behind, instead of the symmetric pinch-and-ring a purely radial push gives.
func _update_flesh(surface: Surface, finger: Vector2, delta: float) -> void:
	var size := Vector2(surface.polygon.texture.get_size())
	var center := surface.center * size
	var radius := surface.radius
	var wide_radius := radius * 2.2
	var local_finger := surface.polygon.transform.basis_xform_inv(finger)
	var drive := surface.target > 0.0 and local_finger.length_squared() > 0.0001
	var grip := lerpf(0.35, 1.0, surface.drag_follow)
	var max_shear := radius * FLESH_MAX_SHEAR * lerpf(0.6, 1.4, surface.drag_follow)
	var stiffness := _spring_stiffness(surface)
	var damping := 2.0 * lerpf(1.0, 0.18, _jiggle(surface)) * _jiggle_damping_factor(surface) \
		* sqrt(stiffness)
	var total := minf(delta, 0.05)
	var steps := maxi(1, ceili(total * 120.0))
	var drive_reach := wide_radius * wide_radius * 16.0
	var step := total / float(steps)
	var energy := 0.0
	for i in range(surface.flesh.size()):
		var offset := surface.flesh[i]
		var speed := surface.flesh_velocity[i]
		var distance_squared := 0.0
		if drive:
			distance_squared = (surface.uvs[i] - center).length_squared()
		if offset == Vector2.ZERO and speed == Vector2.ZERO \
				and (not drive or distance_squared > drive_reach):
			continue # untouched flesh far from the finger stays at rest
		if drive:
			var core := exp(-0.5 * distance_squared / (radius * radius)) \
				* (1.0 - smoothstep(radius * 0.8, radius * 2.0, sqrt(distance_squared)))
			var wide := exp(-0.5 * distance_squared / (wide_radius * wide_radius))
			offset = (offset + local_finger * grip * (core + 0.3 * wide)).limit_length(max_shear)
		for n in range(steps):
			speed += (-offset * stiffness - speed * damping) * step
			offset += speed * step
		surface.flesh[i] = offset
		surface.flesh_velocity[i] = speed
		energy = maxf(energy, maxf(offset.length(), speed.length() * 0.05))
	surface.flesh_energy = energy


func _has_contact(body: Surface) -> bool:
	return body.active and (not is_zero_approx(body.amount) or body.flesh_energy > FLESH_REST_EPSILON)


# Flesh is pushed in under the finger and piles up in a ring around it. Squish and bulge use the
# part's own effect values, so a stiff part barely pinches at all.
func _flesh_squish(distance: Vector2, surface: Surface, slap: bool) -> Vector2:
	var length := distance.length()
	if length < 0.001:
		return Vector2.ZERO
	var rho := length / surface.radius
	var inward := rho * exp(-1.6 * rho * rho) * 2.0
	var ring := (rho - 1.5) / 0.45
	var outward := surface.bulge * 0.5 * exp(-ring * ring)
	var strength := 60.0 * surface.squish * surface.softness * surface.amount
	strength *= clampf(surface.radius / 110.0, 0.5, 1.2)
	if slap:
		strength *= 1.6
	var push := -distance / length * (inward - outward) * strength
	if slap:
		push += distance / length * _slap_ripple(rho, surface)
	return push


# A short ripple that travels outward from the impact point after the flesh is pulled in toward it.
# Jiggle makes it ring longer and harder; squish makes it deeper.
func _slap_ripple(rho: float, surface: Surface) -> float:
	var time := surface.slap_time
	var arrived := smoothstep(0.0, 0.5, time * 3.0 - rho)
	var wave := sin(TAU * (_slap_frequency(surface) * time - 0.45 * rho))
	var reach := exp(-0.5 * rho * rho / 3.24) * (1.0 - smoothstep(1.4, 2.2, rho))
	var strength := SLAP_RIPPLE_PX * surface.softness * surface.jiggle \
		* lerpf(0.5, 1.5, _jiggle(surface)) * lerpf(0.6, 1.4, surface.squish)
	strength *= clampf(surface.radius / 110.0, 0.5, 1.2)
	return wave * arrived * reach * exp(-_slap_damping(surface) * time) * strength * smoothstep(0.0, 0.3, rho)


# Drag direction scaled by how fast the cursor is moving, for the shader's directional dent.
func _drag_for_shader(surface: Surface) -> Vector2:
	var length := surface.drag.length()
	if length < 0.001:
		return Vector2.ZERO
	return surface.drag / length * clampf(length / 3.0, 0.0, 1.0)


func _follow_head(surface: Surface, vertices: PackedVector2Array) -> void:
	var head: Surface = _by_name["head"]
	var head_inverse := head.polygon.transform.affine_inverse()
	var feature_inverse := surface.polygon.transform.affine_inverse()
	for i in range(vertices.size()):
		var point := head_inverse * (surface.polygon.transform * vertices[i])
		var found := _locate(head, point)
		if found.is_empty():
			continue
		var triangle = found[0]
		var b: float = found[1]
		var c: float = found[2]
		var posed := head.polygon.polygon
		var deformed: Vector2 = posed[triangle[0]] * (1.0 - b - c) + posed[triangle[1]] * b + posed[triangle[2]] * c
		vertices[i] = feature_inverse * (head.polygon.transform * deformed)


func _leg_opening(x: float, left: bool) -> float:
	var center := 1000.0 if left else 1600.0
	return 1970.0 + 0.0022 * pow(x - center, 2.0)


func _skin_transform(surface: Surface, index: int, transforms: Dictionary) -> Transform2D:
	var result := Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	for influence in surface.influences[index]:
		var bone: Bone2D = influence[0]
		if not transforms.has(bone):
			var pose := _character.global_transform.affine_inverse() * bone.global_transform
			transforms[bone] = pose * bone.get_skeleton_rest().affine_inverse()
		var transform: Transform2D = transforms[bone]
		var weight: float = influence[1]
		result.x += transform.x * weight
		result.y += transform.y * weight
		result.origin += transform.origin * weight
	return result


func _hit_test(point: Vector2) -> Array:
	var hits: Array = []
	var transforms := {}
	for index in range(_surfaces.size() - 1, -1, -1):
		var surface := _surfaces[index]
		if not surface.polygon.visible:
			continue
		var uv := _surface_uv(surface, point, transforms)
		if uv.x < 0.0:
			continue
		if _surface_alpha(surface, uv) < 0.1:
			continue
		if surface.polygon.name in ["eyes", "mouth"]:
			var head: Surface = _by_name["head"]
			if head.polygon.visible:
				var head_uv := _surface_uv(head, point, transforms)
				if head_uv.x >= 0.0:
					hits.append({"surface": head, "uv": head_uv})
			break
		if surface.polygon.name == "hips" and _has_trait(surface, "follows_body") \
				and _params.body_weight > 0.0:
			var belly: Surface = _by_name["belly"]
			if belly.polygon.visible:
				var belly_uv := _surface_uv(belly, point, transforms)
				var column := clampi(roundi(belly_uv.x * (_belly_reveal.get_width() - 1)),
					0, _belly_reveal.get_width() - 1)
				var limits := _belly_reveal.get_pixel(column, 0)
				var reveal_edge := lerpf(limits.r, limits.g, _params.step_progress(0))
				reveal_edge = lerpf(reveal_edge, 1.0, smoothstep(0.98, 1.0, _params.step_progress(0)))
				if belly_uv.x >= 0.0 and belly_uv.y <= reveal_edge and _surface_alpha(belly, belly_uv) >= 0.1:
					hits.append({"surface": belly, "uv": belly_uv})
					break
		if hits.is_empty():
			hits.append({"surface": surface, "uv": uv})
		elif str(surface.polygon.name) in COUPLED.get(str(hits[0]["surface"].polygon.name), []):
			hits.append({"surface": surface, "uv": uv})
		if not hits.is_empty() and not COUPLED.has(str(hits[0]["surface"].polygon.name)):
			break
	return hits


func _surface_alpha(surface: Surface, uv: Vector2) -> float:
	var pixel := Vector2i(uv * Vector2(surface.image.get_size()))
	pixel.x = clampi(pixel.x, 0, surface.image.get_width() - 1)
	pixel.y = clampi(pixel.y, 0, surface.image.get_height() - 1)
	var alpha := surface.image.get_pixelv(pixel).a
	var name := str(surface.polygon.name)
	if _next_images.has(name):
		# Mirrors the shaders: blend the two drawings around the current stage position.
		var mapped := surface.polygon.position + uv * Vector2(surface.image.get_size()) \
			+ _landmark_offset(name, uv)
		var progress := _params.step_progress(0)
		var next_image: Image = _next_images[name]
		var point := mapped
		if _next_images_2.has(name) and _params.stage_position() > 1.0:
			progress = _params.step_progress(1)
			var from_point := mapped
			if progress < 0.2:
				from_point = _surface_art_position(surface, uv).lerp(mapped, smoothstep(0.0, 0.2, progress))
			alpha = _image_alpha(next_image, from_point)
			next_image = _next_images_2[name]
			point = mapped + _sample_offset(_landmark_images_2[name], uv)
		if progress > 0.8:
			point = point.lerp(_surface_art_position(surface, uv), smoothstep(0.8, 1.0, progress))
		alpha = lerpf(alpha, _image_alpha(next_image, point), progress)
	return alpha


func _image_alpha(image: Image, point: Vector2) -> float:
	var pixel := Vector2i(point)
	if pixel.x < 0 or pixel.y < 0 or pixel.x >= image.get_width() or pixel.y >= image.get_height():
		return 0.0
	return image.get_pixelv(pixel).a


func _surface_art_position(surface: Surface, uv: Vector2) -> Vector2:
	var point := uv * Vector2(surface.image.get_size())
	for triangle in surface.triangles:
		var a: Vector2 = surface.uvs[triangle[0]]
		var ab: Vector2 = surface.uvs[triangle[1]] - a
		var ac: Vector2 = surface.uvs[triangle[2]] - a
		var denominator := ab.cross(ac)
		if absf(denominator) < 0.0001:
			continue
		var relative := point - a
		var b := relative.cross(ac) / denominator
		var c := ab.cross(relative) / denominator
		if b >= -0.0001 and c >= -0.0001 and b + c <= 1.0001:
			var vertices := surface.art_vertices
			return surface.polygon.position + vertices[triangle[0]] * (1.0 - b - c) \
				+ vertices[triangle[1]] * b + vertices[triangle[2]] * c
	push_error("Cannot locate artwork coordinates for " + str(surface.polygon.name))
	return surface.polygon.position + point


func _landmark_offset(name: String, uv: Vector2) -> Vector2:
	return _sample_offset(_landmark_images[name], uv)


func _sample_offset(image: Image, uv: Vector2) -> Vector2:
	var size := image.get_size()
	var point := uv * Vector2(size) - Vector2(0.5, 0.5)
	var x0 := floori(point.x)
	var y0 := floori(point.y)
	var fraction := point - Vector2(x0, y0)
	var a := image.get_pixel(clampi(x0, 0, size.x - 1), clampi(y0, 0, size.y - 1))
	var b := image.get_pixel(clampi(x0 + 1, 0, size.x - 1), clampi(y0, 0, size.y - 1))
	var c := image.get_pixel(clampi(x0, 0, size.x - 1), clampi(y0 + 1, 0, size.y - 1))
	var d := image.get_pixel(clampi(x0 + 1, 0, size.x - 1), clampi(y0 + 1, 0, size.y - 1))
	var top := Vector2(a.r, a.g).lerp(Vector2(b.r, b.g), fraction.x)
	var bottom := Vector2(c.r, c.g).lerp(Vector2(d.r, d.g), fraction.x)
	return (top.lerp(bottom, fraction.y) * 255.0 - Vector2(128.0, 128.0)) * 0.8


func _surface_uv(surface: Surface, point: Vector2, transforms: Dictionary) -> Vector2:
	# Invert the currently skinned triangle to recover its original texture UV.
	var vertices := surface.polygon.polygon
	var now := Time.get_ticks_msec()
	if now - surface.posed_bounds_time < HIT_BOUNDS_MAX_AGE_MS \
			and not surface.posed_bounds.grow(HIT_BOUNDS_MARGIN).has_point(point):
		return Vector2(-1, -1) # far from where this part was a moment ago
	var posed := PackedVector2Array()
	posed.resize(vertices.size())
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for i in range(vertices.size()):
		var rest_point: Vector2 = surface.polygon.transform * vertices[i]
		var result := Vector2.ZERO
		for influence in surface.influences[i]:
			var bone: Bone2D = influence[0]
			if not transforms.has(bone):
				var pose := _character.global_transform.affine_inverse() * bone.global_transform
				transforms[bone] = pose * bone.get_skeleton_rest().affine_inverse()
			result += (transforms[bone] * rest_point) * float(influence[1])
		posed[i] = result
		low = Vector2(minf(low.x, result.x), minf(low.y, result.y))
		high = Vector2(maxf(high.x, result.x), maxf(high.y, result.y))
	surface.posed_bounds = Rect2(low, high - low)
	surface.posed_bounds_time = now
	if point.x < low.x or point.y < low.y or point.x > high.x or point.y > high.y:
		return Vector2(-1, -1)
	for triangle in surface.triangles:
		var a := posed[triangle[0]]
		var ab := posed[triangle[1]] - a
		var ac := posed[triangle[2]] - a
		var denominator := ab.cross(ac)
		if absf(denominator) < 0.0001:
			continue
		var relative := point - a
		var b := relative.cross(ac) / denominator
		var c := ab.cross(relative) / denominator
		if b >= -0.0001 and c >= -0.0001 and b + c <= 1.0001:
			var uv := surface.uvs[triangle[0]] * (1.0 - b - c) \
				+ surface.uvs[triangle[1]] * b + surface.uvs[triangle[2]] * c
			return uv / Vector2(surface.polygon.texture.get_size())
	return Vector2(-1, -1)
