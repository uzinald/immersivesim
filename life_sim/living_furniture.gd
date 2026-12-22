extends Node3D

## Small closed meshes with UVs and a separate walking footprint for each piece.
## Y is up. The local front of every piece faces +Z.
const Action = preload("res://life_sim/interaction.gd")
const FURNITURE_LAYER := 1
const WALL_LAYER := 2
const PAINT = preload("res://life_sim/living_furniture.gdshader")
const GLOBE := Vector3(1.895,1.559,-2.085)
const SOFA_SEAT_Z := 0.259
const SWATCHES = preload("res://life_sim/draft_art/living_materials.png")
const DETAILS = preload("res://life_sim/draft_art/living_walls.png")
enum { OAK, WALNUT, SAGE, LEAVES, KNIT, PORCELAIN, PAGES, GLASS }

var finishes := {}
var timber: ShaderMaterial
var dark_wood: ShaderMaterial
var brass: ShaderMaterial
var plastic: ShaderMaterial
var pages: ShaderMaterial
var leaf: ShaderMaterial
var green: ShaderMaterial
var fabric: ShaderMaterial
var paper: ShaderMaterial
var colors: Array[ShaderMaterial] = []
var globe_mesh: MeshInstance3D


func prepare_finishes() -> void:
	timber = _paint(OAK,"ffeecf")
	dark_wood = _paint(WALNUT,"e5c09e")
	brass = _paint(-1,"ffbd60")
	plastic = _paint(-1,"393337")
	pages = _paint(PAGES)
	leaf = _paint(-1,"789645")
	green = _paint(SAGE,"c5ccba")
	fabric = _paint(SAGE,"f0f4e2")
	paper = _paint(-1,"ffedcb")
	for tone in ["b6563a","6f9388","edb159","45636a","e5cdb2","75804d","db8462"]:
		colors.append(_paint(-1,tone))


func build() -> void:
	prepare_finishes()
	_sofa()
	_coffee_table()
	_entertainment()
	_bookcase()
	_wall_shelves()
	_lamp()
	_side_tables()


func _paint(tile: int, tint := "ffffff") -> ShaderMaterial:
	var key := str(tile)+tint
	if not finishes.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = PAINT
		mat.set_shader_parameter("swatches",SWATCHES)
		mat.set_shader_parameter("details",DETAILS)
		mat.set_shader_parameter("tile",tile)
		mat.set_shader_parameter("metal",tint=="ffbd60")
		mat.set_shader_parameter("dye",Color(tint))
		finishes[key] = mat
	return finishes[key]


func _footprint(parent: Node3D, center: Vector3, size: Vector2, height: float, layer := FURNITURE_LAYER) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var hit := CollisionShape3D.new()
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(size.x,height,size.y)
	hit.shape = bounds
	body.position = center + Vector3.UP*bounds.size.y*0.5
	body.add_child(hit)
	parent.add_child(body)


func _piece(title: String, center: Vector3, width: float, depth: float, height: float, yaw := 0.0) -> Node3D:
	var piece := Node3D.new()
	piece.name = title
	piece.position = center
	piece.rotation.y = yaw
	add_child(piece)
	if width > 0:
		_footprint(piece,Vector3.ZERO,Vector2(width,depth),height)
	return piece


func _part(parent: Node3D, geo: PrimitiveMesh, at: Vector3, mat: ShaderMaterial) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = geo
	item.material_override = mat
	item.position = at
	parent.add_child(item)
	return item


func _box(parent: Node3D, at: Vector3, size: Vector3, mat: ShaderMaterial, bevel := 0.0,
		print_rect := Rect2()) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	if bevel > 0:
		# Even segment counts include a center line. Sample the small rounded ends too.
		box.subdivide_width = 11
		box.subdivide_height = 11
		box.subdivide_depth = 11
	var item := _part(parent,box,at,mat)
	var half := size*0.5
	item.set_instance_shader_parameter("box",Vector4(half.x,half.y,half.z,minf(bevel,half[half.min_axis_index()])))
	if print_rect.has_area():
		var uv := print_rect.position/Vector2(DETAILS.get_size())
		var span := print_rect.size/Vector2(DETAILS.get_size())
		item.set_instance_shader_parameter("front",Vector4(uv.x,uv.y,span.x,span.y))
	return item


