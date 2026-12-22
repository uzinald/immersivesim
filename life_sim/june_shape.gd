extends RefCounted
## Body shape sliders. Values are percentages reached at 100% weight and scale
## from zero at 0%. One displacement formula, baked as blend shapes, moves the
## body and every garment alike.

const PATH := "res://life_sim/june_shape.json"
const SLIDERS := {"belly_width": "Belly width", "belly_depth": "Belly depth",
	"upper_belly": "Upper belly",
	"torso_width": "Torso width", "hip_width": "Hip width", "love_handles": "Love handles",
	"thigh_volume": "Thigh volume", "calf_volume": "Calf volume"}
const AXIS_Z := -0.08

var values := {}


func _init() -> void:
	for key in SLIDERS:
		values[key] = 0.0
	if FileAccess.file_exists(PATH):
		var saved = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if saved is Dictionary:
			values.merge(saved, true)


func save() -> Error:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if not file:
		push_error("Could not save June's shape: " + error_string(FileAccess.get_open_error()))
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(values, "\t") + "\n")
	return OK


static func upper_amount(value: float) -> float:
	return 1.0 - pow(1.0 - clampf(value, 0.0, 1.0), 3.0)


## How far a slider at 100% moves a point of the export (metres, +Z front).
static func offset(key: String, p: Vector3) -> Vector3:
	var z := p.z - AXIS_Z
	match key:
		"belly_width":
			return Vector3(p.x * 0.35 * _band(p.y, 1.05, 0.2) * smoothstep(-0.1, 0.05, p.z), 0, 0)
		"belly_depth":
			var middle := 1.0 - smoothstep(0.1, 0.27, absf(p.x))
			# Start the upper arc at the ribs, keeping the lower overhang in place.
			var depth := smoothstep(0.86, 1.02, p.y) * (1.0 - smoothstep(1.10, 1.24, p.y))
			return Vector3(0, 0, maxf(z, 0.0) * 0.35 * depth * middle)
		"upper_belly":
			# Stretch the existing belly curve upward, anchored below the chest.
			var front := smoothstep(-0.06, 0.08, p.z) * (1.0 - smoothstep(0.15, 0.32, absf(p.x)))
			var torso := smoothstep(0.98, 1.18, p.y) * (1.0 - smoothstep(1.18, 1.31, p.y))
			return Vector3(0, 0.085 * torso * front, 0)
		"torso_width":
			return Vector3(p.x * 0.25 * _band(p.y, 1.25, 0.24), 0, 0)
		"hip_width":
			return Vector3(p.x * 0.3 * _band(p.y, 0.95, 0.23), 0, 0)
		"thigh_volume":
			# Keep the existing width and back. The front continues up to the
			# belly instead of tapering back in at the top of the thigh.
			var thigh := smoothstep(0.49, 0.707, p.y) * (1.0 - smoothstep(0.707, 0.86, p.y))
			var leg := _leg_offset(p, 0.048 * thigh)
			var depth := 0.055 * smoothstep(0.515, 0.9, p.y) + 0.045 * smoothstep(0.755, 0.95, p.y)
			var front := smoothstep(-0.035, 0.077, p.z)
			var join := front * (1.0 - smoothstep(0.924, 1.0, p.y))
			leg.y = 0.019 * smoothstep(0.8, 0.925, p.y) * join
			leg.z = minf(leg.z, 0.0) * 0.72 + depth * join
			return leg
		"calf_volume":
			var calf := smoothstep(0.17, 0.395, p.y) * (1.0 - smoothstep(0.46, 0.69, p.y))
			return _leg_offset(p, 0.029 * calf)
		"love_handles":
			# A bulge above each hip, towards the back of the side.
			var turn := (atan2(absf(p.x), z) - 1.8) / 0.6
			var reach := 0.07 * exp(-turn * turn) * _band(p.y, 1.08, 0.13) \
				* smoothstep(0.03, 0.1, absf(p.x))
			return Vector3(p.x, 0, z).normalized() * reach
	return Vector3.ZERO


# Follow each leg's centre in the heavy mesh after the knee lift. Fade the
# inner displacement at the midline so the thighs cannot cross there.
static func _leg_offset(p: Vector3, reach: float) -> Vector3:
	if reach <= 0.0:
		return Vector3.ZERO
	var knee := smoothstep(0.47, 0.71, p.y)
	var axis_x := 0.158 - 0.033 * knee + 0.015 * (1.0 - smoothstep(0.17, 0.36, p.y))
	var axis_z := -0.074 + 0.050 * knee
	var radial := Vector3(p.x - signf(p.x) * axis_x, 0.0, p.z - axis_z).normalized()
	radial.x *= smoothstep(0.0, 0.088, absf(p.x))
	return radial * reach


static func _band(y: float, centre: float, radius: float) -> float:
	return 1.0 - smoothstep(0.2, 1.0, absf(y - centre) / radius)


## Share of each vertex that follows an arm bone; the sliders leave that part alone.
static func arm_share(mesh: MeshInstance3D, arrays: Array) -> PackedFloat32Array:
	var skeleton: Skeleton3D = mesh.get_node(mesh.skeleton)
	var limb := []
	for i in mesh.skin.get_bind_count():
		var name := String(mesh.skin.get_bind_name(i))
		if name.is_empty():
			name = skeleton.get_bone_name(mesh.skin.get_bind_bone(i))
		name = name.to_lower()
		limb.append(name.contains("arm") or name.contains("hand") or name.contains("finger")
			or name.contains("thumb") or name.contains("wrist") or name.contains("elbow"))
	var found := PackedFloat32Array()
	found.resize(arrays[Mesh.ARRAY_VERTEX].size())
	var count: int = arrays[Mesh.ARRAY_BONES].size() / found.size()
	for n in found.size():
		for k in count:
			if limb[arrays[Mesh.ARRAY_BONES][n*count + k]]:
				found[n] += arrays[Mesh.ARRAY_WEIGHTS][n*count + k]
	return found


## Blend shape arrays: base plus the slider's offset, sampled where `at` has the vertex.
static func morph(key: String, base: Array, at: PackedVector3Array,
		arm: PackedFloat32Array, thin: PackedVector3Array) -> Array:
	var points: PackedVector3Array = base[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = base[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = base[Mesh.ARRAY_TANGENT]
	for i in points.size():
		var share := clampf(1.0 - arm[i], 0.0, 1.0)
		if key == "thigh_volume":
			# The fitted skirt bridges the fold. Fade toward the front of the
			# overhang there, and use the unfolded pose for the skin.
			if thin.is_empty():
				share *= 1.0 - smoothstep(0.103, 0.223, at[i].z)
			else:
				share *= 1.0 - smoothstep(0.945, 1.018, thin[i].y)
		var delta := offset(key, at[i]) * share
		points[i] += delta
		if (key != "thigh_volume" and key != "upper_belly") or delta == Vector3.ZERO:
			continue
		# Both the cel and ink passes use these normals. Sample the deformed
		# tangent plane once when baking the morph, including the fitted skirt.
		var t := Vector3(tangents[4*i], tangents[4*i+1], tangents[4*i+2])
		var b := normals[i].cross(t)
		const STEP := 0.001
		var along := t + (offset(key, at[i] + t * STEP) * share - delta) / STEP
		var across := b + (offset(key, at[i] + b * STEP) * share - delta) / STEP
		normals[i] = along.cross(across).normalized()
		along = along.normalized()
		for axis in 3:
			tangents[4*i + axis] = along[axis]
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = points
	shape[Mesh.ARRAY_NORMAL] = normals
	shape[Mesh.ARRAY_TANGENT] = tangents
	return shape
