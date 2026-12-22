extends SceneTree
## Checks an imported garment and renders it on June. Needs a window.
## <godot> --path . --script res://tools/preview_june_clothing.gd -- JuneHoodie out.png
## Rows: 0% and 50% weight, then 100% and jump / walk. Each is front then side.

const Outfit = preload("res://life_sim/june_outfit.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not Outfit.GARMENTS.has(args[0]):
		_fail("usage: -- <id in june_outfit.gd> <output.png>")
		return
	var id := args[0]
	var item: Dictionary = Outfit.GARMENTS[id]
	for key in ["label", "category", "slot", "top", "bottom", "frequency", "travel"]:
		if not item.has(key):
			_fail(id + " is missing '" + key + "' in june_outfit.gd")
			return
	var house: Node = load("res://scenes/house.tscn").instantiate()
	root.add_child(house)
	for i in 5:
		await process_frame
	var june = house.room_june
	var mesh: MeshInstance3D = june.find_child(id, true, false)
	if not mesh or mesh.find_blend_shape_by_name("Thin") < 0 and not item.has("fitted"):
		_fail(id + " did not load, or has no 'Thin' shape")
		return
	var skeleton: Skeleton3D = mesh.get_node(mesh.skeleton)
	for i in mesh.skin.get_bind_count():
		var bone := mesh.skin.get_bind_name(i)
		if not bone.is_empty() and skeleton.find_bone(bone) < 0:
			_fail("June has no bone " + bone)
			return
	for other: String in Outfit.GARMENTS:
		if Outfit.GARMENTS[other].slot == item.slot:
			june.find_child(other, true, false).visible = other == id
	mesh.visible = true
	house.get_node("Furniture/CoffeeTable").hide()
	house.study.hide()
	house.overlay.hide()
	var camera := Camera3D.new()
	camera.fov = 52
	house.add_child(camera)
	camera.current = true
	var sheet := Image.create(1600, 1200, false, Image.FORMAT_RGB8)
	# weight, yaw, motion (0 idle, 1 jump, 3 walk)
	var views := [[0.0, 0.0, 0], [0.0, 1.3, 0], [0.5, 0.0, 0], [0.5, 1.3, 0],
		[1.0, 0.0, 0], [1.0, 1.3, 0], [1.0, 0.6, 1], [0.0, 0.6, 3]]
	for shot in views.size():
		var view: Array = views[shot]
		june.weight = view[0]
		june.motion.play(view[2])
		await create_timer(1.2).timeout
		var aim: Vector3 = june.global_position + Vector3.UP * 0.85
		camera.position = aim + june.global_basis.orthonormalized() \
			* Vector3(sin(view[1]), 0.12, cos(view[1])) * 1.85
		camera.look_at(aim)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		var width := image.get_height() * 2 / 3
		var crop := image.get_region(
			Rect2i((image.get_width() - width) / 2, 0, width, image.get_height()))
		crop.resize(400, 600)
		sheet.blit_rect(crop, Rect2i(0, 0, 400, 600), Vector2i(400 * (shot % 4), 600 * (shot / 4)))
	sheet.save_png(args[1])
	print("OK ", id, " -> ", args[1])
	quit()


func _fail(message: String) -> void:
	printerr(message)
	quit(1)
