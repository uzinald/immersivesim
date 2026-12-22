extends "res://life_sim/living_furniture.gd"

const Use = preload("res://life_sim/interaction.gd")
const Water = preload("res://life_sim/water.gd")
const FLOOR := 16
const PLASTER = preload("res://art/house/plaster.svg")
const TILE = preload("res://art/house/tile.svg")
const OAK_BOARDS = preload("res://art/house/oak.svg")
const HEIGHT := 2.72
const SIDE := PI/2
signal seated(model: Node3D)

var window_lights: Dictionary[OmniLight3D, float] = {}
var player: CharacterBody3D
var room: Node3D


func furnish(walker: CharacterBody3D) -> void:
	player = walker
	prepare_finishes()
	_room("Living", -2.8, -2.4, 2.8, 2.4)
	_wall(0,2.45,5.6)
	_opening("KitchenArch",-2.85,0,4.8,SIDE)
	_opening("HallArch",2.85,0,4.8,-SIDE)
	_window(0,-2.45,5.6,0,2.85,0,colors[1])
	_rug(0,0,3.35,2.25,0,colors[0])
	_picture(-0.25,2.4,PI)
	_room("Kitchen",-7.4,-2.4,-2.9,2.4,true)
	_wall(-5.15,2.45,4.5)
	_opening("Laundry",-5.15,-2.45,4.5,0)
	_kitchen()
	_room("Laundry",-7.4,-5.3,-2.9,-2.5,true)
	_wall(-5.15,-5.35,4.5)
	_wall(-2.85,-3.9,2.8,SIDE)
	_laundry()
	_room("Hall",2.9,-0.8,9.7,2.4)
	_wall(2.85,-1.61,1.62,SIDE)
	_wall(4.025,2.45,2.25)
	_opening("Front",6.35,2.45,2.4,PI)
	_wall(8.625,2.45,2.15)
	_opening("Bathroom",4.35,-0.85,2.9,0)
	_opening("June's room",7.8,-0.85,3.8,0)
	_opening("Your room",9.75,0.8,3.2,-SIDE)
	_entry()
	_room("Bathroom",2.9,-4.7,5.8,-0.9,true)
	_wall(2.85,-3.6,2.2,SIDE)
	_wall(5.85,-2.8,3.8,SIDE)
	_bathroom()
	_room("JuneBedroom",5.9,-4.7,9.7,-0.9)
	_wall(9.75,-2.8,3.8,SIDE)
	_bedroom(true)
	_room("PlayerBedroom",9.8,-1.9,13.8,2.4)
	_wall(11.8,2.45,4)
	_wall(13.85,0.25,4.3,SIDE)
	_wall(9.75,-1.4,1.2,SIDE)
	_bedroom(false)