func _round(parent: Node3D, at: Vector3, radius: float, height: float, mat: ShaderMaterial,
		taper := 1.0) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.radial_segments = 48 if radius > 0.1 else 20
	shape.rings = 1
	shape.top_radius = radius
	shape.bottom_radius = radius*taper
	shape.height = height
	return _part(parent,shape,at,mat)


func _oval(parent: Node3D, at: Vector3, size: Vector3, mat: ShaderMaterial) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radial_segments = 24
	shape.rings = 12
	var item := _part(parent,shape,at,mat)
	item.scale = size
	return item


func _legs(parent: Node3D, x: float, z: float, height: float) -> void:
	for side in [-1,1]:
		for end in [-1,1]:
			_round(parent,Vector3(side*x,height/2,end*z),0.046,height,dark_wood,0.65)


# Dimensions include the structural panels. The front edge is at depth / 2.
func _case(unit: Node3D, width: float, low: float, high: float, depth: float,
		finish: ShaderMaterial, shelves: Array, thickness := 0.035) -> void:
	var mid := (low+high)/2
	var inner := width-thickness*2
	for side in [-1,1]:
		_box(unit,Vector3(side*(width-thickness)/2,mid,0),Vector3(thickness,high-low,depth),finish,0.005)
	_box(unit,Vector3(0,mid,(thickness-depth)/2),Vector3(inner,high-low,thickness),dark_wood)
	for y in [low+thickness/2,high-thickness/2]+shelves:
		_box(unit,Vector3(0,y,thickness/2),Vector3(inner,thickness,depth-thickness),finish,0.005)


func _door(parent: Node3D, title: String, pivot: Vector3, width: float, height: float,
		side: int, finish: ShaderMaterial, glazed := false) -> Node3D:
	var hinge := Node3D.new()
	hinge.name = "Panel"
	hinge.position = pivot
	parent.add_child(hinge,true)
	var center := Vector3(-side*width/2,0,0)
	var rail := minf(0.062,width*0.16)
	for edge in [-1,1]:
		_box(hinge,center+Vector3(edge*(width-rail)/2,0,0),Vector3(rail,height,0.042),finish,0.006)
		_box(hinge,center+Vector3(0,edge*(height-rail)/2,0),Vector3(width-2*rail,rail,0.042),finish,0.005)
		_round(hinge,Vector3(0,edge*height*0.34,0),0.012,0.071,brass)
	if not glazed:
		_box(hinge,center,Vector3(width-2*rail,height-2*rail,0.022),finish,0.006)
	else:
		var pane := _box(hinge,center,Vector3(width-2*rail,height-2*rail,0.007),paper)
		pane.material_override = preload("res://life_sim/glass.tres")
		_box(hinge,center,Vector3(width-2*rail,0.022,0.023),finish)
	_oval(hinge,Vector3(-side*(width-0.057),0,0.043),Vector3.ONE*0.052,brass)
	Action.bind(hinge,center,Vector3(width,height,0.088),title,["Open","Close"],
		func(open: bool):
			if hinge.has_meta("moving"):
				return false
			hinge.set_meta("moving",true)
			var swing := hinge.create_tween().set_trans(Tween.TRANS_SINE)
			swing.tween_property(hinge,"rotation:y",side*PI/2 if open else 0.0,0.32)
			swing.tween_callback(hinge.remove_meta.bind("moving"))
			return true)
	return hinge


func _drawer(unit: Node3D, at: Vector3, width: float, height: float, depth: float) -> Node3D:
	var tray := Node3D.new()
	tray.name = "Drawer"
	tray.position = at
	unit.add_child(tray,true)
	_box(tray,Vector3.ZERO,Vector3(width,height,0.035),timber,0.01)
	_box(tray,Vector3(0,-height/2+0.025,-depth/2),Vector3(width-0.044,0.017,depth),dark_wood)
	for side in [-1,1]:
		_box(tray,Vector3(side*(width/2-0.03),0,-depth/2),Vector3(0.016,height-0.04,depth),timber)
	_box(tray,Vector3(0,0,-depth),Vector3(width-0.06,height-0.04,0.018),timber)
	_oval(tray,Vector3(0,0,0.041),Vector3.ONE*0.05,brass)
	Action.bind(tray,Vector3.ZERO,Vector3(width,height,0.09),"drawer",["Open","Close"],
		func(open: bool):
			var slide := tray.create_tween().set_trans(Tween.TRANS_SINE)
			slide.tween_property(tray,"position:z",at.z+depth*0.84 if open else at.z,0.25))
	return tray


