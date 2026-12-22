extends Node3D
## The actor faces local +Z. Only the artwork turns toward the camera.
signal drawing_changed(index: int)

const VIEWS := [
	preload("res://art/june_turn/june_000.png"),
	preload("res://art/june_turn/june_015.png"),
	preload("res://art/june_turn/june_030.png"),
	preload("res://art/june_turn/june_045.png"),
	preload("res://art/june_turn/june_060.png"),
	preload("res://art/june_turn/june_075.png"),
	preload("res://art/june_turn/june_090.png"),
	preload("res://art/june_turn/june_105.png"),
	preload("res://art/june_turn/june_120.png"),
	preload("res://art/june_turn/june_135.png"),
	preload("res://art/june_turn/june_150.png"),
	preload("res://art/june_turn/june_165.png"),
	preload("res://art/june_turn/june_180.png"),
	preload("res://art/june_turn/june_195.png"),
	preload("res://art/june_turn/june_210.png"),
	preload("res://art/june_turn/june_225.png"),
	preload("res://art/june_turn/june_240.png"),
	preload("res://art/june_turn/june_255.png"),
	preload("res://art/june_turn/june_270.png"),
	preload("res://art/june_turn/june_285.png"),
	preload("res://art/june_turn/june_300.png"),
	preload("res://art/june_turn/june_315.png"),
	preload("res://art/june_turn/june_330.png"),
	preload("res://art/june_turn/june_345.png"),
]
const STEP := TAU / 24.0
const MARGIN := PI / 180.0
# Sole rows measured at half opacity in the 4x drawings.
const FLOOR_PIXELS := [
	3368, 3397, 3403, 3405, 3407, 3401, 3380, 3357,
	3357, 3352, 3337, 3319, 3317, 3338, 3347, 3348,
	3365, 3377, 3391, 3401, 3400, 3400, 3398, 3384,
]
# First row with 210 opaque pixels across the crown, excluding the loose curl.
const CROWN_PIXELS := [
	106, 110, 112, 115, 114, 119, 120, 124,
	120, 117, 113, 112, 113, 116, 119, 120,
	126, 127, 124, 117, 115, 112, 110, 108,
]
const CROWN_HEIGHT := 1.75

var view_index := -1
var cutout := Sprite3D.new()
var view_stride := 1


func toggle_views() -> void:
	view_stride = 2 if view_stride == 1 else 1
	# A 15-degree drawing from the old mode may be outside the new subset.
	view_index = -1
	_face_camera()


func _ready() -> void:
	cutout.name = "Standing"
	cutout.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cutout.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	cutout.shaded = false
	cutout.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cutout)
	_face_camera()


func _process(_delta: float) -> void:
	_face_camera()


func _face_camera() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var offset := to_local(camera.global_position)
	if offset.x * offset.x + offset.z * offset.z < 0.0001:
		return
	var yaw := atan2(offset.x, offset.z)
	cutout.rotation.y = yaw
	# Hold the current drawing across tiny reversals at a sector boundary,
	# including the seam between the last view and the original front.
	var sector := STEP * view_stride
	if view_index >= 0 and absf(angle_difference(view_index * STEP, yaw)) <= sector * 0.5 + MARGIN:
		return
	view_index = posmod(roundi(yaw / sector) * view_stride, VIEWS.size())
	cutout.texture = VIEWS[view_index]
	var sole: int = FLOOR_PIXELS[view_index]
	cutout.pixel_size = CROWN_HEIGHT / (sole - CROWN_PIXELS[view_index])
	cutout.position.y = (sole - cutout.texture.get_height() * 0.5) * cutout.pixel_size
	drawing_changed.emit(view_index)
