extends Node
## House-only animation for the Skyrim rig. Distances are in model metres.

const Rig = preload("res://life_sim/june_rig.gd")
const Belly = preload("res://life_sim/june_belly.gd")
const Cloth = preload("res://life_sim/june_cloth.gd")
const Physics = preload("res://life_sim/june_physics.gd")
enum { IDLE, JUMP, JACKS, WALK }
const LABELS := ["Idle", "Jump", "Jacks", "Walk"]
const SEAT_TRAVEL := 0.315
const SEAT_DURATION := 2.35

var actor: Node3D
var rig: Rig
var seated := false
var seat_phase := 0.0
var standing_at := Vector3.ZERO
var approach := Vector3.ZERO
var sitting := 0.0
var lowering := 0.0
var settling := 0.0
var lounge_side := 1.0
var mode := IDLE
var requested := IDLE
const RATES := [0.0, 1.62, 0.92, 0.92]
var clock := 0.0
var phase := 0.0
var mix_amount := 0.0
var target := Vector2.ZERO
var gaze := Vector2.ZERO
var glance := Vector2.ZERO
var shoulders := 0.0
var look_timer := 0.0
var hair: MeshInstance3D

# Damped followers respond to actual changes in anchor velocity, including landings
# and interrupted clips. Integrate in short steps so slow frames stay stable.
class Spring:
	var last: Vector3
	var speed := Vector3.ZERO
	var offset := Vector3.ZERO
	var initialized := false

	func follow(anchor: Vector3, dt: float, frequency: float, limit: float) -> Vector3:
		if not initialized:
			initialized = true
			last = anchor
		var velocity := (anchor-last)/dt
		last = anchor
		var steps := ceili(dt*120.0)
		var step := dt/steps
		for i in steps:
			speed -= (offset*frequency*frequency + (speed-velocity)*frequency*1.35)*step
			offset = (offset + (speed-velocity)*step).limit_length(limit)
		return offset


var physics := Physics.new()
var hip_spring := Spring.new()
var hair_spring := Spring.new()
var garments := {}
var cloth: Cloth
var soft_belly: Belly


func _ready() -> void:
	actor = get_parent()
	rig = Rig.new(actor)
	cloth = Cloth.new(actor,rig)
	soft_belly = Belly.new(actor,rig)
	hair = actor.find_child("JuneHair", true, false)
	for part in Rig.Outfit.GARMENTS:
		if part == "JuneSkirt":
			continue
		garments[part] = [actor.find_child(part, true, false), Spring.new()]
	_animate(1.0/60.0)


func _exit_tree() -> void:
	cloth.finish()
	soft_belly.finish()


func sit_down(at: Vector3, open_side: float) -> void:
	if changing_seat() or seated:
		return
	standing_at = actor.global_position
	lounge_side = open_side
	# Step to the cushion edge first. The hips travel back as the knees bend.
	approach = actor.global_basis.inverse() * (at - standing_at)
	approach.z += SEAT_TRAVEL
	seated = true
	requested = IDLE


func stand_up() -> void:
	seated = false


func changing_seat() -> bool:
	return seat_phase != (1.0 if seated else 0.0)


func _update_seating(dt: float) -> void:
	if not changing_seat():
		return
	seat_phase = move_toward(seat_phase,1.0 if seated else 0.0,dt/SEAT_DURATION)
	var steps := smoothstep(0.0,0.48,seat_phase)
	lowering = smoothstep(0.48,0.82,seat_phase)
	settling = smoothstep(0.79,1.0,seat_phase)
	sitting = smoothstep(0.35,0.81,seat_phase)
	var travel := approach*steps + Vector3.FORWARD*SEAT_TRAVEL*lowering
	actor.global_position = standing_at + actor.global_basis*travel