func _linen(unit: Node3D, at: Vector3, tint: ShaderMaterial) -> void:
	var pile := Node3D.new()
	pile.name = "FoldedLinen"
	pile.position = at
	unit.add_child(pile,true)
	for i in 3:
		_box(pile,Vector3(0,i*0.054+0.027,0),Vector3(0.29,0.054,0.274),paper if i==1 else tint,0.024)


func _sofa() -> void:
	var seat := _piece("Sofa",Vector3(0,0,-1.916),2.84,0.79,0.57)
	_footprint(seat,Vector3(0,0,-0.214),Vector2(3.25,0.46),1.09)
	for side in [-1,1]:
		_footprint(seat,Vector3(1.56*side,0,-0.022),Vector2(0.31,0.84),0.98)
	_legs(seat,1.52,0.30,0.15)
	_box(seat,Vector3(0,0.232,-0.024),Vector3(3.32,0.25,0.825),green,0.067)
	_box(seat,Vector3(0,0.652,-0.324),Vector3(3.25,0.794,0.24),green,0.102)
	for i in [-1,0,1]:
		_box(seat,Vector3(0.928*i,0.465,0.18),Vector3(0.923,0.21,0.44),fabric,0.09)
		for sign_x in [-1,1]:
			for sign_y in [-1,1]:
				var button := Vector3(0.928*i+sign_x*0.238,0.83+sign_y*0.12,0.038-sign_y*0.016)
				_oval(seat,button,Vector3(0.041,0.041,0.022),green)
		var back := _box(seat,Vector3(0.928*i,0.832,-0.073),Vector3(0.923,0.52,0.218),fabric,0.12)
		back.rotation.x = -0.13
	for side in [-1,1]:
		_box(seat,Vector3(1.561*side,0.454,-0.022),Vector3(0.275,0.674,0.84),fabric,0.144)
		_round(seat,Vector3(1.56*side,0.824,-0.022),0.158,0.821,green).rotation.x = PI/2
	# A folded blanket wraps over the back and the front of the seat.
	var throw := Node3D.new()
	throw.set_meta("seat_index",0)
	seat.add_child(throw)
	var knit := _paint(KNIT)
	_box(throw,Vector3(-1.15,0.862,0.079),Vector3(0.47,0.623,0.13),knit,0.05).rotation.x = -0.28
	_box(throw,Vector3(-1.15,0.596,0.232),Vector3(0.47,0.047,0.41),knit,0.02)
	_box(throw,Vector3(-1.15,0.412,0.458),Vector3(0.47,0.357,0.055),knit,0.022)
	for i in 14:
		_round(throw,Vector3(-1.367+i*0.033,0.212,0.462),0.008,0.082,colors[0])
	var cushion := _box(seat,Vector3(-0.958,0.848,0.264),Vector3(0.465,0.455,0.208),_paint(LEAVES),0.098)
	cushion.set_meta("seat_index",0)
	cushion.rotation = Vector3(-0.27,0.19,0.2)
	var ochre := _box(seat,Vector3(1.096,0.85,0.195),Vector3(0.51,0.495,0.246),colors[2],0.11)
	ochre.rotation = Vector3(-0.26,-0.27,-0.19)
	ochre.set_meta("seat_index",2)
	var small := _box(seat,Vector3(0.689,0.786,0.30),Vector3(0.41,0.394,0.18),_paint(LEAVES),0.088)
	small.rotation = Vector3(-0.32,-0.1,-0.17)
	small.set_meta("seat_index",2)


