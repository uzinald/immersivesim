extends Node3D
const Rooms = preload("res://life_sim/rooms.gd")
const Sfx = preload("res://life_sim/sfx.gd")
# Volumes in dB. More negative is quieter.
const FOOTSTEP_DB := -12.0     # all footsteps, on top of each surface's value in sfx.gd
const LANDING_BOOST_DB := 6.0  # added when landing from a jump
const BIRDS_OUTDOOR_DB := -12.0
const BIRDS_INDOOR_DB := -26.0
const STRIDE := 0.68
var options := preload("res://ui/options_menu.gd").new()
const INDOORS := [Rect2(-7.5,-5.4,4.7,7.9),Rect2(-2.8,-2.5,5.6,5),Rect2(2.8,-4.8,7,7.3),Rect2(9.8,-2,4.1,4.5)]
var walked := 0.0
var airborne := 0.0
var last_step := Vector3.INF
var birds := AudioStreamPlayer.new()
const Use = preload("res://life_sim/interaction.gd")
var interaction := Use.new()
const Furniture = preload("res://life_sim/living_furniture.gd")
const RoomLights = preload("res://life_sim/living_lights.gd")
const JuneWeight = preload("res://life_sim/june_weight.gd")
const June = preload("res://scenes/june.tscn")
const ClothingMenu = preload("res://ui/clothing_menu.gd")
const Wardrobe = preload("res://life_sim/june_wardrobe.gd")
const Wheel = preload("res://life_sim/intent_panel.gd")
const JuneLook = preload("res://life_sim/june_look.gd")

# Draw in elevation pixels. Each 836 x 470 painting has its own local origin.
const HEIGHT := 2.72
const WIDTH := 5.6
const DEPTH := 4.8
const WALK_SPEED := 1.85
const STANDING_AT := Vector3(0.10,0.003,-0.91)
const STATIONS := [
	["Front",Vector3(0.10,1.47,0.79),64],
	["Side",Vector3(1.80,1.47,-0.91),64],
	["Behind",Vector3(0.10,1.31,-2.185),84],
	["45°",Vector3(1.30,1.47,0.29),64]
]
const EYE_HEIGHT := 1.47
const FURNITURE_LAYER := Furniture.FURNITURE_LAYER
var hint := Label.new()
var fps := Label.new()
var restoring_collision := false
var hit := CollisionShape3D.new()
var walker := CharacterBody3D.new()
var room_june := June.instantiate() as JuneWeight
var fixtures := RoomLights.new()
var eye := Camera3D.new()
var jump_queued := false
var sitting := false
var spot := -1
var dragging := false
var tabs: Array[Button] = []
const DAY_SECONDS := [1440.0, 300.0, 60.0]
var day_speed := 0
var hour := 10.0
var rooms := Rooms.new()
var sky := ProceduralSkyMaterial.new()
var sun := DirectionalLight3D.new()
var finish := ColorRect.new()
var grade := ShaderMaterial.new()
var study := CanvasLayer.new()
var overlay := CanvasLayer.new()
var blink := ColorRect.new()
var jiggle_region := "chest"
var jiggle_sliders := {}
var wardrobe: CanvasLayer
var look := JuneLook.new()
var wardrobe_return: Array = []
var actions := preload("res://life_sim/june_actions.gd").new()
var couch: Node3D
var june_box: StaticBody3D
var june_shadow: MeshInstance3D
var action_return: Array = []
var june_seat := -1

var shadow := GradientTexture2D.new()