# Each foot covers half the approach per step and stays planted between steps.
func _foot_step(side: float) -> Vector3:
	var start := 0.025 if side * approach.x >= 0.0 else 0.13
	var a := smoothstep(start,start+0.115,seat_phase)
	var b := smoothstep(start+0.21,start+0.325,seat_phase)
	var offset := approach*((a+b)*0.5 - smoothstep(0.0,0.48,seat_phase))
	offset.y += 0.065*(sin(PI*a) + sin(PI*b))
	# Release the stagger of the idle stance only when that foot lifts.
	offset.z += 0.082*side*(1.0-a)
	offset.z += SEAT_TRAVEL*lowering
	return offset


func play(index: int) -> void:
	if not seated:
		requested = index


func _physics_process(delta: float) -> void:
	look_timer -= delta
	if look_timer > 0.0:
		return
	look_timer = 0.08
	var camera := get_viewport().get_camera_3d()
	target = Vector2.ZERO
	if not camera:
		return
	var origin := actor.to_global(rig.changes[rig.skeleton.find_bone("NPC Head")] * Vector3(0,1.75,0.085))
	var to_player := camera.global_position - origin
	if to_player.length_squared() > 16.0:
		return
	var dir := actor.global_basis.orthonormalized().inverse() * to_player.normalized()
	if dir.z < 0.12 or absf(dir.y) > 0.85:
		return
	var query := PhysicsRayQueryParameters3D.create(origin, camera.global_position, ~8)
	if actor.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		target = Vector2(atan2(dir.x,dir.z), -asin(dir.y))


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var dt := minf(delta,0.05)
	clock += dt
	_update_seating(dt)
	# Release the current pose before bringing the hand back onto the hip.
	if mode != requested or (seat_phase > 0.0 and mode != IDLE):
		mix_amount = move_toward(mix_amount,0.0,dt*4.5)
		if seat_phase == 0.0 and (mix_amount == 0.0 or mode == IDLE):
			mode = requested
			phase = 0.0
			mix_amount = 0.0
	else:
		mix_amount = minf(1.0,mix_amount + dt*3.2)
	phase = fposmod(phase + dt * float(RATES[mode]), 1.0)
	_animate(dt)