func _coffee_table() -> void:
	var table := _piece("CoffeeTable",Vector3(-0.13,0,-0.04),1.41,0.78,0.459)
	_legs(table,0.47,0.22,0.389)
	_round(table,Vector3(0,0.385,0),0.71,0.078,dark_wood).scale.z = 0.558
	_round(table,Vector3(0,0.430,0),0.72,0.046,timber,0.985).scale.z = 0.562
	_round(table,Vector3(0,0.455,0),0.695,0.008,timber).scale.z = 0.562
	_mug(table,Vector3(-0.104,0.46,-0.15),_paint(PORCELAIN),0.23)
	_mug(table,Vector3(0.408,0.46,0.015),colors[6],2.84)
	var stack := Node3D.new()
	stack.name = "Books"
	table.add_child(stack)
	stack.position = Vector3(-0.394,0.46,0.015)
	stack.rotation.y = -0.22
	for i in 2:
		var y: float = i*0.052
		var cover: ShaderMaterial = colors[0 if i==0 else 5]
		_box(stack,Vector3(0,y+0.024,0),Vector3(0.263,0.042,0.187),pages)
		_box(stack,Vector3(-0.133,y+0.026,0),Vector3(0.013,0.05,0.202),cover)
		for side in [0.004,0.048]:
			_box(stack,Vector3(0,y+side,0),Vector3(0.278,0.008,0.201),cover)
	_box(stack,Vector3(0,0.119,0),Vector3(0.15,0.031,0.063),plastic,0.012)
	for x in 6:
		for z in 3:
			_round(stack,Vector3(-0.052+x*0.021,0.137,-0.017+z*0.017),0.005,0.007,
					colors[0] if x==0 and z==0 else _paint(-1,"807674"))
	var tray := Vector3(0.102,0.466,0.082)
	_round(table,tray,0.164,0.021,paper,0.84)
	_round(table,tray+Vector3.UP*0.011,0.144,0.005,colors[4])
	for side in [-1,1]:
		for i in 5:
			var t: int = i-2
			var part := _oval(table,tray+Vector3(0.039*t,0.046,side*(0.06-0.008*t*t)),
				Vector3(0.076,0.098,0.115)*(1-0.16*abs(t)),_paint(OAK,"ffbf73"))
			part.rotation.y = side*t*0.33


func _mug(parent: Node3D, base: Vector3, finish: ShaderMaterial, angle: float) -> void:
	var cup := Node3D.new()
	cup.name = "Mug"
	parent.add_child(cup,true)
	cup.position = base
	cup.rotation.y = angle
	_round(cup,Vector3.UP*0.077,0.081,0.154,finish,0.83)
	_round(cup,Vector3.UP*0.155,0.081,0.005,paper)
	_round(cup,Vector3.UP*0.158,0.071,0.002,_paint(-1,"65321e"))
	var handle := TorusMesh.new()
	handle.inner_radius = 0.038
	handle.outer_radius = 0.055
	_part(cup,handle,Vector3(0.092,0.083,0),finish).rotation.x = PI/2