func _ready() -> void:
	var fps_layer := CanvasLayer.new()
	fps_layer.layer = 100
	add_child(fps_layer)
	fps.position = Vector2(10,6)
	fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps.add_theme_color_override("font_color",Color.WHITE)
	fps.add_theme_color_override("font_outline_color",Color.BLACK)
	fps.add_theme_constant_override("outline_size",5)
	fps_layer.add_child(fps)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var furniture := Furniture.new()
	furniture.name = "Furniture"
	add_child(furniture)
	furniture.build()
	eye.environment = Environment.new()
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_energy = 0.40
	eye.environment.ssao_enabled = true
	eye.environment.ssao_radius = 0.46
	eye.environment.ssao_power = 1.28
	eye.environment.ssao_light_affect = 0.47
	eye.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	eye.environment.background_mode = Environment.BG_SKY
	eye.environment.sky = Sky.new()
	eye.environment.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.sky_curve = 0.29
	eye.environment.sky.sky_material = sky
	eye.environment.adjustment_enabled = true
	eye.environment.adjustment_saturation = 1.12
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 44
	sun.light_angular_distance = 1.75
	add_child(sun)
	add_child(fixtures)
	fixtures.build(furniture,Vector3(WIDTH,HEIGHT,DEPTH),STANDING_AT)
	_place_june(furniture)
	_setup_walker()
	eye.make_current()
	# Draw after the world and before either UI layer.
	grade.shader = preload("res://life_sim/house_style.gdshader")
	finish.material = grade
	finish.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(finish)
	finish.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls()
	add_child(interaction)
	interaction.setup(overlay)
	var action_layer := CanvasLayer.new()
	action_layer.layer = 12
	add_child(action_layer)
	actions.hide()
	action_layer.add_child(actions)
	actions.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	actions.chosen.connect(_june_action)
	rooms.name = "Rooms"
	add_child(rooms)
	rooms.seated.connect(_sit)
	rooms.furnish(walker)
	eye.environment.glow_enabled = true
	eye.environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	eye.environment.glow_hdr_threshold = 1.28
	eye.environment.glow_strength = 0.86
	eye.environment.ssao_intensity = 2.25
	eye.environment.tonemap_exposure = 0.69
	_update_daylight()
	var garden := preload("res://life_sim/garden.gd").new()
	garden.name = "Garden"
	add_child(garden)
	garden.build()
	_living_actions(furniture)
	add_child(look)
	look.setup(room_june,eye.environment,grade)
	look.opened.connect(func(open: bool) -> void:
		# The panel takes the study controls' side of the screen.
		if open:
			_release_pointer()
			study.hide()
			_update_hint()
	)
	# Start beside the kitchen arch with a clear view across the living room.
	walker.position = Vector3(-2.26,0,0.88)
	eye.position = Vector3.UP*EYE_HEIGHT
	eye.fov = 72
	eye.look_at(Vector3(0.44,1.15,-0.53))
	_refresh_tabs()
	blink.modulate.a = 0
	add_child(options)
	var song := Sfx.stream("birds") as AudioStreamOggVorbis
	if song:
		song.loop = true
		birds.stream = song
		birds.bus = "Ambience"
		add_child(birds)
		birds.play()


func _plane(parent: Node3D, center: Vector3, size: Vector2, color: Color, texture: Texture2D = null) -> void:
	var mat := StandardMaterial3D.new()
	mat.metallic_specular = 0.0
	mat.albedo_color = color
	mat.albedo_texture = texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0,0,0,color.a)
	var panel := PlaneMesh.new()
	panel.size = size
	panel.flip_faces = center.y == HEIGHT
	panel.material = mat
	var surface := MeshInstance3D.new()
	surface.mesh = panel
	surface.position = center
	parent.add_child(surface)


func _living_actions(furniture: Furniture) -> void:
	var player := furniture.get_node("MediaConsole/RecordPlayer")
	var disc := player.get_node("Record") as MeshInstance3D
	var spin := disc.create_tween().set_loops()
	spin.tween_property(disc,"rotation:y",TAU,1.8).from(0.0)
	spin.pause()
	Use.bind(player,disc.position,Vector3(0.38,0.18,0.35),"turntable",["Start","Stop"],
		func(running: bool):
			if running:
				spin.play()
			else:
				spin.pause())

	var sofa := furniture.get_node("Sofa")
	Use.bind(sofa,Vector3(0,0.546,-0.02),Vector3(3.38,1.092,0.84),"",["Sit down","Sit down"],
			func(_used: bool): _sit(sofa))
	var tv := furniture.get_node("MediaConsole/Television")
	var screen := tv.get_node("Screen") as MeshInstance3D
	var off := screen.material_override
	var on := StandardMaterial3D.new()
	on.albedo_color = Color("#83c5ce")
	on.emission_enabled = true
	on.emission = Color("#5299a6")
	Use.bind(tv,screen.position,Vector3(2.08,1.19,0.14),"TV",["Turn on","Turn off"],
		func(active: bool): screen.material_override = on if active else off)
	var switch := fixtures.get_node("Switch")
	Use.bind(switch,fixtures.rocker.position,RoomLights.SWITCH_SIZE*1.6,"ceiling light",
			["Toggle","Toggle"],fixtures.toggle.bind(RoomLights.CEILING).unbind(1))
	Use.bind(furniture.get_node("ReadingLamp"),Vector3.UP*1.37,Vector3(0.36,0.8,0.36),
			"reading lamp",["Toggle","Toggle"],fixtures.toggle.bind(RoomLights.READING).unbind(1))