func _animate(dt: float) -> void:
	var blend := smoothstep(0.0,1.0,mix_amount)
	var walk := blend if mode == WALK else 0.0
	var bounce := blend if mode == JUMP else 0.0
	var jacks := blend if mode == JACKS else 0.0
	var idle := (1.0 - walk - bounce - jacks) * (1.0 - smoothstep(0.0,0.20,seat_phase))
	var step := cos(TAU*phase)
	var spread := jacks * (0.5 - 0.5*step)
	var breath := sin(clock*1.78)
	var sway := sin(clock*1.08)
	var hop := phase if mode == JUMP else fposmod(phase*2.0,1.0)
	# Flight is ballistic. The last part of each cycle absorbs impact and reloads.
	var flight := clampf(hop/0.66,0.0,1.0)
	var air := 4.0*flight*(1.0-flight)
	var bend := sin(PI*clampf((hop-0.66)/0.34,0.0,1.0))
	var lift := (bounce*0.205+jacks*0.121)*air
	var dip := (bounce*0.119+jacks*0.074)*bend
	var bob := walk*(0.032 + 0.023*cos(phase*TAU*2.0))
	var shift := idle*(0.092+0.009*sway) + walk*0.048*sin(TAU*phase)
	# Lower the pelvis over the wide stance so neither leg has to lock out.
	var settle: float = spread * (0.052 + 0.012*actor.weight)
	var root := Transform3D(Basis.IDENTITY,Vector3(shift,lift-dip-bob-settle-0.022*idle,-dip*0.66))
	var hinge := smoothstep(0.36,0.64,seat_phase) * (1.0 - smoothstep(0.66,0.97,seat_phase))
	root.origin.y += (-0.139 + 0.056 * actor.weight)*lowering - 0.045*hinge
	root.origin.z += (0.06*actor.weight + 0.055*(1.0-settling))*lowering
	# Sink against the sloped back cushion once the seat takes her weight.
	root.origin.z -= (0.03+0.05*actor.weight)*settling
	root.origin.x += 0.035*lounge_side*settling
	if seat_phase > 0.0 and seat_phase < 0.48:
		# On the outside seats the stride is longer. Let the knees take the
		# weight so neither planted foot gets dragged along by the pelvis.
		for side in [-1.0,1.0]:
			var distance := _foot_step(side)
			var stride := Vector2(distance.x-shift+side*0.06,distance.z)
			var reach := sqrt(maxf(0.0,0.902*0.902-stride.length_squared()))
			root.origin.y = minf(root.origin.y,reach-0.90+distance.y)
	rig.changes[rig.skeleton.find_bone("NPC COM")] = root
	var hips := rig.turn("Pelvis",root,Basis.from_euler(Vector3(-0.28*lowering,-0.13*step*walk,0.12*idle+shift*0.75)))
	var recline: float = (0.37 + 0.064*actor.weight)*settling
	var belly := rig.turn("Spine",root,Basis.from_euler(Vector3(0.32*hinge-recline,0,-shift*0.95)))

	shoulders = lerpf(shoulders,target.x*0.13,1.0-exp(-4.0*dt))
	gaze = gaze.lerp(target,1.0-exp(-8.0*dt))
	glance = glance.lerp(target,1.0-exp(-24.0*dt))
	var twist := shoulders*(1.0-0.65*sitting) + 0.12*step*walk - 0.07*idle + 0.105*lounge_side*settling
	var lean := 0.038 + dip*1.45 + 0.04*walk + 0.009*breath + 0.14*hinge + 0.058*settling
	var chest := rig.turn("Spine1",belly,Basis.from_euler(Vector3(lean,twist*0.45,0.105*lounge_side*settling)))
	chest = rig.turn("Spine2",chest,Basis.from_euler(Vector3(-0.024+0.012*breath,twist*0.55,-0.03*idle)))
	var head := _look(chest,breath,sway,idle)
	for side in [-1.0,1.0]:
		var suffix := ".L" if side>0 else ".R"
		_leg(suffix,side,hips,walk,spread,lift,air,bounce+jacks,idle)
		_arm(suffix,side,chest,hips,walk,spread,bounce,air,idle,breath)
	_secondary(dt,hips,belly,chest,head)
	rig.apply()
	cloth.step(dt,actor.global_transform,lowering > 0.72)
	var lap := cloth.lap(belly)
	lap.load *= lowering
	soft_belly.step(belly,lap)
	for material in actor.materials:
		material.set_shader_parameter("lap_load",lap.load)
	if actor.face:
		actor.face.set_shader_parameter("head_from_world",(actor.global_transform*head).affine_inverse())
		actor.face.set_shader_parameter("jaw_width",actor.outline_mm*0.00045)


func _look(chest: Transform3D, breath: float, sway: float, idle: float) -> Transform3D:
	var yaw := clampf(gaze.x*0.79, -1.06,1.06) - chest.basis.get_euler().y
	var pitch := clampf(gaze.y*0.80,-0.36,0.46) + 0.02*breath + 0.12*settling
	var neck := rig.turn("Neck",chest,Basis.from_euler(Vector3(pitch*0.4,yaw*0.42,0)))
	var head := rig.turn("Head",neck,Basis.from_euler(Vector3(pitch*0.6,yaw*0.58,idle*(0.044+0.022*sway))))
	var facing := head.basis.orthonormalized().get_euler()
	var residual := glance - Vector2(facing.y,facing.x)
	var move := Vector3(clampf(residual.x*0.021,-0.006,0.006),clampf(-residual.y*0.018,-0.0035,0.0035),0)
	rig.changes[rig.eyes] = head.translated_local(move)
	return head