func _entertainment() -> void:
	var unit := _piece("MediaConsole",Vector3(-0.56,0,2.125),4.15,0.54,0.809,PI)
	_footprint(unit,Vector3(-0.34,0.809,-0.054),Vector2(2.08,0.14),1.26)
	_legs(unit,1.966,0.18,0.14)
	_box(unit,Vector3(0,0.48,-0.211),Vector3(4.08,0.59,0.031),dark_wood)
	for x in [-2.01,-1.20,0,1.20,2.01]:
		_box(unit,Vector3(x,0.464,0.022),Vector3(0.052,0.559,0.42),dark_wood)
	_box(unit,Vector3(0,0.48,0.016),Vector3(2.418,0.04,0.421),timber)
	for x in [-1.604,1.604]:
		_box(unit,Vector3(x,0.48,0.018),Vector3(0.757,0.032,0.41),timber)
		_box(unit,Vector3(x,0.287,0),Vector3(0.48,0.20,0.31),green,0.02)
		_books(unit,Vector3(x-0.26,0.496,0),8,0.064,0.24)
	# Real record sleeves, game boxes and controller in the two open bays.
	for bay in [-1,1]:
		_books(unit,Vector3(0.605*bay-0.506,0.184,0.029),18,0.059,0.275)
	for i in 3:
		_box(unit,Vector3(-0.53,0.535+0.076*i,0.044),Vector3(0.58,0.067,0.326),colors[i*2],0.012)
		_box(unit,Vector3(-0.53,0.535+0.076*i,0.21),Vector3(0.324,0.027,0.004),paper)
	_box(unit,Vector3(0.499,0.621,0.046),Vector3(0.271,0.107,0.142),paper,0.043)
	for side in [-1,1]:
		var grip := Vector3(0.499+side*0.126,0.601,0.054)
		_oval(unit,grip,Vector3(0.14,0.183,0.14),paper).rotation.z = side*0.52
		_oval(unit,grip+Vector3(-0.04*side,0.045,0.072),Vector3.ONE*0.056,plastic)
	_box(unit,Vector3(0,0.776,0),Vector3(4.17,0.065,0.55),timber,0.022)
	_box(unit,Vector3(0,0.156,0),Vector3(4.13,0.055,0.5),timber)
	for side in [-1,1]:
		_door(unit,"console",Vector3(1.982*side,0.464,0.256),0.759,0.551,side,timber)
		_speaker(unit,side*1.902)
	# Rear housing, feet, bezel and screen are separate solids.
	var tv := Vector3(0,1.47,-0.054)
	var television := Node3D.new()
	television.name = "Television"
	television.position.x = -0.34
	unit.add_child(television)
	for x in [-0.64,0.64]:
		_box(television,Vector3(tv.x+x,0.845,0),Vector3(0.064,0.073,0.32),plastic,0.018)
	_box(television,tv-Vector3.BACK*0.044,Vector3(1.18,0.74,0.123),plastic,0.04)
	_box(television,tv,Vector3(2.08,1.19,0.092),plastic,0.037)
	var screen := _box(television,tv+Vector3.BACK*0.048,Vector3(2.026,1.13,0.012),_paint(GLASS))
	_oval(television,tv+Vector3(0.94,-0.582,0.047),Vector3.ONE*0.013,colors[0])
	screen.name = "Screen"
	var turntable := Node3D.new()
	turntable.name = "RecordPlayer"
	unit.add_child(turntable)
	_box(turntable,Vector3(-1.47,0.871,0),Vector3(0.37,0.125,0.337),dark_wood,0.02)
	var disc := _round(turntable,Vector3(-1.482,0.934,0),0.152,0.024,plastic)
	disc.name = "Record"
	_box(disc,Vector3(0.08,0.014,0),Vector3(0.047,0.006,0.017),paper)
	_round(turntable,Vector3(-1.482,0.95,0),0.046,0.009,colors[0])
	_box(turntable,Vector3(-1.34,0.96,0.026),Vector3(0.018,0.018,0.195),brass).rotation.y = -0.4
	var radio := _box(unit,Vector3(1.044,0.948,0),Vector3(0.418,0.274,0.22),dark_wood,0.05,Rect2(1420,248,73,48))
	radio.name = "Radio"
	_books(unit,Vector3(1.31,0.809,-0.032),9,0.044,0.35)

	var hutch := _piece("Crockery",Vector3(2.14,0,2.155),1.02,0.475,2.38,PI)
	_legs(hutch,0.405,0.168,0.125)
	_case(hutch,0.99,0.125,2.317,0.404,dark_wood,[0.458,0.784,1.17,1.55,1.93])
	_box(hutch,Vector3(0,2.35,0),Vector3(1.04,0.066,0.48),timber,0.022)
	for i in 2:
		var drawer := _drawer(hutch,Vector3(0,0.308+i*0.317,0.223),0.942,0.298,0.349)
		_linen(drawer,Vector3(0,-0.113,-0.176),colors[i])
	for side in [-1,1]:
		_door(hutch,"china cabinet",Vector3(side*0.477,1.547,0.229),0.473,1.494,side,timber,true)
		for i in 3:
			var plates := Node3D.new()
			plates.name = "Dishes"
			plates.position = Vector3(side*0.216,0.802+i*0.38,0.015)
			hutch.add_child(plates,true)
			for j in 4:
				_round(plates,Vector3.UP*(0.013+0.027*j),0.14,0.025,paper,0.78)
			_mug(plates,Vector3.UP*0.108,colors[(i+side+2)%6],0.1*side)
		_plant(hutch,Vector3(0.207*side,1.948,0),0.53)


func _speaker(parent: Node3D, x: float) -> void:
	var unit := Node3D.new()
	unit.name = "Speaker"
	unit.position.x = x
	parent.add_child(unit,true)
	_box(unit,Vector3(0,1.019,0),Vector3(0.25,0.42,0.262),dark_wood,0.025)
	_box(unit,Vector3(0,1.019,0.128),Vector3(0.211,0.381,0.023),plastic,0.01)
	for r in [0.082,0.049]:
		var y := 0.948 if r>0.05 else 1.117
		_round(unit,Vector3(0,y,0.142),r,0.024,_paint(-1,"62504b")).rotation.x = PI/2
		_oval(unit,Vector3(0,y,0.158),Vector3(r,r,r*0.39),plastic)


func _books(unit: Node3D, at: Vector3, count: int, width: float, height: float) -> void:
	for i in count:
		var h: float = height * [0.98,0.83,0.91,1.0,0.8][i%5]
		var center := at + Vector3(i*width,h/2,(i%3)*0.005)
		var book := Node3D.new()
		book.name = "Book"
		book.position = center
		unit.add_child(book,true)
		_box(book,Vector3.ZERO,Vector3(width*0.98,h,0.21),colors[i%colors.size()])
		_box(book,Vector3(0,h*0.24,0.106),Vector3(width*0.92,h*0.045,0.003),paper)