func _model(parent: Node3D, title: String, at: Vector3, yaw := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = title
	root.position = at
	root.rotation.y = yaw
	parent.add_child(root,true)
	return root


func _object(title: String, x: float, z: float, width: float, depth: float,
		height: float, yaw := 0.0) -> Node3D:
	var root := _model(room,title,Vector3(x,0,z),yaw)
	_footprint(root,Vector3.ZERO,Vector2(width,depth),height)
	return root


func _surface(parent: Node3D, at: Vector3, size: Vector3, tile: Texture2D,
		tint: String, repeat: Vector2) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://life_sim/finishes.gdshader")
	mat.set_shader_parameter("swatch",tile)
	mat.set_shader_parameter("pigment",Color(tint))
	mat.set_shader_parameter("repeat_count",repeat)
	mat.set_shader_parameter("wall",tile==PLASTER)
	mat.set_shader_parameter("ceramic",tile==TILE)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	var panel := MeshInstance3D.new()
	panel.mesh = mesh
	panel.position = at
	parent.add_child(panel)


func _room(title: String, left: float, back: float, right: float, front: float, wet := false) -> void:
	room = _model(self,title,Vector3.ZERO)
	var x := (left+right)/2
	var z := (back+front)/2
	var span := Vector3(right-left+0.1,0.05,front-back+0.1)
	var repeat := Vector2(span.x,span.z)
	_surface(room,Vector3(x,-0.025,z),span,TILE if wet else OAK_BOARDS,"ffffff",
			repeat/0.31 if wet else repeat/Vector2(2.6,0.65))
	_solid(room,Vector3(x,-0.025,z),span)
	_box(room,Vector3(x,HEIGHT+0.025,z),span,paper)
	_solid(room,Vector3(x,HEIGHT+0.025,z),span)
	if title == "Living":
		return
	var fixture := _model(room,"Pendant",Vector3(x,HEIGHT,z))
	_round(fixture,Vector3(0,-0.09,0),0.032,0.18,brass)
	var shade := _round(fixture,Vector3(0,-0.2,0),0.13,0.17,paper,1.7)
	var lamp := OmniLight3D.new()
	lamp.position.y = -0.43
	lamp.light_color = Color("ffe1bd")
	lamp.omni_range = 4.8
	lamp.light_energy = 2.38
	lamp.light_specular = 0.48
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fixture.add_child(lamp)
	var switch := _model(room,"LightSwitch",Vector3(x+0.76,1.26,front-0.02))
	if title == "Hall":
		switch.position.x = 3.27
	elif title == "PlayerBedroom":
		switch.position = Vector3(left+0.02,1.26,1.56)
		switch.rotation.y = -SIDE
	elif title == "Kitchen":
		switch.position = Vector3(right-0.02,1.26,1.06)
		switch.rotation.y = SIDE
	_box(switch,Vector3.ZERO,Vector3(0.11,0.16,0.03),paper,0.012)
	var key := _box(switch,Vector3(0,0,-0.02),Vector3(0.055,0.09,0.025),brass)
	Use.bind(switch,Vector3.ZERO,Vector3(0.13,0.18,0.09),"light",["Turn off","Turn on"],
		func(off: bool):
			lamp.visible = not off
			key.rotation.x = 0.24 if off else -0.24)


func _wall(x: float, z: float, length: float, yaw := 0.0) -> void:
	var wall := _model(room,"Wall",Vector3(x,0,z),yaw)
	_surface(wall,Vector3.UP*HEIGHT/2,Vector3(length,HEIGHT,0.1),PLASTER,"ffffff",Vector2(length/1.36,1))
	_footprint(wall,Vector3.ZERO,Vector2(length,0.1),HEIGHT,WALL_LAYER)
	for side in [-1,1]:
		_box(wall,Vector3(0,0.063,0.058*side),Vector3(length,0.126,0.024),timber)
		_box(wall,Vector3(0,HEIGHT-0.044,0.06*side),Vector3(length,0.088,0.032),timber)


# Front faces the hall. A hinged panel opens into the adjoining room.
func _opening(title: String, x: float, z: float, length: float, yaw: float) -> void:
	var arch := title.ends_with("Arch")
	var half := 0.81 if arch else 0.51
	var span := length/2-half
	var frame := _model(room,title+"Frame",Vector3(x,0,z),yaw)
	for sign_x in [-1,1]:
		var offset := Vector3(sign_x*(half+span/2),0,0).rotated(Vector3.UP,yaw)
		_wall(x+offset.x,z+offset.z,span,yaw)
		_box(frame,Vector3(sign_x*half,1.07,0),Vector3(0.085,2.14,0.16),timber,0.012)
	_solid(frame,Vector3(0,2.43,0),Vector3(half*2,0.58,0.1))
	_box(frame,Vector3(0,2.43,0),Vector3(half*2,0.58,0.1),paper)
	_box(frame,Vector3(0,2.14,0),Vector3(half*2+0.08,0.095,0.16),timber,0.014)
	if arch:
		for sign_x in [-1,1]:
			for i in 8:
				var angle := (i+0.5)*PI/16
				var drop := 0.39*(1-cos(angle))
				_box(frame,Vector3(sign_x*(half-0.39+0.39*sin(angle)),2.14-drop/2,0),
						Vector3(0.08,drop+0.04,0.14),timber)
		return
	var door := _model(frame,"Door",Vector3(-0.47,0,0))
	_box(door,Vector3(0.47,1.05,0),Vector3(0.94,2.1,0.055),timber,0.012)
	for side in [-1,1]:
		for y in [0.55,1.54]:
			for edge in [-1,1]:
				_box(door,Vector3(0.47+edge*0.362,y,side*0.045),Vector3(0.033,0.814,0.027),timber,0.009)
				_box(door,Vector3(0.47,y+edge*0.398,side*0.045),Vector3(0.72,0.034,0.027),timber,0.009)
			_box(door,Vector3(0.47,y,side*0.032),Vector3(0.73,0.8,0.022),colors[1] if title == "Front" and y > 1 else dark_wood,0.015)
		_round(door,Vector3(0.83,1,side*0.04),0.067,0.028,brass).rotation.x = SIDE
		if title == "Front":
			_box(door,Vector3(0.47,0.91,side*0.053),Vector3(0.32,0.074,0.024),brass,0.008)
			_box(door,Vector3(0.47,0.915,side*0.067),Vector3(0.27,0.024,0.009),plastic)
		_oval(door,Vector3(0.83,1,side*0.08),Vector3.ONE*0.1,brass)
	_footprint(door,Vector3(0.47,0,0),Vector2(0.94,0.06),2.1,WALL_LAYER)
	Use.bind(door,Vector3(0.47,1.05,0),Vector3(0.95,2.1,0.1),title+" door",["Open","Close"],
		func(open: bool):
			if door.has_meta("moving"):
				return false
			var local := frame.to_local(player.global_position)-door.position
			# Keep the moving panel out of the player's capsule.
			if local.x > -0.2 and local.z < 0.18 and Vector2(local.x,local.z).length() < 1.15:
				return "Step back to swing the door"
			door.set_meta("moving",true)
			var tween := door.create_tween().set_trans(Tween.TRANS_SINE)
			tween.tween_property(door,"rotation:y",SIDE if open else 0.0,0.36)
			tween.tween_callback(door.remove_meta.bind("moving"))
			return true)


func _window(x: float, z: float, length: float, offset: float, width: float,
		yaw: float, curtain: ShaderMaterial) -> void:
	var along := Vector3.RIGHT.rotated(Vector3.UP,yaw)
	var center := Vector3(x,1.63,z) + along*offset
	var frame := _model(room,"Window",center,yaw)
	for side in [-1,1]:
		var span: float = (length-width)/2-side*offset
		var at: Vector3 = center + along*side*(width+span)/2
		_wall(at.x,at.z,span,yaw)
		_box(frame,Vector3(side*width/2,0,0),Vector3(0.085,1.52,0.16),timber,0.01)
		_box(frame,Vector3(0,side*0.73,0),Vector3(width,0.082,0.16),timber,0.01)
		var h := HEIGHT-2.36 if side > 0 else 0.9
		var pos: Vector3 = Vector3.UP*side*(0.73+h/2)
		_surface(frame,pos,Vector3(width,h,0.1),PLASTER,"ffffff",Vector2(width/1.36,h/HEIGHT))
		_footprint(frame,pos-Vector3.UP*h/2,Vector2(width,0.1),h,WALL_LAYER)
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://life_sim/daylight.gdshader")
	_sash(frame,width,glass,false)
	_sash(frame,width,glass,true)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0,0.26,0.31)
	window_lights[fill] = width*0.37
	fill.omni_range = 3.65
	fill.light_specular = 0.32
	fill.shadow_enabled = true
	frame.add_child(fill)
	_box(frame,Vector3(0,-0.74,0.07),Vector3(width+0.13,0.076,0.18),timber,0.012)
	_round(frame,Vector3(0,0.82,0.13),0.023,width+0.35,brass).rotation.z = SIDE
	for side in [-1,1]:
		var drape := _model(frame,"Curtain",Vector3(side*width/2,0,0.12))
		for i in 4:
			_box(drape,Vector3((i-1.5)*0.082,0,0.018*(i%2)),Vector3(0.105,1.66,0.09),curtain,0.035)
		_box(drape,Vector3(0,-0.2,0.048),Vector3(0.36,0.072,0.04),brass,0.01)


