extends Node
## June's 3D garments, presented the way ui/clothing_menu.gd expects them.

signal equipment_changed(item_id: String, equipped: bool, displaced: Array)

const Outfit = preload("res://life_sim/june_outfit.gd")

var june: Node3D


func inventory_ids() -> Array:
	return Outfit.GARMENTS.keys()


func item_label(id: String) -> String:
	return Outfit.GARMENTS[id].label


func item_category(id: String) -> String:
	return Outfit.GARMENTS[id].category


# Garments sharing a slot replace each other.
func item_slots(id: String) -> Array:
	return [Outfit.GARMENTS[id].slot]


# No inventory art yet; the menu shows initials instead.
func item_icon_layers(_id: String) -> Array:
	return []


func is_equipped(id: String) -> bool:
	return _mesh(id).visible


func equipped() -> Array:
	return inventory_ids().filter(is_equipped)


func toggle(id: String) -> void:
	var wear := not is_equipped(id)
	var displaced: Array = []
	if wear:
		for other in equipped():
			if item_slots(other) == item_slots(id):
				_mesh(other).visible = false
				displaced.append(other)
	_mesh(id).visible = wear
	equipment_changed.emit(id, wear, displaced)


func _mesh(id: String) -> MeshInstance3D:
	return june.find_child(id, true, false)
