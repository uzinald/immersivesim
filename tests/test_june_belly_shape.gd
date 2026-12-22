extends SceneTree

const Shape = preload("res://life_sim/june_shape.gd")

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _upper_value(mesh: MeshInstance3D) -> float:
	var total := 0.0
	for k in range(5):
		var index := mesh.find_blend_shape_by_name("upper_belly@%d" % k)
		if index >= 0:
			total += mesh.get_blend_shape_value(index)
	return total


func _run() -> void:
	var june := (load("res://scenes/june.tscn") as PackedScene).instantiate()
	root.add_child(june)
	var body := june.find_child("JuneBody", true, false) as MeshInstance3D
	var mesh := body.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var thin: PackedVector3Array = mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
	var mask: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
	var upper_masked := false
	var chest_excluded := false
	for i in points.size():
		if absf(points[i].x) > 0.05 or points[i].z < 0.1:
			continue
		if thin[i].y > 1.26 and thin[i].y < 1.28 and mask[4*i+3] > 0.1:
			upper_masked = true
		if thin[i].y > 1.32 and mask[4*i+3] == 0.0:
			chest_excluded = true
	_check(upper_masked and chest_excluded, "Fullness must reach the upper torso but exclude the chest.")

	var arm := Shape.arm_share(body, arrays)
	var most_changed := -1
	var largest_difference := 0.0
	for i in points.size():
		if arm[i] > 0.05:
			continue
		var difference := absf(Shape.offset("upper_belly", points[i]).y - Shape.offset("upper_belly", thin[i]).y)
		if difference > largest_difference:
			largest_difference = difference
			most_changed = i
	var shapes := mesh.surface_get_blend_shape_arrays(0)
	if most_changed >= 0:
		for k in [0, 4]:
			var shape_points: PackedVector3Array = shapes[body.find_blend_shape_by_name("upper_belly@%d" % k)][Mesh.ARRAY_VERTEX]
			var sample: Vector3 = thin[most_changed] if k == 0 else points[most_changed]
			var expected := Shape.offset("upper_belly", sample) * (1.0 - arm[most_changed])
			_check((shape_points[most_changed] - points[most_changed]).distance_to(expected) < 0.0001,
				"Upper belly must sample each weight's own surface.")
	_check(largest_difference > 0.02, "The upper-belly test must cover different weight profiles.")

	var upper := Vector3(0, 1.18, 0.20)
	_check(Shape.offset("upper_belly", upper).y * Shape.upper_amount(0.5) > 0.07,
		"Upper belly at 50% must lift the existing upper curve.")
	_check(Shape.offset("upper_belly", Vector3(0, 1.30, 0.20)).length() < 0.002,
		"Upper belly must leave the chest nearly stationary.")
	var last_y := 0.0
	for step in range(201):
		var point := Vector3(0, 1.15 + step * 0.001, 0.20)
		var moved := point + Shape.offset("upper_belly", point)
		_check(moved.y > last_y and is_zero_approx(moved.z - point.z),
			"Upper belly must preserve the order of the curve without a forward spike.")
		last_y = moved.y
	june.shape.values.upper_belly = 100.0
	for weight in [0.0, 0.25, 0.5, 0.75, 1.0]:
		june.weight = weight
		_check(is_equal_approx(_upper_value(body), weight),
			"Upper belly must blend continuously with weight.")

	june.weight = 1.0
	june.shape.values.upper_belly = 50.0
	june.apply_shape()
	var body_slider := _upper_value(body)
	june.shape.values.upper_belly = 0.0
	june.fullness.amount = 1.0
	june.fullness.live.upper_reach = 50.0
	june.apply_fullness()
	_check(is_equal_approx(_upper_value(body), body_slider),
		"Fullness upper reach must use the same morph as upper belly.")
	var sweater := june.find_child("JuneSweater", true, false) as MeshInstance3D
	_check(is_equal_approx(_upper_value(sweater), body_slider),
		"Fullness upper reach must move fitted clothing with the body.")
	var sweater_mesh := sweater.mesh as ArrayMesh
	var sweater_arrays := sweater_mesh.surface_get_arrays(0)
	var sweater_thin: PackedVector3Array = sweater_mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
	var sweater_mask: PackedFloat32Array = sweater_arrays[Mesh.ARRAY_CUSTOM1]
	var sweater_arm := Shape.arm_share(sweater, sweater_arrays)
	var sweater_chest_excluded := false
	for i in sweater_thin.size():
		if sweater_thin[i].y > 1.32 and sweater_arm[i] < 0.2 and sweater_thin[i].z > 0.1 \
				and sweater_mask[4*i+3] == 0.0:
			sweater_chest_excluded = true
			break
	_check(sweater_chest_excluded, "Fullness must not move the sweater's chest.")
	june.weight = 0.0
	june.fullness.live.upper_reach = 50.0
	june.apply_fullness()
	var skirt := june.find_child("JuneSkirt", true, false) as MeshInstance3D
	_check(is_equal_approx(skirt.get_blend_shape_value(skirt.find_blend_shape_by_name("upper_belly@0")), body_slider),
		"Fullness upper reach must move the fitted skirt at zero weight.")
	june.fullness.amount = 0.0
	june.apply_fullness()
	_check(is_zero_approx(_upper_value(body)), "Zero fullness must not apply upper reach.")

	var belly = june.motion.soft_belly
	belly.fill = {"depth": 10.0, "center": 116.0,
		"height": 20.0, "width": 28.0, "roundness": 100.0, "spread": 0.0}
	belly.fill_amount = 1.0
	var point := Vector3(0, 1.20, 0.20)
	_check(belly._filled(point, point, 0.0) == point, "Fullness must not move excluded vertices.")
	var raised := Vector3(0, 1.26, 0.20)
	belly.fill.center = 115.0
	var low: Vector3 = belly._filled(raised, raised, 1.0)
	belly.fill.center = 122.0
	var high: Vector3 = belly._filled(raised, raised, 1.0)
	_check(high.z - raised.z > 0.05 and high.z > low.z + 0.03,
		"Centre height must move fullness into the raised upper belly.")
	_check(belly._filled(raised, raised, 0.0) == raised, "Fullness must leave masked chest vertices still.")
	belly.fill_amount = 0.0
	_check(belly._filled(point, point, 1.0) == point, "Zero fullness must not move the belly.")
	june.queue_free()

	var house := (load("res://scenes/house.tscn") as PackedScene).instantiate()
	root.add_child(house)
	house.room_june.weight = 1.0
	house.room_june.shape.values.upper_belly = 0.0
	house.room_june.apply_shape()
	var preview := house.study.find_child("Fullness", true, false) as HSlider
	var reach_slider: HSlider = house.fullness_sliders.upper_reach
	reach_slider.value = 0.0
	preview.value = 100.0
	reach_slider.value = 50.0
	var house_body := house.room_june.find_child("JuneBody", true, false) as MeshInstance3D
	_check(is_equal_approx(_upper_value(house_body), body_slider),
		"The fullness controls must update the shared upper-belly morph.")
	preview.value = 0.0
	_check(is_zero_approx(_upper_value(house_body)),
		"Turning fullness off must release its upper-belly morph.")
	house.queue_free()
	print("June upper-belly shape: ", "FAILED" if failed else "OK")
	quit(1 if failed else 0)