func _bookcase() -> void:
	var unit := _piece("Bookcase",Vector3(-2.23,0,-2.178),0.79,0.412,2.0)
	_box(unit,Vector3(0,1,-0.175),Vector3(0.685,2,0.042),dark_wood)
	for x in [-0.37,0.37]:
		_box(unit,Vector3(x,1,0),Vector3(0.05,1.99,0.412),timber)
	for i in 6:
		_box(unit,Vector3(0,0.046+0.39*i,0.007),Vector3(0.689,0.055,0.319),timber)
		if i in [1,2,3,4]:
			_books(unit,Vector3(-0.298,0.074+0.39*i,0.026),7,0.086,0.319)
	_box(unit,Vector3(0,0.221,0.018),Vector3(0.621,0.291,0.308),_paint(KNIT,"a38c65"),0.018)
	_plant(unit,Vector3(-0.056,2.024,0.045),0.74)


func _wall_shelves() -> void:
	var shelves := Node3D.new()
	shelves.name = "FloatingShelves"
	add_child(shelves)
	for y in [1.86,2.247]:
		_box(shelves,Vector3(2.17,y,-2.235),Vector3(0.75,0.046,0.292),timber,0.015)
		_books(shelves,Vector3(1.886,y+0.023,-2.264),4,0.076,0.235)
	_plant(shelves,Vector3(2.37,1.884,-2.216),0.46)


func _lamp() -> void:
	var light := _piece("ReadingLamp",Vector3(GLOBE.x,0,GLOBE.z),0.29,0.29,1.77)
	_round(light,Vector3.UP*0.026,0.154,0.052,brass)
	_round(light,Vector3.UP*0.687,0.022,1.349,dark_wood)
	_round(light,Vector3.UP*1.35,0.084,0.04,brass)
	globe_mesh = _oval(light,Vector3.UP*GLOBE.y,Vector3.ONE*0.428,_paint(-1,"fff6cd"))
	var stand := _piece("Monstera",Vector3(2.311,0,-1.825),0.416,0.481,1.0)
	_plant(stand,Vector3.ZERO,1.01)


func _side_tables() -> void:
	# Leave the hall arch, the light switch and the china cabinet clear.
	for side in [-1,1]:
		var unit := _piece("EntryShelf"+str(side+1),Vector3(2.55,0,1.291*side),0.84,0.431,0.99,-PI/2)
		_legs(unit,0.354,0.151,0.69)
		_box(unit,Vector3(0,0.958,0),Vector3(0.86,0.063,0.435),timber,0.021)
		_case(unit,0.82,0.69,0.926,0.36,dark_wood,[],0.021)
		for x in [-0.19,0.19]:
			var drawer := _drawer(unit,Vector3(x,0.807,0.20),0.371,0.178,0.30)
			_box(drawer,Vector3(0,-0.03,-0.14),Vector3(0.18,0.05,0.11),colors[1],0.01)
		_box(unit,Vector3(0,0.101,0),Vector3(0.79,0.066,0.394),timber)
		if side == 1:
			_linen(unit,Vector3(0,0.134,0),colors[0])
			_plant(unit,Vector3(0.17,0.99,0),0.73)
		else:
			_plant(unit,Vector3(-0.184,0.99,0),0.65)
			_books(unit,Vector3(0.057,0.99,0.03),4,0.059,0.244)


func _plant(parent: Node3D, base: Vector3, scale_factor: float) -> void:
	var pot := Node3D.new()
	pot.name = "Plant"
	pot.position = base
	pot.scale = Vector3.ONE*scale_factor
	parent.add_child(pot)
	_round(pot,Vector3.UP*0.14,0.165,0.28,_paint(PORCELAIN),0.75)
	_round(pot,Vector3.UP*0.274,0.172,0.038,paper)
	_round(pot,Vector3.UP*0.295,0.154,0.012,plastic)
	for i in 12:
		var direction := Vector3.RIGHT.rotated(Vector3.UP,TAU*i/12)
		var rise := 0.23+0.076*(i%3)
		var axis := direction*(0.31-0.074*(i%3)) + Vector3.UP*rise
		var blade := _oval(pot,Vector3.UP*0.288+axis*0.5,Vector3(0.15,axis.length()*1.18,0.048),
				leaf if i%2==0 else colors[5])
		blade.quaternion = Quaternion(Vector3.UP,axis.normalized())
