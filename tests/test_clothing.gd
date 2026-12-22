extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _run() -> void:
	var character := (load("res://scenes/idle_character.tscn") as PackedScene).instantiate()
	root.add_child(character)
	character.set_process(false)
	var clothing: Node = character.call("get_clothing")
	var interaction = character.get("_interaction")
	var params: RigParams = character.get("params")
	_check(clothing != null, "Character has no clothing manager.")
	_check(clothing.is_equipped("jeanshorts"), "Jean shorts should be worn by default.")
	var hips := character.get_node("hips") as Polygon2D
	_check(str(hips.get_meta("variant")) == "base", "Stage 1 keeps the base hips under the overlay.")
	var overlay := character.get_node_or_null("jeanshorts_hips") as Polygon2D
	_check(overlay != null, "Stage 1 draws the jean shorts as an overlay.")
	_check(overlay.get_index() > character.get_node("belly").get_index(), "Stage-1 shorts draw above the belly.")
	_check(overlay.get_index() < character.get_node("chest").get_index(), "Stage-1 shorts draw below the chest.")
	var front_belly := character.get_node("belly_transition_front")
	_check(front_belly.get_index() > overlay.get_index(), "The front belly pass draws above the stage-1 shorts.")

	params.body_weight = 1.0
	character.call("_process", 0.0)
	clothing.call("_process", 0.0)
	_check(str(hips.get_meta("variant")) == "base", "The shorts never replace the base hips.")
	_check(character.get_node_or_null("jeanshorts_hips") == overlay, "Stage 2 keeps the same shorts overlay.")
	_check(overlay.material is ShaderMaterial, "The shorts morph with their own transition shader.")

	clothing.unequip("jeanshorts")
	_check(character.get_node_or_null("jeanshorts_hips") == null, "Unequipping removes the shorts.")
	clothing.equip("jeanshorts")
	_check(character.get_node_or_null("jeanshorts_hips") != null, "Re-equipping at stage 2 restores the shorts.")

	params.body_weight = 0.0
	character.call("_process", 0.0)
	clothing.call("_process", 0.0)
	_check(is_equal_approx(hips.self_modulate.a, 1.0), "Base hips stay drawn under the shorts.")

	# Slot conflicts: an item that takes the hips slot removes the jean shorts.
	clothing.register_item("test_cover", {"label": "Test cover", "slots": ["hips", "thighs"], "pieces": []})
	var displaced: Array = clothing.equip("test_cover")
	_check(displaced == ["jeanshorts"], "Equipping a hips item should displace the jean shorts.")
	_check(not clothing.is_equipped("jeanshorts"), "Jean shorts should be off after the conflict.")
	_check(clothing.occupant("hips") == "test_cover", "The cover should occupy the hips slot.")

	# Overlay item: layers over the belly and under the chest, and leaves with the item.
	clothing.unequip("test_cover")
	clothing.equip("jeanshorts")
	clothing.equip("halfsweater")
	var hem := character.get_node("halfsweater_torso")
	_check(hem.get_index() > character.get_node("belly").get_index(), "Sweater torso draws over the belly.")
	_check(hem.get_index() > character.get_node("hips").get_index(), "Sweater torso draws over the shorts.")
	_check(hem.get_index() < character.get_node("chest").get_index(), "Sweater torso draws under the chest.")
	_check(character.get_node("halfsweater_chest").get_index() > character.get_node("chest").get_index(), "Sweater chest draws over the chest.")
	_check(character.get_node("halfsweater_sleeve_r").get_index() > character.get_node("arm_right").get_index(), "Sleeve draws over the arm.")
	clothing.unequip("halfsweater")
	_check(character.get_node_or_null("halfsweater_torso") == null, "Sweater pieces are removed on unequip.")
	quit(1 if failures > 0 else 0)
