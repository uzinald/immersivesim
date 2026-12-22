extends RefCounted
## Rests June's belly on her thighs. The flesh is treated as one mass: what it
## loses in height it gains forwards and sideways, fading out up the torso. The
## result is smoothed over the mesh and handed to the shader per vertex.
const WIDTH := 256
const PASSES := 12
const Shape = preload("res://life_sim/june_shape.gd")

var body: MeshInstance3D
var actor: Node3D
var rig: RefCounted
var arrays: Array
var shapes: Array
var ids := PackedInt32Array()       # torso vertices that may move
var node_of := PackedInt32Array()   # welds duplicates along UV seams
var near: Array = []                # neighbouring nodes
var first := PackedInt32Array()     # one vertex index into ids per node
var binds := PackedInt32Array()
var texture: ImageTexture
var solved := []                    # what the current result was made from
var task := -1
var image: Image
var leg_bind: Array[bool] = []
var pelvis := -1
var drivers := PackedInt32Array()
var fill := {}
var fill_amount := 0.0


func _init(june: Node3D, june_rig: RefCounted) -> void:
	actor = june
	rig = june_rig
	body = actor.find_child("JuneBody",true,false)
	var mesh := body.mesh as ArrayMesh
	arrays = mesh.surface_get_arrays(0)
	shapes = mesh.surface_get_blend_shape_arrays(0)
	for i in body.skin.get_bind_count():
		var label := String(body.skin.get_bind_name(i))
		binds.append(rig.skeleton.find_bone(label) if not label.is_empty() else body.skin.get_bind_bone(i))
	var arm := Shape.arm_share(body,arrays)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var welded := {}
	var local := {}
	for i in points.size():
		if arm[i] > 0.2 or points[i].y < 0.82 or points[i].y > 1.36:
			continue
		var key := Vector3i((points[i]*2000.0).round())
		if not welded.has(key):
			welded[key] = first.size()
			first.append(ids.size())
			near.append({})
		local[i] = welded[key]
		node_of.append(welded[key])
		ids.append(i)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t in range(0,index.size(),3):
		for e in 3:
			var a := index[t+e]
			var b := index[t+(e+1)%3]
			if local.has(a) and local.has(b) and local[a] != local[b]:
				near[local[a]][local[b]] = true
				near[local[b]][local[a]] = true
	pelvis = rig.skeleton.find_bone("NPC Pelvis")
	image = Image.create(WIDTH,ceili(float(points.size())/WIDTH),false,Image.FORMAT_RGBAF)
	texture = ImageTexture.create_from_image(image)
	for material in [body.material_override, body.material_override.next_pass]:
		material.set_shader_parameter("lap_offsets",texture)
	body.set_instance_shader_parameter("soft_lap",true)


func finish() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1


## Solves again only when the seat, body shape or fullness has changed. After
## the first time this happens in the background.
func step(spine: Transform3D, lap: Dictionary) -> void:
	if task >= 0:
		if not WorkerThreadPool.is_task_completed(task):
			return
		finish()
		texture.update(image)
	if lap.load <= 0.0:
		return
	var blends := []
	for k in shapes.size():
		blends.append(body.get_blend_shape_value(k))
	# Colour and shading edits don't change lap contact.
	var settings: Dictionary = actor.fullness.live
	var geometry := {"depth": settings.depth, "width": settings.width, "height": settings.height,
		"center": settings.center, "roundness": settings.roundness, "spread": settings.spread}
	var state := [blends,actor.fullness.amount,geometry,actor.weight]
	if state == solved:
		return
	var first_time := solved.is_empty()
	solved = state
	fill_amount = state[1]
	fill = state[2]
	# Read the skeleton here; the worker must not touch nodes.
	var relative := spine.affine_inverse()
	var changes: Array[Transform3D] = []
	leg_bind.clear()
	for bone in binds:
		var driver := bone
		while driver >= 0 and not rig.changes.has(driver):
			driver = rig.skeleton.get_bone_parent(driver)
		changes.append(relative*rig.changes[driver] if driver >= 0 else relative)
		var label: String = rig.skeleton.get_bone_name(driver) if driver >= 0 else ""
		leg_bind.append(label.contains("Thigh") or label.contains("Calf"))
	var job := _solve.bind(changes,relative*rig.changes[pelvis],lap,blends)
	if first_time:
		job.call()
		texture.update(image)
	else:
		task = WorkerThreadPool.add_task(job,false,"June's belly")


# The same dome the shader's fill_belly adds, so contact matches what is drawn.
func _filled(p: Vector3, rest: Vector3, share: float) -> Vector3:
	var live := fill
	var depth: float = live.depth*0.01*fill_amount
	var dy: float = p.y - live.center * 0.01
	var height: float = live.height * 0.01
	var uv := Vector2(p.x/(live.width*0.01), dy/height)
	var core := 1.0-uv.length_squared()
	if depth <= 0.0 or core <= 0.0 or rest.y < 0.8 or rest.y > 1.38:
		return p
	var top: float = live.center * 0.01 + 0.035
	var gate := smoothstep(-0.055,0.07,p.z)*(smoothstep(0.94,1.04,p.y)-smoothstep(top,top+0.10,p.y))
	var amount: float = depth*pow(core,lerpf(3.25,1.35,live.roundness*0.01))*gate*share
	return p+Vector3(p.x*live.spread*0.01*fill_amount*3.0,0.0,1.0)*amount


