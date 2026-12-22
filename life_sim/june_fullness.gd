extends RefCounted
## Independent of weight. Each endpoint describes the bulge at full capacity.
const PATH := "res://life_sim/june_fullness.json"
# Label, minimum, maximum, at 0% and 100% weight. Lengths in model cm.
const CONTROLS := {
	"depth": ["Depth", 0, 22, 7, 10],
	"width": ["Width", 8, 38, 21, 26],
	"height": ["Height", 6, 26, 20, 24],
	"upper_reach": ["Upper reach", 0, 100, 45, 75],
	"center": ["Centre height", 105, 122, 112, 113],
	"spread": ["Side growth", 0, 100, 24, 35],
	"roundness": ["Roundness", 0, 100, 73, 81],
	"normal": ["Normal strength", 0, 180, 120, 125],
	"hue": ["Tint hue", 0, 360, 351, 349],
	"saturation": ["Tint saturation", 0, 100, 60, 68],
	"tint_area": ["Tint area", 10, 180, 100, 100],
	"flush": ["Tint intensity", 0, 100, 39, 48],
}

var amount := 0.0
var endpoints := {"min": {}, "max": {}}
var live := {}
var weight := -1.0


func _init() -> void:
	var saved = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else {}
	for end: String in endpoints:
		var source = saved.get(end, {}) if saved is Dictionary else {}
		for key: String in CONTROLS:
			var spec: Array = CONTROLS[key]
			var value = source.get(key) if source is Dictionary else null
			endpoints[end][key] = clampf(value, spec[1], spec[2]) if value is float or value is int \
				else spec[3 if end == "min" else 4]
	blend(0.0)


func blend(at: float) -> void:
	if weight == at:
		return
	weight = at
	for key: String in CONTROLS:
		if key == "hue":
			var angle := lerp_angle(deg_to_rad(endpoints.min[key]),deg_to_rad(endpoints.max[key]),at)
			live[key] = fposmod(rad_to_deg(angle),360.0)
		else:
			live[key] = lerpf(endpoints.min[key], endpoints.max[key], at)


func save(end: String) -> Error:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var updated := endpoints.duplicate()
	updated[end] = live.duplicate()
	file.store_string(JSON.stringify(updated, "\t") + "\n")
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return error
	endpoints = updated
	return OK


func apply(materials: Array[ShaderMaterial]) -> void:
	var region := Vector4(live.width, live.height, live.center, live.roundness) / 100.0
	var effect := Vector3(live.depth * 0.01, live.spread * 0.01, live.flush * 0.01) * amount
	var tint := Color.from_hsv(live.hue / 360.0, live.saturation / 100.0, 1.0)
	for material in materials:
		material.set_shader_parameter("full_tint", tint)
		material.set_shader_parameter("full_tint_scale", live.tint_area * 0.01)
		material.set_shader_parameter("full_normal", live.normal / 100.0)
		material.set_shader_parameter("full_region", region)
		material.set_shader_parameter("full_effect", effect)