func set_daylight(daylight: float, dusk: float) -> void:
	var tint := Color("a3dfff").lerp(Color("ffad7c"),dusk)
	for fill in window_lights:
		fill.light_color = tint
		fill.light_energy = window_lights[fill]*daylight
		fill.visible = daylight > 0.0


func _sash(frame: Node3D, width: float, glass: ShaderMaterial, lower: bool) -> void:
	var height := -0.345 if lower else 0.345
	var sash := _model(frame,"Lower" if lower else "Upper",Vector3(0,height,0.03 if lower else -0.03))
	var pane := _box(sash,Vector3.ZERO,Vector3(width-0.08,0.69,0.012),paper)
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.material_override = glass
	_footprint(sash,Vector3.DOWN*0.345,Vector2(width,0.018),0.69,WALL_LAYER)
	for side in [-1,1]:
		_box(sash,Vector3(0,side*0.335,0),Vector3(width,0.04,0.05),paper,0.006)
	for i in 3:
		_box(sash,Vector3((i-1)*width*0.25,0,0),Vector3(0.034,0.66,0.035),paper,0.005)
	if lower:
		_box(sash,Vector3(0,0.32,0.039),Vector3(0.18,0.028,0.055),brass,0.009)
		Use.bind(sash,Vector3.ZERO,Vector3(width-0.08,0.71,0.11),"window",["Raise","Lower"],
			func(raised: bool):
				if sash.has_meta("moving"):
					return false
				sash.set_meta("moving",true)
				var tween := sash.create_tween().set_trans(Tween.TRANS_SINE)
				tween.tween_property(sash,"position:y",0.307 if raised else height,0.32)
				tween.tween_callback(sash.remove_meta.bind("moving"))
				return true)


func _rug(x: float, z: float, width: float, depth: float, yaw: float, dye: ShaderMaterial) -> void:
	var rug := _model(room,"Rug",Vector3(x,0,z),yaw)
	_box(rug,Vector3.UP*0.006,Vector3(width,0.012,depth),dye)
	for side in [-1,1]:
		for inset in [0.07,0.13]:
			_box(rug,Vector3(0,0.013,side*(depth/2-inset)),Vector3(width,0.002,0.026),paper)
			_box(rug,Vector3(side*(width/2-inset),0.013,0),Vector3(0.026,0.002,depth),paper)
	for i in [-1,0,1]:
		_box(rug,Vector3(i*depth*0.34,0.014,0),Vector3(depth*0.21,0.002,depth*0.21),paper).rotation.y = PI/4
		_box(rug,Vector3(i*depth*0.34,0.016,0),Vector3(depth*0.15,0.002,depth*0.15),dye).rotation.y = PI/4


func _picture(x: float, z: float, yaw: float) -> void:
	var frame := _model(room,"Sunset",Vector3(x,2.22,z),yaw)
	if room.name == "Living":
		frame.position.y = 2.36
		frame.scale = Vector3.ONE*0.84
	_box(frame,Vector3.ZERO,Vector3(0.86,0.47,0.052),dark_wood)
	_box(frame,Vector3(0,0,0.03),Vector3(0.8,0.41,0.014),paper)
	_oval(frame,Vector3(0.15,0.04,0.04),Vector3(0.21,0.21,0.014),colors[2])
	_oval(frame,Vector3(-0.11,-0.09,0.046),Vector3(0.53,0.2,0.02),colors[1])


func _counter(title: String, x: float, z: float, width: float, yaw: float) -> Node3D:
	var base := _object(title,x,z,width,0.61,0.92,yaw)
	_box(base,Vector3(0,0.041,0),Vector3(width-0.032,0.082,0.49),dark_wood)
	_case(base,width,0.082,0.86,0.558,green,[] if title in ["KitchenSink","Vanity"] else [0.428])
	_box(base,Vector3(0,0.89,0),Vector3(width,0.06,0.68),paper,0.012)
	if title in ["KitchenSink","Vanity"]:
		# Waste trap and hot/cold supply pipes stay inside the cabinet when opened.
		_round(base,Vector3(0,0.654,0),0.038,0.392,paper)
		_round(base,Vector3(0,0.47,-0.118),0.038,0.253,paper).rotation.x = SIDE
		for side in [-1,1]:
			_round(base,Vector3(side*0.14,0.597,-0.17),0.017,0.47,brass)
			_door(base,"cupboard",Vector3(side*(width/2-0.012),0.472,0.302),width/2-0.017,0.755,side,green)
		_linen(base,Vector3(0.267,0.117,0.04),colors[1])
		_bottles(base,Vector3(-0.31,0.117,0.089),3)
	else:
		for side in [-1,1]:
			for tier in 2:
				var tray := _drawer(base,Vector3(side*width/4,0.279+tier*0.36,0.301),width/2-0.012,0.348,0.46)
				if tier == 0:
					_linen(tray,Vector3(0,-0.14,-0.23),colors[1])
				else:
					for i in 3:
						_box(tray,Vector3((i-1)*0.088,-0.124,-0.24),Vector3(0.065,0.03,0.26),colors[i],0.013)
	return base


