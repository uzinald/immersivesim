extends RefCounted
## The skirt hangs from a pinned waist as a grid of particles with gravity,
## inertia and fixed fabric lengths. It collides with outlines measured from
## June's body, carried by the pelvis and thigh bones. It runs on a worker
## thread so it does not hold up the frame.
const COLUMNS := 32
const ROWS := 11
const SECTORS := 24
const SPACING := 0.03
const MARGIN := 0.013
const Skirt = preload("res://life_sim/june_skirt.gd")
const Shape = preload("res://life_sim/june_shape.gd")

var skirt: MeshInstance3D
var body: MeshInstance3D
var rig: RefCounted
var nodes := PackedVector3Array()
var previous := PackedVector3Array()
var rest := PackedVector3Array()   # fitted shape, bind space
var pinned := PackedVector3Array() # the same, skinned to the current pose
var link_ends := PackedInt32Array()     # two particles per link
var link_values := PackedFloat32Array() # length, stretch stiffness, squash stiffness
var lap_parts: Array = []          # colliders as the main thread may read them
var frame := Transform3D.IDENTITY  # pelvis change; results are stored relative to it
var task := -1
var dirty := false
var ready_once := false
var fitting := false
var pelvis := -1
var bone_ids: Array = []
var hip := 0.0
var knee := 0.0
var image := Image.create(COLUMNS+1,ROWS,false,Image.FORMAT_RGBAF)
var texture := ImageTexture.create_from_image(image)
var samples := PackedInt32Array()
var mesh_arrays: Array
var mesh_shapes: Array
var binds := PackedInt32Array()    # skeleton bone behind each skin bind
var body_arrays: Array
var body_shapes: Array
var body_ids := PackedInt32Array() # torso and leg vertices only
var colliders: Array = []          # pelvis, right thigh, left thigh
var reset := true
var waiting := 0.0
var last := Transform3D.IDENTITY
var seat_height := -10.0
var thighs := {}                   # lap() in June's space, while seated


func _init(actor: Node3D, june_rig: RefCounted) -> void:
	rig = june_rig
	skirt = actor.find_child("JuneSkirt",true,false)
	body = actor.find_child("JuneBody",true,false)
	var mesh := skirt.mesh as ArrayMesh
	mesh_arrays = mesh.surface_get_arrays(0)
	mesh_shapes = mesh.surface_get_blend_shape_arrays(0)
	mesh = body.mesh as ArrayMesh
	body_arrays = mesh.surface_get_arrays(0)
	body_shapes = mesh.surface_get_blend_shape_arrays(0)
	var arm := Shape.arm_share(body,body_arrays)
	var points: PackedVector3Array = body_arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		if arm[i] < 0.2 and points[i].y > 0.35 and points[i].y < 1.3:
			body_ids.append(i)
	for i in skirt.skin.get_bind_count():
		var bone := skirt.skin.get_bind_bone(i)
		var label := String(skirt.skin.get_bind_name(i))
		binds.append(rig.skeleton.find_bone(label) if not label.is_empty() else bone)
	pelvis = rig.skeleton.find_bone("NPC Pelvis")
	hip = rig.joint("Thigh.L").y
	knee = rig.joint("Calf.L").y
	var parts := []
	for bone in ["Pelvis","Thigh.R","Thigh.L"]:
		parts.append(rig.skeleton.find_bone("NPC "+bone))
	for j in ROWS:
		for i in COLUMNS:
			samples.append(j*(Skirt.DOWN/(ROWS-1))*(Skirt.AROUND+1) + i*(Skirt.AROUND/COLUMNS))
	for pass_material in [skirt.material_override, skirt.material_override.next_pass]:
		pass_material.set_shader_parameter("cloth_nodes",texture)
	skirt.set_instance_shader_parameter("simulated_cloth",true)
	bone_ids = parts
	rest = _morphed(_blends(skirt),mesh_arrays[Mesh.ARRAY_VERTEX],mesh_shapes,samples)
	_rebuild(_blends(body))
	lap_parts = colliders


func _blends(mesh_instance: MeshInstance3D) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for k in (mesh_instance.mesh as ArrayMesh).get_blend_shape_count():
		values.append(mesh_instance.get_blend_shape_value(k))
	return values


