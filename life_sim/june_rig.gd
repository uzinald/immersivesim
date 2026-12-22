extends RefCounted
## Animate in the skeleton's rest axes (+Z forward), independent of Skyrim bone rolls.

const SIZES := {"Head": 1.21, "Hand.L": 0.75, "Hand.R": 0.75}
# The export bends at 0.48 m. Warp only the body's legs, ankle to upper thigh.
const KNEE := 0.48
const KNEE_LIFT := 0.115
const ANKLE := 0.17
const THIGH := 0.95
# Centres and radii of the soft areas in front view, on the export.
const CHEST := Vector4(0.095, 1.37, 0.15, 0.17)
const BELLY := Vector4(0.0, 1.09, 0.23, 0.18)
const Outfit = preload("res://life_sim/june_outfit.gd")
const Skirt = preload("res://life_sim/june_skirt.gd")
const Shape = preload("res://life_sim/june_shape.gd")

var skeleton: Skeleton3D
var model_from_rig: Transform3D
var rest: Array[Transform3D] = []
var pivots := PackedVector3Array()
var changes: Dictionary[int, Transform3D] = {}
var eyes: int
var hip_helpers: PackedInt32Array
var chest_helpers: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]


func _init(actor: Node3D) -> void:
	skeleton = actor.find_children("*", "Skeleton3D", true, false)[0]
	# The imported armature has a half turn above the skeleton. Solve in June's
	# facing frame so the knee pole, toes and gaze all point toward model +Z.
	model_from_rig = actor.global_transform.affine_inverse() * skeleton.global_transform
	# The irises came in rigidly bound to the head. Give them a separate gaze pivot.
	var pupils := actor.find_child("JuneEyes", true, false) as MeshInstance3D
	eyes = skeleton.get_bone_count()
	skeleton.add_bone("JuneLook")
	skeleton.set_bone_parent(eyes, skeleton.find_bone("NPC Head"))
	pupils.skin = pupils.skin.duplicate()
	for i in pupils.skin.get_bind_count():
		if pupils.skin.get_bind_name(i) == &"NPC Head":
			pupils.skin.set_bind_name(i, &"JuneLook")
	for i in skeleton.get_bone_count():
		rest.append(model_from_rig * skeleton.get_bone_global_rest(i))
		pivots.append(rest[i].origin)
	# Bind transforms stay untouched; only the knee's centre of rotation moves.
	for side in ["L", "R"]:
		pivots[skeleton.find_bone("NPC Calf." + side)].y += KNEE_LIFT
	_prepare(actor.find_child("JuneBody", true, false), true, {})
	for part in Outfit.GARMENTS:
		var garment: Dictionary = Outfit.GARMENTS[part]
		# Imported garments need the same knee warp as the body.
		_prepare(actor.find_child(part, true, false),
			garment.has("file") and garment.get("legs", true), garment)
	# These Skyrim helper bones are independent roots in the exported GLB.
	for i in skeleton.get_parentless_bones():
		var name := skeleton.get_bone_name(i)
		if name.contains("Breast"):
			chest_helpers[name.right(1).to_int()-1].append(i)
		elif name != "NPC":
			hip_helpers.append(i)


