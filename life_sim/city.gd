extends RefCounted
## Block-out of the neighbourhood around the house. Edit the tables to change the layout.

const ROOT := "res://art/3d/world/"
const ROADS := "city/roads/GLB format/"
const HOUSES := "city/suburban/GLB format/"
const STORES := "city/commercial/GLB format/"
const TILE := 8.0          # metres per Kenney unit
const ROAD_Z := 17.0
const ROAD_YAW := 0.0      # use PI/2 if straight roads run across the street
const HOUSE_YAW := 0.0     # add PI if houses show their backs to the street
const STORE_YAW := 0.0     # add PI if stores show their backs to the street
const GROUND_Y := -0.055   # just above the outer ground
const TREE_HEIGHT := 5.4


static func build(garden: Node3D) -> void:
	# Ground just under the existing lawn.
	garden._box(garden,Vector3(3,-0.15,8),Vector3(96,0.18,72),garden._paint(-1,"9bbf62"))
	garden._footprint(garden,Vector3(3,-0.25,8),Vector2(96,72),0.19,garden.FLOOR)
	for i in 11:
		var x := -37.0+8.0*i
		var corner := i==0 or i==10
		_place(garden,ROADS+("road-crossroad" if corner else "road-crossing" if i==5 else "road-straight"),
				Vector3(x,GROUND_Y,ROAD_Z),0.0 if corner else ROAD_YAW,TILE,false)
		if corner:
			for z in [-15.0,-7.0,1.0,9.0,25.0,33.0]:
				_place(garden,ROADS+"road-straight",Vector3(x,GROUND_Y,z),ROAD_YAW+PI/2,TILE,false)
	# Front houses face the main street, rear ones face their cross street.
	for entry in [["a",-24.0,5.0,0.0],["c",-24.0,-9.0,-PI/2],["f",29.0,5.0,0.0],["h",29.0,-9.0,PI/2]]:
		_place(garden,HOUSES+"building-type-"+entry[0],Vector3(entry[1],-0.06,entry[2]),HOUSE_YAW+float(entry[3]),TILE)
	# Stores across the street.
	var stores := ["a","b","c","d","e"]
	for i in stores.size():
		_place(garden,STORES+"building-"+stores[i],Vector3(-21.0+12.0*i,-0.06,28.0),STORE_YAW,TILE)


static func tree(garden: Node3D, at: Vector3, index: int) -> void:
	var path := "nature/glTF/CommonTree_%d" % (index%5+1)
	var model := _load(path+".gltf")
	if model == null:
		return
	garden.add_child(model)
	model.scale = Vector3.ONE*(TREE_HEIGHT/maxf(_bounds(model).size.y,0.01))
	model.position = at
	model.rotation.y = index*2.4
	garden._footprint(garden,at,Vector2(0.4,0.4),2.5,garden.WALL_LAYER)


static func plant(parent: Node3D, kind: String, at: Vector3, height: float, index: int) -> void:
	var model := _load("nature/glTF/"+kind+".gltf")
	if model == null:
		return
	parent.add_child(model)
	var box := _bounds(model)
	var size := height/maxf(box.size.y,0.01)
	model.scale = Vector3.ONE*size
	model.position = at-Vector3.UP*box.position.y*size
	model.rotation.y = index*2.4


static func _place(garden: Node3D, path: String, at: Vector3, yaw: float, size: float, solid := true) -> void:
	var model := _load(path+".glb")
	if model == null:
		return
	model.rotation.y = yaw
	model.scale = Vector3.ONE*size
	# Rest the lowest point of the model on the requested height.
	model.position = at-Vector3.UP*_bounds(model).position.y*size
	garden.add_child(model)
	if solid:
		var box: AABB = model.transform*_bounds(model)
		var middle := box.get_center()
		garden._footprint(garden,Vector3(middle.x,0,middle.z),Vector2(box.size.x,box.size.z),box.size.y,garden.WALL_LAYER)


static func _load(path: String) -> Node3D:
	var scene := load(ROOT+path) as PackedScene
	if scene == null:
		push_warning("Missing model: "+path)
		return null
	return scene.instantiate() as Node3D


# Bounds of all meshes, in the model root's local space.
static func _bounds(root: Node3D) -> AABB:
	var total := AABB()
	var first := true
	for mesh: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		var xform := mesh.transform
		var parent := mesh.get_parent()
		while parent != root:
			xform = (parent as Node3D).transform*xform
			parent = parent.get_parent()
		var box: AABB = xform*mesh.get_aabb()
		total = box if first else total.merge(box)
		first = false
	return total