func _morphed(blends: PackedFloat32Array, base: PackedVector3Array, shapes: Array,
		ids: PackedInt32Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(ids.size())
	for i in ids.size():
		result[i] = base[ids[i]]
	for k in shapes.size():
		var blend := blends[k]
		if is_zero_approx(blend):
			continue
		var shaped: PackedVector3Array = shapes[k][Mesh.ARRAY_VERTEX]
		for i in ids.size():
			result[i] += (shaped[ids[i]] - base[ids[i]])*blend
	return result


## Call after the weight or a shape slider changes.
func refit() -> void:
	dirty = true
	# Use the current fitted blend shapes until the worker returns the new drape.
	if not fitting:
		skirt.set_instance_shader_parameter("simulated_cloth",false)
		fitting = true


func _rebuild(body_blends: PackedFloat32Array) -> void:
	link_ends.clear()
	link_values.clear()
	for j in ROWS:
		for i in COLUMNS:
			var a := j*COLUMNS+i
			var side := j*COLUMNS+(i+1)%COLUMNS
			# Fabric barely stretches, but folds easily.
			if j > 0:
				_link(a,side,0.5,0.08)
				_link(a,a-COLUMNS,1.0,0.5)
				_link(a,(j-1)*COLUMNS+(i+1)%COLUMNS,0.25,0.05)
			if j > 1:
				_link(a,a-2*COLUMNS,0.12,0.12)
	var points := _morphed(body_blends,body_arrays[Mesh.ARRAY_VERTEX],body_shapes,body_ids)
	colliders = [_outline(points,0.0,hip-0.07,1.2,bone_ids[0]),
		_outline(points,-1.0,knee-0.06,hip+0.01,bone_ids[1]),
		_outline(points,1.0,knee-0.06,hip+0.01,bone_ids[2])]


func _link(a: int, b: int, stretch: float, squash: float) -> void:
	link_ends.append_array([a,b])
	link_values.append_array([rest[a].distance_to(rest[b]),stretch,squash])


# Horizontal outlines of one body part: a centre and a radius per direction.
func _outline(points: PackedVector3Array, side: float, low: float, high: float,
		bone: int) -> Dictionary:
	var levels := ceili((high-low)/SPACING)+1
	var slices: Array = []
	for k in levels:
		slices.append(PackedVector2Array())
	for p in points:
		if p.y < low or p.y > high or p.x*side < 0.0:
			continue
		slices[clampi(roundi((p.y-low)/SPACING),0,levels-1)].append(Vector2(p.x,p.z))
	var centres := PackedVector2Array()
	var radii := PackedFloat32Array()
	centres.resize(levels)
	radii.resize(levels*SECTORS)
	for k in levels:
		if slices[k].is_empty():
			centres[k] = centres[maxi(k-1,0)]
			continue
		var box := Rect2(slices[k][0],Vector2.ZERO)
		for p: Vector2 in slices[k]:
			box = box.expand(p)
		centres[k] = box.get_center()
		for p: Vector2 in slices[k]:
			var d := p-centres[k]
			var at := k*SECTORS + posmod(roundi(atan2(d.x,d.y)/TAU*SECTORS),SECTORS)
			radii[at] = maxf(radii[at],d.length())
		# Sparse slices: borrow from the neighbouring directions.
		for pass_index in 4:
			for i in SECTORS:
				if radii[k*SECTORS+i] == 0.0:
					radii[k*SECTORS+i] = (radii[k*SECTORS+posmod(i-1,SECTORS)]
						+ radii[k*SECTORS+(i+1)%SECTORS])*0.5
	return {"low":low,"levels":levels,"centres":centres,"radii":radii,
		"bone":bone,"to":Transform3D.IDENTITY,"from":Transform3D.IDENTITY}


func _radius(part: Dictionary, level: int, sector: float) -> float:
	var i := int(sector)
	var radii: PackedFloat32Array = part.radii
	return lerpf(radii[level*SECTORS+i%SECTORS],radii[level*SECTORS+(i+1)%SECTORS],sector-i)


func _collide(p: Vector3, part: Dictionary, front: bool) -> Vector3:
	var local: Vector3 = part.from*p
	var at: float = (local.y-part.low)/SPACING
	if at < -0.5 or at > part.levels-0.5:
		return p
	at = clampf(at,0.0,part.levels-1.001)
	var k := int(at)
	var centre: Vector2 = part.centres[k].lerp(part.centres[k+1],at-k)
	var d := Vector2(local.x,local.z)-centre
	var sector := fposmod(atan2(d.x,d.y)/TAU*SECTORS,SECTORS)
	var radius := lerpf(_radius(part,k,sector),_radius(part,k+1,sector),at-k) + MARGIN
	var length := d.length()
	# Front fabric stays in front of a leg (on top of it when she sits), even
	# after a fast pose change has carried it through to the other side.
	if front and absf(d.x) < radius:
		var surface := sqrt(radius*radius-d.x*d.x)
		if d.y < surface and d.y > -radius-0.12:
			return part.to*Vector3(local.x,local.y,centre.y+surface)
		return p
	if length >= radius or length < 0.0001:
		return p
	var out := centre + d*(radius/length)
	return part.to*Vector3(out.x,local.y,out.y)


# Where GPU skinning puts each fitted vertex in this pose.
func _pose() -> void:
	var changes := {}
	var bones: PackedInt32Array = mesh_arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh_arrays[Mesh.ARRAY_WEIGHTS]
	var count: int = bones.size()/mesh_arrays[Mesh.ARRAY_VERTEX].size()
	pinned.resize(rest.size())
	for i in rest.size():
		var p := Vector3.ZERO
		for k in count:
			var weight := weights[samples[i]*count+k]
			if weight <= 0.0:
				continue
			var bind := bones[samples[i]*count+k]
			if not changes.has(bind):
				var bone := binds[bind]
				while bone >= 0 and not rig.changes.has(bone):
					bone = rig.skeleton.get_bone_parent(bone)
				changes[bind] = rig.changes[bone] if bone >= 0 else Transform3D.IDENTITY
			p += changes[bind]*rest[i]*weight
		pinned[i] = p


func finish() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1


# Hands the last result to the renderer, then starts on this frame's pose.
func step(dt: float, place: Transform3D, seated: bool) -> void:
	waiting = minf(waiting+dt,0.05)
	if task >= 0:
		if not WorkerThreadPool.is_task_completed(task):
			return
		finish()
		texture.update(image)
		lap_parts = colliders
		if fitting and not dirty and not reset:
			skirt.set_instance_shader_parameter("simulated_cloth",true)
			fitting = false
	dt = waiting
	waiting = 0.0
	var body_blends := PackedFloat32Array()
	var changed := dirty
	if changed:
		dirty = false
		# Pin against the new waist before the worker rebuilds collisions.
		rest = _morphed(_blends(skirt),mesh_arrays[Mesh.ARRAY_VERTEX],mesh_shapes,samples)
		body_blends = _blends(body)
	if not skirt.is_visible_in_tree():
		if changed:
			_rebuild(body_blends)
			lap_parts = colliders
		reset = true
		return
	if changed and not ready_once:
		_rebuild(body_blends)
		lap_parts = colliders
		changed = false
	_pose()
	frame = rig.changes[pelvis]
	var moves: Array[Transform3D] = []
	for bone: int in bone_ids:
		moves.append(rig.changes[bone])
	thighs = lap(Transform3D.IDENTITY) if seated else {}
	# Seated, the front of the skirt lies forward along the lap at its full length.
	if seated:
		for i in COLUMNS:
			var share := smoothstep(0.02,0.13,rest[i].z-Skirt.CENTER.y)
			if share <= 0.0:
				continue
			var waist := pinned[i].lerp(_over_lap(pinned[i]),share)
			pinned[i] = waist
			var travel := 0.0
			for j in range(1,ROWS):
				var at := j*COLUMNS+i
				travel += rest[at].distance_to(rest[at-COLUMNS])
				var flat := _over_lap(Vector3(pinned[at].x,waist.y,waist.z+travel))
				pinned[at] = pinned[at].lerp(flat,share)
	if place.origin.distance_to(last.origin) > 0.3 or not place.basis.is_equal_approx(last.basis):
		reset = true
	# June sliding a little leaves the fabric trailing behind.
	var carry := place.affine_inverse()*last
	last = place
	var job := _work.bind(dt,carry,seated,moves,changed,body_blends)
	# The very first frame has nothing to show yet, so it is solved at once.
	if not ready_once:
		ready_once = true
		job.call()
		texture.update(image)
	else:
		task = WorkerThreadPool.add_task(job,true,"June's skirt")


func _work(dt: float, carry: Transform3D, seated: bool, moves: Array[Transform3D],
		changed: bool, body_blends: PackedFloat32Array) -> void:
	if changed:
		_rebuild(body_blends)
	for n in colliders.size():
		var part: Dictionary = colliders[n]
		part.to = moves[n]
		part.from = moves[n].affine_inverse()
	# The cushion under the seated thighs.
	seat_height = -10.0
	if seated:
		var thigh: Dictionary = colliders[2]
		var middle: int = thigh.levels/2
		var centre: Vector2 = thigh.centres[middle]
		# Bind-space back of the thigh faces down when she sits.
		seat_height = (thigh.to*Vector3(centre.x,thigh.low+middle*SPACING,
			centre.y-_radius(thigh,middle,SECTORS*0.5))).y
	if reset or changed:
		# A slider edit only needs a short settle. A pose reset needs the full drape.
		var passes := 45 if reset else 2
		reset = false
		nodes = pinned.duplicate()
		previous = pinned.duplicate()
		for i in passes:
			_simulate(1.0/90.0,0.8)
		previous = nodes.duplicate()
	else:
		for i in nodes.size():
			nodes[i] = carry*nodes[i]
			previous[i] = carry*previous[i]
		var steps := clampi(ceili(dt*90.0),1,3)
		for i in steps:
			_simulate(dt/steps,exp(-3.5*dt/steps))
	var to_frame := frame.affine_inverse()
	for j in ROWS:
		for i in COLUMNS+1:
			var p := to_frame*nodes[j*COLUMNS+i%COLUMNS]
			image.set_pixel(i,j,Color(p.x,p.y,p.z))


func _simulate(tick: float, damping: float) -> void:
	var fall := Vector3.DOWN*9.81*tick*tick
	for i in nodes.size():
		var row := i/COLUMNS
		if row == 0:
			nodes[i] = pinned[i]
			continue
		var p := nodes[i]
		# A little shape memory keeps the pleats' flare near the waist.
		var memory := lerpf(110.0,8.0,sqrt(float(row)/(ROWS-1)))*tick*tick
		nodes[i] = p + (p-previous[i])*damping + fall + (pinned[i]-p)*memory
		previous[i] = p
	for iteration in 4:
		for n in link_ends.size()/2:
			var a := link_ends[2*n]
			var b := link_ends[2*n+1]
			var span := nodes[b]-nodes[a]
			var length := span.length()
			if length < 0.00001:
				continue
			var wanted := link_values[3*n]
			var stiffness := link_values[3*n+1] if length > wanted else link_values[3*n+2]
			var move := span*(stiffness*(1.0-wanted/length))
			if a < COLUMNS:
				nodes[b] -= move
			elif b < COLUMNS:
				nodes[a] += move
			else:
				nodes[a] += move*0.5
				nodes[b] -= move*0.5
		if iteration % 2 == 0:
			continue
		for i in range(COLUMNS,nodes.size()):
			var p := nodes[i]
			var front := rest[i].z > Skirt.CENTER.y+0.07
			for n in 3:
				p = _collide(p,colliders[n],front and n > 0)
			if front:
				p = _over_lap(p)
			p.y = maxf(p.y,seat_height)
			if not p.is_equal_approx(nodes[i]):
				# Friction: fabric resting on a leg should not keep sliding.
				previous[i] = previous[i].lerp(p,0.25)
				nodes[i] = p


# Front fabric spans the gap between seated thighs instead of dropping into it.
func _over_lap(p: Vector3) -> Vector3:
	if thighs.is_empty() or thighs.load <= 0.0:
		return p
	var start: Array = thighs.start
	var end: Array = thighs.end
	if absf(p.x) > maxf(absf(start[0].x),absf(end[0].x)):
		return p
	var along: float = (p.z-start[0].z)/maxf(end[0].z-start[0].z,0.01)
	if along > 1.4:
		return p
	var top: float = lerpf(start[0].y,end[0].y,clampf(along,0.0,1.3)) + thighs.size.y + MARGIN*0.5
	# The waist runs under the seated belly. Keep pelvis collisions from
	# driving the front rows up through the overhang as the thighs rise.
	var bridge := 1.0 - smoothstep(0.0,absf(start[0].x),absf(p.x))
	var contact: float = smoothstep(0.07,0.17,p.z) * thighs.load * bridge
	top -= 0.018 * bridge
	p.y = lerpf(maxf(p.y,top),top,contact)
	return p


## Thigh tops for the belly to rest on, in the spine's frame.
func lap(belly: Transform3D) -> Dictionary:
	var starts := PackedVector3Array()
	var ends := PackedVector3Array()
	var size := Vector2.ZERO
	var reach := 1.0
	var relative := belly.affine_inverse()
	for n in [1,2]:
		var part: Dictionary = lap_parts[n]
		var move: Transform3D = relative*rig.changes[part.bone]
		# Between mid thigh and the hip, where the belly lands.
		var upper: int = part.levels-4
		var lower: int = part.levels/3
		var points: Array[Vector3] = []
		for k in [upper,lower]:
			points.append(move*Vector3(part.centres[k].x,part.low+k*SPACING,part.centres[k].y))
			size += Vector2(_radius(part,k,SECTORS*0.25)+_radius(part,k,SECTORS*0.75),
				2.0*_radius(part,k,0.0))*0.125
		starts.append(points[0])
		ends.append(points[1])
		reach = minf(reach,(points[1]-points[0]).normalized().z)
	return {"start":starts,"end":ends,"size":size,"load":smoothstep(0.6,0.95,reach)}