func _prepare(body: MeshInstance3D, legs: bool, garment: Dictionary) -> void:
	var source := body.mesh as ArrayMesh
	assert(source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED)
	var warped := ArrayMesh.new()
	warped.blend_shape_mode = source.blend_shape_mode
	if garment.has("fitted"):
		for key in Skirt.KEYS:
			warped.add_blend_shape(key)
	else:
		for i in source.get_blend_shape_count():
			warped.add_blend_shape(source.get_blend_shape_name(i))
	var shapes := source.surface_get_blend_shape_arrays(0)
	var arrays := source.surface_get_arrays(0)
	if garment.has("fitted"):
		# The body is rebuilt first, so the skirt wraps the raised knees.
		var built := Skirt.build(body, body.get_parent().find_child("JuneBody", true, false))
		arrays = built[0]
		shapes.assign(built[1])
	var format: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if arrays[Mesh.ARRAY_BONES].size() == arrays[Mesh.ARRAY_VERTEX].size() * 8:
		format |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	if legs:
		for i in shapes.size():
			shapes[i] = _warp_legs(shapes[i])
		arrays = _warp_legs(arrays)
	# Shape sliders. The fitted skirt moves as weight rises, so it samples them
	# where it sits at each of its weights.
	var arm := Shape.arm_share(body, arrays)
	# Bind-space coordinates keep the fullness mask aligned across skin,
	# clothing and ink. Exclude arms even when they rest against the torso.
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# In the thin pose the underside of the chest clears the upper belly.
	# Limit fullness to the belly even when the surfaces touch at high weight.
	var thin: PackedVector3Array = shapes[0][Mesh.ARRAY_VERTEX] if legs else PackedVector3Array()
	var thin_index: int = 0 if garment.has("fitted") else body.find_blend_shape_by_name("Thin")
	var full_thin: PackedVector3Array = shapes[thin_index][Mesh.ARRAY_VERTEX] if thin_index >= 0 else PackedVector3Array()
	var rest := PackedFloat32Array()
	rest.resize(points.size() * 4)
	for i in points.size():
		var p := points[i]
		rest[4*i] = p.x
		rest[4*i+1] = p.y
		rest[4*i+2] = p.z
		rest[4*i+3] = 1.0 - clampf(arm[i], 0.0, 1.0)
		if not full_thin.is_empty():
			rest[4*i+3] *= 1.0 - smoothstep(1.22, 1.31, full_thin[i].y)
	arrays[Mesh.ARRAY_CUSTOM1] = rest
	format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var samples: Array = [["", arrays[Mesh.ARRAY_VERTEX]]]
	if garment.has("fitted"):
		samples.clear()
		for k in range(1, Skirt.KEYS.size() + 1):
			var at: Array = shapes[k] if k < Skirt.KEYS.size() else arrays
			samples.append(["@%d" % k, at[Mesh.ARRAY_VERTEX]])
	# In the thin pose the overhang clears the thighs, so its vertices
	# can be distinguished even where the heavy surfaces touch.
	for key: String in Shape.SLIDERS:
		if key == "upper_belly":
			var light: PackedVector3Array = shapes[thin_index][Mesh.ARRAY_VERTEX] if thin_index >= 0 else points
			for k in range(Skirt.KEYS.size() + 1):
				var at := PackedVector3Array()
				if garment.has("fitted"):
					at = shapes[k][Mesh.ARRAY_VERTEX] if k < Skirt.KEYS.size() else points
				else:
					at.resize(points.size())
					for i in points.size():
						at[i] = light[i].lerp(points[i], float(k) / Skirt.KEYS.size())
				warped.add_blend_shape(key + "@%d" % k)
				shapes.append(Shape.morph(key, arrays, at, arm, thin))
			continue
		for sample: Array in samples:
			warped.add_blend_shape(key + sample[0])
			shapes.append(Shape.morph(key, arrays, sample[1], arm, thin))
	arrays[Mesh.ARRAY_CUSTOM0] = _soft_masks(arrays[Mesh.ARRAY_VERTEX], garment)
	warped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, format)
	warped.surface_set_material(0, source.surface_get_material(0))
	var values: Array[float] = []
	for i in source.get_blend_shape_count():
		values.append(body.get_blend_shape_value(i))
	body.mesh = warped
	for i in values.size():
		body.set_blend_shape_value(i, values[i])


