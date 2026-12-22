extends "res://life_sim/living_furniture.gd"

const FLOOR := 16
const ENTRY_X := 6.35
const City = preload("res://life_sim/city.gd")


func build() -> void:
	prepare_finishes()
	# One continuous lawn under the house, flush paving across the door swing.
	_box(self,Vector3(3,-0.116,0),Vector3(34,0.18,24),_paint(-1,"88b952"))
	_footprint(self,Vector3(3,-0.2,0),Vector2(34,24),0.19,FLOOR)
	_box(self,Vector3(ENTRY_X,-0.053,3.42),Vector3(2.84,0.106,1.86),colors[4],0.025)
	_footprint(self,Vector3(ENTRY_X,-0.106,3.42),Vector2(2.84,1.86),0.106,FLOOR)
	_footprint(self,Vector3(ENTRY_X,-0.11,7.95),Vector2(1.46,7.2),0.1,FLOOR)
	for i in 10:
		_box(self,Vector3(ENTRY_X,-0.04,4.72+0.72*i),Vector3(1.46,0.06,0.69),paper if i%3 else colors[4],0.016)
	for side in [-1,1]:
		if side < 0:
			_fence(Vector3(3,0,-11.5),33,0)
		else:
			# Gate gap in line with the entry path.
			_fence(Vector3(-4,0,11.5),19,0)
			_fence(Vector3(13.5,0,11.5),12,0)
		_fence(Vector3(3+16.5*side,0,0),23,PI/2)
		var post := Vector3(ENTRY_X+side*1.26,0,4.07)
		_box(self,post+Vector3.UP*1.31,Vector3(0.14,2.62,0.14),timber,0.014)
		_footprint(self,post,Vector2(0.14,0.14),2.62,WALL_LAYER)
		_box(self,post+Vector3.UP*0.23,Vector3(0.24,0.46,0.24),paper,0.025)
		var light := Vector3(ENTRY_X+side*0.87,1.69,2.65)
		_box(self,light-Vector3.BACK*0.105,Vector3(0.105,0.32,0.12),dark_wood,0.013)
		_round(self,light,0.08,0.22,paper)
		for end in [-1,1]:
			_round(self,light+Vector3.UP*end*0.13,0.102,0.045,brass,1.22)
		var pot := Vector3(ENTRY_X+side*0.99,0,3.55)
		City.plant(self,"Bush_Common_Flowers",pot,0.8,side)
		_footprint(self,pot,Vector2(0.34,0.34),0.55)
	_box(self,Vector3(ENTRY_X,2.66,3.48),Vector3(3.15,0.16,2.09),dark_wood,0.032)
	_box(self,Vector3(ENTRY_X,2.75,3.48),Vector3(3.24,0.075,2.15),colors[3],0.02)
	for side in [-1,1]:
		var trim := Vector3(ENTRY_X+side*0.59,1.12,2.53)
		_box(self,trim,Vector3(0.097,2.24,0.094),paper,0.01)
	_box(self,Vector3(ENTRY_X,2.26,2.56),Vector3(1.41,0.12,0.18),timber,0.012)
	_box(self,Vector3(ENTRY_X,0.009,2.84),Vector3(1.16,0.018,0.61),green,0.007)
	# Parapets follow the stepped outline of the rooms.
	for rect in [Rect2(-7.5,-5.4,4.7,7.9),Rect2(-2.8,-2.5,5.6,5),
			Rect2(2.8,-4.8,7,7.3),Rect2(9.8,-2,4.1,4.5)]:
		var p: Vector2 = rect.get_center()
		_box(self,Vector3(p.x,2.87,p.y),Vector3(rect.size.x+0.14,0.21,rect.size.y+0.14),colors[3],0.02)
		_box(self,Vector3(p.x,2.79,p.y),Vector3(rect.size.x+0.19,0.048,rect.size.y+0.19),brass)
	# Close the exposed corners where exterior wall runs meet.
	for corner in [Vector2(-7.45,-5.35),Vector2(-2.85,-5.35),Vector2(2.85,-4.75),
			Vector2(9.75,-4.75),Vector2(13.85,-1.95),Vector2(-7.45,2.45),
			Vector2(-2.85,2.45),Vector2(2.85,2.45),Vector2(9.75,2.45),Vector2(13.85,2.45)]:
		_box(self,Vector3(corner.x,1.36,corner.y),Vector3(0.18,2.72,0.18),timber,0.012)
	var trees := 0
	for at in [Vector2(-10,4),Vector2(-11,-6),Vector2(-4,-9),Vector2(1,-6),
			Vector2(6,-8),Vector2(12,-6),Vector2(17,1),Vector2(13,8),Vector2(1,7)]:
		City.tree(self,Vector3(at.x,0,at.y),trees)
		trees += 1
	City.build(self)
	for i in 10:
		for side in [-1,1]:
			var at := Vector3(ENTRY_X+side*(1.18+0.14*sin(i)),0,4.9+i*0.57)
			City.plant(self,"Bush_Common_Flowers",at,0.55,i+side)


func _fence(at: Vector3, length: int, yaw: float) -> void:
	var run := Node3D.new()
	run.position = at
	run.rotation.y = yaw
	add_child(run)
	_footprint(run,Vector3.ZERO,Vector2(length,0.13),2.15,WALL_LAYER)
	_box(run,Vector3.UP*1.05,Vector3(length,2.1,0.1),timber)
	_box(run,Vector3.UP*2.11,Vector3(length,0.08,0.19),dark_wood)
	for i in length:
		var x := i+0.5-length*0.5
		_box(run,Vector3(x,1.05,0),Vector3(0.09,2.18,0.16),dark_wood)
		# Keep the hedge on the yard side of the fence.
		var inward := signf((run.basis.inverse()*(Vector3(3,0,0)-run.position)).z)
		City.plant(run,"Bush_Common",Vector3(x,-0.03,0.5*inward),0.95+0.15*sin(i*3.4),i)