func _place_june(furniture: Furniture) -> void:
	shadow.gradient = Gradient.new()
	shadow.gradient.colors = PackedColorArray([Color("#572d1e"),Color("#572d1e00")])
	shadow.fill = GradientTexture2D.FILL_RADIAL
	shadow.fill_from = Vector2(0.5,0.5)
	shadow.fill_to = Vector2(1,0.5)
	_plane(furniture.get_node("Sofa"),Vector3(0,0.003,-0.02),Vector2(4.5,1.0),Color(1,1,1,0.53),shadow)
	_plane(furniture.get_node("CoffeeTable"),Vector3.UP*0.005,Vector2(1.8,1),Color(1,1,1,0.52),shadow)
	_plane(furniture.get_node("MediaConsole"),Vector3(0,0.004,0.065),Vector2(4.74,1.16),Color(1,1,1,0.45),shadow)

	_plane(self,STANDING_AT + Vector3.UP*0.003,Vector2(0.69,0.45),Color(1,1,1,0.66),shadow)
	june_shadow = get_child(-1)
	couch = furniture.get_node("Sofa")
	# Body scale for 1.575 m with a 110% head. The 121% head adds about 2 cm.
	room_june.scale = Vector3.ONE * (1.575 / 1.935)
	room_june.position = STANDING_AT
	add_child(room_june)
	# The box is in June's unscaled space.
	Use.bind(room_june,Vector3(0,0.95,0),Vector3(0.6,1.9,0.4),"June",["Interact with","Interact with"],
		func(_used: bool) -> bool:
			if room_june.motion.changing_seat():
				return false
			_june_menu()
			return false)
	june_box = room_june.get_child(-1)


func _june_menu() -> void:
	action_return = [eye.transform,eye.fov,study.visible,Input.mouse_mode]
	_release_pointer()
	jump_queued = false
	interaction.clear_focus()
	study.hide()
	overlay.hide()
	actions.open(room_june.motion.seated)


func _june_action(action: String, index: int) -> void:
	if action == "aim":
		var seats: Array[Vector3] = []
		var nearest := 0
		var best := -INF
		for i in 3:
			var center := couch.to_global(Vector3((i-1)*0.928,0.59,Furniture.SOFA_SEAT_Z))
			seats.append(center)
			var score := (-eye.global_basis.z).dot(eye.global_position.direction_to(center))
			if score > best:
				best = score
				nearest = i
		# The standing model can obscure the centre cushion. Frame all three
		# for the pick and restore the player's original view on exit.
		room_june.hide()
		june_shadow.hide()
		eye.global_position = couch.to_global(Vector3(0,1.7,2.1))
		var screen := get_viewport().get_visible_rect().size
		eye.fov = rad_to_deg(2.0*atan(maxf(0.58,0.88*screen.y/screen.x)))
		eye.look_at(seats[1])
		eye.reset_physics_interpolation()
		actions.aim(eye, seats, nearest)
		return
	actions.hide()
	room_june.show()
	eye.transform = action_return[0]
	eye.reset_physics_interpolation()
	eye.fov = action_return[1]
	study.visible = action_return[2]
	overlay.show()
	if action == "dress":
		_open_wardrobe()
		return
	Input.mouse_mode = action_return[3]
	if action == "sit" or action == "stand":
		_seat_june(index)
	june_shadow.visible = june_seat < 0


