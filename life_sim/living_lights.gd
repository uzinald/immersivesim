extends Node3D
## Three fixtures shared by the living room, furniture and standing drawings.
const Wheel = preload("res://life_sim/intent_panel.gd")
const Furniture = preload("res://life_sim/living_furniture.gd")
const BULB := Color("#ffdaaa")
const ORBIT_RADIUS := 1.14
const ORBIT_SECONDS := 9.0
const SWITCH_SIZE := Vector3(0.018,0.145,0.089)
const LABELS := ["5  Reading", "6  Sconce", "7  Ceiling", "O  Orbit"]
enum { READING, SCONCE, CEILING, ORBIT }

var lights: Array[OmniLight3D] = []
var shades: Array[StandardMaterial3D] = []
var buttons: Array[Button] = []
var overhead := Node3D.new()
var rocker: MeshInstance3D
var center: Vector3
var angle := 0.0
var orbiting := false


func build(furniture: Furniture, room_size: Vector3, standing_at: Vector3) -> void:
	set_process(false)
	_fixture(furniture.globe_mesh,Furniture.GLOBE,3.2,5.3)
	# Entry sconce above the side table.
	var sconce := Vector3(room_size.x/2,room_size.y*(1.0-126.0/470),room_size.z*(0.5-98.0/836))
	var bulb := _globe(self,sconce-Vector3.RIGHT*0.076,Vector3(0.085,0.06,0.103))
	_fixture(bulb,sconce-Vector3.RIGHT*0.22,2.3,5.4)

	center = Vector3(standing_at.x,room_size.y,standing_at.z)
	overhead.name = "CeilingLight"
	add_child(overhead)
	_position_fixture()
	var mount := CylinderMesh.new()
	mount.top_radius = 0.174
	mount.bottom_radius = 0.163
	mount.height = 0.046
	_part(overhead,mount,Vector3.DOWN*0.024,Color("#88532f"))
	var dome := _globe(overhead,Vector3.DOWN*0.065,Vector3(0.30,0.15,0.30))
	_fixture(dome,overhead.position+Vector3.DOWN*0.19,2.5,5.8)

	# Rocker on the entry wall, just outside the arch trim.
	var plate := BoxMesh.new()
	plate.size = SWITCH_SIZE
	var at := Vector3(room_size.x/2-0.011,1.26,1.07)
	var switch := Node3D.new()
	switch.name = "Switch"
	add_child(switch)
	_part(switch,plate,at,Color("#fff0d6"))
	var key := BoxMesh.new()
	key.size = Vector3(0.021,0.084,0.048)
	rocker = _part(switch,key,at-Vector3.RIGHT*0.014,Color("#b47747"))
	rocker.rotation.z = -0.19


func _part(parent: Node3D, shape: PrimitiveMesh, at: Vector3, tint: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var finish := StandardMaterial3D.new()
	finish.albedo_color = tint
	finish.metallic_specular = 0.0
	item.mesh = shape
	item.material_override = finish
	item.position = at
	parent.add_child(item)
	return item


func _globe(parent: Node3D, at: Vector3, size: Vector3) -> MeshInstance3D:
	var globe := _part(parent,SphereMesh.new(),at,Color.WHITE)
	globe.scale = size
	return globe


func _fixture(globe: MeshInstance3D, at: Vector3, energy: float, reach: float) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("#fff2d8")
	glass.emission = BULB
	glass.emission_energy_multiplier = 1.65
	globe.material_override = glass
	shades.append(glass)
	var lamp := OmniLight3D.new()
	lamp.name = LABELS[lights.size()].substr(3)
	lamp.position = at
	lamp.light_color = BULB
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.light_specular = 0.56
	lamp.visible = false
	add_child(lamp)
	lights.append(lamp)


func controls(overlay: CanvasLayer) -> void:
	var bar := Panel.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("panel",Wheel.style(Wheel.INK,20,0))
	overlay.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bar.offset_left = -462
	bar.offset_top = -70
	bar.offset_right = -20
	bar.offset_bottom = -20
	for i in LABELS.size():
		var rect := Rect2(8+107*i,6,104,38)
		buttons.append(Wheel.button(bar,"Light%d"%i,rect,LABELS[i],toggle.bind(i),Wheel.PAPER,14,15))


func toggle(index: int) -> void:
	if index == ORBIT:
		_set_orbit(not orbiting)
		if orbiting:
			_set_light(CEILING,true)
		return
	if index == CEILING:
		_set_orbit(false)
	_set_light(index,not lights[index].visible)


func _set_orbit(active: bool) -> void:
	orbiting = active
	set_process(active)
	_mark(ORBIT,active)


func _mark(index: int, active: bool) -> void:
	buttons[index].add_theme_stylebox_override("normal",Wheel.style(Wheel.MINT if active else Wheel.PAPER,14))


func _set_light(index: int, active: bool) -> void:
	lights[index].visible = active
	shades[index].emission_enabled = active
	if index == CEILING:
		rocker.rotation.z = 0.19 if active else -0.19
	_mark(index,active)


func _position_fixture() -> void:
	overhead.position = center + Vector3(sin(angle),0,cos(angle))*ORBIT_RADIUS


func _process(delta: float) -> void:
	angle = fposmod(angle+delta*TAU/ORBIT_SECONDS,TAU)
	_position_fixture()
	lights[CEILING].position = overhead.position + Vector3.DOWN*0.19
