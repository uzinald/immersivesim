extends RefCounted
## Soft-body springs for June's chest and belly, in world metres.
## Settings are saved at 0% and 100% weight and blended in between.

const PATH := "res://life_sim/june_physics.json"
const REGIONS := ["chest", "belly"]
const KEYS := ["amplitude", "elasticity", "damping", "softness"]

var presets := {
	"min": {
		"chest": {"amplitude": 90.0, "elasticity": 55.0, "damping": 30.0, "softness": 35.0},
		"belly": {"amplitude": 60.0, "elasticity": 65.0, "damping": 40.0, "softness": 25.0},
	},
	"max": {
		"chest": {"amplitude": 120.0, "elasticity": 40.0, "damping": 22.0, "softness": 60.0},
		"belly": {"amplitude": 130.0, "elasticity": 35.0, "damping": 22.0, "softness": 70.0},
	},
}
var live := {"chest": {}, "belly": {}}
var weight := -1.0
# Left chest, right chest, belly.
var centers := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var offsets := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var squash := PackedFloat32Array([0.0, 0.0, 0.0])
var _points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _speeds: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _started := false


func _init() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var saved = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if saved is Dictionary:
		for end in presets:
			for region in REGIONS:
				presets[end][region].merge(saved.get(end, {}).get(region, {}), true)


# Unsaved slider changes are replaced whenever the weight changes.
func blend(amount: float) -> void:
	if amount == weight:
		return
	weight = amount
	for region in REGIONS:
		for key in KEYS:
			live[region][key] = lerpf(presets["min"][region][key], presets["max"][region][key], amount)


func save(end: String) -> Error:
	presets[end] = live.duplicate(true)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if not file:
		push_error("Could not save June's physics: " + error_string(FileAccess.get_open_error()))
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(presets, "\t") + "\n")
	return OK


func step(anchors: PackedVector3Array, delta: float) -> void:
	var steps := ceili(delta * 240.0)
	var tick := delta / steps
	for i in 3:
		var set_to: Dictionary = live["belly" if i == 2 else "chest"]
		if not _started or anchors[i].distance_to(centers[i]) > 0.5:
			_points[i] = anchors[i]
			_speeds[i] = Vector3.ZERO
			centers[i] = anchors[i]
		var omega := lerpf(10.0, 32.0, set_to["elasticity"] / 100.0)
		var drag: float = 2.0 * omega * lerpf(0.06, 0.9, set_to["damping"] / 100.0)
		var velocity := (anchors[i] - centers[i]) / delta
		for n in steps:
			var anchor := centers[i].lerp(anchors[i], float(n + 1) / steps)
			_speeds[i] += ((anchor - _points[i]) * omega * omega + (velocity - _speeds[i]) * drag) * tick
			_points[i] += _speeds[i] * tick
		centers[i] = anchors[i]
		var travel: Vector3 = (_points[i] - anchors[i]) * set_to["amplitude"] / 100.0 * 1.4
		offsets[i] = travel.limit_length(0.075)
		# Sagging stretches and narrows, rising compresses and widens, so the
		# underside travels with the mass and volume is kept.
		squash[i] = clampf(-offsets[i].y * set_to["softness"] / 100.0 * 3.0, -0.12, 0.12)
	_started = true