func _bottles(parent: Node3D, at: Vector3, count: int) -> void:
	for i in count:
		var bottle := _model(parent,"Bottle",at+Vector3.RIGHT*i*0.113)
		var h := 0.163+0.021*(i%3)
		_round(bottle,Vector3.UP*h/2,0.048,h,colors[i%6])
		_round(bottle,Vector3.UP*h,0.029,0.056,brass)
		_round(bottle,Vector3.UP*h*0.49,0.049,0.067,paper)


func _sink(x: float, z: float, yaw: float, bath := false) -> void:
	var unit := _counter("Vanity" if bath else "KitchenSink",x,z,1.1,yaw)
	var basin := _model(unit,"Basin",Vector3.UP*0.92)
	var pool := Water.new()
	pool.name = "Water"
	basin.add_child(pool)
	pool.build(player,true)
	_box(basin,Vector3.ZERO,Vector3(0.68,0.05,0.44),paper,0.02)
	for side in [-1,1]:
		_box(basin,Vector3(side*0.314,0.056,0),Vector3(0.052,0.092,0.44),paper,0.016)
		_box(basin,Vector3(0,0.056,side*0.194),Vector3(0.58,0.092,0.052),paper,0.016)
	_round(basin,Vector3(0,0.026,0),0.045,0.004,brass)
	for i in 6:
		_round(basin,Vector3(0.025*cos(i),0.029,0.025*sin(i)),0.006,0.003,plastic)
	var tap := _model(basin,"Tap",Vector3(0,0,-0.249))
	_round(tap,Vector3(0,0.16,0),0.026,0.32,brass)
	_round(tap,Vector3(0,0.31,0.125),0.026,0.27,brass).rotation.x = SIDE
	_round(tap,Vector3(0,0.28,0.249),0.034,0.085,brass)
	var lever := _box(tap,Vector3(0.083,0.153,0),Vector3(0.17,0.026,0.038),brass,0.008)
	Use.bind(basin,Vector3(0,0.14,0),Vector3(0.75,0.35,0.53),"tap",["Turn on","Turn off"],
		func(running: bool):
			lever.rotation.z = 0.6 if running else 0.0
			pool.run_tap(running))
	if bath:
		var mirror := _model(unit,"Mirror",Vector3(0,1.65,-0.28))
		_round(mirror,Vector3.ZERO,0.42,0.055,brass).rotation.x = SIDE
		_round(mirror,Vector3(0,0,0.032),0.38,0.02,_paint(-1,"a5cccd")).rotation.x = SIDE


func _kitchen() -> void:
	_window(-7.45,0,4.8,0.55,1.6,SIDE,green)
	_sink(-7.07,-0.55,SIDE)
	_counter("Prep",-7.07,-1.67,1.12,SIDE)
	var counter := _counter("Drawers",-7.07,1.55,1.04,SIDE)
	_plant(counter,Vector3(0.24,0.92,0),0.7)
	var stove := _object("Range",-7.07,0.51,0.99,0.64,0.93,SIDE)
	_case(stove,0.98,0.19,0.789,0.60,plastic,[])
	_box(stove,Vector3.UP*0.095,Vector3(0.976,0.19,0.616),paper,0.026)
	_box(stove,Vector3.UP*0.912,Vector3(0.98,0.033,0.64),plastic)
	for rack in [0.332,0.54]:
		for i in 10:
			_round(stove,Vector3((i-4.5)*0.083,rack,0),0.008,0.51,paper).rotation.x = SIDE
		for side in [-1,1]:
			_round(stove,Vector3(0,rack,side*0.242),0.011,0.89,paper).rotation.z = SIDE
			_box(stove,Vector3(side*0.428,rack-0.02,0),Vector3(0.049,0.021,0.53),brass)
	var oven := _model(stove,"OvenDoor",Vector3(0,0.203,0.343))
	for side in [-1,1]:
		_box(oven,Vector3(side*0.441,0.289,0),Vector3(0.088,0.578,0.056),paper,0.01)
		_box(oven,Vector3(0,0.289+side*0.235,0),Vector3(0.797,0.108,0.056),plastic)
	var glass := _box(oven,Vector3(0,0.289,0),Vector3(0.794,0.363,0.018),plastic)
	glass.material_override = preload("res://life_sim/glass.tres")
	_box(oven,Vector3(0,0.526,0.065),Vector3(0.77,0.036,0.045),brass,0.012)
	Use.bind(oven,Vector3.UP*0.289,Vector3(0.97,0.58,0.121),"oven",["Open","Close"],
		func(open: bool):
			var swing := oven.create_tween().set_trans(Tween.TRANS_SINE)
			swing.tween_property(oven,"rotation:x",SIDE if open else 0.0,0.35))
	var dials := _model(stove,"Controls",Vector3(0,0.843,0.32))
	_box(dials,Vector3(0,0,-0.058),Vector3(0.98,0.117,0.116),paper)
	for i in 4:
		var knob := _round(dials,Vector3((i-1.5)*0.19,0,0.019),0.043,0.041,plastic)
		knob.rotation.x = SIDE
		_box(knob,Vector3(0,0.023,-0.023),Vector3(0.009,0.012,0.031),brass)
	var burners := _model(stove,"Hob",Vector3.UP*0.94)
	for x in [-0.23,0.23]:
		for z in [-0.15,0.15]:
			_round(burners,Vector3(x,0,z),0.123,0.022,colors[3])
			_round(burners,Vector3(x,0.012,z),0.095,0.012,plastic)
	var pot := _model(burners,"Stockpot",Vector3(-0.23,0.02,-0.15))
	_round(pot,Vector3.UP*0.09,0.15,0.18,colors[0])
	_round(pot,Vector3.UP*0.19,0.16,0.025,brass)
	_round(pot,Vector3.UP*0.22,0.035,0.05,plastic)
	_box(pot,Vector3.UP*0.14,Vector3(0.4,0.03,0.046),plastic)
	var heat := OmniLight3D.new()
	heat.position = Vector3(0,0.71,0.12)
	heat.light_color = Color("ff762c")
	heat.omni_range = 1.1
	heat.hide()
	stove.add_child(heat)
	var pilot := _oval(dials,Vector3(0,0,0.026),Vector3.ONE*0.031,plastic)
	Use.bind(dials,Vector3.ZERO,Vector3(0.964,0.114,0.124),"oven",["Heat","Turn off"],
		func(on: bool):
			heat.visible = on
			pilot.material_override = colors[0] if on else plastic)
	Use.bind(burners,Vector3.UP*0.05,Vector3(0.97,0.17,0.64),"hob",["Turn on","Turn off"],
		func(on: bool):
			for ring in burners.get_children():
				if ring is MeshInstance3D and ring.position.y == 0:
					ring.material_override = colors[0] if on else colors[3])
	var fridge := _object("Refrigerator",-3.58,-1.99,0.86,0.75,1.96)
	_case(fridge,0.86,0.035,1.96,0.646,paper,[0.47,0.92,1.37,1.67])
	for y in [0.49,0.94,1.39]:
		_bottles(fridge,Vector3(-0.296,y,0.043),3)
		for i in 3:
			_round(fridge,Vector3(0.19,y+0.022+i*0.044,0.036),0.134,0.044,paper,0.74)
	_box(fridge,Vector3(0,0.275,0.08),Vector3(0.72,0.34,0.418),colors[1],0.033)
	_box(fridge,Vector3(0,1.798,0.03),Vector3(0.55,0.208,0.37),fabric,0.023)
	var door := _door(fridge,"fridge",Vector3(0.42,0.994,0.396),0.84,1.92,1,paper)
	for y in [-0.55,-0.1,0.35]:
		_box(door,Vector3(-0.42,y,-0.077),Vector3(0.71,0.027,0.114),paper)
		_box(door,Vector3(-0.42,y+0.046,-0.129),Vector3(0.71,0.096,0.017),colors[1])
	_box(door,Vector3(-0.72,0.1,0.06),Vector3(0.045,0.63,0.062),brass,0.02)
	_rug(-6.14,0,0.55,2.1,0,colors[1])
	_table(-4.48,1.74,PI,false)
	_chair(-4.48,1.02,0)
	_picture(-5.52,2.4,PI)


