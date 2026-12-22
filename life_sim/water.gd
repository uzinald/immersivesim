extends Node3D
## Local surface height field with reflecting walls. All sizes and water depths in metres.
const Use = preload("res://life_sim/interaction.gd")
const NX := 15
const NZ := 39
const GRAVITY := 9.8
const BASE := 0.10
var depth := 0.294
var tap := false
var shower := false
var unplugged := false
var swimmer: CharacterBody3D
var float_body: RigidBody3D
var skin := MeshInstance3D.new()
var finish := ShaderMaterial.new()
var waves := Image.create(NX,NZ,false,Image.FORMAT_RF)
var heights := PackedFloat32Array()
var speeds := PackedFloat32Array()
var water_map: ImageTexture
var stream: MultiMeshInstance3D
var spray: MultiMeshInstance3D
var extent := Vector2(0.726,1.90)
var elapsed := 0.0
var previous := Vector3.ZERO
var handhold: Node3D
var within := false
var immersed := false
var displacement := 0.0
var basin := false


func build(actor: CharacterBody3D, small := false) -> void:
	swimmer = actor
	basin = small
	if basin:
		extent = Vector2(0.583,0.343)
		depth = 0.0
		unplugged = true
	heights.resize(NX*NZ)
	speeds.resize(NX*NZ)
	waves.fill(Color.BLACK)
	water_map = ImageTexture.create_from_image(waves)
	finish.shader = preload("res://life_sim/water.gdshader")
	finish.set_shader_parameter("extent",extent)
	finish.set_shader_parameter("heights",water_map)
	var plane := PlaneMesh.new()
	plane.size = extent
	plane.subdivide_width = NX-2
	plane.subdivide_depth = NZ-2
	skin.mesh = plane
	skin.material_override = finish
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skin)
	stream = _jets(1)
	if basin:
		skin.hide()
		set_physics_process(false)
	else:
		spray = _jets(23)
		Use.bind(skin,Vector3.ZERO,Vector3(extent.x,0.04,extent.y),"bath",
				["Step into","Step out of"],step)


func _jets(count: int) -> MultiMeshInstance3D:
	var drops := MultiMeshInstance3D.new()
	var geometry := SphereMesh.new()
	geometry.radial_segments = 8
	geometry.rings = 3
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("94e3ef")
	water.emission_enabled = true
	water.emission = Color("87ebff")
	water.emission_energy_multiplier = 0.87
	geometry.material = water
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = geometry
	batch.instance_count = count*12
	drops.multimesh = batch
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.hide()
	add_child(drops)
	return drops


func run_tap(on: bool) -> void:
	tap = on
	set_physics_process(true)


func step(_enter: bool):
	var exit := Vector3(-0.794,0.052,0.25)
	if within:
		# Test the landing in case another object has been moved next to the tub.
		var destination := swimmer.global_transform
		destination.origin = to_global(exit)
		var test := PhysicsShapeQueryParameters3D.new()
		var capsule := swimmer.get_child(0) as CollisionShape3D
		test.shape = capsule.shape
		test.transform = destination*capsule.transform
		test.collision_mask = swimmer.collision_mask & 3
		if not get_world_3d().direct_space_state.intersect_shape(test,1).is_empty():
			return "Jump over the rim to leave"
		swimmer.global_transform = destination
	else:
		swimmer.global_position = to_global(Vector3(0,BASE+0.006,0.23))
	swimmer.velocity = Vector3.ZERO
	return true


func _cell(x: float, z: float) -> int:
	var i := clampi(roundi((x/extent.x+0.5)*(NX-1)),0,NX-1)
	var j := clampi(roundi((z/extent.y+0.5)*(NZ-1)),0,NZ-1)
	return j*NX+i


func _splash(at: Vector3, strength: float) -> void:
	var index := _cell(at.x,at.z)
	speeds[index] = clampf(speeds[index]+strength,-1.8,1.8)


