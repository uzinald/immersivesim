extends RefCounted
## Clothing is a separate mesh over June's body. Every garment follows the body's
## soft springs; its loose part (between top and bottom) also swings on its own.
## Add a garment here; see docs/june_clothing.md. Heights are metres on the export.
## "file" loads an imported GLB, "worn" wears it at start, "lift" draws it over
## skin that close beneath, "legs": false skips the knee warp (gloves).

const GARMENTS := {
	"JuneSweater": {"label": "Cropped sweater", "category": "tops", "slot": "torso",
		"top": 1.27, "bottom": 1.18, "frequency": 23.0, "travel": 0.012},
	# "fitted" replaces the exported mesh with june_skirt.gd's. No own swing.
	"JuneSkirt": {"label": "Pleated skirt", "category": "bottoms", "slot": "hips",
		"top": 0.0, "bottom": -1.0, "frequency": 15.0, "travel": 0.0, "fitted": true,
		"lift": 0.015},
}


## Puts the mesh of every "file" garment on June's skeleton.
static func attach(june: Node3D) -> void:
	var body := june.find_child("JuneBody", true, false) as MeshInstance3D
	for id: String in GARMENTS:
		var item: Dictionary = GARMENTS[id]
		if not item.has("file") or june.find_child(id, true, false):
			continue
		var scene: Node = load(item.file).instantiate()
		var mesh := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		body.get_parent().add_child(mesh)
		mesh.name = id
		mesh.transform = body.transform
		mesh.skeleton = body.skeleton
		mesh.visible = item.get("worn", false)
		scene.free()