func _laundry() -> void:
	for i in 2:
		var title := "washer" if i == 0 else "dryer"
		var machine := _object(title,-6.59+i*0.87,-4.91,0.83,0.74,1.02)
		_case(machine,0.83,0,1.02,0.706,paper,[])
		_box(machine,Vector3(0,0.891,0.326),Vector3(0.766,0.188,0.074),paper,0.018)
		_box(machine,Vector3(0,0.088,0.326),Vector3(0.766,0.176,0.074),paper,0.018)
		var basket := _model(machine,"Drum",Vector3(0,0.46,0))
		_round(basket,Vector3(0,0,-0.294),0.298,0.026,plastic).rotation.x = SIDE
		for j in 32:
			var angle := j*TAU/32
			var strip := Vector3(sin(angle),cos(angle),0)
			_box(basket,strip*0.293,Vector3(0.061,0.023,0.596),colors[3],0.004).rotation.z = -angle
			if j%8==0:
				_box(basket,strip*0.267,Vector3(0.04,0.041,0.546),paper,0.009).rotation.z = -angle
		for side in [-1,1]:
			_box(machine,Vector3(side*0.345,0.481,0.329),Vector3(0.077,0.626,0.069),paper)
		for section in 23:
			var angle := section*TAU/23
			var edge := Vector3(sin(angle),cos(angle),0)*0.282
			_box(machine,Vector3(0,0.46,0.358)+edge,Vector3(0.083,0.045,0.034),plastic,0.006).rotation.z = -angle
		_box(machine,Vector3(0,0.89,0.37),Vector3(0.78,0.17,0.026),colors[1])
		_round(machine,Vector3(-0.27,0.89,0.4),0.058,0.044,brass).rotation.x = SIDE
		var drum := _model(machine,"Door",Vector3(-0.314,0.46,0.417))
		var ring := TorusMesh.new()
		ring.inner_radius = 0.24
		ring.outer_radius = 0.317
		_part(drum,ring,Vector3(0.314,0,0),colors[3]).rotation.x = SIDE
		var port := _round(drum,Vector3(0.314,0,0.012),0.248,0.014,paper)
		port.rotation.x = SIDE
		port.material_override = preload("res://life_sim/glass.tres")
		_box(drum,Vector3(0.559,0,0.046),Vector3(0.049,0.17,0.042),paper,0.016)
		Use.bind(drum,Vector3(0.314,0,0),Vector3(0.61,0.63,0.098),title+" door",["Open","Close"],
			func(open: bool):
				if drum.get_meta("locked",false):
					return "Stop the cycle first"
				drum.rotation.y = -SIDE if open else 0.0
				return true)
		var cycle := _model(machine,"Controls",Vector3(0,0.89,0.4))
		var spinner := _model(cycle,"Dial",Vector3(-0.27,0,0.031))
		_box(spinner,Vector3(0,0.029,0),Vector3(0.012,0.046,0.009),plastic)
		var motion := spinner.create_tween().set_loops()
		motion.tween_property(spinner,"rotation:z",TAU,2.0).from(0.0)
		motion.pause()
		var rotation := basket.create_tween().set_loops()
		rotation.tween_property(basket,"rotation:z",TAU,1.62).from(0.0)
		rotation.pause()
		var display := _box(cycle,Vector3(0.17,0,0),Vector3(0.3,0.093,0.035),plastic)
		Use.bind(cycle,Vector3.ZERO,Vector3(0.8,0.17,0.105),title,["Start","Stop"],
			func(run: bool):
				if run and drum.get_meta("active"):
					return "Close the door first"
				if run:
					motion.play()
					rotation.play()
				else:
					motion.pause()
					rotation.pause()
				display.material_override = colors[2] if run else plastic
				drum.set_meta("locked",run)
				return true)
	_window(-7.45,-3.9,2.8,-0.1,1.15,SIDE,fabric)
	var bench := _counter("FoldingBench",-3.39,-4,1.93,-SIDE)
	for i in 3:
		_box(bench,Vector3(0.43,0.97+i*0.092,0),Vector3(0.55,0.094,0.39),colors[i],0.04)
	_basket(-6.98,-3.06)
	_rug(-6.15,-4.08,1.92,0.6,0,colors[2])