func _solve(changes: Array[Transform3D], hips: Transform3D, lap: Dictionary, blends: Array) -> void:
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var count: int = bones.size()/base.size()

	var morphed := PackedVector3Array()
	morphed.resize(ids.size())
	for i in ids.size():
		morphed[i] = base[ids[i]]
	for k in shapes.size():
		if is_zero_approx(blends[k]):
			continue
		var shaped: PackedVector3Array = shapes[k][Mesh.ARRAY_VERTEX]
		for i in ids.size():
			morphed[i] += (shaped[ids[i]]-base[ids[i]])*blends[k]

	# skin: where the vertex is drawn now. ball: the same flesh carried by the
	# pelvis instead of the legs, so the belly has no fold through it.
	var size := first.size()
	var skin := PackedVector3Array()
	var ball := PackedVector3Array()
	var soft := PackedFloat32Array()
	skin.resize(size)
	ball.resize(size)
	soft.resize(size)
	for n in size:
		var i := first[n]
		var v := ids[i]
		var drawn := Vector3.ZERO
		var whole := Vector3.ZERO
		for k in count:
			var w := weights[v*count+k]
			if w > 0.0:
				var bind := bones[v*count+k]
				drawn += changes[bind]*morphed[i]*w
				whole += (hips if leg_bind[bind] else changes[bind])*morphed[i]*w
		var rest := base[v]
		var share: float = arrays[Mesh.ARRAY_CUSTOM1][4*v+3]
		skin[n] = _filled(drawn,rest,share)
		ball[n] = _filled(whole,rest,share)
		soft[n] = smoothstep(0.85,0.97,rest.y)*(1.0-smoothstep(1.17,1.30,rest.y)) \
			*smoothstep(-0.03,0.11,rest.z)*(1.0-smoothstep(0.17,0.25,absf(rest.x)))

	# How far the belly would sink into the lap, and where its bottom is.
	var sunk := PackedFloat32Array()
	var heights := PackedFloat32Array()
	for n in size:
		if soft[n] > 0.6:
			var p := ball[n]
			heights.append(p.y)
			sunk.append(maxf(_top(p,lap)-p.y,0.0) if p.z > 0.08 else 0.0)
	sunk.sort()
	heights.sort()
	var depth := 0.0
	var bottom := 0.9
	if not heights.is_empty():
		depth = sunk[int((sunk.size()-1)*0.96)]
		bottom = heights[int((heights.size()-1)*0.03)]
	var crown := maxf(1.27,bottom+0.31)
	depth = minf(depth,(crown-bottom)*0.28)
	var grow := 1.0/sqrt(1.0-depth/(crown-bottom))-1.0

	var offsets := PackedVector3Array()
	offsets.resize(size)
	for n in size:
		var p := ball[n]
		var u := clampf((crown-p.y)/(crown-bottom),0.0,1.0)
		# Rises most at the bottom, easing to nothing at the top of the belly.
		var moved := p+Vector3.UP*depth*smoothstep(0.0,1.0,u)
		var bulge := grow*sin(PI*u*0.82)*smoothstep(-0.02,0.14,p.z)
		moved += Vector3(p.x*1.4,0.0,maxf(p.z,0.0)*0.4)*bulge
		offsets[n] = (moved-skin[n])*soft[n]
		# Carry lap pressure up the belly. Use bind height so the lift stays
		# below the fold even when the posed surfaces are touching.
		var height := base[ids[first[n]]].y
		var upper := smoothstep(1.07,1.19,height)*(1.0-smoothstep(1.19,1.24,height))
		offsets[n].y += depth*0.34*upper*soft[n]
		# Where the skirt bridges the thighs, keep the overhang above the fabric.
		var contact := smoothstep(0.07,0.15,p.z)*smoothstep(0.0,0.18,soft[n])
		if contact > 0.0:
			var clearance := _top(moved,lap)+0.060
			offsets[n].y += maxf(0.0,clearance-skin[n].y-offsets[n].y)*contact

	# Flesh is connected: share every displacement with its surroundings.
	var final := PackedVector3Array()
	final.resize(size)
	for n in size:
		final[n] = offsets[n]
	for pass_index in PASSES:
		var blurred := final.duplicate()
		for n in size:
			if near[n].is_empty():
				continue
			var sum := Vector3.ZERO
			for other: int in near[n]:
				sum += final[other]
			blurred[n] = final[n].lerp(sum/near[n].size(),0.7)
		final = blurred

	for i in ids.size():
		var v := ids[i]
		var d := final[node_of[i]]
		image.set_pixel(v%WIDTH,v/WIDTH,Color(d.x,d.y,d.z))


# Height of the rounded thigh tops under a point, blended smoothly across.
func _top(p: Vector3, lap: Dictionary) -> float:
	var tops := [0.0,0.0]
	var middle := [0.0,0.0]
	for i in 2:
		var start: Vector3 = lap.start[i]
		var axis: Vector3 = lap.end[i]-start
		var centre := start+axis*clampf((p.z-start.z)/maxf(axis.z,0.01),0.0,1.3)
		var side: float = (p.x-centre.x)/lap.size.x
		middle[i] = centre.x
		tops[i] = centre.y+lap.size.y*sqrt(maxf(0.35,1.0-side*side*0.6))
	return lerpf(tops[0],tops[1],smoothstep(middle[0],middle[1],p.x))