func _seat_june(index: int) -> void:
	june_seat = index
	var seated := index >= 0
	for prop in couch.get_children():
		if prop.has_meta("seat_index"):
			prop.visible = prop.get_meta("seat_index") != index
	if seated:
		var cushion := couch.to_global(Vector3((index-1)*0.928,0.0,Furniture.SOFA_SEAT_Z))
		room_june.motion.sit_down(cushion, -1.0 if index == 2 else 1.0)
		june_box.position = Vector3(0,1.13,0.13)
		june_box.get_child(0).shape.size = Vector3(0.69,1.22,0.69)
	else:
		room_june.motion.stand_up()
		june_box.position = Vector3(0,0.95,0)
		june_box.get_child(0).shape.size = Vector3(0.6,1.9,0.4)
	june_shadow.visible = not seated
	interaction.clear_focus()
	if spot >= 0:
		_frame_june()


# Stands the camera in front of June, who sits right of the drawer.
func _open_wardrobe() -> void:
	_release_pointer()
	jump_queued = false
	sitting = false
	wardrobe_return = [eye.transform, eye.fov, study.visible]
	study.hide()
	overlay.hide()
	# The table would hide her legs.
	get_node("Furniture/CoffeeTable").hide()
	room_june.motion.play(0)
	var front := room_june.global_basis.z.normalized()
	var aim := room_june.global_position + Vector3.UP*0.82
	eye.fov = 56
	eye.global_position = aim + front*1.85
	var view := get_viewport().get_visible_rect().size
	var across := 2.0*1.85*tan(deg_to_rad(eye.fov*0.5))*view.x/view.y
	eye.look_at(aim - front.cross(Vector3.DOWN)*across*ClothingMenu.WIDTH_FRACTION*0.5)
	var items := Wardrobe.new()
	items.june = room_june
	wardrobe = ClothingMenu.new()
	wardrobe.add_child(items)
	add_child(wardrobe)
	wardrobe.setup(items)
	look.dock(true)
	wardrobe.opened_changed.connect(func(open: bool) -> void:
		if not open:
			_close_wardrobe()
	)


func _close_wardrobe() -> void:
	wardrobe.queue_free()
	wardrobe = null
	eye.transform = wardrobe_return[0]
	eye.fov = wardrobe_return[1]
	look.dock(false)
	study.visible = wardrobe_return[2] and not look.panel.visible
	overlay.show()
	get_node("Furniture/CoffeeTable").show()
	interaction.clear_focus()


func _setup_walker() -> void:
	walker.name = "Player"
	walker.collision_layer = 8
	walker.collision_mask = FURNITURE_LAYER | Furniture.WALL_LAYER | Rooms.FLOOR
	walker.floor_snap_length = 0.055
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.177
	capsule.height = 1.66
	hit.position.y = 0.83
	hit.shape = capsule
	walker.add_child(hit)
	add_child(walker)
	walker.add_child(eye)
	eye.near = 0.025
	get_window().focus_exited.connect(_release_pointer)


func _release_pointer() -> void:
	dragging = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	_release_pointer()


func _sit(seat: Node3D) -> void:
	# Move only the view so standing always returns to a clear walking position.
	sitting = true
	var seat_x := 0.0
	if seat == couch and june_seat == 1:
		seat_x = -0.928 if couch.to_local(eye.global_position).x < 0.0 else 0.928
	eye.global_position = seat.to_global(Vector3(seat_x,1.19,0.09))
	eye.global_rotation = Vector3(-0.13,seat.global_rotation.y+PI,0)
	interaction.clear_focus()
	interaction.prompt.text = "E   Stand up"
	interaction.position_prompt()
	interaction.prompt.show()


func _footsteps(delta: float) -> void:
	var at := walker.position
	var here := Vector2(at.x,at.z)
	var indoors := INDOORS.any(func(room: Rect2) -> bool: return room.has_point(here))
	# Birds sing in the morning and are muffled indoors.
	birds.volume_db = -80.0 if hour < 6.0 or hour >= 11.0 else (BIRDS_INDOOR_DB if indoors else BIRDS_OUTDOOR_DB)
	var moved := 0.0 if last_step == Vector3.INF else Vector2(at.x-last_step.x,at.z-last_step.z).length()
	last_step = at
	var landed := false
	if walker.is_on_floor():
		landed = airborne > 0.25
		airborne = 0.0
		walked += moved
	else:
		airborne += delta
	if walked < STRIDE and not landed:
		return
	walked = 0.0
	var paved := absf(at.x-6.35) < 1.45 and at.z > 2.4 or at.z > 13.0
	var id := "step_wood" if indoors else ("step_hard" if paved else "step_grass")
	Sfx.play(walker,id,FOOTSTEP_DB + (LANDING_BOOST_DB if landed else 0.0))