func _basket(x: float, z: float) -> void:
	var hamper := _object("Hamper",x,z,0.49,0.46,0.60)
	_round(hamper,Vector3.UP*0.27,0.26,0.54,timber,0.76)
	for y in [0.12,0.32,0.52]:
		_round(hamper,Vector3.UP*y,0.21+y*0.11,0.025,dark_wood)
	_oval(hamper,Vector3.UP*0.54,Vector3(0.46,0.17,0.45),fabric)


func _entry() -> void:
	_rug(6.12,0.64,5.45,1.06,0,green)
	var bench := _object("ShoeBench",4.28,2.14,1.52,0.44,0.54,PI)
	_legs(bench,0.65,0.15,0.4)
	_box(bench,Vector3.UP*0.41,Vector3(1.52,0.075,0.44),timber,0.015)
	_box(bench,Vector3.UP*0.49,Vector3(1.5,0.1,0.43),green,0.04)
	_seat(bench,1.51)
	var rail := _model(room,"PegRail",Vector3(4.28,1.63,2.35))
	_box(rail,Vector3.ZERO,Vector3(1.45,0.13,0.08),timber)
	for i in 5:
		_oval(rail,Vector3((i-2)*0.29,0,-0.08),Vector3(0.067,0.065,0.14),brass)
	var console := _counter("HallCabinet",8.36,2.03,1.32,PI)
	_plant(console,Vector3(0.28,0.92,0),1.15)
	_picture(8.36,2.4,PI)