func _leg(s: String, side: float, hips: Transform3D, walk: float, spread: float, lift: float,
		air: float, jumping: float, idle: float) -> void:
	var cycle := fposmod(phase + (0.5 if side<0 else 0.0),1.0)
	var swing := maxf(0.0,-sin(TAU*cycle))
	var stride := cos(TAU*cycle)
	var foot := Vector3(side*(0.14+0.033*actor.weight+0.25*spread-0.047*walk),0.087,-0.085)
	foot.z += 0.255*stride*walk
	foot.y += lift + swing*0.135*walk + air*jumping*0.042
	var angle := walk*(-0.13*stride + 0.22*swing) + air*jumping*0.32
	if seat_phase > 0.0:
		foot += _foot_step(side)
		# The cushion is high enough for the heels to lift as the thighs level.
		var thigh := rig.joint("Thigh"+s)
		var shin := rig.joint("Calf"+s)
		var knee := hips*thigh + Vector3(side*(0.19+0.11*actor.weight),-0.08,1).normalized()*thigh.distance_to(shin)
		var ankle := knee + Vector3(0,-1,0.16*side).normalized()*shin.distance_to(rig.joint("Foot"+s))
		foot = foot.lerp(ankle,smoothstep(0.57,0.84,seat_phase))
		angle += 0.26*lowering
	else:
		foot.z += 0.082*side*idle
	var rotation := Basis(Vector3.RIGHT,angle)
	# Rock about the contact edge of the sole instead of sinking the heel.
	foot.y += maxf(0.21*sin(angle),-0.04*sin(angle)) - 0.087*(1.0-cos(angle))
	rig.bend(["Thigh"+s,"Calf"+s,"Foot"+s],hips,hips.affine_inverse()*foot,
		Vector3(side*0.25,0,1),hips.basis.inverse()*rotation)


func _arm(s: String, side: float, chest: Transform3D, hips: Transform3D, walk: float,
		spread: float, bounce: float, air: float, idle: float, breath: float) -> void:
	var shrug := 0.39*spread + 0.015*breath
	if side != lounge_side:
		shrug -= 0.20*settling
	var shoulder := rig.turn("Clavicle"+s,chest,Basis(Vector3.BACK,side*shrug))
	var joint := rig.joint("UpperArm"+s)
	var swing := -side * cos(phase*TAU) * walk
	var angle := 0.126 + float(actor.weight)*0.079 + spread*2.54 + bounce*(0.14+air*0.19)
	var arc := Basis(Vector3.BACK,side*angle)
	var reach := 0.55 - 0.037*absf(swing) - 0.065*bounce
	var wrist := joint + arc*Basis(Vector3.RIGHT,-0.48*swing-0.07-0.4*bounce)*Vector3.DOWN*reach
	var pole := Vector3(side*0.25,0,-1)
	var palm := arc*Basis(Vector3.RIGHT,-0.54*swing+0.44)
	if sitting > 0.0:
		# Balance the descent with both hands forward. Once seated, drape one
		# arm across the backrest and let the other hand fall beside the hip.
		var reach_out := Vector3(side*(0.233+0.07*actor.weight),1.19,0.38)
		reach_out += hips*rig.joint("Pelvis") - rig.joint("Pelvis")
		var across := side == lounge_side
		var release := smoothstep(0.68 if across else 0.74,1.0,seat_phase)
		var contact := Vector3(side*(0.321+0.084*actor.weight),0.723,-0.114)
		var direction := Vector3(0.13*side,-0.48-0.97*actor.weight,1.0)
		var elbow := Vector3(side*0.68,0,-1.0)
		if across:
			# Support the forearm on the cushion crest and let the fingers
			# curl over the front. Keep the elbow low even as the shoulder rises.
			contact = Vector3(side*0.606,1.377,-0.309)
			contact.y += 0.20*sin(PI*release)
			direction = Vector3(side,-0.59,0.92)
			elbow = Vector3(side*0.20,0.185-0.08*actor.weight,-0.46)
		var goal := reach_out.lerp(contact,release)
		wrist = wrist.lerp(shoulder.affine_inverse()*goal,sitting)
		pole = pole.lerp(Vector3(side*0.57,-0.63,-1.0).lerp(elbow,release),sitting)
		var fingers := rig.joint("Finger20"+s) - rig.joint("Hand"+s)
		var rest := _hand_frame(fingers, Vector3.LEFT*side)
		var pose := _hand_frame(Vector3.BACK,Vector3.DOWN).slerp(_hand_frame(direction,Vector3.DOWN),release)
		palm = palm.slerp(shoulder.basis.inverse()*pose*rest.transposed(),sitting)
	elif side>0 and idle>0:
		# Anchor the palm rather than the wrist. Sample the waist in bind space,
		# then carry both the contact point and the hand plane with the pelvis.
		var under := Vector3(lerpf(0.171,0.240,actor.weight),1.09,-0.060)
		var contact := under
		for key: String in actor.shape.values:
			contact += Rig.Shape.offset(key,under)*actor.shape.values[key]*0.01*actor.weight
		var along := rig.joint("Finger20"+s)-rig.joint("Hand"+s)
		var across := rig.joint("Finger10"+s)-rig.joint("Finger40"+s)
		var rest := _hand_frame(along,along.cross(across))
		var surface := _hand_frame(Vector3(0.56,-0.82,0.57),Vector3(-1,-0.67,0.03))
		var planted := shoulder.affine_inverse()*hips
		var heel := contact - surface.x*0.048 - surface.y*0.027
		wrist = wrist.lerp(planted*heel,idle)
		pole = pole.lerp(Vector3(1,-0.2,-0.43),idle)
		palm = palm.slerp(planted.basis*surface*rest.transposed(),idle)
	var hand := rig.bend(["UpperArm"+s,"Forearm"+s,"Hand"+s],shoulder,wrist,pole,palm)
	if side > 0:
		for digit in range(1,5):
			# Uncurl the imported grip, leaving a soft bend around the hip.
			var knuckle := rig.turn("Finger%d0"%digit+s,hand,Basis(Vector3.BACK,0.39*idle))
			var middle := rig.turn("Finger%d1"%digit+s,knuckle,Basis(Vector3.BACK,0.21*idle))
			rig.turn("Finger%d2"%digit+s,middle,Basis(Vector3.BACK,0.04*idle))