func _physics_process(delta: float) -> void:
	if wardrobe or actions.visible or options.visible:
		interaction.requested = false
		return
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if sitting:
		if jump_queued or interaction.requested or keys != Vector2.ZERO:
			sitting = false
			interaction.requested = false
			interaction.prompt.hide()
			eye.position = Vector3.UP*EYE_HEIGHT
		return
	interaction.update(eye)
	if sitting or actions.visible:
		return
	if restoring_collision:
		# The camera can be inside the sofa when C is pressed a second time.
		# Wait for clear space before restoring contact to avoid an ejection.
		var probe := PhysicsShapeQueryParameters3D.new()
		probe.shape = hit.shape
		probe.transform = hit.global_transform
		probe.collision_mask = FURNITURE_LAYER
		if get_world_3d().direct_space_state.intersect_shape(probe,1).is_empty():
			walker.collision_mask |= FURNITURE_LAYER
			restoring_collision = false
			_update_hint()
	var speed := WALK_SPEED * (1.57 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	if walker.get_meta("in_bath",false) and walker.is_on_floor():
		speed *= 0.45
	var motion := Vector3(keys.x,0,keys.y).normalized().rotated(Vector3.UP,eye.rotation.y)*speed
	motion.y = walker.velocity.y-12.0*delta
	if jump_queued and walker.is_on_floor():
		motion.y = 4.2
	jump_queued = false
	walker.velocity = motion
	walker.move_and_slide()
	_footsteps(delta)
	if spot >= 0 and walker.get_position_delta().length_squared() > 0.000001:
		spot = -1
		_refresh_tabs()
	var in_bath: bool = walker.get_meta("in_bath",false)
	var height := 0.88 if in_bath and walker.is_on_floor() else EYE_HEIGHT
	eye.position.y = move_toward(eye.position.y,height,delta*2.8)


func _update_daylight() -> void:
	# The sun rises in the east at 06:00 and sets in the west at 18:00.
	var angle := (hour-12.0)*TAU/24.0
	var elevation := cos(angle)
	var daylight := smoothstep(-0.14,0.36,elevation)
	var dusk := smoothstep(15.5,17.5,hour)*(1.0-smoothstep(18.0,19.5,hour))
	var dawn := smoothstep(4.75,6.0,hour)*(1.0-smoothstep(6.0,8.0,hour))
	sun.rotation = Vector3(-asin(sin(deg_to_rad(55.0))*elevation),-angle,0)
	sun.visible = elevation > 0.0
	sun.light_energy = 1.68*smoothstep(0.0,0.32,elevation)
	sun.light_color = Color("fff0d4").lerp(Color("ffaf70"),maxf(dusk,dawn))
	sky.sky_top_color = Color("101532").lerp(Color("358ade"),daylight).lerp(Color("6554ad"),dusk)
	sky.sky_horizon_color = Color("30325a").lerp(Color("ffebc5"),daylight).lerp(Color("ff925d"),dusk)
	sky.ground_horizon_color = sky.sky_horizon_color
	var env := eye.environment
	env.ambient_light_color = Color("c5e1ff").lerp(Color("bba6e8"),dusk)
	env.ambient_light_energy = lerpf(0.085,0.4,daylight)
	env.glow_intensity = lerpf(0.095,0.42,dusk)
	grade.set_shader_parameter("sunset",dusk)
	rooms.set_daylight(daylight,dusk)


func _update_hint() -> void:
	var speed: String = "T  Day length  " + ["24 min","5 min","60 sec"][day_speed]
	if not study.visible:
		hint.text = "WASD  Walk     Space  Jump     Drag  Look     Tab  Mouse look     E  Use     H  Controls     L  Lighting     " + speed
		hint.reset_size()
		return
	var status := "C  Collision on" if walker.collision_mask & FURNITURE_LAYER else "C  Collision off"
	if restoring_collision:
		status = "Move clear to restore collision"
	hint.text = "WASD  Walk    /    Space  Jump    /    E  Use\nDrag  Look    /    Tab  Mouse look    /    H  Controls    /    L  Lighting\n" + status + "    /    " + speed
	hint.reset_size()


func _controls() -> void:
	add_child(overlay)
	add_child(study)
	study.hide()
	fixtures.controls(study)
	fixtures.toggle(RoomLights.CEILING)
	var bar := Panel.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel",Wheel.style(Wheel.INK,24,0))
	study.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bar.offset_left = -382
	bar.offset_top = 18
	bar.offset_right = -20
	bar.offset_bottom = 212
	for i in STATIONS.size():
		var title: String = STATIONS[i][0]
		var button := Wheel.button(bar,"Spot%d"%i,Rect2(8+87*i,7,84,44),title,_move_to.bind(i),Wheel.PAPER,18,16)
		tabs.append(button)
	var weight := _study_slider(bar,"JuneWeight",57,100,1,room_june.weight * 100.0,"June weight  %d%%")
	weight.value_changed.connect(func(percent: float) -> void:
		room_june.weight = percent / 100.0
		room_june.motion.physics.blend(room_june.weight)
		_refresh_fullness()
		_show_physics()
	)
	_physics_panel()
	_shape_panel()
	var outline := _study_slider(bar,"JuneOutline",97,20,0.5,room_june.outline_mm,"Outline  %.1f mm")
	outline.value_changed.connect(func(width: float) -> void:
		room_june.outline_mm = width
	)
	var modes := ButtonGroup.new()
	for i in JuneWeight.Motion.LABELS.size():
		var label: String = JuneWeight.Motion.LABELS[i]
		var button := Wheel.button(bar,"June"+label,Rect2(8+87*i,142,84,42),label,
			_play_motion.bind(i),Wheel.PAPER,16,16)
		button.toggle_mode = true
		button.button_group = modes
		button.add_theme_stylebox_override("pressed",Wheel.style(Wheel.MINT,16))
		button.button_pressed = i == room_june.motion.mode
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_hint()
	hint.position = Vector2(24,19)
	hint.add_theme_font_size_override("font_size",15)
	hint.add_theme_color_override("font_color",Wheel.INK)
	var bg := Wheel.style(Wheel.PAPER,13,2)
	bg.set_content_margin_all(11)
	hint.add_theme_stylebox_override("normal",bg)
	overlay.add_child(hint)
	overlay.add_child(blink)
	blink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blink.color = Wheel.INK
	blink.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _physics_panel() -> void:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",Wheel.style(Wheel.INK,24,0))
	study.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -382
	panel.offset_top = 220
	panel.offset_right = -20
	panel.offset_bottom = 478
	var physics := room_june.motion.physics
	var regions := ButtonGroup.new()
	for i in physics.REGIONS.size():
		var region: String = physics.REGIONS[i]
		var tab := Wheel.button(panel,"Jiggle"+region,Rect2(8+175*i,7,171,36),region.capitalize(),
			func() -> void:
				jiggle_region = region
				_show_physics(),
			Wheel.PAPER,16,16)
		tab.toggle_mode = true
		tab.button_group = regions
		tab.add_theme_stylebox_override("pressed",Wheel.style(Wheel.MINT,16))
		tab.button_pressed = region == jiggle_region
	for i in physics.KEYS.size():
		var key: String = physics.KEYS[i]
		var slider := _study_slider(panel,"Jiggle"+key,48+39*i,200 if key == "amplitude" else 100,1,
			physics.live[jiggle_region][key],key.capitalize()+"  %d%%")
		slider.value_changed.connect(func(value: float) -> void:
			physics.live[jiggle_region][key] = value
		)
		jiggle_sliders[key] = slider
	for i in 2:
		var end: String = ["min","max"][i]
		var title: String = ["Save for 0%","Save for 100%"][i]
		var button := Wheel.button(panel,"Save"+end,Rect2(8+175*i,210,171,40),title,
			func() -> void: pass,Wheel.PAPER,16,16)
		button.pressed.connect(func() -> void:
			button.text = "Saved" if physics.save(end) == OK else "Save failed"
			get_tree().create_timer(1.2).timeout.connect(func() -> void: button.text = title)
		)


var fullness_sliders := {}
var syncing_fullness := false


func _shape_panel() -> void:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",Wheel.style(Wheel.INK,24,0))
	study.add_child(panel)
	panel.position = Vector2(20,80)
	var shape := room_june.shape
	var top := 40
	var title := Label.new()
	title.text = "Body shape at 100% weight"
	title.position = Vector2(16,12)
	title.add_theme_font_size_override("font_size",16)
	title.add_theme_color_override("font_color",Wheel.PAPER)
	panel.add_child(title)
	for key: String in shape.SLIDERS:
		var slider := _study_slider(panel,"Shape"+key,top,100,1,shape.values[key],
			shape.SLIDERS[key]+"  %d%%")
		slider.value_changed.connect(func(value: float) -> void:
			shape.values[key] = value
			room_june.apply_shape()
		)
		top += 39
	var button := Wheel.button(panel,"SaveShape",Rect2(8,top+6,346,40),"Save for 100%",
		func() -> void: pass,Wheel.PAPER,16,16)
	button.pressed.connect(func() -> void:
		button.text = "Saved" if shape.save() == OK else "Save failed"
		get_tree().create_timer(1.2).timeout.connect(func() -> void: button.text = "Save for 100%")
	)
	panel.size = Vector2(362,top+54)
	var fullness := _fullness_panel()
	var tab := Wheel.button(study,"ShapeTabs",Rect2(20,76,362,38),"Belly fullness  ›",
		func() -> void: pass,Wheel.MINT,16,16)
	panel.position.y = 120
	tab.pressed.connect(func() -> void:
		fullness.visible = not fullness.visible
		panel.visible = not fullness.visible
		tab.text = "‹  Body shape" if fullness.visible else "Belly fullness  ›"
	)


func _fullness_panel() -> Panel:
	var panel := Panel.new()
	panel.name = "FullnessPanel"
	panel.add_theme_stylebox_override("panel", Wheel.style(Wheel.INK, 22, 0))
	study.add_child(panel)
	panel.position = Vector2(20,120)
	panel.hide()
	var settings := room_june.fullness
	var preview := _study_slider(panel, "Fullness", 6, 100, 1, settings.amount * 100.0, "Fullness  %d%%")
	preview.value_changed.connect(func(value: float) -> void:
		settings.amount = value / 100.0
		room_june.apply_fullness()
	)
	var top := 50
	for key: String in settings.CONTROLS:
		var spec: Array = settings.CONTROLS[key]
		var caption: String = spec[0] + ("  %d cm" if key in ["depth","width","height","center"] else "  %d%%")
		if key == "hue":
			caption = "Tint hue  %d°"
		elif key == "normal":
			caption = "Normals  %d%%"
		elif key == "saturation":
			caption = "Saturation  %d%%"
		elif key == "flush":
			caption = "Intensity  %d%%"
		var slider := _study_slider(panel, "Fullness_"+key, top, spec[2], 1, settings.live[key], caption)
		slider.min_value = spec[1]
		slider.value_changed.connect(func(value: float) -> void:
			if syncing_fullness:
				return
			settings.live[key] = value
			if key == "upper_reach":
				room_june.apply_fullness()
			else:
				settings.apply(room_june.materials)
		)
		fullness_sliders[key] = slider
		top += 34
	for end: String in ["min","max"]:
		var title := "Save for 0%" if end == "min" else "Save for 100%"
		var button := Wheel.button(panel, "SaveFullness"+end, Rect2(8 if end == "min" else 183,top,171,38),
			title, func() -> void: pass, Wheel.PAPER, 16, 16)
		button.pressed.connect(func() -> void:
			button.text = "Saved" if settings.save(end) == OK else "Save failed"
			get_tree().create_timer(1.2).timeout.connect(func() -> void: button.text = title)
		)
	panel.size = Vector2(362,top+46)
	return panel


func _refresh_fullness() -> void:
	syncing_fullness = true
	for key in fullness_sliders:
		fullness_sliders[key].value = roundf(room_june.fullness.live[key])
	syncing_fullness = false


func _show_physics() -> void:
	for key in jiggle_sliders:
		jiggle_sliders[key].value = room_june.motion.physics.live[jiggle_region][key]


func _study_slider(bar: Panel, id: String, top: int, maximum: float, increment: float,
		initial: float, caption_format: String) -> HSlider:
	var caption := Label.new()
	caption.position = Vector2(16,top+8)
	caption.add_theme_font_size_override("font_size",15)
	caption.add_theme_color_override("font_color",Wheel.PAPER)
	bar.add_child(caption)
	var slider := HSlider.new()
	slider.name = id
	slider.position = Vector2(167,top)
	slider.size = Vector2(176,40)
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.max_value = maximum
	slider.step = increment
	slider.value = initial
	bar.add_child(slider)
	caption.text = caption_format % slider.value
	slider.value_changed.connect(func(value: float) -> void:
		caption.text = caption_format % value
	)
	return slider


func _play_motion(index: int) -> void:
	if june_seat >= 0:
		_seat_june(-1)
	room_june.motion.play(index)
	if spot >= 0:
		_frame_june()


func _frame_june() -> void:
	# Leave headroom for takeoff and the overhead reach in the study views.
	var raised := room_june.motion.requested in [JuneWeight.Motion.JUMP, JuneWeight.Motion.JACKS]
	eye.look_at(room_june.global_position + Vector3.UP * (1.12 if raised else 0.90))
	eye.fov = STATIONS[spot][2] + (12 if raised else 0)


func _move_to(index: int) -> void:
	jump_queued = false
	sitting = false
	interaction.clear_focus()
	spot = index
	dragging = false
	var center: Vector3 = STATIONS[index][1]
	# The rear camera sits inside the sofa back. Avoid pushing the walker through the window.
	if center.z < -2.0 and walker.collision_mask & FURNITURE_LAYER:
		walker.collision_mask &= ~FURNITURE_LAYER
		restoring_collision = true
		_update_hint()
	walker.position = Vector3(center.x,0,center.z)
	walker.velocity = Vector3.ZERO
	eye.position = Vector3.UP*center.y
	_frame_june()
	_refresh_tabs()
	blink.modulate.a = 1
	create_tween().tween_property(blink,"modulate:a",0.0,0.22)


func _refresh_tabs() -> void:
	for i in tabs.size():
		tabs[i].add_theme_stylebox_override("normal",Wheel.style(Wheel.MINT if i == spot else Wheel.PAPER,18))


func _look(turn: Vector2) -> void:
	eye.rotation.x = clampf(eye.rotation.x+turn.y,-1.37,0.95)
	eye.rotation.y += turn.x


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L:
		look.toggle()
		return
	if wardrobe or options.visible:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			eye.fov = clampf(eye.fov + (-3 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 3),36,84)
	elif event is InputEventMouseMotion and (dragging or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		# Drag grabs the scene. Captured mouse movement turns the camera.
		var sensitivity := -0.003 if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else 0.004
		_look(event.relative*sensitivity)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			interaction.requested = true
		elif event.keycode in [KEY_1,KEY_2,KEY_3,KEY_4]:
			_move_to(event.keycode-KEY_1)
		elif event.keycode in [KEY_5,KEY_6,KEY_7]:
			fixtures.toggle(event.keycode-KEY_5)
		elif event.keycode == KEY_O:
			fixtures.toggle(RoomLights.ORBIT)
		elif event.keycode == KEY_TAB:
			dragging = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_ESCAPE:
			_release_pointer()
			if not actions.visible:
				options.show()
		elif event.keycode == KEY_SPACE:
			jump_queued = true
		elif event.keycode == KEY_C:
			if walker.collision_mask & FURNITURE_LAYER:
				walker.collision_mask &= ~FURNITURE_LAYER
			else:
				restoring_collision = not restoring_collision
			_update_hint()
		elif event.keycode == KEY_T:
			day_speed = (day_speed+1)%DAY_SECONDS.size()
			_update_hint()
		elif event.keycode == KEY_H:
			study.visible = not study.visible
			if study.visible:
				look.close()
				_release_pointer()
			_update_hint()


func _process(delta: float) -> void:
	june_shadow.position = room_june.position + Vector3.UP*0.003
	if spot >= 0 and room_june.motion.changing_seat():
		_frame_june()
	fps.text = "%d FPS" % Engine.get_frames_per_second()
	hour = fposmod(hour+24.0*delta/DAY_SECONDS[day_speed],24.0)
	_update_daylight()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		dragging = false
	var pan := Input.get_vector("ui_right","ui_left","ui_down","ui_up")
	if pan != Vector2.ZERO and not wardrobe and not actions.visible:
		_look(pan*delta*1.55)
