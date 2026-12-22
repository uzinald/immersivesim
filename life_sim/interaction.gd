extends Node
const Sfx = preload("res://life_sim/sfx.gd")

const USE := 4
const REACH := 1.55
const HIGHLIGHT := 20
var mask := SubViewport.new()
var camera := Camera3D.new()
var outline := TextureRect.new()
var prompt := Label.new()
var target: Node3D
var requested := false
var feedback := ""
var feedback_until := 0


static func bind(model: Node3D, center: Vector3, size: Vector3, title: String,
		verbs: Array, action: Callable) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = USE
	var hit := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = size
	hit.shape = bounds
	body.position = center
	body.add_child(hit)
	model.add_child(body)
	model.set_meta("title",title)
	model.set_meta("verbs",verbs)
	model.set_meta("action",action)
	model.set_meta("active",false)


func setup(overlay: CanvasLayer) -> void:
	# Share the world and draw only the selected meshes into a transparent mask.
	mask.transparent_bg = true
	mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mask)
	camera.cull_mask = 1 << (HIGHLIGHT-1)
	mask.add_child(camera)
	outline.texture = mask.get_texture()
	outline.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://life_sim/focus.gdshader")
	outline.material = shader
	overlay.add_child(outline)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outline.hide()
	var dot := Label.new()
	dot.text = "•"
	dot.add_theme_color_override("font_outline_color",Color("#513433"))
	dot.add_theme_constant_override("outline_size",3)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#38252cdd")
	panel.set_corner_radius_all(12)
	panel.set_content_margin_all(12)
	prompt.add_theme_stylebox_override("normal",panel)
	overlay.add_child(prompt)
	prompt.hide()


func clear_focus() -> void:
	_highlight(target,false)
	target = null
	prompt.hide()
	outline.hide()
	mask.render_target_update_mode = SubViewport.UPDATE_DISABLED


func update(eye: Camera3D) -> void:
	var ray := PhysicsRayQueryParameters3D.create(eye.global_position,
			eye.global_position - eye.global_basis.z * REACH, USE | 1 | 2)
	ray.exclude = [eye.get_parent().get_rid()]
	ray.hit_from_inside = true
	var result := eye.get_world_3d().direct_space_state.intersect_ray(ray)
	var next: Node3D
	if result and result.collider.collision_layer == USE:
		next = result.collider.get_parent()
	if target != next:
		feedback_until = 0
		_highlight(target,false)
		target = next
		_highlight(target,true)
		outline.visible = target != null
		prompt.visible = target != null
		mask.render_target_update_mode = SubViewport.UPDATE_ALWAYS if target else SubViewport.UPDATE_DISABLED
	if target:
		if requested:
			var active: bool = target.get_meta("active")
			var action: Callable = target.get_meta("action")
			var used := target
			var title: String = target.get_meta("title")
			var verb: String = target.get_meta("verbs")[int(active)]
			var accepted = action.call(not active)
			if not accepted is String and accepted != false:
				Sfx.use(used,title,verb,not active)
			if not target:
				requested = false
				return
			feedback_until = 0
			if accepted is String:
				feedback = accepted
				feedback_until = Time.get_ticks_msec()+1100
			elif accepted != false:
				target.set_meta("active",not active)
		var verbs: Array = target.get_meta("verbs")
		prompt.text = "E   %s %s" % [verbs[int(target.get_meta("active"))],target.get_meta("title")]
		if Time.get_ticks_msec() < feedback_until:
			prompt.text = feedback
		position_prompt()
	requested = false


func position_prompt() -> void:
	prompt.reset_size()
	prompt.position = (outline.size - prompt.size)*0.5 + Vector2(0,58)


func _process(_delta: float) -> void:
	if target:
		var eye := get_viewport().get_camera_3d()
		mask.size = Vector2i(get_viewport().get_visible_rect().size * 0.75)
		camera.global_transform = eye.global_transform
		camera.fov = eye.fov
		camera.near = eye.near


func _highlight(model: Node3D, enabled: bool) -> void:
	if model:
		for mesh in model.find_children("*","MeshInstance3D",true,false):
			mesh.set_layer_mask_value(HIGHLIGHT,enabled)