func _solid(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = FLOOR
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	hit.shape = shape
	body.position = at
	body.add_child(hit)
	parent.add_child(body)


func _duck(water: Water) -> void:
	var duck := RigidBody3D.new()
	duck.name = "RubberDuck"
	duck.position = Vector3(0.09,0.45,-0.29)
	duck.mass = 0.18
	duck.collision_layer = 32
	duck.collision_mask = FLOOR|8
	duck.axis_lock_angular_x = true
	duck.axis_lock_angular_z = true
	duck.can_sleep = false
	var shape := SphereShape3D.new()
	shape.radius = 0.078
	var hit := CollisionShape3D.new()
	hit.shape = shape
	duck.add_child(hit)
	water.add_child(duck)
	water.float_body = duck
	_oval(duck,Vector3.ZERO,Vector3(0.153,0.14,0.185),colors[2])
	_oval(duck,Vector3(0,0.079,0.042),Vector3.ONE*0.122,colors[2])
	_oval(duck,Vector3(0,0.068,0.101),Vector3(0.082,0.042,0.069),colors[0])
	for side in [-1,1]:
		_oval(duck,Vector3(0.038*side,0.095,0.083),Vector3.ONE*0.018,plastic)
		_oval(duck,Vector3(0.068*side,0.01,-0.015),Vector3(0.043,0.068,0.115),brass)
	Use.bind(duck,Vector3.UP*0.049,Vector3(0.18,0.21,0.225),"duck",["Push","Push"],
		func(_used: bool):
			var forward := -player.get_viewport().get_camera_3d().global_basis.z
			duck.apply_central_impulse((Vector3(forward.x,0,forward.z).normalized()+Vector3.UP*0.36)*0.16))


func _bathroom() -> void:
	_sink(3.23,-2.18,SIDE,true)
	_window(4.35,-4.75,2.9,0,1.45,0,fabric)
	_basket(3.26,-1.32)
	_rug(4.77,-3.51,0.62,1.62,0,colors[1])
	var wc := _object("Toilet",3.37,-3.68,0.59,0.89,0.52,SIDE)
	_footprint(wc,Vector3(0,0,-0.28),Vector2(0.55,0.27),1.0)
	_box(wc,Vector3(0,0.54,-0.28),Vector3(0.55,0.92,0.27),paper,0.06)
	_round(wc,Vector3(0,0.99,-0.28),0.052,0.027,brass)
	_oval(wc,Vector3(0,0.24,0.08),Vector3(0.49,0.51,0.66),paper)
	_oval(wc,Vector3(0,0.46,0.08),Vector3(0.41,0.04,0.54),colors[1])
	var lid := _model(wc,"Lid",Vector3(0,0.49,-0.19))
	_oval(lid,Vector3(0,0,0.27),Vector3(0.52,0.064,0.63),paper)
	Use.bind(lid,Vector3(0,0,0.27),Vector3(0.51,0.09,0.61),"lid",["Lift","Lower"],
		func(up: bool): lid.rotation.x = -SIDE if up else 0.0)
	var bath := _model(room,"Bathtub",Vector3(5.33,0,-3.59))
	_box(bath,Vector3.UP*0.05,Vector3(0.87,0.1,2.05),paper,0.035)
	_solid(bath,Vector3.UP*0.05,Vector3(0.87,0.1,2.05))
	for side in [-1,1]:
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			var at: Vector3 = Vector3.UP*0.312 + axis*side*(0.399 if axis.x else 0.986)
			var size := Vector3(0.073,0.458,2.05) if axis.x else Vector3(0.725,0.458,0.078)
			_box(bath,at,size,paper,0.026)
			_solid(bath,at,size)
			_box(bath,at+Vector3.UP*0.227,size*Vector3(1,0.11,1),paper,0.017)
	var water := Water.new()
	water.name = "BathWater"
	bath.add_child(water)
	water.build(player)
	var faucet := _model(bath,"Mixer",Vector3(0,0.71,-0.855))
	_round(faucet,Vector3(0,0,0.073),0.036,0.242,brass).rotation.x = SIDE
	_round(faucet,Vector3(0,-0.045,0.144),0.038,0.10,brass)
	for side in [-1,1]:
		_round(faucet,Vector3(side*0.147,0,0),0.051,0.117,brass).rotation.x = SIDE
		_round(faucet,Vector3(side*0.147,0,0.06),0.033,0.016,colors[0 if side == -1 else 1]).rotation.x = SIDE
	Use.bind(faucet,Vector3(0,0,0.072),Vector3(0.486,0.26,0.32),"bath tap",["Turn on","Turn off"],water.run_tap)
	var drain := _model(bath,"Drain",Vector3(0,0.54,0.976))
	_round(bath,Vector3(0,0.102,0.774),0.044,0.009,plastic)
	_round(drain,Vector3.ZERO,0.043,0.026,brass)
	_box(drain,Vector3.UP*0.028,Vector3(0.069,0.037,0.015),brass)
	Use.bind(drain,Vector3.UP*0.04,Vector3(0.26,0.16,0.168),"drain",["Open","Seal"],
		func(open: bool):
			water.unplugged = open
			drain.rotation.y = SIDE if open else 0.0)
	_duck(water)
	# A rim target stays available with the tub completely drained.
	var rail := _model(bath,"StepRail",Vector3(-0.396,0.563,-0.117))
	for side in [-1,1]:
		_round(rail,Vector3(0,0.046,side*0.232),0.018,0.092,brass)
	_round(rail,Vector3.UP*0.089,0.019,0.497,brass).rotation.x = SIDE
	water.handhold = rail
	Use.bind(rail,Vector3.UP*0.066,Vector3(0.12,0.164,0.577),"bath",["Step into","Step out of"],water.step)
	var shower := _model(bath,"Shower",Vector3(0,0,-0.94))
	_round(shower,Vector3.UP*1.36,0.023,1.68,brass)
	_round(shower,Vector3(0,2.18,0.17),0.023,0.36,brass).rotation.x = SIDE
	_round(shower,Vector3(0,2.14,0.35),0.11,0.071,brass,1.38)
	_round(shower,Vector3(0,1.04,0.056),0.082,0.09,brass).rotation.x = SIDE
	Use.bind(shower,Vector3(0,1.43,0.16),Vector3(0.48,1.45,0.49),"shower",["Turn on","Turn off"],
		func(on: bool):
			water.shower = on
			water.spray.visible = on)
	var curtain := _model(bath,"ShowerCurtain",Vector3(-0.397,1.44,0.99))
	_round(bath,Vector3(-0.397,2.34,0),0.022,2.05,brass).rotation.x = SIDE
	var rings := TorusMesh.new()
	rings.inner_radius = 0.042
	rings.outer_radius = 0.053
	for i in 12:
		_part(curtain,rings,Vector3(0,0.891,-0.083-i*0.164),brass).rotation.x = SIDE
		_box(curtain,Vector3(0.023*(i%2),0,-0.083-i*0.164),Vector3(0.051,1.78,0.165),fabric,0.026)
	Use.bind(curtain,Vector3(0,0,-0.98),Vector3(0.11,1.8,1.96),"curtain",["Draw","Pull back"],
		func(closed: bool): curtain.scale.z = 1.0 if closed else 0.22)
	curtain.scale.z = 0.22


func _table(x: float, z: float, yaw: float, desk: bool) -> Node3D:
	var table := _object("Desk" if desk else "Table",x,z,1.54,0.73,0.784,yaw)
	_legs(table,0.67,0.27,0.73)
	_box(table,Vector3.UP*0.75,Vector3(1.55,0.068,0.74),timber,0.02)
	if not desk:
		_mug(table,Vector3(0.41,0.79,-0.15),colors[0],0.3)
		_plant(table,Vector3(-0.4,0.79,0),0.8)
	return table


func _seat(model: Node3D, width: float) -> void:
	Use.bind(model,Vector3.UP*0.51,Vector3(width,0.98,0.52),"",["Sit down","Sit down"],
		func(_used: bool): seated.emit(model))


func _chair(x: float, z: float, yaw: float) -> void:
	var chair := _object("Chair",x,z,0.53,0.51,0.492,yaw)
	_footprint(chair,Vector3(0,0,-0.22),Vector2(0.52,0.075),0.98)
	_seat(chair,0.54)
	_legs(chair,0.21,0.18,0.44)
	_box(chair,Vector3.UP*0.45,Vector3(0.54,0.084,0.52),timber,0.02)
	_box(chair,Vector3(0,0.71,-0.22),Vector3(0.52,0.54,0.075),green,0.03)


func _bedroom(june: bool) -> void:
	var x := 7.8 if june else 11.8
	var z := -2.8 if june else 0.25
	var back := -4.7 if june else -1.9
	var cover := _paint(KNIT,"fdb9bc" if june else "89c8ed")
	var dye := colors[6] if june else colors[3]
	_window(x,back-0.05,3.8 if june else 4.0,-0.64,1.75,0,dye)
	_rug(x,z+0.32,1.32,2.6,0,dye)
	var bed := _object("Bed",x+0.98,back+1.14,1.46,2.18,0.61)
	_footprint(bed,Vector3(0,0,-1.04),Vector2(1.48,0.088),1.24)
	_legs(bed,0.61,0.91,0.26)
	_box(bed,Vector3.UP*0.28,Vector3(1.46,0.21,2.18),timber,0.035)
	_box(bed,Vector3(0,0.65,-1.04),Vector3(1.48,1.18,0.088),timber,0.04)
	_box(bed,Vector3.UP*0.48,Vector3(1.43,0.26,2.1),paper,0.1)
	var quilt := _model(bed,"Quilt",Vector3(0,0.61,0.26))
	_footprint(quilt,Vector3.ZERO,Vector2(1.48,1.65),0.085)
	_box(quilt,Vector3.ZERO,Vector3(1.48,0.17,1.65),cover,0.078)
	_box(quilt,Vector3(0,0.067,-0.62),Vector3(1.51,0.073,0.25),dye,0.033)
	for side in [-1,1]:
		_box(bed,Vector3(side*0.35,0.7,-0.74),Vector3(0.65,0.2,0.45),paper,0.091).rotation.x = 0.22
	Use.bind(bed,Vector3.UP*0.42,Vector3(1.49,0.86,2.21),"quilt",["Fold back","Straighten"],
		func(fold: bool):
			quilt.scale.z = 0.44 if fold else 1.0
			quilt.position.z = 0.72 if fold else 0.26)
	var night := _object("Nightstand",x-0.12,back+0.37,0.6,0.54,0.66)
	_case(night,0.6,0.06,0.66,0.494,timber,[0.305])
	var tray := _drawer(night,Vector3(0,0.481,0.27),0.553,0.294,0.431)
	_box(tray,Vector3(0,-0.086,-0.18),Vector3(0.171,0.053,0.232),dye,0.014)
	_books(night,Vector3(-0.16,0.095,0),6,0.057,0.19)
	var lamp := _model(night,"BedsideLamp",Vector3.UP*0.66)
	_round(lamp,Vector3.UP*0.03,0.13,0.06,brass)
	_round(lamp,Vector3.UP*0.2,0.024,0.4,brass)
	_round(lamp,Vector3.UP*0.41,0.14,0.23,paper,1.34)
	var bulb := OmniLight3D.new()
	bulb.light_color = Color("ffbf7e")
	bulb.position.y = 0.39
	bulb.omni_range = 2.3
	bulb.hide()
	lamp.add_child(bulb)
	Use.bind(lamp,Vector3.UP*0.29,Vector3(0.36,0.58,0.36),"lamp",["Turn on","Turn off"],bulb.set_visible)
	var desk := _table(x-1.42,back+1.03,SIDE,true)
	_chair(x-0.82,back+1.03,-SIDE)
	if june:
		var sketch := _model(desk,"Sketchbook",Vector3(0,0.8,0.07),-0.17)
		_box(sketch,Vector3.ZERO,Vector3(0.48,0.04,0.32),pages,0.01)
		_box(sketch,Vector3.UP*0.021,Vector3(0.49,0.01,0.33),dye)
		_mug(desk,Vector3(0.48,0.79,-0.12),paper,0.64)
		_plant(desk,Vector3(-0.47,0.79,-0.14),0.74)
	else:
		var pc := _model(desk,"Computer",Vector3(0,0.79,-0.15))
		_box(pc,Vector3.UP*0.11,Vector3(0.16,0.22,0.09),plastic)
		_box(pc,Vector3.UP*0.37,Vector3(0.83,0.49,0.067),plastic,0.023)
		var screen := _box(pc,Vector3(0,0.37,0.04),Vector3(0.78,0.44,0.014),_paint(GLASS))
		_box(desk,Vector3(0,0.805,0.18),Vector3(0.46,0.038,0.16),paper,0.015)
		Use.bind(pc,Vector3.UP*0.36,Vector3(0.84,0.52,0.095),"computer",["Turn on","Turn off"],
			func(on: bool): screen.material_override = colors[1] if on else _paint(GLASS))
	var wardrobe := _object("Wardrobe",x+1.48,z+1.19,1.21,0.6,2.17,-SIDE)
	_case(wardrobe,1.2,0.06,2.1,0.55,timber,[0.46,1.73])
	_box(wardrobe,Vector3.UP*0.04,Vector3(1.14,0.08,0.47),dark_wood)
	_box(wardrobe,Vector3.UP*2.135,Vector3(1.25,0.07,0.612),timber,0.014)
	_round(wardrobe,Vector3(0,1.58,0),0.017,1.13,brass).rotation.z = SIDE
	for i in 5:
		var hanger := _model(wardrobe,"Shirt",Vector3((i-2)*0.196,1.58,0))
		_round(hanger,Vector3.DOWN*0.042,0.008,0.118,brass)
		var cloth := colors[(i+int(june)*2)%colors.size()]
		for side in [-1,1]:
			_box(hanger,Vector3(0,-0.133,side*0.101),Vector3(0.025,0.02,0.226),timber).rotation.x = side*0.35
			_box(hanger,Vector3(0,-0.267,side*0.172),Vector3(0.103,0.251,0.114),cloth,0.038).rotation.x = -side*0.31
		_box(hanger,Vector3.DOWN*0.49,Vector3(0.12,0.72,0.334),cloth,0.05)
		_box(hanger,Vector3.DOWN*0.142,Vector3(0.142,0.065,0.134),paper,0.026)
	for side in [-1,1]:
		_linen(wardrobe,Vector3(side*0.245,1.748,0.01),dye if side == 1 else fabric)
		_door(wardrobe,"wardrobe",Vector3(side*0.59,1.064,0.303),0.584,1.99,side,timber)
		var shoe := _model(wardrobe,"Slipper",Vector3(0.237+side*0.079,0.135,0.05))
		_oval(shoe,Vector3.ZERO,Vector3(0.134,0.071,0.27),dye)
		_oval(shoe,Vector3(0,0.038,0.046),Vector3(0.128,0.088,0.16),fabric)
	_box(wardrobe,Vector3(-0.251,0.225,0),Vector3(0.416,0.258,0.384),green,0.03)
	_box(wardrobe,Vector3(-0.251,0.36,0),Vector3(0.43,0.045,0.399),paper,0.01)
	_picture(x+0.86,back,0)