func _displace(dt: float) -> void:
	var pos := to_local(swimmer.global_position)
	var inside := absf(pos.x)<0.353 and absf(pos.z)<0.929
	var submerged := inside and pos.y < BASE+depth
	if submerged != immersed:
		_splash(pos if submerged else previous,-1.7 if submerged else 1.25)
		immersed = submerged
	if submerged:
		var motion := pos-previous
		_splash(pos,-minf(0.42,motion.length()*8.0))
	previous = pos
	within = inside and pos.y < 0.53
	swimmer.set_meta("in_bath",within)
	skin.set_meta("active",within)
	handhold.set_meta("active",within)
	displacement = move_toward(displacement,0.041 if submerged else 0.0,dt*0.32)
	if float_body:
		# A submerged fraction of 0.42 supports the float's weight.
		var at := float_body.position
		var index := _cell(at.x,at.z)
		var fraction := clampf((BASE+depth+displacement+heights[index]-at.y+0.067)/0.134,0,1)
		var v := float_body.linear_velocity
		var normal := Vector3(0,1,0)
		if index >= NX and index < heights.size()-NX:
			normal.z = (heights[index-NX]-heights[index+NX])*10
		if index%NX>0 and index%NX<NX-1:
			normal.x = (heights[index-1]-heights[index+1])*10
		var lift := normal.normalized()*GRAVITY*fraction/0.42
		float_body.apply_central_force(float_body.mass*(lift-v*fraction*8.0))
		if fraction>0 and absf(v.y)>0.08:
			_splash(at,clampf(v.y*0.28,-0.4,0.4))


# Finite differences with a zero normal derivative at the four solid walls.
func _simulate(dt: float) -> void:
	var step := extent/Vector2(NX-1,NZ-1)
	var k := 0.28 if basin else 1.34
	var passes := maxi(1,ceili(dt*k/minf(step.x,step.y)*1.6))
	var h := dt/passes
	for pass_index in passes:
		for row in NZ:
			for col in NX:
				var i := row*NX+col
				var dx := heights[i-int(col>0)]+heights[i+int(col<NX-1)]-2*heights[i]
				var dz := heights[i-NX*int(row>0)]+heights[i+NX*int(row<NZ-1)]-2*heights[i]
				var force := k*k*(dx/(step.x*step.x)+dz/(step.y*step.y))-14*heights[i]
				speeds[i] += (force-3.2*speeds[i])*h
		for i in heights.size():
			heights[i] = clampf(heights[i]+speeds[i]*h,-0.055,0.055)
	waves.set_data(NX,NZ,false,Image.FORMAT_RF,heights.to_byte_array())
	water_map.update(waves)


func _fall(drops: MultiMeshInstance3D, source: Vector3, level: float, spread: float) -> void:
	var count := drops.multimesh.instance_count/12
	var flight := sqrt(2.0*(source.y-level)/GRAVITY)
	for i in count:
		var direction := Vector3(cos(i*2.4),0,sin(i*2.4))*sqrt((i+0.3)/count)
		for j in 12:
			var t := fposmod(elapsed+(j+i*0.37)*flight/12,flight)
			var at := source+direction*spread*(0.4+t)-Vector3.UP*(GRAVITY*t*t*0.5)
			var r := 0.016 if count == 1 else 0.0065
			var length := 0.011+GRAVITY*t*flight/12
			var scale := Vector3(2*r,2*minf(length,at.y-level+0.002),2*r)
			drops.multimesh.set_instance_transform(i*12+j,Transform3D(Basis.from_scale(scale),at))


func _physics_process(dt: float) -> void:
	elapsed += dt
	if not basin:
		_displace(dt)
	var incoming := (0.076 if tap else 0.0)+(0.021 if shower else 0.0)
	var drain := 0.135 if basin else 0.108
	var maximum := 0.018 if basin else 0.381
	var draining := minf(depth*7.0,drain) if unplugged else 0.0
	if unplugged and incoming==0:
		draining = drain
	depth = clampf(depth+dt*(incoming-draining),0,maximum)
	var level := (0.028 if basin else BASE)+depth+displacement
	skin.position.y = level
	skin.visible = depth>0.002
	stream.visible = tap
	if tap:
		_fall(stream,Vector3(0,0.236,0) if basin else Vector3(0,0.79,-0.712),level,0)
		_splash(Vector3(0,0,0 if basin else -0.712),-0.048 if basin else -0.47)
	if shower:
		_fall(spray,Vector3(0,2.104,-0.59),level,0.214)
		_splash(Vector3(0.16*sin(elapsed*19),0,-0.59+0.16*cos(elapsed*27)),-0.28)
	if skin.visible:
		if unplugged and not basin:
			_splash(Vector3(0,0,0.774),-0.16)
		_simulate(dt)
		finish.set_shader_parameter("depth",depth)
		finish.set_shader_parameter("agitation",1.0 if tap or shower or immersed else 0.12)
	elif basin and not tap:
		set_physics_process(false)