## XYZ: left chest, right chest, belly. W: how freely a garment swings.
func _soft_masks(points: PackedVector3Array, garment: Dictionary) -> PackedFloat32Array:
	var masks := PackedFloat32Array()
	masks.resize(points.size() * 4)
	for i in points.size():
		var p := points[i]
		# Only the front moves; arms and back sit behind it.
		var torso := 1.0 - smoothstep(0.19, 0.24, absf(p.x))
		var front := smoothstep(-0.04, 0.06, p.z) * torso
		var areas := [_area(p, CHEST, -1.0), _area(p, CHEST, 1.0), _area(p, BELLY, 1.0)]
		var total := maxf(areas[0] + areas[1] + areas[2], 1.0)
		for k in 3:
			masks[i*4 + k] = areas[k] / total * front
		if not garment.is_empty():
			masks[i*4 + 3] = (1.0 - smoothstep(garment.bottom, garment.top, p.y)) * torso
	return masks


func _area(p: Vector3, area: Vector4, side: float) -> float:
	var reach := Vector2((p.x - side*area.x) / area.z, (p.y - area.y) / area.w).length()
	# A wide core so the whole mass, underside included, moves together.
	return 1.0 - smoothstep(0.55, 1.15, reach)


func _warp_legs(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	for i in points.size():
		var y := points[i].y
		if y <= ANKLE or y >= THIGH:
			continue
		var from := ANKLE if y < KNEE else THIGH
		var t := (y - from) / (KNEE - from)
		points[i].y += KNEE_LIFT * t*t*(3.0 - 2.0*t)
		var stretch := 1.0 + KNEE_LIFT * 6.0*t*(1.0 - t) / (KNEE - from)
		normals[i] = Vector3(normals[i].x, normals[i].y / stretch, normals[i].z).normalized()
		var tangent := Vector3(tangents[i*4], tangents[i*4+1] * stretch, tangents[i*4+2]).normalized()
		for axis in 3:
			tangents[i*4 + axis] = tangent[axis]
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	return arrays


func joint(name: String) -> Vector3:
	return pivots[skeleton.find_bone("NPC " + name)]


# Store the change from bind space, including translation. Helpers and twist bones
# between driven joints inherit their parent's change automatically.
func turn(name: String, parent: Transform3D, rotation: Basis) -> Transform3D:
	var index := skeleton.find_bone("NPC " + name)
	var pivot := pivots[index]
	# Resized bones carry their children (fingers, eyes) and blended seam weights.
	var sized := rotation * float(SIZES.get(name, 1.0))
	changes[index] = parent * Transform3D(sized, pivot - sized * pivot)
	return changes[index]


func apply() -> void:
	# Skip unanimated branches. Resting helpers inherit the nearest driven joint.
	for i in changes:
		var parent := skeleton.get_bone_parent(i)
		var local := changes[i] * rest[i]
		if parent >= 0:
			var driver := parent
			while driver >= 0 and not changes.has(driver):
				driver = skeleton.get_bone_parent(driver)
			if driver >= 0:
				local = changes[driver].affine_inverse() * local
			local = rest[parent].affine_inverse() * local
		else:
			local = model_from_rig.affine_inverse() * local
		skeleton.set_bone_pose(i, local)


# Solve a two-link limb in its parent's space. Keeping the original segment
# lengths lets the sleeve and cuff follow the same elbow without stretching.
func bend(names: Array, parent: Transform3D, target: Vector3, pole: Vector3, end: Basis) -> Transform3D:
	var a := joint(names[0])
	var b := joint(names[1])
	var c := joint(names[2])
	var upper := a.distance_to(b)
	var lower := b.distance_to(c)
	var axis := (target - a).normalized()
	var reach := clampf(a.distance_to(target), absf(upper-lower)+0.001, upper+lower-0.0001)
	var along := (upper*upper - lower*lower + reach*reach) / (2.0*reach)
	var hinge := a + axis*along + pole.slide(axis).normalized()*sqrt(maxf(0, upper*upper-along*along))
	var first := Basis(Quaternion((b-a).normalized(), (hinge-a).normalized()))
	var second := Basis(Quaternion(first*(c-b).normalized(), (a+axis*reach-hinge).normalized()))
	var mid := turn(names[0], parent, first)
	var tip := turn(names[1], mid, first.inverse()*second*first)
	return turn(names[2], tip, tip.basis.inverse()*parent.basis*end)