func _hand_frame(fingers: Vector3, palm: Vector3) -> Basis:
	var along := fingers.normalized()
	var face := palm.slide(along).normalized()
	return Basis(along,face,along.cross(face))


func _secondary(dt: float, hips: Transform3D, belly: Transform3D, chest: Transform3D,
		head: Transform3D) -> void:
	var weight: float = actor.weight
	physics.blend(weight)
	var place := actor.global_transform
	physics.step(PackedVector3Array([place*(chest*Vector3(-0.095,1.37,0.05)),
		place*(chest*Vector3(0.095,1.37,0.05)), place*(belly*Vector3(0,1.09,0.04))]),dt)
	for material in actor.materials:
		material.set_shader_parameter("cloth_space", place * hips)
		material.set_shader_parameter("torso_basis", place.basis * belly.basis)
		material.set_shader_parameter("torso_origin", place * belly.origin)
		material.set_shader_parameter("jiggle_center",physics.centers)
		material.set_shader_parameter("jiggle_offset",physics.offsets)
		material.set_shader_parameter("jiggle_squash",physics.squash)
	var rear := hip_spring.follow(hips * Vector3(0,0.93,-0.14),dt,26.0,0.031)
	# These roots only follow the chest; the shader springs add the jiggle.
	for segment in rig.chest_helpers:
		for bone in segment:
			rig.changes[bone] = chest
	for side in ["L","R"]:
		rig.turn("Butt."+side,hips.translated(rear*(0.43+0.38*weight)),Basis.IDENTITY)
	for i in rig.hip_helpers:
		rig.changes[i] = hips
	var locks := head * Vector3(0,1.57,-0.13)
	var lag := hair_spring.follow(locks,dt,17.0,0.075)
	hair.set_instance_shader_parameter("follow",Vector4(lag.x,lag.y,lag.z,locks.y+0.16))
	for part in garments:
		var item: Dictionary = Rig.Outfit.GARMENTS[part]
		var hung := (hips if item.top < 1.1 else chest) * Vector3(0,item.top,0.13)
		var sway: Vector3 = garments[part][1].follow(hung,dt,item.frequency,item.travel)
		garments[part][0].set_instance_shader_parameter("follow",Vector4(sway.x,sway.y,sway.z,0))
