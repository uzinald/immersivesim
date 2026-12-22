@tool
extends Node3D
## The GLB uses Skyrim's _1 meshes as the basis and _0 as the Thin target.

const CEL = preload("res://life_sim/june_cel.gdshader")
const INK = preload("res://life_sim/june_ink.gdshader")
const Motion = preload("res://life_sim/june_motion.gd")

var fullness := preload("res://life_sim/june_fullness.gd").new()
var motion: Motion
var shape := Motion.Rig.Shape.new()
var face: ShaderMaterial
var materials: Array[ShaderMaterial] = []
var _meshes: Array[MeshInstance3D] = []
var _outline := ShaderMaterial.new()

@export_range(0.0, 20.0, 0.5) var outline_mm: float = 4.0:
	set(value):
		outline_mm = value
		if is_node_ready():
			_apply_outline()

@export_range(0.0, 1.0, 0.01) var weight: float = 0.0:
	set(value):
		weight = clampf(value, 0.0, 1.0)
		if is_node_ready():
			_apply_weight()


func _ready() -> void:
	_outline.shader = INK
	Motion.Rig.Outfit.attach(self)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mesh)
		var source := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if not source:
			continue
		# Preserve the imported eye and brow alpha layers and fine facial details.
		if source.resource_name in ["JuneBrows", "JuneEyes", "JuneSclera", "JuneMouth", "JuneNose"]:
			continue
		var cel := ShaderMaterial.new()
		cel.shader = CEL
		cel.set_shader_parameter("diffuse_map", source.albedo_texture)
		cel.set_shader_parameter("detail_map", source.normal_texture)
		cel.set_shader_parameter("skin", source.resource_name in ["JuneBody", "JuneHead", "JuneHands"])
		cel.set_shader_parameter("hair", source.resource_name == "JuneHair")
		if not cel.get_shader_parameter("skin"):
			# The shader's default tones are for skin. june_look.gd overrides both.
			cel.set_shader_parameter("lit_color", Color(0.69, 0.66, 0.69).linear_to_srgb())
			cel.set_shader_parameter("shade_color", Color(0.135, 0.095, 0.145).linear_to_srgb())
		cel.next_pass = _outline
		materials.append(cel)
		if source.resource_name == "JuneHead":
			face = cel
		mesh.material_override = cel
		var garment: Dictionary = Motion.Rig.Outfit.GARMENTS.get(String(mesh.name), {})
		var lift: float = garment.get("lift", 0.0)
		# Hands get it too, so fingers resting on clothing stay in front.
		if source.resource_name == "JuneHands":
			lift = 0.015
		mesh.set_instance_shader_parameter("lift", lift)
	materials.append(_outline)
	_apply_outline()
	_apply_weight()
	if not Engine.is_editor_hint():
		motion = Motion.new()
		add_child(motion)
		# The rig has just added the shape slider morphs.
		_apply_weight()


## Call after changing a value in `shape`.
func apply_shape() -> void:
	var keys: int = Motion.Rig.Skirt.KEYS.size()
	var upper := Motion.Rig.Shape.upper_amount(shape.values.upper_belly / 100.0) * weight
	var reach := Motion.Rig.Shape.upper_amount(fullness.live.upper_reach / 100.0) * fullness.amount
	upper += (1.0 - upper) * reach
	for mesh in _meshes:
		for key: String in shape.values:
			var amount: float = shape.values[key] / 100.0
			if key == "upper_belly":
				for k in range(keys + 1):
					var upper_index := mesh.find_blend_shape_by_name("upper_belly@%d" % k)
					if upper_index >= 0:
						mesh.set_blend_shape_value(upper_index,
							upper * maxf(1.0 - absf(weight * keys - k), 0.0))
				continue
			var index := mesh.find_blend_shape_by_name(key)
			if index >= 0:
				mesh.set_blend_shape_value(index, amount * weight)
				continue
			for k in range(1, keys + 1):
				index = mesh.find_blend_shape_by_name("%s@%d" % [key, k])
				if index >= 0:
					mesh.set_blend_shape_value(index,
						amount * k / keys * maxf(1.0 - absf(weight * keys - k), 0.0))

	if motion and motion.cloth:
		motion.cloth.refit()


func apply_fullness() -> void:
	fullness.apply(materials)
	apply_shape()


func _apply_outline() -> void:
	_outline.set_shader_parameter("width_mm", outline_mm)
	for material in materials:
		if material.get_shader_parameter("skin"):
			material.set_shader_parameter("fold_width_mm", outline_mm)


func _apply_weight() -> void:
	fullness.blend(weight)
	fullness.apply(materials)
	for material in materials:
		material.set_shader_parameter("heft", weight)
	for mesh in _meshes:
		var index := mesh.find_blend_shape_by_name("Thin")
		if index < 0:
			continue
		if mesh.find_blend_shape_by_name("W50") < 0:
			mesh.set_blend_shape_value(index, 1.0 - weight)
			continue
		# The fitted skirt has in-between shapes; blend the two nearest.
		var keys: Array = Motion.Rig.Skirt.KEYS
		for k in keys.size():
			mesh.set_blend_shape_value(mesh.find_blend_shape_by_name(keys[k]),
				maxf(1.0 - absf(weight * keys.size() - k), 0.0))
	apply_shape()
